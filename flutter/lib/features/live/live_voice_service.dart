import 'dart:async';

import 'package:flutter/foundation.dart' show kReleaseMode, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/config/livekit_config.dart';
import '../../core/config/supabase_config.dart';
import '../../core/services/app_user.dart';
import '../../repositories/live_repository.dart';
import 'live_data.dart';

/// Connection status of the live voice room (LiveKit transport).
enum LiveVoiceStatus {
  /// Not connected to any room.
  idle,

  /// Resolving the token / joining the room.
  connecting,

  /// Joined; audio flowing (listen, and publish when [LiveVoiceState.canPublish]).
  connected,

  /// Transport error (token, permission denied, network).
  error,
}

/// Voice transport state for the currently joined live room.
class LiveVoiceState {
  const LiveVoiceState({
    this.status = LiveVoiceStatus.idle,
    this.error,
    this.micEnabled = false,
    this.canPublish = false,
    this.speaking = const <String>{},
    this.connectionQuality,
    this.isSimulated = false,
    this.micPermanentlyDenied = false,
    this.micRestricted = false,
    this.inputDevices = const <MediaDevice>[],
    this.selectedInputDevice,
  });

  final LiveVoiceStatus status;

  /// Human-readable error when [status] is [LiveVoiceStatus.error].
  final String? error;

  /// Whether the local microphone is currently publishing.
  final bool micEnabled;

  /// Whether this participant may publish (host / co-host / speaker).
  final bool canPublish;

  /// Identities (user uuids) of participants currently speaking, derived from
  /// real LiveKit audio levels.
  final Set<String> speaking;

  /// LiveKit connection quality of the local participant, mapped to the
  /// audience HUD's network scale.
  final NetworkQuality? connectionQuality;

  /// True when no LiveKit transport is available (demo mode / widget tests)
  /// and the connection was simulated.
  final bool isSimulated;

  /// When true the operating system has permanently denied microphone access
  /// and the user must manually enable it in the device settings. The UI
  /// should present an "Open Settings" action.
  final bool micPermanentlyDenied;

  /// When true the operating system has restricted microphone access (e.g.
  /// parental controls on iOS) and the user cannot normally change the
  /// permission.
  final bool micRestricted;

  /// Every microphone currently connected to this device (built-in, USB,
  /// Bluetooth, virtual). Empty on platforms where enumeration is
  /// unavailable (most mobile/web setups route through the OS default).
  final List<MediaDevice> inputDevices;

  /// The microphone the local participant publishes with. Null until a
  /// device is picked (the platform default is used).
  final MediaDevice? selectedInputDevice;

  bool get isConnected => status == LiveVoiceStatus.connected;

  /// Sentinel for [copyWith] to explicitly clear [selectedInputDevice] back
  /// to null (a plain null argument would be ignored by the `??` fallback).
  static const MediaDevice clearInputDevice =
      MediaDevice('', '', '', null);

  LiveVoiceState copyWith({
    LiveVoiceStatus? status,
    String? error,
    bool? micEnabled,
    bool? canPublish,
    Set<String>? speaking,
    NetworkQuality? connectionQuality,
    bool? isSimulated,
    bool? micPermanentlyDenied,
    bool? micRestricted,
    List<MediaDevice>? inputDevices,
    MediaDevice? selectedInputDevice,
  }) {
    return LiveVoiceState(
      status: status ?? this.status,
      error: error ?? this.error,
      micEnabled: micEnabled ?? this.micEnabled,
      canPublish: canPublish ?? this.canPublish,
      speaking: speaking ?? this.speaking,
      connectionQuality: connectionQuality ?? this.connectionQuality,
      isSimulated: isSimulated ?? this.isSimulated,
      micPermanentlyDenied: micPermanentlyDenied ?? this.micPermanentlyDenied,
      micRestricted: micRestricted ?? this.micRestricted,
      inputDevices: inputDevices ?? this.inputDevices,
      selectedInputDevice: identical(selectedInputDevice, clearInputDevice)
          ? null
          : (selectedInputDevice ?? this.selectedInputDevice),
    );
  }
}

