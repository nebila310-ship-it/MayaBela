import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'package:mayabela/models/bus_route.dart';
import 'package:mayabela/web_erp/widgets/web_erp_hscroll.dart';
import 'package:mayabela/widgets/free_street_map.dart';

/// Login/ERP chip opens this so Arabic + tables + maps can be checked
/// on the skwasm preview without a school session.
Future<void> showSkwasmPreviewSamples(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) {
      final height = MediaQuery.sizeOf(context).height * 0.82;
      return SizedBox(height: height, child: const SkwasmPreviewSamples());
    },
  );
}

class SkwasmPreviewSamples extends StatelessWidget {
  const SkwasmPreviewSamples({super.key});

  static const _addis = LatLng(9.0054, 38.7636);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: ListView(
        children: [
          Text(
            'skwasm spike samples',
            key: const Key('skwasm-preview-samples-title'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          const Text(
            'ERP table scroll and live-map tiles under COEP credentialless. '
            'Tap عر on login for Arabic.',
          ),
          const SizedBox(height: 16),
          Text('ERP table', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          SizedBox(
            height: 220,
            child: WebErpHScroll(
              minChildWidth: 920,
              child: DataTable(
                columns: [
                  DataColumn(label: Text('ID')),
                  DataColumn(label: Text('Student')),
                  DataColumn(label: Text('Grade')),
                  DataColumn(label: Text('Section')),
                  DataColumn(label: Text('Guardian')),
                  DataColumn(label: Text('Phone')),
                  DataColumn(label: Text('Campus')),
                  DataColumn(label: Text('Status')),
                ],
                rows: [
                  DataRow(
                    cells: [
                      DataCell(Text('STU-1001')),
                      DataCell(Text('Amina Bekele')),
                      DataCell(Text('Grade 2')),
                      DataCell(Text('2C')),
                      DataCell(Text('Parent 1')),
                      DataCell(Text('+251 91 000 0001')),
                      DataCell(Text('Bole')),
                      DataCell(Text('Active')),
                    ],
                  ),
                  DataRow(
                    cells: [
                      DataCell(Text('STU-1002')),
                      DataCell(Text('Yusuf Ahmed')),
                      DataCell(Text('Grade 3')),
                      DataCell(Text('3A')),
                      DataCell(Text('Parent 2')),
                      DataCell(Text('+251 91 000 0002')),
                      DataCell(Text('CMC')),
                      DataCell(Text('Active')),
                    ],
                  ),
                  DataRow(
                    cells: [
                      DataCell(Text('STU-1003')),
                      DataCell(Text('Sara Hailu')),
                      DataCell(Text('Grade 4')),
                      DataCell(Text('4B')),
                      DataCell(Text('Parent 3')),
                      DataCell(Text('+251 91 000 0003')),
                      DataCell(Text('Kazanchis')),
                      DataCell(Text('Active')),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('Live map', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          SizedBox(
            height: 280,
            child: FreeStreetMap(
              center: _addis,
              liveBus: _addis,
              busLabel: 'Bus 1',
              stops: [
                BusStop(
                  name: 'Bole',
                  scheduledTime: '07:00',
                  students: const [],
                  latitude: 9.01,
                  longitude: 38.79,
                ),
                BusStop(
                  name: 'School',
                  scheduledTime: '07:40',
                  students: const [],
                  latitude: 9.00,
                  longitude: 38.76,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
