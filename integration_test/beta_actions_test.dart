// Uses the 0.2.0 features on BETA for real, through the app's screens. Unlike
// the walk (beta_walk_test.dart), this CHANGES beta data, so it only runs the
// parts named in BETA_ACTIONS and only with the accounts the backend set up
// for it (tes-taker #374):
//
//   fees      demo.owner: set Class 6 A's monthly fee if it has none, pay one
//             student in full, record and void a part payment for another,
//             give a third a discount, and open "Send reminders" but cancel
//             at the confirm step (beta's guardian numbers get real SMS).
//   rollcall  demo.teacher1: take today's roll call in the roll-call class
//             that starts at ROLLCALL_TIME (default 7:00; Demo School Class
//             7 A), with EVERY student present: an absent or late mark can
//             send a real SMS to guardians on beta. A class whose roll is
//             already taken is left alone.
//   delete    delete.test3 (owns a school) is told to hand over first;
//             delete.test1 (a student) deletes with the password, is signed
//             out, and can't sign in again. delete.test2 is left for the
//             iPhone check. Ask the backend to re-seed after a run.
//   request   demo.owner: on More features, ask for the first locked feature
//             (it then shows "Requested"), or, once the platform has
//             answered, report how each request shows ("Not approved" with
//             its reason and "Request again").
//
// Never the shared demo accounts for deletion. Run on a spare emulator:
//
//   flutter test integration_test/beta_actions_test.dart -d <emulator> \
//     --dart-define-from-file=<path to beta.env> \
//     --dart-define=BETA_ACTIONS=fees,rollcall,delete
//
// Results print as lines starting with "ACT|": part|step|result|detail.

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
import 'package:instructor_app/core/widgets/app_button.dart';
import 'package:instructor_app/core/widgets/state_views.dart';
import 'package:instructor_app/features/auth/data/auth_repository.dart';
import 'package:instructor_app/features/auth/screens/login_screen.dart';
import 'package:instructor_app/l10n/generated/app_localizations.dart';

const _password = String.fromEnvironment('BETA_TEST_PASSWORD');
const _actions = String.fromEnvironment('BETA_ACTIONS');
const _rollCallTime = String.fromEnvironment(
  'ROLLCALL_TIME',
  defaultValue: '7:00',
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'use the 0.2.0 features on beta',
    (tester) async {
      await initializeDateFormatting();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('language', 'en');
      final c = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      await c.read(sessionHolderProvider).restore();
      await tester.pumpWidget(
        UncontrolledProviderScope(container: c, child: const InstructorApp()),
      );
      final run = _Run(tester, c);
      final parts = _actions.split(',').map((s) => s.trim()).toSet();
      if (parts.contains('fees')) await run.fees();
      if (parts.contains('rollcall')) await run.rollCall();
      if (parts.contains('delete')) await run.deletion();
      if (parts.contains('request')) await run.featureRequest();
      await run.signOut();
      // ignore: avoid_print
      print('ACT_DONE|ok=${run.ok}|problems=${run.bad}');
    },
    timeout: const Timeout(Duration(minutes: 30)),
    skip: _password.isEmpty || _actions.isEmpty,
  );
}

class _Run {
  _Run(this.tester, this.c);

  final WidgetTester tester;
  final ProviderContainer c;
  var ok = 0;
  var bad = 0;
  var _part = '';

  void log(String step, bool passed, [String detail = '']) {
    passed ? ok++ : bad++;
    // ignore: avoid_print
    print(
      'ACT|$_part|$step|${passed ? 'OK' : 'FAIL'}|'
      '${detail.replaceAll('|', '/').replaceAll('\n', ' ')}',
    );
  }

  bool has(Finder f) => f.evaluate().isNotEmpty;

  Finder key(String k) => find.byKey(Key(k));

  /// Widgets whose key starts with [prefix], e.g. every fee row.
  List<String> keysStarting(String prefix) => [
    for (final e
        in find
            .byWidgetPredicate(
              (w) =>
                  w.key is ValueKey<String> &&
                  (w.key! as ValueKey<String>).value.startsWith(prefix),
            )
            .evaluate())
      ((e.widget.key! as ValueKey<String>).value).substring(prefix.length),
  ];

  Future<void> settle({int seconds = 20}) async {
    var quiet = 0;
    for (var i = 0; i < seconds * 4 && quiet < 4; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      await tester.pump();
      final busy =
          has(find.byType(LoadingView)) ||
          has(find.byType(CircularProgressIndicator)) ||
          has(find.byType(LinearProgressIndicator));
      quiet = busy ? 0 : quiet + 1;
    }
  }

  Future<void> tap(Finder f) async {
    await tester.ensureVisible(f.first);
    await tester.pump();
    await tester.tap(f.first);
    await settle();
  }

