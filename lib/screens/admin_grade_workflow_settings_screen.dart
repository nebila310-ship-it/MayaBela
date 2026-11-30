import 'package:flutter/material.dart';

import 'package:mayabela/utils/scroll_safe_area.dart';
import 'package:mayabela/web_erp/widgets/grade_workflow_settings_card.dart';

class AdminGradeWorkflowSettingsScreen extends StatelessWidget {
  const AdminGradeWorkflowSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Grade approval workflow'),
      ),
      body: ListView(
        padding: listPagePadding(context),
        children: const [
          GradeWorkflowSettingsCard(),
        ],
      ),
    );
  }
}
