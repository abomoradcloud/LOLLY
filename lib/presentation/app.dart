import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../application/workspace.dart';
import '../domain/models.dart';
import '../platform/floating_companion.dart';
import '../platform/platform_services.dart';
import 'compact_companion.dart';
import 'dashboard.dart';
import 'design.dart';
import 'focus_page.dart';
import 'progress_pages.dart';
import 'settings.dart';
import 'tasks.dart';

enum WorkspacePage {
  overview('/', 'Dashboard', Icons.grid_view_rounded),
  tasks('/tasks', 'Tasks', Icons.checklist_rounded),
  focus('/focus', 'Focus', Icons.timer_outlined),
  statistics('/statistics', 'Statistics', Icons.bar_chart_rounded),
  achievements('/achievements', 'Achievements', Icons.emoji_events_outlined),
  studio('/studio', 'Character Studio', Icons.palette_outlined),
  settings('/settings', 'Settings', Icons.settings_outlined);

  const WorkspacePage(this.path, this.title, this.icon);
  final String path, title;
  final IconData icon;
}

class LollyApp extends StatefulWidget {
  const LollyApp({super.key, required this.workspace});
  final Workspace workspace;

  @override
  State<LollyApp> createState() => _LollyAppState();
}

class _LollyAppState extends State<LollyApp> with WidgetsBindingObserver {
  late final _router = WorkspaceRouter(widget.workspace);
  late final _config = RouterConfig(
    routerDelegate: _router,
    routeInformationParser: const WorkspaceLocations(),
    routeInformationProvider: PlatformRouteInformationProvider(
      initialRouteInformation: RouteInformation(
        uri: Uri.parse(
          WidgetsBinding.instance.platformDispatcher.defaultRouteName,
        ),
      ),
    ),
    backButtonDispatcher: RootBackButtonDispatcher(),
  );
  bool _suspended = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _suspended = true;
      if (!_router.companion.visible) {
        widget.workspace.setCharacterVisible(false);
      }
    } else if (state == AppLifecycleState.resumed && _suspended) {
      _suspended = false;
      unawaited(widget.workspace.tick(resumed: true));
      widget.workspace.setCharacterVisible(true);
      widget.workspace.touch();
      unawaited(_router.refreshAndroidPermissions());
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.workspace,
    builder: (context, _) => MaterialApp.router(
      title: 'Lolly',
      debugShowCheckedModeBanner: false,
      theme: lollyTheme(Brightness.light),
      darkTheme: lollyTheme(Brightness.dark),
      themeMode: switch (widget.workspace.settings.style) {
        Style.system => ThemeMode.system,
        Style.light => ThemeMode.light,
        Style.dark => ThemeMode.dark,
      },
      routerConfig: _config,
      builder: (context, child) => Listener(
        onPointerDown: (_) => widget.workspace.touch(),
        child: Focus(
          canRequestFocus: false,
          onKeyEvent: (_, _) {
            widget.workspace.touch();
            return KeyEventResult.ignored;
          },
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    ),
  );

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_config.routeInformationProvider
        case final PlatformRouteInformationProvider provider) {
      provider.dispose();
    }
    _router.dispose();
    super.dispose();
  }
}

class WorkspaceLocations extends RouteInformationParser<WorkspacePage> {
  const WorkspaceLocations();
  @override
  Future<WorkspacePage> parseRouteInformation(
    RouteInformation routeInformation,
  ) => SynchronousFuture(
    WorkspacePage.values
            .where((value) => value.path == routeInformation.uri.path)
            .firstOrNull ??
        WorkspacePage.overview,
  );
  @override
  RouteInformation restoreRouteInformation(WorkspacePage configuration) =>
      RouteInformation(uri: Uri(path: configuration.path));
}

class WorkspaceRouter extends RouterDelegate<WorkspacePage>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<WorkspacePage> {
  WorkspaceRouter(this.workspace) {
    companion.attach();
    if (workspace.platform.hasAndroidCompanion) {
      androidFocusChannel.setMethodCallHandler((call) async {
        if (call.method == 'openFocus') go(WorkspacePage.focus);
      });
      unawaited(_loadAndroidCompanion());
    }
  }
  final Workspace workspace;
  final _stageKey = GlobalKey();
  WorkspacePage _active = WorkspacePage.overview;
  String? _task;
  late final FloatingCompanion companion = FloatingCompanion(
    workspace,
    onOpen: () => go(WorkspacePage.overview),
    onQuickAdd: () {
      final context = navigatorKey.currentState?.overlay?.context;
      if (context != null) unawaited(editTask(context, workspace));
    },
  );

  @override
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  @override
  WorkspacePage get currentConfiguration => _active;

  @override
  Future<void> setNewRoutePath(WorkspacePage configuration) {
    _active = configuration;
    return SynchronousFuture(null);
  }

