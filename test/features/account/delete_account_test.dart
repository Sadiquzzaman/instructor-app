import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:instructor_app/core/api/api_providers.dart';
import 'package:instructor_app/core/auth/session.dart';
import 'package:instructor_app/core/routing/app_router.dart';
import 'package:instructor_app/features/account/data/account_repository.dart';
import 'package:instructor_app/features/account/screens/account_screen.dart';
import 'package:instructor_app/features/account/screens/delete_account_screen.dart';
import 'package:instructor_app/features/auth/screens/login_screen.dart';
import 'package:instructor_app/l10n/generated/app_localizations_bn.dart';
import 'package:instructor_app/l10n/generated/app_localizations_en.dart';

import '../../helpers/fake_api.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
final _bn = AppLocalizationsBn();

// A made-up password for the fake server only.
const _pw = 'fake-only-1234';

FakeApi _api({Object? status}) => FakeApi()
  ..on('GET /auth/contexts', (_) => ok(<Object>[]))
  ..on('GET /me/entitlements', (_) => ok({'features': <String, bool>{}}))
  ..on('GET /me/notifications/unread-count', (_) => ok({'count': 0}))
  ..on('GET /workspace/level-labels', (_) => ok(<String, Object>{}))
  ..on('GET /teacher-requests/me', (_) => ok(null))
  ..on('GET /me/notification-prefs', (_) => ok(<Object>[]))
  ..on('GET /auth/sessions', (_) => ok(<Object>[]))
  ..on(
    'GET /auth/profile',
    (_) => ok({
      'full_name': 'Test Student',
      'role': 'STUDENT',
      'email': null,
      'phone': null,
      'is_verified': true,
      'created_at': '2026-01-05T10:00:00.000Z',
    }),
  )
  ..on('GET /me/account-deletion', (_) => ok(status ?? {'canDelete': true}))
  ..on(
    'POST /me/account-deletion/otp',
    (_) => ok({'maskedPhone': '01•••••••00'}),
  )
  ..on('POST /me/account-deletion', (_) => ok({'deleted': true}));

Session _student() =>
    Session.fromPayload({...sessionPayload(), 'role': 'STUDENT'});

Future<ProviderContainer> _open(
  WidgetTester tester,
  FakeApi api, {
  String language = 'en',
}) async {
  final app = await pumpInstructorApp(
    tester,
    api: api,
    session: _student(),
    prefs: {'language': language},
  );
  app.read(routerProvider).go(AppRoutes.accountDelete);
  await tester.pumpAndSettle();
  return app;
}

