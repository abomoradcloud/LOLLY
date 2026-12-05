import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../application/workspace.dart';
import '../domain/models.dart';
import '../domain/personality.dart';
import 'design.dart';
import 'focus_page.dart';
import 'lolly_bubble.dart';
import 'sprite.dart';
import 'tasks.dart';

class Dashboard extends StatelessWidget {
  const Dashboard({
    super.key,
    this.stageKey,
    required this.workspace,
    required this.onFocus,
    required this.showTasks,
    required this.toggleCompanion,
    required this.floating,
  });
  final Key? stageKey;
  final Workspace workspace;
  final FocusTask onFocus;
  final VoidCallback showTasks, toggleCompanion;
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final day = workspace.now.toLocal();
    final greeting = day.hour < 12
        ? 'Good morning'
        : day.hour < 18
        ? 'Good afternoon'
        : 'Good evening';
    final daily = workspace.progress.today(day);
    final upcoming = filterTasks(
      workspace.tasks,
      now: day,
      filter: TaskFilter.today,
    ).take(4).toList();
    final active = workspace.tasks
        .where((task) => task.id == workspace.timer.taskId)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(
              Icons.calendar_today_outlined,
              size: 16,
              color: Theme.of(context).colorScheme.primary,
            ),
            Text(longDate(day), style: Theme.of(context).textTheme.labelLarge),
          ],
        ),
        const SizedBox(height: 8),
        PageHeading('$greeting.', 'Make room for a little progress today.'),
        const SizedBox(height: 14),
        _QuickTaskCapture(workspace: workspace),
        const SizedBox(height: 22),
        AdaptivePair(
          first: CharacterStage(
            key: stageKey,
            workspace: workspace,
            toggleCompanion: toggleCompanion,
            floating: floating,
          ),
          second: FocusPanel(
            workspace: workspace,
            compact: true,
            taskId: active?.id,
          ),
        ),
        const SizedBox(height: 18),
        AdaptivePair(
          first: Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionHeading(
                  'Today’s tasks',
                  trailing: IconButton(
                    onPressed: showTasks,
                    tooltip: 'View all tasks',
                    icon: const Icon(Icons.arrow_forward),
                  ),
                ),
                if (active != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 5, bottom: 9),
                    child: Text(
                      'Focusing on ${active.title}',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                const SizedBox(height: 7),
                if (upcoming.isEmpty)
                  const EmptyTasks(
                    'A clear slate',
                    'What’s one thing you’d like to get done?',
                  )
                else
                  TaskList(
                    tasks: upcoming,
                    workspace: workspace,
                    onFocus: onFocus,
                  ),
              ],
            ),
          ),
          second: DailyPanel(
            daily: daily,
            streak: workspace.progress.streak(day),
          ),
        ),
      ],
    );
  }
}

class _QuickTaskCapture extends StatefulWidget {
  const _QuickTaskCapture({required this.workspace});

  final Workspace workspace;

  @override
  State<_QuickTaskCapture> createState() => _QuickTaskCaptureState();
}

class _QuickTaskCaptureState extends State<_QuickTaskCapture> {
  final _title = TextEditingController();
  bool _saving = false;

  Future<void> _submit() async {
    final title = _title.text.trim();
    if (_saving || title.isEmpty) return;
    setState(() => _saving = true);
    final saved = await widget.workspace.saveTask(TaskDraft(title: title));
    if (!mounted) return;
    if (saved) _title.clear();
    setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: TextField(
          key: const ValueKey('quick-task-title'),
          controller: _title,
          readOnly: _saving,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(labelText: 'New task'),
          onSubmitted: (_) => _submit(),
        ),
      ),
      const SizedBox(width: 8),
      FilledButton(
        key: const ValueKey('quick-add'),
        onPressed: _saving ? null : _submit,
        child: const Text('Add'),
      ),
    ],
  );

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }
}

class AdaptivePair extends StatelessWidget {
  const AdaptivePair({super.key, required this.first, required this.second});
  final Widget first, second;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limits) {
      if (limits.maxWidth < 690) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, const SizedBox(height: 16), second],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 3, child: first),
          const SizedBox(width: 18),
          Expanded(flex: 2, child: second),
        ],
      );
    },
  );
}

