// A walk of every demo role on BETA: signs in as each
// account through the real login screen, opens every page its menu shows
// (plus account, notifications, help and features) and records whether each
// page loaded, showed an error, was locked, overflowed or threw. It only
// reads: it opens pages and never presses a button that changes anything.
//
// Not part of CI, and skipped unless the beta password is passed. Run it on
// a spare emulator, because a device test reinstalls the app and drops its
// signed-in session:
//
//   flutter test integration_test/beta_walk_test.dart -d <emulator> \
//     --dart-define-from-file=<path to beta.env> \
//     --dart-define=WALK_LANGUAGE=en
//
// (`flutter drive` cannot run it in release mode, and crashed in profile
// mode on 5 Dec 2026, so it runs as a debug build.)
//
// beta.env holds BETA_TEST_PASSWORD (never in this repository). Results print
// as lines starting with "WALK|": account|width|language|route|result|detail.
// Choose the screen size first, e.g. `adb shell wm size 1280x800` for a
// tablet, and WALK_ACCOUNTS=a@x,b@y to walk only some accounts.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:instructor_app/app.dart';
import 'package:instructor_app/core/api/api_providers.dart';
import 'package:instructor_app/core/l10n/language_controller.dart';
import 'package:instructor_app/core/routing/app_router.dart';
import 'package:instructor_app/core/widgets/state_views.dart';
import 'package:instructor_app/features/auth/data/auth_repository.dart';
import 'package:instructor_app/features/auth/screens/login_screen.dart';
import 'package:instructor_app/features/shell/data/entitlements.dart';
import 'package:instructor_app/features/shell/menu/menu_panel.dart';
import 'package:instructor_app/features/shell/screens/not_yet_screen.dart';

const _password = String.fromEnvironment('BETA_TEST_PASSWORD');
const _language = String.fromEnvironment('WALK_LANGUAGE', defaultValue: 'en');
const _only = String.fromEnvironment('WALK_ACCOUNTS');

/// The brief's accounts (demo, Sunrise, IELTS students 09–10, platform).
const _accounts = [
  'demo.owner@yopmail.com',
  'demo.admin@yopmail.com',
  'demo.staff@yopmail.com',
  'demo.teacher1@yopmail.com',
  'demo.student1@yopmail.com',
  'demo.student2@yopmail.com',
  'demo.student3@yopmail.com',
  'demo.student4@yopmail.com',
  'demo.student5@yopmail.com',
  'demo.student6@yopmail.com',
  'demo.solo@yopmail.com',
  'demo.branch@yopmail.com',
  'sun.owner@yopmail.com',
  'sun.admin@yopmail.com',
  'sun.staff1@yopmail.com',
  'sun.teacher1@yopmail.com',
  'sun.student01@yopmail.com',
  'sun.solo@yopmail.com',
  'ielts.owner@yopmail.com',
  'ielts.teacher1@yopmail.com',
  'ielts.student09@yopmail.com',
  'ielts.student10@yopmail.com',
  'ielts.branch@yopmail.com',
  'test.platform@yopmail.com',
];

