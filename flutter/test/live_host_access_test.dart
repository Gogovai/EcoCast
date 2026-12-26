import 'package:ecocast/core/services/app_user.dart';
import 'package:ecocast/features/live/live_page.dart';
import 'package:ecocast/features/live/live_room_list_provider.dart';
import 'package:ecocast/repositories/authentication_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _EmptyRoomList extends LiveRoomListNotifier {
  @override
  LiveRoomListState build() => const LiveRoomListState(loading: false);
}

void main() {
  for (final width in [320.0, 1440.0]) {
    for (final role in UserRole.values) {
      testWidgets(
        'Go Live matches the server policy at $width for ${role.name}',
        (tester) async {
          await tester.binding.setSurfaceSize(Size(width, 720));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          tester.view.padding = FakeViewPadding(
            bottom: 48 * tester.view.devicePixelRatio,
          );
          addTearDown(tester.view.resetPadding);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                currentUserProvider.overrideWithValue(
                  AppUser(
                    id: 'test-user',
                    email: 'test@example.test',
                    fullName: 'Test User',
                    role: role,
                  ),
                ),
                liveRoomListProvider.overrideWith(_EmptyRoomList.new),
                liveCategoriesProvider.overrideWith((ref) async => ['General']),
              ],
              child: const MaterialApp(home: LivePage()),
            ),
          );
          await tester.pumpAndSettle();
          final button = find.text('Go Live');
          if (role == UserRole.creator || role == UserRole.admin) {
            expect(button, findsOneWidget);
            await tester.tap(button);
            await tester.pumpAndSettle();
            expect(find.text('Topic'), findsOneWidget);
            final start = find.text('Go Live').last;
            await tester.ensureVisible(start);
            await tester.pumpAndSettle();
            expect(tester.getBottomLeft(start).dy, lessThan(720 - 48));
          } else {
            expect(button, findsNothing);
            expect(find.text('Become a creator'), findsOneWidget);
          }
        },
      );
    }
  }
}
