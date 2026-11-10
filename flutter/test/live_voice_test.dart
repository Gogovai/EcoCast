import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:ecocast/core/services/app_user.dart';
import 'package:ecocast/features/live/live_background_audio_publisher.dart';
import 'package:ecocast/features/live/live_voice_service.dart';
import 'package:ecocast/features/live/widgets/mic_device_sheet.dart';

const AppUser _demoUser = AppUser(
  id: 'demo-user',
  email: 'demo@ecocast.app',
  fullName: 'Demo Creator',
);

const _builtIn = MediaDevice(
  'built-in',
  'Built-in Microphone',
  'audioinput',
  'g1',
);
const _usb = MediaDevice('usb', 'USB Microphone', 'audioinput', 'g2');

class _BlockingBackgroundAudioPublisher implements BackgroundAudioPublisher {
  Completer<void>? nextStopGate;
  Completer<void>? stopStarted;

  @override
  bool get isPlaying => false;

  @override
  double get volume => 1;

  @override
  bool get isPaused => false;

  @override
  Stream<BackgroundAudioState> get stateStream => const Stream.empty();

  @override
  Future<bool> startPlaying(
    String url, {
    double volume = 1,
    bool loop = true,
  }) async => false;

  @override
  Future<void> stopPlaying() async {
    final gate = nextStopGate;
    nextStopGate = null;
    if (gate != null) {
      stopStarted?.complete();
      await gate.future;
    }
  }

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  void dispose() {}
}