  Future<void> type(String k, String text) async {
    final f = find.descendant(
      of: key(k),
      matching: find.byType(TextField),
      matchRoot: true,
    );
    await tester.ensureVisible(f.first);
    await tester.enterText(f.first, text);
    await tester.pump();
  }

  Future<void> go(String route) async {
    c.read(routerProvider).go(route);
    await settle();
  }

  Future<void> signOut() async {
    if (c.read(sessionProvider) != null) {
      await c.read(authRepositoryProvider).logout();
      await settle();
    }
  }

  /// Signs in through the login screen; true when a session started.
  Future<bool> signIn(String email) async {
    await signOut();
    await settle();
    if (!has(find.byType(LoginScreen))) return false;
    await type('login-identifier', email);
    await type('login-password', _password);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(seconds: 30);
    return c.read(sessionProvider) != null;
  }

  /// The visible texts, to say what a failure looked like.
  String visible() => find
      .byType(Text)
      .evaluate()
      .map((e) => (e.widget as Text).data)
      .whereType<String>()
      .where((t) => t.trim().isNotEmpty)
      .take(8)
      .join(' / ');

  /// The payments that can still be voided, in the open payment sheet.
  List<String> paymentIds() => [
    for (final k in keysStarting('void-'))
      if (!const {'reason', 'keep', 'confirm'}.contains(k)) k,
  ];

  void closeSheet(String doneKey) {
    if (has(key(doneKey))) {
      Navigator.of(tester.element(key(doneKey))).pop();
    }
  }

  Future<void> fees() async {
    _part = 'fees';
    if (!await signIn('demo.owner@yopmail.com')) {
      return log('sign in', false, visible());
    }
    await go('/fees');
    log('open', has(key('fees-section')), visible());
    if (has(key('fees-no-plan'))) {
      await tap(
        find.descendant(
          of: key('fees-no-plan'),
          matching: find.byType(AppButton),
        ),
      );
      await type('plan-amount', '1200');
      await type('plan-due-day', '10');
      await tap(key('plan-save'));
      await settle();
      log('set monthly fee', !has(key('fees-no-plan')), visible());
    } else {
      log('set monthly fee', true, 'already set');
    }
    final students = keysStarting('fee-payments-');
    log('rows', students.length >= 3, '${students.length} students');
    if (students.length < 3) return;

    // Pay the first in full (if they owe anything).
    final first = students[0];
    if (has(key('fee-full-$first'))) {
      await tap(key('fee-full-$first'));
      await settle();
      log('pay in full', !has(key('fee-full-$first')), visible());
    } else {
      log('pay in full', true, 'nothing owed');
    }

    // A part payment for the second, then void it.
    final second = students[1];
    await tap(key('fee-payments-$second'));
    await type('pay-amount', '300');
    await tap(key('pay-save'));
    final voids = paymentIds();
    log(
      'part payment',
      voids.isNotEmpty && !has(key('pay-problem')),
      visible(),
    );
    // Void every payment of this student, so a re-run leaves no stray test
    // money behind.
    for (final id in voids) {
      await tap(key('void-$id'));
      await type('void-reason', 'Beta test entry, voided');
      await tap(key('void-confirm'));
      log('void', !paymentIds().contains(id), visible());
    }
    closeSheet('pay-done');
    await settle();

    // A discount for the third.
    final third = students[2];
    await tap(key('fee-discount-$third'));
    await tap(key('discount-DISCOUNT_AMOUNT'));
    await type('discount-value', '100');
    await type('discount-reason', 'Beta test discount');
    await tap(key('discount-save'));
    await settle();
    log('discount', !has(key('discount-save')), visible());

    // Reminders: the confirm step only. Beta sends real SMS (tes-taker #374).
    if (has(key('fees-remind'))) {
      await tap(key('fees-remind'));
      final asked = has(key('fees-remind-confirm'));
      if (asked) await tap(key('fees-remind-cancel'));
      log(
        'reminders confirm, then cancel',
        asked && !has(key('fees-remind-confirm')),
      );
    } else {
      log('reminders confirm, then cancel', false, 'no button');
    }
    log('no errors on screen', !has(find.byType(ErrorView)), visible());
  }

