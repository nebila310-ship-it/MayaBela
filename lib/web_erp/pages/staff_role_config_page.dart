import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/rbac/module_right.dart';
import 'package:mayabela/services/rbac/role_module_catalog.dart';
import 'package:mayabela/services/rbac/school_role_catalog_service.dart';
import 'package:mayabela/services/rbac/staff_dashboard_modules.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/web_erp/utils/web_viewport.dart';
import 'package:mayabela/widgets/staff_roles_dialog.dart';

/// Role-permissions screen: grant none / read / edit on every ERP module and
/// sub-module per staff role. The school owner can let Full Access and
/// General Manager (Managing Director) edit other roles. Full Access itself
/// stays owner-only.
class StaffRoleConfigPage extends StatefulWidget {
  const StaffRoleConfigPage({super.key});

  @override
  State<StaffRoleConfigPage> createState() => _StaffRoleConfigPageState();
}

class _StaffRoleConfigPageState extends State<StaffRoleConfigPage> {
  bool _loading = true;
  String? _selectedKey;
  Map<String, ModuleRight> _draftRights = {};
  Set<String> _delegates = {};
  final _customLabel = TextEditingController();
  final _filter = TextEditingController();
  final _roleFilter = TextEditingController();

  AppStrings get s => AppLocale.instance.strings;

  @override
  void initState() {
    super.initState();
    _filter.addListener(() => setState(() {}));
    _roleFilter.addListener(() => setState(() {}));
    _bootstrap();
  }

  @override
  void dispose() {
    _customLabel.dispose();
    _filter.dispose();
    _roleFilter.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    await SchoolRoleCatalogService.instance.ensureLoaded();
    if (!mounted) return;
    final roles = SchoolRoleCatalogService.instance.rolesForAssign();
    final first = roles.firstWhere(
      (r) => !r.ownerOnly,
      orElse: () => roles.first,
    );
    setState(() {
      _loading = false;
      _delegates = SchoolRoleCatalogService.instance
          .rolePermissionDelegates()
          .toSet();
      _loadDraft(first);
    });
  }

  bool get _isSchoolOwner =>
      AuthService.currentUser?.roleKey == AuthService.roleAdmin;

  List<StaffRole> get _roles =>
      SchoolRoleCatalogService.instance.rolesForAssign();

  List<StaffRole> get _visibleRoles {
    final q = _roleFilter.text.trim().toLowerCase();
    if (q.isEmpty) return _roles;
    return [
      for (final role in _roles)
        if (role.key.contains(q) ||
            role.labelEn.toLowerCase().contains(q) ||
            role.labelAm.toLowerCase().contains(q) ||
            role.labelOm.toLowerCase().contains(q))
          role,
    ];
  }

  StaffRole? get _selected {
    final key = _selectedKey;
    if (key == null) return null;
    return SchoolRoleCatalogService.instance.lookup(key);
  }

  void _loadDraft(StaffRole role) {
    _selectedKey = role.key;
    _draftRights = RoleModuleCatalog.hydrate(
      SchoolRoleCatalogService.instance.moduleRightsFor(role.key),
      role: role,
    );
  }

  void _selectRole(StaffRole role) {
    setState(() => _loadDraft(role));
  }

  void _setModuleRight(String moduleId, ModuleRight right) {
    final spec = RoleModuleCatalog.byId[moduleId];
    if (spec == null || !spec.configurable) return;
    setState(() {
      _draftRights = {..._draftRights, moduleId: right};
    });
  }

  void _setSectionRight(String section, ModuleRight right) {
    setState(() {
      _draftRights = RoleModuleCatalog.applySectionRight(
        current: _draftRights,
        section: section,
        right: right,
      );
    });
  }

