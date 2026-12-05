import 'package:material_ui/material_ui.dart';

import '../application/workspace.dart';
import '../domain/focus.dart';
import 'sprite.dart';

class CompactCompanion extends StatelessWidget {
  const CompactCompanion({
    super.key,
    required this.workspace,
    required this.onOpen,
  });

  final Workspace workspace;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Card(
    elevation: 4,
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (workspace.sprites != null)
              ValueListenableBuilder(
                valueListenable: workspace.reaction,
                builder: (context, reaction, _) => LollySprite(
                  pose: reaction.pose,
                  library: workspace.sprites,
                  outfit: workspace.settings.palette,
                  startedAt: reaction.startedAt,
                  clock: workspace.elapsed,
                  size: 44,
                  reduceMotion: workspace.settings.reducedMotion,
                ),
              )
            else
              const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(Icons.timer_outlined),
              ),
            const SizedBox(width: 6),
            ValueListenableBuilder(
              valueListenable: workspace.remaining,
              builder: (context, milliseconds, _) {
                final time = formatCountdown(milliseconds);
                return Text(
                  time,
                  semanticsLabel: '$time remaining. Open focus timer.',
                  style: Theme.of(context).textTheme.titleMedium,
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}
