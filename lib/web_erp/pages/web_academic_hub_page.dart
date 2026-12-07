import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/screens/admin_classes_screens.dart';
import 'package:mayabela/web_erp/pages/web_approvals_page.dart';
import 'package:mayabela/web_erp/theme/web_erp_theme.dart';
import 'package:mayabela/web_erp/utils/web_viewport.dart';

/// Academic Management: approvals workflow first, then classes.
class WebAcademicHubPage extends StatefulWidget {
  const WebAcademicHubPage({super.key, this.onNavigate});

  final ValueChanged<String>? onNavigate;

  @override
  State<WebAcademicHubPage> createState() => _WebAcademicHubPageState();
}

class _WebAcademicHubPageState extends State<WebAcademicHubPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final narrow = WebViewport.isNarrow(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            narrow ? 12 : 20,
            narrow ? 12 : 20,
            narrow ? 12 : 20,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('Academic Management'),
                style: WebErpTheme.sectionTitle(context),
              ),
              const SizedBox(height: 4),
              Text(tr('Approvals & workflow is on this desk. Choose lesson plans, '
                'draft exams, grades, or another workflow, then set the offices '
                'if you are the school owner. Classes stays on the next tab.'),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 12),
              TabBar(
                controller: _tabs,
                isScrollable: true,
                tabs: [
                  Tab(text: tr('Approvals & workflow')),
                  Tab(text: tr('Classes')),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              WebApprovalsPage(
                onNavigate: widget.onNavigate,
                embedded: true,
              ),
              const AdminGradesScreen(embedded: true),
            ],
          ),
        ),
      ],
    );
  }
}
