import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/models/inventory_models.dart';
import 'package:mayabela/models/procurement_models.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/inventory_service.dart';
import 'package:mayabela/services/procurement_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const mayu = 'MAYU-INTL';
  const mal838 = 'MAL838';

  PurchaseRequest purchase({
    required String id,
    required String reason,
    String? schoolId,
  }) {
    return PurchaseRequest(
      id: id,
      lines: const [
        PurchaseRequestLine(name: 'Chalk', quantity: 10, unit: 'box'),
      ],
      reason: reason,
      requestedBy: 'proc.officer',
      requestedByName: 'Procurement',
      createdAt: DateTime.utc(2026, 12, 1),
      schoolId: schoolId,
    );
  }

  IssueRequest issue({
    required String id,
    required String purpose,
    String? schoolId,
  }) {
    return IssueRequest(
      id: id,
      itemId: 'INV-1',
      itemName: 'Chalk',
      quantity: 2,
      purpose: purpose,
      requestedBy: 'store.keeper',
      requestedByName: 'Store',
      createdAt: DateTime.utc(2026, 12, 1),
      schoolId: schoolId,
    );
  }

  void signIn(String schoolId) {
    AuthService.currentUser = RegisteredUser(
      username: 'admin.${schoolId.toLowerCase()}',
      password: 'x',
      roleKey: AuthService.roleAdmin,
      schoolId: schoolId,
      fullName: '$schoolId Admin',
      staffRoles: const [StaffRoles.procurement],
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ProcurementService.instance.applyPersistedData(
      purchases: [
        purchase(id: 'pr-mayu', reason: 'Mayu restock', schoolId: mayu),
        purchase(id: 'pr-mal', reason: 'MAL838 restock', schoolId: mal838),
        purchase(id: 'pr-untagged', reason: 'Demo leftover'),
      ],
      issues: [
        issue(id: 'ir-mayu', purpose: 'Mayu class', schoolId: mayu),
        issue(id: 'ir-mal', purpose: 'MAL838 class', schoolId: mal838),
        issue(id: 'ir-untagged', purpose: 'Demo leftover'),
      ],
    );
    InventoryService.instance.applyPersistedData(
      items: [
        InventoryItem(
          id: 'INV-MAYU',
          name: 'Mayu Projector',
          category: InventoryItemCategory.electronics,
          description: 'Mayu only',
          quantityAvailable: 1,
          unit: 'piece',
          minimumStockLevel: 1,
          storageLocation: 'Mayu store',
          purchasePrice: 100,
          supplier: 'Mayu vendor',
          dateAdded: DateTime.utc(2026, 12, 1),
          schoolId: mayu,
        ),
        InventoryItem(
          id: 'INV-MAL',
          name: 'MAL838 Printer',
          category: InventoryItemCategory.electronics,
          description: 'MAL838 only',
          quantityAvailable: 1,
          unit: 'piece',
          minimumStockLevel: 1,
          storageLocation: 'MAL store',
          purchasePrice: 80,
          supplier: 'MAL vendor',
          dateAdded: DateTime.utc(2026, 12, 1),
          schoolId: mal838,
        ),
      ],
      transactions: const [],
      studentIssued: const [],
      classroom: const [],
      assets: const [],
      suppliers: const [],
      maintenance: const [],
    );
  });

  tearDown(() {
    AuthService.currentUser = null;
  });

  test('MAL838 procurement desk hides Mayu and untagged requests', () {
    signIn(mal838);

    final purchases = ProcurementService.instance.purchasesForSchool();
    expect(purchases.map((r) => r.id), ['pr-mal']);
    expect(purchases.map((r) => r.reason), isNot(contains('Mayu restock')));
    expect(purchases.map((r) => r.reason), isNot(contains('Demo leftover')));

    final issues = ProcurementService.instance.issuesForSchool();
    expect(issues.map((r) => r.id), ['ir-mal']);
    expect(issues.map((r) => r.purpose), isNot(contains('Mayu class')));

    expect(ProcurementService.instance.pendingPurchaseCount, 1);
    expect(ProcurementService.instance.pendingIssueCount, 1);
    expect(
      InventoryService.instance.itemsForActiveSchool().map((i) => i.id),
      ['INV-MAL'],
    );
  });

  test('Mayu procurement desk hides MAL838 requests', () {
    signIn(mayu);

    expect(
      ProcurementService.instance.purchasesForSchool().map((r) => r.id),
      ['pr-mayu'],
    );
    expect(
      ProcurementService.instance.issuesForSchool().map((r) => r.id),
      ['ir-mayu'],
    );
    expect(
      InventoryService.instance.itemsForActiveSchool().map((i) => i.id),
      ['INV-MAYU'],
    );
  });

  test('staff cannot approve another school purchase from a shared device',
      () async {
    signIn(mal838);
    expect(
      await ProcurementService.instance.approvePurchaseRequest('pr-mayu'),
      'not_found',
    );
    expect(
      await ProcurementService.instance.approveIssueRequest('ir-mayu'),
      'not_found',
    );

    final mayuPurchase = ProcurementService.instance
        .purchasesSnapshot()
        .firstWhere((r) => r.id == 'pr-mayu');
    expect(mayuPurchase.status, ApprovalStatus.pending);
  });

  test('cloud pull for MAL838 keeps Mayu rows on the shared local store', () {
    signIn(mal838);
    ProcurementService.instance.mergeCloudForActiveSchool(
      purchases: [
        purchase(
          id: 'pr-mal-cloud',
          reason: 'MAL838 cloud restock',
          schoolId: mal838,
        ),
      ],
      issues: [
        issue(
          id: 'ir-mal-cloud',
          purpose: 'MAL838 cloud issue',
          schoolId: mal838,
        ),
      ],
    );

    expect(
      ProcurementService.instance.purchasesForSchool().map((r) => r.id),
      ['pr-mal-cloud'],
    );
    expect(
      ProcurementService.instance.purchasesSnapshot().map((r) => r.id),
      containsAll(['pr-mayu', 'pr-mal-cloud']),
    );
    expect(
      ProcurementService.instance.purchasesSnapshot().map((r) => r.id),
      isNot(contains('pr-mal')),
    );
  });

  test('purchase maps normalize school id so mixed case cannot leak', () {
    final row = PurchaseRequest.fromMap({
      'id': 'pr-case',
      'lines': const [],
      'reason': 'Case fold',
      'requestedBy': 'proc',
      'requestedByName': 'Proc',
      'createdAt': '2026-12-01T00:00:00.000Z',
      'schoolId': 'mayu-intl',
    });
    expect(row.schoolId, mayu);

    signIn('mayu-intl');
    ProcurementService.instance.applyPersistedData(
      purchases: [row],
      issues: const [],
    );
    expect(
      ProcurementService.instance.purchasesForSchool().map((r) => r.id),
      ['pr-case'],
    );
  });
}
