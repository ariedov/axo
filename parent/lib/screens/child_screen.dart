import 'package:material_ui/material_ui.dart';

import '../api/axo_api.dart';
import '../config.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../util/dates.dart';
import '../util/uuid.dart';
import '../widgets/activity_card.dart';
import '../widgets/day_picker.dart';
import '../widgets/goals_card.dart';
import '../widgets/points_card.dart';
import '../widgets/snacks.dart';
import '../widgets/status_chip.dart';
import '../widgets/strikes_card.dart';
import '../widgets/task_icon.dart';
import 'task_editor_screen.dart';

/// Today at a glance for one child: points, tasks and the last 7 days.
class ChildScreen extends StatefulWidget {
  const ChildScreen({super.key, required this.api, required this.device});

  final AxoApi api;
  final ChildDevice device;

  @override
  State<ChildScreen> createState() => _ChildScreenState();
}

class _ChildScreenState extends State<ChildScreen> {
  final String _today = dayKey(DateTime.now());
  late ChildDevice _device = widget.device;

  /// The day whose tasks are on screen. Today until the parent picks another
  /// one from the history picker; every day back to the first upload works.
  late String _selected = _today;
  bool _dayLoading = false;
  bool _loading = true;
  String? _error;
  DeviceState? _state;
  List<AxoTask> _tasks = const [];
  List<TaskStatusRow> _statuses = const [];
  List<DayRecord> _days = const [];
  List<GamePlay> _plays = const [];
  List<TimerSession> _timers = const [];
  bool _activityFailed = false;
  List<StrikeCommand> _strikeCommands = const [];
  bool _strikesMissing = false;
  bool _strikeBusy = false;
  List<PointCommand> _pointCommands = const [];
  bool _pointsMissing = false;
  bool _pointsBusy = false;
  List<AxoGoal> _goals = const [];
  bool _goalsMissing = false;
  bool _goalsBusy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Games and timer sessions come from their own collections; an older
  /// backend without them must not break the rest of the screen.
  Future<void> _loadActivity() async {
    try {
      final results = await Future.wait([
        widget.api.fetchGamePlays(_device.id),
        widget.api.fetchTimerSessions(_device.id),
      ]);
      if (!mounted) return;
      setState(() {
        _plays = results[0] as List<GamePlay>;
        _timers = results[1] as List<TimerSession>;
        _activityFailed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _plays = const [];
        _timers = const [];
        _activityFailed = true;
      });
    }
  }

  /// Strike commands are a newer collection; a backend without it hides the
  /// whole card rather than offering buttons that cannot work.
  Future<void> _loadStrikes() async {
    try {
      final commands = await widget.api.fetchStrikeCommands(_device.id);
      if (!mounted) return;
      setState(() {
        _strikeCommands = commands;
        _strikesMissing = false;
      });
    } on AxoApiException catch (error) {
      if (!mounted) return;
      if (!error.isMissing) return;
      setState(() {
        _strikeCommands = const [];
        _strikesMissing = true;
      });
    }
  }

  /// Point commands are a newer collection; an older backend hides the card
  /// instead of offering buttons that cannot work.
  Future<void> _loadPointCommands() async {
    try {
      final commands = await widget.api.fetchPointCommands(_device.id);
      if (!mounted) return;
      setState(() {
        _pointCommands = commands;
        _pointsMissing = false;
      });
    } on AxoApiException catch (error) {
      if (!mounted) return;
      if (!error.isMissing) return;
      setState(() {
        _pointCommands = const [];
        _pointsMissing = true;
      });
    }
  }

