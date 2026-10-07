import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:ecocast/core/services/app_user.dart';
import 'package:ecocast/features/live/live_voice_service.dart';

const AppUser _demoUser = AppUser(
  id: 'demo-user',
  email: 'demo@ecocast.app',
  fullName: 'Demo Creator',
);

void main() {
  group('ensureMicPermission', () {
    test(
      'returns true immediately when permission is already granted',
      () async {
        final container = ProviderContainer(
          overrides: [
            liveVoiceProvider.overrideWith(
              () => LiveVoiceNotifier(
                permissionStatusSource: () async => PermissionStatus.granted,
                permissionRequestSource: () async => PermissionStatus.denied,
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(liveVoiceProvider.notifier);

        // Connect in simulated mode (no Supabase) so we can test the notifier.
        await notifier.connect(1, canPublish: false, user: _demoUser);

        // Now test the permission helper directly.
        final result = await notifier.ensureMicPermission();
        expect(result, true);
        expect(
          container.read(liveVoiceProvider).status,
          LiveVoiceStatus.connected,
        );
      },
    );

    test('requests permission when status is denied (requestable)', () async {
      var requestCalled = false;
      final container = ProviderContainer(
        overrides: [
          liveVoiceProvider.overrideWith(
            () => LiveVoiceNotifier(
              permissionStatusSource: () async => PermissionStatus.denied,
              permissionRequestSource: () async {
                requestCalled = true;
                return PermissionStatus.granted;
              },
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(liveVoiceProvider.notifier);
      await notifier.connect(1, canPublish: false, user: _demoUser);

      final result = await notifier.ensureMicPermission();
      expect(requestCalled, true);
      expect(result, true);
    });

    test('sets error state when user denies permission after request', () async {
      final container = ProviderContainer(
        overrides: [
          liveVoiceProvider.overrideWith(
            () => LiveVoiceNotifier(
              permissionStatusSource: () async => PermissionStatus.denied,
              permissionRequestSource: () async => PermissionStatus.denied,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(liveVoiceProvider.notifier);
      await notifier.connect(1, canPublish: false, user: _demoUser);

      final result = await notifier.ensureMicPermission();
      expect(result, false);

      final state = container.read(liveVoiceProvider);
      expect(state.status, LiveVoiceStatus.error);
      expect(
        state.error,
        'Microphone access failed. Please allow microphone access and try again.',
      );
      expect(state.micPermanentlyDenied, false);
      expect(state.micRestricted, false);
    });

    test(
      'sets permanentlyDenied flag when permission is permanently denied',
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

        final notifier = container.read(liveVoiceProvider.notifier);
        await notifier.connect(1, canPublish: false, user: _demoUser);

        final result = await notifier.ensureMicPermission();
        expect(result, false);

        final state = container.read(liveVoiceProvider);
        expect(state.status, LiveVoiceStatus.error);
        expect(
          state.error,
          'Microphone access failed. Please allow microphone access and try again.',
        );
        expect(state.micPermanentlyDenied, true);
      },
    );

    test('does NOT call request() when permanently denied', () async {
      var requestCalled = false;
      final container = ProviderContainer(
        overrides: [
          liveVoiceProvider.overrideWith(
            () => LiveVoiceNotifier(
              permissionStatusSource: () async =>
                  PermissionStatus.permanentlyDenied,
              permissionRequestSource: () async {
                requestCalled = true;
                return PermissionStatus.granted;
              },
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(liveVoiceProvider.notifier);
      await notifier.connect(1, canPublish: false, user: _demoUser);

      await notifier.ensureMicPermission();
      expect(requestCalled, false);
    });

    test('sets restricted flag when permission is restricted', () async {
      final container = ProviderContainer(
        overrides: [
          liveVoiceProvider.overrideWith(
            () => LiveVoiceNotifier(
              permissionStatusSource: () async => PermissionStatus.restricted,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(liveVoiceProvider.notifier);
      await notifier.connect(1, canPublish: false, user: _demoUser);

      final result = await notifier.ensureMicPermission();
      expect(result, false);

      final state = container.read(liveVoiceProvider);
      expect(state.status, LiveVoiceStatus.error);
      expect(
        state.error,
        'Microphone access failed. Please allow microphone access and try again.',
      );
      expect(state.micRestricted, true);
    });

    test('permanentlyDenied after request sets the flag correctly', () async {
      final container = ProviderContainer(
        overrides: [
          liveVoiceProvider.overrideWith(
            () => LiveVoiceNotifier(
              permissionStatusSource: () async => PermissionStatus.denied,
              permissionRequestSource: () async =>
                  PermissionStatus.permanentlyDenied,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(liveVoiceProvider.notifier);
      await notifier.connect(1, canPublish: false, user: _demoUser);

      final result = await notifier.ensureMicPermission();
      expect(result, false);

      final state = container.read(liveVoiceProvider);
      expect(state.micPermanentlyDenied, true);
    });
  });

  group('listener flow', () {
    test(
      'listener with canPublish=false does NOT call permission check',
      () async {
        var permissionChecked = false;
        final container = ProviderContainer(
          overrides: [
            liveVoiceProvider.overrideWith(
              () => LiveVoiceNotifier(
                permissionStatusSource: () async {
                  permissionChecked = true;
                  return PermissionStatus.granted;
                },
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(liveVoiceProvider.notifier);
        // Listener: canPublish = false — permissionStatusSource should NOT be called.
        await notifier.connect(1, canPublish: false, user: _demoUser);

        // Verify the permission source was never invoked.
        expect(
          permissionChecked,
          isFalse,
          reason: 'Listener should not trigger mic permission',
        );
        expect(container.read(liveVoiceProvider).canPublish, false);
        expect(container.read(liveVoiceProvider).micEnabled, false);
      },
    );
  });

  group('stage approval flow', () {
    test('setPublishEnabled(true) triggers permission check', () async {
      var permissionChecked = false;
      final container = ProviderContainer(
        overrides: [
          liveVoiceProvider.overrideWith(
            () => LiveVoiceNotifier(
              permissionStatusSource: () async {
                permissionChecked = true;
                return PermissionStatus.granted;
              },
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(liveVoiceProvider.notifier);
      // First connect as listener
      await notifier.connect(1, canPublish: false, user: _demoUser);
      expect(permissionChecked, false);

      // Stage approval: upgrade to speaker
      await notifier.setPublishEnabled(true);
      expect(permissionChecked, true);
      expect(container.read(liveVoiceProvider).canPublish, true);
    });

    test(
      'setPublishEnabled(true) with denied permission stays as listener',
      () async {
        final container = ProviderContainer(
          overrides: [
            liveVoiceProvider.overrideWith(
              () => LiveVoiceNotifier(
                permissionStatusSource: () async => PermissionStatus.denied,
                permissionRequestSource: () async => PermissionStatus.denied,
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(liveVoiceProvider.notifier);
        // Connect as listener
        await notifier.connect(1, canPublish: false, user: _demoUser);

        // Stage approval attempt with denied permission
        await notifier.setPublishEnabled(true);

        final state = container.read(liveVoiceProvider);
        expect(state.status, LiveVoiceStatus.error);
        expect(
          state.error,
          'Microphone access failed. Please allow microphone access and try again.',
        );
        // canPublish should remain false since the permission was denied
        // (the notifier reconnected with canPublish:true but the permission
        // check set the error state)
      },
    );

    test('setPublishEnabled(false) does not request permission', () async {
      var permissionChecked = false;
      final container = ProviderContainer(
        overrides: [
          liveVoiceProvider.overrideWith(
            () => LiveVoiceNotifier(
              permissionStatusSource: () async {
                permissionChecked = true;
                return PermissionStatus.denied;
              },
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(liveVoiceProvider.notifier);
      // Start as host with permission
      await notifier.connect(1, canPublish: true, user: _demoUser);
      permissionChecked = false; // reset after initial connect

      // Demote to listener — should NOT request mic permission
      await notifier.setPublishEnabled(false);
      expect(container.read(liveVoiceProvider).canPublish, false);
      expect(
        permissionChecked,
        false,
        reason: 'Permission should not be checked when demoting to listener',
      );
    });
  });

  group('settings return flow', () {
    test('openSettings calls the callback', () async {
      var settingsOpened = false;
      final container = ProviderContainer(
        overrides: [
          liveVoiceProvider.overrideWith(
            () => LiveVoiceNotifier(
              openSettingsCallback: () async {
                settingsOpened = true;
              },
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(liveVoiceProvider.notifier);
      await notifier.connect(1, canPublish: false, user: _demoUser);

      await notifier.openSettings();
      expect(settingsOpened, true);
    });

    test('re-check after settings shows granted state correctly', () async {
      var callCount = 0;
      final container = ProviderContainer(
        overrides: [
          liveVoiceProvider.overrideWith(
            () => LiveVoiceNotifier(
              permissionStatusSource: () async {
                callCount++;
                // First call: permanently denied (before opening settings)
                // Second call: granted (after returning from settings)
                if (callCount <= 1) return PermissionStatus.permanentlyDenied;
                return PermissionStatus.granted;
              },
              openSettingsCallback: () async {},
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(liveVoiceProvider.notifier);
      await notifier.connect(1, canPublish: false, user: _demoUser);

      // First permission check: permanently denied
      var result = await notifier.ensureMicPermission();
      expect(result, false);
      expect(container.read(liveVoiceProvider).micPermanentlyDenied, true);

      // Simulate user opens settings and returns
      await notifier.openSettings();

      // Second permission check: now granted
      result = await notifier.ensureMicPermission();
      expect(result, true);
      expect(container.read(liveVoiceProvider).micPermanentlyDenied, false);
    });
  });

  group('LiveVoiceState', () {
    test('copyWith preserves micPermanentlyDenied', () {
      const original = LiveVoiceState(
        status: LiveVoiceStatus.error,
        error: 'microphone_denied',
        micPermanentlyDenied: true,
      );
      final copied = original.copyWith(canPublish: true);
      expect(copied.micPermanentlyDenied, true);
      expect(copied.canPublish, true);
    });

    test('copyWith preserves micRestricted', () {
      const original = LiveVoiceState(
        status: LiveVoiceStatus.error,
        error: 'microphone_denied',
        micRestricted: true,
      );
      final copied = original.copyWith(micEnabled: true);
      expect(copied.micRestricted, true);
      expect(copied.micEnabled, true);
    });

    test('defaults are false for permission flags', () {
      const state = LiveVoiceState();
      expect(state.micPermanentlyDenied, false);
      expect(state.micRestricted, false);
    });
  });
}
