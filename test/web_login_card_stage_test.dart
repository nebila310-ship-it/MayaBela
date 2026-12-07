import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mayabela/web_erp/login/web_login_shell.dart';

void main() {
  testWidgets('Arabic keeps the login card in the same slot as English', (
    tester,
  ) async {
    const size = Size(1280, 800);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    Future<Rect> pump(TextDirection dir) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: dir,
            child: const Scaffold(
              body: WebLoginCardStage(
                card: SizedBox(key: Key('login-card'), width: 440, height: 280),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      return tester.getRect(find.byKey(const Key('login-card')));
    }

    final ltr = await pump(TextDirection.ltr);
    final rtl = await pump(TextDirection.rtl);

    expect(rtl.left, closeTo(ltr.left, 0.5));
    expect(rtl.center.dx, greaterThan(size.width / 2));
    // Unfixed RTL Row(3, card, 2) would sit ~114px further left on 1280.
    expect(ltr.left - rtl.left, lessThan(8));
  });
}
