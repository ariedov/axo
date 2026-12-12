import 'package:axo_parent/models.dart';
import 'package:axo_parent/screens/child_screen.dart';
import 'package:axo_parent/theme.dart';
import 'package:axo_parent/util/dates.dart';
import 'package:axo_parent/widgets/history_strip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_api.dart';

const _device = ChildDevice(id: 'dev1', name: 'Mia', platform: 'android');

AxoTask _task(
  String id,
  String title, {
  bool optional = false,
  int points = 5,
}) {
  return AxoTask(
    recordId: 'rec-$id',
    taskId: id,
    title: title,
    points: points,
    optional: optional,
    icon: optional ? 'pet' : 'teeth',
  );
}

Widget _wrap(FakeAxoApi api, {ChildDevice device = _device}) {
  return MaterialApp(
    theme: buildAxoTheme(),
    home: ChildScreen(api: api, device: device),
  );
}

void main() {
  testWidgets('groups today tasks into mandatory and optional', (tester) async {
    final today = dayKey(DateTime.now());
    final api = FakeAxoApi(
      states: {'dev1': const DeviceState(points: 31, axoBond: 88)},
      tasks: {
        'dev1': [
          _task('a', 'Brush teeth'),
          _task('b', 'Tidy the room'),
          _task('c', 'Feed the cat', optional: true, points: 2),
        ],
      },
      statuses: {
        'dev1': [
          TaskStatusRow(
            recordId: 'r-a',
            taskId: 'a',
            day: today,
            status: TaskStatus.verified,
            title: 'Brush teeth',
            points: 5,
            icon: 'teeth',
          ),
        ],
      },
      days: {
        'dev1': [
          DayRecord(day: today, completed: 1, total: 3, highlight: 'Good job'),
        ],
      },
    );

    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    expect(find.text('Mandatory'), findsOneWidget);
    expect(find.text('Optional'), findsOneWidget);
    expect(find.text('Brush teeth'), findsOneWidget);
    expect(find.text('Tidy the room'), findsOneWidget);
    expect(find.text('Feed the cat'), findsOneWidget);
    expect(find.text('Verified'), findsOneWidget);
    expect(find.text('Pending'), findsNWidgets(2));
    expect(find.byKey(const Key('child-points')), findsOneWidget);
    expect(find.text('31'), findsOneWidget);
    expect(find.text('Axo is joyful'), findsOneWidget);
    expect(find.textContaining('Today 1/3'), findsOneWidget);

    // The history strip shows the finished day.
    final strip = tester.widget<HistoryStrip>(find.byType(HistoryStrip));
    expect(strip.days, hasLength(1));
    expect(find.text('1/3 done'), findsOneWidget);
    expect(find.text('Bonus day'), findsNothing);
  });

  testWidgets('verifying a task creates the missing status row', (
    tester,
  ) async {
    final today = dayKey(DateTime.now());
    final api = FakeAxoApi(
      tasks: {
        'dev1': [
          _task('a', 'Brush teeth'),
          _task('c', 'Feed the cat', optional: true),
        ],
      },
    );

    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('task-a')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('action-verify')));
    await tester.pumpAndSettle();

    expect(api.createdStatuses, hasLength(1));
    final created = api.createdStatuses.single;
    expect(created.deviceId, 'dev1');
    expect(created.row.taskId, 'a');
    expect(created.row.day, today);
    expect(created.row.status, TaskStatus.pending);
    expect(created.status, TaskStatus.verified);
    expect(find.text('Verified'), findsOneWidget);
  });

  testWidgets('an existing row is updated instead of recreated', (
    tester,
  ) async {
    final today = dayKey(DateTime.now());
    final api = FakeAxoApi(
      tasks: {
        'dev1': [_task('a', 'Brush teeth')],
      },
      statuses: {
        'dev1': [
          TaskStatusRow(
            recordId: 'r-a',
            taskId: 'a',
            day: today,
            status: TaskStatus.pending,
            title: 'Brush teeth',
          ),
        ],
      },
    );

    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('task-a')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('action-ready')));
    await tester.pumpAndSettle();

    expect(api.createdStatuses, isEmpty);
    expect(api.updatedStatuses.single.recordId, 'r-a');
    expect(api.updatedStatuses.single.status, TaskStatus.submitted);
    expect(find.text('Ready'), findsOneWidget);
  });

  testWidgets('tasks are filtered by weekday and day', (tester) async {
    final today = DateTime.now();
    final otherWeekday = today.weekday == 7 ? 1 : today.weekday + 1;
    final api = FakeAxoApi(
      tasks: {
        'dev1': [
          AxoTask(
            recordId: 'rec-today',
            taskId: 'today',
            title: 'Only today',
            todayOnly: true,
            day: dayKey(today),
          ),
          AxoTask(
            recordId: 'rec-yesterday',
            taskId: 'yesterday',
            title: 'Yesterday only',
            todayOnly: true,
            day: dayKey(today.subtract(const Duration(days: 1))),
          ),
          AxoTask(
            recordId: 'rec-other',
            taskId: 'other',
            title: 'Other weekday',
            weekdays: [otherWeekday],
          ),
        ],
      },
    );

    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    expect(find.text('Only today'), findsOneWidget);
    expect(find.text('Yesterday only'), findsNothing);
    expect(find.text('Other weekday'), findsNothing);
  });

  testWidgets('a parent can rename the child the kid app calls Axo', (
    tester,
  ) async {
    final api = FakeAxoApi(
      devices: const [
        ChildDevice(id: 'dev1', name: 'Axo', platform: 'android'),
      ],
    );

    await tester.pumpWidget(
      _wrap(api, device: const ChildDevice(id: 'dev1', name: 'Axo')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Axo'), findsWidgets);

    await tester.tap(find.byKey(const Key('rename-child')));
    await tester.pumpAndSettle();
    expect(find.text('Rename this child'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('child-name-field')), 'Mia');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(api.renamedDeviceId, 'dev1');
    expect(api.renamedTo, 'Mia');
    expect(find.text('Mia'), findsWidgets);
    expect(find.text('Axo'), findsNothing);
  });

  testWidgets('an empty name is refused before it reaches the server', (
    tester,
  ) async {
    final api = FakeAxoApi(
      devices: const [
        ChildDevice(id: 'dev1', name: 'Axo', platform: 'android'),
      ],
    );

    await tester.pumpWidget(
      _wrap(api, device: const ChildDevice(id: 'dev1', name: 'Axo')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('rename-child')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('child-name-field')), '   ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a name.'), findsOneWidget);
    expect(api.renamedTo, isNull);
  });

  testWidgets('a verified task offers no downward status moves', (
    tester,
  ) async {
    // The child's phone merges verified > submitted > pending upwards only,
    // so a send-back or a "ready" here would undo itself on the next sync.
    final api = _statusApi(TaskStatus.verified);
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('task-a')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('action-pending')), findsNothing);
    expect(find.byKey(const Key('action-ready')), findsNothing);
  });

  testWidgets('a submitted task can only move up', (tester) async {
    final api = _statusApi(TaskStatus.submitted);
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('task-a')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('action-pending')), findsNothing);
    expect(find.byKey(const Key('action-ready')), findsNothing);
    expect(find.byKey(const Key('action-verify')), findsOneWidget);
  });

  testWidgets('a pending task can still be marked ready', (tester) async {
    final api = _statusApi(TaskStatus.pending);
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('task-a')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('action-pending')), findsNothing);
    expect(find.byKey(const Key('action-ready')), findsOneWidget);
  });
}

FakeAxoApi _statusApi(TaskStatus status) => FakeAxoApi(
  tasks: {
    'dev1': [_task('a', 'Brush teeth')],
  },
  statuses: {
    'dev1': [
      TaskStatusRow(
        recordId: 'r-a',
        taskId: 'a',
        day: dayKey(DateTime.now()),
        status: status,
        title: 'Brush teeth',
      ),
    ],
  },
);