  Future<void> _save() async {
    final key = _selectedKey;
    final selected = _selected;
    if (key == null || selected == null) return;
    final permissions = RoleModuleCatalog.permissionsFor(
      _draftRights,
      previous: selected.permissions,
    );
    final err = await SchoolRoleCatalogService.instance.saveRoleModules(
      roleKey: key,
      permissions: permissions,
      moduleRights: _draftRights,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          err == null
              ? 'Role modules saved. Staff see changes after next login.'
              : (err == 'cloud_failed' || err == 'cloud_session')
              ? 'Saved on this device, but cloud sync failed. Stay signed in as Admin (Ready), then save again.'
              : 'Could not save role ($err).',
        ),
        backgroundColor: err == null
            ? Colors.green
            : (err == 'cloud_failed' || err == 'cloud_session')
            ? Colors.orange.shade800
            : Colors.red.shade700,
      ),
    );
    if (err == null) setState(() {});
  }

  Future<void> _setDelegate(String roleKey, bool enabled) async {
    if (!_isSchoolOwner) return;
    final next = {..._delegates};
    if (enabled) {
      next.add(roleKey);
    } else {
      next.remove(roleKey);
    }
    final err = await SchoolRoleCatalogService.instance
        .setRolePermissionDelegates(next);
    if (!mounted) return;
    if (err != null && err != 'cloud_failed' && err != 'cloud_session') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update who may edit roles ($err).')),
      );
      return;
    }
    setState(() => _delegates = next);
  }

  Future<void> _addCustom() async {
    final label = _customLabel.text.trim();
    if (label.isEmpty) return;
    final err = await SchoolRoleCatalogService.instance.addCustomRole(
      label: label,
      permissions: StaffDashboardModules.alwaysOnPermissions(),
    );
    if (!mounted) return;
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err == 'cloud_failed' || err == 'cloud_session'
                ? 'Role saved on this device, but cloud sync failed. Stay signed in as Admin (Ready), then add/save again.'
                : 'Could not add role ($err).',
          ),
          backgroundColor: Colors.red.shade700,
        ),
      );
      if (err != 'cloud_failed' && err != 'cloud_session') return;
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('Custom role added.')),
          backgroundColor: Colors.green,
        ),
      );
    }
    _customLabel.clear();
    await SchoolRoleCatalogService.instance.ensureLoaded();
    final roles = SchoolRoleCatalogService.instance.rolesForAssign();
    final added = roles.lastWhere((r) => !r.builtIn, orElse: () => roles.last);
    setState(() => _loadDraft(added));
  }

  Future<void> _renameRole(StaffRole role) async {
    final label = TextEditingController(text: staffRoleLabel(role, s));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(role.builtIn ? 'Add titled position' : 'Role title'),
        content: TextField(
          controller: label,
          autofocus: true,
          decoration: InputDecoration(
            labelText: role.builtIn
                ? 'New title for this position only'
                : 'Title for this titled position',
            hintText: tr('e.g. Principal 1-8'),
            helperText: role.builtIn
                ? 'Leaves the original ${staffRoleLabel(role, s)} for everyone else. Modules stay separate.'
                : 'People on this titled position keep these modules.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.save),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final nextLabel = label.text.trim();
    if (nextLabel.isEmpty) return;

    String? err;
    String? nextKey = role.key;
    if (role.builtIn) {
      final created = await SchoolRoleCatalogService.instance.ensureTitledRole(
        sourceRoleKey: role.key,
        label: nextLabel,
      );
      err = created.error;
      nextKey = created.roleKey ?? role.key;
    } else {
      err = await SchoolRoleCatalogService.instance.renameRole(
        roleKey: role.key,
        label: nextLabel,
      );
    }
    if (!mounted) return;
    if (err != null && err != 'cloud_failed' && err != 'cloud_session') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not rename role ($err).'),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          err == null
              ? 'Role title saved.'
              : 'Title saved on this device, but cloud sync failed. Stay signed in as Admin (Ready), then rename again.',
        ),
        backgroundColor: err == null ? Colors.green : Colors.orange.shade800,
      ),
    );
    await SchoolRoleCatalogService.instance.ensureLoaded();
    setState(() {
      final next = SchoolRoleCatalogService.instance.lookup(nextKey!);
      if (next != null) _loadDraft(next);
    });
  }

  Future<void> _deleteCustom(StaffRole role) async {
    if (role.builtIn) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Delete custom role?')),
        content: Text('Remove "${role.labelEn}" from this school?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.delete),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await SchoolRoleCatalogService.instance.deleteCustomRole(role.key);
    await _bootstrap();
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.canConfigureRolePermissions) {
      return Center(
        child: Text(tr('Only the school owner can open Role Permissions, unless they have given this right to School Owner / Full Access or General Manager.'),
        ),
      );
    }
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final selected = _selected;
    final narrow = WebViewport.isNarrow(context);
    final roleList = _buildRoleListPane(narrow: narrow);
    final modulesPane = _buildModulesPane(selected, narrow: narrow);

    return Padding(
      padding: EdgeInsets.all(narrow ? 12 : 20),
      child: narrow
          ? ListView(
              children: [
                SizedBox(height: 280, child: roleList),
                const SizedBox(height: 12),
                SizedBox(height: 720, child: modulesPane),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: 280, child: roleList),
                const SizedBox(width: 16),
                Expanded(child: modulesPane),
              ],
            ),
    );
  }

  Widget _buildRoleListPane({required bool narrow}) {
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(tr('Staff roles'),
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Add a titled position when more than one person holds the same role (Principal 1-8, Principal KG). Each title has its own None / Read / Edit modules. Messages, dashboard, profile, and settings stay on for every role.',
              style: TextStyle(fontSize: 12, height: 1.35),
            ),
          ),
          if (_isSchoolOwner) ...[
            const SizedBox(height: 8),
            Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 0),
              child: Text(tr('Who else may edit role permissions'),
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Column(
                children: [
                  for (final key
                      in SchoolRoleCatalogService.delegatableRoleKeys)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      value: _delegates.contains(key),
                      onChanged: (v) => _setDelegate(key, v ?? false),
                      title: Text(
                        staffRoleLabel(StaffRoles.lookup(key)!, s),
                        style: const TextStyle(fontSize: 13),
                      ),
                      subtitle: Text(tr("May edit other roles' permissions"),
                        style: TextStyle(fontSize: 11),
                      ),
                    ),
                ],
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              controller: _roleFilter,
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Icons.search, size: 20),
                hintText: tr('Search staff roles'),
                suffixIcon: _roleFilter.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: tr('Clear'),
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: _roleFilter.clear,
                      ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView(
              children: [
                for (final role in _visibleRoles)
                  ListTile(
                    selected: role.key == _selectedKey,
                    title: Text(staffRoleLabel(role, s)),
                    subtitle: Text(
                      role.ownerOnly
                          ? 'Owner grant only'
                          : role.basedOn != null && role.basedOn!.isNotEmpty
                          ? 'Titled ${StaffRoles.lookup(role.basedOn!)?.labelEn ?? role.basedOn} — modules stay separate'
                          : role.builtIn
                          ? 'Built-in template'
                          : 'Custom',
                      style: const TextStyle(fontSize: 11),
                    ),
                    trailing: role.ownerOnly
                        ? null
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: tr('Rename role'),
                                icon: const Icon(Icons.edit_outlined, size: 18),
                                onPressed: () => _renameRole(role),
                              ),
                              if (_isSchoolOwner && !role.builtIn)
                                IconButton(
                                  tooltip: tr('Delete'),
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                  ),
                                  onPressed: () => _deleteCustom(role),
                                ),
                            ],
                          ),
                    onTap: () => _selectRole(role),
                  ),
              ],
            ),
          ),
          if (_isSchoolOwner)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  TextField(
                    controller: _customLabel,
                    decoration: InputDecoration(
                      labelText: tr('Add custom role'),
                      hintText: tr('e.g. Campus Coordinator'),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.tonal(
                      onPressed: _addCustom,
                      child: Text(tr('Add role')),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildModulesPane(StaffRole? selected, {required bool narrow}) {
    return Card(
      child: selected == null
          ? Center(child: Text(tr('Select a role')))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    narrow ? 12 : 20,
                    16,
                    narrow ? 12 : 20,
                    8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          staffRoleLabel(selected, s),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: narrow ? 16 : 18,
                          ),
                        ),
                      ),
                      if (!selected.ownerOnly)
                        FilledButton(onPressed: _save, child: Text(s.save)),
                    ],
                  ),
                ),
                if (selected.ownerOnly)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: narrow ? 12 : 20),
                    child: Text(tr('Full Access always includes every feature. Only the school owner can grant or revoke it.'),
                    ),
                  )
                else ...[
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      narrow ? 12 : 20,
                      0,
                      narrow ? 12 : 20,
                      8,
                    ),
                    child: Text(tr('Every module has None / Read / Edit. None hides the desk. Read opens it without changing records. Edit allows changes. A section shows Partial when its sub-modules mix those rights. Lesson plan reviewer and approver are set under Approvals & workflow.'),
                      style: TextStyle(fontSize: 12, height: 1.35),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      narrow ? 12 : 20,
                      0,
                      narrow ? 12 : 20,
                      8,
                    ),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _CountChip(
                          label: 'Edit',
                          count: _count(ModuleRight.edit),
                          color: const Color(0xFF2E7D32),
                        ),
                        _CountChip(
                          label: 'Read',
                          count: _count(ModuleRight.read),
                          color: const Color(0xFF1565C0),
                        ),
                        _CountChip(
                          label: 'None',
                          count: _count(ModuleRight.none),
                          color: const Color(0xFF616161),
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            _draftRights =
                                RoleModuleCatalog.applyAllConfigurable(
                                  _draftRights,
                                  ModuleRight.none,
                                );
                          }),
                          child: Text(tr('Clear all')),
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            _draftRights =
                                RoleModuleCatalog.applyAllConfigurable(
                                  _draftRights,
                                  ModuleRight.read,
                                );
                          }),
                          child: Text(tr('All read')),
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            _draftRights =
                                RoleModuleCatalog.applyAllConfigurable(
                                  _draftRights,
                                  ModuleRight.edit,
                                );
                          }),
                          child: Text(tr('All edit')),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      narrow ? 12 : 20,
                      0,
                      narrow ? 12 : 20,
                      8,
                    ),
                    child: TextField(
                      controller: _filter,
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: Icon(Icons.search, size: 20),
                        hintText: tr('Filter modules and sub-modules'),
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(8, 0, 8, narrow ? 12 : 20),
                      children: [
                        for (final section in _visibleSections)
                          _SectionBlock(
                            section: section,
                            specs: _visibleItems(section),
                            rights: _draftRights,
                            onModuleChanged: _setModuleRight,
                            onSectionChanged: _setSectionRight,
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  int _count(ModuleRight right) {
    var n = 0;
    for (final spec in RoleModuleCatalog.configurableItems) {
      if ((_draftRights[spec.id] ?? ModuleRight.none) == right) n++;
    }
    return n;
  }

  String get _query => _filter.text.trim().toLowerCase();

  List<String> get _visibleSections {
    return RoleModuleCatalog.sections
        .where((section) => _visibleItems(section).isNotEmpty)
        .toList();
  }

  List<RoleModuleSpec> _visibleItems(String section) {
    final q = _query;
    return RoleModuleCatalog.itemsInSection(section).where((spec) {
      if (q.isEmpty) return true;
      return spec.label.toLowerCase().contains(q) ||
          spec.id.toLowerCase().contains(q) ||
          spec.section.toLowerCase().contains(q);
    }).toList();
  }
}

class _CountChip extends StatelessWidget {
  const _CountChip({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Chip(
      visualDensity: VisualDensity.compact,
      label: Text(
        '$count $label',
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
      side: BorderSide(color: color.withValues(alpha: 0.4)),
      backgroundColor: color.withValues(alpha: 0.08),
    );
  }
}

class _SectionBlock extends StatelessWidget {
  const _SectionBlock({
    required this.section,
    required this.specs,
    required this.rights,
    required this.onModuleChanged,
    required this.onSectionChanged,
  });

  final String section;
  final List<RoleModuleSpec> specs;
  final Map<String, ModuleRight> rights;
  final void Function(String moduleId, ModuleRight right) onModuleChanged;
  final void Function(String section, ModuleRight right) onSectionChanged;

  @override
  Widget build(BuildContext context) {
    final configurable = specs.where((spec) => spec.configurable).toList();
    final summary = SectionRight.fromChildren(
      configurable.map((spec) => rights[spec.id] ?? ModuleRight.none),
    );
    return Card(
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 10),
      elevation: 0,
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      child: ExpansionTile(
        initiallyExpanded: true,
        title: Text(
          section,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: configurable.isEmpty
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: 6),
                child: _RightSelector(
                  value: summary == SectionRight.partial
                      ? null
                      : switch (summary) {
                          SectionRight.none => ModuleRight.none,
                          SectionRight.read => ModuleRight.read,
                          SectionRight.edit => ModuleRight.edit,
                          SectionRight.partial => null,
                        },
                  partial: summary == SectionRight.partial,
                  onChanged: (right) => onSectionChanged(section, right),
                ),
              ),
        children: [
          for (final spec in specs)
            _ModuleRightRow(
              spec: spec,
              right: rights[spec.id] ?? spec.lockedRight ?? ModuleRight.none,
              onChanged: spec.configurable
                  ? (right) => onModuleChanged(spec.id, right)
                  : null,
            ),
        ],
      ),
    );
  }
}

class _ModuleRightRow extends StatelessWidget {
  const _ModuleRightRow({
    required this.spec,
    required this.right,
    required this.onChanged,
  });

  final RoleModuleSpec spec;
  final ModuleRight right;
  final ValueChanged<ModuleRight>? onChanged;

  @override
  Widget build(BuildContext context) {
    final locked = onChanged == null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            spec.label,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          if (spec.ownerOnly || spec.alwaysOn)
            Text(
              spec.ownerOnly ? 'Owner only' : 'Included for every role',
              style: const TextStyle(fontSize: 11),
            ),
          const SizedBox(height: 8),
          _RightSelector(
            value: right,
            enabled: !locked,
            onChanged: onChanged ?? (_) {},
          ),
        ],
      ),
    );
  }
}

