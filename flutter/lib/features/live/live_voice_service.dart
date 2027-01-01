import 'dart:async';

import 'package:flutter/foundation.dart'
    show debugPrint, kIsWeb, kReleaseMode, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;

import '../../core/config/livekit_config.dart';
import '../../core/config/supabase_config.dart';
import '../../core/services/app_user.dart';
import '../../repositories/live_repository.dart';
import '_live_audio_volume_native.dart'
    if (dart.library.js_interop) '_live_audio_volume_web.dart'
    as audio_volume;
import 'live_background_audio_publisher.dart';
import 'live_data.dart';
import 'live_microphone_recovery_gate.dart';

const _microphonePermissionError =
    'Microphone access failed. Please allow microphone access and try again.';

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
    this.remoteAudioPlaying = false,
    this.remoteAudioFailed = false,
    this.needsAudioUnlock = false,
    this.localAudioPublished = false,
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

  /// True once at least one remote audio track has been received AND browser
  /// playback has started (autoplay unlocked). A connected room without
  /// audible remote audio is NOT a successful live session.
  final bool remoteAudioPlaying;

  /// True when a remote audio track subscription failed (LiveKit reported a
  /// subscription exception or the track never arrived). Surfaces a real
  /// error instead of a silent dead room.
  final bool remoteAudioFailed;

  /// True when browser autoplay policy blocked remote audio playback and the
  /// listener must tap "Enable audio" to unlock it.
  final bool needsAudioUnlock;

  /// Real local-audio publication state, derived from LiveKit's publication
  /// objects — not an optimistic flag set after `setMicrophoneEnabled`.
  final bool localAudioPublished;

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

  /// Whether the transport is truly ready for the requested publish role.
  ///
  /// A connected LiveKit session and a publish grant do not prove that the
  /// microphone track is enabled and published. Real rooms must have a live
  /// local audio publication before stage synchronization can be considered
  /// complete. Simulated test/demo sessions have no physical track by design.
  bool isReadyForPublishRole(
    bool enabled, {
    required bool hasRoom,
    bool microphoneRequested = true,
  }) {
    if (status != LiveVoiceStatus.connected || canPublish != enabled) {
      return false;
    }
    if (isSimulated) return true;
    if (!hasRoom) return false;
    return enabled && microphoneRequested
        ? micEnabled && localAudioPublished
        : !micEnabled;
  }

  bool get microphoneBlocked => micRestricted || micPermanentlyDenied ||
      (error?.startsWith('Microphone access') ?? false);

  bool showAudioRecovery({
    required bool closing,
    required bool host,
    required bool retryPending,
    required bool failedAttempt,
  }) {
    if (closing || status == LiveVoiceStatus.connecting) return false;
    if (status == LiveVoiceStatus.connected) {
      // A listener join can throw before replacing an earlier room's state.
      // Keep recovery available unless there is evidence of active audio.
      return !host && failedAttempt && !needsAudioUnlock &&
          !localAudioPublished && !remoteAudioPlaying;
    }
    if (microphoneBlocked) return true;
    if (localAudioPublished || remoteAudioPlaying) return false;
    if (host && retryPending) return false;
    return status == LiveVoiceStatus.error || failedAttempt;
  }

  /// Sentinel for [copyWith] to explicitly clear [selectedInputDevice] back
  /// to null (a plain null argument would be ignored by the `??` fallback).
  static const MediaDevice clearInputDevice = MediaDevice('', '', '', null);

  /// Sentinel for [copyWith] to explicitly clear [error] back to null.
  static const String clearError = '\u0000';

  /// Clears every remote-audio flag (used on disconnect and reconnect).
  static const bool resetRemoteAudio = false;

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
    bool? remoteAudioPlaying,
    bool? remoteAudioFailed,
    bool? needsAudioUnlock,
    bool? localAudioPublished,
  }) {
    return LiveVoiceState(
      status: status ?? this.status,
      error: error == clearError ? null : (error ?? this.error),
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
      remoteAudioPlaying: remoteAudioPlaying ?? this.remoteAudioPlaying,
      remoteAudioFailed: remoteAudioFailed ?? this.remoteAudioFailed,
      needsAudioUnlock: needsAudioUnlock ?? this.needsAudioUnlock,
      localAudioPublished: localAudioPublished ?? this.localAudioPublished,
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
  final _stageCaptions = StreamController<String>.broadcast();
  Stream<String> get stageCaptions => _stageCaptions.stream;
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
  Timer? _micHealthTimer;
  int _roomId = 0;
  int _speakerVolumeRoomId = 0;
  final Map<String, double> _speakerVolumes = {};
  bool _canPublish = false;
  int? _interruptedRoom;
  int? _replacedRoom;
  bool sessionReplaced(int id) => _replacedRoom == id;

  static bool canResumeTransport(DisconnectReason? reason) => switch (reason) {
    DisconnectReason.connectionTimeout ||
    DisconnectReason.joinFailure ||
    DisconnectReason.serverShutdown ||
    DisconnectReason.migration ||
    DisconnectReason.disconnected ||
    DisconnectReason.signalClose ||
    DisconnectReason.reconnectAttemptsExceeded ||
    DisconnectReason.stateMismatch ||
    DisconnectReason.signalingConnectionFailure => true,
    _ => false,
  };

  bool listenerTransportInterrupted(int roomId) =>
      _interruptedRoom == roomId;
  AppUser? _lastUser;
  bool _disposed = false;

  // Serialize in-flight room connections. A widget can request connect from
  // several rebuilds before disconnect/token mint completes; without this
  // guard those calls race and can tear down a promoted speaker's microphone.
  Future<void>? _connectFuture;
  int? _pendingConnectRoomId;
  bool? _pendingConnectCanPublish;
  int _connectGeneration = 0;

  /// User's explicit mic intent — survives LiveKit track events so a muted
  /// mic is never force-unpublished-and-republished by the health check.
  // Browser reload must never turn a previously muted mic on. The user
  // can unmute using the usual stage control after reauthorization.
  int? _muteOnResumeRoom;
  void muteOnResume(int roomId) => _muteOnResumeRoom = roomId;
  bool _userMicEnabled = true;
  final _microphoneRecoveryGate = LiveMicrophoneRecoveryGate();

  /// Optional crowded-room preset. Disables AGC's amplification of quiet
  /// distant voices while keeping noise suppression and echo cancellation.
  /// It cannot completely separate simultaneous human speakers.
  bool _reduceDistantVoices = false;
  bool get reduceDistantVoices => _reduceDistantVoices;

  /// Background audio publisher for publishing music to the LiveKit room.
  BackgroundAudioPublisher? _bgAudioPublisher;

  @override
  LiveVoiceState build() {
    ref.onDispose(() {
      _disposed = true;
      audio_volume.releaseLiveAudioSession();
      _stageCaptions.close();
      _cancelEvents?.call();
      _cancelEvents = null;
      _fallbackSub?.cancel();
      _fallbackSub = null;
      _deviceSub?.cancel();
      _deviceSub = null;
      _micHealthTimer?.cancel();
      _micHealthTimer = null;
      _bgAudioPublisher?.dispose();
      _bgAudioPublisher = null;
      final room = _room;
      _room = null;
      if (room != null) {
        room.disconnect();
        room.dispose();
      }
    });
    _bgAudioPublisher = ref.read(backgroundAudioPublisherProvider);
    return const LiveVoiceState();
  }

  /// A hidden browser tab can defer device enumeration until it becomes
  /// visible. A default microphone needs no device ID. Only wait when we
  /// need to validate a specific selection before publishing.
  @visibleForTesting
  Future<MediaDevice?> prepareMicrophoneInput() async {
    if (state.selectedInputDevice == null) {
      unawaited(refreshInputDevices());
      return null;
    }
    await refreshInputDevices();
    return _disposed ? null : state.selectedInputDevice;
  }

  /// Enumerates every microphone connected to this device and keeps the
  /// list fresh as devices are plugged/unplugged. On platforms without
  /// enumeration (most mobile/web setups) this resolves to an empty list
  /// and the OS default microphone is used.
  Future<void> refreshInputDevices() async {
    try {
      final devices =
          await (inputDevicesSource?.call() ?? Hardware.instance.audioInputs());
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
        selectedInputDevice: selected ?? LiveVoiceState.clearInputDevice,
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
        audioCaptureOptions: _audioCaptureOptions(device.deviceId),
      );
    } catch (_) {
      // Keep the last known state — the next unmute applies the device.
    }
  }

  /// Uses explicit voice-processing settings for clearer speech and to reduce
  /// acoustic feedback when devices are in the same room. Platform support can
  /// vary, but LiveKit applies the supported echo/noise/gain controls.
  AudioCaptureOptions _audioCaptureOptions([String? deviceId]) =>
      AudioCaptureOptions(
        deviceId: deviceId,
        echoCancellation: true,
        noiseSuppression: true,
        autoGainControl: !_reduceDistantVoices,
        highPassFilter: true,
        typingNoiseDetection: true,
      );

  /// Optional microphone profile for noisy or shared spaces.
  ///
  /// Recreate only the local published mic track so the new capture
  /// constraints take effect; keep LiveKit connection, other speakers,
  /// background music and room recording untouched. If re-publish fails,
  /// restore the previous profile and attempt to recover the mic.
  Future<void> setReduceDistantVoices(bool enabled) async {
    if (_reduceDistantVoices == enabled) return;
    final previous = _reduceDistantVoices;
    _reduceDistantVoices = enabled;
    final room = _room;
    final local = room?.localParticipant;
    if (room == null ||
        local == null ||
        !state.canPublish ||
        !state.micEnabled) {
      state = state.copyWith(error: LiveVoiceState.clearError);
      return;
    }
    final deviceId = state.selectedInputDevice?.deviceId;
    try {
      await local.setMicrophoneEnabled(false);
      await local.setMicrophoneEnabled(
        true,
        audioCaptureOptions: _audioCaptureOptions(deviceId),
      );
      final published = _localAudioPublished(room, state.canPublish);
      if (!published) {
        throw StateError(
          'Microphone did not re-publish after changing audio profile.',
        );
      }
      state = state.copyWith(
        micEnabled: published,
        localAudioPublished: published,
        error: LiveVoiceState.clearError,
      );
    } catch (error) {
      _reduceDistantVoices = previous;
      _log('background voice reduction could not be applied: $error');
      try {
        await local.setMicrophoneEnabled(
          true,
          audioCaptureOptions: _audioCaptureOptions(deviceId),
        );
      } catch (recoveryError) {
        _log('mic processing rollback failed: $recoveryError');
      }
      final published = _localAudioPublished(room, state.canPublish);
      state = state.copyWith(
        micEnabled: published,
        localAudioPublished: published,
        error: 'Could not change microphone sensitivity. Check your mic and retry.',
      );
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
    bool forceReconnect = false,
  }) {
    final pending = _connectFuture;
    if (pending != null &&
        _pendingConnectRoomId == roomId &&
        _pendingConnectCanPublish == canPublish) {
      return pending;
    }

    if (!forceReconnect &&
        _roomId == roomId &&
        canPublish == _canPublish &&
        (state.isSimulated ||
            (state.status == LiveVoiceStatus.connected && _room != null))) {
      return Future<void>.value();
    }

    _replacedRoom = null;
    if (_interruptedRoom != roomId) {
      _interruptedRoom = null;
    }
    final generation = ++_connectGeneration;
    if (_speakerVolumeRoomId != roomId) {
      _speakerVolumeRoomId = roomId;
      _speakerVolumes.clear();
    }
    _pendingConnectRoomId = roomId;
    _pendingConnectCanPublish = canPublish;
    late final Future<void> future;
    future =
        _connectInternal(
          roomId,
          canPublish: canPublish,
          user: user,
          generation: generation,
        ).whenComplete(() {
          if (identical(_connectFuture, future)) {
            _connectFuture = null;
            _pendingConnectRoomId = null;
            _pendingConnectCanPublish = null;
          }
        });
    _connectFuture = future;
    return future;
  }

  Future<void> _connectInternal(
    int roomId, {
    required bool canPublish,
    required AppUser user,
    required int generation,
  }) async {
    // A transport retry must never unmute a host who muted earlier.
    final publishMic = canPublish && _muteOnResumeRoom != roomId &&
        (_roomId != roomId || !_canPublish || _userMicEnabled);
    if (canPublish || _muteOnResumeRoom != roomId) _muteOnResumeRoom = null;
    // A newer connection request supersedes this attempt. Disconnect the
    // old transport without invalidating the generation owned by this call.
    await _disconnectCurrent(
      invalidatePending: false,
      expectedGeneration: generation,
    );
    if (_disposed || generation != _connectGeneration) return;
    final targetRoomId = roomId;
    _roomId = targetRoomId;
    _canPublish = canPublish;
    _userMicEnabled = publishMic;
    _lastUser = user;
    state = LiveVoiceState(
      status: LiveVoiceStatus.connecting,
      canPublish: canPublish,
    );

    // True when a newer connect/disconnect superseded this one mid-flight.
    bool stale() =>
        _disposed ||
        _roomId != targetRoomId ||
        generation != _connectGeneration;

    final client = SupabaseConfig.tryResolveClient();

    // Run mic permission (native only) and UUID fetch in parallel —
    // both are independent network/platform calls.
    Future<bool> micFuture = Future.value(true);
    if (publishMic && !kIsWeb) {
      micFuture = ensureMicPermission().catchError((e) {
        _log('mic permission check failed: $e');
        return false;
      });
    }
    final uuidFuture = client != null
        ? ref.read(liveRepositoryProvider).roomUuid(roomId)
        : Future<String?>.value(null);

    try {
      final results = await Future.wait([
        micFuture,
        uuidFuture.timeout(const Duration(seconds: 8)),
      ]);
      final micOk = results[0] as bool;
      final uuid = results[1] as String?;

      if (stale()) return;

      if (!micOk) {
        state = state.copyWith(
          status: LiveVoiceStatus.error,
          error:
              'Microphone access failed. Please allow microphone access '
              'and try again.',
          canPublish: canPublish,
          micEnabled: false,
        );
        return;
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

      if (uuid == null) {
        _interruptedRoom = null;
        _fail('Live room not found. It may have already ended.');
        return;
      }

      final token = await _fetchToken(
        uuid,
        canPublish: canPublish,
      ).timeout(const Duration(seconds: 8));
      if (stale()) return;
      _log(
        'connecting url=${_sanitizeUrl(token.$1)} room=$uuid '
        'identity=${user.id} canPublish=$canPublish',
      );

      late final Room room;
      try {
        room = await _openVoiceRoom(token);
      } on MediaConnectException {
        if (stale()) return;
        _log('Media connection failed; retrying through the LiveKit relay.');
        room = await _openVoiceRoom(
          token,
          options: const ConnectOptions(
            rtcConfiguration: RTCConfiguration(
              iceTransportPolicy: RTCIceTransportPolicy.relay,
            ),
          ),
        );
      }
      if (stale()) return;

      if (publishMic) {
        final selected = await prepareMicrophoneInput();
        if (stale()) return;
        try {
          final local = room.localParticipant;
          if (local == null) {
            throw StateError('LiveKit local participant is unavailable.');
          }
          await local.setMicrophoneEnabled(
            true,
            audioCaptureOptions: _audioCaptureOptions(selected?.deviceId),
          );
          // Publication can appear after the platform microphone future resolves.
          for (var i = 0; i < 10 && !_localAudioPublished(room, canPublish); i++) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            if (stale()) return;
          }
          if (!_localAudioPublished(room, canPublish)) {
            throw StateError('LiveKit did not publish the microphone track.');
          }
        } catch (e) {
          _log('mic publish failed: $e');
          if (stale()) return;
          state = LiveVoiceState(
            status: LiveVoiceStatus.error,
            error: kIsWeb
                ? 'Microphone access failed. Please allow microphone access '
                      'in your browser and try again.'
                : 'Microphone access failed. Please allow microphone access '
                      'and try again.',
            canPublish: canPublish,
          );
          await _closeVoiceRoom(room);
          return;
        }
      }
      if (stale()) return;

      // Browser autoplay policy: remote audio elements may start paused. If
      // playback is blocked, flip needsAudioUnlock so the UI shows an
      // explicit "Enable audio" control instead of a silently dead room.
      final hasRemoteAudio = _hasRemoteAudioTrack(room);
      if (hasRemoteAudio && !room.canPlaybackAudio) {
        // Browser autoplay is independent of the microphone and transport.
        unawaited(unlockAudio());
      }
      if (stale()) return;

      _interruptedRoom = null;
      state = LiveVoiceState(
        status: LiveVoiceStatus.connected,
        micEnabled: publishMic,
        canPublish: canPublish,
        speaking: _speakingFrom(room),
        connectionQuality: NetworkQuality.excellent,
        inputDevices: state.inputDevices,
        selectedInputDevice: state.selectedInputDevice,
        localAudioPublished: _localAudioPublished(room, canPublish),
        remoteAudioPlaying: hasRemoteAudio && room.canPlaybackAudio,
        needsAudioUnlock: hasRemoteAudio && !room.canPlaybackAudio,
      );
      _userMicEnabled = publishMic;
      for (final entry in _speakerVolumes.entries) {
        _applySpeakerVolume(room, entry.key, entry.value);
      }
      _log(
        'connected room=$uuid publish=$_localAudioPublished(room, canPublish) '
        'remoteAudio=$hasRemoteAudio playback=${room.canPlaybackAudio} '
        'remotes=${room.remoteParticipants.length}',
      );

      // Start microphone health check: ensure the mic track stays published.
      // On web, browsers may stop silent tracks or suspend audio context.
      if (canPublish) {
        _micHealthTimer?.cancel();
        _micHealthTimer = Timer.periodic(const Duration(seconds: 10), (_) {
          if (_disposed || _room == null) {
            _micHealthTimer?.cancel();
            return;
          }
          final published = _localAudioPublished(_room!, true);
          if (!published && _userMicEnabled && state.status == LiveVoiceStatus.connected) {
            _log('Mic track lost — attempting to re-publish');
            _republishMicrophone();
          }
          // Also resume audio context if suspended (browser autoplay policy).
          if (kIsWeb && !_room!.canPlaybackAudio) {
            unawaited(unlockAudio());
          }
        });
      }
    } catch (e) {
      if (stale()) return;
      if (e is MediaConnectException || e is TimeoutException ||
          (e is FunctionException && (e.status >= 500 || e.status == 429))) {
        _interruptedRoom = roomId;
      }
      if (e is FunctionException &&
          const {401, 403, 404, 410}.contains(e.status)) {
        _interruptedRoom = null;
      }
      _log('connect failed: $e');
      state = LiveVoiceState(
        status: LiveVoiceStatus.error,
        error: _voiceErrorMessage(e),
        canPublish: canPublish,
      );
    }
  }

  Future<Room> _openVoiceRoom(
    (String, String) token, {
    ConnectOptions options = const ConnectOptions(),
  }) async {
    final room = Room(
      roomOptions: const RoomOptions(adaptiveStream: true, dynacast: true),
    );
    _room = room;
    var joined = false;
    _cancelEvents = room.events.listen((event) {
      if (!identical(_room, room)) return;
      if (event is RoomDisconnectedEvent && !joined) return;
      _onRoomEvent(event);
    });
    try {
      await room.connect(token.$1, token.$2, connectOptions: options);
      joined = true;
      if (identical(_room, room)) {
        audio_volume.configureLiveAudioSession(publishing: _canPublish);
      }
      return room;
    } catch (_) {
      await _closeVoiceRoom(room);
      rethrow;
    }
  }

  String _voiceErrorMessage(Object error) {
    if (error is MediaConnectException) {
      return 'Could not connect to live audio. Check your network and try again.';
    }
    return 'Audio could not connect. Please try again.';
  }

  /// Sets the friendly end-state after a late async failure inside connect.
  void _fail(String message) {
    state = LiveVoiceState(
      status: LiveVoiceStatus.error,
      error: message,
      canPublish: _canPublish,
    );
  }

  // The server recorder can hear published tracks even if this browser
  // requires a gesture to play them locally.
  bool hasRecordingSource(int roomId) {
    final active = _room;
    if (_roomId != roomId || active == null) return false;
    return _localAudioPublished(active, _canPublish) ||
        active.remoteParticipants.values.any((p) =>
            p.audioTrackPublications.any((track) => !track.muted));
  }

  Future<bool> waitForRecordingSource(int roomId) async {
    final pending = _connectFuture;
    if (pending != null && _pendingConnectRoomId == roomId) {
      try {
        await pending.timeout(const Duration(seconds: 8));
      } catch (_) {
        return false;
      }
    }
    return !_disposed && hasRecordingSource(roomId);
  }

  /// Whether at least one remote participant is publishing audio.
  bool _hasRemoteAudioTrack(Room room) {
    for (final p in room.remoteParticipants.values) {
      for (final pub in p.audioTrackPublications) {
        if (pub.subscribed && pub.track != null) return true;
      }
    }
    return false;
  }

  /// Real publication state from LiveKit publication objects — an optimistic
  /// `micEnabled` flag must never stand in for an actual published track.
  bool _localAudioPublished(Room room, bool canPublish) {
    if (!canPublish) return false;
    final pubs = room.localParticipant?.audioTrackPublications ?? const [];
    return pubs.any((p) => p.source == TrackSource.microphone &&
        p.track != null && p.track!.mediaStreamTrack.enabled && !p.muted);
  }

  /// Attempts to re-publish the microphone track if it was lost.
  /// Called by the periodic health check on web when the track is detected as lost.
  Future<void> _republishMicrophone() async {
    final room = _room;
    final local = room?.localParticipant;
    if (room == null || local == null || _disposed || !state.canPublish) return;
    // Respect the user's explicit mute — never force-unpublish-and-republish
    // a mic the host intentionally turned off.
    if (!_userMicEnabled) return;
    await _microphoneRecoveryGate.run(room, () async {
      try {
        final selected = state.selectedInputDevice;
        await local.setMicrophoneEnabled(
          true,
          audioCaptureOptions: _audioCaptureOptions(selected?.deviceId),
        );
        if (_disposed || !identical(_room,room) || !state.canPublish) return;
        if (!_userMicEnabled) {
          await local.setMicrophoneEnabled(false);
          return;
        }
        final published = _localAudioPublished(room, true);
        state = state.copyWith(micEnabled: published, localAudioPublished: published);
      } catch (e) {
        _log('Failed to re-publish microphone: $e');
      }
    });
  }

  /// Production-safe diagnostics: never logs tokens or secrets.
  void _log(String message) {
    debugPrint('[live_voice] $message');
  }

  /// Strips query parameters (they can carry access tokens in some setups).
  String _sanitizeUrl(String url) {
    final q = url.indexOf('?');
    return q == -1 ? url : url.substring(0, q);
  }

  /// Test hook: forces [LiveVoiceState.needsAudioUnlock] so widget tests can
  /// exercise the unlock banner without a real browser autoplay block.
  void debugForceAudioUnlockNeeded() {
    state = state.copyWith(needsAudioUnlock: true);
  }

  /// Unlocks remote-audio playback after the browser blocked autoplay. Must
  /// be invoked from a user gesture (the "Enable audio" button).
  Future<void> unlockAudio() async {
    final room = _room;
    if (room == null) {
      state = state.copyWith(
        remoteAudioPlaying: false,
        needsAudioUnlock: false,
      );
      return;
    }
    try {
      await room.startAudio();
      if (_disposed || !identical(room, _room)) return;
      final hasRemoteAudio = _hasRemoteAudioTrack(room);
      final audioPlaying = hasRemoteAudio && room.canPlaybackAudio;
      state = state.copyWith(
        remoteAudioPlaying: audioPlaying,
        needsAudioUnlock: hasRemoteAudio && !room.canPlaybackAudio,
        remoteAudioFailed: false,
      );
      if (hasRemoteAudio && !audioPlaying) {
        _log('Audio unlock requested but LiveKit playback is not active');
      }
    } catch (e) {
      if (_disposed || !identical(room, _room)) return;
      _log('unlockAudio failed: $e');
      final hasRemote = _hasRemoteAudioTrack(room);
      state = state.copyWith(
        remoteAudioPlaying: hasRemote && room.canPlaybackAudio,
        needsAudioUnlock: hasRemote && !room.canPlaybackAudio,
        remoteAudioFailed: false,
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
  bool isReadyForPublishRole(bool enabled) => state.isReadyForPublishRole(
    enabled,
    hasRoom: _room != null,
    microphoneRequested: _userMicEnabled,
  );

  Future<void> setPublishEnabled(bool enabled) async {
    final user = _lastUser;
    if (user == null || _roomId == 0) return;
    // A failed connection can retain the requested canPublish value even
    // though no LiveKit room or microphone track is active. Only skip this
    // operation when the transport is genuinely connected in the requested
    // role; otherwise allow the stage transition to retry the connection.
    if (isReadyForPublishRole(enabled)) {
      return;
    }
    if (enabled) {
      // Force reconnection to trigger the mic permission check and repair a
      // missing local track without mutating the room ID used by concurrent
      // stage updates.
      final targetRoomId = _roomId;
      await connect(
        targetRoomId,
        canPublish: true,
        user: user,
        forceReconnect: true,
      );
    } else {
      final targetRoomId = _roomId;
      await connect(targetRoomId, canPublish: false, user: user);
    }
  }

  /// Leaves the current voice room and resets state.
  Future<void> disconnect() => _disconnectCurrent(invalidatePending: true);

  Future<void> disconnectRoom(int roomId) {
    if (!ref.mounted || (_pendingConnectRoomId ?? _roomId) != roomId) {
      return Future<void>.value();
    }
    return disconnect();
  }

  Future<void> _closeVoiceRoom(Room room) async {
    if (!identical(_room, room)) return;
    _room = null;
    audio_volume.releaseLiveAudioSession();
    _micHealthTimer?.cancel();
    _micHealthTimer = null;
    _cancelEvents?.call();
    _cancelEvents = null;
    try {
      await room.disconnect();
    } catch (_) {
      // The transport may already be gone.
    }
    await room.dispose();
  }

  Future<void> _disconnectCurrent({
    required bool invalidatePending,
    int? expectedGeneration,
  }) async {
    if (invalidatePending) {
      _muteOnResumeRoom = null;
      _replacedRoom = null;
      _interruptedRoom = null;
      _connectGeneration++;
      _speakerVolumes.clear();
      _speakerVolumeRoomId = 0;
      _connectFuture = null;
      _pendingConnectRoomId = null;
      _pendingConnectCanPublish = null;
    }
    final disconnectGeneration = expectedGeneration ?? _connectGeneration;
    _fallbackSub?.cancel();
    _fallbackSub = null;
    final room = _room;
    if (room != null) await _closeVoiceRoom(room);
    // A newer connection may have started while this transport was closing.
    // Never let an older disconnect reset the newer room's state.
    if (disconnectGeneration != _connectGeneration) return;
    // Stop background audio on disconnect
    await _bgAudioPublisher?.stopPlaying();
    if (disconnectGeneration != _connectGeneration) return;
    _roomId = 0;
    _userMicEnabled = true;
    // Only write state when there was something to tear down — this keeps
    // idle disconnects (e.g. from a widget dispose) from tripping Riverpod's
    // "modify during build" guard.
    if (ref.mounted &&
        (state.status != LiveVoiceStatus.idle ||
            state.micEnabled ||
            state.canPublish ||
            state.speaking.isNotEmpty)) {
      state = const LiveVoiceState();
    }
  }

  /// Attempts to publish background audio to the LiveKit room.
  /// The installed Flutter SDK currently has no supported custom audio-source
  /// API, so this returns false until a compatible mixer is implemented.
  Future<bool> startBackgroundAudio({
    required String url,
    double volume = 1.0,
    bool loop = true,
  }) async {
    final room = _room;
    if (room == null) {
      debugPrint(
        '[bg_audio] Cannot start background audio: not connected to room',
      );
      return false;
    }
    final publisher = _bgAudioPublisher;
    if (publisher == null) {
      debugPrint('[bg_audio] No background audio publisher available');
      return false;
    }
    return publisher.startPlaying(url, volume: volume, loop: loop);
  }

  /// Stops background audio playback.
  Future<void> stopBackgroundAudio() async {
    final publisher = _bgAudioPublisher;
    if (publisher != null) {
      await publisher.stopPlaying();
    }
  }

  /// Sets the background audio playback volume (0.0–1.0).
  Future<void> setBackgroundAudioVolume(double volume) async {
    final publisher = _bgAudioPublisher;
    if (publisher != null) {
      await publisher.setVolume(volume);
    }
  }

  /// Pauses background audio playback.
  Future<void> pauseBackgroundAudio() async {
    final publisher = _bgAudioPublisher;
    if (publisher != null) {
      await publisher.pause();
    }
  }

  /// Resumes background audio playback.
  Future<void> resumeBackgroundAudio() async {
    final publisher = _bgAudioPublisher;
    if (publisher != null) {
      await publisher.resume();
    }
  }

  /// Whether background audio is currently playing.
  bool get isBackgroundAudioPublishing => _bgAudioPublisher?.isPlaying ?? false;

  /// Current background audio volume.
  double get backgroundAudioVolume => _bgAudioPublisher?.volume ?? 1.0;

  /// Whether background audio is paused.
  bool get isBackgroundAudioPaused => _bgAudioPublisher?.isPaused ?? false;

  /// Stream of background audio publishing state changes.
  Stream<BackgroundAudioState> get backgroundAudioStateStream =>
      _bgAudioPublisher?.stateStream ??
      const Stream<BackgroundAudioState>.empty();

  bool get speakerVolumeSupported => audio_volume.speakerVolumeSupported;

  /// Changes a speaker's level (0.0–1.0) in the current device's playback mix.
  void setSpeakerVolume(String identity, double volume) {
    if (!volume.isFinite || _speakerVolumeRoomId == 0) return;
    final clamped = volume.clamp(0.0, 1.0);
    _speakerVolumes[identity] = clamped;
    final room = _room;
    if (room != null) _applySpeakerVolume(room, identity, clamped);
  }

  double speakerVolume(String identity) => _speakerVolumes[identity] ?? 1;

  void _applySpeakerVolume(Room room, String identity, double volume) {
    final participant = room.remoteParticipants[identity];
    if (participant == null) return;
    for (final publication in participant.audioTrackPublications) {
      final track = publication.track;
      if (track != null) audio_volume.setAudioTrackVolume(track, volume);
    }
  }

  /// Toggles the local microphone (hosts / speakers). When a specific mic
  /// device was chosen, unmuting re-publishes on that device. State is
  /// re-derived from the real publication objects — LiveKit also emits
  /// TrackMuted/TrackUnmuted events which converge on the same value.
  Future<void> setMicrophoneEnabled(bool enabled) async {
    final room = _room;
    final local = room?.localParticipant;
    if (room == null || local == null) {
      if (!enabled) {
        _userMicEnabled = false;
        state = state.copyWith(
          micEnabled: false,
          localAudioPublished: false,
          error: LiveVoiceState.clearError,
        );
        return;
      }

      _userMicEnabled = false;
      final error = state.canPublish
          ? 'Live audio is not connected. Rejoin the room before turning on your microphone.'
          : 'You need stage approval before turning on your microphone.';
      state = state.copyWith(
        micEnabled: false,
        localAudioPublished: false,
        error: error,
      );
      _log(
        'microphone enable rejected without a publish-capable room connection',
      );
      return;
    }
    if (enabled && !state.canPublish) {
      _userMicEnabled = false;
      try {
        await local.setMicrophoneEnabled(false);
      } catch (e) {
        _log('unauthorized microphone disable failed: $e');
      }
      state = state.copyWith(
        micEnabled: false,
        localAudioPublished: false,
        error: 'You need stage approval before turning on your microphone.',
      );
      return;
    }
    _userMicEnabled = enabled;
    try {
      final selected = state.selectedInputDevice;
      await local.setMicrophoneEnabled(
        enabled,
        // Always request browser/OS voice processing, even when the user has
        // not explicitly selected an input device. Without this, the first
        // stage publication could bypass echo cancellation and noise control.
        audioCaptureOptions: enabled
            ? _audioCaptureOptions(selected?.deviceId)
            : null,
      );
      if (_disposed || !identical(room, _room)) return;
      final published = _localAudioPublished(room, state.canPublish);
      state = state.copyWith(
        micEnabled: published,
        localAudioPublished: published,
        error: LiveVoiceState.clearError,
      );
    } catch (e) {
      _log('setMicrophoneEnabled($enabled) failed: $e');
      if (_disposed || !identical(room, _room)) return;
      final published = _localAudioPublished(room, state.canPublish);
      state = state.copyWith(
        micEnabled: published,
        localAudioPublished: published,
        error: enabled
            ? 'Your microphone could not be turned on. Please try again.'
            : LiveVoiceState.clearError,
      );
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
        error: _microphonePermissionError,
        micPermanentlyDenied: true,
      );
      return false;
    }
    if (status.isRestricted) {
      state = state.copyWith(
        status: LiveVoiceStatus.error,
        error: _microphonePermissionError,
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
        error: _microphonePermissionError,
        micPermanentlyDenied: true,
      );
    } else if (status.isRestricted) {
      state = state.copyWith(
        status: LiveVoiceStatus.error,
        error: _microphonePermissionError,
        micRestricted: true,
      );
    } else {
      state = LiveVoiceState(
        status: LiveVoiceStatus.error,
        error: _microphonePermissionError,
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
    final res = await client.functions.invoke(
      'livekit-token',
      body: {'roomName': roomUuid, 'canPublish': canPublish},
    );
    final data = (res.data as Map?)?.cast<String, dynamic>() ?? const {};
    final token = data['token'] as String?;
    final url = (data['url'] as String?) ?? LiveKitConfig.url;
    if (token == null || token.isEmpty) {
      throw StateError((data['error'] as String?) ?? 'Could not get a token');
    }
    return (url, token);
  }

  /// Demo / test fallback: pretend the room joined after a short delay.
  Future<void> _simulateConnection(
    bool canPublish, {
    required bool Function() stale,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    if (stale()) return;
    state = LiveVoiceState(
      status: LiveVoiceStatus.connected,
      micEnabled: false,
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
      case TranscriptionEvent e:
        for (final segment in e.segments) {
          if (segment.isFinal && segment.text.trim().isNotEmpty)
            _stageCaptions.add(segment.text);
        }
      case ActiveSpeakersChangedEvent _:
        state = state.copyWith(speaking: _speakingFrom(_room!));
      case TrackSubscribedEvent e:
        // A remote audio track arrived — recording whether it is actually
        // playing (autoplay may still be blocked) and surfacing real
        // subscription failures instead of a silently dead room.
        if (e.track.kind == TrackType.AUDIO) {
          final volume = _speakerVolumes[e.participant.identity];
          if (volume != null) audio_volume.setAudioTrackVolume(e.track, volume);
          final room = _room;
          final hasRemote = room != null && _hasRemoteAudioTrack(room);
          // Check if this is the background audio track from the agent
          final participantMetadata = e.participant.metadata ?? '{}';
          final isBackgroundAudio = participantMetadata.contains(
            'background_audio_publisher',
          );
          state = state.copyWith(
            remoteAudioPlaying: hasRemote && (room.canPlaybackAudio),
            needsAudioUnlock: hasRemote && !(room.canPlaybackAudio),
            remoteAudioFailed: false,
          );
          if (room != null && !room.canPlaybackAudio) {
            // Attempt playback as soon as the host track arrives. Browsers
            // that allow autoplay begin immediately; blocked browsers keep
            // the transport listen-only without ever granting the mic.
            unawaited(unlockAudio());
          }
          _log(
            'remote audio subscribed from=${e.participant.identity} isBackgroundAudio=$isBackgroundAudio',
          );
        }
      case TrackUnsubscribedEvent e:
        if (e.track.kind == TrackType.AUDIO) {
          final room = _room;
          final hasRemote = room != null && _hasRemoteAudioTrack(room);
          state = state.copyWith(
            remoteAudioPlaying: hasRemote && (room.canPlaybackAudio),
            needsAudioUnlock: hasRemote && !(room.canPlaybackAudio),
            remoteAudioFailed: !hasRemote,
          );
        }
      case TrackSubscriptionExceptionEvent e:
        _log('subscription failed sid=${e.sid} reason=${e.reason}');
        state = state.copyWith(
          remoteAudioFailed: true,
          error:
              'Connected to the live room, but audio could not be '
              'received. Please rejoin the room.',
        );
      case LocalTrackPublishedEvent _:
      case LocalTrackUnpublishedEvent _:
        // If the local mic track was unpublished unexpectedly (browser stopped
        // the track, user revoked permission, etc.), attempt to re-publish
        // immediately when we have publish permissions AND the user wants the
        // mic on.
        final room = _room;
        if (room != null) {
          // Keep the UI in sync with the REAL publication state — never an
          // optimistic flag that would show "live" with no audio.
          final published = _localAudioPublished(room, state.canPublish);
          state = state.copyWith(
            localAudioPublished: published,
            // Only sync micEnabled from LiveKit when the user hasn't
            // explicitly muted — a muted mic must stay muted.
            micEnabled: state.canPublish && _userMicEnabled
                ? published
                : (_userMicEnabled ? state.micEnabled : false),
          );
          // Re-publish only when the user wants the mic on.
          if (state.canPublish && !published && _userMicEnabled) {
            _log('Local audio track unpublished — attempting to re-publish');
            unawaited(_republishMicrophone());
          }
        }
      case TrackMutedEvent _:
      case TrackUnmutedEvent _:
        // Keep micEnabled in sync with the REAL publication state — an
        // optimistic flag would let the UI show "live" with no audio.
        // BUT: never override the user's explicit mute intent.
        final room = _room;
        if (room != null) {
          final published = _localAudioPublished(room, state.canPublish);
          state = state.copyWith(
            localAudioPublished: published,
            micEnabled: state.canPublish && _userMicEnabled
                ? published
                : (_userMicEnabled ? state.micEnabled : false),
          );
        }
      case AudioPlaybackStatusChanged e:
        // Browser autoplay: reflects whether remote audio is actually playing.
        final room = _room;
        final hasRemote = room != null && _hasRemoteAudioTrack(room);
        state = state.copyWith(
          remoteAudioPlaying: e.isPlaying && hasRemote,
          needsAudioUnlock: !e.isPlaying && hasRemote,
          remoteAudioFailed: false,
        );
      case ParticipantConnectionQualityUpdatedEvent e:
        if (e.participant.identity == _room?.localParticipant?.identity) {
          state = state.copyWith(
            connectionQuality: _qualityFrom(e.connectionQuality),
          );
        }
      case RoomReconnectingEvent _:
        // Preserve canPublish and mic state during reconnect — the user
        // should not lose their publish grant or mic setting.
        state = state.copyWith(status: LiveVoiceStatus.connecting);
      case RoomReconnectedEvent _:
        state = state.copyWith(
          status: LiveVoiceStatus.connected,
          error: LiveVoiceState.clearError,
        );
      case RoomDisconnectedEvent e:
        // A normal room deletion can arrive before the database end event.
        // There is no transport to retry once the host has closed the room.
        if (e.reason == DisconnectReason.roomDeleted) {
          _interruptedRoom = null;
          _micHealthTimer?.cancel();
          state = const LiveVoiceState();
          return;
        }
        // A newer tab or device owns this identity. An automatic retry
        // from the previous tab would kick the new one off the stage.
        _replacedRoom = e.reason == DisconnectReason.duplicateIdentity ||
                e.reason == DisconnectReason.participantRemoved
            ? _roomId
            : null;
        _micHealthTimer?.cancel();
        final recoverable = canResumeTransport(e.reason);
        _interruptedRoom = recoverable ? _roomId : null;
        if (!_disposed) {
          state = const LiveVoiceState(
            status: LiveVoiceStatus.error,
            error: 'Live audio disconnected. Retry audio to reconnect.',
          );
        }
      default:
        break;
    }
  }
}

/// Voice transport for the currently joined live room.
final liveVoiceProvider = NotifierProvider<LiveVoiceNotifier, LiveVoiceState>(
  LiveVoiceNotifier.new,
);

/// Stream provider for background audio publishing state.
/// Allows UI to react to real-time publishing state changes.
final backgroundAudioStateProvider = StreamProvider<BackgroundAudioState>((
  ref,
) {
  final notifier = ref.watch(liveVoiceProvider.notifier);
  return notifier.backgroundAudioStateStream;
});
