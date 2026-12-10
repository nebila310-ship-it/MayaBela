import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/models/fee_record.dart';
import 'package:mayabela/models/finance_models.dart';
import 'package:mayabela/models/payroll_models.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/finance_service.dart';
import 'package:mayabela/services/payroll_service.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/student_registry_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const mayu = 'MAYU-INTL';
  const mal838 = 'MAL838';

  void signIn(String schoolId) {
    AuthService.currentUser = RegisteredUser(
      username: 'admin.${schoolId.toLowerCase()}',
      password: 'x',
      roleKey: AuthService.roleAdmin,
      schoolId: schoolId,
      fullName: '$schoolId Admin',
    );
    AuthService.sessionSchoolId = schoolId;
  }

  FinanceInvoice invoice({
    required String id,
    required String studentName,
    String schoolId = '',
  }) {
    return FinanceInvoice(
      id: id,
      schoolId: schoolId,
      studentId: 'STU-$id',
      studentName: studentName,
      grade: '1',
      className: '1A',
      title: '$studentName tuition',
      academicYear: '2025/2026',
      amount: 10000,
      dueDate: DateTime.utc(2026, 12, 20),
    );
  }

  FinanceExpense expense({
    required String id,
    required String category,
    String schoolId = '',
  }) {
    return FinanceExpense(
      id: id,
      schoolId: schoolId,
      category: category,
      amount: 500,
      date: DateTime.utc(2026, 12, 1),
      requestedBy: 'staff.$schoolId',
    );
  }

  FinancePayable payable({
    required String id,
    required String supplier,
    String schoolId = '',
  }) {
    return FinancePayable(
      id: id,
      schoolId: schoolId,
      supplier: supplier,
      department: 'Academics',
      amount: 2000,
      dueDate: DateTime.utc(2026, 12, 15),
    );
  }

  FinanceCashbox cashbox({
    required String id,
    required String name,
    String schoolId = '',
    double opening = 8000,
  }) {
    return FinanceCashbox(
      id: id,
      schoolId: schoolId,
      name: name,
      openingBalance: opening,
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.currentUser = null;
    AuthService.sessionSchoolId = null;
    FinanceService.instance.resetForTests();
    PayrollService.instance.applyPersistedData(profiles: const [], runs: const []);
    FinanceService.instance.applyPersistedData(
      invoices: [
        invoice(id: 'INV-MAYU', studentName: 'Mayu Child', schoolId: mayu),
        invoice(id: 'INV-MAL', studentName: 'MAL838 Child', schoolId: mal838),
        invoice(id: 'INV-DEMO', studentName: 'Demo Child'),
      ],
      expenses: [
        expense(id: 'EXP-MAYU', category: 'Mayu chalk', schoolId: mayu),
        expense(id: 'EXP-MAL', category: 'MAL838 chalk', schoolId: mal838),
        expense(id: 'EXP-DEMO', category: 'Demo leftover'),
      ],
      payables: [
        payable(id: 'APB-MAYU', supplier: 'Mayu Books', schoolId: mayu),
        payable(id: 'APB-MAL', supplier: 'MAL838 Books', schoolId: mal838),
      ],
      cashboxes: [
        cashbox(id: 'BOX-MAYU', name: 'Mayu till', schoolId: mayu),
        cashbox(id: 'BOX-MAL', name: 'MAL838 till', schoolId: mal838),
        cashbox(id: 'BOX-DEMO', name: 'Demo till'),
      ],
      payments: [
        FinancePayment(
          id: 'PAY-MAYU',
          schoolId: mayu,
          invoiceId: 'INV-MAYU',
          studentId: 'STU-INV-MAYU',
          studentName: 'Mayu Child',
          amount: 4000,
          method: FinancePaymentMethod.cash,
          paidAt: DateTime.utc(2026, 12, 2),
          recordedBy: 'mayu cashier',
          receiptNo: 'REC-MAYU',
        ),
        FinancePayment(
          id: 'PAY-MAL',
          schoolId: mal838,
          invoiceId: 'INV-MAL',
          studentId: 'STU-INV-MAL',
          studentName: 'MAL838 Child',
          amount: 1500,
          method: FinancePaymentMethod.cash,
          paidAt: DateTime.utc(2026, 12, 2),
          recordedBy: 'mal cashier',
          receiptNo: 'REC-MAL',
        ),
      ],
    );
    StudentRegistryService.instance.applyPersistedStudents([
      AdminStudentRecord(
        studentId: 'STU-MAYU-1',
        fullName: 'Mayu Child',
        grade: '1',
        className: '1A',
        schoolId: mayu,
        dateOfBirth: DateTime(2018, 1, 1),
      ),
      AdminStudentRecord(
        studentId: 'STU-MAL-1',
        fullName: 'MAL838 Child',
        grade: '1',
        className: '1A',
        schoolId: mal838,
        dateOfBirth: DateTime(2018, 2, 2),
      ),
    ], replace: true);
    SchoolDataService.instance.applyPersistedFees([
      FeeRecord(
        id: 'fee-mayu-live',
        studentName: 'Mayu Child',
        studentId: 'STU-MAYU-1',
        title: 'Mayu term fee',
        amount: 9000,
        dueDate: DateTime.utc(2026, 12, 30),
        term: 'Term 1',
      ),
      FeeRecord(
        id: 'fee-mal-live',
        studentName: 'MAL838 Child',
        studentId: 'STU-MAL-1',
        title: 'MAL838 term fee',
        amount: 7000,
        dueDate: DateTime.utc(2026, 12, 30),
        term: 'Term 1',
      ),
    ]);
    PayrollService.instance.applyPersistedData(
      profiles: [
        PayrollProfile(
          id: 'teacher:TCH-MAYU',
          schoolId: mayu,
          kind: PayrollPersonKind.teacher,
          personId: 'TCH-MAYU',
          basicSalary: 18000,
          updatedAt: DateTime.utc(2026, 12, 1),
        ),
        PayrollProfile(
          id: 'teacher:TCH-MAL',
          schoolId: mal838,
          kind: PayrollPersonKind.teacher,
          personId: 'TCH-MAL',
          basicSalary: 9000,
          updatedAt: DateTime.utc(2026, 12, 1),
        ),
      ],
      runs: [
        PayrollRun(
          id: 'PAYRUN-MAYU',
          schoolId: mayu,
          periodYm: '2026-12',
          createdAt: DateTime.utc(2026, 12, 1),
          createdBy: 'hr.mayu',
          slips: const [],
        ),
        PayrollRun(
          id: 'PAYRUN-MAL',
          schoolId: mal838,
          periodYm: '2026-12',
          createdAt: DateTime.utc(2026, 12, 1),
          createdBy: 'hr.mal',
          slips: const [],
        ),
      ],
    );
  });

  tearDown(() {
    AuthService.currentUser = null;
    AuthService.sessionSchoolId = null;
    FinanceService.instance.resetForTests();
  });

  test('MAL838 finance desk hides Mayu, demo leftovers, and their totals', () {
    signIn(mal838);

    expect(
      FinanceService.instance.invoicesForSchool().map((r) => r.id),
      ['INV-MAL'],
    );
    expect(
      FinanceService.instance.expensesForSchool().map((r) => r.id),
      ['EXP-MAL'],
    );
    expect(
      FinanceService.instance.payablesForSchool().map((r) => r.id),
      ['APB-MAL'],
    );
    expect(
      FinanceService.instance.cashboxesForSchool().map((r) => r.id),
      ['BOX-MAL'],
    );
    expect(
      FinanceService.instance.paymentsForSchool().map((r) => r.id),
      ['PAY-MAL'],
    );

    final totals = FinanceService.instance.controlTotals();
    expect(totals.billed, 10000);
    expect(totals.collected, 1500);
    expect(totals.cashOnHand, 8000);
    expect(totals.outstanding, 10000);
  });

  test('Mayu finance desk hides MAL838 invoices and cash', () {
    signIn(mayu);

    expect(
      FinanceService.instance.invoicesForSchool().map((r) => r.id),
      ['INV-MAYU'],
    );
    expect(
      FinanceService.instance.cashboxesForSchool().map((r) => r.id),
      ['BOX-MAYU'],
    );
    expect(FinanceService.instance.controlTotals().collected, 4000);
    expect(FinanceService.instance.expectedCash('BOX-MAL'), 0);
  });

  test('staff cannot approve or pay another school finance row', () {
    signIn(mal838);

    expect(
      () => FinanceService.instance.approveExpense('EXP-MAYU'),
      throwsA(isA<StateError>()),
    );
    expect(
      () => FinanceService.instance.rejectExpense('EXP-MAYU'),
      throwsA(isA<StateError>()),
    );
    expect(
      () => FinanceService.instance.approvePayable('APB-MAYU'),
      throwsA(isA<StateError>()),
    );
    expect(
      () => FinanceService.instance.recordPayment(
        invoiceId: 'INV-MAYU',
        amount: 100,
        method: FinancePaymentMethod.cash,
      ),
      throwsA(isA<StateError>()),
    );
    expect(
      () => FinanceService.instance.transferBetweenCashboxes(
        fromCashboxId: 'BOX-MAYU',
        toCashboxId: 'BOX-MAL',
        amount: 100,
      ),
      throwsA(isA<StateError>()),
    );

    expect(
      FinanceService.instance.expenses.firstWhere((e) => e.id == 'EXP-MAYU').status,
      FinanceExpenseStatus.requested,
    );
    expect(
      FinanceService.instance.payables.firstWhere((p) => p.id == 'APB-MAYU').approved,
      isFalse,
    );
    expect(
      FinanceService.instance.invoices.firstWhere((i) => i.id == 'INV-MAYU').paidAmount,
      0,
    );
  });

  test('invoice maps normalize school id so mixed case cannot leak', () {
    final row = FinanceInvoice.fromMap({
      'id': 'INV-CASE',
      'schoolId': 'mayu-intl',
      'studentId': 'stu-case',
      'studentName': 'Case Child',
      'grade': '1',
      'className': '1A',
      'title': 'Case tuition',
      'academicYear': '2025/2026',
      'amount': 10,
      'dueDate': '2026-12-20T00:00:00.000Z',
    });
    expect(row.schoolId, mayu);

    signIn('mayu-intl');
    FinanceService.instance.applyPersistedData(invoices: [row]);
    expect(
      FinanceService.instance.invoicesForSchool().map((r) => r.id),
      ['INV-CASE'],
    );
  });

  test('parent fee lists and pay stay inside the signed-in school', () {
    signIn(mal838);

    final fees = SchoolDataService.instance.getAllFees();
    expect(fees.map((f) => f.id), contains('fee-mal-live'));
    expect(fees.map((f) => f.id), isNot(contains('fee-mayu-live')));
    expect(fees.map((f) => f.id), isNot(contains('fee-1')));

    expect(
      SchoolDataService.instance.feesForCloudPush().map((f) => f.id),
      contains('fee-mal-live'),
    );
    expect(
      SchoolDataService.instance.feesForCloudPush().map((f) => f.id),
      isNot(contains('fee-mayu-live')),
    );

    expect(SchoolDataService.instance.payFee('fee-mayu-live', 'Cash'), isFalse);
    expect(SchoolDataService.instance.payFee('fee-mal-live', 'Cash'), isTrue);
  });

  test('payroll runs and profiles stay on the signed-in school', () {
    signIn(mal838);

    expect(
      PayrollService.instance.runsForSchool().map((r) => r.id),
      ['PAYRUN-MAL'],
    );
    expect(
      PayrollService.instance.profileMaps(activeSchoolOnly: true).map((r) => r['schoolId']),
      [mal838],
    );
    expect(
      PayrollService.instance.profileFor(
        const PayrollPerson(
          kind: PayrollPersonKind.teacher,
          personId: 'TCH-MAL',
          schoolId: mal838,
          fullName: 'MAL Teacher',
          jobTitle: 'Teacher',
        ),
      )?.basicSalary,
      9000,
    );
  });
}
