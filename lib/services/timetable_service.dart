import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:mayabela/models/class_timetable.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/persistence/timetable_persistence_service.dart';
import 'package:mayabela/services/rbac/module_access.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_access_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';

/// In-memory class timetables — homeroom teachers edit their class;
/// principal and vice principal (and other timetable managers) edit every class.
class TimetableService {
  TimetableService._();

  static final instance = TimetableService._();

  int _nextSlotId = 100;
  final Map<String, ClassTimetable> _byClass = {};

  String _newSlotId() => 'slot_${_nextSlotId++}';

  List<TimetableSlot> _defaultDaySlots() {
    return [
      TimetableSlot(
        id: _newSlotId(),
        kind: TimetableSlotKind.lesson,
        subject: 'Mathematics',
      ),
      TimetableSlot(
        id: _newSlotId(),
        kind: TimetableSlotKind.breakTime,
        durationMinutes: 10,
      ),
      TimetableSlot(
        id: _newSlotId(),
        kind: TimetableSlotKind.lesson,
        subject: 'English',
      ),
      TimetableSlot(
        id: _newSlotId(),
        kind: TimetableSlotKind.breakTime,
        durationMinutes: 10,
      ),
      TimetableSlot(
        id: _newSlotId(),
        kind: TimetableSlotKind.lesson,
        subject: 'Science',
      ),
      TimetableSlot(
        id: _newSlotId(),
        kind: TimetableSlotKind.lunch,
        durationMinutes: 45,
      ),
      TimetableSlot(
        id: _newSlotId(),
        kind: TimetableSlotKind.lesson,
        subject: 'Amharic',
      ),
      TimetableSlot(
        id: _newSlotId(),
        kind: TimetableSlotKind.breakTime,
        durationMinutes: 10,
      ),
      TimetableSlot(
        id: _newSlotId(),
        kind: TimetableSlotKind.lesson,
        subject: 'Physical Education',
      ),
    ];
  }

  Map<String, DayTimetable> _defaultWeek() {
    return {
      for (final day in kTimetableWeekdayKeys)
        day: DayTimetable(dayKey: day, slots: _defaultDaySlots()),
    };
  }

  ClassTimetable defaultForClass({
    required String className,
    required String homeroomTeacherId,
    required String homeroomTeacherName,
  }) {
    return ClassTimetable(
      className: className,
      homeroomTeacherId: homeroomTeacherId,
      homeroomTeacherName: homeroomTeacherName,
      days: _defaultWeek(),
      updatedAt: DateTime.now(),
    );
  }

  ClassTimetable? getTimetable(String className) {
    final matches = <MapEntry<String, ClassTimetable>>[];
    for (final entry in _byClass.entries) {
      if (entry.key == className ||
          StudentRegistryService.classNamesMatch(entry.key, className)) {
        matches.add(entry);
      }
    }
    if (matches.isEmpty) return null;
    if (matches.length == 1) return matches.first.value;

    // Compact "5A" and roster "Grade 5A" used to live as two rows. Keep the
    // newest published copy so an unsaved default cannot hide the cloud one.
    matches.sort((a, b) => b.value.updatedAt.compareTo(a.value.updatedAt));
    final best = matches.first.value;
    _storeUnique(best);
    return best;
  }

  void applyPersistedTimetables(List<ClassTimetable> timetables) {
    for (final timetable in _collapseAliasedTimetables(timetables)) {
      _storeUnique(_withResolvedHomeroom(timetable));
    }
  }

  void cacheTimetable(ClassTimetable timetable) {
    _storeUnique(timetable);
  }

  List<ClassTimetable> allPersistedTimetables() =>
      List.unmodifiable(_byClass.values);

  /// Preview a week for a class that has never been saved. Do not cache it —
  /// that used to persist as a second alias and overwrite the published week.
  ClassTimetable getOrCreateForClass(String className) {
    final existing = getTimetable(className);
    if (existing != null) return _withResolvedHomeroom(existing);

    final homeroom = _resolveHomeroomForClass(className);
    return defaultForClass(
      className: className,
      homeroomTeacherId: homeroom?.teacherId ?? '',
      homeroomTeacherName: homeroom?.fullName ?? 'Homeroom teacher',
    );
  }

