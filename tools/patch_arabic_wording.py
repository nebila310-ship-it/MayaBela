#!/usr/bin/env python3
"""Apply natural MSA overlays onto leftover word-by-word Arabic strings."""

from __future__ import annotations

import json
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parents[1]
SEED = ROOT / "tools" / "arabic_seed_translations.json"
CATALOG = ROOT / "lib" / "l10n" / "arabic_catalog.dart"

# Phrase-level MSA for labels that the seed left as English leftovers
# or doubled/word-salad Arabic.
PATCHES: dict[str, str] = {
    "Admin credentials saved": "تم حفظ بيانات اعتماد المسؤول",
    "Assignment ID": "معرّف الواجب",
    "Assignment title": "عنوان الواجب",
    "Batch number": "رقم الدفعة",
    "Book name": "اسم الكتاب",
    "Class discussion": "نقاش الصف",
    "Dose / note": "الجرعة / ملاحظة",
    "Dose number": "رقم الجرعة",
    "Draft exams": "مسودات الامتحانات",
    "Due date": "تاريخ الاستحقاق",
    "Due day of month (optional)": "يوم الاستحقاق من الشهر (اختياري)",
    "Duration (minutes)": "المدة (بالدقائق)",
    "Edit material": "تعديل المادة",
    "Edit slot": "تعديل الحصة",
    "Emergency contacts (optional)": "جهات اتصال الطوارئ (اختياري)",
    "Employee ID": "معرّف الموظف",
    "End Route at School": "إنهاء المسار في المدرسة",
    "Enroll Student": "تسجيل طالب",
    "Enter a 6-digit code to finish": "أدخل رمزاً من 6 أرقام للإنهاء",
    "Enter a community name": "أدخل اسم المجتمع",
    "Enter a message or add an attachment": "أدخل رسالة أو أضف مرفقاً",
    "Enter a valid email address": "أدخل عنوان بريد إلكتروني صالحاً",
    "Enter at least one student score": "أدخل درجة طالب واحد على الأقل",
    "Enter your current password": "أدخل كلمة المرور الحالية",
    "Enter → approve → parent sees": "إدخال → اعتماد → يظهر لولي الأمر",
    "Estimated time": "الوقت المقدَّر",
    "Evaluation notes": "ملاحظات التقييم",
    "Evaluation notes (optional)": "ملاحظات التقييم (اختياري)",
    "Event deleted": "تم حذف الفعالية",
    "Father's phone": "هاتف الأب",
    "Fee management": "إدارة الرسوم",
    "Fee payment received": "تم استلام دفع الرسوم",
    "Fees collected": "الرسوم المحصَّلة",
    "Final exam": "الامتحان النهائي",
    "Find student (name or ID)": "ابحث عن طالب (الاسم أو المعرّف)",
    "First login and change password": "أول دخول وتغيير كلمة المرور",
    "First parent linked": "أول ولي أمر مربوط",
    "First student enrolled": "أول طالب مسجَّل",
    "First task": "المهمة الأولى",
    "Founding date": "تاريخ التأسيس",
    "Full name": "الاسم الكامل",
    "Full Name": "الاسم الكامل",
    "Generate and send fee invoices": "إنشاء فواتير الرسوم وإرسالها",
    "Generated report": "التقرير المُنشأ",
    "Grade applying": "الصف المتقدَّم إليه",
    "Grade approval": "اعتماد الدرجات",
    "Grade overview": "نظرة عامة على الصف",
    "Grade performance report": "تقرير أداء الصف",
    "Grade-wide": "على مستوى الصف",
    "Grades approved and published": "تم اعتماد الدرجات ونشرها",
    "Guardian name": "اسم الوصي",
    "Guardian name (optional)": "اسم الوصي (اختياري)",
    "Guardian phone": "هاتف الوصي",
    "Guardian phone (optional)": "هاتف الوصي (اختياري)",
    "Homeroom": "معلم الصف",
    "Homeroom Class": "صف المعلم المسؤول",
    "Homeroom class schedules": "جداول صف المعلم المسؤول",
    "Homeroom comment": "تعليق معلم الصف",
    "Homeroom or Student Affairs decides": "يقرر معلم الصف أو شؤون الطلاب",
    "Homeroom Teacher": "معلم الصف",
    "Homeroom teacher ID": "معرّف معلم الصف",
    "Homework desk": "مكتب الواجبات",
    "Homework details": "تفاصيل الواجب",
    "Homework posted": "تم نشر الواجب",
    "Homework posted for parents": "تم نشر الواجب لأولياء الأمور",
    "Homework updated": "تم تحديث الواجب",
    "Important updates from the school": "تحديثات مهمة من المدرسة",
    "Position title for this person": "المسمّى الوظيفي لهذا الشخص",
    "Route completed for today": "اكتمل المسار لليوم",
    "Rules for using Maya Edu": "قواعد استخدام مايا التعليمية",
    "Select a teacher from your staff list": "اختر معلماً من قائمة الموظفين",
    "Stock Status": "حالة المخزون",
    "Subject Breakdown": "تفصيل المواد",
    "Underperforming subjects": "المواد ذات الأداء المنخفض",
    "No access": "لا يوجد وصول",
    "No announcements yet": "لا توجد إعلانات بعد",
    "No conversations yet": "لا توجد محادثات بعد",
    "No homework yet": "لا توجد واجبات بعد",
    "No homework posted yet": "لا توجد واجبات منشورة بعد",
    "No notifications yet": "لا توجد إشعارات بعد",
    "No matches found": "لا توجد نتائج",
    "No matching students": "لا يوجد طلاب مطابقون",
    "No students found for this class": "لا يوجد طلاب في هذا الصف",
    "No students in this section": "لا يوجد طلاب في هذه الشعبة",
    "No teachers registered for this school": "لا يوجد معلمون مسجّلون لهذه المدرسة",
    "Students": "الطلاب",
    "Teachers": "المعلمون",
    "Dashboard": "لوحة التحكم",
    "Settings": "الإعدادات",
    "Attendance": "الحضور",
    "Homework": "الواجبات",
    "Calendar": "التقويم",
    "Save": "حفظ",
    "Cancel": "إلغاء",
    "Search": "بحث",
    "Logout": "تسجيل الخروج",
    "Language": "اللغة",
    "Arabic": "العربية",
}


