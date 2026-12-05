import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../application/workspace.dart';
import '../domain/models.dart';
import '../platform/platform_services.dart';
import 'design.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.workspace,
    required this.toggleCompanion,
    required this.floating,
  });
  final Workspace workspace;
  final VoidCallback toggleCompanion;
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final settings = workspace.settings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PageHeading(
          'Settings',
          'Set your pace and choose how Lolly joins in.',
        ),
        const SizedBox(height: 22),
        _group('Appearance', [
          Wrap(
            spacing: 8,
            children: [
              for (final style in Style.values)
                ChoiceChip(
                  label: Text(switch (style) {
                    Style.system => 'System',
                    Style.light => 'Light',
                    Style.dark => 'Dark',
                  }),
                  selected: style == settings.style,
                  onSelected: (_) =>
                      workspace.setPreference('style', style.name),
                ),
            ],
          ),
        ]),
        _group('Focus and breaks', [
          _number('Focus duration', 'focus', settings.focus, 180),
          _number('Short break', 'shortBreak', settings.shortBreak, 60),
          _number('Long break', 'longBreak', settings.longBreak, 90),
          _number(
            'Focus periods per cycle',
            'cycle',
            settings.cycle,
            12,
            suffix: '',
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Timer notifications'),
            subtitle: workspace.platform.hasNotifications
                ? null
                : const Text('Unavailable on this platform'),
            value:
                settings.notifications &&
                !workspace.platform.needsNotificationPermission,
            onChanged: workspace.platform.hasNotifications
                ? (value) async {
                    if (value &&
                        !await workspace.platform
                            .requestNotificationPermission()) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Allow Lolly notifications in your browser or device settings.',
                            ),
                          ),
                        );
                      }
                      return;
                    }
                    await workspace.setPreference('notifications', value);
                  }
                : null,
          ),
        ]),
        _group('Lolly', [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Reduce character motion'),
            value: settings.reducedMotion,
            onChanged: (value) =>
                workspace.setPreference('reducedMotion', value),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Sleep after inactivity'),
            trailing: DropdownButton<int>(
              value: settings.sleepAfterMinutes,
              items: [
                for (final minutes in {
                  5,
                  15,
                  30,
                  60,
                  120,
                  settings.sleepAfterMinutes,
                }.toList()..sort())
                  DropdownMenuItem(value: minutes, child: Text('$minutes min')),
              ],
              onChanged: (value) =>
                  workspace.setPreference('sleepAfterMinutes', value),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Silent dialogue'),
            value: settings.silent,
            onChanged: (value) => workspace.setPreference('silent', value),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Focus departures'),
            subtitle: const Text(
              'Lolly reacts at 10 minutes and when focus ends.',
            ),
            value: settings.departures,
            onChanged: (value) => workspace.setPreference('departures', value),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final (index, label) in const [
                'Quiet',
                'Playful',
                'Dramatic',
              ].indexed)
                ChoiceChip(
                  label: Text(label),
                  selected: settings.intensity == index + 1,
                  onSelected: (_) =>
                      workspace.setPreference('intensity', index + 1),
                ),
            ],
          ),
          if (workspace.platform.hasFloatingCompanion) ...[
            const Divider(height: 28),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Show Lolly when focus starts'),
              value: settings.autoShowCompanion,
              onChanged: (value) =>
                  workspace.setPreference('autoShowCompanion', value),
            ),
            OutlinedButton.icon(
              onPressed: toggleCompanion,
              icon: const Icon(Icons.picture_in_picture_alt),
              label: Text(
                floating
                    ? 'Hide floating companion'
                    : 'Show floating companion',
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Click through companion'),
              subtitle: const Text(
                'Manage the window from Settings while click-through is active.',
              ),
              value: settings.clickThrough,
              onChanged: (value) =>
                  workspace.setPreference('clickThrough', value),
            ),
            _Slider(
              'Companion size',
              settings.companionSize,
              (value) => workspace.setPreference('companionSize', value),
              min: .75,
              max: 1.75,
            ),
          ],
          if (workspace.platform.hasAndroidCompanion) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Show Lolly over other apps'),
              subtitle: const Text(
                'Keep Lolly and your timer visible during a session.',
              ),
              value: settings.androidOverlay,
              onChanged: (value) async {
                if (await workspace.setPreference('androidOverlay', value) &&
                    value) {
                  if (context.mounted) await _requestAndroidOverlay(context);
                }
              },
            ),
            if (settings.androidOverlay &&
                workspace.platform.needsOverlayPermission)
              TextButton(
                onPressed: () => _requestAndroidOverlay(context),
                child: const Text('Allow display over other apps'),
              ),
          ],
        ]),
        _group('Sound', [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Mute audio'),
            subtitle: workspace.platform.hasAudio
                ? null
                : const Text('Unavailable on this platform'),
            value: settings.muted,
            onChanged: workspace.platform.hasAudio
                ? (value) => workspace.setPreference('muted', value)
                : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Dance music'),
            value: settings.music,
            onChanged: workspace.platform.hasAudio
                ? (value) => workspace.setPreference('music', value)
                : null,
          ),
          _Slider('Master volume', settings.master, _volume('master')),
          _Slider('Music volume', settings.musicVolume, _volume('musicVolume')),
          _Slider('Effects volume', settings.effects, _volume('effects')),
        ]),
        _group('Data', [
          const Text(
            'Save tasks, history, rewards, and preferences as a JSON file.',
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              try {
                final exported = await writeExport(
                  await workspace.repository.exportJson(),
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(exported.message),
                      action: exported.path == null
                          ? null
                          : SnackBarAction(
                              label: 'Copy path',
                              onPressed: () => Clipboard.setData(
                                ClipboardData(text: exported.path!),
                              ),
                            ),
                    ),
                  );
                }
              } catch (error, stack) {
                workspace.logError(error, stack);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Couldn’t write the export. Check available storage and try again.',
                      ),
                    ),
                  );
                }
              }
            },
            icon: const Icon(Icons.download_outlined),
            label: const Text('Export workspace'),
          ),
        ]),
      ],
    );
  }

  Future<void> _requestAndroidOverlay(BuildContext context) async {
    try {
      await workspace.platform.requestOverlayPermission();
    } on PlatformException catch (error, stack) {
      workspace.logError(error, stack);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Open Android settings to allow Lolly to appear over other apps.',
            ),
          ),
        );
      }
    }
  }

  ValueChanged<double>? _volume(String key) => workspace.platform.hasAudio
      ? (value) => workspace.setPreference(key, value)
      : null;

  Widget _group(String title, List<Widget> controls) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeading(title),
          const SizedBox(height: 10),
          ...controls,
        ],
      ),
    ),
  );

  Widget _number(
    String title,
    String key,
    int value,
    int max, {
    String suffix = ' min',
  }) => Row(
    children: [
      Expanded(child: Text(title)),
      IconButton(
        tooltip: 'Decrease $title',
        onPressed: value > 1
            ? () => workspace.setPreference(key, value - 1)
            : null,
        icon: const Icon(Icons.remove_circle_outline),
      ),
      Text('$value$suffix'),
      IconButton(
        tooltip: 'Increase $title',
        onPressed: value < max
            ? () => workspace.setPreference(key, value + 1)
            : null,
        icon: const Icon(Icons.add_circle_outline),
      ),
    ],
  );
}

class _Slider extends StatefulWidget {
  const _Slider(
    this.label,
    this.value,
    this.onChanged, {
    this.min = 0,
    this.max = 1,
  });
  final String label;
  final double value, min, max;
  final ValueChanged<double>? onChanged;
  @override
  State<_Slider> createState() => _SliderState();
}

class _SliderState extends State<_Slider> {
  double? _draft;
  @override
  Widget build(BuildContext context) {
    final value = _draft ?? widget.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${widget.label} · ${(value * 100).round()}%'),
        Semantics(
          label: widget.label,
          child: Slider(
            value: value,
            min: widget.min,
            max: widget.max,
            divisions: 20,
            label: '${(value * 100).round()}%',
            onChanged: widget.onChanged == null
                ? null
                : (value) => setState(() => _draft = value),
            onChangeEnd: widget.onChanged == null
                ? null
                : (value) {
                    widget.onChanged!(value);
                    setState(() => _draft = null);
                  },
          ),
        ),
      ],
    );
  }
}
