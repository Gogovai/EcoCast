import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_user.dart';

/// Resolves profiles without delaying newer authentication events. In
/// particular, a slow role lookup must never restore a user after sign-out.
Stream<AppUser?> latestAuthUsers(
  Stream<AuthState> events, {
  required Future<AppUser?> Function(User? user) resolve,
  void Function(AuthState state)? onEvent,
}) {
  late StreamController<AppUser?> controller;
  StreamSubscription<AuthState>? subscription;
  var generation = 0;
  Future<void>? pending;

  Future<void> publish(AuthState event, int request) async {
    try {
      final user = await resolve(event.session?.user);
      if (request == generation && !controller.isClosed) controller.add(user);
    } catch (error, stack) {
      if (request == generation && !controller.isClosed) {
        controller.addError(error, stack);
      }
    }
  }

  controller = StreamController<AppUser?>(
    onListen: () {
      subscription = events.listen(
        (event) {
          onEvent?.call(event);
          pending = publish(event, ++generation);
        },
        onError: controller.addError,
        onDone: () async {
          await pending;
          if (!controller.isClosed) await controller.close();
        },
      );
    },
    onCancel: () async {
      generation++;
      await subscription?.cancel();
    },
  );
  return controller.stream;
}
