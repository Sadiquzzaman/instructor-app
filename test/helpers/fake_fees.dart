import 'package:instructor_app/core/auth/session.dart';

import 'fake_api.dart';

/// The fee tests' class with a monthly fee, and one without.
const feeSection = 'sec-1';
const freeSection = 'sec-2';

/// An owner of Demo School, who manages fees.
Session feeOwner() => Session.fromPayload({
  ...sessionPayload(),
  'organization': {
    'id': 'org-1',
    'name': 'Demo School',
    'role': 'OWNER',
    'status': 'approved',
  },
});

/// A student's month as the server keeps it.
class FakeDue {
  FakeDue(this.id, this.student, this.name, this.roll, {this.paid = 0});

  final String id;
  final String student;
  final String name;
  final String roll;
  double amount = 1500;
  double paid;
  Map<String, Object?>? adjustment;
  final payments = <Map<String, Object?>>[];

  double get discount => switch (adjustment?['kind']) {
    'WAIVER' => amount,
    'DISCOUNT_PERCENT' => amount * (adjustment!['value']! as num) / 100,
    'DISCOUNT_AMOUNT' => (adjustment!['value']! as num).toDouble(),
    _ => 0,
  };
  bool get waived => adjustment?['kind'] == 'WAIVER';
  double get net => waived ? 0 : amount - discount;
  double get outstanding => waived ? 0 : (net - paid).clamp(0, net);
  String get status => waived
      ? 'WAIVED'
      : paid >= net
      ? 'PAID'
      : paid > 0
      ? 'PARTIAL'
      : 'UNPAID';

  Map<String, Object?> toJson() => {
    'student': {'id': student, 'full_name': name, 'roll_no': roll},
    'due_id': id,
    'amount': amount,
    'discount': discount,
    'net': net,
    'paid': paid,
    'outstanding': outstanding,
    'status': status,
    'overdue': status == 'UNPAID',
    'last_paid_on': null,
    'adjustment': adjustment,
    'payments': payments,
  };
}

/// A small fee server: one class with a monthly fee, one without.
class FakeFeeServer {
  final dues = [
    FakeDue('d1', 'st1', 'Karim Hasan', '1'),
    FakeDue('d2', 'st2', 'Nadia Islam', '2', paid: 1500)
      ..payments.add({
        'id': 'p1',
        'amount': 1500,
        'method': 'BKASH',
        'paid_on': '2026-12-02',
        'reference': 'TRX1',
        'note': null,
        'created_at': '2026-12-02T04:00:00.000Z',
        'voided': null,
      }),
  ];
  Map<String, Object?>? freePlan;

  Map<String, Object?> totals() {
    final rows = dues;
    return {
      'students': rows.length,
      'expected': rows.fold<double>(0, (a, d) => a + d.net),
      'collected': rows.fold<double>(0, (a, d) => a + d.paid),
      'outstanding': rows.fold<double>(0, (a, d) => a + d.outstanding),
      'paid': rows.where((d) => d.status == 'PAID').length,
      'partial': rows.where((d) => d.status == 'PARTIAL').length,
      'unpaid': rows.where((d) => d.status == 'UNPAID').length,
      'waived': rows.where((d) => d.status == 'WAIVED').length,
      'overdue': rows.where((d) => d.status == 'UNPAID').length,
    };
  }

  Map<String, Object?> sheet(String id, String month) => id == feeSection
      ? {
          'section': {'id': feeSection, 'name': 'A', 'class_name': 'Class 6'},
          'month': month,
          'this_month': '2026-12',
          'plan': {
            'monthly_amount': 1500,
            'due_day': 10,
            'start_month': '2026-09',
          },
          'due_date': '$month-10',
          'rows': [for (final d in dues) d.toJson()],
          'totals': totals(),
        }
      : {
          'section': {'id': freeSection, 'name': 'B', 'class_name': 'Class 7'},
          'month': month,
          'this_month': '2026-12',
          'plan': freePlan,
          'due_date': null,
          'rows': <Object>[],
          'totals': {'students': 0},
        };

