import 'package:flutter/material.dart';

import 'package:mayabela/web_erp/shell/web_erp_open_route.dart';
import 'package:mayabela/web_erp/shell/web_erp_shell.dart';

/// VM / APK entry points — eager so Admin/Staff home does not flash a spinner.
abstract final class DeferredWebErp {
  static Widget shell({Key? key}) => WebErpAdminShell(key: key);

  static Future<void> ensureLoaded() async {}

  static Future<void> openRoute(BuildContext context, String routeId) async {
    webErpOpenRoute(context, routeId);
  }
}
