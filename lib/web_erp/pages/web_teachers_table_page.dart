import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/rbac/module_access.dart';
import 'package:mayabela/services/roster_bulk_delete_service.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/services/staff_registry_notifier.dart';
import 'package:mayabela/services/teacher_photo_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';
import 'package:mayabela/theme/classroom_palette.dart';
import 'package:mayabela/web_erp/theme/web_erp_theme.dart';
import 'package:mayabela/web_erp/utils/paginated_directory.dart';
import 'package:mayabela/web_erp/utils/web_viewport.dart';
import 'package:mayabela/web_erp/widgets/web_admin_profile_dialog.dart';
import 'package:mayabela/web_erp/widgets/web_erp_hscroll.dart';
import 'package:mayabela/web_erp/widgets/web_roster_assignment_menu.dart';
import 'package:mayabela/widgets/admin_edit_dialog.dart';
import 'package:mayabela/widgets/admin_form_ui.dart';
import 'package:mayabela/widgets/enrolment_excel_import_action.dart';
import 'package:mayabela/widgets/maya_floating_chat.dart';
import 'package:mayabela/widgets/profile_photo_align_dialog.dart';
import 'package:mayabela/widgets/staff_registry_avatar.dart';
import 'package:mayabela/widgets/staff_roles_dialog.dart';
import 'package:mayabela/services/enrolment_excel_import.dart';

/// Unified directory for administration staff or classroom teachers.
enum WebTeachersDirectoryMode { administrationStaff, classroomTeachers }

/// Lists registered staff or classroom teachers; add button matches the mode.
class WebTeachersTablePage extends StatefulWidget {
  const WebTeachersTablePage({
    super.key,
    this.onNavigate,
    this.directoryMode = WebTeachersDirectoryMode.administrationStaff,
    this.embedded = false,
  });

  final ValueChanged<String>? onNavigate;
  final WebTeachersDirectoryMode directoryMode;

  /// When true (HR Teachers tab), drop the large title so the list fills the page.
  final bool embedded;

  /// Identity + assignment dropdown + status + actions stay readable on a laptop.
  static const double directoryMinTableWidth = 960;

  @override
  State<WebTeachersTablePage> createState() => _WebTeachersTablePageState();
}

class _WebTeachersTablePageState extends State<WebTeachersTablePage> {
  final _search = TextEditingController();
  final _selected = <String>{};
  String _query = '';
  String? _campusFilter;
  int _page = 0;
  bool _busy = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _runSearch() {
    setState(() {
      _query = _search.text.trim();
      _page = 0;
    });
  }

  bool get _isStaffDir =>
      widget.directoryMode == WebTeachersDirectoryMode.administrationStaff;

  String get _addRoute => _isStaffDir ? 'add_staff' : 'add_teacher';
  String get _title =>
      _isStaffDir ? 'Administration Staff Directory' : 'Classroom Teachers';
  String get _addLabel =>
      _isStaffDir ? 'Add Administration Staff' : 'Add Teacher';
  String get _subtitle => _isStaffDir
      ? 'Staff with an assigned role. They sign in as Administration Staff and only see that role’s modules.'
      : 'Classroom teachers (no admin role). They sign in as Teacher. Section Director assigns classes later.';

  EnrolmentImportScope get _importScope =>
      _isStaffDir ? EnrolmentImportScope.staff : EnrolmentImportScope.teachers;

