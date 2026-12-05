import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:instructor_app/core/auth/session.dart';
import 'package:instructor_app/core/config/app_config.dart';
import 'package:instructor_app/core/routing/app_router.dart';
import 'package:instructor_app/features/help/help_screen.dart';
import 'package:instructor_app/l10n/generated/app_localizations_bn.dart';
import 'package:instructor_app/l10n/generated/app_localizations_en.dart';

import '../../helpers/fake_api.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
final _bn = AppLocalizationsBn();

FakeApi _api() => FakeApi()
  ..on('GET /auth/contexts', (_) => ok(<Object>[]))
  ..on('GET /me/entitlements', (_) => ok({'features': <String, bool>{}}))
  ..on('GET /me/notifications/unread-count', (_) => ok({'count': 0}))
  ..on('GET /workspace/level-labels', (_) => ok(<String, Object>{}))
  ..on('GET /calendar/me', (_) => ok({'items': <Object>[]}))
  ..on('GET /attendance/me/today', (_) => ok(<Object>[]))
  ..on('GET /student/classes', (_) => ok(<Object>[]));

Session _student() =>
    Session.fromPayload({...sessionPayload(), 'role': 'STUDENT'});

void main() {
  test('Help is a built page that points at the website', () {
    expect(AppRoutes.built, contains(AppRoutes.help));
    expect(appMenuPages.map((i) => i.route), isNot(contains('/help')));
    expect(helpUri().toString(), '${AppConfig.webBaseUrl}/help');
  });

  for (final size in [const Size(360, 740), const Size(1024, 1366)]) {
    testWidgets('opens the website\'s Help (${size.width.toInt()} px)', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final opened = <Uri>[];
      final app = await pumpInstructorApp(
        tester,
        api: _api(),
        session: _student(),
        openedLinks: opened,
      );
      app.read(routerProvider).go(AppRoutes.help);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('help-screen')), findsOneWidget);
      expect(find.text(_en.appHelpBody), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text(_en.appHelpOpen));
      await tester.pump();
      expect(opened, [helpUri()]);
    });
  }

  testWidgets('in Bangla', (tester) async {
    final app = await pumpInstructorApp(
      tester,
      api: _api(),
      session: _student(),
      prefs: {'language': 'bn'},
    );
    app.read(routerProvider).go(AppRoutes.help);
    await tester.pumpAndSettle();
    expect(find.text(_bn.helpTitle), findsWidgets);
    expect(find.text(_bn.appHelpOpen), findsOneWidget);
  });
}