Future<void> _show(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(
    f,
    200,
    scrollable: find
        .descendant(
          of: find.byType(DeleteAccountScreen),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await _show(tester, f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  final field = find.descendant(
    of: find.byKey(Key(key)),
    matching: find.byType(TextField),
  );
  await _show(tester, field);
  await tester.enterText(field, text);
  await tester.pump();
}

bool _submitEnabled(WidgetTester tester) =>
    tester
        .widget<ButtonStyleButton>(
          find.descendant(
            of: find.byKey(const Key('delete-submit')),
            matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
          ),
        )
        .onPressed !=
    null;

void main() {
  test('the status reads both answers', () {
    expect(DeletionStatus.fromJson({'canDelete': true}).canDelete, isTrue);
    final owner = DeletionStatus.fromJson({
      'canDelete': false,
      'code': 'OWNER_MUST_TRANSFER',
      'organizations': [
        {'id': 'o1', 'name': 'Demo School'},
      ],
    });
    expect(owner.canDelete, isFalse);
    expect(owner.ownedOrganizations, ['Demo School']);
    expect(DeletionStatus.fromJson(null).canDelete, isFalse);
  });

  testWidgets('Account has a Delete account card that opens the screen', (
    tester,
  ) async {
    final app = await pumpInstructorApp(
      tester,
      api: _api(),
      session: _student(),
    );
    app.read(routerProvider).go(AppRoutes.account);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('account-delete')),
      200,
      scrollable: find
          .descendant(
            of: find.byType(AccountScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-delete')));
    await tester.pumpAndSettle();
    expect(find.byType(DeleteAccountScreen), findsOneWidget);
    expect(find.text(_en.appDeleteWhatKept), findsOneWidget);
  });

  testWidgets('owners are told to hand over first, with no form', (
    tester,
  ) async {
    await _open(
      tester,
      _api(
        status: {
          'canDelete': false,
          'code': 'OWNER_MUST_TRANSFER',
          'organizations': [
            {'id': 'o1', 'name': 'Demo School'},
          ],
        },
      ),
    );
    expect(find.byKey(const Key('delete-owner')), findsOneWidget);
    expect(find.text(_en.appDeleteOwnerBody('Demo School')), findsOneWidget);
    expect(find.byKey(const Key('delete-submit')), findsNothing);
  });

  testWidgets('with the password: tick first, then confirm, then signed out', (
    tester,
  ) async {
    final api = _api();
    final app = await _open(tester, api);
    expect(_submitEnabled(tester), isFalse);
    await _tap(tester, find.byKey(const Key('delete-understand')));
    expect(_submitEnabled(tester), isTrue);

    // Nothing typed: asks for the password, sends nothing.
    await _tap(tester, find.byKey(const Key('delete-submit')));
    expect(find.text(_en.appDeleteNeedPassword), findsOneWidget);

    await _type(tester, 'delete-password', _pw);
    await _type(tester, 'delete-reason', '  Moving schools  ');
    await _tap(tester, find.byKey(const Key('delete-submit')));
    // The dialog: Cancel sends nothing.
    expect(find.text(_en.appDeleteDialogTitle), findsOneWidget);
    await tester.tap(find.text(_en.uiCancel));
    await tester.pumpAndSettle();
    expect(api.to('POST /me/account-deletion'), isEmpty);

    await _tap(tester, find.byKey(const Key('delete-submit')));
    await tester.tap(find.byKey(const Key('delete-confirm')));
    await tester.pumpAndSettle();
    final sent = api.to('POST /me/account-deletion').single.body as Map;
    expect(sent, {'password': _pw, 'reason': 'Moving schools'});
    expect(app.read(sessionHolderProvider).current, isNull);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text(_en.appDeleteDone), findsOneWidget);
  });

  testWidgets('a wrong password shows on the field and stays signed in', (
    tester,
  ) async {
    final api = _api()
      ..on(
        'POST /me/account-deletion',
        (_) => apiError(400, code: 'INVALID_PASSWORD'),
      );
    final app = await _open(tester, api);
    await _tap(tester, find.byKey(const Key('delete-understand')));
    await _type(tester, 'delete-password', 'wrong-one');
    await _tap(tester, find.byKey(const Key('delete-submit')));
    await tester.tap(find.byKey(const Key('delete-confirm')));
    await tester.pumpAndSettle();
    expect(find.text(_en.appDeleteWrongPassword), findsOneWidget);
    expect(app.read(sessionHolderProvider).current, isNotNull);
  });

  testWidgets('too many tries: OTP_LOCKED says wait', (tester) async {
    final api = _api()
      ..on(
        'POST /me/account-deletion',
        (_) => apiError(429, code: 'OTP_LOCKED'),
      );
    await _open(tester, api);
    await _tap(tester, find.byKey(const Key('delete-understand')));
    await _type(tester, 'delete-password', 'wrong-again');
    await _tap(tester, find.byKey(const Key('delete-submit')));
    await tester.tap(find.byKey(const Key('delete-confirm')));
    await tester.pumpAndSettle();
    expect(find.text(_en.appDeleteLocked), findsOneWidget);
  });

  testWidgets('with a code: send it, a late code is refused, then deleted', (
    tester,
  ) async {
    var expired = true;
    final api = _api()
      ..on(
        'POST /me/account-deletion',
        (_) => expired
            ? apiError(400, code: 'OTP_EXPIRED')
            : ok({'deleted': true}),
      );
    final app = await _open(tester, api);
    await _tap(tester, find.byKey(const Key('delete-by-code')));
    await _tap(tester, find.byKey(const Key('delete-understand')));
    // No code sent yet: Delete stays off.
    expect(_submitEnabled(tester), isFalse);
    await _tap(tester, find.byKey(const Key('delete-send-code')));
    expect(api.to('POST /me/account-deletion/otp'), hasLength(1));
    expect(find.text(_en.appDeleteCodeSent('01•••••••00')), findsOneWidget);
    expect(_submitEnabled(tester), isTrue);

    await _type(tester, 'delete-code', '123456');
    await _tap(tester, find.byKey(const Key('delete-submit')));
    await tester.tap(find.byKey(const Key('delete-confirm')));
    await tester.pumpAndSettle();
    expect(find.text(_en.appCodeExpired), findsOneWidget);

    expired = false;
    await _tap(tester, find.byKey(const Key('delete-submit')));
    await tester.tap(find.byKey(const Key('delete-confirm')));
    await tester.pumpAndSettle();
    final sent = api.to('POST /me/account-deletion').last.body as Map;
    expect(sent, {'otp': '123456'});
    expect(app.read(sessionHolderProvider).current, isNull);
  });

  testWidgets('a code that cannot be sent says so', (tester) async {
    final api = _api()
      ..on(
        'POST /me/account-deletion/otp',
        (_) => apiError(429, code: 'OTP_SEND_FAILED'),
      );
    await _open(tester, api);
    await _tap(tester, find.byKey(const Key('delete-by-code')));
    await _tap(tester, find.byKey(const Key('delete-send-code')));
    expect(find.text(_en.appCodeNotSent), findsOneWidget);
    expect(find.byKey(const Key('delete-code')), findsNothing);
  });

  testWidgets('becoming an owner meanwhile (409) shows the owner card', (
    tester,
  ) async {
    var owner = false;
    final api = _api()
      ..on(
        'GET /me/account-deletion',
        (_) => ok(
          owner
              ? {
                  'canDelete': false,
                  'organizations': [
                    {'id': 'o1', 'name': 'New School'},
                  ],
                }
              : {'canDelete': true},
        ),
      )
      ..on('POST /me/account-deletion', (_) {
        owner = true;
        return apiError(409, code: 'OWNER_MUST_TRANSFER');
      });
    await _open(tester, api);
    await _tap(tester, find.byKey(const Key('delete-understand')));
    await _type(tester, 'delete-password', _pw);
    await _tap(tester, find.byKey(const Key('delete-submit')));
    await tester.tap(find.byKey(const Key('delete-confirm')));
    await tester.pumpAndSettle();
    expect(find.text(_en.appDeleteOwnerBody('New School')), findsOneWidget);
  });

  for (final size in [const Size(360, 740), const Size(1024, 1366)]) {
    testWidgets('fits at ${size.width.toInt()} px, in Bangla', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _open(tester, _api(), language: 'bn');
      expect(find.text(_bn.appDeleteWhatTitle), findsOneWidget);
      await _tap(tester, find.byKey(const Key('delete-by-code')));
      await _show(tester, find.byKey(const Key('delete-submit')));
      expect(find.text(_bn.appDeleteSubmit), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