class _RightSelector extends StatelessWidget {
  const _RightSelector({
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.partial = false,
  });

  final ModuleRight? value;
  final ValueChanged<ModuleRight> onChanged;
  final bool enabled;
  final bool partial;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (partial)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Chip(
                visualDensity: VisualDensity.compact,
                label: Text(tr('Partial'), style: TextStyle(fontSize: 11)),
              ),
            ),
          ),
        SegmentedButton<ModuleRight>(
          showSelectedIcon: false,
          emptySelectionAllowed: partial,
          selected: value == null ? const <ModuleRight>{} : {value!},
          onSelectionChanged: enabled
              ? (next) {
                  if (next.isEmpty) return;
                  onChanged(next.first);
                }
              : null,
          style: const ButtonStyle(
            visualDensity: VisualDensity.compact,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          segments: const [
            ButtonSegment(
              value: ModuleRight.none,
              label: Text('None'),
              tooltip: 'Hide this desk',
            ),
            ButtonSegment(
              value: ModuleRight.read,
              label: Text('Read'),
              tooltip: 'Open without changing records',
            ),
            ButtonSegment(
              value: ModuleRight.edit,
              label: Text('Edit'),
              tooltip: 'Allow changes',
            ),
          ],
        ),
      ],
    );
  }
}
