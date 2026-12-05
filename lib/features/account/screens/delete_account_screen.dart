import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:instructor_app/core/api/api_exception.dart';
import 'package:instructor_app/core/api/api_providers.dart';
import 'package:instructor_app/core/l10n/l10n.dart';
import 'package:instructor_app/core/theme/app_colors.dart';
import 'package:instructor_app/core/theme/app_metrics.dart';
import 'package:instructor_app/core/widgets/app_button.dart';
import 'package:instructor_app/core/widgets/app_card.dart';
import 'package:instructor_app/core/widgets/app_text_field.dart';
import 'package:instructor_app/core/widgets/state_views.dart';
import 'package:instructor_app/features/account/data/account_repository.dart';
import 'package:instructor_app/features/auth/data/auth_error_text.dart';
import 'package:instructor_app/features/auth/data/signup_repository.dart';

/// Account → Delete account (tes-taker #364; both stores require it). The
/// server deactivates and anonymises the account and keeps the school's
/// history. Owners of an organisation can't delete yet: they are told to
/// contact support. Confirmed with the password or an SMS code.
class DeleteAccountScreen extends ConsumerWidget {
  const DeleteAccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final status = ref.watch(deletionStatusProvider);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: status.when(
          loading: () => LoadingView(semanticsLabel: l10n.appDeleteTitle),
          error: (e, _) => ErrorView(
            error: e,
            title: l10n.appDeleteFailed,
            retryLabel: l10n.uiErrorRetry,
            onRetry: () => ref.invalidate(deletionStatusProvider),
          ),
          data: (s) => ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Text(
                l10n.appDeleteTitle,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: AppSpacing.lg),
              const _WhatHappens(),
              const SizedBox(height: AppSpacing.lg),
              if (s.canDelete)
                const _DeleteForm()
              else
                _OwnerCard(organizations: s.ownedOrganizations),
            ],
          ),
        ),
      ),
    );
  }
}

