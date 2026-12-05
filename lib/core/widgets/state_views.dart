import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:instructor_app/core/api/api_exception.dart';
import 'package:instructor_app/core/api/api_providers.dart';
import 'package:instructor_app/core/l10n/l10n.dart';
import 'package:instructor_app/core/theme/app_colors.dart';
import 'package:instructor_app/core/theme/app_metrics.dart';
import 'package:instructor_app/core/widgets/app_button.dart';

/// Loading, empty and error states, so no screen leaves them to chance
/// (design system §3.5). All text comes from the caller.

/// A centred spinner with a label for screen readers.
class LoadingView extends StatelessWidget {
  const LoadingView({required this.semanticsLabel, super.key});

  final String semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Semantics(
        label: semanticsLabel,
        liveRegion: true,
        child: const CircularProgressIndicator(),
      ),
    );
  }
}

/// Nothing to show yet: a title, an optional message and one action.
class EmptyView extends StatelessWidget {
  const EmptyView({
    required this.title,
    this.message,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final String title;
  final String? message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return _StateLayout(
      icon: icon,
      iconColor: AppColors.of(context).inkMuted,
      title: title,
      message: message,
      action: actionLabel != null && onAction != null
          ? AppButton(
              label: actionLabel!,
              onPressed: onAction,
              variant: AppButtonVariant.secondary,
            )
          : null,
    );
  }
}

/// Something failed: a plain message and a retry button. Given the [error],
/// a feature the workspace has switched off (403 FEATURE_NOT_IN_PLAN, e.g.
/// an optional feature of a new organisation, tes-taker #368) shows the
/// locked-feature message instead: no retry, since retrying cannot help.
class ErrorView extends ConsumerWidget {
  const ErrorView({
    required this.title,
    required this.retryLabel,
    required this.onRetry,
    this.message,
    this.error,
    this.lockedTitle,
    super.key,
  });

  final String title;
  final String? message;
  final String retryLabel;
  final VoidCallback onRetry;
  final Object? error;

  /// The screen's own "not in your plan" line, when it has one.
  final String? lockedTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = error;
    // The session only matters for an API refusal (and is read only then,
    // so the view also works outside the app's providers).
    final session = e is ApiException ? ref.watch(sessionProvider) : null;
    // Signed in with no school (an individual student or teacher): the
    // server refuses school pages with 403 "Choose a workspace first". Say
    // so, as the web's workspace gate does, instead of offering a retry.
    if (e is ApiException &&
        e.statusCode == 403 &&
        !e.isFeatureLocked &&
        session != null &&
        !session.isOrganization &&
        session.contextType != 'personal_teacher') {
      final l10n = context.l10n;
      return _StateLayout(
        key: const Key('no-workspace'),
        icon: Icons.apartment_outlined,
        iconColor: AppColors.of(context).inkMuted,
        title: l10n.organizationGateNoWorkspaceTitle,
        message: l10n.organizationGateNoWorkspace,
      );
    }
    if (e is ApiException && e.isFeatureLocked) {
      final l10n = context.l10n;
      final manage = session?.canManagePlan ?? false;
      return _StateLayout(
        key: const Key('feature-locked'),
        icon: Icons.lock_outline,
        iconColor: AppColors.of(context).inkMuted,
        title: lockedTitle ?? l10n.featuresLockedTitle,
        message: manage
            ? l10n.featuresLockedOwnerMessage
            : l10n.featuresLockedMemberMessage,
      );
    }
    return _StateLayout(
      icon: Icons.error_outline,
      iconColor: AppColors.of(context).danger,
      title: title,
      message: message,
      action: AppButton(label: retryLabel, onPressed: onRetry),
    );
  }
}

class _StateLayout extends StatelessWidget {
  const _StateLayout({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.message,
    this.action,
    super.key,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: AppSpacing.xxxl, color: iconColor),
            const SizedBox(height: AppSpacing.lg),
            Text(
              title,
              style: textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            if (message != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                message!,
                style: textTheme.bodyMedium?.copyWith(color: colors.inkMuted),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: AppSpacing.xl),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}