/// Pages every signed-in person has, beside the menu.
const _always = ['/account', '/notifications', '/help', '/features'];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'walk every role on beta',
    (tester) async {
      await initializeDateFormatting();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('language', _language);
      final c = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      await c.read(sessionHolderProvider).restore();
      await tester.pumpWidget(
        UncontrolledProviderScope(container: c, child: const InstructorApp()),
      );
      final width =
          tester.view.physicalSize.width / tester.view.devicePixelRatio;

      // Layout and build errors are recorded per page instead of stopping the
      // walk.
      final problems = <String>[];
      final previous = FlutterError.onError;
      FlutterError.onError = (d) =>
          problems.add(d.exceptionAsString().split('\n').first);
      addTearDown(() => FlutterError.onError = previous);

      final accounts = _only.isEmpty ? _accounts : _only.split(',');
      var ok = 0;
      var bad = 0;
      for (final email in accounts) {
        void log(String route, String result, [String detail = '']) {
          // ignore: avoid_print
          print(
            'WALK|$email|${width.round()}|$_language|$route|$result|'
            '${detail.replaceAll('|', '/').replaceAll('\n', ' ')}',
          );
          const fine = {'OK', 'LOCKED', 'NO_WORKSPACE'};
          fine.contains(result) ? ok++ : bad++;
        }

        if (c.read(sessionProvider) != null) {
          await c.read(authRepositoryProvider).logout();
          await _settle(tester);
        }
        await _settle(tester);
        if (find.byType(LoginScreen).evaluate().isEmpty) {
          log('/login', 'NO_LOGIN');
          continue;
        }
        await tester.enterText(_field('login-identifier'), email);
        await tester.enterText(_field('login-password'), _password);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await _settle(tester, seconds: 30);
        if (c.read(sessionProvider) == null) {
          log('/login', 'SIGN_IN_FAILED', _visibleText(tester));
          continue;
        }
        // Wait for the plan, so the menu is the one the person sees.
        await _settle(tester, seconds: 10);
        // On a phone nothing has asked for the plan yet (the drawer is shut),
        // so ask for it here, or the menu leaves out plan-gated pages.
        await c.read(entitlementsProvider.future);
        await tester.pump();
        final routes = <String>{
          for (final s in c.read(visibleMenuProvider))
            for (final e in s.entries) ...[
              if (e.item != null) e.item!.route,
              for (final i in e.items) i.route,
            ],
          ..._always,
        };
        for (final route in routes) {
          problems.clear();
          c.read(routerProvider).go(route);
          await _settle(tester);
          final shown = tester.takeException();
          if (shown != null) problems.add('$shown'.split('\n').first);
          final locked = find.byKey(const Key('feature-locked'));
          if (problems.isNotEmpty) {
            log(route, 'EXCEPTION', problems.toSet().join('; '));
          } else if (find.byType(NotYetScreen).evaluate().isNotEmpty) {
            log(route, 'NOT_YET');
          } else if (locked.evaluate().isNotEmpty) {
            log(route, 'LOCKED');
          } else if (find
              .byKey(const Key('no-workspace'))
              .evaluate()
              .isNotEmpty) {
            // Expected for someone in no school: "open an organisation first".
            log(route, 'NO_WORKSPACE');
          } else if (find.byType(ErrorView).evaluate().isNotEmpty) {
            log(route, 'ERROR', _visibleText(tester));
          } else if (find.byType(LoadingView).evaluate().isNotEmpty) {
            log(route, 'STILL_LOADING');
          } else {
            log(route, 'OK');
          }
        }
      }
      if (c.read(sessionProvider) != null) {
        await c.read(authRepositoryProvider).logout();
        await _settle(tester);
      }
      // ignore: avoid_print
      print('WALK_DONE|ok=$ok|problems=$bad');
    },
    timeout: const Timeout(Duration(minutes: 90)),
    // Only with beta.env: a plain `flutter test integration_test` run has
    // no password and stays on the fake server.
    skip: _password.isEmpty,
  );
}

Finder _field(String key) =>
    find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField));

/// Waits in real time until nothing is loading for a moment (or [seconds]).
Future<void> _settle(WidgetTester tester, {int seconds = 20}) async {
  var quiet = 0;
  for (var i = 0; i < seconds * 4 && quiet < 4; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await tester.pump();
    final busy =
        find.byType(LoadingView).evaluate().isNotEmpty ||
        find.byType(CircularProgressIndicator).evaluate().isNotEmpty ||
        find.byType(LinearProgressIndicator).evaluate().isNotEmpty;
    quiet = busy ? 0 : quiet + 1;
  }
}

/// The first texts on screen, to say what an error page said.
String _visibleText(WidgetTester tester) => find
    .byType(Text)
    .evaluate()
    .map((e) => (e.widget as Text).data)
    .whereType<String>()
    .where((t) => t.trim().isNotEmpty)
    .take(6)
    .join(' / ');