def dart_escape(s: str) -> str:
    return s.replace("\\", "\\\\").replace("'", "\\'")


def replace_dart_value(text: str, key: str, value: str) -> tuple[str, bool]:
    escaped_key = dart_escape(key)
    needle = f"    '{escaped_key}': '"
    start = text.find(needle)
    if start < 0:
        return text, False
    val_start = start + len(needle)
    i = val_start
    while i < len(text):
        if text[i] == "\\" and i + 1 < len(text):
            i += 2
            continue
        if text[i] == "'":
            break
        i += 1
    else:
        return text, False
    return text[:val_start] + dart_escape(value) + text[i:], True


def main() -> None:
    seed: dict[str, str] = json.loads(SEED.read_text(encoding="utf-8"))
    dart = CATALOG.read_text(encoding="utf-8")
    missing_seed = []
    missing_dart = []
    for key, value in PATCHES.items():
        if key in seed:
            seed[key] = value
        else:
            missing_seed.append(key)
            seed[key] = value
        dart, ok = replace_dart_value(dart, key, value)
        if not ok:
            missing_dart.append(key)
    SEED.write_text(
        json.dumps(seed, ensure_ascii=False, indent=1, sort_keys=False) + "\n",
        encoding="utf-8",
    )
    CATALOG.write_text(dart, encoding="utf-8")
    print(f"Patched {len(PATCHES)} phrases")
    if missing_seed:
        print("added to seed:", missing_seed)
    if missing_dart:
        print("NOT FOUND in dart catalog:", missing_dart)


if __name__ == "__main__":
    main()
