import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/demo_content.dart';

/// School-owned rows. An empty school id is demo-only and never a live campus.
bool schoolRecordMatchesViewer(
  String? recordSchoolId, {
  String? viewerSchoolId,
}) {
  final viewer = (viewerSchoolId ?? AuthService.activeSchoolId ?? '')
      .trim()
      .toUpperCase();
  final record = recordSchoolId?.trim().toUpperCase() ?? '';
  if (viewer.isEmpty) {
    // No school context: only untagged demo/test rows. Never a stamped campus.
    return record.isEmpty;
  }
  if (record.isEmpty) {
    return !DemoContent.isRealSchool(viewer);
  }
  return record == viewer;
}
