import 'package:axo_parent/api/axo_api.dart';
import 'package:axo_parent/models.dart';
import 'package:axo_parent/screens/child_screen.dart';
import 'package:axo_parent/theme.dart';
import 'package:axo_parent/util/dates.dart';
import 'package:axo_parent/widgets/day_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_api.dart';

const _device = ChildDevice(id: 'dev1', name: 'Mia', platform: 'android');

AxoTask _task(
  String id,
  String title, {
  bool optional = false,
  int points = 5,
  List<int> weekdays = const [],
  bool todayOnly = false,
  String? day,
}) {
  return AxoTask(
    recordId: 'rec-$id',
    taskId: id,
    title: title,
    points: points,
    optional: optional,
    icon: optional ? 'pet' : 'teeth',
    weekdays: weekdays,
    todayOnly: todayOnly,
    day: day,
  );
}

/// Calendar days back, not 24-hour steps: `Duration(days:)` across a DST
/// boundary lands on the neighbouring date.
String _dayBack(int days, [DateTime? from]) {
  final now = from ?? DateTime.now();
  return dayKey(DateTime(now.year, now.month, now.day - days));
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

    // The history picker sits at the bottom of the page.
    await tester.scrollUntilVisible(
      find.byKey(const Key('pick-day')),
      300,
    );
    await tester.pumpAndSettle();
    final picker = tester.widget<DayPicker>(find.byType(DayPicker));
    expect(picker.days.map((day) => day.day), contains(today));
    expect(picker.days, hasLength(1));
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
            day: _dayBack(1),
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

  testWidgets('a task that is not due today stays out of today list', (
    tester,
  ) async {
    final now = DateTime.now();
    final otherDay = now.weekday == DateTime.sunday
        ? DateTime.monday
        : now.weekday + 1;
    final api = FakeAxoApi(
      tasks: {
        'dev1': [
          _task('a', 'Brush teeth', weekdays: [otherDay]),
        ],
      },
      // The phone records a status for every recurring task every day.
      statuses: {
        'dev1': [
          TaskStatusRow(
            recordId: 'r-a',
            taskId: 'a',
            day: dayKey(now),
            status: TaskStatus.pending,
            title: 'Brush teeth',
          ),
        ],
      },
    );

    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    expect(find.text('Brush teeth'), findsNothing);
    expect(find.text('Nothing mandatory today.'), findsOneWidget);
  });

  testWidgets('a one-off task for another day stays out of today list', (
    tester,
  ) async {
    final api = FakeAxoApi(
      tasks: {
        'dev1': [
          _task('a', 'Pack the bag', todayOnly: true, day: _dayBack(3)),
        ],
      },
      statuses: {
        'dev1': [
          TaskStatusRow(
            recordId: 'r-a',
            taskId: 'a',
            day: dayKey(DateTime.now()),
            status: TaskStatus.pending,
            title: 'Pack the bag',
          ),
        ],
      },
    );

    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    expect(find.text('Pack the bag'), findsNothing);
  });

  testWidgets('a past day only lists tasks that were due that day', (
    tester,
  ) async {
    final past = _dayBack(84);
    final pastDate = parseDayKey(past)!;
    final otherDay = pastDate.weekday == DateTime.sunday
        ? DateTime.monday
        : pastDate.weekday + 1;
    final api = FakeAxoApi(
      tasks: {
        'dev1': [
          _task('due', 'Brush teeth', weekdays: [pastDate.weekday]),
          _task('off', 'Water plants', weekdays: [otherDay]),
        ],
      },
      statuses: {
        'dev1': [
          TaskStatusRow(
            recordId: 'r-due',
            taskId: 'due',
            day: past,
            status: TaskStatus.pending,
            title: 'Brush teeth',
          ),
          TaskStatusRow(
            recordId: 'r-off',
            taskId: 'off',
            day: past,
            status: TaskStatus.pending,
            title: 'Water plants',
          ),
        ],
      },
      days: {
        'dev1': [DayRecord(day: past, completed: 1, total: 2)],
      },
    );

    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();
    await _openPicker(tester);
    await tester.tap(find.byKey(Key('day-$past')));
    await tester.pumpAndSettle();
    await _scrollToTasks(tester);

    expect(find.text('Brush teeth'), findsOneWidget);
    expect(find.text('Water plants'), findsNothing);
  });

  testWidgets('editing a one-off task keeps it on its own day', (tester) async {
    final today = dayKey(DateTime.now());
    final api = FakeAxoApi(
      tasks: {
        'dev1': [_task('a', 'Pack the bag', todayOnly: true, day: today)],
      },
    );
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('task-a')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('action-edit')));
    await tester.pumpAndSettle();

    // The editor says the task is a one-off, not an every-day one.
    expect(find.textContaining('A one-off task for'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('task-points')), '9');
    await tester.tap(find.byKey(const Key('save-task')));
    await tester.pumpAndSettle();

    final draft = api.updatedTasks.single.draft;
    expect(draft.points, 9);
    expect(draft.todayOnly, isTrue);
    expect(draft.day, today);
  });

  testWidgets('picking weekdays turns a one-off back into a repeating task', (
    tester,
  ) async {
    final today = dayKey(DateTime.now());
    final api = FakeAxoApi(
      tasks: {
        'dev1': [_task('a', 'Pack the bag', todayOnly: true, day: today)],
      },
    );
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('task-a')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('action-edit')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('weekday-3')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save-task')));
    await tester.pumpAndSettle();

    final draft = api.updatedTasks.single.draft;
    expect(draft.todayOnly, isFalse);
    expect(draft.weekdays, [DateTime.wednesday]);
  });

  testWidgets('a past day shows its own tasks and can be verified there', (
    tester,
  ) async {
    final today = dayKey(DateTime.now());
    final past = _dayBack(84);
    final api = _historyApi();
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    expect(find.text('Brush teeth'), findsOneWidget);
    expect(find.text('September task'), findsNothing);

    await _openPicker(tester);
    await tester.tap(find.byKey(Key('day-$past')));
    await tester.pumpAndSettle();
    await _scrollToTasks(tester);

    // Only the chosen day's rows, and the header says which day it is.
    expect(find.text('September task'), findsOneWidget);
    expect(find.text('Brush teeth'), findsNothing);
    expect(find.byKey(const Key('shown-day')), findsOneWidget);

    await tester.tap(find.byKey(const Key('task-old')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('action-verify')));
    await tester.pumpAndSettle();

    expect(api.updatedStatuses.single.recordId, 'r-old');
    expect(api.updatedStatuses.single.status, TaskStatus.verified);

    // And back to today.
    await tester.tap(find.byKey(const Key('back-to-today')));
    await tester.pumpAndSettle();
    expect(find.text('Brush teeth'), findsOneWidget);
    expect(find.text(today), findsNothing);
  });

  testWidgets('the picker keeps every day, however far back', (tester) async {
    final api = _historyApi();
    final extra = [
      for (var index = 1; index <= 60; index++)
        DayRecord(
          day: _dayBack(index),
          completed: index % 3,
          total: 3,
        ),
    ];
    api.days = {
      'dev1': [...api.days['dev1']!, ...extra],
    };

    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();
    await _openPicker(tester);

    final picker = tester.widget<DayPicker>(find.byType(DayPicker));
    // 61 past days plus today, not a cap of 7 or 30.
    expect(picker.days, hasLength(62));
    expect(picker.days.map((day) => day.day), contains(extra.last.day));
  });

  testWidgets('a recorded day without tasks says so on the day itself', (
    tester,
  ) async {
    final past = _dayBack(84);
    final api = FakeAxoApi(
      tasks: {
        'dev1': [_task('a', 'Brush teeth')],
      },
      statuses: {'dev1': const []},
      days: {
        'dev1': [
          DayRecord(day: dayKey(DateTime.now()), completed: 0, total: 1),
          DayRecord(day: past, completed: 0, total: 0, bonus: true),
        ],
      },
    );
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();
    await _openPicker(tester);

    await tester.tap(find.byKey(Key('day-$past')));
    await tester.pumpAndSettle();
    await _scrollToTasks(tester);

    expect(find.text('No tasks on this day.'), findsWidgets);
  });

  testWidgets('the calendar opens for any date back to the first day', (
    tester,
  ) async {
    final api = _historyApi();
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();
    await _openPicker(tester);

    await tester.tap(find.byKey(const Key('pick-day')));
    await tester.pumpAndSettle();

    expect(find.byType(DatePickerDialog), findsOneWidget);
  });

  testWidgets('unlinking asks first and can be cancelled', (tester) async {
    final api = FakeAxoApi(
      devices: const [ChildDevice(id: 'dev1', name: 'Mia', platform: 'android')],
    );
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('child-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('unlink-child')));
    await tester.pumpAndSettle();

    // The warning says what is lost and what is kept.
    expect(find.text('Unlink this child?'), findsOneWidget);
    expect(find.textContaining('will stop sending data'), findsOneWidget);
    expect(find.textContaining('already stored stays'), findsOneWidget);

    await tester.tap(find.byKey(const Key('unlink-child-cancel')));
    await tester.pumpAndSettle();

    expect(api.unlinkedDeviceIds, isEmpty);
    expect(find.byKey(const Key('child-menu')), findsOneWidget);
  });

  testWidgets('confirming unlinks the child and goes back to the list', (
    tester,
  ) async {
    final api = FakeAxoApi(
      devices: const [ChildDevice(id: 'dev1', name: 'Mia', platform: 'android')],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAxoTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const Key('open-child'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        ChildScreen(api: api, device: api.devices.single),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-child')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('child-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('unlink-child')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('unlink-child-confirm')));
    await tester.pumpAndSettle();

    expect(api.unlinkedDeviceIds, ['dev1']);
    // The child is out of the list, so its screen closes instead of sitting
    // there half alive.
    expect(find.byKey(const Key('open-child')), findsOneWidget);
    expect(find.byKey(const Key('child-menu')), findsNothing);
    expect(find.byKey(const Key('child-unlinked')), findsNothing);
  });

  testWidgets('an unlinked child says so and keeps its history', (
    tester,
  ) async {
    final api = FakeAxoApi(
      devices: const [ChildDevice(id: 'dev1', name: 'Mia', platform: 'android')],
    );
    await tester.pumpWidget(
      _wrap(
        api,
        device: ChildDevice(
          id: 'dev1',
          name: 'Mia',
          platform: 'android',
          unlinkedAt: DateTime.utc(2026, 12, 12, 20, 30),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('child-unlinked')), findsOneWidget);
    expect(find.byKey(const Key('child-menu')), findsNothing);
  });

  testWidgets('a refused unlink leaves the child linked', (tester) async {
    final api = FakeAxoApi(
      devices: const [ChildDevice(id: 'dev1', name: 'Mia', platform: 'android')],
    )..unlinkError = const AxoApiException('Axo server: no such child');
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('child-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('unlink-child')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('unlink-child-confirm')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('child-unlinked')), findsNothing);
    expect(find.byKey(const Key('child-menu')), findsOneWidget);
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

// --- History: any past day, with its own tasks and verifications ------------

FakeAxoApi _historyApi() {
  final today = dayKey(DateTime.now());
  final past = _dayBack(84);
  return FakeAxoApi(
    states: {'dev1': const DeviceState(points: 12)},
    tasks: {
      'dev1': [_task('a', 'Brush teeth')],
    },
    statuses: {
      'dev1': [
        TaskStatusRow(
          recordId: 'r-today',
          taskId: 'a',
          day: today,
          status: TaskStatus.pending,
          title: 'Brush teeth',
        ),
        TaskStatusRow(
          recordId: 'r-old',
          taskId: 'old',
          day: past,
          status: TaskStatus.pending,
          title: 'September task',
          icon: 'book',
        ),
      ],
    },
    days: {
      'dev1': [
        DayRecord(day: today, completed: 1, total: 1),
        DayRecord(day: past, completed: 1, total: 2, highlight: 'Said thanks'),
      ],
    },
  );
}

Future<void> _openPicker(WidgetTester tester) async {
  await tester.scrollUntilVisible(find.byKey(const Key('pick-day')), 300);
  await tester.pumpAndSettle();
}

/// After picking a day from the bottom, the page is still scrolled down; the
/// day's task list lives at the top.
Future<void> _scrollToTasks(WidgetTester tester) async {
  await tester.dragUntilVisible(
    find.byKey(const Key('shown-day')),
    find.byType(ListView).first,
    const Offset(0, 300),
  );
  await tester.pumpAndSettle();
}