  ClassTimetable _withResolvedHomeroom(ClassTimetable timetable) {
    final homeroom = _resolveHomeroomForClass(timetable.className);
    if (homeroom == null) return timetable;
    final joinedName =
        SchoolDataService.instance.homeroomTeacherNameForClass(
          timetable.className,
        ) ??
        homeroom.fullName;
    if (timetable.homeroomTeacherId == homeroom.teacherId &&
        timetable.homeroomTeacherName == joinedName) {
      return timetable;
    }
    return timetable.copyWith(
      homeroomTeacherId: homeroom.teacherId,
      homeroomTeacherName: joinedName,
    );
  }

  AdminTeacherRecord? _resolveHomeroomForClass(String className) {
    final linkedId = SchoolDataService.instance.homeroomTeacherIdForClass(
      className,
    );
    if (linkedId != null && linkedId.trim().isNotEmpty) {
      final teacher = TeacherRegistryService.instance.lookupById(linkedId);
      if (teacher != null) return teacher;
    }

    for (final teacher in TeacherRegistryService.instance.visibleTeachers()) {
      if (TeacherRegistryService.instance
          .homeroomClassesFor(teacher.teacherId)
          .any(
            (name) => StudentRegistryService.classNamesMatch(name, className),
          )) {
        return teacher;
      }
    }
    return null;
  }

  Future<void> saveTimetable(
    ClassTimetable timetable, {
    bool requireCloud = false,
  }) async {
    var toSave = attachAllocatedTeachers(timetable);
    final access = TeacherAccessService.instance;
    if (access.isHomeroomFor(timetable.className)) {
      toSave = toSave.copyWith(
        homeroomTeacherId: access.teacherId,
        homeroomTeacherName: access.teacherName,
      );
    }
    final saved = toSave.copyWith(updatedAt: DateTime.now());
    _storeUnique(saved);
    await TimetablePersistenceService.instance.saveFromService(
      changed: saved,
      requireCloud: requireCloud,
    );
  }

  void _storeUnique(ClassTimetable timetable) {
    final name = timetable.className.trim();
    if (name.isEmpty) return;
    _removeMatching(name);
    _byClass[name] = timetable;
  }

  void _removeMatching(String className) {
    final keys = _byClass.keys
        .where(
          (key) =>
              key == className ||
              StudentRegistryService.classNamesMatch(key, className),
        )
        .toList();
    for (final key in keys) {
      _byClass.remove(key);
    }
  }

  List<ClassTimetable> _collapseAliasedTimetables(
    Iterable<ClassTimetable> timetables,
  ) {
    final collapsed = <ClassTimetable>[];
    for (final timetable in timetables) {
      final name = timetable.className.trim();
      if (name.isEmpty) continue;
      final index = collapsed.indexWhere(
        (existing) =>
            StudentRegistryService.classNamesMatch(existing.className, name),
      );
      if (index < 0) {
        collapsed.add(timetable);
        continue;
      }
      if (!timetable.updatedAt.isBefore(collapsed[index].updatedAt)) {
        collapsed[index] = timetable;
      }
    }
    return collapsed;
  }

  @visibleForTesting
  void resetForTests() {
    _byClass.clear();
    _nextSlotId = 100;
  }

  /// Subject teachers already assigned to [className].
  List<SubjectTeacherAllocation> allocationsForClass(String className) {
    final seen = <String>{};
    final allocations = <SubjectTeacherAllocation>[];
    for (final teacher in TeacherRegistryService.instance.visibleTeachers()) {
      for (final assignment in teacher.classAssignments) {
        if (!StudentRegistryService.classNamesMatch(
          assignment.className,
          className,
        )) {
          continue;
        }
        for (final slot in assignment.teachingSlots) {
          final subject = slot.subjectName.trim();
          if (subject.isEmpty) continue;
          final key = '${teacher.teacherId}|${subject.toLowerCase()}';
          if (!seen.add(key)) continue;
          allocations.add(
            SubjectTeacherAllocation(
              subject: subject,
              teacherId: teacher.teacherId,
              teacherName: teacher.fullName,
            ),
          );
        }
      }
    }
    return allocations;
  }