  void _openAdd() {
    final go = widget.onNavigate;
    if (go != null && ModuleAccess.canManage(_addRoute)) {
      go(_addRoute);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _isStaffDir
              ? 'You do not have permission to add staff.'
              : 'You do not have permission to add teachers.',
        ),
      ),
    );
  }

  Future<void> _openImport() {
    return EnrolmentExcelImportAction.run(context, scope: _importScope);
  }

  Future<void> _attachPhoto(AdminTeacherRecord teacher) async {
    if (!ModuleAccess.canHireStaff) return;
    final s = AppLocale.instance.strings;
    final bytes = await pickAlignedPhotoOrSnack(
      context,
      pick: TeacherPhotoService.instance.pickBytes,
      errorOf: () => TeacherPhotoService.instance.lastError,
    );
    if (bytes == null || !mounted) return;
    final path = await TeacherPhotoService.instance.saveBytesForTeacher(
      teacher.teacherId,
      bytes,
    );
    if (path == null) return;
    TeacherPhotoService.instance.rememberPath(teacher.teacherId, path);
    TeacherPhotoService.instance.rememberBytes(teacher.teacherId, bytes);
    TeacherRegistryService.instance.updatePhoto(teacher.teacherId, path);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_isStaffDir ? s.staffUpdated : s.teacherUpdated),
        backgroundColor: Colors.green,
      ),
    );
  }

  void _openProfile(AdminTeacherRecord teacher) {
    showWebTeacherProfileDialog(
      context,
      teacherId: teacher.teacherId,
      administrationStaff: _isStaffDir,
      onUpdated: () => setState(() {}),
    );
  }

  bool get _canBulkDelete => ModuleAccess.canHireStaff;

  void _toggleTeacher(String teacherId, bool selected) {
    setState(() {
      if (selected) {
        _selected.add(teacherId);
      } else {
        _selected.remove(teacherId);
      }
    });
  }

  Future<void> _bulkDeleteTeachers(List<AdminTeacherRecord> listed) async {
    if (!_canBulkDelete || _busy) return;
    final ids = listed
        .map((t) => t.teacherId)
        .where(_selected.contains)
        .toList();
    if (ids.isEmpty) return;
    final s = AppLocale.instance.strings;
    final confirmed = await showAdminConfirmDialog(
      context: context,
      title: s.deactivateTeacher,
      message: s.confirmBulkDeleteTeachers(ids.length),
      accent: _isStaffDir
          ? AdminFormTheme.staff.primary
          : AdminFormTheme.teacher.primary,
      icon: Icons.person_off_outlined,
      confirmLabel: s.deactivateTeacher,
      destructive: true,
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    final count = await RosterBulkDeleteService.instance.deleteTeachers(ids);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _selected.removeAll(ids);
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(s.bulkTeachersRemoved(count))));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: StaffRegistryNotifier.instance,
      builder: (context, _) => _buildDirectory(context),
    );
  }

  Widget _buildDirectory(BuildContext context) {
    final schoolId = AuthService.activeSchoolId;
    final campuses = SchoolRegistryService.instance.campusesForSchool(schoolId);
    final multiCampus = campuses.length > 1;
    var teachers = TeacherRegistryService.instance.visibleTeachers(
      schoolId: schoolId,
      includeInactive: true,
    );

    teachers = teachers.where((t) {
      final isStaff = isAdministrationStaffRecord(t);
      return _isStaffDir ? isStaff : !isStaff;
    }).toList();

    if (_query.isNotEmpty) {
      teachers = teachers
          .where(
            (t) => PaginatedDirectory.matchesText(_query, [
              t.fullName,
              t.employeeId ?? t.teacherId,
              t.teacherId,
              t.phone,
              t.loginUsername,
            ]),
          )
          .toList();
    }
    if (_campusFilter != null) {
      teachers = teachers.where((t) => t.campus == _campusFilter).toList();
    }

    final pageCount = PaginatedDirectory.pageCount(teachers.length);
    final slice = PaginatedDirectory.pageOf(teachers, _page);
    final canAdd = ModuleAccess.canHireStaff;
    final s = AppLocale.instance.strings;
    final size = MediaQuery.sizeOf(context);
    final phone = size.shortestSide < 600;
    final narrow = WebViewport.isNarrow(context) || phone;

    final toolbar = _toolbar(
      context: context,
      teachers: teachers,
      campuses: campuses,
      multiCampus: multiCampus,
      narrow: narrow,
      canAdd: canAdd,
    );
    final pager = _pager(teachers.length, pageCount, narrow: narrow);

    return SingleChildScrollView(
      key: ValueKey(_isStaffDir ? 'staff-page-scroll' : 'teachers-page-scroll'),
      physics: const AlwaysScrollableScrollPhysics(
        parent: ClampingScrollPhysics(),
      ),
      padding: EdgeInsets.fromLTRB(
        widget.embedded ? 8 : (narrow ? 12 : 16),
        widget.embedded ? 8 : 12,
        widget.embedded ? 8 : (narrow ? 12 : 16),
        20,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          toolbar,
          const SizedBox(height: 12),
          if (teachers.isEmpty)
            _emptyState(canAdd)
          else if (narrow)
            Container(
              clipBehavior: Clip.hardEdge,
              decoration: WebErpTheme.cardDecoration(context),
              child: Material(
                color: Colors.transparent,
                child: Column(
                  children: [
                    for (var i = 0; i < slice.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      _staffTile(
                        slice[i],
                        multiCampus: multiCampus,
                        strings: s,
                      ),
                    ],
                  ],
                ),
              ),
            )
          else
            Container(
              width: double.infinity,
              clipBehavior: Clip.hardEdge,
              decoration: WebErpTheme.cardDecoration(context),
              child: _wideTeacherTable(
                context: context,
                slice: slice,
                multiCampus: multiCampus,
                strings: s,
              ),
            ),
          pager,
        ],
      ),
    );
  }

  Widget _toolbar({
    required BuildContext context,
    required List<AdminTeacherRecord> teachers,
    required List<String> campuses,
    required bool multiCampus,
    required bool narrow,
    required bool canAdd,
  }) {
    final selectedCount = teachers
        .where((t) => _selected.contains(t.teacherId))
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.embedded) ...[
          if (narrow) ...[
            Text(_title, style: WebErpTheme.sectionTitle(context)),
            if (canAdd) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _openAdd,
                  icon: const Icon(Icons.person_add_alt_1_outlined),
                  label: Text(_addLabel),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _openImport,
                  icon: const Icon(Icons.upload_file_outlined),
                  label: const Text('Import Excel'),
                ),
              ),
            ],
          ] else
            Row(
              children: [
                Expanded(
                  child: Text(_title, style: WebErpTheme.sectionTitle(context)),
                ),
                if (canAdd) ...[
                  OutlinedButton.icon(
                    onPressed: _openImport,
                    icon: const Icon(Icons.upload_file_outlined),
                    label: const Text('Import Excel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: _openAdd,
                    icon: const Icon(Icons.person_add_alt_1_outlined),
                    label: Text(_addLabel),
                  ),
                ],
              ],
            ),
          const SizedBox(height: 6),
          Text(
            _subtitle,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (widget.embedded)
              Text(_title, style: WebErpTheme.sectionTitle(context)),
            SizedBox(
              width: narrow ? double.infinity : 320,
              child: TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _runSearch(),
                decoration: InputDecoration(
                  hintText: 'Search name, ID, or phone…',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  isDense: true,
                  filled: true,
                  fillColor: ClassroomPalette.stream,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: ClassroomPalette.line),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: ClassroomPalette.line),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                ),
              ),
            ),
            FilledButton.icon(
              onPressed: _runSearch,
              icon: const Icon(Icons.search),
              label: const Text('Search'),
            ),
            if (_query.isNotEmpty)
              TextButton(
                onPressed: () {
                  _search.clear();
                  _runSearch();
                },
                child: const Text('Clear'),
              ),
            if (multiCampus)
              DropdownButton<String?>(
                value: _campusFilter,
                hint: const Text('Campus'),
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('All campuses'),
                  ),
                  for (final c in campuses)
                    DropdownMenuItem(value: c, child: Text(c)),
                ],
                onChanged: (v) => setState(() {
                  _campusFilter = v;
                  _page = 0;
                }),
              ),
            if (widget.embedded && canAdd) ...[
              OutlinedButton.icon(
                onPressed: _openImport,
                icon: const Icon(Icons.upload_file_outlined),
                label: const Text('Import Excel'),
              ),
              FilledButton.icon(
                onPressed: _openAdd,
                icon: const Icon(Icons.person_add_alt_1_outlined),
                label: Text(_addLabel),
              ),
            ],
            if (_canBulkDelete && teachers.isNotEmpty)
              OutlinedButton.icon(
                key: const Key('select-all-teachers'),
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _selected.addAll(teachers.map((t) => t.teacherId));
                      }),
                icon: const Icon(Icons.select_all),
                label: Text(AppLocale.instance.strings.selectAllListed),
              ),
            if (_canBulkDelete && selectedCount > 0)
              TextButton(
                onPressed: _busy ? null : () => setState(_selected.clear),
                child: Text(AppLocale.instance.strings.clearSelection),
              ),
            if (_canBulkDelete)
              FilledButton.icon(
                key: const Key('bulk-delete-teachers'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.red.shade700,
                ),
                onPressed: _busy || selectedCount == 0
                    ? null
                    : () => _bulkDeleteTeachers(teachers),
                icon: const Icon(Icons.delete_outline),
                label: Text(
                  AppLocale.instance.strings.deleteSelectedTeachers(
                    selectedCount,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _pager(int count, int pageCount, {required bool narrow}) {
    return Padding(
      key: const ValueKey('teachers-pagination'),
      padding: EdgeInsets.only(
        top: 8,
        right: narrow ? 8 : MayaFloatingChat.pageEndClearance,
        bottom: 8,
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Text(count == 0 ? '0 registered' : '$count registered · 10 per page'),
          if (count > 0)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  onPressed: _page > 0 ? () => setState(() => _page--) : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Text('Page ${_page + 1} of ${pageCount == 0 ? 1 : pageCount}'),
                IconButton(
                  onPressed: _page + 1 < pageCount
                      ? () => setState(() => _page++)
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _emptyState(bool canAdd) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.badge_outlined, size: 48, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(
            _query.isNotEmpty
                ? 'No ${_isStaffDir ? 'staff' : 'teachers'} match this search.'
                : (_isStaffDir
                      ? 'No administration staff registered yet.'
                      : 'No classroom teachers registered yet.'),
          ),
          if (canAdd) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _openAdd,
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: Text(_addLabel),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _openImport,
              icon: const Icon(Icons.upload_file_outlined),
              label: const Text('Import Excel'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _staffTile(
    AdminTeacherRecord teacher, {
    required bool multiCampus,
    required AppStrings strings,
  }) {
    return ListTile(
      selected: _selected.contains(teacher.teacherId),
      selectedTileColor: ClassroomPalette.teal.withValues(alpha: 0.06),
      contentPadding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
      leading: _canBulkDelete
          ? Checkbox(
              key: Key('select-teacher-${teacher.teacherId}'),
              value: _selected.contains(teacher.teacherId),
              onChanged: _busy
                  ? null
                  : (v) => _toggleTeacher(teacher.teacherId, v == true),
            )
          : StaffRegistryAvatar(
              key: ValueKey(
                'tch-tile-${teacher.teacherId}-${teacher.photoPath ?? ''}',
              ),
              staffId: teacher.teacherId,
              name: teacher.fullName,
              photoPath: teacher.photoPath,
              radius: 18,
              fallbackColor: _isStaffDir
                  ? AdminFormTheme.staff.secondary
                  : AdminFormTheme.teacher.secondary,
            ),
      title: Text(
        teacher.fullName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          color: ClassroomPalette.ink,
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              teacher.employeeId ?? teacher.teacherId,
              teacher.phone ?? teacher.loginUsername ?? '',
              if (multiCampus) teacher.campus,
            ].where((part) => part.trim().isNotEmpty).join('  ·  '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: ClassroomPalette.muted,
            ),
          ),
          const SizedBox(height: 6),
          WebRosterAssignmentMenu(
            teacher: teacher,
            staffMode: _isStaffDir,
            onChanged: () {
              if (mounted) setState(() {});
            },
          ),
        ],
      ),
      isThreeLine: true,
      onTap: () => _openProfile(teacher),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _statusChip(teacher.isActive),
          _rowActions(teacher, strings),
        ],
      ),
    );
  }

  Widget _wideTeacherTable({
    required BuildContext context,
    required List<AdminTeacherRecord> slice,
    required bool multiCampus,
    required AppStrings strings,
  }) {
    const headingStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.2,
      color: ClassroomPalette.muted,
    );
    return WebErpHScroll(
      minChildWidth: WebTeachersTablePage.directoryMinTableWidth,
      child: DataTable(
        showCheckboxColumn: _canBulkDelete,
        onSelectAll: !_canBulkDelete || _busy
            ? null
            : (checked) {
                setState(() {
                  if (checked == true) {
                    _selected.addAll(slice.map((t) => t.teacherId));
                  } else {
                    for (final t in slice) {
                      _selected.remove(t.teacherId);
                    }
                  }
                });
              },
        headingRowHeight: 44,
        dataRowMinHeight: 64,
        dataRowMaxHeight: 72,
        horizontalMargin: 16,
        columnSpacing: 16,
        headingRowColor: const WidgetStatePropertyAll(ClassroomPalette.stream),
        headingTextStyle: headingStyle,
        dividerThickness: 0.6,
        columns: [
          const DataColumn(label: Text('Person')),
          if (multiCampus) const DataColumn(label: Text('Campus')),
          DataColumn(label: Text(_isStaffDir ? 'Role' : 'Assignment')),
          const DataColumn(label: Text('Status')),
          const DataColumn(label: Text('')),
        ],
        rows: [
          for (final t in slice)
            DataRow(
              key: ValueKey('teacher-row-${t.teacherId}'),
              selected: _selected.contains(t.teacherId),
              color: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return ClassroomPalette.teal.withValues(alpha: 0.06);
                }
                if (states.contains(WidgetState.hovered)) {
                  return ClassroomPalette.stream;
                }
                return null;
              }),
              onSelectChanged: !_canBulkDelete || _busy
                  ? null
                  : (v) => _toggleTeacher(t.teacherId, v == true),
              cells: [
                DataCell(_personCell(t), onTap: () => _openProfile(t)),
                if (multiCampus)
                  DataCell(
                    Text(
                      t.campus,
                      style: const TextStyle(
                        color: ClassroomPalette.muted,
                        fontSize: 13,
                      ),
                    ),
                  ),
                DataCell(
                  WebRosterAssignmentMenu(
                    teacher: t,
                    staffMode: _isStaffDir,
                    onChanged: () {
                      if (mounted) setState(() {});
                    },
                  ),
                ),
                DataCell(_statusChip(t.isActive)),
                DataCell(_rowActions(t, strings)),
              ],
            ),
        ],
      ),
    );
  }

  Widget _personCell(
    AdminTeacherRecord teacher, {
    bool compact = false,
    String? campus,
  }) {
    final id = teacher.employeeId ?? teacher.teacherId;
    final phone = teacher.phone ?? teacher.loginUsername ?? '';
    return Row(
      children: [
        StaffRegistryAvatar(
          key: ValueKey(
            'tch-photo-${teacher.teacherId}-${teacher.photoPath ?? ''}',
          ),
          staffId: teacher.teacherId,
          name: teacher.fullName,
          photoPath: teacher.photoPath,
          radius: compact ? 18 : 22,
          fallbackColor: _isStaffDir
              ? AdminFormTheme.staff.secondary
              : AdminFormTheme.teacher.secondary,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                teacher.fullName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14.5,
                  color: ClassroomPalette.ink,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                [
                  id,
                  if (phone.isNotEmpty) phone,
                  if (campus != null && campus.trim().isNotEmpty) campus,
                ].join('  ·  '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: ClassroomPalette.muted,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _statusChip(bool active) {
    final color = active ? ClassroomPalette.green : ClassroomPalette.muted;
    return Container(
      key: const ValueKey('teacher-status-chip'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        active ? 'Active' : 'Inactive',
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _rowActions(AdminTeacherRecord teacher, AppStrings strings) {
    return PopupMenuButton<String>(
      tooltip: strings.viewProfile,
      padding: EdgeInsets.zero,
      onSelected: (value) async {
        switch (value) {
          case 'view':
            _openProfile(teacher);
          case 'photo':
            await _attachPhoto(teacher);
          case 'roles':
            await showStaffRolesDialog(
              context: context,
              teacher: teacher,
              onSaved: () {
                if (mounted) setState(() {});
              },
            );
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(value: 'view', child: Text(strings.viewProfile)),
        if (ModuleAccess.canHireStaff)
          PopupMenuItem(
            value: 'photo',
            child: Text(strings.changeProfilePhoto),
          ),
        if (AuthService.canAssignStaffRoles)
          PopupMenuItem(value: 'roles', child: Text(strings.staffRolesTitle)),
      ],
      icon: const Icon(Icons.more_horiz, color: ClassroomPalette.muted),
    );
  }
}
