import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mayabela/deferred/deferred_web.dart';
import 'package:mayabela/deferred/maps_loader.dart';
import 'package:mayabela/deferred/platform_console_loader.dart';
import 'package:mayabela/deferred/scanner_loader.dart';
import 'package:mayabela/deferred/web_erp_loader.dart';
import 'package:mayabela/screens/admin_dashboard.dart';
import 'package:mayabela/screens/staff_dashboard.dart';
import 'package:mayabela/web_erp/shell/web_erp_shell.dart';

void main() {
  test('MAYABELA_DEFERRED_WEB defaults to preload, not lazy', () {
    expect(kDeferredWebLazy, isFalse);
    final src = File('lib/deferred/deferred_web.dart').readAsStringSync();
    expect(src, contains('fromEnvironment'));
    expect(src, contains("'MAYABELA_DEFERRED_WEB'"));
    expect(src, contains('defaultValue: false'));
  });

  test('web ERP loader is deferred only on dart2js / wasm', () {
    final loader = File('lib/deferred/web_erp_loader.dart').readAsStringSync();
    expect(loader, contains("if (dart.library.html)"));
    expect(loader, contains("if (dart.library.js_interop)"));
    expect(
      File('lib/deferred/web_erp_loader_web.dart').readAsStringSync(),
      contains("deferred as erp"),
    );
    expect(
      File('lib/screens/admin_dashboard.dart').readAsStringSync(),
      isNot(contains('web_erp/shell/web_erp_shell.dart')),
    );
    expect(
      File('lib/screens/staff_dashboard.dart').readAsStringSync(),
      isNot(contains('web_erp/shell/web_erp_shell.dart')),
    );
  });

  test('login graph does not eagerly import maps, scanner, or console', () {
    final dashboard = File('lib/setup/dashboard_setup.dart').readAsStringSync();
    expect(
      dashboard,
      isNot(contains("screens/transport_live_map_screen.dart")),
    );
    expect(dashboard, isNot(contains("screens/bus_tracking_screen.dart")));
    expect(dashboard, isNot(contains("screens/qr_entry_exit_screen.dart")));
    expect(
      dashboard,
      isNot(contains("screens/transport_qr_scanner_screen.dart")),
    );
    expect(dashboard, isNot(contains("web_erp/shell/web_erp_open_route.dart")));
    expect(dashboard, contains('deferred/maps_loader.dart'));
    expect(dashboard, contains('deferred/scanner_loader.dart'));
    expect(dashboard, contains('deferred/web_erp_loader.dart'));

    final login = File('lib/screens/login_screen.dart').readAsStringSync();
    expect(login, isNot(contains("screens/platform_console_screen.dart")));
    expect(login, contains('deferred/platform_console_loader.dart'));
    expect(login, contains('scheduleDeferredWebPreload'));

    expect(
      File('lib/deferred/maps_loader.dart').readAsStringSync(),
      contains('deferred as maps'),
    );
    expect(
      File('lib/deferred/scanner_loader.dart').readAsStringSync(),
      contains('deferred as scanner'),
    );
    expect(
      File('lib/deferred/platform_console_loader.dart').readAsStringSync(),
      contains('deferred as console'),
    );
  });

  test(
    'go-live and lesson plans do not pull excel_plus into core services',
    () {
      expect(
        File('lib/services/golive_service.dart').readAsStringSync(),
        isNot(contains('student_excel_import.dart')),
      );
      expect(
        File('lib/services/lesson_plan_service.dart').readAsStringSync(),
        isNot(contains('lesson_plan_template_service.dart')),
      );
      expect(
        File(
          'lib/services/lesson_plan_template_service.dart',
        ).readAsStringSync(),
        contains('package:excel_plus/excel_plus.dart'),
      );
    },
  );

  testWidgets('admin and staff dashboards still return the ERP shell on VM', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            expect(
              const AdminDashboard().build(context),
              isA<WebErpAdminShell>(),
            );
            expect(
              const StaffDashboard().build(context),
              isA<WebErpAdminShell>(),
            );
            expect(DeferredWebErp.shell(), isA<WebErpAdminShell>());
            return const SizedBox.shrink();
          },
        ),
      ),
    );
  });

  test('deferred loaders resolve on the VM', () async {
    await DeferredWebErp.ensureLoaded();
    await DeferredMaps.ensureLoaded();
    await DeferredScanner.ensureLoaded();
    await DeferredPlatformConsole.ensureLoaded();
  });

  test('bundle size reporter prints main.dart.js and part.js', () {
    final dir = Directory.systemTemp.createTempSync('web-bundle-size-');
    addTearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    File('${dir.path}/main.dart.js').writeAsBytesSync(List.filled(2048, 1));
    File(
      '${dir.path}/main.dart.js_1.part.js',
    ).writeAsBytesSync(List.filled(4096, 1));

    final result = Process.runSync('python3', [
      'tools/report_web_bundle_size.py',
      dir.path,
    ]);
    expect(result.exitCode, 0, reason: result.stderr);
    expect(result.stdout, contains('main.dart.js'));
    expect(result.stdout, contains('main.dart.js_1.part.js'));
    expect(result.stdout, contains('2.0 KiB'));
  });

  test('bundle size reporter fails when dart2js did not split', () {
    final dir = Directory.systemTemp.createTempSync('web-bundle-nosplit-');
    addTearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    File('${dir.path}/main.dart.js').writeAsBytesSync(List.filled(512, 1));

    final result = Process.runSync('python3', [
      'tools/report_web_bundle_size.py',
      dir.path,
    ]);
    expect(result.exitCode, 2);
    expect(result.stderr, contains('no deferred'));
  });
}