  Future<void> _loadAndroidCompanion() async {
    try {
      if (await androidFocusChannel.invokeMethod<bool>('takeOpenFocus') ==
              true &&
          !_disposed) {
        go(WorkspacePage.focus);
      }
      await refreshAndroidPermissions();
    } on PlatformException catch (error, stack) {
      workspace.logError(error, stack);
    }
  }

  bool _disposed = false;

  Future<void> refreshAndroidPermissions() async {
    if (!workspace.platform.hasAndroidCompanion) return;
    try {
      await workspace.platform.refreshPermissions();
      if (_disposed) return;
      workspace.refreshFocusCompanion();
      notifyListeners();
    } on PlatformException catch (error, stack) {
      workspace.logError(error, stack);
    }
  }

  void go(WorkspacePage page) {
    if (_active == page) return;
    if (page == WorkspacePage.overview) workspace.touch();
    _active = page;
    notifyListeners();
  }

  void focusTask(Task task) {
    _task = task.id;
    _active = WorkspacePage.focus;
    notifyListeners();
  }

  @override
  Future<bool> popRoute() async {
    if (await navigatorKey.currentState?.maybePop() ?? false) return true;
    if (_active == WorkspacePage.overview) return false;
    go(WorkspacePage.overview);
    return true;
  }

  @override
  Widget build(BuildContext context) => Navigator(
    key: navigatorKey,
    pages: [
      MaterialPage<void>(
        key: const ValueKey('workspace-shell'),
        child: ListenableBuilder(
          listenable: Listenable.merge([workspace, companion]),
          builder: (context, _) {
            void toggle() => unawaited(companion.toggle());
            final Widget content = switch (_active) {
              WorkspacePage.overview => Dashboard(
                workspace: workspace,
                stageKey: workspace.platform.hasPageCompanion
                    ? _stageKey
                    : null,
                onFocus: focusTask,
                showTasks: () => go(WorkspacePage.tasks),
                toggleCompanion: toggle,
                floating: companion.visible,
              ),
              WorkspacePage.tasks => TasksPage(
                workspace: workspace,
                onFocus: focusTask,
              ),
              WorkspacePage.focus => FocusPage(
                workspace: workspace,
                taskId: _task,
                onTaskChanged: (task) {
                  _task = task;
                  notifyListeners();
                },
              ),
              WorkspacePage.statistics => StatisticsPage(workspace: workspace),
              WorkspacePage.achievements => AchievementsPage(
                workspace: workspace,
              ),
              WorkspacePage.studio => StudioPage(workspace: workspace),
              WorkspacePage.settings => SettingsPage(
                workspace: workspace,
                toggleCompanion: toggle,
                floating: companion.visible,
              ),
            };
            return _WorkspaceShell(
              active: _active,
              workspace: workspace,
              go: go,
              content: content,
              toggleCompanion: toggle,
              stageKey: _stageKey,
            );
          },
        ),
      ),
    ],
    onDidRemovePage: (_) {},
  );

  @override
  void dispose() {
    _disposed = true;
    if (workspace.platform.hasAndroidCompanion) {
      androidFocusChannel.setMethodCallHandler(null);
    }
    companion.dispose();
    super.dispose();
  }
}

class _WorkspaceShell extends StatefulWidget {
  const _WorkspaceShell({
    required this.active,
    required this.workspace,
    required this.go,
    required this.content,
    required this.toggleCompanion,
    required this.stageKey,
  });
  final WorkspacePage active;
  final Workspace workspace;
  final ValueChanged<WorkspacePage> go;
  final Widget content;
  final VoidCallback toggleCompanion;
  final GlobalKey stageKey;

