import 'package:flutter/material.dart';

import 'package:mayabela/deferred/web_erp_loader.dart';

/// School owner home — same ERP catalog as the web app (phone uses a drawer).
class AdminDashboard extends StatelessWidget {
  const AdminDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return DeferredWebErp.shell();
  }
}