  Future<void> rollCall() async {
    _part = 'rollcall';
    if (!await signIn('demo.teacher1@yopmail.com')) {
      return log('sign in', false, visible());
    }
    await go('/attendance');
    final slots = keysStarting('session-');
    final rows = <String>[];
    log('today\'s classes', slots.isNotEmpty, '${slots.length} classes');
    for (final slot in slots) {
      await go('/attendance');
      if (!has(key('session-$slot'))) continue;
      final row = find
          .descendant(of: key('session-$slot'), matching: find.byType(Text))
          .evaluate()
          .map((e) => (e.widget as Text).data ?? '')
          .join(' ');
      rows.add(row);
      if (!row.contains(_rollCallTime)) continue;
      await tap(key('session-$slot'));
      await settle();
      if (!has(key('roll-call'))) continue;
      log('roll-call class found', true, row);
      if (has(key('roll-call-closed'))) {
        return log('open for roll call', false, visible());
      }
      final l10n = lookupAppLocalizations(const Locale('en'));
      if (has(find.text(l10n.classAttendanceRollCallTaken))) {
        return log('already taken: left alone', true, slot);
      }
      final students = keysStarting('roll-absent-');
      log('students listed', students.isNotEmpty, '${students.length}');
      if (students.isEmpty) return;
      // Everyone present: tick nobody. Make sure no box is ticked.
      final ticked = [
        for (final id in students)
          if (tester.widget<CheckboxListTile>(key('roll-absent-$id')).value ==
              true)
            id,
      ];
      if (ticked.isNotEmpty) {
        return log(
          'all present before saving',
          false,
          '${ticked.length} ticked',
        );
      }
      await tap(key('roll-call-save'));
      await settle();
      log(
        'saved',
        !has(key('roll-call-problem')),
        has(key('roll-call-state')) ? visible() : 'no state line',
      );
      return;
    }
    log(
      'roll-call class found',
      false,
      'none at $_rollCallTime today for demo.teacher1: ${rows.join(' ; ')}',
    );
  }

  Future<void> featureRequest() async {
    _part = 'request';
    if (!await signIn('demo.owner@yopmail.com')) {
      return log('sign in', false, visible());
    }
    await go('/features');
    final l10n = lookupAppLocalizations(const Locale('en'));
    final rows = keysStarting('feature-')
        .where(
          (k) =>
              !k.startsWith('group-') &&
              !k.startsWith('request-') &&
              !k.startsWith('rejected-'),
        )
        .toList();
    log('features listed', rows.isNotEmpty, '${rows.length}');
    Future<void> show(String k) async {
      if (!has(key('feature-$k'))) {
        await tester.scrollUntilVisible(
          key('feature-$k'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
      }
      await tester.ensureVisible(key('feature-$k'));
      await settle();
    }

    String state(String k) {
      Finder inRow(Finder f) =>
          find.descendant(of: key('feature-$k'), matching: f);
      if (has(inRow(find.text(l10n.featuresPageIncluded)))) return 'included';
      if (has(inRow(find.text(l10n.featuresPageRequested)))) return 'requested';
      if (has(inRow(find.text(l10n.featuresPageRejected)))) return 'rejected';
      return 'locked';
    }

    final rejected = [
      for (final k in rows)
        if (state(k) == 'rejected') k,
    ];
    final requested = [
      for (final k in rows)
        if (state(k) == 'requested') k,
    ];
    if (rejected.isNotEmpty || requested.isNotEmpty) {
      for (final k in rejected) {
        await show(k);
        log(
          'rejected: $k',
          has(
            find.descendant(
              of: key('feature-$k'),
              matching: find.text(l10n.featuresPageRequestAgain),
            ),
          ),
          has(key('feature-rejected-reason-$k'))
              ? 'with a reason'
              : 'no reason',
        );
      }
      for (final k in requested) {
        log('pending: $k', true);
      }
      return;
    }
    final locked = rows.firstWhere(
      (k) => state(k) == 'locked',
      orElse: () => '',
    );
    if (locked.isEmpty) return log('a locked feature to ask for', false);
    await tap(
      find.descendant(
        of: key('feature-$locked'),
        matching: find.text(l10n.featuresPageRequest),
      ),
    );
    await type(
      'feature-request-note',
      'Beta test of feature requests from the app',
    );
    await tap(find.text(l10n.featuresPageSend));
    await settle();
    await show(locked);
    log('asked for $locked', state(locked) == 'requested', visible());
    // Shown again after a fresh load: it comes from the server now.
    await go('/today');
    await go('/features');
    await show(locked);
    log('still requested after reload', state(locked) == 'requested');
  }

  Future<void> deletion() async {
    _part = 'delete';
    // An owner is told to hand the school over first.
    if (await signIn('delete.test3@yopmail.com')) {
      await go('/account/delete');
      await settle();
      log('owner must hand over', has(key('delete-owner')), visible());
    } else {
      log('owner sign in', false, visible());
    }

    // A student deletes with the password.
    if (!await signIn('delete.test1@yopmail.com')) {
      return log('student sign in', false, visible());
    }
    await go('/account/delete');
    if (has(key('delete-by-password'))) await tap(key('delete-by-password'));
    await type('delete-password', _password);
    await type('delete-reason', 'Beta test of account deletion');
    await tap(key('delete-understand'));
    await tap(key('delete-submit'));
    await tap(key('delete-confirm'));
    await settle(seconds: 30);
    log(
      'deleted and signed out',
      c.read(sessionProvider) == null && has(find.byType(LoginScreen)),
      visible(),
    );
    final again = await signIn('delete.test1@yopmail.com');
    log('cannot sign in again', !again, visible());
  }
}