  FakeDue due(String id) => dues.firstWhere((d) => d.id == id);
}

FakeApi fakeFeesApi(
  FakeFeeServer s, {
  FakeHandler? overview,
  FakeHandler? sheet,
  FakeHandler? pay,
  bool feesOn = true,
}) {
  final api = FakeApi()
    ..on('GET /auth/contexts', (_) => ok(<Object>[]))
    ..on(
      'GET /me/entitlements',
      (_) => ok({
        'features': {'fees': feesOn},
      }),
    )
    ..on('GET /me/notifications/unread-count', (_) => ok({'count': 0}))
    ..on('GET /workspace/level-labels', (_) => ok(<String, Object>{}))
    ..on('GET /dashboard/owner', (_) => ok(<String, Object>{}))
    ..on(
      'GET /fees',
      overview ??
          (r) => ok({
            'month': r.query['month'] ?? '2026-12',
            'this_month': '2026-12',
            'sections': [
              {
                'section': {
                  'id': feeSection,
                  'name': 'A',
                  'class_name': 'Class 6',
                },
                'plan': {
                  'monthly_amount': 1500,
                  'due_day': 10,
                  'start_month': '2026-09',
                },
                'totals': s.totals(),
              },
              {
                'section': {
                  'id': freeSection,
                  'name': 'B',
                  'class_name': 'Class 7',
                },
                'plan': s.freePlan,
                'totals': null,
              },
            ],
            'totals': s.totals(),
          }),
    );
  for (final id in [feeSection, freeSection]) {
    api
      ..on(
        'GET /fees/sections/$id',
        sheet ??
            (r) => ok(s.sheet(id, (r.query['month'] as String?) ?? '2026-12')),
      )
      ..on('PUT /fees/sections/$id/plan', (r) {
        s.freePlan = Map<String, Object?>.from(r.body! as Map);
        return ok(s.sheet(id, '2026-12'));
      })
      ..on(
        'POST /fees/sections/$id/reminders',
        (_) => ok({'students': 1, 'sms': 2}),
      );
  }
  for (final d in s.dues) {
    api
      ..on(
        'POST /fees/dues/${d.id}/payments',
        pay ??
            (r) {
              final b = r.body! as Map;
              final amount = (b['amount']! as num).toDouble();
              if (amount > d.outstanding) {
                return apiError(
                  409,
                  code: 'FEES_OVERPAYMENT',
                  details: {'outstanding': d.outstanding},
                );
              }
              d.paid += amount;
              d.payments.add({
                'id': 'p${d.payments.length + 10}',
                'amount': amount,
                'method': b['method'],
                'paid_on': b['paid_on'] ?? '2026-12-05',
                'reference': b['reference'],
                'note': null,
                'created_at': '2026-12-05T04:00:00.000Z',
                'voided': null,
              });
              return ok(d.toJson());
            },
      )
      ..on('PUT /fees/sections/$feeSection/students/${d.student}/adjustment', (
        r,
      ) {
        d.adjustment = {
          ...Map<String, Object?>.from(r.body! as Map),
          'reason': (r.body! as Map)['reason'],
        };
        return ok(s.sheet(feeSection, '2026-12'));
      })
      ..on(
        'DELETE /fees/sections/$feeSection/students/${d.student}/adjustment',
        (_) {
          d.adjustment = null;
          return ok(s.sheet(feeSection, '2026-12'));
        },
      );
  }
  api.on('POST /fees/payments/p1/void', (r) {
    final d = s.due('d2');
    d.paid -= 1500;
    d.payments.first['voided'] = {
      'at': '2026-12-05T05:00:00.000Z',
      'reason': (r.body! as Map)['reason'],
    };
    return ok(d.toJson());
  });
  return api;
}
