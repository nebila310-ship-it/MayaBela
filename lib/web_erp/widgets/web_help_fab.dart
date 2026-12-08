import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/screens/product_support_form_screen.dart';
import 'package:mayabela/web_erp/utils/web_viewport.dart';

class WebHelpFab extends StatelessWidget {
  const WebHelpFab({super.key});

  @override
  Widget build(BuildContext context) {
    final compact = WebViewport.isCompactPhone(context);
    if (compact) {
      return FloatingActionButton(
        onPressed: () => _showHelp(context),
        tooltip: tr('Help'),
        child: const Icon(Icons.help_outline),
      );
    }
    return FloatingActionButton.extended(
      onPressed: () => _showHelp(context),
      icon: const Icon(Icons.help_outline),
      label: Text(tr('Help')),
    );
  }

  void _showHelp(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('MaJo Web Admin — Quick Guide')),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('Keyboard shortcuts')),
              SizedBox(height: 8),
              Text(tr('• Ctrl+K — Global search')),
              Text(tr('• Ctrl+/ — Global search')),
              SizedBox(height: 16),
              Text(tr('Tips')),
              SizedBox(height: 8),
              Text(tr('• Pin pages with the star in breadcrumbs')),
              Text(tr('• Use Quick Add (+) for common tasks')),
              Text(tr('• Session auto-locks after 30 minutes idle')),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              ProductSupportFormScreen.open(context);
            },
            child: Text(tr('Support & comments')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('Close')),
          ),
        ],
      ),
    );
  }
}
