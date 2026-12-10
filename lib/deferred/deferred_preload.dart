import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import 'package:mayabela/deferred/deferred_web.dart';
import 'package:mayabela/deferred/maps_loader.dart';
import 'package:mayabela/deferred/platform_console_loader.dart';
import 'package:mayabela/deferred/scanner_loader.dart';
import 'package:mayabela/deferred/web_erp_loader.dart';

bool _preloadStarted = false;

/// Warm deferred chunks after the first login frame.
///
/// No-op when [kDeferredWebLazy] is true, or when not running on web.
void scheduleDeferredWebPreload() {
  if (!kIsWeb || kDeferredWebLazy || _preloadStarted) return;
  _preloadStarted = true;
  SchedulerBinding.instance.scheduleTask(_preloadChunks, Priority.idle);
}

Future<void> _ignoreLoad(Future<void> Function() load) async {
  try {
    await load();
  } catch (_) {}
}

Future<void> _preloadChunks() async {
  // Let the login (or restored home) paint before competing for bandwidth.
  await Future<void>.delayed(const Duration(milliseconds: 400));
  await Future.wait<void>([
    _ignoreLoad(DeferredWebErp.ensureLoaded),
    _ignoreLoad(DeferredMaps.ensureLoaded),
    _ignoreLoad(DeferredScanner.ensureLoaded),
    _ignoreLoad(DeferredPlatformConsole.ensureLoaded),
  ]);
}
