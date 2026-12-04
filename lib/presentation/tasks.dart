import 'package:material_ui/material_ui.dart';

import '../application/workspace.dart';
import '../domain/models.dart';
import 'design.dart';

typedef FocusTask = void Function(Task task);

class TasksPage extends StatefulWidget {
  const TasksPage({super.key, required this.workspace, required this.onFocus});
  final Workspace workspace;
  final FocusTask onFocus;

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  TaskFilter _filter = TaskFilter.all;
  TaskOrder _order = TaskOrder.dueDate;
  Priority? _priority;
  String? _category;
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final workspace = widget.workspace;
    final categories = workspace.tasks.map((t) => t.category).toSet().toList()
      ..sort();
    final category = categories.contains(_category) ? _category : null;
    final tasks = filterTasks(
      workspace.tasks,
      now: workspace.now,
      filter: _filter,
      order: _order,
      priority: _priority,
      category: category,
      search: _search,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeading(
          'Tasks',
          'Capture the to-dos and pick what matters next.',
          action: FilledButton.icon(
            key: const ValueKey('new-task'),
            onPressed: () => editTask(context, workspace),
            icon: const Icon(Icons.add),
            label: const Text('New task'),
          ),
        ),
        const SizedBox(height: 24),
        TextField(
          onChanged: (value) => setState(() => _search = value),
          decoration: const InputDecoration(
            labelText: 'Search tasks',
            prefixIcon: Icon(Icons.search),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 5,
          children: [
            for (final (index, label) in const [
              'All tasks',
              'Today',
              'Upcoming',
              'Completed',
            ].indexed)
              ChoiceChip(
                label: Text(label),
                selected: _filter.index == index,
                onSelected: (_) =>
                    setState(() => _filter = TaskFilter.values[index]),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 18,
          runSpacing: 6,
          children: [
            DropdownButton<String?>(
              value: category,
              hint: const Text('All categories'),
              items: [
                const DropdownMenuItem(
                  value: null,
                  child: Text('All categories'),
                ),
                for (final value in categories)
                  DropdownMenuItem(
                    value: value,
                    child: Text(value, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (value) => setState(() => _category = value),
            ),
            DropdownButton<Priority?>(
              value: _priority,
              hint: const Text('All priorities'),
              items: [
                const DropdownMenuItem(
                  value: null,
                  child: Text('All priorities'),
                ),
                for (final value in Priority.values)
                  DropdownMenuItem(
                    value: value,
                    child: Text(priorityName(value)),
                  ),
              ],
              onChanged: (value) => setState(() => _priority = value),
            ),
            DropdownButton<TaskOrder>(
              value: _order,
              items: [
                for (final (index, name) in const [
                  'Due date',
                  'Priority',
                  'Newest',
                ].indexed)
                  DropdownMenuItem(
                    value: TaskOrder.values[index],
                    child: Text('Sort by $name'),
                  ),
              ],
              onChanged: (value) => setState(() => _order = value!),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (tasks.isEmpty)
          const Panel(
            child: EmptyTasks(
              'No tasks here',
              'Add a task or change your filters.',
            ),
          )
        else
          TaskList(
            tasks: tasks,
            workspace: workspace,
            onFocus: widget.onFocus,
            lazy: true,
          ),
      ],
    );
  }
}

class TaskList extends StatelessWidget {
  const TaskList({
    super.key,
    required this.tasks,
    required this.workspace,
    required this.onFocus,
    this.lazy = false,
  });
  final List<Task> tasks;
  final Workspace workspace;
  final FocusTask onFocus;
  final bool lazy;

  @override
  Widget build(BuildContext context) {
    if (lazy) {
      return ListView.separated(
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        itemCount: tasks.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, index) => Card(
          child: TaskRow(
            task: tasks[index],
            workspace: workspace,
            onFocus: onFocus,
          ),
        ),
      );
    }
    return Column(
      children: [
        for (final (index, task) in tasks.indexed) ...[
          if (index > 0) const Divider(height: 1),
          TaskRow(task: task, workspace: workspace, onFocus: onFocus),
        ],
      ],
    );
  }
}

class EmptyTasks extends StatelessWidget {
  const EmptyTasks(this.title, this.message, {super.key});
  final String title, message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            child: const Icon(Icons.inbox_outlined),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                Text(
                  message,
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class TaskRow extends StatelessWidget {
  const TaskRow({
    super.key,
    required this.task,
    required this.workspace,
    required this.onFocus,
  });
  final Task task;
  final Workspace workspace;
  final FocusTask onFocus;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final due = task.dueDate;
    final overdue =
        due != null &&
        dayStart(due).isBefore(dayStart(workspace.now)) &&
        !task.completed;
    return ListTile(
      contentPadding: const EdgeInsetsDirectional.only(start: 6, end: 4),
      leading: Checkbox(
        key: ValueKey('task-check-${task.id}'),
        semanticLabel: task.completed
            ? 'Reopen ${task.title}'
            : 'Complete ${task.title}',
        value: task.completed,
        onChanged: (_) => workspace.toggleTask(task),
      ),
      title: Text(
        task.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: task.completed
            ? const TextStyle(decoration: TextDecoration.lineThrough)
            : null,
      ),
      subtitle: Text(
        [
          task.category,
          priorityName(task.priority),
          '${task.estimatedMinutes}m',
          if (due != null)
            overdue ? 'Overdue · ${shortDate(due)}' : shortDate(due),
          if (task.actualSeconds > 0) '${task.actualSeconds ~/ 60}m focused',
        ].join('  ·  '),
        style: TextStyle(
          color: overdue ? colors.error : colors.onSurfaceVariant,
        ),
      ),
      onTap: () => editTask(context, workspace, task),
      trailing: PopupMenuButton<String>(
        tooltip: 'Actions for ${task.title}',
        onSelected: (action) async {
          switch (action) {
            case 'focus':
              onFocus(task);
            case 'edit':
              await editTask(context, workspace, task);
            case 'delete':
              final approved = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Delete task?'),
                  content: Text(
                    '“${task.title}” will be removed from your list.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Delete'),
                    ),
                  ],
                ),
              );
              if (approved == true) await workspace.deleteTask(task);
          }
        },
        itemBuilder: (_) => [
          if (!task.completed)
            const PopupMenuItem(value: 'focus', child: Text('Focus on this')),
          const PopupMenuItem(value: 'edit', child: Text('Edit task')),
          const PopupMenuItem(value: 'delete', child: Text('Delete task')),
        ],
      ),
    );
  }
}

String priorityName(Priority priority) =>
    const ['Low', 'Normal', 'High'][priority.index];

Future<void> editTask(
  BuildContext context,
  Workspace workspace, [
  Task? task,
]) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _TaskEditor(workspace, task),
  );
}

class _TaskEditor extends StatefulWidget {
  const _TaskEditor(this.workspace, this.task);
  final Workspace workspace;
  final Task? task;

