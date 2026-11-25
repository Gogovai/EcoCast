import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ecocast/features/creator/creator_profile_data.dart';
import 'package:ecocast/features/profile/profile_edit_page.dart';
import 'package:ecocast/repositories/creator_profile_repository.dart';
import 'package:ecocast/screens/profile_screen.dart';

class _ProfileRepository implements CreatorProfileRepository {
  final checks = <String, Completer<bool>>{};
  List<SocialLink>? savedLinks;

  static const facebook = SocialPlatform(
    name: 'Facebook',
    handleHint: '',
    icon: Icons.facebook,
    color: Colors.blue,
  );
  static const youtube = SocialPlatform(
    name: 'YouTube',
    handleHint: '',
    icon: Icons.play_arrow,
    color: Colors.red,
  );
  static const youtubeLink = SocialLink(
    platform: youtube,
    handle: 'myshow',
    url: 'https://youtube.com/@myshow',
  );

  @override
  Future<CreatorProfileSettings> getSettings() async =>
      const CreatorProfileSettings(
        displayName: 'A listener',
        username: 'existing_name',
        bio: '',
        country: '',
        socialLinks: [youtubeLink],
      );

  @override
  Future<List<SocialPlatform>> getSocialPlatforms() async => [
    facebook,
    youtube,
  ];

  @override
  Future<CreatorProfileSettings> updateSocialLinks(List<SocialLink> links) {
    savedLinks = links;
    return getSettings();
  }

  @override
  Future<bool> isUsernameAvailable(String username) {
    final result = Completer<bool>();
    checks[username] = result;
    return result.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('only the latest username check can update the editor', (
    tester,
  ) async {
    final repository = _ProfileRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          creatorProfileRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(home: ProfileEditPage()),
      ),
    );
    await tester.pumpAndSettle();
    final username = find.widgetWithText(TextField, 'existing_name');

    await tester.enterText(username, 'first_choice');
    await tester.pump();
    await tester.enterText(
      find.widgetWithText(TextField, 'first_choice'),
      'new_choice',
    );
    await tester.pump();
    final save = find.widgetWithText(TextButton, 'Save');
    expect(tester.widget<TextButton>(save).onPressed, isNull);

    repository.checks['new_choice']!.complete(true);
    await tester.pump();
    repository.checks['first_choice']!.complete(false);
    await tester.pump();
    expect(find.textContaining('username is taken'), findsNothing);
    expect(tester.widget<TextButton>(save).onPressed, isNotNull);
  });

  testWidgets('saving Facebook retains links edited elsewhere', (tester) async {
    final repository = _ProfileRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          creatorProfileRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(home: ProfileEditPage()),
      ),
    );
    await tester.pumpAndSettle();
    final facebook = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText == 'facebook.com/username',
    );
    await tester.scrollUntilVisible(
      facebook,
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(facebook, 'https://facebook.com/myshow');
    await tester.pump();
    await tester.tap(find.widgetWithText(TextButton, 'Save'));
    await tester.pumpAndSettle();
    expect(repository.savedLinks!.map((link) => link.url), [
      'https://youtube.com/@myshow',
      'https://facebook.com/myshow',
    ]);
  });

  testWidgets('own profile can scroll to Edit Profile on a short screen', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(660, 280);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: ProfileScreen())),
    );
    await tester.pumpAndSettle();
    final edit = find.widgetWithText(FilledButton, 'Edit Profile');
    await tester.ensureVisible(edit);
    await tester.pumpAndSettle();
    expect(edit.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
