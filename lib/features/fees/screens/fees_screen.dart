import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:instructor_app/core/api/api_error_text.dart';
import 'package:instructor_app/core/api/api_exception.dart';
import 'package:instructor_app/core/api/api_providers.dart';
import 'package:instructor_app/core/l10n/l10n.dart';
import 'package:instructor_app/core/theme/app_colors.dart';
import 'package:instructor_app/core/theme/app_metrics.dart';
import 'package:instructor_app/core/time/org_time.dart';
import 'package:instructor_app/core/widgets/app_button.dart';
import 'package:instructor_app/core/widgets/app_card.dart';
import 'package:instructor_app/core/widgets/state_views.dart';
import 'package:instructor_app/core/widgets/status_pill.dart';
import 'package:instructor_app/features/attendance/data/my_attendance.dart';
import 'package:instructor_app/features/fees/data/fees.dart';
import 'package:instructor_app/features/fees/screens/fee_sheets.dart';
import 'package:instructor_app/features/shell/widgets/api_error_handling.dart';

/// Money in the language's digits: ৳1,500 / ৳১,৫০০.
String taka(AppLocalizations l10n, num value, String language) =>
    l10n.appFeesTaka(OrgTime.number(value, language));

/// A month ("2026-12") by name: December 2026 / ডিসেম্বর ২০২৬.
String feeMonthName(String month, String language) =>
    DateFormat.yMMMM(OrgTime.intlLocale(language))
        .format(DateTime.parse('$month-01T00:00:00Z'));

/// A fee refusal in the web's words (`fees.errors`); null otherwise.
String? feeErrorText(AppLocalizations l10n, Object e) {
  if (e is! ApiException || !feeErrorCodes.contains(e.code)) return null;
  return switch (e.code) {
    'FEES_STAFF_ONLY' => l10n.feesErrorsFEESSTAFFONLY,
    'FEES_NO_PLAN' => l10n.feesErrorsFEESNOPLAN,
    'FEES_MONTH_OUT_OF_RANGE' => l10n.feesErrorsFEESMONTHOUTOFRANGE,
    'FEES_OVERPAYMENT' => l10n.feesErrorsFEESOVERPAYMENT,
    'FEES_WAIVED' => l10n.feesErrorsFEESWAIVED,
    'FEES_PAYMENT_VOIDED' => l10n.feesErrorsFEESPAYMENTVOIDED,
    _ => l10n.feesErrorsFEESSTUDENTNOTINSECTION,
  };
}

/// What to show for a failed fee change: the web's words for a fee code,
/// nothing when the common handler showed it (locked plan, signed out…),
/// else the general text.
Future<String?> feeFailure(
  BuildContext context,
  WidgetRef ref,
  Object e,
) async {
  final l10n = context.l10n;
  final known = feeErrorText(l10n, e);
  if (known != null) return known;
  if (await handleCommonApiError(
    context,
    e,
    session: ref.read(sessionProvider),
  )) {
    return null;
  }
  return apiErrorText(l10n, e);
}

StatusTone feeStatusTone(String status) => switch (status) {
  'PAID' => StatusTone.success,
  'PARTIAL' => StatusTone.warning,
  'UNPAID' => StatusTone.danger,
  _ => StatusTone.neutral,
};

String feeStatusName(AppLocalizations l10n, String status) => switch (status) {
  'PAID' => l10n.feesStatusesPAID,
  'PARTIAL' => l10n.feesStatusesPARTIAL,
  'WAIVED' => l10n.feesStatusesWAIVED,
  _ => l10n.feesStatusesUNPAID,
};

String feeMethodName(AppLocalizations l10n, String method) => switch (method) {
  'CASH' => l10n.feesMethodsCASH,
  'BKASH' => l10n.feesMethodsBKASH,
  'NAGAD' => l10n.feesMethodsNAGAD,
  'ROCKET' => l10n.feesMethodsROCKET,
  'BANK' => l10n.feesMethodsBANK,
  _ => l10n.feesMethodsOTHER,
};

/// "3. Karim Hasan", the roll in the language's digits.
String feeStudentName(FeeRow r, String language) {
  final roll = r.rollNo;
  if (roll == null || roll.isEmpty) return r.name;
  final n = int.tryParse(roll);
  return '${n != null ? OrgTime.number(n, language) : roll}. ${r.name}';
}

