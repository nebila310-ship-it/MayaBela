import 'package:mayabela/models/calendar_event.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/bus_registry_service.dart';
import 'package:mayabela/services/dashboard_badge_service.dart';
import 'package:mayabela/services/driver_registry_service.dart';
import 'package:mayabela/services/finance_service.dart';
import 'package:mayabela/services/hr_staff_census.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/school_enrollment_metrics_service.dart';
import 'package:mayabela/services/student_registry_service.dart';

/// Aggregated KPIs for the web admin overview (reads existing services).
class WebAdminStats {
  const WebAdminStats({
    required this.totalStudents,
    required this.studentsPresentToday,
    required this.studentsAbsent,
    required this.teachersPresent,
    required this.parentsRegistered,
    required this.busesActive,
    required this.assignmentsPending,
    required this.revenueToday,
    required this.revenueThisMonth,
    required this.outstandingFees,
    required this.unreadAnnouncements,
    required this.supportTickets,
    required this.pendingApprovals,
    required this.upcomingExams,
    required this.birthdaysToday,
    required this.recentAdmissions,
    required this.totalTeachers,
    required this.totalAdministrationStaff,
    required this.totalOtherStaff,
    required this.totalStaff,
    required this.totalDrivers,
    required this.gradeBreakdown,
    required this.attendanceTrend,
    required this.revenueTrend,
    required this.admissionsTrend,
  });

  final int totalStudents;
  final int studentsPresentToday;
  final int studentsAbsent;
  final int teachersPresent;
  final int parentsRegistered;
  final int busesActive;
  final int assignmentsPending;
  final double revenueToday;
  final double revenueThisMonth;
  final double outstandingFees;
  final int unreadAnnouncements;
  final int supportTickets;
  final int pendingApprovals;
  final int upcomingExams;
  final int birthdaysToday;
  final int recentAdmissions;
  final int totalTeachers;
  final int totalAdministrationStaff;
  final int totalOtherStaff;
  final int totalStaff;
  final int totalDrivers;
  final Map<String, int> gradeBreakdown;
  final List<double> attendanceTrend;
  final List<double> revenueTrend;
  final List<double> admissionsTrend;
}

class WebAdminStatsService {
  WebAdminStatsService._();
  static final instance = WebAdminStatsService._();