  @override
  State<_WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<_WorkspaceShell> {
  final _scroll = ScrollController();
  bool _stageVisible = true;
  bool _measurementScheduled = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_measureStageAfterLayout);
  }

  void _measureStageAfterLayout() {
    if (!widget.workspace.platform.hasPageCompanion ||
        widget.active != WorkspacePage.overview ||
        _measurementScheduled) {
      return;
    }
    _measurementScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measurementScheduled = false;
      _updateStageVisibility();
    });
  }

  void _updateStageVisibility() {
    if (!mounted || !widget.workspace.platform.hasPageCompanion) return;
    final stageContext = widget.stageKey.currentContext;
    final stage = stageContext?.findRenderObject();
    final viewport = stageContext == null
        ? null
        : Scrollable.maybeOf(stageContext)?.context.findRenderObject();
    if (stage is! RenderBox ||
        !stage.hasSize ||
        viewport is! RenderBox ||
        !viewport.hasSize) {
      return;
    }
    final visible = (stage.localToGlobal(Offset.zero) & stage.size).overlaps(
      viewport.localToGlobal(Offset.zero) & viewport.size,
    );
    if (visible != _stageVisible) setState(() => _stageVisible = visible);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limits) {
      final _WorkspaceShell(
        :active,
        :workspace,
        :go,
        :content,
        :toggleCompanion,
      ) = widget;
      final wide = limits.maxWidth >= 760;
      final margin = wide ? 30.0 : 16.0;
      _measureStageAfterLayout();
      final showCompanion =
          workspace.platform.hasPageCompanion &&
          workspace.timer.status != RunStatus.ready &&
          (active != WorkspacePage.overview || !_stageVisible);
      return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyN, control: true): () =>
              editTask(context, workspace),
          const SingleActivator(LogicalKeyboardKey.keyN, meta: true): () =>
              editTask(context, workspace),
          if (workspace.platform.hasFloatingCompanion)
            const SingleActivator(
              LogicalKeyboardKey.keyL,
              control: true,
              shift: true,
            ): toggleCompanion,
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            appBar: wide
                ? null
                : AppBar(
                    title: const Text(
                      'لولي  /  Lolly',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    actions: [
                      IconButton(
                        tooltip: 'New task',
                        onPressed: () => editTask(context, workspace),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
            drawer: wide
                ? null
                : Drawer(
                    child: _Sidebar(
                      active: active,
                      workspace: workspace,
                      go: (page) {
                        Navigator.of(context).maybePop();
                        go(page);
                      },
                    ),
                  ),
            body: SafeArea(
              top: wide,
              bottom: false,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (wide)
                    SizedBox(
                      width: 215,
                      child: _Sidebar(
                        active: active,
                        workspace: workspace,
                        go: go,
                      ),
                    ),
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Column(
                          children: [
                            if (workspace.error case final String message)
                              MaterialBanner(
                                content: Text(message),
                                actions: [
                                  TextButton(
                                    onPressed: workspace.dismissError,
                                    child: const Text('Dismiss'),
                                  ),
                                ],
                              ),
                            Expanded(
                              child: Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 1280,
                                  ),
                                  child: SingleChildScrollView(
                                    key: PageStorageKey(active.path),
                                    controller: _scroll,
                                    padding: EdgeInsets.fromLTRB(
                                      margin,
                                      wide ? 31 : 14,
                                      margin,
                                      27,
                                    ),
                                    child: SizedBox(
                                      width: double.infinity,
                                      child: content,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (showCompanion)
                          PositionedDirectional(
                            end: margin,
                            bottom: 12,
                            child: CompactCompanion(
                              key: const ValueKey('page-companion'),
                              workspace: workspace,
                              onOpen: () => go(WorkspacePage.focus),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            bottomNavigationBar: wide
                ? null
                : NavigationBar(
                    selectedIndex: switch (active) {
                      WorkspacePage.overview => 0,
                      WorkspacePage.tasks => 1,
                      WorkspacePage.focus => 2,
                      _ => 3,
                    },
                    onDestinationSelected: (index) => go(
                      const [
                        WorkspacePage.overview,
                        WorkspacePage.tasks,
                        WorkspacePage.focus,
                        WorkspacePage.settings,
                      ][index],
                    ),
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.grid_view_rounded),
                        label: 'Home',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.checklist),
                        label: 'Tasks',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.timer_outlined),
                        label: 'Focus',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.settings_outlined),
                        label: 'Settings',
                      ),
                    ],
                  ),
          ),
        ),
      );
    },
  );
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.active,
    required this.workspace,
    required this.go,
  });
  final WorkspacePage active;
  final Workspace workspace;
  final ValueChanged<WorkspacePage> go;

  @override
  Widget build(BuildContext context) {
    final progress = workspace.progress;
    return Material(
      color: plum,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(13, 22, 13, 15),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 0, 23),
              child: Row(
                children: [
                  Container(
                    width: 39,
                    height: 39,
                    decoration: BoxDecoration(
                      color: turquoise,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.auto_awesome_rounded,
                      color: plum,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'لولي  /  Lolly',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 19,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            for (final page in WorkspacePage.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: ListTile(
                  visualDensity: const VisualDensity(vertical: -2),
                  selected: active == page,
                  selectedTileColor: const Color(0xff4c3860),
                  selectedColor: turquoise,
                  iconColor: const Color(0xffd9c6df),
                  textColor: const Color(0xffefe4f1),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  minLeadingWidth: 21,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                  leading: Icon(page.icon, size: 20),
                  title: Text(
                    page.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  onTap: () => go(page),
                ),
              ),
            const SizedBox(height: 18),
            const Divider(color: Color(0xff594569)),
            ListTile(
              textColor: const Color(0xffefe4f1),
              iconColor: gold,
              leading: const Icon(Icons.toll_outlined, size: 19),
              minLeadingWidth: 18,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              title: Text(
                'Level ${progress.level} · ${progress.coins} coins',
                style: const TextStyle(fontSize: 12),
              ),
              onTap: () => go(WorkspacePage.achievements),
            ),
          ],
        ),
      ),
    );
  }
}