/// Monthly fees (the web's `/fees`, tes-taker #370): pick a class and a
/// month to see each student's fee, what they paid and still owe, and the
/// totals; record payments (part or whole), void a mistake, give discounts
/// or waivers, set the monthly fee and text the guardians of those who
/// still owe. Owners, admins and staff, or a solo teacher. No money moves
/// through the app: a payment is a record of money taken elsewhere.
class FeesScreen extends ConsumerStatefulWidget {
  const FeesScreen({super.key});

  @override
  ConsumerState<FeesScreen> createState() => _FeesScreenState();
}

class _FeesScreenState extends ConsumerState<FeesScreen> {
  String? _sectionId;
  String? _month;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final text = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    final overview = ref.watch(feesOverviewProvider);
    return Center(
      key: const Key('fees-screen'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1080),
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            Text(l10n.feesTitle, style: text.headlineSmall),
            const SizedBox(height: AppSpacing.xs),
            Text(
              l10n.feesIntro,
              style: text.bodyMedium?.copyWith(color: colors.inkMuted),
            ),
            const SizedBox(height: AppSpacing.md),
            ...overview.when(
              loading: () => [
                SizedBox(
                  height: 240,
                  child: LoadingView(semanticsLabel: l10n.feesTitle),
                ),
              ],
              error: (e, _) => [
                SizedBox(
                  height: 320,
                  child: ErrorView(
                    error: e,
                    title: feeErrorText(l10n, e) ?? l10n.feesLoadFailed,
                    retryLabel: l10n.uiErrorRetry,
                    onRetry: () => ref.invalidate(feesOverviewProvider),
                  ),
                ),
              ],
              data: (o) {
                if (o.sections.isEmpty) {
                  return [
                    SizedBox(
                      height: 280,
                      child: EmptyView(title: l10n.feesNoSections),
                    ),
                  ];
                }
                final id = o.sections.any((s) => s.section.id == _sectionId)
                    ? _sectionId!
                    : (o.sections.firstWhere(
                        (s) => s.plan != null,
                        orElse: () => o.sections.first,
                      )).section.id;
                final thisMonth = o.thisMonth.isNotEmpty
                    ? o.thisMonth
                    : OrgTime.today().substring(0, 7);
                final month =
                    _month ?? (o.month.isNotEmpty ? o.month : thisMonth);
                return [
                  DropdownButtonFormField<String>(
                    key: const Key('fees-section'),
                    initialValue: id,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: l10n.feesSection),
                    items: [
                      for (final s in o.sections)
                        DropdownMenuItem(
                          value: s.section.id,
                          child: Text(s.section.name),
                        ),
                    ],
                    onChanged: (v) => setState(() => _sectionId = v),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        key: const Key('fees-previous'),
                        tooltip: l10n.feesPreviousMonth,
                        onPressed: () =>
                            setState(() => _month = shiftMonth(month, -1)),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Flexible(
                        child: Text(
                          feeMonthName(month, language),
                          key: const Key('fees-month'),
                          style: text.titleSmall,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      IconButton(
                        key: const Key('fees-next'),
                        tooltip: l10n.feesNextMonth,
                        onPressed: month.compareTo(thisMonth) >= 0
                            ? null
                            : () =>
                                  setState(() => _month = shiftMonth(month, 1)),
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _FeeMonth(
                    key: ValueKey('$id/$month'),
                    sectionId: id,
                    month: month,
                    thisMonth: thisMonth,
                  ),
                ];
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _FeeMonth extends ConsumerStatefulWidget {
  const _FeeMonth({
    required this.sectionId,
    required this.month,
    required this.thisMonth,
    super.key,
  });

  final String sectionId;
  final String month;
  final String thisMonth;

  @override
  ConsumerState<_FeeMonth> createState() => _FeeMonthState();
}

class _FeeMonthState extends ConsumerState<_FeeMonth> {
  late final _key = (sectionId: widget.sectionId, month: widget.month);

  /// The due being paid in full, while it is sent.
  String? _paying;
  bool _reminding = false;

  void _reload() => ref.invalidate(feeSheetProvider(_key));

  Future<void> _fail(Object e) async {
    final messenger = ScaffoldMessenger.of(context);
    final message = await feeFailure(context, ref, e);
    if (message != null && mounted) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _payInFull(FeeRow r) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _paying = r.dueId);
    try {
      await ref
          .read(feesRepositoryProvider)
          .pay(r.dueId, amount: r.outstanding, method: 'CASH');
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.feesPaymentSavedFor(r.name))),
      );
      _reload();
    } catch (e) {
      if (mounted) await _fail(e);
    } finally {
      if (mounted) setState(() => _paying = null);
    }
  }

  Future<void> _remind(FeeSheet s) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final owing = s.totals.unpaid + s.totals.partial;
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(l10n.feesRemindersTitle),
        content: Text(l10n.feesRemindersDetail(owing)),
        actions: [
          TextButton(
            key: const Key('fees-remind-cancel'),
            onPressed: () => Navigator.pop(d, false),
            child: Text(l10n.uiCancel),
          ),
          FilledButton(
            key: const Key('fees-remind-confirm'),
            onPressed: () => Navigator.pop(d, true),
            child: Text(l10n.feesRemindersConfirm),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _reminding = true);
    try {
      final sent = await ref
          .read(feesRepositoryProvider)
          .remind(widget.sectionId, widget.month);
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.feesRemindersSent(sent.students, sent.sms)),
        ),
      );
    } catch (e) {
      if (mounted) await _fail(e);
    } finally {
      if (mounted) setState(() => _reminding = false);
    }
  }

