import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:instructor_app/core/l10n/l10n.dart';
import 'package:instructor_app/core/theme/app_colors.dart';
import 'package:instructor_app/core/theme/app_metrics.dart';
import 'package:instructor_app/core/time/org_time.dart';
import 'package:instructor_app/core/widgets/app_button.dart';
import 'package:instructor_app/core/widgets/app_text_field.dart';
import 'package:instructor_app/core/widgets/date_field.dart';
import 'package:instructor_app/core/widgets/status_pill.dart';
import 'package:instructor_app/features/attendance/data/my_attendance.dart';
import 'package:instructor_app/features/fees/data/fees.dart';
import 'package:instructor_app/features/fees/screens/fees_screen.dart';

const _bnDigits = '০১২৩৪৫৬৭৮৯';

/// A typed amount, in English or Bangla digits; null when not a number.
double? parseAmount(String input) {
  final s = input.trim().replaceAll(',', '').split('').map((c) {
    final i = _bnDigits.indexOf(c);
    return i < 0 ? c : '$i';
  }).join();
  return s.isEmpty ? null : double.tryParse(s);
}

/// An amount as a field starts with it: 1500, or 1250.5.
String amountText(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toString();

/// The frame of a fee sheet: a title, an intro and a scrolling body above
/// the keyboard.
class _SheetFrame extends StatelessWidget {
  const _SheetFrame({
    required this.title,
    required this.children,
    this.intro,
    super.key,
  });

  final String title;
  final String? intro;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title, style: text.titleLarge),
                  if (intro != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      intro!,
                      style: text.bodyMedium?.copyWith(color: colors.inkMuted),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: Text(
      message,
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: AppColors.of(context).danger),
    ),
  );
}

/// The class's monthly fee: amount, the day it is due and the first month.
/// Pops true once saved.
class FeePlanSheet extends ConsumerStatefulWidget {
  const FeePlanSheet({
    required this.sectionId,
    required this.plan,
    required this.thisMonth,
    super.key,
  });

  final String sectionId;
  final FeePlan? plan;
  final String thisMonth;

  @override
  ConsumerState<FeePlanSheet> createState() => _FeePlanSheetState();
}

class _FeePlanSheetState extends ConsumerState<FeePlanSheet> {
  late final _amount = TextEditingController(
    text: widget.plan == null ? '' : amountText(widget.plan!.monthlyAmount),
  );
  late final _dueDay = TextEditingController(
    text: '${widget.plan?.dueDay ?? 10}',
  );
  late String _start = widget.plan?.startMonth ?? widget.thisMonth;
  bool _saving = false;
  String? _problem;

  @override
  void dispose() {
    _amount.dispose();
    _dueDay.dispose();
    super.dispose();
  }

  double? get _amountValue {
    final v = parseAmount(_amount.text);
    return v != null && v >= 0 ? v : null;
  }

  int? get _dueDayValue {
    final v = parseAmount(_dueDay.text);
    return v != null && v == v.roundToDouble() && v >= 1 && v <= 28
        ? v.toInt()
        : null;
  }

