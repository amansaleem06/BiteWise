import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

String connectTimeLabel(BuildContext context, DateTime at) =>
    '${DateFormat.MMMEd().format(at)}, '
    '${TimeOfDay.fromDateTime(at).format(context)}';

/// Dinner on the days people usually mean.
List<({String label, DateTime at})> quickConnectTimes(DateTime now) {
  DateTime dinner(int days) =>
      DateTime(now.year, now.month, now.day + days, 19);
  final toSaturday = (DateTime.saturday - now.weekday) % 7;
  return [
    if (now.hour < 18) (label: 'Tonight', at: dinner(0)),
    (label: 'Tomorrow', at: dinner(1)),
    if (toSaturday > 1) (label: 'Saturday', at: dinner(toSaturday)),
  ];
}

/// Asks for a day and a time. Returns null if closed or already past.
Future<DateTime?> pickConnectTime(
  BuildContext context, {
  DateTime? initial,
}) async {
  final now = DateTime.now();
  final start = initial != null && initial.isAfter(now)
      ? initial
      : DateTime(now.year, now.month, now.day + 1, 19);
  final day = await showDatePicker(
    context: context,
    initialDate: start,
    firstDate: now,
    lastDate: now.add(const Duration(days: 90)),
  );
  if (day == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(start),
  );
  if (time == null) return null;
  return DateTime(day.year, day.month, day.day, time.hour, time.minute);
}
