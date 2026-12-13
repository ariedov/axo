import 'dart:convert';

import 'parent_event.dart';
import 'reminders.dart';

/// Stable numeric notification id for a parent event. It is derived from the
/// event id so the same event always maps to the same id (dedupe on Android,
/// where showing under the same id replaces the old notification) and two
/// events rarely collide.
int parentEventNotificationId(String eventId) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(eventId)) {
    hash = ((hash ^ byte) * 0x01000193) & 0xFFFFFFFF;
  }
  return ReminderId.parentEvents + (hash & 0x7FFFFFFF);
}

/// The immediate notification shown for a parent event that arrived while the
/// app was not in the foreground.
ScheduledReminder parentEventReminder(ParentEvent event) {
  return ScheduledReminder(
    id: parentEventNotificationId(event.id),
    when: DateTime.now(),
    title: event.title,
    body: event.body,
  );
}