void main() {
  test(
    'a muted speaker stays muted through reconnect and stage changes',
    () async {
      var permissionChecks = 0;
      final container = ProviderContainer(
        overrides: [
          liveVoiceProvider.overrideWith(
            () => LiveVoiceNotifier(
              permissionStatusSource: () async {
                permissionChecks++;
                return PermissionStatus.granted;
              },
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final voice = container.read(liveVoiceProvider.notifier);
      await voice.connect(1, canPublish: true, user: _demoUser);
      await voice.setMicrophoneEnabled(false);
      expect(voice.microphoneWanted, isFalse);
      await voice.connect(
        1,
        canPublish: true,
        user: _demoUser,
        forceReconnect: true,
      );
      await voice.setPublishEnabled(false);
      await voice.setPublishEnabled(true);
      expect(voice.microphoneWanted, isFalse);
      expect(container.read(liveVoiceProvider).micEnabled, isFalse);
      expect(
        permissionChecks,
        1,
        reason: 'A muted reconnect must not reopen capture.',
      );
      await voice.connect(2, canPublish: true, user: _demoUser);
      expect(
        voice.microphoneWanted,
        isTrue,
        reason: 'New rooms get a fresh mic choice.',
      );
    },
  );

  test(
    'late cleanup cannot disconnect a newer lease for the same room',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final voice = container.read(liveVoiceProvider.notifier);
      final oldLease = Object();
      final newLease = Object();
      await voice.connect(
        1,
        canPublish: false,
        user: _demoUser,
        lease: oldLease,
      );
      await voice.connect(
        1,
        canPublish: false,
        user: _demoUser,
        lease: newLease,
      );
      await voice.disconnect(expectedRoomId: 1, expectedLease: oldLease);
      expect(container.read(liveVoiceProvider).isConnected, isTrue);
      await voice.disconnect(expectedRoomId: 2, expectedLease: newLease);
      expect(container.read(liveVoiceProvider).isConnected, isTrue);
      await voice.disconnect(expectedRoomId: 1, expectedLease: newLease);
      expect(container.read(liveVoiceProvider).status, LiveVoiceStatus.idle);
    },
  );

  test(
    'permission failure from an old connection cannot alter the new room',
    () async {
      final permission = Completer<PermissionStatus>();
      final container = ProviderContainer(
        overrides: [
          liveVoiceProvider.overrideWith(
            () => LiveVoiceNotifier(
              permissionStatusSource: () => permission.future,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final voice = container.read(liveVoiceProvider.notifier);
      final oldConnect = voice.connect(1, canPublish: true, user: _demoUser);
      // Start the old permission check before replacing it with listener audio.
      await Future<void>.delayed(Duration.zero);
      await voice.connect(2, canPublish: false, user: _demoUser);
      permission.complete(PermissionStatus.permanentlyDenied);
      await oldConnect;
      final current = container.read(liveVoiceProvider);
      expect(current.status, LiveVoiceStatus.connected);
      expect(current.canPublish, isFalse);
      expect(current.micPermanentlyDenied, isFalse);
      expect(current.error, isNull);
    },
  );

  test('explicitly muted publication is ready without a live mic track', () {
    const muted = LiveVoiceState(
      status: LiveVoiceStatus.connected,
      canPublish: true,
    );
    expect(
      muted.isReadyForPublishRole(true, hasRoom: true, microphoneWanted: false),
      isTrue,
    );
    expect(muted.isReadyForPublishRole(true, hasRoom: true), isFalse);
  });

  test(
    'refreshInputDevices lists and keeps selection across refreshes',
    () async {
      final container = ProviderContainer(
        overrides: [
          liveVoiceProvider.overrideWith(
            () => LiveVoiceNotifier(
              inputDevicesSource: () async => [_builtIn, _usb],
              selectInputDeviceSource: (_) async {},
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(liveVoiceProvider.notifier);

      await notifier.refreshInputDevices();
      expect(container.read(liveVoiceProvider).inputDevices, [_builtIn, _usb]);
      expect(container.read(liveVoiceProvider).selectedInputDevice, isNull);

      await notifier.selectInputDevice(_usb);
      expect(
        container.read(liveVoiceProvider).selectedInputDevice?.deviceId,
        'usb',
      );

      // A refresh keeps the selection when the device is still connected.
      await notifier.refreshInputDevices();
      expect(
        container.read(liveVoiceProvider).selectedInputDevice?.deviceId,
        'usb',
      );
    },
  );

  test(
    'refreshInputDevices drops a selection when the device unplugs',
    () async {
      var devices = [_builtIn, _usb];
      final container = ProviderContainer(
        overrides: [
          liveVoiceProvider.overrideWith(
            () => LiveVoiceNotifier(
              inputDevicesSource: () async => devices,
              selectInputDeviceSource: (_) async {},
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(liveVoiceProvider.notifier);

      await notifier.selectInputDevice(_usb);
      devices = [_builtIn]; // USB unplugged
      await notifier.refreshInputDevices();
      expect(container.read(liveVoiceProvider).inputDevices, [_builtIn]);
      expect(container.read(liveVoiceProvider).selectedInputDevice, isNull);
    },
  );

  test('simulated connect still works', () async {
    final container = ProviderContainer(
      overrides: [
        liveVoiceProvider.overrideWith(
          () => LiveVoiceNotifier(
            permissionStatusSource: () async => PermissionStatus.granted,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container
        .read(liveVoiceProvider.notifier)
        .connect(1, canPublish: true, user: _demoUser);
    final state = container.read(liveVoiceProvider);
    expect(state.isConnected, true);
    expect(state.isSimulated, true);
    expect(state.micEnabled, false);
    expect(state.localAudioPublished, false);
  });

  test(
    'a listener cannot enable a microphone without stage permission',
    () async {
      final container = ProviderContainer(
        overrides: [liveVoiceProvider.overrideWith(() => LiveVoiceNotifier())],
      );
      addTearDown(container.dispose);
      final notifier = container.read(liveVoiceProvider.notifier);

      await notifier.connect(1, canPublish: false, user: _demoUser);
      await notifier.setMicrophoneEnabled(true);

      final state = container.read(liveVoiceProvider);
      expect(state.micEnabled, isFalse);
      expect(state.localAudioPublished, isFalse);
      expect(
        state.error,
        'You need stage approval before turning on your microphone.',
      );
    },
  );

  test('a simulated speaker cannot report a published microphone', () async {
    final container = ProviderContainer(
      overrides: [
        liveVoiceProvider.overrideWith(
          () => LiveVoiceNotifier(
            permissionStatusSource: () async => PermissionStatus.granted,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    final notifier = container.read(liveVoiceProvider.notifier);

    await notifier.connect(1, canPublish: true, user: _demoUser);
    await notifier.setMicrophoneEnabled(true);

    final state = container.read(liveVoiceProvider);
    expect(state.isSimulated, isTrue);
    expect(state.micEnabled, isFalse);
    expect(state.localAudioPublished, isFalse);
    expect(state.error, contains('Live audio is not connected'));
  });

  test(
    'the unavailable background publisher never reports playback success',
    () async {
      final publisher = UnavailableBackgroundAudioPublisher();
      addTearDown(publisher.dispose);
      final stateEvent = publisher.stateStream.first;

      final started = await publisher.startPlaying(
        'https://audio.example/song.mp3',
      );
      final state = await stateEvent;

      expect(started, isFalse);
      expect(publisher.isPlaying, isFalse);
      expect(state.isPlaying, isFalse);
      expect(state.error, contains('host audio controls'));
    },
  );

  test(
    'setPublishEnabled retries when publish state is stale after an error',
    () async {
      final container = ProviderContainer(
        overrides: [
          liveVoiceProvider.overrideWith(
            () => LiveVoiceNotifier(
              permissionStatusSource: () async => PermissionStatus.granted,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(liveVoiceProvider.notifier);

      await notifier.connect(1, canPublish: true, user: _demoUser);
      expect(container.read(liveVoiceProvider).isConnected, isTrue);

      notifier.state = const LiveVoiceState(
        status: LiveVoiceStatus.error,
        canPublish: true,
        error: 'simulated transport failure',
      );
      await notifier.setPublishEnabled(true);

      final retried = container.read(liveVoiceProvider);
      expect(retried.isConnected, isTrue);
      expect(retried.canPublish, isTrue);
      expect(retried.micEnabled, isFalse);
      expect(retried.localAudioPublished, isFalse);
    },
  );

  test(
    'overlapping stage reconnects keep the room ID for later role changes',
    () async {
      final container = ProviderContainer(
        overrides: [
          liveVoiceProvider.overrideWith(
            () => LiveVoiceNotifier(
              permissionStatusSource: () async => PermissionStatus.granted,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(liveVoiceProvider.notifier);

      await notifier.connect(1, canPublish: false, user: _demoUser);
      notifier.state = const LiveVoiceState(
        status: LiveVoiceStatus.error,
        canPublish: true,
        error: 'simulated transport failure',
      );

      await Future.wait([
        notifier.setPublishEnabled(true),
        notifier.setPublishEnabled(true),
      ]);
      await notifier.setPublishEnabled(false);

      final state = container.read(liveVoiceProvider);
      expect(state.isConnected, isTrue);
      expect(state.canPublish, isFalse);
      expect(state.micEnabled, isFalse);
      expect(state.localAudioPublished, isFalse);
    },
  );

  test('publish readiness requires a real microphone track for speakers', () {
    const grantedWithoutTrack = LiveVoiceState(
      status: LiveVoiceStatus.connected,
      canPublish: true,
      micEnabled: true,
      localAudioPublished: false,
    );
    expect(
      grantedWithoutTrack.isReadyForPublishRole(true, hasRoom: true),
      isFalse,
    );

    const publishedSpeaker = LiveVoiceState(
      status: LiveVoiceStatus.connected,
      canPublish: true,
      micEnabled: true,
      localAudioPublished: true,
    );
    expect(publishedSpeaker.isReadyForPublishRole(true, hasRoom: true), isTrue);

    const simulatedSpeaker = LiveVoiceState(
      status: LiveVoiceStatus.connected,
      canPublish: true,
      micEnabled: false,
      isSimulated: true,
    );
    expect(
      simulatedSpeaker.isReadyForPublishRole(true, hasRoom: false),
      isTrue,
    );
  });

  test('copyWith remote-audio flags update independently', () async {
    const state = LiveVoiceState();
    expect(state.remoteAudioPlaying, isFalse);
    expect(state.needsAudioUnlock, isFalse);
    expect(state.remoteAudioFailed, isFalse);
    expect(state.localAudioPublished, isFalse);

    final unlocked = state.copyWith(
      remoteAudioPlaying: true,
      needsAudioUnlock: false,
      localAudioPublished: true,
    );
    expect(unlocked.remoteAudioPlaying, isTrue);
    expect(unlocked.needsAudioUnlock, isFalse);
    expect(unlocked.localAudioPublished, isTrue);

    // Failure flips playing off and failure on.
    final failed = unlocked.copyWith(
      remoteAudioPlaying: false,
      remoteAudioFailed: true,
    );
    expect(failed.remoteAudioPlaying, isFalse);
    expect(failed.remoteAudioFailed, isTrue);
    // Unspecified flags are preserved.
    expect(failed.localAudioPublished, isTrue);
  });

  test('clearError sentinel clears the error field', () async {
    const state = LiveVoiceState(error: 'boom');
    final cleared = state.copyWith(error: LiveVoiceState.clearError);
    expect(cleared.error, isNull);
    // A normal error replaces the old one.
    final replaced = state.copyWith(error: 'new failure');
    expect(replaced.error, 'new failure');
  });

  test('native permanently-denied mic permission blocks publish connect', () async {
    final container = ProviderContainer(
      overrides: [
        liveVoiceProvider.overrideWith(
          () => LiveVoiceNotifier(
            permissionStatusSource: () async =>
                PermissionStatus.permanentlyDenied,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container
        .read(liveVoiceProvider.notifier)
        .connect(1, canPublish: true, user: _demoUser);
    final state = container.read(liveVoiceProvider);
    expect(state.status, LiveVoiceStatus.error);
    expect(
      state.error,
      'Microphone access failed. Please allow microphone access and try again.',
    );
    expect(state.micPermanentlyDenied, isTrue);
    expect(state.micEnabled, isFalse);
  });

  test('an older teardown cannot clear a newer room connection', () async {
    final publisher = _BlockingBackgroundAudioPublisher();
    final container = ProviderContainer(
      overrides: [
        backgroundAudioPublisherProvider.overrideWithValue(publisher),
        liveVoiceProvider.overrideWith(
          () => LiveVoiceNotifier(
            permissionStatusSource: () async => PermissionStatus.granted,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    final notifier = container.read(liveVoiceProvider.notifier);

    await notifier.connect(1, canPublish: false, user: _demoUser);

    final oldTeardownGate = Completer<void>();
    publisher.nextStopGate = oldTeardownGate;
    publisher.stopStarted = Completer<void>();
    final oldAttempt = notifier.connect(2, canPublish: false, user: _demoUser);
    await publisher.stopStarted!.future;

    await notifier.connect(3, canPublish: false, user: _demoUser);
    expect(container.read(liveVoiceProvider).isConnected, isTrue);

    oldTeardownGate.complete();
    await oldAttempt;

    final state = container.read(liveVoiceProvider);
    expect(state.status, LiveVoiceStatus.connected);
    expect(state.isConnected, isTrue);
  });

  test(
    'listener connect with denied mic still connects (no mic needed)',
    () async {
      final container = ProviderContainer(
        overrides: [
          liveVoiceProvider.overrideWith(
            () => LiveVoiceNotifier(
              permissionStatusSource: () async =>
                  PermissionStatus.permanentlyDenied,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container
          .read(liveVoiceProvider.notifier)
          .connect(1, canPublish: false, user: _demoUser);
      final state = container.read(liveVoiceProvider);
      // Listeners never touch the mic path.
      expect(state.isConnected, true);
      expect(state.isSimulated, true);
      expect(state.micEnabled, isFalse);
      expect(state.canPublish, isFalse);
    },
  );

  testWidgets('mic device sheet lists mics and selects one', (tester) async {
    var selectedId = '';
    final container = ProviderContainer(
      overrides: [
        liveVoiceProvider.overrideWith(
          () => LiveVoiceNotifier(
            inputDevicesSource: () async => [_builtIn, _usb],
            selectInputDeviceSource: (device) async {
              selectedId = device.deviceId;
            },
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    await container.read(liveVoiceProvider.notifier).refreshInputDevices();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showMicDeviceSheet(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    // Both microphones are listed.
    expect(find.text('Built-in Microphone'), findsOneWidget);
    expect(find.text('USB Microphone'), findsOneWidget);

    // Selecting one applies it to the voice notifier.
    await tester.tap(find.text('USB Microphone'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(selectedId, 'usb');
    expect(
      container.read(liveVoiceProvider).selectedInputDevice?.deviceId,
      'usb',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'mic device sheet explains the default mic when none enumerated',
    (tester) async {
      final container = ProviderContainer(
        overrides: [
          liveVoiceProvider.overrideWith(
            () => LiveVoiceNotifier(inputDevicesSource: () async => const []),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(liveVoiceProvider.notifier).refreshInputDevices();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () => showMicDeviceSheet(context),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.textContaining('default microphone'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
}