  Future<void> _save() async {
    final amount = _amountValue;
    final day = _dueDayValue;
    if (amount == null || day == null) return;
    final navigator = Navigator.of(context);
    setState(() {
      _saving = true;
      _problem = null;
    });
    try {
      await ref
          .read(feesRepositoryProvider)
          .savePlan(
            widget.sectionId,
            monthlyAmount: amount,
            dueDay: day,
            startMonth: _start,
          );
      navigator.pop(true);
    } catch (e) {
      if (!mounted) return;
      final message = await feeFailure(context, ref, e);
      if (mounted) setState(() => _problem = message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final text = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    final valid = _amountValue != null && _dueDayValue != null;
    return _SheetFrame(
      key: const Key('fee-plan-sheet'),
      title: widget.plan == null ? l10n.feesPlanTitle : l10n.feesPlanEditTitle,
      intro: l10n.feesPlanIntro,
      children: [
        AppTextField(
          key: const Key('plan-amount'),
          label: l10n.feesPlanAmount,
          helperText: l10n.feesPlanAmountHint,
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          key: const Key('plan-due-day'),
          label: l10n.feesPlanDueDay,
          helperText: l10n.feesPlanDueDayHint,
          controller: _dueDay,
          keyboardType: TextInputType.number,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(l10n.feesPlanStartMonth, style: text.titleSmall),
        Row(
          children: [
            IconButton(
              key: const Key('plan-start-previous'),
              tooltip: l10n.feesPreviousMonth,
              onPressed: () => setState(() => _start = shiftMonth(_start, -1)),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                feeMonthName(_start, language),
                key: const Key('plan-start'),
                textAlign: TextAlign.center,
                style: text.bodyLarge,
              ),
            ),
            IconButton(
              key: const Key('plan-start-next'),
              tooltip: l10n.feesNextMonth,
              onPressed: () => setState(() => _start = shiftMonth(_start, 1)),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        Text(
          l10n.feesPlanStartMonthHint,
          style: text.bodySmall?.copyWith(color: colors.inkMuted),
        ),
        if (widget.plan != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            l10n.feesPlanChangeNote,
            style: text.bodySmall?.copyWith(color: colors.inkMuted),
          ),
        ],
        if (_problem != null)
          _Problem(_problem!, key: const Key('plan-problem')),
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            AppButton(
              label: l10n.uiCancel,
              variant: AppButtonVariant.secondary,
              onPressed: () => Navigator.pop(context),
            ),
            AppButton(
              key: const Key('plan-save'),
              label: l10n.feesPlanSave,
              loading: _saving,
              onPressed: valid ? _save : null,
            ),
          ],
        ),
      ],
    );
  }
}

/// One student's month: what they owe, a payment (part or all of it) and
/// the payments so far; a payment recorded by mistake is voided with a
/// reason, never deleted. Stays open after a change; [onChanged] tells the
/// sheet behind it to read the month again.
class FeePaymentSheet extends ConsumerStatefulWidget {
  const FeePaymentSheet({
    required this.row,
    required this.onChanged,
    super.key,
  });

  final FeeRow row;
  final VoidCallback onChanged;

  @override
  ConsumerState<FeePaymentSheet> createState() => _FeePaymentSheetState();
}

class _FeePaymentSheetState extends ConsumerState<FeePaymentSheet> {
  late FeeRow _row = widget.row;
  late final _amount = TextEditingController(text: _startAmount());
  final _reference = TextEditingController();
  final _voidReason = TextEditingController();
  String _method = 'CASH';
  String _paidOn = OrgTime.today();
  String? _voiding;
  bool _saving = false;
  String? _problem;
  String? _done;

  String _startAmount() =>
      _row.outstanding > 0 ? amountText(_row.outstanding) : '';

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    _voidReason.dispose();
    super.dispose();
  }

  Future<void> _run(Future<FeeRow> Function() call, String done) async {
    setState(() {
      _saving = true;
      _problem = null;
      _done = null;
    });
    try {
      final row = await call();
      if (!mounted) return;
      setState(() {
        _row = row;
        _done = done;
        _voiding = null;
        _voidReason.clear();
        _reference.clear();
        _amount.text = _startAmount();
      });
      widget.onChanged();
    } catch (e) {
      if (!mounted) return;
      final message = await feeFailure(context, ref, e);
      if (mounted) setState(() => _problem = message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _pay() {
    final amount = parseAmount(_amount.text)!;
    final reference = _reference.text.trim();
    _run(
      () => ref
          .read(feesRepositoryProvider)
          .pay(
            _row.dueId,
            amount: amount,
            method: _method,
            paidOn: _paidOn,
            reference: reference.isEmpty ? null : reference,
          ),
      context.l10n.feesPaymentSaved,
    );
  }

  void _void(FeePayment p) => _run(
    () => ref
        .read(feesRepositoryProvider)
        .voidPayment(p.id, _voidReason.text.trim()),
    context.l10n.feesPaymentVoidedToast,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final text = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    final r = _row;
    final amount = parseAmount(_amount.text);
    final valid = amount != null && amount > 0 && amount <= r.outstanding;
    String money(num v) => taka(l10n, v, language);
    return _SheetFrame(
      key: const Key('fee-payment-sheet'),
      title: l10n.feesPaymentTitle(r.name),
      intro: l10n.feesPaymentSummary(
        money(r.net),
        money(r.paid),
        money(r.outstanding),
      ),
      children: [
        if (r.outstanding > 0) ...[
          Text(l10n.feesPaymentRecord, style: text.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            key: const Key('pay-amount'),
            label: l10n.feesPaymentAmount,
            helperText: l10n.feesPaymentAmountHint(money(r.outstanding)),
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: AppSpacing.md),
          DropdownButtonFormField<String>(
            key: const Key('pay-method'),
            initialValue: _method,
            isExpanded: true,
            decoration: InputDecoration(labelText: l10n.feesPaymentMethod),
            items: [
              for (final m in feeMethods)
                DropdownMenuItem(value: m, child: Text(feeMethodName(l10n, m))),
            ],
            onChanged: (v) => setState(() => _method = v ?? _method),
          ),
          const SizedBox(height: AppSpacing.md),
          DateField(
            key: const Key('pay-date'),
            label: l10n.feesPaymentPaidOn,
            value: _paidOn,
            max: OrgTime.today(),
            onChanged: (v) => setState(() => _paidOn = v),
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            key: const Key('pay-reference'),
            label: l10n.feesPaymentReference,
            helperText: l10n.feesPaymentReferenceHint,
            controller: _reference,
            maxLength: 100,
          ),
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: AppButton(
              key: const Key('pay-save'),
              label: l10n.feesPaymentSave,
              loading: _saving && _voiding == null,
              onPressed: valid && !_saving ? _pay : null,
            ),
          ),
        ] else
          Text(
            r.status == 'WAIVED'
                ? l10n.feesPaymentWaived
                : l10n.feesPaymentNothingOwed,
            key: const Key('pay-nothing-owed'),
            style: text.bodyMedium?.copyWith(color: colors.inkMuted),
          ),
        if (_problem != null)
          _Problem(_problem!, key: const Key('pay-problem')),
        if (_done != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              _done!,
              key: const Key('pay-done'),
              style: text.bodyMedium?.copyWith(color: colors.success),
            ),
          ),
        const SizedBox(height: AppSpacing.lg),
        Text(l10n.feesPaymentHistory, style: text.titleMedium),
        const SizedBox(height: AppSpacing.xs),
        if (r.payments.isEmpty)
          Text(
            l10n.feesPaymentNone,
            style: text.bodyMedium?.copyWith(color: colors.inkMuted),
          )
        else
          for (final (i, p) in r.payments.indexed) ...[
            if (i > 0) const Divider(height: 1),
            Padding(
              key: Key('payment-${p.id}'),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      Text(
                        '${l10n.feesPaymentLine(money(p.amount), feeMethodName(l10n, p.method), p.paidOn.isEmpty ? '' : OrgTime.schoolDay(p.paidOn, language))}'
                        '${p.reference != null && p.reference!.isNotEmpty ? ' · ${p.reference}' : ''}',
                        style: text.bodyMedium?.copyWith(
                          color: p.voided ? colors.inkMuted : null,
                          decoration: p.voided
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      if (p.voided)
                        StatusPill(label: l10n.feesPaymentVoided)
                      else if (_voiding != p.id)
                        AppButton(
                          key: Key('void-${p.id}'),
                          label: l10n.feesPaymentVoid,
                          variant: AppButtonVariant.text,
                          onPressed: _saving
                              ? null
                              : () => setState(() {
                                  _voiding = p.id;
                                  _voidReason.clear();
                                }),
                        ),
                    ],
                  ),
                  if (p.voided && (p.voidReason ?? '').isNotEmpty)
                    Text(
                      l10n.feesPaymentVoidedBecause(p.voidReason!),
                      style: text.bodySmall?.copyWith(color: colors.inkMuted),
                    ),
                  if (_voiding == p.id) ...[
                    const SizedBox(height: AppSpacing.sm),
                    AppTextField(
                      key: const Key('void-reason'),
                      label: l10n.feesPaymentVoidReason,
                      helperText: l10n.feesPaymentVoidHint,
                      controller: _voidReason,
                      maxLength: 300,
                      maxLines: 2,
                      onChanged: (_) => setState(() {}),
                    ),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        AppButton(
                          key: const Key('void-keep'),
                          label: l10n.feesPaymentKeep,
                          variant: AppButtonVariant.text,
                          onPressed: () => setState(() => _voiding = null),
                        ),
                        AppButton(
                          key: const Key('void-confirm'),
                          label: l10n.feesPaymentConfirmVoid,
                          variant: AppButtonVariant.danger,
                          loading: _saving,
                          onPressed: _voidReason.text.trim().length >= 3
                              ? () => _void(p)
                              : null,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
      ],
    );
  }
}

/// A student's discount (amount or percent), waiver, or none. Pops the
/// message to show once saved or removed.
class FeeDiscountSheet extends ConsumerStatefulWidget {
  const FeeDiscountSheet({
    required this.sectionId,
    required this.row,
    super.key,
  });

  final String sectionId;
  final FeeRow row;

  @override
  ConsumerState<FeeDiscountSheet> createState() => _FeeDiscountSheetState();
}

class _FeeDiscountSheetState extends ConsumerState<FeeDiscountSheet> {
  late String _kind = widget.row.adjustment?.kind ?? 'NONE';
  late final _value = TextEditingController(
    text: widget.row.adjustment?.value == null
        ? ''
        : amountText(widget.row.adjustment!.value!),
  );
  late final _reason = TextEditingController(
    text: widget.row.adjustment?.reason ?? '',
  );
  bool _saving = false;
  String? _problem;

  @override
  void dispose() {
    _value.dispose();
    _reason.dispose();
    super.dispose();
  }

  bool get _needsValue =>
      _kind == 'DISCOUNT_AMOUNT' || _kind == 'DISCOUNT_PERCENT';

  bool get _valid {
    if (_kind == 'NONE') return widget.row.adjustment != null;
    if (!_needsValue) return true;
    final v = parseAmount(_value.text);
    return v != null && v > 0 && (_kind != 'DISCOUNT_PERCENT' || v <= 100);
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final navigator = Navigator.of(context);
    final repo = ref.read(feesRepositoryProvider);
    final student = widget.row.studentId;
    final reason = _reason.text.trim();
    setState(() {
      _saving = true;
      _problem = null;
    });
    try {
      if (_kind == 'NONE') {
        await repo.removeAdjustment(widget.sectionId, student);
        navigator.pop(l10n.feesDiscountRemoved);
      } else {
        await repo.saveAdjustment(
          widget.sectionId,
          student,
          kind: _kind,
          value: _needsValue ? parseAmount(_value.text) : null,
          reason: reason.isEmpty ? null : reason,
        );
        navigator.pop(l10n.feesDiscountSaved);
      }
    } catch (e) {
      if (!mounted) return;
      final message = await feeFailure(context, ref, e);
      if (mounted) setState(() => _problem = message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    final kinds = {
      'NONE': l10n.feesDiscountKindsNONE,
      'DISCOUNT_AMOUNT': l10n.feesDiscountKindsDISCOUNTAMOUNT,
      'DISCOUNT_PERCENT': l10n.feesDiscountKindsDISCOUNTPERCENT,
      'WAIVER': l10n.feesDiscountKindsWAIVER,
    };
    return _SheetFrame(
      key: const Key('fee-discount-sheet'),
      title: l10n.feesDiscountTitle(widget.row.name),
      intro: l10n.feesDiscountIntro,
      children: [
        Text(l10n.feesDiscountKind, style: text.titleSmall),
        RadioGroup<String>(
          groupValue: _kind,
          onChanged: (v) => setState(() => _kind = v ?? _kind),
          child: Column(
            children: [
              for (final MapEntry(:key, :value) in kinds.entries)
                RadioListTile<String>(
                  key: Key('discount-$key'),
                  value: key,
                  contentPadding: EdgeInsets.zero,
                  title: Text(value),
                ),
            ],
          ),
        ),
        if (_needsValue) ...[
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            key: const Key('discount-value'),
            label: _kind == 'DISCOUNT_PERCENT'
                ? l10n.feesDiscountPercent
                : l10n.feesDiscountAmount,
            controller: _value,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),
        ],
        if (_kind != 'NONE') ...[
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            key: const Key('discount-reason'),
            label: l10n.feesDiscountReason,
            helperText: l10n.feesDiscountReasonHint,
            controller: _reason,
            maxLength: 300,
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        Text(
          l10n.feesDiscountNote,
          style: text.bodySmall?.copyWith(color: colors.inkMuted),
        ),
        if (_problem != null)
          _Problem(_problem!, key: const Key('discount-problem')),
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            AppButton(
              label: l10n.uiCancel,
              variant: AppButtonVariant.secondary,
              onPressed: () => Navigator.pop(context),
            ),
            AppButton(
              key: const Key('discount-save'),
              label: l10n.feesDiscountSave,
              loading: _saving,
              onPressed: _valid ? _save : null,
            ),
          ],
        ),
      ],
    );
  }
}