  /// Fill lesson slots from class/subject allocation, keeping breaks and lunch.
  ClassTimetable? generateFromAllocations(String className) {
    final allocations = allocationsForClass(className);
    if (allocations.isEmpty) return null;
    final existing = getOrCreateForClass(className);
    var cursor = 0;
    final days = <String, DayTimetable>{};
    for (final dayKey in kTimetableWeekdayKeys) {
      final day = existing.day(dayKey);
      final slots = <TimetableSlot>[];
      for (final slot in day.slots) {
        if (slot.kind != TimetableSlotKind.lesson) {
          slots.add(slot);
          continue;
        }
        final allocation = allocations[cursor % allocations.length];
        cursor++;
        slots.add(
          slot.copyWith(
            subject: allocation.subject,
            teacherId: allocation.teacherId,
            teacherName: allocation.teacherName,
          ),
        );
      }
      days[dayKey] = day.copyWith(slots: slots);
    }
    final generated = existing.copyWith(days: days);
    unawaited(saveTimetable(generated));
    return getOrCreateForClass(className);
  }

  ClassTimetable attachAllocatedTeachers(ClassTimetable timetable) {
    final bySubject = <String, SubjectTeacherAllocation>{};
    for (final allocation in allocationsForClass(timetable.className)) {
      bySubject.putIfAbsent(allocation.subject.toLowerCase(), () => allocation);
    }
    if (bySubject.isEmpty) return timetable;
    final days = <String, DayTimetable>{};
    for (final entry in timetable.days.entries) {
      days[entry.key] = entry.value.copyWith(
        slots: [
          for (final slot in entry.value.slots)
            _withAllocatedTeacher(slot, bySubject),
        ],
      );
    }
    return timetable.copyWith(days: days);
  }

  TimetableSlot _withAllocatedTeacher(
    TimetableSlot slot,
    Map<String, SubjectTeacherAllocation> bySubject,
  ) {
    if (slot.kind != TimetableSlotKind.lesson) return slot;
    final match = bySubject[slot.subject?.trim().toLowerCase() ?? ''];
    if (match == null) return slot;
    return slot.copyWith(
      teacherId: match.teacherId,
      teacherName: match.teacherName,
    );
  }

  List<ClassTimetable> allTimetables() {
    final names = SchoolDataService.instance.getAllClassNames();
    return names.map(getOrCreateForClass).toList()
      ..sort((a, b) => a.className.compareTo(b.className));
  }

  List<String> parentClassNames() {
    return SchoolDataService.instance
        .getChildren()
        .map((child) => child.className)
        .where((name) => name.trim().isNotEmpty)
        .toSet()
        .toList();
  }

  List<String> studentClassNames() => parentClassNames();

  /// School-wide timetable editors: owner, Principal, Vice Principal, and
  /// anyone holding `manage_timetables` / the timetable desk.
  bool get canManageAllClasses {
    final user = AuthService.currentUser;
    if (user == null) return false;
    if (user.roleKey == AuthService.roleAdmin) return true;
    if (StaffRoles.holds(user.staffRoles, StaffRoles.principal) ||
        StaffRoles.holds(user.staffRoles, StaffRoles.vicePresident)) {
      return true;
    }
    if (AuthService.hasPermission(SchoolPermissions.manageTimetables)) {
      return true;
    }
    return ModuleAccess.canManage('timetable');
  }

  bool canEdit(String className) =>
      canManageAllClasses ||
      TeacherAccessService.instance.isHomeroomFor(className);

  List<String> editableClassNames() {
    if (canManageAllClasses) {
      return SchoolDataService.instance.getAllClassNames();
    }
    return TeacherAccessService.instance.homeroomClassNames;
  }

  List<String> readableClassNamesForTeacher() {
    if (canManageAllClasses) {
      return SchoolDataService.instance.getAllClassNames();
    }
    return TeacherAccessService.instance.myClasses
        .map((a) => a.className)
        .toList();
  }
}

class SubjectTeacherAllocation {
  const SubjectTeacherAllocation({
    required this.subject,
    required this.teacherId,
    required this.teacherName,
  });

  final String subject;
  final String teacherId;
  final String teacherName;
}