  Future<void> _openPlan(FeeSheet? s) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => FeePlanSheet(
        sectionId: widget.sectionId,
        plan: s?.plan,
        thisMonth: widget.thisMonth,
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l10n.feesPlanSaved)));
      _reload();
    }
  }

  Future<void> _openPayments(FeeRow r) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => FeePaymentSheet(row: r, onChanged: _reload),
    );
  }

  Future<void> _openDiscount(FeeRow r) async {
    final done = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => FeeDiscountSheet(sectionId: widget.sectionId, row: r),
    );
    if (done != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final text = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    final sheet = ref.watch(feeSheetProvider(_key));
    return sheet.when(
      loading: () => SizedBox(
        height: 240,
        child: LoadingView(semanticsLabel: l10n.feesTitle),
      ),
      error: (e, _) => SizedBox(
        height: 320,
        child: ErrorView(
          error: e,
          title: feeErrorText(l10n, e) ?? l10n.feesLoadFailed,
          retryLabel: l10n.uiErrorRetry,
          onRetry: _reload,
        ),
      ),
      data: (s) {
        final plan = s.plan;
        if (plan == null) {
          return SizedBox(
            height: 320,
            child: EmptyView(
              key: const Key('fees-no-plan'),
              icon: Icons.payments_outlined,
              title: l10n.feesNoPlan,
              message: l10n.feesNoPlanHint,
              actionLabel: l10n.feesPlanSet,
              onAction: () => _openPlan(s),
            ),
          );
        }
        final due = s.dueDate;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                AppButton(
                  key: const Key('fees-plan'),
                  label: l10n.feesPlanEdit,
                  variant: AppButtonVariant.secondary,
                  onPressed: () => _openPlan(s),
                ),
                AppButton(
                  key: const Key('fees-remind'),
                  label: l10n.feesRemindersButton,
                  variant: AppButtonVariant.secondary,
                  icon: Icons.sms_outlined,
                  loading: _reminding,
                  onPressed: s.totals.outstanding > 0 ? () => _remind(s) : null,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              l10n.feesPlanLine(
                taka(l10n, plan.monthlyAmount, language),
                feeMonthName(s.month, language),
                due == null
                    ? ''
                    : DateFormat.MMMMd(OrgTime.intlLocale(language))
                          .format(DateTime.parse('${due}T00:00:00Z')),
              ),
              style: text.bodySmall?.copyWith(color: colors.inkMuted),
            ),
            const SizedBox(height: AppSpacing.sm),
            _Totals(totals: s.totals),
            const SizedBox(height: AppSpacing.md),
            Semantics(
              header: true,
              child: Text(
                l10n.feesSheetCaption(
                  s.section.name,
                  feeMonthName(s.month, language),
                ),
                style: text.titleMedium,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            if (s.rows.isEmpty)
              Text(
                l10n.feesNoStudents,
                style: text.bodyMedium?.copyWith(color: colors.inkMuted),
              )
            else
              for (final r in s.rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: _FeeRowCard(
                    row: r,
                    paying: _paying == r.dueId,
                    busy: _paying != null,
                    onPayInFull: () => _payInFull(r),
                    onPayments: () => _openPayments(r),
                    onDiscount: () => _openDiscount(r),
                  ),
                ),
          ],
        );
      },
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals({required this.totals});

  final FeeTotals totals;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final tiles = [
      (l10n.feesTotalsExpected, taka(l10n, totals.expected, language)),
      (l10n.feesTotalsCollected, taka(l10n, totals.collected, language)),
      (l10n.feesTotalsOutstanding, taka(l10n, totals.outstanding, language)),
      (
        l10n.feesTotalsStudents,
        l10n.feesTotalsCounts(totals.paid, totals.partial, totals.unpaid),
      ),
    ];
    return LayoutBuilder(
      key: const Key('fees-totals'),
      builder: (context, c) {
        final columns = c.maxWidth >= 720 ? 4 : 2;
        final width = (c.maxWidth - AppSpacing.sm * (columns - 1)) / columns;
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final (label, value) in tiles)
              SizedBox(
                width: width,
                child: _Tile(label: label, value: value),
              ),
          ],
        );
      },
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    return AppCard(
      child: Semantics(
        container: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: text.bodySmall?.copyWith(color: colors.inkMuted),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(value, style: text.titleMedium),
          ],
        ),
      ),
    );
  }
}

