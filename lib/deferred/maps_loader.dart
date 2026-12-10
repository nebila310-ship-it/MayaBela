import 'package:flutter/material.dart';

import 'package:mayabela/deferred/deferred_web.dart';
import 'package:mayabela/deferred/maps_chunk.dart' deferred as maps;

/// Live map / bus tracking. Heavy `flutter_map` code stays out of `main.dart.js`.
abstract final class DeferredMaps {
  static Future<void> ensureLoaded() => maps.loadLibrary();

  static Future<void> openLiveMap(
    BuildContext context, {
    required String driverId,
    String? childName,
    bool showPassengersAction = false,
    bool autoStartDriverSharing = false,
  }) {
    return pushDeferredPage(
      context,
      load: maps.loadLibrary,
      page: () => maps.TransportLiveMapScreen(
        driverId: driverId,
        childName: childName,
        showPassengersAction: showPassengersAction,
        autoStartDriverSharing: autoStartDriverSharing,
      ),
    );
  }

  static Future<void> openBusTracking(
    BuildContext context, {
    required String view,
    String? childName,
  }) {
    return pushDeferredPage(
      context,
      load: maps.loadLibrary,
      page: () => maps.BusTrackingScreen(
        view: view == 'driver'
            ? maps.BusTrackingView.driver
            : maps.BusTrackingView.parent,
        childName: childName,
      ),
    );
  }
}
