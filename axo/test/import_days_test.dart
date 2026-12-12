import 'dart:convert';

import 'package:app/data/backup.dart';
import 'package:app/data/models.dart';
import 'package:app/data/task_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'widget_test.dart' show testStore;

HabitTask task(String id, TaskStatus status) =>
    HabitTask(id: id, title: id, points: 2, icon: 'star', status: status);

void main() {
  final now = DateTime(2026, 12, 12, 12);

  Map<String, dynamic> fileWithoutDays() {
    final store = testStore(
      now: () => now,
      tasks: [task('a', TaskStatus.pending)],
    );
    final json =
        jsonDecode(store.exportBackup().encode()) as Map<String, dynamic>;
    store.dispose();
    json['format'] = 1;
    (json['data'] as Map<String, dynamic>).remove('taskDays');
    return json;
  }

  test('an old backup without taskDays keeps the days already on the '
      'phone', () async {
    final store = testStore(
      now: () => now,
      tasks: [task('a', TaskStatus.pending)],
      days: {
        '2026-12-10': TaskSnapshot(
          day: '2026-12-10',
          tasks: [task('a', TaskStatus.verified)],
        ),
      },
    );
    await store.load();

    await store.importBackup(
      BackupSnapshot.fromJson(fileWithoutDays()),
    );

    final exported = store.exportBackup();
    expect(
      exported.taskDays['2026-12-10']?.tasks
          .firstWhere((item) => item.id == 'a',
              orElse: () => task('missing', TaskStatus.pending))
          .status,
      TaskStatus.verified,
      reason: 'importing a format-1 file must not erase finished days',
    );
    store.dispose();
  });

  test('a backup that lacks a day keeps the day already on the phone',
      () async {
    final store = testStore(
      now: () => now,
      tasks: [task('a', TaskStatus.pending)],
      days: {
        '2026-12-09': TaskSnapshot(
          day: '2026-12-09',
          tasks: [task('a', TaskStatus.submitted)],
        ),
        '2026-12-10': TaskSnapshot(
          day: '2026-12-10',
          tasks: [task('a', TaskStatus.verified)],
        ),
      },
    );
    await store.load();
    final before = store.exportBackup();

    // A file from another phone that only knows about the 9th.
    final file = BackupSnapshot.fromJson({
      'app': 'axo',
      'format': 2,
      'exportedAt': now.toUtc().toIso8601String(),
      'data': {
        'points': 0,
        'onboardingComplete': true,
        'tasks': TaskSnapshot(
          day: '2026-12-09',
          tasks: [task('a', TaskStatus.submitted)],
        ).toJson(),
        'taskDays': {
          '2026-12-09': TaskSnapshot(
            day: '2026-12-09',
            tasks: [task('a', TaskStatus.submitted)],
          ).toJson(),
        },
        'goals': <dynamic>[],
        'history': before.history.toJson(),
        'gamePlays': before.plays.toJson(),
      },
    });

    await store.importBackup(file);
    final exported = store.exportBackup();
    expect(
      exported.taskDays['2026-12-10']!.tasks
          .firstWhere((item) => item.id == 'a')
          .status,
      TaskStatus.verified,
      reason: 'a day the file lacks is not a day to blank',
    );
    expect(
      exported.taskDays['2026-12-09']!.tasks
          .firstWhere((item) => item.id == 'a')
          .status,
      TaskStatus.submitted,
      reason: 'the file still settles the days it knows',
    );
    store.dispose();
  });

  test('import never lowers a status the phone already has', () async {
    final store = testStore(
      now: () => now,
      tasks: [task('a', TaskStatus.pending)],
      days: {
        '2026-12-11': TaskSnapshot(
          day: '2026-12-11',
          tasks: [task('a', TaskStatus.verified)],
        ),
      },
    );
    await store.load();
    final before = store.exportBackup();

    final file = BackupSnapshot.fromJson({
      'app': 'axo',
      'format': 2,
      'exportedAt': now.toUtc().toIso8601String(),
      'data': {
        'points': 0,
        'onboardingComplete': true,
        'tasks': TaskSnapshot(
          day: '2026-12-11',
          tasks: [task('a', TaskStatus.pending)],
        ).toJson(),
        'taskDays': {
          '2026-12-11': TaskSnapshot(
            day: '2026-12-11',
            tasks: [task('a', TaskStatus.pending)],
          ).toJson(),
        },
        'goals': <dynamic>[],
        'history': before.history.toJson(),
        'gamePlays': before.plays.toJson(),
      },
    });

    await store.importBackup(file);
    expect(
      store.exportBackup().taskDays['2026-12-11']!.tasks
          .firstWhere((item) => item.id == 'a')
          .status,
      TaskStatus.verified,
    );
    store.dispose();
  });
}
