import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:instructor_app/core/api/api_exception.dart';
import 'package:instructor_app/core/routing/app_router.dart';
import 'package:instructor_app/core/widgets/status_pill.dart';
import 'package:instructor_app/features/fees/screens/fee_sheets.dart';
import 'package:instructor_app/features/fees/screens/fees_screen.dart';
import 'package:instructor_app/l10n/generated/app_localizations_bn.dart';
import 'package:instructor_app/l10n/generated/app_localizations_en.dart';

import '../../helpers/fake_api.dart';
import '../../helpers/fake_fees.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
final _bn = AppLocalizationsBn();

Future<void> _open(WidgetTester tester, FakeApi api, {String? lang}) async {
  final app = await pumpInstructorApp(
    tester,
    api: api,
    session: feeOwner(),
    prefs: {'language': ?lang},
  );
  app.read(routerProvider).go(AppRoutes.fees);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder _inRow(String student, Finder f) =>
    find.descendant(of: find.byKey(Key('fee-row-$student')), matching: f);

Finder _pill(String student, String label) => _inRow(
  student,
  find.byWidgetPredicate((w) => w is StatusPill && w.label == label),
);

void main() {
  test('amounts typed in Bangla or English digits', () {
    expect(parseAmount('১,৫০০'), 1500);
    expect(parseAmount(' 250.5 '), 250.5);
    expect(parseAmount(''), isNull);
    expect(parseAmount('abc'), isNull);
    expect(amountText(1500), '1500');
    expect(amountText(12.5), '12.5');
  });

  testWidgets('the month: totals, each student with fee, paid and owed', (
    tester,
  ) async {
    final api = fakeFeesApi(FakeFeeServer());
    await _open(tester, api);
    expect(find.text(_en.feesTitle), findsWidgets);
    expect(
      api.to('GET /fees/sections/$feeSection').single.query['month'],
      '2026-12',
    );
    expect(find.text(_en.feesTotalsExpected), findsOneWidget);
    expect(find.text('৳3,000'), findsOneWidget); // expected
    expect(find.text(_en.feesTotalsCounts(1, 0, 1)), findsOneWidget);
    expect(find.text('1. Karim Hasan'), findsOneWidget);
    expect(_pill('st1', _en.feesStatusesUNPAID), findsOneWidget);
    expect(_inRow('st1', find.text(_en.feesOverdue)), findsOneWidget);
    expect(_pill('st2', _en.feesStatusesPAID), findsOneWidget);
    // Paid in full only where something is owed.
    expect(find.byKey(const Key('fee-full-st1')), findsOneWidget);
    expect(find.byKey(const Key('fee-full-st2')), findsNothing);
    // This month is the last; earlier months can be opened.
    final next = tester.widget<IconButton>(find.byKey(const Key('fees-next')));
    expect(next.onPressed, isNull);
    await tester.tap(find.byKey(const Key('fees-previous')));
    await tester.pumpAndSettle();
    expect(
      api.to('GET /fees/sections/$feeSection').last.query['month'],
      '2026-11',
    );
    expect(find.text('November 2026'), findsWidgets);
  });

  testWidgets('paid in full: cash, the whole amount owed', (tester) async {
    final api = fakeFeesApi(FakeFeeServer());
    await _open(tester, api);
    await _tap(tester, find.byKey(const Key('fee-full-st1')));
    expect(api.to('POST /fees/dues/d1/payments').single.body, {
      'amount': 1500.0,
      'method': 'CASH',
    });
    expect(find.text(_en.feesPaymentSavedFor('Karim Hasan')), findsOneWidget);
    expect(_pill('st1', _en.feesStatusesPAID), findsOneWidget);
    expect(find.byKey(const Key('fee-full-st1')), findsNothing);
  });

  testWidgets('a part payment by bKash with a reference', (tester) async {
    final api = fakeFeesApi(FakeFeeServer());
    await _open(tester, api);
    await _tap(tester, find.byKey(const Key('fee-payments-st1')));
    expect(find.byKey(const Key('fee-payment-sheet')), findsOneWidget);
    expect(find.text(_en.feesPaymentNone), findsOneWidget);
    await tester.enterText(find.byKey(const Key('pay-amount')), '৫০০');
    await _tap(tester, find.byKey(const Key('pay-method')));
    await tester.tap(find.text(_en.feesMethodsBKASH).last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pay-reference')), 'TRX9');
    await _tap(tester, find.byKey(const Key('pay-save')));
    final body = api.to('POST /fees/dues/d1/payments').single.body! as Map;
    expect(body['amount'], 500.0);
    expect(body['method'], 'BKASH');
    expect(body['reference'], 'TRX9');
    expect(body['paid_on'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
    // The sheet stays open with the new money and the payment listed.
    expect(find.byKey(const Key('pay-done')), findsOneWidget);
    expect(
      find.text(_en.feesPaymentSummary('৳1,500', '৳500', '৳1,000')),
      findsOneWidget,
    );
    expect(find.textContaining('· TRX9'), findsOneWidget);
    // The class behind it is read again.
    expect(api.to('GET /fees/sections/$feeSection').length, 2);
    Navigator.of(tester.element(find.byKey(const Key('pay-done')))).pop();
    await tester.pumpAndSettle();
    expect(_pill('st1', _en.feesStatusesPARTIAL), findsOneWidget);
  });

  testWidgets('more than is owed: Save waits; the server\'s refusal shows', (
    tester,
  ) async {
    final api = fakeFeesApi(
      FakeFeeServer(),
      pay: (_) => apiError(409, code: 'FEES_OVERPAYMENT'),
    );
    await _open(tester, api);
    await _tap(tester, find.byKey(const Key('fee-payments-st1')));
    await tester.enterText(find.byKey(const Key('pay-amount')), '2000');
    await tester.pump();
    final save = find.descendant(
      of: find.byKey(const Key('pay-save')),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    );
    expect(tester.widget<ButtonStyleButton>(save).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('pay-amount')), '1500');
    await _tap(tester, find.byKey(const Key('pay-save')));
    expect(find.text(_en.feesErrorsFEESOVERPAYMENT), findsOneWidget);
  });

  testWidgets('a waived month: nothing to pay, FEES_WAIVED in words', (
    tester,
  ) async {
    final server = FakeFeeServer();
    server.due('d1').adjustment = {
      'kind': 'WAIVER',
      'value': null,
      'reason': null,
    };
    await _open(tester, fakeFeesApi(server));
    expect(_pill('st1', _en.feesStatusesWAIVED), findsNWidgets(2));
    await _tap(tester, find.byKey(const Key('fee-payments-st1')));
    expect(find.text(_en.feesPaymentWaived), findsOneWidget);
    expect(find.byKey(const Key('pay-save')), findsNothing);
    expect(
      feeErrorText(
        _en,
        const ApiException(kind: ApiErrorKind.conflict, code: 'FEES_WAIVED'),
      ),
      _en.feesErrorsFEESWAIVED,
    );
  });

  testWidgets('void a payment: needs a reason of three letters', (
    tester,
  ) async {
    final api = fakeFeesApi(FakeFeeServer());
    await _open(tester, api);
    await _tap(tester, find.byKey(const Key('fee-payments-st2')));
    expect(find.text(_en.feesPaymentNothingOwed), findsOneWidget);
    expect(find.textContaining('· TRX1'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('void-p1')));
    await tester.enterText(find.byKey(const Key('void-reason')), 'no');
    await tester.pump();
    final confirm = find.descendant(
      of: find.byKey(const Key('void-confirm')),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    );
    expect(tester.widget<ButtonStyleButton>(confirm).onPressed, isNull);
    await tester.enterText(
      find.byKey(const Key('void-reason')),
      'Wrong student',
    );
    await _tap(tester, find.byKey(const Key('void-confirm')));
    expect(api.to('POST /fees/payments/p1/void').single.body, {
      'reason': 'Wrong student',
    });
    expect(find.text(_en.feesPaymentVoided), findsOneWidget);
    expect(
      find.text(_en.feesPaymentVoidedBecause('Wrong student')),
      findsOneWidget,
    );
    // Owed again: the payment form is back.
    expect(find.byKey(const Key('pay-save')), findsOneWidget);
  });

  testWidgets('a discount in percent, then removed', (tester) async {
    final api = fakeFeesApi(FakeFeeServer());
    await _open(tester, api);
    await _tap(tester, find.byKey(const Key('fee-discount-st1')));
    await _tap(tester, find.byKey(const Key('discount-DISCOUNT_PERCENT')));
    await tester.enterText(find.byKey(const Key('discount-value')), '120');
    await tester.pump();
    final save = find.descendant(
      of: find.byKey(const Key('discount-save')),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    );
    expect(tester.widget<ButtonStyleButton>(save).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('discount-value')), '10');
    await tester.enterText(find.byKey(const Key('discount-reason')), 'Sibling');
    await _tap(tester, find.byKey(const Key('discount-save')));
    expect(
      api
          .to('PUT /fees/sections/$feeSection/students/st1/adjustment')
          .single
          .body,
      {'kind': 'DISCOUNT_PERCENT', 'value': 10.0, 'reason': 'Sibling'},
    );
    expect(find.text(_en.feesDiscountSaved), findsOneWidget);
    expect(
      _inRow('st1', find.text(_en.feesAdjustmentDISCOUNTPERCENT('10'))),
      findsOneWidget,
    );
    expect(_inRow('st1', find.text('৳1,350')), findsWidgets);
    // Let the saved message go before opening it again.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await _tap(tester, find.byKey(const Key('fee-discount-st1')));
    await _tap(tester, find.byKey(const Key('discount-NONE')));
    await _tap(tester, find.byKey(const Key('discount-save')));
    expect(
      api.to('DELETE /fees/sections/$feeSection/students/st1/adjustment'),
      hasLength(1),
    );
    expect(find.text(_en.feesDiscountRemoved), findsOneWidget);
  });

  testWidgets('a class with no monthly fee: set it', (tester) async {
    final api = fakeFeesApi(FakeFeeServer());
    await _open(tester, api);
    await _tap(tester, find.byKey(const Key('fees-section')));
    await tester.tap(find.text('Class 7 B').last);
    await tester.pumpAndSettle();
    expect(find.text(_en.feesNoPlan), findsOneWidget);
    await _tap(tester, find.text(_en.feesPlanSet));
    expect(find.text(_en.feesPlanTitle), findsOneWidget);
    await tester.enterText(find.byKey(const Key('plan-amount')), '1200');
    await tester.enterText(find.byKey(const Key('plan-due-day')), '29');
    await tester.pump();
    final save = find.descendant(
      of: find.byKey(const Key('plan-save')),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    );
    expect(tester.widget<ButtonStyleButton>(save).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('plan-due-day')), '5');
    await _tap(tester, find.byKey(const Key('plan-save')));
    expect(api.to('PUT /fees/sections/$freeSection/plan').single.body, {
      'monthly_amount': 1200.0,
      'due_day': 5,
      'start_month': '2026-12',
    });
    expect(find.text(_en.feesPlanSaved), findsOneWidget);
    expect(find.text(_en.feesNoPlan), findsNothing);
  });

  testWidgets('reminders: asked first; cancel sends nothing', (tester) async {
    final api = fakeFeesApi(FakeFeeServer());
    await _open(tester, api);
    await _tap(tester, find.byKey(const Key('fees-remind')));
    expect(find.text(_en.feesRemindersTitle), findsOneWidget);
    expect(find.text(_en.feesRemindersDetail(1)), findsOneWidget);
    await _tap(tester, find.byKey(const Key('fees-remind-cancel')));
    expect(api.to('POST /fees/sections/$feeSection/reminders'), isEmpty);
    await _tap(tester, find.byKey(const Key('fees-remind')));
    await _tap(tester, find.byKey(const Key('fees-remind-confirm')));
    expect(
      api.to('POST /fees/sections/$feeSection/reminders').single.query['month'],
      '2026-12',
    );
    expect(find.text(_en.feesRemindersSent(1, 2)), findsOneWidget);
  });

  for (final code in [
    'FEES_STAFF_ONLY',
    'FEES_MONTH_OUT_OF_RANGE',
    'FEES_NO_PLAN',
  ]) {
    testWidgets('a sheet refused: $code in the web\'s words', (tester) async {
      await _open(
        tester,
        fakeFeesApi(FakeFeeServer(), sheet: (_) => apiError(409, code: code)),
      );
      final words = switch (code) {
        'FEES_STAFF_ONLY' => _en.feesErrorsFEESSTAFFONLY,
        'FEES_MONTH_OUT_OF_RANGE' => _en.feesErrorsFEESMONTHOUTOFRANGE,
        _ => _en.feesErrorsFEESNOPLAN,
      };
      expect(find.text(words), findsOneWidget);
    });
  }

  testWidgets('fees off for the plan: locked, no "try again"', (tester) async {
    await _open(
      tester,
      fakeFeesApi(
        FakeFeeServer(),
        feesOn: false,
        overview: (_) =>
            apiError(403, code: 'FEATURE_NOT_IN_PLAN', feature: 'fees'),
      ),
    );
    expect(find.byKey(const Key('feature-locked')), findsOneWidget);
    expect(find.text(_en.uiErrorRetry), findsNothing);
  });

  testWidgets('no classes yet', (tester) async {
    await _open(
      tester,
      fakeFeesApi(
        FakeFeeServer(),
        overview: (_) => ok({
          'month': '2026-12',
          'this_month': '2026-12',
          'sections': <Object>[],
          'totals': {'students': 0},
        }),
      ),
    );
    expect(find.text(_en.feesNoSections), findsOneWidget);
  });

  for (final (name, size) in [
    ('a 360 px phone in Bangla', const Size(360, 780)),
    ('a tablet in Bangla', const Size(1280, 800)),
  ]) {
    testWidgets(name, (tester) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await _open(tester, fakeFeesApi(FakeFeeServer()), lang: 'bn');
      expect(find.text(_bn.feesTitle), findsWidgets);
      expect(find.text('৳৩,০০০'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('fee-payments-st1')));
      expect(find.text(_bn.feesPaymentRecord), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