/// Owns the LiveKit voice-room connection for the currently joined room.
///
/// One connection at a time: [connect] tears down any previous room, requests
/// microphone permission when publishing, mints a token through the
/// `livekit-token` edge function, joins the room, and drives speaking /
/// connection-quality state from real LiveKit events. When Supabase or
/// LiveKit is unavailable (demo mode, widget tests), the connection is
/// simulated so the UI keeps working end-to-end.
class LiveVoiceNotifier extends Notifier<LiveVoiceState> {
  LiveVoiceNotifier({
    this.inputDevicesSource,
    this.selectInputDeviceSource,
    this.permissionStatusSource,
    this.permissionRequestSource,
    this.openSettingsCallback,
  });

  /// Enumerates the microphones connected to this device. Defaults to the
  /// LiveKit hardware layer; tests inject a fake so no platform channel is
  /// touched.
  final Future<List<MediaDevice>> Function()? inputDevicesSource;

  /// Selects which microphone the platform captures from. Defaults to the
  /// LiveKit hardware layer; tests inject a fake.
  final Future<void> Function(MediaDevice device)? selectInputDeviceSource;

  /// Checks the current microphone permission status. Defaults to
  /// [Permission.microphone.status]; tests inject a fake to avoid platform
  /// channel calls.
  final Future<PermissionStatus> Function()? permissionStatusSource;

  /// Called when the user taps "Open Settings" for permanently denied
  /// permission. Defaults to [perm.openAppSettings]; tests inject a fake.
  final Future<void> Function()? openSettingsCallback;

  /// Simulates [Permission.microphone.request()]. Defaults to the real
  /// platform channel; tests inject a fake.
  final Future<PermissionStatus> Function()? permissionRequestSource;

  Room? _room;

  /// The current LiveKit room (if connected). Used by the recorder.
  Room? get room => _room;
  CancelListenFunc? _cancelEvents;
  StreamSubscription<LiveRoomStats>? _fallbackSub;
  StreamSubscription<List<MediaDevice>>? _deviceSub;
  int _roomId = 0;
  bool _canPublish = false;
  AppUser? _lastUser;
  bool _disposed = false;

  @override
  LiveVoiceState build() {
    ref.onDispose(() {
      _disposed = true;
      _cancelEvents?.call();
      _cancelEvents = null;
      _fallbackSub?.cancel();
      _fallbackSub = null;
      _deviceSub?.cancel();
      _deviceSub = null;
      final room = _room;
      _room = null;
      if (room != null) {
        room.disconnect();
        room.dispose();
      }
    });
    return const LiveVoiceState();
  }

  /// Enumerates every microphone connected to this device and keeps the
  /// list fresh as devices are plugged/unplugged. On platforms without
  /// enumeration (most mobile/web setups) this resolves to an empty list
  /// and the OS default microphone is used.
  Future<void> refreshInputDevices() async {
    try {
      final devices = await (inputDevicesSource?.call() ??
          Hardware.instance.audioInputs());
      if (_disposed) return;
      // Keep the previously selected device when it is still connected.
      final selectedId = state.selectedInputDevice?.deviceId;
      MediaDevice? selected;
      if (selectedId != null) {
        for (final d in devices) {
          if (d.deviceId == selectedId) {
            selected = d;
            break;
          }
        }
      }
      state = state.copyWith(
        inputDevices: devices,
        selectedInputDevice:
            selected ?? LiveVoiceState.clearInputDevice,
      );
      // Follow hotplug events so the picker stays accurate.
      if (inputDevicesSource == null) {
        _deviceSub ??= Hardware.instance.onDeviceChange.stream.listen((_) {
          if (!_disposed) refreshInputDevices();
        });
      }
    } catch (_) {
      // No platform enumeration support (mobile/web/tests) — use defaults.
      if (!_disposed) {
        state = state.copyWith(
          inputDevices: const <MediaDevice>[],
          selectedInputDevice: LiveVoiceState.clearInputDevice,
        );
      }
    }
  }

