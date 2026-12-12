import 'dart:convert';

import 'package:app/data/backup.dart';
import 'package:app/data/models.dart';
import 'package:app/data/task_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'widget_test.dart' show testStore;

HabitTask task(String id, TaskStatus status, {bool todayOnly = false}) =>
    HabitTask(
      id: id,
      title: id,
      points: 2,
      icon: 'star',
      status: status,
      todayOnly: todayOnly,
    );

void main() {
  test('an export carries every past day with its statuses', () async {
    final now = DateTime(2026, 12, 12, 12);
    final store = testStore(
      now: () => now,
      tasks: [task('a', TaskStatus.submitted), task('b', TaskStatus.pending)],
      days: {
        '2026-12-10': TaskSnapshot(
          day: '2026-12-10',
          tasks: [
            task('a', TaskStatus.verified),
            task('b', TaskStatus.submitted),
            task('one-off', TaskStatus.verified, todayOnly: true),
          ],
        ),
        '2026-12-11': TaskSnapshot(
          day: '2026-12-11',
          tasks: [
            task('a', TaskStatus.submitted),
            task('b', TaskStatus.verified),
          ],
        ),
      },
    );
    await store.load();

    final exported = store.exportBackup();
    TaskStatus statusOf(String day, String id) => exported.taskDays[day]!.tasks
        .firstWhere((item) => item.id == id)
        .status;

    expect(statusOf('2026-12-10', 'a'), TaskStatus.verified);
    expect(statusOf('2026-12-10', 'b'), TaskStatus.submitted);
    expect(statusOf('2026-12-10', 'one-off'), TaskStatus.verified);
    expect(statusOf('2026-12-11', 'b'), TaskStatus.verified);
    expect(statusOf('2026-12-12', 'a'), TaskStatus.submitted);

    // The JSON is what the child shares, so check it survives encoding too.
    final decoded = BackupSnapshot.fromJson(
      jsonDecode(exported.encode()) as Map<String, dynamic>,
    );
    expect(
      decoded.taskDays['2026-12-10']!.tasks
          .firstWhere((item) => item.id == 'a')
          .status,
      TaskStatus.verified,
    );
    store.dispose();
  });

  test(
    'a day roll keeps the finished day and starts the new one fresh',
    () async {
      var now = DateTime(2026, 12, 11, 22);
      final store = testStore(
        now: () => now,
        tasks: [
          task('a', TaskStatus.verified),
          task('b', TaskStatus.submitted),
        ],
        days: {
          '2026-12-11': TaskSnapshot(
            day: '2026-12-11',
            tasks: [
              task('a', TaskStatus.verified),
              task('b', TaskStatus.submitted),
            ],
          ),
        },
      );
      await store.load();

      now = DateTime(2026, 12, 12, 7);
      await store.ensureToday();

      final exported = store.exportBackup();
      expect(
        exported.taskDays['2026-12-11']!.tasks
            .firstWhere((item) => item.id == 'a')
            .status,
        TaskStatus.verified,
      );
      expect(
        exported.taskDays['2026-12-12']!.tasks
            .firstWhere((item) => item.id == 'a')
            .status,
        TaskStatus.pending,
      );
      store.dispose();
    },
  );

  test('a backup round trip keeps every day', () async {
    final now = DateTime(2026, 12, 12, 9);
    final source = testStore(
      now: () => now,
      tasks: [task('a', TaskStatus.pending)],
      days: {
        '2026-12-09': TaskSnapshot(
          day: '2026-12-09',
          tasks: [
            task('a', TaskStatus.verified),
            task('b', TaskStatus.submitted),
          ],
        ),
      },
    );
    await source.load();
    final backup = source.exportBackup();

    final target = testStore(
      now: () => now,
      tasks: [task('a', TaskStatus.pending)],
    );
    await target.load();
    await target.importBackup(backup);

    final exported = target.exportBackup();
    expect(
      exported.taskDays['2026-12-09']!.tasks
          .firstWhere((item) => item.id == 'a')
          .status,
      TaskStatus.verified,
    );
    source.dispose();
    target.dispose();
  });
}
