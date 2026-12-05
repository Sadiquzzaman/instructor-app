import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:instructor_app/core/api/api_client.dart';
import 'package:instructor_app/core/api/api_providers.dart';

/// Ways a fee is paid (a label only: no money moves through Instructor).
const feeMethods = ['CASH', 'BKASH', 'NAGAD', 'ROCKET', 'BANK', 'OTHER'];

/// The fee codes the screens explain themselves (the web's `fees.errors`).
const feeErrorCodes = {
  'FEES_STAFF_ONLY',
  'FEES_NO_PLAN',
  'FEES_MONTH_OUT_OF_RANGE',
  'FEES_OVERPAYMENT',
  'FEES_WAIVED',
  'FEES_PAYMENT_VOIDED',
  'FEES_STUDENT_NOT_IN_SECTION',
};

double _money(Object? v) => switch (v) {
  num n => n.toDouble(),
  String s => double.tryParse(s) ?? 0,
  _ => 0,
};

int _int(Object? v) => (v as num?)?.toInt() ?? 0;

Map<Object?, Object?> _map(Object? v) =>
    v is Map ? v : const <String, Object?>{};

typedef FeeSection = ({String id, String name});

FeeSection _section(Object? json) {
  final s = _map(json);
  return (
    id: (s['id'] as String?) ?? '',
    name: '${s['class_name'] ?? ''} ${s['name'] ?? ''}'.trim(),
  );
}

/// A section's monthly fee.
@immutable
class FeePlan {
  const FeePlan({
    required this.monthlyAmount,
    required this.dueDay,
    required this.startMonth,
  });

  final double monthlyAmount;
  final int dueDay;
  final String startMonth;

  static FeePlan? fromJson(Object? json) {
    if (json is! Map) return null;
    return FeePlan(
      monthlyAmount: _money(json['monthly_amount']),
      dueDay: _int(json['due_day']),
      startMonth: (json['start_month'] as String?) ?? '',
    );
  }
}

@immutable
class FeeTotals {
  const FeeTotals({
    this.students = 0,
    this.expected = 0,
    this.collected = 0,
    this.outstanding = 0,
    this.paid = 0,
    this.partial = 0,
    this.unpaid = 0,
    this.waived = 0,
    this.overdue = 0,
  });

  final int students;
  final double expected;
  final double collected;
  final double outstanding;
  final int paid;
  final int partial;
  final int unpaid;
  final int waived;
  final int overdue;

  factory FeeTotals.fromJson(Object? json) {
    final j = _map(json);
    return FeeTotals(
      students: _int(j['students']),
      expected: _money(j['expected']),
      collected: _money(j['collected']),
      outstanding: _money(j['outstanding']),
      paid: _int(j['paid']),
      partial: _int(j['partial']),
      unpaid: _int(j['unpaid']),
      waived: _int(j['waived']),
      overdue: _int(j['overdue']),
    );
  }
}

typedef FeeSectionSummary = ({FeeSection section, FeePlan? plan});

/// `GET /fees?month=`: the sections with their fee, for the picker.
@immutable
class FeesOverview {
  const FeesOverview({
    required this.month,
    required this.thisMonth,
    required this.sections,
  });

  final String month;
  final String thisMonth;
  final List<FeeSectionSummary> sections;

  factory FeesOverview.fromJson(Object? json) {
    final j = _map(json);
    return FeesOverview(
      month: (j['month'] as String?) ?? '',
      thisMonth: (j['this_month'] as String?) ?? '',
      sections: [
        if (j['sections'] is List)
          for (final s in j['sections'] as List)
            if (s is Map)
              (
                section: _section(s['section']),
                plan: FeePlan.fromJson(s['plan']),
              ),
      ],
    );
  }
}

@immutable
class FeePayment {
  const FeePayment({
    required this.id,
    required this.amount,
    required this.method,
    required this.paidOn,
    this.reference,
    this.voided = false,
    this.voidReason,
  });

  final String id;
  final double amount;
  final String method;

  /// "YYYY-MM-DD".
  final String paidOn;
  final String? reference;
  final bool voided;
  final String? voidReason;

  factory FeePayment.fromJson(Map<Object?, Object?> json) {
    final v = json['voided'];
    return FeePayment(
      id: (json['id'] as String?) ?? '',
      amount: _money(json['amount']),
      method: (json['method'] as String?) ?? 'OTHER',
      paidOn: (json['paid_on'] as String?) ?? '',
      reference: json['reference'] as String?,
      voided: v is Map,
      voidReason: v is Map ? v['reason'] as String? : null,
    );
  }
}

/// A student's discount or waiver in the section.
typedef FeeAdjustment = ({String kind, double? value, String? reason});

/// One student's month on the sheet.
@immutable
class FeeRow {
  const FeeRow({
    required this.studentId,
    required this.name,
    required this.dueId,
    required this.net,
    required this.paid,
    required this.outstanding,
    required this.status,
    this.rollNo,
    this.overdue = false,
    this.adjustment,
    this.payments = const [],
  });

  final String studentId;
  final String name;
  final String? rollNo;
  final String dueId;
  final double net;
  final double paid;
  final double outstanding;

  /// PAID, PARTIAL, UNPAID or WAIVED.
  final String status;
  final bool overdue;
  final FeeAdjustment? adjustment;
  final List<FeePayment> payments;

