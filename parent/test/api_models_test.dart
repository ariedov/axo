import 'package:axo_parent/models.dart';
import 'package:axo_parent/util/dates.dart';
import 'package:axo_parent/util/uuid.dart';
import 'package:axo_parent/widgets/task_icon.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a task is due on matching weekdays, any day when empty', () {
    final wednesday = DateTime(2026, 12, 9);
    final empty = AxoTask(recordId: 'r', taskId: 't', title: 'Any');
    final monWed = AxoTask(
      recordId: 'r',
      taskId: 't',
      title: 'Mon+Wed',
      weekdays: const [1, 3],
    );

    expect(empty.isDueOn(wednesday), isTrue);
    expect(monWed.isDueOn(wednesday), isTrue);
    expect(monWed.isDueOn(DateTime(2026, 12, 10)), isFalse);
  });

  test('one-off tasks are due on their own day only', () {
    final task = AxoTask(
      recordId: 'r',
      taskId: 't',
      title: 'One off',
      todayOnly: true,
      day: '2026-12-09',
    );

    expect(task.isDueOn(DateTime(2026, 12, 9)), isTrue);
    expect(task.isDueOn(DateTime(2026, 12, 10)), isFalse);
  });

  test('status rows parse and default to pending', () {
    expect(TaskStatus.parse('verified'), TaskStatus.verified);
    expect(TaskStatus.parse(null), TaskStatus.pending);
    final row = TaskStatusRow.expected(
      const AxoTask(recordId: 'r', taskId: 't', title: 'T', points: 4),
      '2026-12-12',
    );
    expect(row.status, TaskStatus.pending);
    expect(row.points, 4);
    expect(row.isRemote, isFalse);
  });

  test('day keys and server dates round-trip', () {
    expect(dayKey(DateTime(2026, 1, 5)), '2026-01-05');
    expect(parseDayKey('2026-01-05'), DateTime(2026, 1, 5));
    final parsed = parseServerDate('2026-12-12 08:05:00.000Z');
    expect(parsed, isNotNull);
    expect(lastUploadLabel(null), 'No upload yet');
  });

  test('uuids are version 4', () {
    final uuid = generateUuidV4();
    expect(
      RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ).hasMatch(uuid),
      isTrue,
    );
  });

  test('icons fall back to star', () {
    expect(TaskIcons.canonical('bed'), 'bed');
    expect(TaskIcons.canonical('dragon'), 'star');
    expect(TaskIcons.canonical(null), 'star');
  });
}