class _FeeRowCard extends StatelessWidget {
  const _FeeRowCard({
    required this.row,
    required this.paying,
    required this.busy,
    required this.onPayInFull,
    required this.onPayments,
    required this.onDiscount,
  });

  final FeeRow row;
  final bool paying;
  final bool busy;
  final VoidCallback onPayInFull;
  final VoidCallback onPayments;
  final VoidCallback onDiscount;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final text = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    final a = row.adjustment;
    final adjustment = a == null
        ? null
        : switch (a.kind) {
            'WAIVER' => l10n.feesAdjustmentWAIVER,
            'DISCOUNT_PERCENT' => l10n.feesAdjustmentDISCOUNTPERCENT(
              OrgTime.number(a.value ?? 0, language),
            ),
            _ => l10n.feesAdjustmentDISCOUNTAMOUNT(
              taka(l10n, a.value ?? 0, language),
            ),
          };
    return AppCard(
      key: Key('fee-row-${row.studentId}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              Text(feeStudentName(row, language), style: text.titleSmall),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  StatusPill(
                    label: feeStatusName(l10n, row.status),
                    tone: feeStatusTone(row.status),
                  ),
                  if (row.overdue)
                    StatusPill(
                      label: l10n.feesOverdue,
                      tone: StatusTone.danger,
                    ),
                  if (adjustment != null)
                    StatusPill(label: adjustment, tone: StatusTone.info),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.xs,
            children: [
              _Money(label: l10n.feesFee, value: taka(l10n, row.net, language)),
              _Money(
                label: l10n.feesPaid,
                value: taka(l10n, row.paid, language),
              ),
              _Money(
                label: l10n.feesOutstanding,
                value: taka(l10n, row.outstanding, language),
                color: row.outstanding > 0 ? colors.danger : null,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              if (row.outstanding > 0)
                Semantics(
                  label: l10n.feesPayInFullFor(row.name),
                  excludeSemantics: true,
                  button: true,
                  child: AppButton(
                    key: Key('fee-full-${row.studentId}'),
                    label: l10n.feesPayInFull,
                    loading: paying,
                    onPressed: busy ? null : onPayInFull,
                  ),
                ),
              Semantics(
                label: l10n.feesPaymentsFor(row.name),
                excludeSemantics: true,
                button: true,
                child: AppButton(
                  key: Key('fee-payments-${row.studentId}'),
                  label: l10n.feesPayments,
                  variant: AppButtonVariant.secondary,
                  onPressed: onPayments,
                ),
              ),
              Semantics(
                label: l10n.feesDiscountFor(row.name),
                excludeSemantics: true,
                button: true,
                child: AppButton(
                  key: Key('fee-discount-${row.studentId}'),
                  label: l10n.feesDiscountButton,
                  variant: AppButtonVariant.text,
                  onPressed: onDiscount,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Money extends StatelessWidget {
  const _Money({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: text.bodySmall?.copyWith(color: colors.inkMuted)),
        Text(value, style: text.bodyLarge?.copyWith(color: color)),
      ],
    );
  }
}