  factory FeeRow.fromJson(Object? json) {
    final j = _map(json);
    final st = _map(j['student']);
    final a = j['adjustment'];
    return FeeRow(
      studentId: (st['id'] as String?) ?? '',
      name: (st['full_name'] as String?) ?? '',
      rollNo: st['roll_no'] as String?,
      dueId: (j['due_id'] as String?) ?? '',
      net: _money(j['net']),
      paid: _money(j['paid']),
      outstanding: _money(j['outstanding']),
      status: (j['status'] as String?) ?? 'UNPAID',
      overdue: j['overdue'] == true,
      adjustment: a is Map
          ? (
              kind: (a['kind'] as String?) ?? '',
              value: a['value'] == null ? null : _money(a['value']),
              reason: a['reason'] as String?,
            )
          : null,
      payments: [
        if (j['payments'] is List)
          for (final p in j['payments'] as List)
            if (p is Map) FeePayment.fromJson(p),
      ],
    );
  }
}

/// `GET /fees/sections/:id?month=`: a section's month.
@immutable
class FeeSheet {
  const FeeSheet({
    required this.section,
    required this.month,
    required this.thisMonth,
    required this.plan,
    required this.dueDate,
    required this.rows,
    required this.totals,
  });

  final FeeSection section;
  final String month;
  final String thisMonth;

  /// Null until the section has a monthly fee.
  final FeePlan? plan;
  final String? dueDate;
  final List<FeeRow> rows;
  final FeeTotals totals;

  factory FeeSheet.fromJson(Object? json) {
    final j = _map(json);
    return FeeSheet(
      section: _section(j['section']),
      month: (j['month'] as String?) ?? '',
      thisMonth: (j['this_month'] as String?) ?? '',
      plan: FeePlan.fromJson(j['plan']),
      dueDate: j['due_date'] as String?,
      rows: [
        if (j['rows'] is List)
          for (final r in j['rows'] as List) FeeRow.fromJson(r),
      ],
      totals: FeeTotals.fromJson(j['totals']),
    );
  }

  /// The sheet with one row as the server now has it (after a payment or
  /// a void); the totals are read again with the sheet.
  FeeSheet withRow(FeeRow row) => FeeSheet(
    section: section,
    month: month,
    thisMonth: thisMonth,
    plan: plan,
    dueDate: dueDate,
    rows: [for (final r in rows) r.dueId == row.dueId ? row : r],
    totals: totals,
  );
}

class FeesRepository {
  FeesRepository(this._api);

  final ApiClient _api;

  Future<FeesOverview> overview(String? month) async => FeesOverview.fromJson(
    (await _api.get('/fees', query: {'month': ?month})).payload,
  );

  Future<FeeSheet> sheet(String sectionId, String month) async =>
      FeeSheet.fromJson(
        (await _api.get(
          '/fees/sections/$sectionId',
          query: {'month': month},
        )).payload,
      );

  Future<FeeSheet> savePlan(
    String sectionId, {
    required double monthlyAmount,
    required int dueDay,
    required String startMonth,
  }) async => FeeSheet.fromJson(
    (await _api.put(
      '/fees/sections/$sectionId/plan',
      data: {
        'monthly_amount': monthlyAmount,
        'due_day': dueDay,
        'start_month': startMonth,
      },
    )).payload,
  );

  /// [kind] DISCOUNT_AMOUNT, DISCOUNT_PERCENT or WAIVER (no [value]).
  Future<FeeSheet> saveAdjustment(
    String sectionId,
    String studentId, {
    required String kind,
    double? value,
    String? reason,
  }) async => FeeSheet.fromJson(
    (await _api.put(
      '/fees/sections/$sectionId/students/$studentId/adjustment',
      data: {'kind': kind, 'value': ?value, 'reason': ?reason},
    )).payload,
  );

  Future<FeeSheet> removeAdjustment(String sectionId, String studentId) async =>
      FeeSheet.fromJson(
        (await _api.delete(
          '/fees/sections/$sectionId/students/$studentId/adjustment',
        )).payload,
      );

  Future<FeeRow> pay(
    String dueId, {
    required double amount,
    required String method,
    String? paidOn,
    String? reference,
  }) async => FeeRow.fromJson(
    (await _api.post(
      '/fees/dues/$dueId/payments',
      data: {
        'amount': amount,
        'method': method,
        'paid_on': ?paidOn,
        'reference': ?reference,
      },
    )).payload,
  );

  Future<FeeRow> voidPayment(String paymentId, String reason) async =>
      FeeRow.fromJson(
        (await _api.post(
          '/fees/payments/$paymentId/void',
          data: {'reason': reason},
        )).payload,
      );

  /// SMS to the guardians of students who still owe; how many were sent.
  Future<({int students, int sms})> remind(
    String sectionId,
    String month,
  ) async {
    final p = _map(
      (await _api.post(
        '/fees/sections/$sectionId/reminders',
        query: {'month': month},
      )).payload,
    );
    return (students: _int(p['students']), sms: _int(p['sms']));
  }
}

final feesRepositoryProvider = Provider<FeesRepository>(
  (ref) => FeesRepository(ref.watch(apiClientProvider)),
);

/// The sections for the picker (this month's overview).
final feesOverviewProvider = FutureProvider.autoDispose<FeesOverview>((ref) {
  ref.watch(workspaceKeyProvider);
  return ref.read(feesRepositoryProvider).overview(null);
}, retry: (retryCount, error) => null);

/// A section's month ("YYYY-MM").
final feeSheetProvider = FutureProvider.autoDispose
    .family<FeeSheet, ({String sectionId, String month})>((ref, k) {
      ref.watch(workspaceKeyProvider);
      return ref.read(feesRepositoryProvider).sheet(k.sectionId, k.month);
    }, retry: (retryCount, error) => null);
