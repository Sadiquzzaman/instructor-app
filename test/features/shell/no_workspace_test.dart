import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:instructor_app/core/auth/session.dart';
import 'package:instructor_app/core/routing/app_router.dart';
import 'package:instructor_app/features/shell/menu/menu_panel.dart';
import 'package:instructor_app/l10n/generated/app_localizations_bn.dart';
import 'package:instructor_app/l10n/generated/app_localizations_en.dart';

import '../../helpers/fake_api.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// A student who belongs to no school (beta's demo.student6 on 5 Dec 2026):
/// the server refuses every school page with 403 "Choose a workspace first".
FakeApi _api() => FakeApi()
  ..on('GET /auth/contexts', (_) => ok(<Object>[]))
  ..on('GET /me/entitlements', (_) => ok({'features': <String, bool>{}}))
  ..on('GET /me/notifications/unread-count', (_) => ok({'count': 0}))
  ..fallback = (_) => apiError(403, message: 'Choose a workspace first');

Session _alone() => Session.fromPayload({
  ...sessionPayload(organizationId: null),
  'context_type': 'individual',
});

void main() {
  testWidgets('a student with no school: each page says open one, no retry', (
    tester,
  ) async {
    final app = await pumpInstructorApp(
      tester,
      api: _api(),
      session: _alone(),
      prefs: {'language': 'en'},
    );
    final routes = {
      for (final s in app.read(visibleMenuProvider))
        for (final e in s.entries) ...[
          if (e.item != null) e.item!.route,
          for (final i in e.items) i.route,
        ],
    }.where((r) => r != '/account' && r != '/help');
    expect(routes, isNotEmpty);
    final failures = <String>[];
    for (final route in routes) {
      app.read(routerProvider).go(route);
      await tester.pumpAndSettle();
      if (find.text(_en.uiErrorRetry).evaluate().isNotEmpty) {
        failures.add('$route: a "try again" error');
      }
      expect(tester.takeException(), isNull, reason: route);
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
    app.read(routerProvider).go('/homework');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('no-workspace')), findsOneWidget);
    expect(find.text(_en.organizationGateNoWorkspaceTitle), findsOneWidget);
  });

  testWidgets('in Bangla', (tester) async {
    final app = await pumpInstructorApp(
      tester,
      api: _api(),
      session: _alone(),
      prefs: {'language': 'bn'},
    );
    app.read(routerProvider).go('/homework');
    await tester.pumpAndSettle();
    expect(
      find.text(AppLocalizationsBn().organizationGateNoWorkspaceTitle),
      findsOneWidget,
    );
  });

  testWidgets('in a school, a refusal still offers to try again', (
    tester,
  ) async {
    final app = await pumpInstructorApp(
      tester,
      api: _api(),
      session: testSession(),
      prefs: {'language': 'en'},
    );
    app.read(routerProvider).go('/homework');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('no-workspace')), findsNothing);
    expect(find.text(_en.uiErrorRetry), findsOneWidget);
  });
}
