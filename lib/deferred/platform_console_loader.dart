import 'package:flutter/material.dart';

import 'package:mayabela/deferred/deferred_web.dart';
import 'package:mayabela/deferred/platform_console_chunk.dart'
    deferred as console;

/// Platform console. Kept out of the login `main.dart.js` graph.
abstract final class DeferredPlatformConsole {
  static Future<void> ensureLoaded() => console.loadLibrary();

  static Future<void> open(BuildContext context) {
    return pushDeferredPage(
      context,
      load: console.loadLibrary,
      page: () => console.PlatformConsoleScreen(),
      rootNavigator: true,
    );
  }
}
