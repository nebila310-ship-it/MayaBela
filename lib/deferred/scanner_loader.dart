import 'package:flutter/material.dart';

import 'package:mayabela/deferred/deferred_web.dart';
import 'package:mayabela/deferred/scanner_chunk.dart' deferred as scanner;
import 'package:mayabela/models/transport_passenger.dart';

/// QR / camera scanners. `mobile_scanner` stays out of `main.dart.js`.
abstract final class DeferredScanner {
  static Future<void> ensureLoaded() => scanner.loadLibrary();

  static Future<void> openQrEntryExit(
    BuildContext context, {
    required String role,
    String? scopedClassName,
  }) {
    return pushDeferredPage(
      context,
      load: scanner.loadLibrary,
      page: () => scanner.QrEntryExitScreen(
        role: role == 'driver'
            ? scanner.QrScreenRole.driver
            : role == 'parent'
            ? scanner.QrScreenRole.parent
            : scanner.QrScreenRole.teacher,
        scopedClassName: scopedClassName,
      ),
    );
  }

  static Future<void> openTransportQrScanner(
    BuildContext context, {
    required String driverId,
    bool discharge = false,
  }) {
    return pushDeferredPage(
      context,
      load: scanner.loadLibrary,
      page: () => scanner.TransportQrScannerScreen(
        driverId: driverId,
        initialMode: discharge
            ? TransportScanMode.discharge
            : TransportScanMode.onboard,
      ),
    );
  }

  static Future<void> showScanDialog({
    required BuildContext context,
    required bool Function(String code) onCode,
    String? title,
    String? subtitle,
    String? cancelLabel,
    String unavailableMessage =
        'Camera scanner is not available on this device.',
    String errorMessage = 'Unable to start the camera scanner.',
    String permissionDeniedMessage =
        'Camera permission is required to scan QR codes.',
    String startingMessage = 'Starting camera…',
    String retryLabel = 'Try again',
  }) async {
    final ok = await ensureDeferredLibrary(context, scanner.loadLibrary);
    if (!ok || !context.mounted) return;
    await scanner.showProfessionalQrScanDialog(
      context: context,
      onCode: onCode,
      title: title,
      subtitle: subtitle,
      cancelLabel: cancelLabel,
      unavailableMessage: unavailableMessage,
      errorMessage: errorMessage,
      permissionDeniedMessage: permissionDeniedMessage,
      startingMessage: startingMessage,
      retryLabel: retryLabel,
    );
  }
}
