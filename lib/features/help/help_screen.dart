import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:instructor_app/core/config/app_config.dart';
import 'package:instructor_app/core/l10n/l10n.dart';
import 'package:instructor_app/core/links/open_link.dart';
import 'package:instructor_app/core/widgets/state_views.dart';

/// The website's Help page (tes-taker #367): guides for the signed-in
/// person's role, in Bangla and English. The app opens it in the browser;
/// someone not signed in there sees the website's sign-in page first.
Uri helpUri() => Uri.parse('${AppConfig.webBaseUrl}/help');

class HelpScreen extends ConsumerWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return EmptyView(
      key: const Key('help-screen'),
      icon: Icons.menu_book_outlined,
      title: l10n.helpTitle,
      message: l10n.appHelpBody,
      actionLabel: l10n.appHelpOpen,
      onAction: () => ref.read(openLinkProvider)(helpUri()),
    );
  }
}
