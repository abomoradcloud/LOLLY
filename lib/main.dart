import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'application/workspace.dart';
import 'data/lolly_sprite_library.dart';
import 'domain/focus.dart';
import 'domain/personality.dart';
import 'platform/platform_services.dart';
import 'presentation/app.dart';
import 'presentation/design.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Bootstrap());
}

class Bootstrap extends StatefulWidget {
  const Bootstrap({super.key});

  @override
  State<Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<Bootstrap> {
  late Future<Workspace> _load = _initialize();
  Workspace? _workspace;

  Future<Workspace> _initialize() async {
    final catalog = DialogueCatalog.fromJson(
      await rootBundle.loadString('assets/dialogue.json'),
    );
    final repository = await openRepository();
    final sprites = await LollySpriteLibrary.load(rootBundle);
    for (final issue in sprites.issues) {
      debugPrint(issue);
    }
    final workspace = Workspace(
      repository,
      createPlatformServices(),
      SystemClock(),
      catalog,
      sprites: sprites,
    );
    try {
      await workspace.initialize();
      if (!mounted) throw StateError('Workspace no longer mounted.');
      _workspace = workspace;
      return workspace;
    } catch (error, stack) {
      workspace.logError(error, stack);
      workspace.dispose();
      await repository.close();
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Workspace>(
    future: _load,
    builder: (context, state) {
      if (state.data case final Workspace workspace) {
        return LollyApp(workspace: workspace);
      }
      return MaterialApp(
        title: 'Lolly',
        debugShowCheckedModeBanner: false,
        theme: lollyTheme(Brightness.light),
        darkTheme: lollyTheme(Brightness.dark),
        home: Scaffold(
          body: Center(
            child: state.hasError
                ? Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.storage_outlined, size: 44),
                        const SizedBox(height: 13),
                        Text(switch (state.error) {
                          final FormatException failure => failure.message,
                          _ => 'Lolly couldn’t open your workspace.',
                        }, textAlign: TextAlign.center),
                        const SizedBox(height: 13),
                        FilledButton(
                          onPressed: () =>
                              setState(() => _load = _initialize()),
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
                  )
                : const CircularProgressIndicator(
                    semanticsLabel: 'Opening Lolly',
                  ),
          ),
        ),
      );
    },
  );

  @override
  void dispose() {
    final workspace = _workspace;
    workspace?.dispose();
    workspace?.repository.close();
    super.dispose();
  }
}
