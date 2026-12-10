import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mayabela/platform/skwasm_preview.dart';
import 'package:mayabela/platform/skwasm_preview_samples.dart';
import 'package:mayabela/web_erp/widgets/web_erp_hscroll.dart';
import 'package:mayabela/widgets/free_street_map.dart';

void main() {
  test('skwasm preview flag is off in production dart2js tests', () {
    expect(kSkwasmPreview, isFalse);
    expect(skwasmPreviewLabel, isNull);
    final src = File('lib/platform/skwasm_preview.dart').readAsStringSync();
    expect(src, contains("'MAYABELA_SKWASM_PREVIEW'"));
    expect(src, contains('defaultValue: false'));
    expect(src, contains("'dart.tool.dart2wasm'"));
  });

  testWidgets('preview chip is absent when the flag is off', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SkwasmPreviewChip())),
    );
    expect(find.byKey(const Key('skwasm-preview-chip')), findsNothing);
  });

  testWidgets('spike samples host an ERP table scroller and a street map', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1100, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SkwasmPreviewSamples())),
    );
    await tester.pump();

    expect(
      find.byKey(const Key('skwasm-preview-samples-title')),
      findsOneWidget,
    );
    expect(find.byType(WebErpHScroll), findsOneWidget);
    expect(find.byType(DataTable), findsOneWidget);
    expect(find.text('Amina Bekele'), findsOneWidget);
    expect(find.byType(FreeStreetMap), findsOneWidget);
    expect(find.text('OSM'), findsOneWidget);
  });

  test('prepare_skwasm_preview stamps COEP and wasm MIME on a fake build', () {
    final dir = Directory.systemTemp.createTempSync('skwasm-preview-');
    addTearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    File('${dir.path}/main.dart.wasm').writeAsBytesSync(List.filled(64, 1));
    File(
      '${dir.path}/_headers',
    ).writeAsStringSync(File('web/_headers').readAsStringSync());
    File(
      '${dir.path}/_worker.js',
    ).writeAsStringSync(File('web/_worker.js').readAsStringSync());

    final result = Process.runSync('python3', [
      'tools/prepare_skwasm_preview.py',
      dir.path,
    ]);
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');

    final headers = File('${dir.path}/_headers').readAsStringSync();
    expect(headers, contains('Cross-Origin-Embedder-Policy: credentialless'));
    expect(headers, contains("'wasm-unsafe-eval'"));
    expect(headers, contains('/main.dart.wasm'));
    expect(headers, contains('Content-Type: application/wasm'));

    final worker = File('${dir.path}/_worker.js').readAsStringSync();
    expect(worker, contains('applySkwasmHeaders'));
    expect(worker, contains('credentialless'));
  });

  test('bundle size reporter accepts a dart2wasm main.dart.wasm', () {
    final dir = Directory.systemTemp.createTempSync('web-bundle-wasm-');
    addTearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    File('${dir.path}/main.dart.wasm').writeAsBytesSync(List.filled(4096, 1));
    File('${dir.path}/main.dart.mjs').writeAsBytesSync(List.filled(512, 1));
    File('${dir.path}/main.dart.js').writeAsBytesSync(List.filled(1024, 1));

    final result = Process.runSync('python3', [
      'tools/report_web_bundle_size.py',
      dir.path,
    ]);
    expect(result.exitCode, 0, reason: result.stderr);
    expect(result.stdout, contains('main.dart.wasm'));
    expect(result.stdout, contains('4.0 KiB'));
  });

  test('skwasm workflow deploys a preview branch, not production main', () {
    final yml = File(
      '.github/workflows/deploy-skwasm-preview.yml',
    ).readAsStringSync();
    expect(yml, contains('flutter build web --wasm'));
    expect(yml, contains('--branch=skwasm'));
    expect(yml, contains('MAYABELA_SKWASM_PREVIEW=true'));
    expect(
      yml,
      isNot(
        contains(
          'pages deploy build/web --project-name=mayabela --branch=main',
        ),
      ),
    );
    expect(yml, contains('prepare_skwasm_preview.py'));
    expect(
      File('.github/workflows/deploy-cloudflare-pages.yml').readAsStringSync(),
      isNot(contains('--wasm')),
    );
  });
}
