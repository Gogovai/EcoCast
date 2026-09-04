import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:ecocast/core/services/app_user.dart';
import 'package:ecocast/features/live/live_voice_service.dart';
import 'package:ecocast/features/live/widgets/mic_device_sheet.dart';

const AppUser _demoUser = AppUser(
  id: 'demo-user',
  email: 'demo@echocast.app',
  fullName: 'Demo Creator',
);

const _builtIn = MediaDevice('built-in', 'Built-in Microphone', 'audioinput', 'g1');
const _usb = MediaDevice('usb', 'USB Microphone', 'audioinput', 'g2');

void main() {
  test('refreshInputDevices lists and keeps selection across refreshes',
      () async {
    final container = ProviderContainer(overrides: [
      liveVoiceProvider.overrideWith(
        () => LiveVoiceNotifier(
          inputDevicesSource: () async => [_builtIn, _usb],
          selectInputDeviceSource: (_) async {},
        ),
      ),
    ]);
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
  });

  test('refreshInputDevices drops a selection when the device unplugs',
      () async {
    var devices = [_builtIn, _usb];
    final container = ProviderContainer(overrides: [
      liveVoiceProvider.overrideWith(
        () => LiveVoiceNotifier(
          inputDevicesSource: () async => devices,
          selectInputDeviceSource: (_) async {},
        ),
      ),
    ]);
    addTearDown(container.dispose);
    final notifier = container.read(liveVoiceProvider.notifier);

    await notifier.selectInputDevice(_usb);
    devices = [_builtIn]; // USB unplugged
    await notifier.refreshInputDevices();
    expect(container.read(liveVoiceProvider).inputDevices, [_builtIn]);
    expect(container.read(liveVoiceProvider).selectedInputDevice, isNull);
  });

  test('simulated connect still works', () async {
    final container = ProviderContainer(overrides: [
      liveVoiceProvider.overrideWith(
        () => LiveVoiceNotifier(
          permissionStatusSource: () async => PermissionStatus.granted,
        ),
      ),
    ]);
    addTearDown(container.dispose);
    await container
        .read(liveVoiceProvider.notifier)
        .connect(1, canPublish: true, user: _demoUser);
    final state = container.read(liveVoiceProvider);
    expect(state.isConnected, true);
    expect(state.isSimulated, true);
    expect(state.micEnabled, true);
  });

  testWidgets('mic device sheet lists mics and selects one', (tester) async {
    var selectedId = '';
    final container = ProviderContainer(overrides: [
      liveVoiceProvider.overrideWith(
        () => LiveVoiceNotifier(
          inputDevicesSource: () async => [_builtIn, _usb],
          selectInputDeviceSource: (device) async {
            selectedId = device.deviceId;
          },
        ),
      ),
    ]);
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

  testWidgets('mic device sheet explains the default mic when none enumerated',
      (tester) async {
    final container = ProviderContainer(overrides: [
      liveVoiceProvider.overrideWith(
        () => LiveVoiceNotifier(inputDevicesSource: () async => const []),
      ),
    ]);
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

    expect(
      find.textContaining('default microphone'),
      findsWidgets,
    );
    expect(tester.takeException(), isNull);
  });
}
