import 'package:material_ui/material_ui.dart';

import '../api/axo_api.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../util/dates.dart';
import '../util/uuid.dart';
import '../widgets/snacks.dart';
import '../widgets/task_icon.dart';

/// Creates or edits one task of a child device, or archives it.
class TaskEditorScreen extends StatefulWidget {
  const TaskEditorScreen({
    super.key,
    required this.api,
    required this.deviceId,
    this.task,
    this.defaultDay,
  });

  final AxoApi api;
  final String deviceId;

  /// The task being edited; null when adding.
  final AxoTask? task;

  /// `YYYY-MM-DD` for one-off tasks added from a child's screen.
  final String? defaultDay;

  @override
  State<TaskEditorScreen> createState() => _TaskEditorScreenState();
}

class _TaskEditorScreenState extends State<TaskEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _points;
  late String _icon;
  late bool _optional;
  late Set<int> _weekdays;
  bool _busy = false;

  bool get _isEditing => widget.task != null;

  /// A task with no weekdays picked is a one-off for one day — the day it was
  /// made for, kept when it is edited — and every day otherwise.
  bool get _oneOff {
    if (_weekdays.isNotEmpty) return false;
    final task = widget.task;
    if (task != null) return task.todayOnly;
    return widget.defaultDay != null;
  }

  /// The day a one-off task belongs to, or null when it is not one.
  String? get _oneOffDay {
    if (!_oneOff) return null;
    final task = widget.task;
    if (task != null && task.todayOnly) return task.day ?? widget.defaultDay;
    return widget.defaultDay;
  }

  /// `12 груд` / `12 Dec`, or null when the day is unknown.
  String? get _oneOffLabel {
    final date = parseDayKey(_oneOffDay);
    if (date == null) return null;
    return '${date.day} ${S.monthName(date.month)}';
  }

  @override
  void initState() {
    super.initState();
    final task = widget.task;
    _title = TextEditingController(text: task?.title ?? '');
    _points = TextEditingController(text: '${task?.points ?? 5}');
    _icon = TaskIcons.canonical(task?.icon);
    _optional = task?.optional ?? false;
    _weekdays = {...?task?.weekdays};
  }

  @override
  void dispose() {
    _title.dispose();
    _points.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final draft = TaskDraft(
      title: _title.text.trim(),
      points: int.tryParse(_points.text.trim()) ?? 0,
      icon: _icon,
      optional: _optional,
      weekdays: (_weekdays.toList()..sort()),
      todayOnly: _oneOff,
      day: _oneOffDay,
    );
    setState(() => _busy = true);
    try {
      if (_isEditing) {
        final task = widget.task!;
        await widget.api.updateTask(
          recordId: task.recordId,
          deviceId: widget.deviceId,
          draft: draft,
        );
      } else {
        await widget.api.createTask(
          deviceId: widget.deviceId,
          taskId: generateUuidV4(),
          draft: draft,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on AxoApiException catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, S.saveTaskFailed(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _archive() async {
    final task = widget.task;
    if (task == null || _busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(S.archiveQuestion),
        content: Text(S.archiveBody(task.title)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(S.keep),
          ),
          FilledButton(
            key: const Key('confirm-archive'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(S.archive),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.api.archiveTask(task.recordId);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on AxoApiException catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, S.archiveTaskFailed(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? S.editTaskTitle : S.newTaskTitle),
        actions: [
          if (_isEditing)
            IconButton(
              key: const Key('archive-task'),
              tooltip: S.archive,
              onPressed: _busy ? null : _archive,
              icon: const Icon(Icons.archive_outlined),
            ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              TextFormField(
                key: const Key('task-title'),
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: S.titleLabel),
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? S.titleRequired
                    : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                key: const Key('task-points'),
                controller: _points,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: S.pointsLabel,
                  prefixIcon: const Icon(Icons.star_outline_rounded),
                ),
                validator: (value) {
                  final points = int.tryParse(value?.trim() ?? '');
                  if (points == null) return S.wholeNumber;
                  if (points < 0 || points > 100) {
                    return S.pointsRange;
                  }
                  return null;
                },
              ),
              const SizedBox(height: 18),
              Text(
                S.iconLabel,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in TaskIcons.choices.entries)
                    _IconChoice(
                      key: Key('icon-${entry.key}'),
                      icon: entry.value,
                      selected: entry.key == _icon,
                      onTap: () => setState(() => _icon = entry.key),
                    ),
                ],
              ),
              SwitchListTile(
                key: const Key('task-optional'),
                contentPadding: EdgeInsets.zero,
                title: Text(S.optionalTask),
                subtitle: Text(S.optionalHint),
                value: _optional,
                onChanged: (value) => setState(() => _optional = value),
              ),
              const SizedBox(height: 8),
              Text(
                S.daysLabel,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                _oneOffLabel == null
                    ? S.daysHint
                    : S.oneOffOn(_oneOffLabel!),
                key: const Key('days-hint'),
                style: TextStyle(fontSize: 12, color: AxoColors.muted),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var weekday = 1; weekday <= 7; weekday++)
                    FilterChip(
                      key: Key('weekday-$weekday'),
                      label: Text(S.weekdayShort(weekday)),
                      showCheckmark: false,
                      selected: _weekdays.contains(weekday),
                      onSelected: (selected) => setState(() {
                        if (selected) {
                          _weekdays.add(weekday);
                        } else {
                          _weekdays.remove(weekday);
                        }
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              FilledButton(
                key: const Key('save-task'),
                onPressed: _busy ? null : _save,
                child: Text(_isEditing ? S.saveChanges : S.addTaskSave),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IconChoice extends StatelessWidget {
  const _IconChoice({
    super.key,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: selected ? AxoColors.pink : AxoColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? AxoColors.pinkDark : AxoColors.blush,
            width: selected ? 2 : 1.5,
          ),
        ),
        child: Icon(icon, color: AxoColors.ink),
      ),
    );
  }
}
