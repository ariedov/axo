import 'package:axo_parent/api/axo_api.dart';
import 'package:axo_parent/models.dart';
import 'package:axo_parent/screens/task_editor_screen.dart';
import 'package:axo_parent/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_api.dart';

Widget _wrap(FakeAxoApi api, {AxoTask? task, String? defaultDay}) {
  return MaterialApp(
    theme: buildAxoTheme(),
    home: TaskEditorScreen(
      api: api,
      deviceId: 'dev1',
      task: task,
      defaultDay: defaultDay,
    ),
  );
}

void main() {
  testWidgets('creates a task with the chosen icon and weekdays', (
    tester,
  ) async {
    final api = FakeAxoApi();
    await tester.pumpWidget(_wrap(api));

    await tester.enterText(find.byKey(const Key('task-title')), 'Feed the cat');
    await tester.enterText(find.byKey(const Key('task-points')), '3');
    await tester.tap(find.byKey(const Key('icon-pet')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('task-optional')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('weekday-3')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('save-task')));
    await tester.pumpAndSettle();

    final created = api.createdTasks.single;
    expect(created.deviceId, 'dev1');
    expect(
      RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ).hasMatch(created.taskId),
      isTrue,
    );
    expect(created.draft.title, 'Feed the cat');
    expect(created.draft.points, 3);
    expect(created.draft.icon, 'pet');
    expect(created.draft.optional, isTrue);
    expect(created.draft.weekdays, [3]);
    expect(created.draft.todayOnly, isFalse);
  });

  testWidgets('validates an empty title and bad points', (tester) async {
    final api = FakeAxoApi();
    await tester.pumpWidget(_wrap(api));

    await tester.enterText(find.byKey(const Key('task-points')), 'lots');
    await tester.tap(find.byKey(const Key('save-task')));
    await tester.pump();

    expect(find.text('Give the task a name.'), findsOneWidget);
    expect(find.text('Use a whole number.'), findsOneWidget);
    expect(api.createdTasks, isEmpty);
  });

  testWidgets('edits an existing task', (tester) async {
    final api = FakeAxoApi();
    const task = AxoTask(
      recordId: 'rec-1',
      taskId: 'kid-1',
      title: 'Old title',
      points: 5,
      icon: 'brush',
    );
    await tester.pumpWidget(_wrap(api, task: task));

    expect(find.text('Old title'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('task-title')), 'New title');
    await tester.tap(find.byKey(const Key('save-task')));
    await tester.pumpAndSettle();

    expect(api.updatedTasks.single.recordId, 'rec-1');
    expect(api.updatedTasks.single.draft.title, 'New title');
    expect(api.updatedTasks.single.draft.icon, 'brush');
    expect(api.createdTasks, isEmpty);
  });

  testWidgets('archives after confirming', (tester) async {
    final api = FakeAxoApi();
    const task = AxoTask(
      recordId: 'rec-1',
      taskId: 'kid-1',
      title: 'Old title',
    );
    await tester.pumpWidget(_wrap(api, task: task));

    await tester.tap(find.byKey(const Key('archive-task')));
    await tester.pumpAndSettle();
    expect(find.text('Archive this task?'), findsOneWidget);

    await tester.tap(find.byKey(const Key('confirm-archive')));
    await tester.pumpAndSettle();

    expect(api.archivedTaskIds, ['rec-1']);
  });

  testWidgets('an unknown icon falls back to the star', (tester) async {
    final api = FakeAxoApi();
    await tester.pumpWidget(
      _wrap(
        api,
        task: const AxoTask(
          recordId: 'rec-1',
          taskId: 'kid-1',
          title: 'Weird',
          icon: 'dragon',
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('save-task')));
    await tester.pumpAndSettle();

    expect(api.updatedTasks.single.draft.icon, 'star');
  });

  testWidgets('surfaces a save failure in a snack bar', (tester) async {
    final api = _FailingApi();
    await tester.pumpWidget(_wrap(api));

    await tester.enterText(find.byKey(const Key('task-title')), 'Feed the cat');
    await tester.tap(find.byKey(const Key('save-task')));
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.textContaining('server said no'), findsOneWidget);
  });
}

class _FailingApi extends FakeAxoApi {
  @override
  Future<AxoTask> createTask({
    required String deviceId,
    required String taskId,
    required TaskDraft draft,
  }) async {
    throw const AxoApiException('the server said no');
  }
}