  /// Publishes with [device] (re-publishing the mic track if it is live, so
  /// the room hears the switch immediately). Only meaningful when the local
  /// participant can publish.
  Future<void> selectInputDevice(MediaDevice device) async {
    if (state.selectedInputDevice?.deviceId == device.deviceId) return;
    state = state.copyWith(selectedInputDevice: device);
    try {
      final select = selectInputDeviceSource;
      if (select != null) {
        await select(device);
      } else {
        await Hardware.instance.selectAudioInput(device);
      }
    } catch (_) {
      // Not supported on this platform — the deviceId in the capture
      // options below still pins the right track where enumeration works.
    }
    final room = _room;
    final local = room?.localParticipant;
    if (local == null || !state.micEnabled) return;
    try {
      // Restart the mic track on the chosen device.
      await local.setMicrophoneEnabled(false);
      await local.setMicrophoneEnabled(
        true,
        audioCaptureOptions: AudioCaptureOptions(deviceId: device.deviceId),
      );
    } catch (_) {
      // Keep the last known state — the next unmute applies the device.
    }
  }

  /// Joins the voice room for [roomId] (re-connects if the room changed).
  ///
  /// [canPublish] decides whether this participant publishes their mic
  /// (hosts / co-hosts / approved speakers) or only listens.
  Future<void> connect(
    int roomId, {
    required bool canPublish,
    required AppUser user,
  }) async {
    // Re-join only when the room *or the publish grant* changed — a listener
    // approved mid-stream must re-mint a publish-capable token.
    if (_roomId == roomId &&
        (_room != null || state.isSimulated) &&
        canPublish == _canPublish) {
      return;
    }
    await disconnect();
    final targetRoomId = roomId;
    _roomId = targetRoomId;
    _canPublish = canPublish;
    _lastUser = user;
    state = LiveVoiceState(
      status: LiveVoiceStatus.connecting,
      canPublish: canPublish,
    );

    // True when a newer connect/disconnect superseded this one mid-flight.
    bool stale() => _disposed || _roomId != targetRoomId;

    final client = SupabaseConfig.tryResolveClient();

    // Microphone permission is checked BEFORE the Supabase/LiveKit path
    // so the user gets immediate feedback even when no backend is
    // configured (demo mode, tests, offline).
    try {
      if (canPublish) {
        final micOk = await ensureMicPermission();
        if (stale()) return;
        if (!micOk) return; // state already set by ensureMicPermission
      }

      if (client == null) {
        if (SupabaseConfig.env.label == 'production' || kReleaseMode) {
          // Never present a successful simulated room in a production build.
          state = LiveVoiceState(
            status: LiveVoiceStatus.error,
            error: 'Live audio service is not configured.',
            micEnabled: false,
            canPublish: canPublish,
          );
          return;
        }
        await _simulateConnection(canPublish, stale: stale);
        return;
      }

      final uuid = await ref.read(liveRepositoryProvider).roomUuid(roomId);
      if (stale() || uuid == null) return;

      final token = await _fetchToken(uuid, canPublish: canPublish);
      if (stale()) return;

      final room = Room(
        roomOptions: const RoomOptions(
          adaptiveStream: true,
          dynacast: true,
        ),
      );
      _room = room;
      _cancelEvents = room.events.listen(_onRoomEvent);

      await room.connect(token.$1, token.$2);
      if (stale()) {
        room.disconnect();
        room.dispose();
        return;
      }

      // Enumerate the device's microphones before publishing so a chosen
      // device (if any) is applied to the published track.
      await refreshInputDevices();
      final selected = state.selectedInputDevice;
      if (stale()) {
        room.disconnect();
        room.dispose();
        return;
      }

      if (canPublish) {
        await room.localParticipant?.setMicrophoneEnabled(
          true,
          audioCaptureOptions: selected != null
              ? AudioCaptureOptions(deviceId: selected.deviceId)
              : null,
        );
      }

      state = LiveVoiceState(
        status: LiveVoiceStatus.connected,
        micEnabled: canPublish,
        canPublish: canPublish,
        speaking: _speakingFrom(room),
        connectionQuality: NetworkQuality.excellent,
        inputDevices: state.inputDevices,
        selectedInputDevice: state.selectedInputDevice,
      );
    } catch (e) {
      if (stale()) return;
      state = LiveVoiceState(
        status: LiveVoiceStatus.error,
        error: e.toString(),
        canPublish: canPublish,
      );
    }
  }

