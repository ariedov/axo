// Calendar-day helpers shared by the models and the screens.

import '../strings.dart';

/// The child's local calendar day as `YYYY-MM-DD`.
String dayKey(DateTime day) {
  final month = day.month.toString().padLeft(2, '0');
  final dayOfMonth = day.day.toString().padLeft(2, '0');
  return '${day.year}-$month-$dayOfMonth';
}

/// Parses the PocketBase date format (`2026-12-12 09:00:00.000Z`).
DateTime? parseServerDate(Object? raw) {
  if (raw is! String || raw.isEmpty) return null;
  return DateTime.tryParse(raw.replaceFirst(' ', 'T'))?.toLocal();
}

/// `Пн 8` / `Mon 8` style label for a day row.
String shortDayLabel(DateTime day) => S.shortDayLabel(day);

/// Parses a `YYYY-MM-DD` day key into a local date.
DateTime? parseDayKey(String? key) {
  if (key == null || key.length < 10) return null;
  final parts = key.substring(0, 10).split('-');
  if (parts.length != 3) return null;
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  final day = int.tryParse(parts[2]);
  if (year == null || month == null || day == null) return null;
  return DateTime(year, month, day);
}

/// `12 груд, 10:20` or `Ще не було завантажень`.
String lastUploadLabel(DateTime? at) => S.uploadLabel(at);
