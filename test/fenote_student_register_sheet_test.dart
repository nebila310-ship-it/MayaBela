import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Fenote student registration sheet PDF is committed', () {
    final file = File(
      'docs/fenote-raey/enrolment-forms/Fenote_Raey_Student_Registration_Sheet.pdf',
    );
    expect(file.existsSync(), isTrue);
    final bytes = file.readAsBytesSync();
    expect(bytes.length, greaterThan(4000));
    expect(String.fromCharCodes(bytes.take(8)), startsWith('%PDF'));
  });
}