  WebAdminStats load() {
    final schoolId = AuthService.activeSchoolId;
    final metrics = schoolId != null
        ? SchoolEnrollmentMetricsService.instance.forSchool(schoolId)
        : null;

    final students = StudentRegistryService.instance.visibleStudents(
      schoolId: schoolId,
    );
    final activeStudents =
        students.where((s) => s.isActive).toList(growable: false);

    final today = DateTime.now();
    final attendance = SchoolDataService.instance.buildDailyAttendanceReport(
      DateTime(today.year, today.month, today.day),
    );

    final paymentSummary = SchoolDataService.instance.getPaymentSummary(
      parentOnly: false,
    );

    final pendingGrades = SchoolDataService.instance.pendingGradeApprovalCount(
      schoolId: schoolId,
      roleKey: AuthService.roleAdmin,
    );

    final parentApprovals =
        DashboardBadgeService.instance.countFor('parent_approvals');
    final messages = DashboardBadgeService.instance.countFor('messages');
    final announcements = DashboardBadgeService.instance.countFor('announcements');
    final homework = DashboardBadgeService.instance.countFor('homework');

    final census = HrStaffCensus.forSchool(schoolId);
    final drivers = schoolId == null
        ? DriverRegistryService.instance.getAllDrivers()
        : DriverRegistryService.instance.driversForSchool(schoolId);
    final buses = BusRegistryService.instance.busesForSchool(schoolId);

    final gradeBreakdown = metrics?.gradeBreakdown ??
        {
          for (final s in activeStudents) s.grade: 0,
        };

    final attendanceTrend = <double>[];
    for (var i = 6; i >= 0; i--) {
      final day = today.subtract(Duration(days: i));
      final report = SchoolDataService.instance.buildDailyAttendanceReport(
        DateTime(day.year, day.month, day.day),
      );
      final total = report.presentCount + report.absentCount + report.lateCount;
      attendanceTrend.add(
        total == 0 ? 0 : (report.presentCount / total) * 100,
      );
    }

    // Collections recorded for this school: legacy fee rows plus finance payments.
    final allFees = SchoolDataService.instance.getAllFees();
    final revenueTrend = <double>[];
    for (var i = 6; i >= 0; i--) {
      final day = DateTime(today.year, today.month, today.day)
          .subtract(Duration(days: i));
      final next = day.add(const Duration(days: 1));
      final fromFees = allFees
          .where(
            (f) =>
                f.isPaid &&
                f.paidDate != null &&
                !f.paidDate!.isBefore(day) &&
                f.paidDate!.isBefore(next),
          )
          .fold<double>(0, (sum, f) => sum + f.amount);
      final fromPayments = FinanceService.instance.collectedBetween(
        day,
        next,
        schoolId,
      );
      revenueTrend.add(fromFees + fromPayments);
    }

    final revenueToday = revenueTrend.isEmpty ? 0.0 : revenueTrend.last;
    final monthStart = DateTime(today.year, today.month, 1);
    final nextMonth = DateTime(today.year, today.month + 1, 1);
    final revenueThisMonth = allFees
            .where(
              (f) =>
                  f.isPaid &&
                  f.paidDate != null &&
                  !f.paidDate!.isBefore(monthStart) &&
                  f.paidDate!.isBefore(nextMonth),
            )
            .fold<double>(0, (sum, f) => sum + f.amount) +
        FinanceService.instance.collectedBetween(
          monthStart,
          nextMonth,
          schoolId,
        );

    // Real last-6-months admissions from portal account creation dates.
    final admissionsTrend = <double>[];
    for (var i = 5; i >= 0; i--) {
      final month = DateTime(today.year, today.month - i, 1);
      final next = DateTime(month.year, month.month + 1, 1);
      final count = activeStudents.where((s) {
        final enrolled = s.portalAccountCreatedAt;
        if (enrolled == null) return false;
        return !enrolled.isBefore(month) && enrolled.isBefore(next);
      }).length;
      admissionsTrend.add(count.toDouble());
    }

    final birthdaysToday = activeStudents.where((s) {
      final dob = s.dateOfBirth;
      return dob.month == today.month && dob.day == today.day;
    }).length;

    final recentAdmissions = activeStudents
        .where((s) {
          final enrolled = s.portalAccountCreatedAt;
          if (enrolled == null) return false;
          return today.difference(enrolled).inDays <= 30;
        })
        .length;

    final calendarEvents = SchoolDataService.instance.getCalendarEvents();
    final examCount = calendarEvents
        .where((e) =>
            e.type == CalendarEventType.exam &&
            !e.date.isBefore(today) &&
            e.date.difference(today).inDays <= 14)
        .length;

    return WebAdminStats(
      totalStudents: activeStudents.length,
      studentsPresentToday: attendance.presentCount,
      studentsAbsent: attendance.absentCount,
      teachersPresent: 0,
      parentsRegistered: parentApprovals,
      busesActive: buses.length,
      assignmentsPending: homework,
      revenueToday: revenueToday,
      revenueThisMonth: revenueThisMonth,
      outstandingFees: paymentSummary.totalDue +
          FinanceService.instance.controlTotals(schoolId).outstanding,
      unreadAnnouncements: announcements,
      supportTickets: messages,
      pendingApprovals: pendingGrades,
      upcomingExams: examCount,
      birthdaysToday: birthdaysToday,
      recentAdmissions: recentAdmissions,
      totalTeachers: census.classroomTeachers,
      totalAdministrationStaff: census.administrationStaff,
      totalOtherStaff: census.otherStaff,
      totalStaff: census.total,
      totalDrivers: drivers.length,
      gradeBreakdown: gradeBreakdown,
      attendanceTrend: attendanceTrend,
      revenueTrend: revenueTrend,
      admissionsTrend: admissionsTrend,
    );
  }
}
