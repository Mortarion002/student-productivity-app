import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/model/models.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/util/dates.dart';
import '../../ui/widgets.dart';
import 'planner_logic.dart';

class TaskEditorScreen extends ConsumerStatefulWidget {
  const TaskEditorScreen({super.key, this.taskId});

  final String? taskId;

  @override
  ConsumerState<TaskEditorScreen> createState() => _TaskEditorScreenState();
}

class _TaskEditorScreenState extends ConsumerState<TaskEditorScreen> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _course = TextEditingController();
  DateTime? _due;
  Priority _priority = Priority.medium;
  TaskStatus _status = TaskStatus.todo;
  Task? _original;
  late bool _loading = widget.taskId != null;
  final _titleFocus = FocusNode();
  bool _missing = false;
  bool _saving = false;

  bool get _isNew => widget.taskId == null;

  @override
  void initState() {
    super.initState();
    _title.addListener(() => setState(() {}));
    _load();
  }

  Future<void> _load() async {
    if (_isNew) {
      focusAfterRouteTransition(this, _titleFocus);
      return;
    }
    final t = await ref.read(taskRepositoryProvider).get(widget.taskId!);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (t == null) {
        _missing = true;
        return;
      }
      _original = t;
      _title.text = t.title;
      _description.text = t.description;
      _course.text = t.course;
      _due = t.dueOn;
      _priority = t.priority;
      _status = t.status;
    });
  }

  bool get _dirty {
    final o = _original;
    if (o == null) {
      return _title.text.trim().isNotEmpty ||
          _description.text.trim().isNotEmpty ||
          _course.text.trim().isNotEmpty ||
          _due != null;
    }
    return o.title != _title.text.trim() ||
        o.description != _description.text.trim() ||
        o.course != _course.text.trim() ||
        o.dueOn != _due ||
        o.priority != _priority ||
        o.status != _status;
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty || _saving) return;
    setState(() => _saving = true);
    final repo = ref.read(taskRepositoryProvider);
    if (_original == null) {
      await repo.create(
        title: _title.text,
        description: _description.text,
        dueOn: _due,
        course: _course.text,
        priority: _priority,
        status: _status,
      );
    } else {
      await repo.update(_original!.copyWith(
        title: _title.text.trim(),
        description: _description.text.trim(),
        course: _course.text.trim(),
        dueOn: () => _due,
        priority: _priority,
        status: _status,
      ));
    }
    if (mounted) context.pop();
  }

  Future<void> _delete() async {
    final t = _original;
    if (t == null) return;
    final repo = ref.read(taskRepositoryProvider);
    await repo.delete(t.id);
    if (!mounted) return;
    showAppSnackBar(context, 'Task deleted', actionLabel: 'Undo', onAction: () => repo.upsert(t));
    context.pop();
  }

  Future<void> _pickDate() async {
    final now = ref.read(clockProvider)();
    final picked = await showDatePicker(
      context: context,
      initialDate: _due ?? dateOnly(now),
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 10),
      helpText: 'Due date',
    );
    if (picked != null) setState(() => _due = dateOnly(picked));
  }

  @override
  void dispose() {
    _title.dispose();
    _titleFocus.dispose();
    _description.dispose();
    _course.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (_loading) return Scaffold(appBar: pushedAppBar(context, ''));
    if (_missing) {
      return Scaffold(
        appBar: pushedAppBar(context, 'Task'),
        body: const Center(child: Text('This task no longer exists.')),
      );
    }
    final now = ref.watch(clockProvider)();
    final suggestions = courseSuggestions(ref.watch(tasksProvider).value ?? const [])
        .where((s) => s != _course.text.trim())
        .take(6)
        .toList();

    return PopScope(
      canPop: !_dirty || _saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await confirmSimple(context,
            title: 'Discard changes?', message: 'Your edits to this task will be lost.', confirm: 'Discard');
        if (discard && context.mounted) {
          setState(() => _saving = true);
          context.pop();
        }
      },
      child: Scaffold(
        appBar: pushedAppBar(context, _isNew ? 'New task' : 'Edit task', actions: [
          if (!_isNew)
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (_) => _delete(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete task', style: TextStyle(color: c.danger)),
                ),
              ],
            ),
        ]),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(Space.screen, 4, Space.screen, 24),
          children: [
            TextField(
              controller: _title,
              focusNode: _titleFocus,
              textCapitalization: TextCapitalization.sentences,
              style: PlannerText.title.copyWith(color: c.ink),
              maxLines: null,
              decoration: const InputDecoration(
                hintText: 'What needs doing?',
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 8),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _description,
              minLines: 2,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Details (optional)'),
            ),
            const SizedBox(height: 20),
            const Overline('Due date'),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: AppCard(
                    radius: Radii.input,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    onTap: _pickDate,
                    semanticLabel: _due == null ? 'Due date, none. Pick a date' : 'Due date, ${DateFormat.yMMMMEEEEd().format(_due!)}. Change',
                    child: ExcludeSemantics(
                      child: Row(
                        children: [
                          Icon(Icons.event_rounded, size: 20, color: c.ink),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _due == null ? 'No due date' : '${relativeDay(_due!, now)} · ${DateFormat('EEE d MMM y').format(_due!)}',
                              style: PlannerText.body.copyWith(color: _due == null ? c.muted : c.ink),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_due != null)
                  TextButton(onPressed: () => setState(() => _due = null), child: const Text('Clear')),
              ],
            ),
            const SizedBox(height: 20),
            const Overline('Course or tag'),
            const SizedBox(height: 8),
            TextField(
              controller: _course,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(hintText: 'e.g. MATH 201'),
              onChanged: (_) => setState(() {}),
            ),
            if (suggestions.isNotEmpty) ...[
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                children: [
                  for (final s in suggestions)
                    ActionChip(
                      label: Text(s),
                      onPressed: () => setState(() => _course.text = s),
                      backgroundColor: c.tileGreen,
                      side: BorderSide.none,
                      labelStyle: PlannerText.label.copyWith(color: c.onPositiveContainer, fontSize: 13),
                      shape: const StadiumBorder(),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            const Overline('Priority'),
            const SizedBox(height: 8),
            SegmentedControl<Priority>(
              semanticLabel: 'Priority',
              options: Priority.values,
              selected: _priority,
              label: (p) => switch (p) {
                Priority.low => 'Low',
                Priority.medium => 'Medium',
                Priority.high => 'High',
              },
              onChanged: (p) => setState(() => _priority = p),
            ),
            const SizedBox(height: 20),
            const Overline('Status'),
            const SizedBox(height: 8),
            SegmentedControl<TaskStatus>(
              semanticLabel: 'Status',
              options: TaskStatus.values,
              selected: _status,
              label: (s) => switch (s) {
                TaskStatus.todo => 'To do',
                TaskStatus.inProgress => 'In progress',
                TaskStatus.done => 'Done',
              },
              onChanged: (s) => setState(() => _status = s),
            ),
          ],
        ),
        bottomNavigationBar: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: BottomActionBar(
            label: _isNew ? 'Add task' : 'Save',
            onPressed: _title.text.trim().isEmpty ? null : _save,
          ),
        ),
      ),
    );
  }
}
