import 'package:flutter_riverpod/flutter_riverpod.dart';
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
import 'package:instructor_app/core/widgets/status_pill.dart';
import 'package:instructor_app/features/attendance/data/class_attendance.dart';
import 'package:instructor_app/features/shell/widgets/api_error_handling.dart';

/// How the roll is taken: everyone present, tick who is absent (the
/// default), or mark each student.
enum RollCallMode { absentOnly, each }

/// The roll-call codes the panel explains itself (the web's RollCallPanel).
String? rollCallErrorText(AppLocalizations l10n, Object e) => e is ApiException
    ? switch (e.code) {
        'ATTENDANCE_ROLL_CALL_NOT_NOW' =>
          l10n.classAttendanceRollCallErrorsATTENDANCEROLLCALLNOTNOW,
        'ATTENDANCE_ROLL_CALL_INCOMPLETE' =>
          l10n.classAttendanceRollCallErrorsATTENDANCEROLLCALLINCOMPLETE,
        'ATTENDANCE_ROLL_CALL_NOT_ROLL_CALL' =>
          l10n.classAttendanceRollCallErrorsATTENDANCEROLLCALLNOTROLLCALL,
        _ => null,
      }
    : null;

/// The teacher's roll call in a roll-call class (tes-taker #369, ATT-21).
/// Both modes send every student; students on approved leave are listed
/// and left out (the server saves them as Leave). Taken again the same day,
/// it changes what differs.
class RollCallPanel extends ConsumerStatefulWidget {
  const RollCallPanel({required this.detail, required this.onSaved, super.key});

  final ClassSessionDetail detail;
  final ValueChanged<ClassSessionDetail> onSaved;

  @override
  ConsumerState<RollCallPanel> createState() => _RollCallPanelState();
}

class _RollCallPanelState extends ConsumerState<RollCallPanel> {
  RollCallMode _mode = RollCallMode.absentOnly;
  final Map<String, String> _marks = {};
  bool _saving = false;
  String? _problem;

  List<RosterRow> get _onRoll =>
      widget.detail.students.where((r) => r.status != 'LEAVE').toList();
  List<RosterRow> get _onLeave =>
      widget.detail.students.where((r) => r.status == 'LEAVE').toList();

  @override
  void initState() {
    super.initState();
    _startFromTaken();
  }

  @override
  void didUpdateWidget(RollCallPanel old) {
    super.didUpdateWidget(old);
    if (!identical(old.detail, widget.detail)) _startFromTaken();
  }

  /// Start from the marks already taken, if any.
  void _startFromTaken() {
    _marks.clear();
    for (final r in _onRoll) {
      if (r.status == 'PRESENT' || r.status == 'ABSENT') {
        _marks[r.id] = r.status;
      }
    }
  }

  /// "Everyone present": an unticked student is Present.
  String? _markOf(String id) => _mode == RollCallMode.absentOnly
      ? (_marks[id] == 'ABSENT' ? 'ABSENT' : 'PRESENT')
      : _marks[id];