  /// Upgrades / downgrades the publish grant for the joined room (stage
  /// approved → publish on; demoted / left stage → publish off). Re-mints a
  /// token so LiveKit actually enforces the new permissions.
  ///
  /// When enabling publish, we always re-enter the connection flow so the
  /// microphone permission check runs (a listener promoted to speaker may
  /// not yet have granted microphone access).
  Future<void> setPublishEnabled(bool enabled) async {
    final user = _lastUser;
    if (user == null || _roomId == 0) return;
    if (state.canPublish == enabled) return;
    if (enabled) {
      // Force reconnection to trigger the mic permission check.
      final targetRoomId = _roomId;
      _roomId = 0; // ensures connect() won't early-return
      try {
        await connect(targetRoomId, canPublish: true, user: user);
      } catch (e) {
        // Restore room ID so subsequent calls don't target room 0.
        _roomId = targetRoomId;
        rethrow;
      }
    } else {
      final targetRoomId = _roomId;
      await connect(targetRoomId, canPublish: false, user: user);
    }
  }

  /// Leaves the current voice room and resets state.
  Future<void> disconnect() async {
    _cancelEvents?.call();
    _cancelEvents = null;
    _fallbackSub?.cancel();
    _fallbackSub = null;
    final room = _room;
    _room = null;
    if (room != null) {
      try {
        await room.disconnect();
      } catch (_) {
        // Best effort — the transport may already be gone.
      }
      room.dispose();
    }
    _roomId = 0;
    // Only write state when there was something to tear down — this keeps
    // idle disconnects (e.g. from a widget dispose) from tripping Riverpod's
    // "modify during build" guard.
    if (state.status != LiveVoiceStatus.idle ||
        state.micEnabled ||
        state.canPublish ||
        state.speaking.isNotEmpty) {
      state = const LiveVoiceState();
    }
  }

  /// Toggles the local microphone (hosts / speakers). When a specific mic
  /// device was chosen, unmuting re-publishes on that device.
  Future<void> setMicrophoneEnabled(bool enabled) async {
    final room = _room;
    final local = room?.localParticipant;
    if (local == null) {
      // Not connected (or simulated): mirror the flag, never touch
      // canPublish — a listener must not become publishable by accident.
      state = state.copyWith(micEnabled: enabled);
      return;
    }
    try {
      final selected = state.selectedInputDevice;
      await local.setMicrophoneEnabled(
        enabled,
        audioCaptureOptions: enabled && selected != null
            ? AudioCaptureOptions(deviceId: selected.deviceId)
            : null,
      );
      state = state.copyWith(micEnabled: enabled);
    } catch (_) {
      // Keep the last known state on failure.
    }
  }
  /// Checks the current microphone permission status and requests access
  /// only when the platform allows it. Returns `true` when the microphone
  /// can be used, `false` when it cannot (the state is updated with the
  /// appropriate error/flag).
  ///
  /// This is the single source of truth for the permission flow — used by
  /// [connect] (host entering a room) and [setPublishEnabled] (listener
  /// promoted to speaker via stage approval).
  @visibleForTesting
  Future<bool> ensureMicPermission() async {
    // 1. Check the current status without prompting the user.
    var status = permissionStatusSource != null
        ? await permissionStatusSource!()
        : await Permission.microphone.status;

    // Already granted — nothing to do.
    if (status.isGranted) {
      // Clear any stale permission-denied flags from a previous check.
      if (state.micPermanentlyDenied || state.micRestricted) {
        state = state.copyWith(
          status: LiveVoiceStatus.connecting,
          micPermanentlyDenied: false,
          micRestricted: false,
        );
      }
      return true;
    }

    // Permanently denied or restricted — the OS won't show a prompt.
    // Do NOT call request(); instead guide the user to Settings.
    if (status.isPermanentlyDenied) {
      state = state.copyWith(
        status: LiveVoiceStatus.error,
        error: 'microphone_denied',
        micPermanentlyDenied: true,
      );
      return false;
    }
    if (status.isRestricted) {
      state = state.copyWith(
        status: LiveVoiceStatus.error,
        error: 'microphone_denied',
        micRestricted: true,
      );
      return false;
    }

    // Permission not yet determined or previously denied but still
    // requestable — ask the OS.
    status = permissionRequestSource != null
        ? await permissionRequestSource!()
        : await Permission.microphone.request();
    if (status.isGranted) return true;

    // Denied after request. On Android this may still become permanently
    // denied on a subsequent attempt — check once more so the UI can
    // present the right guidance.
    if (status.isPermanentlyDenied) {
      state = state.copyWith(
        status: LiveVoiceStatus.error,
        error: 'microphone_denied',
        micPermanentlyDenied: true,
      );
    } else if (status.isRestricted) {
      state = state.copyWith(
        status: LiveVoiceStatus.error,
        error: 'microphone_denied',
        micRestricted: true,
      );
    } else {
      state = LiveVoiceState(
        status: LiveVoiceStatus.error,
        error: 'microphone_denied',
        canPublish: state.canPublish,
      );
    }
    return false;
  }