class _WhatHappens extends StatelessWidget {
  const _WhatHappens();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.appDeleteIntro,
            style: text.bodyMedium?.copyWith(color: colors.danger),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(l10n.appDeleteWhatTitle, style: text.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          for (final line in [
            l10n.appDeleteWhatName,
            l10n.appDeleteWhatLeave,
            l10n.appDeleteWhatKept,
            l10n.appDeleteWhatSignOut,
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('•  '),
                  Expanded(child: Text(line)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _OwnerCard extends StatelessWidget {
  const _OwnerCard({required this.organizations});

  final List<String> organizations;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    return AppCard(
      key: const Key('delete-owner'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.appDeleteOwnerTitle, style: text.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          Text(l10n.appDeleteOwnerBody(organizations.join(', '))),
        ],
      ),
    );
  }
}

enum _Method { password, code }

class _DeleteForm extends ConsumerStatefulWidget {
  const _DeleteForm();

  @override
  ConsumerState<_DeleteForm> createState() => _DeleteFormState();
}

class _DeleteFormState extends ConsumerState<_DeleteForm> {
  final _password = TextEditingController();
  final _code = TextEditingController();
  final _reason = TextEditingController();
  _Method _method = _Method.password;
  String? _maskedPhone;
  bool _understood = false;
  bool _sending = false;
  bool _deleting = false;
  String? _fieldError;
  String? _formError;

  @override
  void dispose() {
    _password.dispose();
    _code.dispose();
    _reason.dispose();
    super.dispose();
  }

  String _errorText(ApiException e) {
    final l10n = context.l10n;
    if (e.kind == ApiErrorKind.network || e.kind == ApiErrorKind.timeout) {
      return l10n.appNoConnection;
    }
    return switch (e.code) {
      'INVALID_PASSWORD' => l10n.appDeleteWrongPassword,
      'OTP_LOCKED' => l10n.appDeleteLocked,
      _ => authErrorText(e, l10n) ?? l10n.appDeleteFailed,
    };
  }

  Future<void> _sendCode() async {
    if (_sending) return;
    setState(() {
      _sending = true;
      _formError = null;
      _fieldError = null;
    });
    try {
      final phone = await ref
          .read(accountRepositoryProvider)
          .sendDeletionCode();
      if (mounted) setState(() => _maskedPhone = phone);
    } on ApiException catch (e) {
      if (mounted) setState(() => _formError = _errorText(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _delete() async {
    if (_deleting) return;
    final l10n = context.l10n;
    final usePassword = _method == _Method.password;
    final secret = (usePassword ? _password.text : _code.text).trim();
    if (secret.isEmpty) {
      setState(
        () => _fieldError = usePassword
            ? l10n.appDeleteNeedPassword
            : l10n.appDeleteNeedCode,
      );
      return;
    }
    setState(() {
      _fieldError = null;
      _formError = null;
    });
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l10n.appDeleteDialogTitle),
        content: Text(l10n.appDeleteDialogBody),
        actions: [
          // Starts on Cancel (design system: ConfirmDialog).
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(l10n.uiCancel),
          ),
          TextButton(
            key: const Key('delete-confirm'),
            onPressed: () => Navigator.of(dialog).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.of(dialog).danger,
            ),
            child: Text(l10n.appDeleteSubmit),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _deleting = true);
    try {
      await ref
          .read(accountRepositoryProvider)
          .deleteAccount(
            password: usePassword ? _password.text : null,
            otp: usePassword ? null : secret,
            reason: _reason.text,
          );
      // Every device is signed out on the server. Forget the session here;
      // the router goes to sign-in and the workspace data goes with it.
      ref.read(loginNoticeProvider.notifier).show(l10n.appDeleteDone);
      await ref.read(sessionHolderProvider).clear();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'OWNER_MUST_TRANSFER') {
        ref.invalidate(deletionStatusProvider);
        return;
      }
      final field =
          e.code == 'INVALID_PASSWORD' ||
          e.code == 'OTP_INVALID' ||
          e.code == 'OTP_EXPIRED';
      setState(() {
        if (field) {
          _fieldError = _errorText(e);
        } else {
          _formError = _errorText(e);
        }
      });
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.appDeleteConfirmWith, style: text.titleMedium),
          RadioGroup<_Method>(
            groupValue: _method,
            onChanged: (m) => setState(() {
              _method = m ?? _method;
              _fieldError = null;
              _formError = null;
            }),
            child: Column(
              children: [
                RadioListTile<_Method>(
                  key: const Key('delete-by-password'),
                  value: _Method.password,
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.appDeleteUsePassword),
                ),
                RadioListTile<_Method>(
                  key: const Key('delete-by-code'),
                  value: _Method.code,
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.appDeleteUseCode),
                ),
              ],
            ),
          ),
          if (_method == _Method.password)
            AppTextField(
              key: const Key('delete-password'),
              label: l10n.appDeletePassword,
              hint: l10n.appDeletePasswordHint,
              controller: _password,
              errorText: _fieldError,
              obscure: true,
              showLabel: l10n.authShowPassword,
              hideLabel: l10n.authHidePassword,
              autofillHints: const [AutofillHints.password],
            )
          else ...[
            if (_maskedPhone != null) ...[
              Text(
                l10n.appDeleteCodeSent(_maskedPhone!),
                key: const Key('delete-code-sent'),
              ),
              const SizedBox(height: AppSpacing.sm),
              AppTextField(
                key: const Key('delete-code'),
                label: l10n.appDeleteCode,
                hint: l10n.appDeleteCodeHint,
                controller: _code,
                errorText: _fieldError,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                key: const Key('delete-send-code'),
                label: _maskedPhone == null
                    ? l10n.appDeleteSendCode
                    : l10n.appDeleteResend,
                variant: _maskedPhone == null
                    ? AppButtonVariant.secondary
                    : AppButtonVariant.text,
                loading: _sending,
                onPressed: _sendCode,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            key: const Key('delete-reason'),
            label: l10n.appDeleteReason,
            hint: l10n.appDeleteReasonHint,
            controller: _reason,
            maxLines: 3,
            maxLength: 500,
          ),
          CheckboxListTile(
            key: const Key('delete-understand'),
            value: _understood,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(l10n.appDeleteUnderstand),
            onChanged: (v) => setState(() => _understood = v ?? false),
          ),
          if (_formError != null) ...[
            Text(
              _formError!,
              key: const Key('delete-error'),
              style: TextStyle(color: colors.danger),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppButton(
              key: const Key('delete-submit'),
              label: l10n.appDeleteSubmit,
              variant: AppButtonVariant.danger,
              loading: _deleting,
              onPressed:
                  _understood &&
                      (_method == _Method.password || _maskedPhone != null)
                  ? _delete
                  : null,
            ),
          ),
        ],
      ),
    );
  }
}
