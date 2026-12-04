import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../application/workspace.dart';
import '../domain/models.dart';
import 'dashboard.dart';
import 'design.dart';
import 'focus_page.dart';
import 'sprite.dart';

class StatisticsPage extends StatelessWidget {
  const StatisticsPage({super.key, required this.workspace});
  final Workspace workspace;
  @override
  Widget build(BuildContext context) {
    final progress = workspace.progress;
    final now = workspace.now.toLocal();
    final days = [
      for (var back = 6; back >= 0; back--)
        progress.today(DateTime(now.year, now.month, now.day - back)),
    ];
    final maximum = days.fold(
      30.0,
      (value, day) => math.max(value, day.focusSeconds / 60),
    );
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PageHeading(
          'Statistics',
          'See your focus time, completed tasks, and breaks.',
        ),
        const SizedBox(height: 24),
        AdaptivePair(
          first: Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeading(
                  'Last 7 days',
                  description: 'Focus minutes',
                ),
                const SizedBox(height: 18),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final day in days)
                      Expanded(
                        child: Semantics(
                          label:
                              '${day.day}, ${day.focusSeconds ~/ 60} minutes',
                          excludeSemantics: true,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: Column(
                              children: [
                                FittedBox(
                                  child: Text('${day.focusSeconds ~/ 60}'),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  height:
                                      4 + day.focusSeconds / 60 / maximum * 104,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(5),
                                    color: day.focusSeconds == 0
                                        ? theme.colorScheme.outline
                                        : theme.colorScheme.primary,
                                  ),
                                ),
                                const SizedBox(height: 7),
                                Text(
                                  day.day.substring(8),
                                  style: theme.textTheme.labelSmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          second: DailyPanel(
            daily: progress.today(now),
            streak: progress.streak(now),
          ),
        ),
        const SizedBox(height: 20),
        HistoryPanel(workspace: workspace),
      ],
    );
  }
}

class AchievementsPage extends StatelessWidget {
  const AchievementsPage({super.key, required this.workspace});
  final Workspace workspace;
  @override
  Widget build(BuildContext context) {
    final progress = workspace.progress;
    const descriptions = {
      'firstTask': 'Finish a task',
      'fiveTasks': 'Finish five different tasks',
      'firstFocus': 'Finish a focus period',
      'firstBreak': 'Take a full break',
      'threeDays': 'Make progress three days in a row',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PageHeading(
          'Achievements',
          'Milestones for showing up and taking breaks.',
        ),
        const SizedBox(height: 24),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeading(
                'Level ${progress.level}',
                description: '${progress.xp} XP  ·  ${progress.coins} coins',
                trailing: const Icon(Icons.emoji_events_outlined),
              ),
              const SizedBox(height: 11),
              LinearProgressIndicator(
                value: (progress.xp % 100) / 100,
                minHeight: 8,
                semanticsLabel: 'Progress toward next level',
                borderRadius: BorderRadius.circular(8),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        for (final entry in badgeNames.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: ListTile(
                leading: Icon(
                  progress.badges.contains(entry.key)
                      ? Icons.stars
                      : Icons.lock_outline,
                ),
                title: Text(entry.value),
                subtitle: Text(descriptions[entry.key]!),
                trailing: Text(
                  progress.badges.contains(entry.key) ? 'Earned' : 'Locked',
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class StudioPage extends StatefulWidget {
  const StudioPage({super.key, required this.workspace});
  final Workspace workspace;
  @override
  State<StudioPage> createState() => _StudioPageState();
}

class _StudioPageState extends State<StudioPage> {
  Pose? _pose;
  @override
  Widget build(BuildContext context) {
    final workspace = widget.workspace;
    final owned = workspace.progress.unlocks;
    const names = {
      'turquoise': 'Original red',
      'rose': 'Rose',
      'sunset': 'Sunset',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeading(
          'Character Studio',
          'Preview Lolly’s moves and choose an outfit.',
          action: Chip(
            avatar: const Icon(Icons.toll_outlined),
            label: Text('${workspace.progress.coins} coins'),
          ),
        ),
        const SizedBox(height: 24),
        CharacterStage(workspace: workspace, preview: _pose),
        const SizedBox(height: 14),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeading('Animation preview'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('Live'),
                    selected: _pose == null,
                    onSelected: (_) => setState(() => _pose = null),
                  ),
                  for (final pose in Pose.values.where(
                    (pose) => pose != Pose.dance || owned.contains('encore'),
                  ))
                    ChoiceChip(
                      label: Text(paintedPose(pose)),
                      selected: _pose == pose,
                      onSelected: (_) => setState(() => _pose = pose),
                    ),
                ],
              ),
              if (!owned.contains('encore')) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: workspace.progress.coins >= studioCosts['encore']!
                      ? () async {
                          if (await workspace.buy('encore') && mounted) {
                            setState(() => _pose = Pose.dance);
                          }
                        }
                      : null,
                  icon: const Icon(Icons.lock_outline),
                  label: Text(
                    'Unlock Encore dance · ${studioCosts['encore']} coins',
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeading('Outfits'),
              for (final entry in names.entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 12,
                    backgroundColor: switch (entry.key) {
                      'rose' => rose,
                      'sunset' => gold,
                      _ => turquoise,
                    },
                  ),
                  title: Text(entry.value),
                  trailing: workspace.settings.palette == entry.key
                      ? const Icon(Icons.check)
                      : owned.contains(entry.key)
                      ? OutlinedButton(
                          onPressed: () =>
                              workspace.setPreference('palette', entry.key),
                          child: const Text('Wear'),
                        )
                      : OutlinedButton(
                          onPressed:
                              workspace.progress.coins < studioCosts[entry.key]!
                              ? null
                              : () async {
                                  if (await workspace.buy(entry.key)) {
                                    await workspace.setPreference(
                                      'palette',
                                      entry.key,
                                    );
                                  }
                                },
                          child: Text('${studioCosts[entry.key]} coins'),
                        ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