  Future<void> _save() async {
    if (_saving) return;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final s = widget.detail.session;
    setState(() {
      _saving = true;
      _problem = null;
    });
    try {
      final d = await ref.read(classAttendanceRepositoryProvider).rollCall(
        s.slotId,
        s.date,
        {for (final r in _onRoll) r.id: _markOf(r.id)!},
      );
      if (!mounted) return;
      widget.onSaved(d);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n.classAttendanceRollCallSavedToast(d.session.label),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final known = rollCallErrorText(l10n, e);
      if (known != null) {
        setState(() => _problem = known);
      } else if (!await handleCommonApiError(
            context,
            e,
            session: ref.read(sessionProvider),
          ) &&
          mounted) {
        setState(() => _problem = apiErrorText(l10n, e));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _name(RosterRow r, String language) {
    final roll = r.rollNo;
    if (roll == null || roll.isEmpty) return r.name;
    final n = int.tryParse(roll);
    return '${n != null ? OrgTime.number(n, language) : roll}. ${r.name}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final text = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    final s = widget.detail.session;
    final onRoll = _onRoll;
    final marked = onRoll.where((r) => _markOf(r.id) != null).length;
    final absent = onRoll.where((r) => _markOf(r.id) == 'ABSENT').length;
    final complete = marked == onRoll.length && onRoll.isNotEmpty;
    return AppCard(
      key: const Key('roll-call'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              Text(l10n.classAttendanceRollCallTitle, style: text.titleMedium),
              StatusPill(
                key: const Key('roll-call-state'),
                label: s.rollCallTaken
                    ? l10n.classAttendanceRollCallTaken
                    : l10n.classAttendanceRollCallNotTaken,
                tone: s.rollCallTaken ? StatusTone.success : StatusTone.warning,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (!s.canTakeRollCall)
            Text(
              s.rollCallTaken
                  ? l10n.classAttendanceRollCallClosedTaken
                  : l10n.classAttendanceRollCallClosedNotTaken,
              key: const Key('roll-call-closed'),
              style: text.bodySmall?.copyWith(color: colors.inkMuted),
            )
          else ...[
            Text(l10n.classAttendanceRollCallHow, style: text.titleSmall),
            RadioGroup<RollCallMode>(
              groupValue: _mode,
              onChanged: (m) => setState(() => _mode = m ?? _mode),
              child: Column(
                children: [
                  RadioListTile<RollCallMode>(
                    key: const Key('roll-call-mode-absent'),
                    value: RollCallMode.absentOnly,
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.classAttendanceRollCallModeAbsentOnly),
                  ),
                  RadioListTile<RollCallMode>(
                    key: const Key('roll-call-mode-each'),
                    value: RollCallMode.each,
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.classAttendanceRollCallModeEach),
                  ),
                ],
              ),
            ),
            Text(
              _mode == RollCallMode.absentOnly
                  ? l10n.classAttendanceRollCallModeAbsentOnlyHint
                  : l10n.classAttendanceRollCallModeEachHint,
              style: text.bodySmall?.copyWith(color: colors.inkMuted),
            ),
            const SizedBox(height: AppSpacing.sm),
            if (onRoll.isEmpty)
              Text(
                l10n.classAttendanceRollCallNoStudents,
                style: text.bodySmall?.copyWith(color: colors.inkMuted),
              )
            else
              Semantics(
                label: l10n.classAttendanceRollCallListLabel,
                container: true,
                child: Column(
                  children: [
                    for (final (i, r) in onRoll.indexed) ...[
                      if (i > 0) const Divider(height: 1),
                      if (_mode == RollCallMode.absentOnly)
                        CheckboxListTile(
                          key: Key('roll-absent-${r.id}'),
                          value: _marks[r.id] == 'ABSENT',
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(_name(r, language)),
                          subtitle: Text(
                            _markOf(r.id) == 'ABSENT'
                                ? l10n.classAttendanceRollCallAbsent
                                : l10n.classAttendanceRollCallPresent,
                          ),
                          onChanged: (v) => setState(
                            () =>
                                _marks[r.id] = v == true ? 'ABSENT' : 'PRESENT',
                          ),
                        )
                      else
                        _EachRow(
                          key: Key('roll-each-${r.id}'),
                          name: _name(r, language),
                          mark: _marks[r.id],
                          onMark: (m) => setState(() => _marks[r.id] = m),
                        ),
                    ],
                  ],
                ),
              ),
            if (_onLeave.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                l10n.classAttendanceRollCallOnLeave(
                  _onLeave.map((r) => r.name).join(', '),
                ),
                key: const Key('roll-call-leave'),
                style: text.bodySmall?.copyWith(color: colors.inkMuted),
              ),
            ],
            if (_problem != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                _problem!,
                key: const Key('roll-call-problem'),
                style: text.bodyMedium?.copyWith(color: colors.danger),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                Text(
                  complete
                      ? l10n.classAttendanceRollCallSummary(
                          marked - absent,
                          absent,
                        )
                      : l10n.classAttendanceRollCallMarked(
                          marked,
                          onRoll.length,
                        ),
                  key: const Key('roll-call-count'),
                  style: text.bodyMedium?.copyWith(color: colors.inkMuted),
                ),
                AppButton(
                  key: const Key('roll-call-save'),
                  label: s.rollCallTaken
                      ? l10n.classAttendanceRollCallSaveChanges
                      : l10n.classAttendanceRollCallSave,
                  loading: _saving,
                  onPressed: complete ? _save : null,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// "Mark each student": Present or Absent for one student.
class _EachRow extends StatelessWidget {
  const _EachRow({
    required this.name,
    required this.mark,
    required this.onMark,
    super.key,
  });

  final String name;
  final String? mark;
  final ValueChanged<String> onMark;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        children: [
          Text(name),
          SegmentedButton<String>(
            showSelectedIcon: false,
            emptySelectionAllowed: true,
            segments: [
              ButtonSegment(
                value: 'PRESENT',
                label: Text(l10n.classAttendanceRollCallPresent),
              ),
              ButtonSegment(
                value: 'ABSENT',
                label: Text(l10n.classAttendanceRollCallAbsent),
              ),
            ],
            selected: {?mark},
            onSelectionChanged: (s) {
              if (s.isNotEmpty) onMark(s.first);
            },
          ),
        ],
      ),
    );
  }
}