  /// Opens the application's system settings so the user can manually
  /// enable microphone permission. When the user returns to the app the
  /// next [setPublishEnabled] or [connect] call will re-check the status.
  Future<void> openSettings() async {
    if (openSettingsCallback != null) {
      await openSettingsCallback!();
    } else {
      await openAppSettings();
    }
  }

  Future<(String, String)> _fetchToken(
    String roomUuid, {
    required bool canPublish,
  }) async {
    final client = SupabaseConfig.tryResolveClient();
    if (client == null) {
      throw StateError('Supabase not available');
    }
    final res = await client.functions.invoke('livekit-token', body: {
      'roomName': roomUuid,
      'canPublish': canPublish,
    });
    final data = (res.data as Map?)?.cast<String, dynamic>() ?? const {};
    final token = data['token'] as String?;
    final url = (data['url'] as String?) ?? LiveKitConfig.url;
    if (token == null || token.isEmpty) {
      throw StateError((data['error'] as String?) ?? 'Could not get a token');
    }
    return (url, token);
  }

  /// Demo / test fallback: pretend the room joined after a short delay.
  Future<void> _simulateConnection(bool canPublish, {required bool Function() stale}) async {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    if (stale()) return;
    state = LiveVoiceState(
      status: LiveVoiceStatus.connected,
      micEnabled: canPublish,
      canPublish: canPublish,
      speaking: const {},
      isSimulated: true,
    );
  }

  Set<String> _speakingFrom(Room room) =>
      room.activeSpeakers.map((p) => p.identity).toSet();

  NetworkQuality _qualityFrom(ConnectionQuality q) => switch (q) {
        ConnectionQuality.excellent => NetworkQuality.excellent,
        ConnectionQuality.good => NetworkQuality.good,
        ConnectionQuality.poor => NetworkQuality.fair,
        _ => NetworkQuality.poor,
      };

  void _onRoomEvent(RoomEvent event) {
    if (_disposed) return;
    switch (event) {
      case ActiveSpeakersChangedEvent _:
        state = state.copyWith(speaking: _speakingFrom(_room!));
      case ParticipantConnectionQualityUpdatedEvent e:
        if (e.participant.identity ==
            _room?.localParticipant?.identity) {
          state = state.copyWith(
            connectionQuality: _qualityFrom(e.connectionQuality),
          );
        }
      case RoomReconnectingEvent _:
        // Preserve canPublish and mic state during reconnect — the user
        // should not lose their publish grant or mic setting.
        state = state.copyWith(status: LiveVoiceStatus.connecting);
      case RoomReconnectedEvent _:
        state = state.copyWith(status: LiveVoiceStatus.connected);
      case RoomDisconnectedEvent _:
        if (!_disposed) state = const LiveVoiceState();
      default:
        break;
    }
  }
}

/// Voice transport for the currently joined live room.
final liveVoiceProvider =
    NotifierProvider<LiveVoiceNotifier, LiveVoiceState>(LiveVoiceNotifier.new);