class CharacterStage extends StatelessWidget {
  const CharacterStage({
    super.key,
    required this.workspace,
    this.toggleCompanion,
    this.floating = false,
    this.preview,
  });
  final Workspace workspace;
  final VoidCallback? toggleCompanion;
  final bool floating;
  final Pose? preview;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Reaction>(
    valueListenable: workspace.reaction,
    builder: (context, reaction, _) {
      final pose = preview ?? reaction.pose;
      final line = workspace.settings.silent || preview != null
          ? null
          : reaction.line;
      return Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: plum,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xff624879)),
        ),
        child: Stack(
          children: [
            const Positioned.fill(
              child: CustomPaint(painter: _StageBackdrop()),
            ),
            Padding(
              padding: const EdgeInsets.all(19),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          color: Color(0xff52406e),
                          borderRadius: BorderRadius.all(Radius.circular(6)),
                        ),
                        child: Padding(
                          padding: EdgeInsets.all(7),
                          child: Icon(
                            Icons.auto_awesome,
                            size: 17,
                            color: gold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'لولي  /  Lolly',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (toggleCompanion != null)
                        IconButton(
                          color: turquoise,
                          tooltip: floating
                              ? 'Hide floating Lolly'
                              : 'Show floating Lolly',
                          onPressed: toggleCompanion,
                          icon: Icon(
                            floating
                                ? Icons.picture_in_picture
                                : Icons.picture_in_picture_alt_outlined,
                          ),
                        ),
                    ],
                  ),
                  LayoutBuilder(
                    builder: (context, limits) {
                      final size = limits.maxWidth < 300 ? 128.0 : 154.0;
                      final sprite = LollySprite(
                        key: ValueKey(preview),
                        pose: pose,
                        library: workspace.sprites,
                        clock: preview == null ? workspace.elapsed : null,
                        startedAt: preview == null
                            ? reaction.startedAt
                            : Duration.zero,
                        reduceMotion: workspace.settings.reducedMotion,
                        onTap: preview == null ? workspace.preview : null,
                        onHover: preview == null
                            ? workspace.onCharacterHovered
                            : null,
                        outfit: workspace.settings.palette,
                        size: size,
                      );
                      final speech = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          LollyBubble(
                            line: line,
                            reduceMotion: workspace.settings.reducedMotion,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            paintedPose(pose),
                            style: const TextStyle(
                              color: turquoise,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      );
                      if (limits.maxWidth < 268) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Center(child: sprite),
                            speech,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          sprite,
                          const SizedBox(width: 8),
                          Expanded(child: speech),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 4),
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: gold),
                    onPressed:
                        (workspace.timer.period == Period.focus &&
                                workspace.timer.status == RunStatus.running) ||
                            reaction.pose == Pose.celebrate ||
                            reaction.pose == Pose.leaving
                        ? null
                        : () => workspace.preview(dance: true),
                    icon: const Icon(Icons.music_note, size: 18),
                    label: const Text('Dance break'),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _StageBackdrop extends CustomPainter {
  const _StageBackdrop();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = false;
    final center = Offset(size.width * 0.28, size.height * 0.53);
    paint.color = stagePurple;
    canvas.drawCircle(center, math.min(size.width, size.height) * .36, paint);
    paint.color = const Color(0xff644582);
    for (var x = 12; x < size.width; x += 17) {
      for (var y = 12; y < size.height; y += 17) {
        if ((Offset(x.toDouble(), y.toDouble()) - center).distance <
            size.height * .52) {
          canvas.drawRect(
            Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1),
            paint,
          );
        }
      }
    }
    paint.color = const Color(0xffa173a4);
    for (final (px, py) in [(0.11, .37), (.54, .27), (.88, .76), (.62, .82)]) {
      final x = (size.width * px).floorToDouble();
      final y = (size.height * py).floorToDouble();
      canvas.drawRect(Rect.fromLTWH(x - 4, y, 9, 1), paint);
      canvas.drawRect(Rect.fromLTWH(x, y - 4, 1, 9), paint);
    }
    paint.color = const Color(0xff4c3665);
    for (var i = 0; i < 4; i++) {
      final y = size.height - 9 - i * 7.0;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_StageBackdrop oldDelegate) => false;
}

class DailyPanel extends StatelessWidget {
  const DailyPanel({super.key, required this.daily, required this.streak});
  final Daily daily;
  final int streak;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeading(
            'Daily progress',
            trailing: Icon(Icons.bolt, color: theme.colorScheme.primary),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('${daily.score}', style: theme.textTheme.headlineLarge),
              Text(
                '/ 100 productivity score',
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 5),
          LinearProgressIndicator(
            value: daily.score / 100,
            minHeight: 7,
            semanticsLabel: 'Daily productivity score',
            borderRadius: BorderRadius.circular(10),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 14,
            runSpacing: 10,
            children: [
              _MiniStat(Icons.task_alt, '${daily.tasks} done'),
              _MiniStat(Icons.schedule, '${daily.focusSeconds ~/ 60}m focus'),
              _MiniStat(
                Icons.local_fire_department_outlined,
                '$streak day streak',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.icon, this.label);
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 17, color: Theme.of(context).colorScheme.primary),
      const SizedBox(width: 5),
      Text(label),
    ],
  );
}
