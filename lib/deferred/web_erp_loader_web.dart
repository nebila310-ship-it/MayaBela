import 'package:flutter/material.dart';

import 'package:mayabela/deferred/deferred_web.dart';
import 'package:mayabela/deferred/web_erp_chunk.dart' deferred as erp;

/// Web entry points — ERP lives in a dart2js `*.part.js` chunk.
abstract final class DeferredWebErp {
  static Widget shell({Key? key}) => DeferredLibraryHost(
    key: key,
    load: erp.loadLibrary,
    builder: () => erp.WebErpAdminShell(),
  );

  static Future<void> ensureLoaded() => erp.loadLibrary();

  static Future<void> openRoute(BuildContext context, String routeId) async {
    final ok = await ensureDeferredLibrary(context, erp.loadLibrary);
    if (!ok || !context.mounted) return;
    erp.webErpOpenRoute(context, routeId);
  }
}