  Future<void> _loadGoals() async {
    try {
      final goals = await widget.api.fetchGoals(_device.id);
      if (!mounted) return;
      setState(() {
        _goals = goals;
        _goalsMissing = false;
      });
    } on AxoApiException catch (error) {
      if (!mounted) return;
      if (!error.isMissing) return;
      setState(() {
        _goals = const [];
        _goalsMissing = true;
      });
    }
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final results = await Future.wait([
        widget.api.fetchDeviceState(_device.id),
        widget.api.fetchTasks(_device.id),
        widget.api.fetchStatuses(_device.id, _selected),
        widget.api.fetchDays(_device.id),
      ]);
      if (!mounted) return;
      setState(() {
        _state = results[0] as DeviceState?;
        _tasks = results[1] as List<AxoTask>;
        _statuses = results[2] as List<TaskStatusRow>;
        _days = results[3] as List<DayRecord>;
        _loading = false;
      });
      await _loadActivity();
      await _loadStrikes();
      await _loadPointCommands();
      await _loadGoals();
    } on AxoApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = S.apiError(error);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = S.loadChildFailed(_device.name, error);
      });
    }
  }

  /// Shows another day, however far back. The day's tasks come from the
  /// server as recorded; an empty day is a legitimate answer, not an error.
  Future<void> _selectDay(String day) async {
    if (day == _selected) return;
    setState(() {
      _selected = day;
      _dayLoading = true;
      _statuses = const [];
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.api.fetchStatuses(_device.id, day),
        widget.api.fetchDay(_device.id, day),
      ]);
      if (!mounted || _selected != day) return;
      final record = results[1] as DayRecord?;
      setState(() {
        _statuses = results[0] as List<TaskStatusRow>;
        _dayLoading = false;
        if (record != null && !_days.any((d) => d.day == record.day)) {
          _days = [..._days, record]..sort((a, b) => b.day.compareTo(a.day));
        }
      });
    } on AxoApiException catch (error) {
      if (!mounted || _selected != day) return;
      setState(() {
        _dayLoading = false;
        _error = S.apiError(error);
      });
    } catch (error) {
      if (!mounted || _selected != day) return;
      setState(() {
        _dayLoading = false;
        _error = S.loadChildFailed(_device.name, error);
      });
    }
  }

  /// Any date, not just days that have a record: the parent may want to look
  /// at a day the child never uploaded and mark a task done there.
  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: parseDayKey(_selected) ?? DateTime.now(),
      firstDate: _earliestDay(),
      lastDate: parseDayKey(_today) ?? DateTime.now(),
      helpText: S.pickDay,
    );
    if (picked == null) return;
    await _selectDay(dayKey(picked));
  }

  /// The child's first recorded day, so the calendar reaches all the way back.
  DateTime _earliestDay() {
    final today = parseDayKey(_today) ?? DateTime.now();
    DateTime? earliest;
    for (final day in _days) {
      final date = day.date;
      if (date == null) continue;
      if (earliest == null || date.isBefore(earliest)) earliest = date;
    }
    return earliest ?? today.subtract(const Duration(days: 730));
  }

  /// What the picker lists: every day the server has, plus today and the
  /// selected day when they have no record yet.
  List<DayRecord> get _pickerDays {
    final byDay = {for (final day in _days) day.day: day};
    byDay.putIfAbsent(_today, () => DayRecord(day: _today));
    if (_selected != _today) {
      byDay.putIfAbsent(_selected, () => DayRecord(day: _selected));
    }
    return byDay.values.toList()..sort((a, b) => b.day.compareTo(a.day));
  }

  /// The selected day's rows, in the order the tasks were set up.
  ///
  /// A row belongs to a day only when its task is due then. The phone records a
  /// status for every recurring task every day, so taking the rows as they come
  /// would put a Monday-only task on every day. A task the list no longer has
  /// (deleted on the phone) keeps the rows it was recorded with, and today also
  /// gets computed pending rows for tasks the child has not reported yet.
  List<TaskStatusRow> get _dayRows {
    final date = parseDayKey(_selected) ?? DateTime.now();
    final known = {for (final task in _tasks) task.taskId};
    final recorded = {for (final row in _statuses) row.taskId: row};
    final rows = <TaskStatusRow>[];
    for (final task in _tasks) {
      if (!task.isDueOn(date)) continue;
      final row = recorded[task.taskId];
      if (row != null) {
        rows.add(row);
      } else if (_selected == _today) {
        rows.add(TaskStatusRow.expected(task, _selected));
      }
    }
    for (final row in _statuses) {
      if (!known.contains(row.taskId)) rows.add(row);
    }
    return rows;
  }

  AxoTask? _taskFor(String taskId) {
    for (final task in _tasks) {
      if (task.taskId == taskId) return task;
    }
    return null;
  }

  Future<void> _changeStatus(TaskStatusRow row, TaskStatus status) async {
    try {
      final saved = row.isRemote
          ? await widget.api.updateStatus(
              recordId: row.recordId!,
              status: status,
            )
          : await widget.api.createStatus(
              deviceId: _device.id,
              row: row,
              status: status,
            );
      if (!mounted) return;
      setState(() {
        _statuses = [
          for (final existing in _statuses)
            if (existing.taskId == saved.taskId) saved else existing,
          if (!_statuses.any((r) => r.taskId == saved.taskId)) saved,
        ];
      });
      showInfoSnack(context, S.statusChanged(row.title, status));
    } on AxoApiException catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, S.updateFailed(row.title, error));
    }
  }

  Future<void> _openTaskActions(TaskStatusRow row) async {
    final task = _taskFor(row.taskId);
    final action = await showModalBottomSheet<_TaskAction>(
      context: context,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: TaskGlyph(row.icon, size: 22),
                title: Text(row.title),
                subtitle: Text(S.pointsLine(row.points, row.status)),
              ),
              const Divider(height: 1),
              ListTile(
                key: const Key('action-verify'),
                leading: const Icon(
                  Icons.verified_rounded,
                  color: AxoColors.mintDark,
                ),
                title: Text(S.markVerified),
                enabled: row.status != TaskStatus.verified,
                onTap: () => Navigator.of(context).pop(_TaskAction.verify),
              ),
              // Only upward moves are offered. The child's phone keeps its own
              // undo and merges a parent's row upwards only, so a send-back
              // here would be ignored on the next sync.
              if (row.status == TaskStatus.pending)
                ListTile(
                  key: const Key('action-ready'),
                  leading: const Icon(Icons.flag_rounded, color: AxoColors.ink),
                  title: Text(S.markReady),
                  onTap: () => Navigator.of(context).pop(_TaskAction.ready),
                ),
              if (task != null)
                ListTile(
                  key: const Key('action-edit'),
                  leading: const Icon(Icons.edit_rounded),
                  title: Text(S.editTask),
                  onTap: () => Navigator.of(context).pop(_TaskAction.edit),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case _TaskAction.verify:
        await _changeStatus(row, TaskStatus.verified);
      case _TaskAction.ready:
        await _changeStatus(row, TaskStatus.submitted);
      case _TaskAction.edit:
        if (task != null) await _editTask(task);
    }
  }

  Future<void> _editTask(AxoTask task) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            TaskEditorScreen(api: widget.api, deviceId: _device.id, task: task),
      ),
    );
    if (changed == true) await _load();
  }

  /// The kid app reports itself as "Axo", so the parent gets to name the child
  /// however the household calls them.
  Future<void> _rename() async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _RenameDialog(initial: _device.name),
    );
    if (name == null || !mounted) return;
    if (name == _device.name) return;
    try {
      final renamed = await widget.api.renameDevice(
        deviceId: _device.id,
        name: name,
      );
      if (!mounted) return;
      setState(() => _device = renamed);
      showInfoSnack(context, S.renamed(renamed.name));
    } on AxoApiException catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, S.renameFailed(error));
    }
  }

  /// Cuts the link from this side. The child's history stays, so the parent
  /// keeps the record; the phone simply cannot send anything any more.
  Future<void> _unlink() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(S.unlinkChildTitle),
        content: Text(S.unlinkChildBody(_device.name)),
        actions: [
          TextButton(
            key: const Key('unlink-child-cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(S.cancel),
          ),
          FilledButton(
            key: const Key('unlink-child-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(S.unlinkChildConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final unlinked = await widget.api.unlinkDevice(_device.id);
      if (!mounted) return;
      // The child drops out of the list, so this screen has nothing left to
      // show: go back and let the list say what happened.
      Navigator.of(context).pop(unlinked.name);
    } on AxoApiException catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, S.unlinkFailed(error));
    }
  }

  Future<void> _addTask() async {
    if (_loading) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => TaskEditorScreen(
          api: widget.api,
          deviceId: _device.id,
          defaultDay: _selected,
        ),
      ),
    );
    if (changed == true) await _load();
  }

  /// One strike from a parent: queued on the server, applied by the phone.
  Future<void> _addStrike() async {
    if (_strikeBusy) return;
    final confirmed = await _confirmStrike(
      title: S.addStrikeQuestion,
      body: S.addStrikeBody,
      confirm: S.addStrike,
    );
    if (confirmed != true) return;
    await _queueStrike(() => widget.api.giveStrike(_device.id), S.strikeQueued);
  }

  Future<void> _clearStrikes() async {
    if (_strikeBusy) return;
    final confirmed = await _confirmStrike(
      title: S.clearStrikesQuestion,
      body: S.clearStrikesBody,
      confirm: S.clearStrikes,
    );
    if (confirmed != true) return;
    await _queueStrike(
      () => widget.api.forgiveStrikes(_device.id),
      S.strikesCleared,
    );
  }

  Future<void> _queueStrike(
    Future<StrikeCommand> Function() send,
    String done,
  ) async {
    setState(() => _strikeBusy = true);
    try {
      final command = await send();
      if (!mounted) return;
      setState(() {
        _strikeCommands = [command, ..._strikeCommands];
        _strikeBusy = false;
      });
      showInfoSnack(context, done);
    } on AxoApiException catch (error) {
      if (!mounted) return;
      setState(() => _strikeBusy = false);
      showErrorSnack(context, error);
    } catch (error) {
      if (!mounted) return;
      setState(() => _strikeBusy = false);
      showErrorSnack(context, S.strikeFailed(error));
    }
  }

  /// Queues a point award or retraction with a reason; the child's phone
  /// applies it and reports back whether it landed.
  Future<void> _adjustPoints({required bool award}) async {
    if (_pointsBusy) return;
    final entry = await showPointAdjustDialog(context, award: award);
    if (entry == null || !mounted) return;
    setState(() => _pointsBusy = true);
    try {
      final command = await widget.api.adjustPoints(
        deviceId: _device.id,
        delta: award ? entry.amount : -entry.amount,
        title: entry.title,
      );
      if (!mounted) return;
      setState(() {
        _pointCommands = [command, ..._pointCommands];
        _pointsBusy = false;
      });
      showInfoSnack(
        context,
        award ? S.pointsAwardQueued : S.pointsRetractQueued,
      );
    } on AxoApiException catch (error) {
      if (!mounted) return;
      setState(() => _pointsBusy = false);
      showErrorSnack(context, error);
    } catch (error) {
      if (!mounted) return;
      setState(() => _pointsBusy = false);
      showErrorSnack(context, S.pointsFailed(error));
    }
  }

  Future<void> _addGoal() async {
    if (_goalsBusy) return;
    final result = await showGoalEditorDialog(context);
    final draft = result?.draft;
    if (draft == null || !mounted) return;
    setState(() => _goalsBusy = true);
    try {
      final saved = await widget.api.createGoal(
        deviceId: _device.id,
        goalId: generateUuidV4(),
        draft: draft,
      );
      if (!mounted) return;
      setState(() {
        _goals = [..._goals, saved];
        _goalsBusy = false;
      });
      showInfoSnack(context, S.goalSaved(saved.title));
    } on AxoApiException catch (error) {
      if (!mounted) return;
      setState(() => _goalsBusy = false);
      showErrorSnack(context, error);
    } catch (error) {
      if (!mounted) return;
      setState(() => _goalsBusy = false);
      showErrorSnack(context, S.saveGoalFailed(error));
    }
  }

  Future<void> _editGoal(AxoGoal goal) async {
    if (_goalsBusy) return;
    final result = await showGoalEditorDialog(context, existing: goal);
    if (result == null || !mounted) return;
    if (result.remove) {
      setState(() => _goalsBusy = true);
      try {
        await widget.api.archiveGoal(goal.recordId);
        if (!mounted) return;
        setState(() {
          _goals = [
            for (final existing in _goals)
              if (existing.recordId != goal.recordId) existing,
          ];
          _goalsBusy = false;
        });
        showInfoSnack(context, S.goalArchived(goal.title));
      } on AxoApiException catch (error) {
        if (!mounted) return;
        setState(() => _goalsBusy = false);
        showErrorSnack(context, error);
      } catch (error) {
        if (!mounted) return;
        setState(() => _goalsBusy = false);
        showErrorSnack(context, S.saveGoalFailed(error));
      }
      return;
    }
    final draft = result.draft;
    if (draft == null) return;
    // Saving the editor without touching anything is a no-op: do not send a
    // write or a parent event to the backend for unchanged goal content.
    if (draft.title == goal.title &&
        draft.cost == goal.cost &&
        TaskIcons.canonical(draft.icon) == TaskIcons.canonical(goal.icon)) {
      return;
    }
    setState(() => _goalsBusy = true);
    try {
      final saved = await widget.api.updateGoal(
        recordId: goal.recordId,
        draft: draft,
      );
      if (!mounted) return;
      setState(() {
        _goals = [
          for (final existing in _goals)
            if (existing.recordId == goal.recordId) saved else existing,
        ];
        _goalsBusy = false;
      });
      showInfoSnack(context, S.goalSaved(saved.title));
    } on AxoApiException catch (error) {
      if (!mounted) return;
      setState(() => _goalsBusy = false);
      showErrorSnack(context, error);
    } catch (error) {
      if (!mounted) return;
      setState(() => _goalsBusy = false);
      showErrorSnack(context, S.saveGoalFailed(error));
    }
  }

  Future<void> _markGoalRedeemed(AxoGoal goal) async {
    if (_goalsBusy || goal.isCompleted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(S.redeemGoalQuestion),
        content: Text(S.redeemGoalBody(goal.title)),
        actions: [
          TextButton(
            key: const Key('goal-redeem-cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(S.cancel),
          ),
          FilledButton(
            key: const Key('goal-redeem-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(S.markGoalRedeemed),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _goalsBusy = true);
    try {
      final saved = await widget.api.markGoalRedeemed(recordId: goal.recordId);
      if (!mounted) return;
      setState(() {
        _goals = [
          for (final existing in _goals)
            if (existing.recordId == goal.recordId) saved else existing,
        ];
        _goalsBusy = false;
      });
      await _loadPointCommands();
      if (!mounted) return;
      showInfoSnack(context, S.goalMarkedRedeemed(saved.title));
    } on AxoApiException catch (error) {
      if (!mounted) return;
      setState(() => _goalsBusy = false);
      showErrorSnack(context, error);
    } catch (error) {
      if (!mounted) return;
      setState(() => _goalsBusy = false);
      showErrorSnack(context, S.redeemGoalFailed(error));
    }
  }

  Future<bool?> _confirmStrike({
    required String title,
    required String body,
    required String confirm,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(S.cancel),
          ),
          FilledButton(
            key: const Key('strike-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(confirm),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _dayRows;
    final mandatory = [
      for (final row in rows)
        if (!row.optional) row,
    ];
    final optional = [
      for (final row in rows)
        if (row.optional) row,
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(_device.name),
        actions: [
          IconButton(
            key: const Key('rename-child'),
            tooltip: S.renameChild,
            onPressed: _rename,
            icon: const Icon(Icons.drive_file_rename_outline_rounded),
          ),
          IconButton(
            key: const Key('add-task'),
            tooltip: S.addTask,
            onPressed: _addTask,
            icon: const Icon(Icons.add_circle_outline_rounded),
          ),
          if (!_device.isUnlinked)
            PopupMenuButton<String>(
              key: const Key('child-menu'),
              tooltip: S.childMenu,
              onSelected: (value) {
                if (value == 'unlink') _unlink();
              },
              itemBuilder: (context) => [
                PopupMenuItem<String>(
                  key: const Key('unlink-child'),
                  value: 'unlink',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.link_off_rounded, size: 18),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          S.unlinkChild,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            _Header(
              device: _device,
              state: _state,
              day: _days.where((day) => day.day == _selected).firstOrNull,
              isToday: _selected == _today,
            ),
            if (_selected != _today) ...[
              const SizedBox(height: 12),
              _DayBar(day: _selected, onToday: () => _selectDay(_today)),
            ],
            if (_error != null) ...[
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(_error!),
                ),
              ),
            ],
            const SizedBox(height: 20),
            if (_loading || _dayLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              _Section(
                title: S.mandatory,
                emptyText: _selected == _today
                    ? S.nothingMandatory
                    : S.noTasksThatDay,
                rows: mandatory,
                onTap: _openTaskActions,
              ),
              const SizedBox(height: 20),
              _Section(
                title: S.optional,
                emptyText: _selected == _today
                    ? S.noOptionalTasks
                    : S.noTasksThatDay,
                rows: optional,
                onTap: _openTaskActions,
              ),
              if (!_strikesMissing) ...[
                const SizedBox(height: 22),
                StrikesCard(
                  count: _state?.strikes ?? 0,
                  threshold: axoStrikeThreshold,
                  penaltyPoints: _state?.penaltyPoints,
                  strikeDay: _state?.strikeDay,
                  commands: _strikeCommands,
                  busy: _strikeBusy,
                  onAdd: _addStrike,
                  onClear: _clearStrikes,
                ),
              ],
              if (!_goalsMissing) ...[
                const SizedBox(height: 22),
                GoalsCard(
                  goals: _goals,
                  points: _state?.points,
                  busy: _goalsBusy,
                  onAdd: _addGoal,
                  onEdit: _editGoal,
                  onRedeem: _markGoalRedeemed,
                ),
              ],
              if (!_pointsMissing) ...[
                const SizedBox(height: 22),
                PointsCard(
                  balance: _state?.points,
                  commands: _pointCommands,
                  busy: _pointsBusy,
                  onAward: () => _adjustPoints(award: true),
                  onRetract: () => _adjustPoints(award: false),
                ),
              ],
              if (!_activityFailed) ...[
                const SizedBox(height: 26),
                Text(
                  S.activity,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                ActivityCard(plays: _plays, timers: _timers, today: _selected),
                const SizedBox(height: 26),
                Text(
                  S.goodThings,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                GoodThingsCard(days: _days),
              ],
              const SizedBox(height: 28),
              Text(
                S.history,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              DayPicker(
                days: _pickerDays,
                selected: _selected,
                today: _today,
                onSelect: _selectDay,
                onPickDate: _pickDate,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum _TaskAction { verify, ready, edit }

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.emptyText,
    required this.rows,
    required this.onTap,
  });

  final String title;
  final String emptyText;
  final List<TaskStatusRow> rows;
  final ValueChanged<TaskStatusRow> onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        if (rows.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                emptyText,
                style: const TextStyle(color: AxoColors.muted),
              ),
            ),
          )
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var index = 0; index < rows.length; index++) ...[
                  if (index > 0) const Divider(height: 1),
                  _TaskTile(row: rows[index], onTap: () => onTap(rows[index])),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({required this.row, required this.onTap});

  final TaskStatusRow row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: Key('task-${row.taskId}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            TaskGlyph(row.icon, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                row.title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              S.pointsShort(row.points),
              style: const TextStyle(fontSize: 13, color: AxoColors.muted),
            ),
            const SizedBox(width: 10),
            StatusChip(row.status),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.device,
    this.state,
    this.day,
    this.isToday = true,
  });

  final ChildDevice device;
  final DeviceState? state;

  /// The record of the day being shown, null when it has none yet.
  final DayRecord? day;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final points = state?.points ?? 0;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AxoColors.pink, AxoColors.blush],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PlatformGlyph(device),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      device.name,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AxoColors.ink,
                      ),
                    ),
                    Text(
                      S.platformLabel(device.platform),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AxoColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  const Icon(
                    Icons.star_rounded,
                    size: 26,
                    color: AxoColors.ink,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '$points',
                    key: const Key('child-points'),
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: AxoColors.ink,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            children: [
              if (device.isUnlinked)
                _HeaderPill(
                  key: const Key('child-unlinked'),
                  icon: Icons.link_off_rounded,
                  label: S.unlinkedBadge,
                ),
              if (state != null)
                _HeaderPill(
                  icon: Icons.favorite_rounded,
                  label: S.moodLine(state!.axoBond),
                ),
              if (state?.axoBond != null)
                _HeaderPill(
                  icon: Icons.link_rounded,
                  label: S.bond(state!.axoBond!),
                ),
              if (day != null)
                _HeaderPill(
                  icon: Icons.task_alt_rounded,
                  label: isToday
                      ? S.todayProgress(day!.completed, day!.total)
                      : S.dayProgress(day!.day, day!.completed, day!.total),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Says which past day is on screen and offers the way back to today.
class _DayBar extends StatelessWidget {
  const _DayBar({required this.day, required this.onToday});

  final String day;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AxoColors.blush,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.history_rounded, size: 18, color: AxoColors.ink),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              S.dayTitle(day),
              key: const Key('shown-day'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          TextButton(
            key: const Key('back-to-today'),
            onPressed: onToday,
            child: Text(S.todayWord),
          ),
        ],
      ),
    );
  }
}

class _HeaderPill extends StatelessWidget {
  const _HeaderPill({required this.icon, required this.label, super.key});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AxoColors.ink),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AxoColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}

/// Asks for the household's name for one child.
class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.initial});

  final String initial;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(() => _error = S.nameRequired);
      return;
    }
    if (name.length > 60) {
      setState(() => _error = S.nameTooLong);
      return;
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(S.renameChild),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            S.renameChildBody,
            style: const TextStyle(fontSize: 13, color: AxoColors.muted),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('child-name-field'),
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.done,
            maxLength: 60,
            decoration: InputDecoration(
              labelText: S.childName,
              errorText: _error,
              counterText: '',
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(S.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(S.save)),
      ],
    );
  }
}
