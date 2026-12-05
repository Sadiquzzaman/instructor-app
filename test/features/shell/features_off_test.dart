import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:instructor_app/core/auth/session.dart';
import 'package:instructor_app/core/routing/app_router.dart';
import 'package:instructor_app/features/shell/menu/menu_filter.dart';
import 'package:instructor_app/features/shell/menu/menu_items.g.dart';
import 'package:instructor_app/l10n/generated/app_localizations_en.dart';

import '../../helpers/fake_api.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// The features a new organisation starts with off (tes-taker #368).
const _optional = {
  'attendance',
  'homework',
  'calendar',
  'performance',
  'chat',
  'resources',
  'integrity',
  'fees',
};

Map<String, bool> _allOff() => {
  for (final i in webMenu)
    for (final f in i.features ?? const <String>[]) f: !_optional.contains(f),
};

/// Every request the test does not answer is a switched-off feature, as the
/// server's FeatureGuard answers it.
FakeApi _api() => FakeApi()
  ..on('GET /auth/contexts', (_) => ok(<Object>[]))
  ..on(
    'GET /me/entitlements',
    (_) => ok({'features': _allOff(), 'limits': <String, num>{}}),
  )
  ..on('GET /me/notifications/unread-count', (_) => ok({'count': 0}))
  ..on('GET /workspace/level-labels', (_) => ok(<String, Object>{}))
  ..on('GET /calendar/me', (_) => ok({'items': <Object>[]}))
  ..fallback = (_) =>
      apiError(403, code: 'FEATURE_NOT_IN_PLAN', feature: 'homework');

Session _as(String memberRole) => Session.fromPayload({
  ...sessionPayload(),
  'role': memberRole == 'STUDENT' ? 'STUDENT' : 'TEACHER',
  'organization': {
    'id': 'org-1',
    'name': 'New School',
    'role': memberRole,
    'status': 'approved',
    'default_locale': 'en',
    'workspace_type': 'ACADEMIC',
  },
});

/// Built pages that need an optional feature, for [memberRole].
List<String> _gatedPages(String memberRole) {
  final viewer = MenuViewer(
    role: memberRole == 'STUDENT' ? 'STUDENT' : 'TEACHER',
    sessionMode: 'organization',
    workspaceType: 'ACADEMIC',
    memberRole: memberRole,
  );
  final on = {for (final f in _allOff().keys) f: true};
  final visible = <String>{
    for (final s in visibleMenu(
      webMenu,
      viewer,
      order: navItemOrder,
      features: on,
    ))
      for (final e in s.entries)
        if (e.item != null) e.item!.route else ...e.items.map((i) => i.route),
  };
  return <String>{
    for (final i in webMenu)
      if (visible.contains(i.route) &&
          (i.features ?? const []).any(_optional.contains) &&
          !appMenuPages.contains(i))
        i.route,
  }.toList();
}

void main() {
  test('the menu hides every optional feature of a new organisation', () {
    for (final role in ['OWNER', 'TEACHER', 'STUDENT']) {
      final viewer = MenuViewer(
        role: role == 'STUDENT' ? 'STUDENT' : 'TEACHER',
        sessionMode: 'organization',
        workspaceType: 'ACADEMIC',
        memberRole: role,
      );
      final routes = [
        for (final s in visibleMenu(
          webMenu,
          viewer,
          order: navItemOrder,
          features: _allOff(),
        ))
          for (final e in s.entries)
            if (e.item != null)
              e.item!.route
            else
              ...e.items.map((i) => i.route),
      ];
      for (final r in _gatedPages(role)) {
        expect(routes, isNot(contains(r)), reason: '$role sees $r');
      }
      expect(routes, contains('/today'));
    }
  });

  for (final (role, wording) in [
    ('OWNER', _en.featuresLockedOwnerMessage),
    ('TEACHER', _en.featuresLockedMemberMessage),
    ('STUDENT', _en.featuresLockedMemberMessage),
  ]) {
    testWidgets('$role: an opened page of a switched-off feature says locked', (
      tester,
    ) async {
      final pages = _gatedPages(role);
      expect(pages, isNotEmpty);
      final app = await pumpInstructorApp(
        tester,
        api: _api(),
        session: _as(role),
      );
      final failures = <String>[];
      for (final page in pages) {
        app.read(routerProvider).go(page);
        await tester.pumpAndSettle();
        final retry = find.text(_en.uiErrorRetry).evaluate().isNotEmpty;
        final locked = find.byKey(const Key('feature-locked'));
        if (retry) {
          failures.add('$page: a "try again" error');
        } else if (locked.evaluate().isNotEmpty &&
            find.text(wording).evaluate().isEmpty) {
          failures.add('$page: the wrong wording for $role');
        }
        expect(tester.takeException(), isNull, reason: page);
      }
      expect(failures, isEmpty, reason: failures.join('\n'));
    });
  }
}
