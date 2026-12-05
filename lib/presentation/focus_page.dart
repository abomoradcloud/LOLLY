import 'package:material_ui/material_ui.dart';

import '../application/workspace.dart';
import '../domain/focus.dart';
import '../domain/models.dart';
import 'design.dart';

class FocusPage extends StatelessWidget {
  const FocusPage({
    super.key,
    required this.workspace,
    required this.taskId,
    required this.onTaskChanged,
  });
  final Workspace workspace;
  final String? taskId;
  final ValueChanged<String?> onTaskChanged;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const PageHeading('Focus', 'One thing at a time. Breaks count, too.'),
      const SizedBox(height: 24),
      FocusPanel(
        workspace: workspace,
        taskId: taskId,
        onTaskChanged: onTaskChanged,
      ),
      const SizedBox(height: 20),
      HistoryPanel(workspace: workspace),
    ],
  );
}

class FocusPanel extends StatelessWidget {
  const FocusPanel({
    super.key,
    required this.workspace,
    this.taskId,
    this.onTaskChanged,
    this.compact = false,
  });
  final Workspace workspace;
  final String? taskId;
  final ValueChanged<String?>? onTaskChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final timer = workspace.timer;
    final running = timer.status == RunStatus.running;
    final ready = timer.status == RunStatus.ready;
    final colors = Theme.of(context).colorScheme;
    final activeTasks = workspace.tasks
        .where((task) => !task.completed)
        .toList();
    final selectedTaskId = ready ? taskId : timer.taskId;
    final chosenTask = activeTasks.any((task) => task.id == selectedTaskId)
        ? selectedTaskId
        : null;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeading(
            'Focus timer',
            trailing: Icon(Icons.timer_outlined, color: colors.primary),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            runSpacing: 5,
            children: [
              for (final period in Period.values)
                ChoiceChip(
                  label: Text(periodLabel(period.index)),
                  selected: timer.period == period,
                  onSelected: ready
                      ? (_) => workspace.selectPeriod(period)
                      : null,
                ),
            ],
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<int>(
            valueListenable: workspace.remaining,
            builder: (context, ms, _) {
              final seconds = (ms + 999) ~/ 1000;
              final text = formatCountdown(ms);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    label:
                        '${seconds ~/ 60} minutes ${seconds % 60} seconds remaining',
                    excludeSemantics: true,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        text,
                        key: const ValueKey('timer-display'),
                        style: TextStyle(
                          color: colors.onSurface,
                          fontSize: compact ? 61 : 79,
                          height: 1.05,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -4,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: LinearProgressIndicator(
                      value: (1 - ms / timer.totalMs).clamp(0, 1),
                      minHeight: 7,
                      backgroundColor: colors.surfaceContainerHighest,
                      semanticsLabel: 'Session progress',
                    ),
                  ),
                ],
              );
            },
          ),
          if (!compact && timer.period == Period.focus) ...[
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              key: ValueKey('focus-task-${chosenTask ?? ''}'),
              initialValue: chosenTask,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Task to focus on'),
              items: [
                const DropdownMenuItem(value: null, child: Text('No task')),
                for (final task in activeTasks)
                  DropdownMenuItem(
                    value: task.id,
                    child: Text(task.title, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: ready ? onTaskChanged : null,
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                key: const ValueKey('start-focus'),
                onPressed: running
                    ? workspace.pause
                    : () => workspace.start(
                        taskId: timer.period == Period.focus
                            ? chosenTask
                            : null,
                      ),
                icon: Icon(running ? Icons.pause : Icons.play_arrow),
                label: Text(
                  running
                      ? 'Pause'
                      : ready
                      ? timer.period == Period.focus
                            ? 'Start focus'
                            : 'Start break'
                      : 'Resume',
                ),
              ),
              IconButton(
                tooltip: 'Reset timer',
                onPressed: !ready ? workspace.reset : null,
                icon: const Icon(Icons.restart_alt),
              ),
              IconButton(
                tooltip: 'Skip to next period',
                onPressed: workspace.skip,
                icon: const Icon(Icons.skip_next),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class HistoryPanel extends StatelessWidget {
  const HistoryPanel({super.key, required this.workspace});
  final Workspace workspace;
  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeading('Session history'),
        const SizedBox(height: 10),
        if (workspace.sessions.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('Finish a focus or break session to see it here.'),
          ),
        for (final session in workspace.sessions)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              session.period == Period.focus
                  ? Icons.center_focus_strong
                  : Icons.coffee_outlined,
            ),
            title: Text(periodLabel(session.period.index)),
            subtitle: Text(
              [
                shortDate(session.endedAt),
                if (session.taskId != null)
                  workspace.tasks
                          .where((task) => task.id == session.taskId)
                          .firstOrNull
                          ?.title ??
                      'Task removed',
              ].join(' · '),
            ),
            trailing: Text(
              session.skipped
                  ? 'Skipped'
                  : '${session.elapsedSeconds ~/ 60} min',
            ),
          ),
      ],
    ),
  );
}