  @override
  State<_TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends State<_TaskEditor> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.task?.title);
  late final _description = TextEditingController(
    text: widget.task?.description,
  );
  late final _category = TextEditingController(text: widget.task?.category);
  late final _estimate = TextEditingController(
    text: '${widget.task?.estimatedMinutes ?? 25}',
  );
  late Priority _priority = widget.task?.priority ?? Priority.normal;
  late DateTime? _due = widget.task?.dueDate?.toLocal();
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final result = await widget.workspace.saveTask(
      TaskDraft(
        title: _title.text,
        description: _description.text,
        category: _category.text,
        estimatedMinutes: int.parse(_estimate.text.trim()),
        priority: _priority,
        dueDate: _due,
      ),
      id: widget.task?.id,
    );
    if (!mounted) return;
    if (result) {
      Navigator.pop(context);
    } else {
      setState(() {
        _saving = false;
        _error = widget.workspace.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.task != null;
    return AlertDialog(
      title: Text(editing ? 'Edit task' : 'New task'),
      content: SizedBox(
        width: 470,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  key: const ValueKey('task-title'),
                  controller: _title,
                  autofocus: true,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: 'Task title'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Give this task a title.'
                      : null,
                  onFieldSubmitted: (_) => _save(),
                ),
                TextFormField(
                  controller: _description,
                  maxLength: 2000,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Description (optional)',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _category,
                  maxLength: 40,
                  decoration: const InputDecoration(
                    labelText: 'Category',
                    hintText: 'Personal',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<Priority>(
                  initialValue: _priority,
                  decoration: const InputDecoration(labelText: 'Priority'),
                  items: [
                    for (final value in Priority.values)
                      DropdownMenuItem(
                        value: value,
                        child: Text(priorityName(value)),
                      ),
                  ],
                  onChanged: (value) => setState(() => _priority = value!),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _estimate,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Estimated minutes',
                  ),
                  validator: (value) {
                    final estimate = int.tryParse(value?.trim() ?? '');
                    return estimate == null || estimate < 1 || estimate > 720
                        ? 'Enter 1–720 minutes.'
                        : null;
                  },
                ),
                const SizedBox(height: 8),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TextButton.icon(
                      onPressed: () async {
                        final date = await showDatePicker(
                          context: context,
                          initialDate: _due ?? DateTime.now(),
                          firstDate: DateTime(1970),
                          lastDate: DateTime(2200),
                        );
                        if (date != null && mounted) {
                          setState(() => _due = date);
                        }
                      },
                      icon: const Icon(Icons.event_outlined),
                      label: Text(
                        _due == null ? 'Set due date' : shortDate(_due!),
                      ),
                    ),
                    if (_due != null)
                      IconButton(
                        tooltip: 'Clear due date',
                        onPressed: () => setState(() => _due = null),
                        icon: const Icon(Icons.close),
                      ),
                  ],
                ),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('save-task'),
          onPressed: _saving ? null : _save,
          child: Text(
            _saving
                ? 'Saving…'
                : editing
                ? 'Save changes'
                : 'Create task',
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _category.dispose();
    _estimate.dispose();
    super.dispose();
  }
}
