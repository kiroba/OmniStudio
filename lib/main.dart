// ============================================================================
// THE OMNIVERSE & THE KICKBACK: OMNISTUDIO UI (BAREBONES V1)
// Target File: lib/main.dart
// Version: 1.0.0 - Modular Studio & Cross-Industry Creator Shell
// Tag: [FUNDAMENTAL_FEATURE_TAG: LOCALSEND_OMNISTUDIO_V1]
// ============================================================================

import 'dart:async';
import 'dart:io' show File, Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nine_by_nine_maze/nine_by_nine_maze.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:omni_core_ui/omni_core_ui.dart'
    show HubConnection, OmniHubClient, OmniOta;
import 'package:omni_creator_keys/omni_creator_keys.dart';

import 'maze_module/maze_module.dart';
import 'node_connect.dart';
import 'studio_api.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const OmniStudioApp());
}

class OmniStudioApp extends StatelessWidget {
  const OmniStudioApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OmniStudio',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0F172A), // Dark Slate
        primaryColor: const Color(0xFF00FFCC), // Neon Cyan
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF00FFCC),
          secondary: Color(0xFF7209B7),
          surface: Color(0xFF1E293B),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF1E293B),
          elevation: 0,
        ),
      ),
      home: const OmniStudioShell(),
    );
  }
}

class OmniStudioShell extends StatefulWidget {
  const OmniStudioShell({super.key});

  @override
  State<OmniStudioShell> createState() => _OmniStudioShellState();
}

class _OmniStudioShellState extends State<OmniStudioShell> {
  // Navigation State
  int _activeTab = 0; // 0: Project Canvas, 1: Asset Inspector, 2: Manifest & Security, 3: LocalSend Export
  final List<int> _tabHistory = [0];

  // Industry Categories
  String _selectedIndustry = "Arcade Games";
  final List<String> _industries = [
    "Arcade Games",
    "Educator Course Passes",
    "LPE Cosmetic Packs",
    "Puzzle Vaults",
    "Social Deduction & Audio"
  ];

  // Mod Project Form Controls
  final TextEditingController _titleController = TextEditingController(text: "Cyber Runner 2D");
  final TextEditingController _modIdController = TextEditingController(text: "omnimod.alex_studio.cyber_runner_2d");
  final TextEditingController _descController = TextEditingController(text: "Neon platformer with custom Tiled maps and LocalSend P2P racing.");
  final TextEditingController _authorHandleController = TextEditingController(text: "@alex.creative");

  // Asset Mappings (Barebones state)
  final List<Map<String, String>> _spritesheets = [
    {"key": "player_run", "path": "assets/sprites/player_runner.png", "dims": "64x64"},
    {"key": "enemy_drone", "path": "assets/sprites/drone.png", "dims": "32x32"}
  ];

  final List<Map<String, String>> _tilemaps = [
    {"key": "level_1_map", "path": "assets/maps/stage_01.json", "format": "TILED_JSON"}
  ];

  final List<Map<String, String>> _audioBanks = [
    {"key": "bgm_synthwave", "path": "assets/audio/cyber_beat.ogg"}
  ];

  // Security & Hardware State
  final bool _networkAccess = false; // Strictly false for Zero-Trust sandbox
  int _p2pSyncHz = 10;
  // Creator key (session only): the real key path replaces the old
  // simulated enclave placeholder. Memory only — no private key is
  // ever written to disk (§12 rule 6). The key dies with the session.
  final CreatorKeyStore _creatorKeyStore = EphemeralKeyStore();
  bool _isCompiled = false;
  String _statusMessage = "Ready to package .omnimod archive";

  // Maze module (slice 1): creator tooling for the 9x9 maze engine.
  // The module never runs a match — it configures, previews, themes,
  // and exports through the existing Compile & Sign flow.
  String _projectType = 'Maze Game';
  MazeConfig _mazeConfig = MazeConfig();
  MazeThemeMapping _mazeTheme = MazeThemeMapping();
  Maze? _maze;
  RoomEngine? _roomEngine;
  final Map<RoomType, TextEditingController> _mazeThemeKeyControllers = {};
  final Map<RoomType, TextEditingController> _mazeThemePathControllers = {};

  /// True when the current project is a Maze Game under Puzzle Vaults.
  bool get _isMazeProject =>
      _selectedIndustry == 'Puzzle Vaults' && _projectType == 'Maze Game';

  // Local API hook (spec 2026-11-15): desktop only, read-only, loopback.
  StudioApiServer? _studioApi;

  // Omni Node link: token from "Omni Node > Connect apps", kept only in
  // secure storage; status comes from a real node-health check.
  static const FlutterSecureStorage _secureStore = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static const String _nodeTokenKey = 'omnistudio_node_token_v1';
  String _nodeToken = '';
  HubConnection? _nodeConnection;
  bool _nodeChecking = true;

  String get _nodeStatusWords => nodeStatusWords(
        checking: _nodeChecking,
        connection: _nodeConnection,
        hasToken: _nodeToken.isNotEmpty,
      );

  @override
  void initState() {
    super.initState();
    // Maze theme editors: one key/path controller per room type. The
    // listeners keep the theme model in sync without rebuilding on
    // every keystroke.
    for (final RoomType type in RoomType.values) {
      final TextEditingController keyController = TextEditingController(
        text: _mazeTheme.entryFor(type).assetKey,
      );
      final TextEditingController pathController = TextEditingController(
        text: _mazeTheme.entryFor(type).assetPath,
      );
      keyController.addListener(() {
        _mazeTheme = _mazeTheme.withEntry(type, assetKey: keyController.text);
      });
      pathController.addListener(() {
        _mazeTheme =
            _mazeTheme.withEntry(type, assetPath: pathController.text);
      });
      _mazeThemeKeyControllers[type] = keyController;
      _mazeThemePathControllers[type] = pathController;
    }
    if (!kIsWeb &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      unawaited(_startStudioApi());
    }
    unawaited(_loadNodeTokenAndCheck());
  }

  @override
  void dispose() {
    final StudioApiServer? api = _studioApi;
    if (api != null) {
      unawaited(api.stop());
    }
    for (final TextEditingController controller
        in _mazeThemeKeyControllers.values) {
      controller.dispose();
    }
    for (final TextEditingController controller
        in _mazeThemePathControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadNodeTokenAndCheck() async {
    try {
      _nodeToken = await _secureStore.read(key: _nodeTokenKey) ?? '';
    } catch (_) {
      _nodeToken = '';
    }
    await _checkNode();
  }

  /// Real health check against node-health on :9100. Never throws.
  Future<String> _checkNode() async {
    if (mounted) setState(() => _nodeChecking = true);
    HubConnection? result;
    try {
      result = await OmniHubClient(
        host: '127.0.0.1',
        telemetryPort: 9100,
        ipcPort: 5000,
        token: _nodeToken.isEmpty ? null : _nodeToken,
      ).connection();
    } catch (_) {
      result = null;
    }
    if (mounted) {
      setState(() {
        _nodeConnection = result;
        _nodeChecking = false;
      });
    } else {
      _nodeConnection = result;
      _nodeChecking = false;
    }
    return _nodeStatusWords;
  }

  Future<String> _saveNodeToken(String token) async {
    _nodeToken = token.trim();
    try {
      await _secureStore.write(key: _nodeTokenKey, value: _nodeToken);
    } catch (_) {
      // Token still applies this session; storage failure never gates.
    }
    return _checkNode();
  }

  Future<String> _clearNodeToken() async {
    _nodeToken = '';
    try {
      await _secureStore.delete(key: _nodeTokenKey);
    } catch (_) {}
    return _checkNode();
  }

  void _openNodeConnect() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => NodeConnectSheet(
        statusWords: _nodeStatusWords,
        hasToken: _nodeToken.isNotEmpty,
        onSave: _saveNodeToken,
        onClear: _clearNodeToken,
      ),
    );
  }

  Future<void> _startStudioApi() async {
    final StudioApiServer api = StudioApiServer(
      provider: _studioSnapshot,
      version: '5.4.0+540', // matches pubspec version
    );
    _studioApi = api;
    final bool started = await api.start();
    if (!started) return; // Hook stays off; the app runs normally.
    try {
      // Spec: token written to a local token file so a same-machine agent
      // can find it. v1 uses studio_api_token.txt in the working directory.
      await File('studio_api_token.txt').writeAsString(api.token);
    } catch (_) {
      // Token file is a convenience for local callers; never gate the app.
    }
  }

  // Snapshot for the API hook. Form state only — the session creator
  // key is deliberately NOT exposed here.
  Map<String, Object?> _studioSnapshot() {
    return <String, Object?>{
      'state': <String, Object?>{
        'activeTab': _activeTab,
        'selectedIndustry': _selectedIndustry,
        'title': _titleController.text,
        'modId': _modIdController.text,
        'authorHandle': _authorHandleController.text,
        'description': _descController.text,
        'isCompiled': _isCompiled,
        'statusMessage': _statusMessage,
        'hasCreatorKey': _creatorKeyStore.hasKey,
      },
      'library': <String, Object?>{
        'spritesheets': _spritesheets,
        'tilemaps': _tilemaps,
        'audioBanks': _audioBanks,
      },
      // Maze section (slice 2): the module's live state — config, theme,
      // engine pin, and generated-maze facts (null until generated).
      'maze': mazeSnapshotMap(
        config: _mazeConfig,
        theme: _mazeTheme,
        maze: _maze,
      ),
    };
  }

  void _switchTab(int newIndex) {
    if (_activeTab != newIndex) {
      setState(() {
        _activeTab = newIndex;
        _tabHistory.add(newIndex);
      });
    }
  }

  bool _handleBackNavigation() {
    if (_tabHistory.length > 1) {
      setState(() {
        _tabHistory.removeLast();
        _activeTab = _tabHistory.last;
      });
      return false; // Handled internally
    }
    return true; // Allow OS default back / exit
  }

  /// Generate a fresh random maze from the current maze config, plus
  /// the room engine for it. The engine has no seed, so every tap
  /// produces a new maze; the pack carries the config, not the map.
  void _generateMaze() {
    final ({Maze maze, RoomEngine engine}) result = _mazeConfig.generate();
    setState(() {
      _maze = result.maze;
      _roomEngine = result.engine;
    });
  }

  /// Maze manifest fields for the pack, using the template's field
  /// names (maze_config, theme_mappings, engine_dependency). The export
  /// flow is simulated (see _compileAndExportPackage); these are the
  /// fields a real compiler would sign into the pack.
  Map<String, Object?> _mazeManifestFields() {
    return <String, Object?>{
      'maze_config': _mazeConfig.toManifestMap(),
      'theme_mappings': _mazeTheme.toManifestMap(),
      'engine_dependency': const <String, Object?>{
        'package': 'nine_by_nine_maze',
        'version': '0.1.0',
        'source': <String, String>{
          'git': 'https://github.com/kiroba/The-Omniverse',
          'path': 'packages/nine_by_nine_maze',
        },
      },
    };
  }

  void _compileAndExportPackage() {
    // Computed synchronously, before the async gap: the delayed
    // callback reports the manifest fields, it does not re-read state.
    // The flow itself stays simulated, as today.
    final String mazeSummary;
    if (_isMazeProject) {
      final Map<String, Object?> mazeConfigMap =
          _mazeManifestFields()['maze_config'] as Map<String, Object?>;
      mazeSummary = ' — Maze Game: band ${mazeConfigMap['band']}, '
          '${mazeConfigMap['match_length_minutes']} min match, secrets '
          'unlock ${mazeConfigMap['match_midpoint_minutes']} min, theme '
          '${_mazeTheme.mappedCount}/5 room types with assets, '
          'engine nine_by_nine_maze 0.1.0';
    } else {
      mazeSummary = '';
    }
    setState(() {
      _statusMessage = "Generating SHA-256 Merkle Root & Signing with Ed25519 session key...";
    });

    Future.delayed(const Duration(milliseconds: 1200), () {
      if (!mounted) return;
      setState(() {
        _isCompiled = true;
        _statusMessage = "SIMULATED — no file was written: package would compile & sign at /workspace/scratch/quarantine/${_modIdController.text}.omnimod$mazeSummary";
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Simulated compile — no file was written."),
          backgroundColor: Color(0xFF00FFCC),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _tabHistory.length <= 1,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _handleBackNavigation();
        }
      },
      child: KeyboardListener(
        focusNode: FocusNode()..requestFocus(),
        onKeyEvent: (KeyEvent event) {
          if (event is KeyDownEvent) {
            if (event.logicalKey == LogicalKeyboardKey.escape ||
                (HardwareKeyboard.instance.isAltPressed &&
                    event.logicalKey == LogicalKeyboardKey.arrowLeft)) {
              _handleBackNavigation();
            }
          }
        },
        child: Scaffold(
          appBar: AppBar(
            leading: _tabHistory.length > 1
                ? IconButton(
                    icon: const Icon(Icons.arrow_back, color: Color(0xFF00FFCC)),
                    tooltip: 'Back (Esc / Alt+Left)',
                    onPressed: _handleBackNavigation,
                  )
                : const Icon(Icons.build_outlined, color: Color(0xFF00FFCC)),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'OmniStudio',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
                Text(
                  'Industry Target: $_selectedIndustry',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),
            actions: [
              // Real Node status; tap to connect. Narrow phones: icon
              // only so the title keeps its room, still tappable.
              if (MediaQuery.sizeOf(context).width >= 400)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: ActionChip(
                    avatar: Icon(
                      nodeIsConnected(_nodeConnection)
                          ? Icons.link
                          : Icons.link_off,
                      size: 14,
                    ),
                    label: Text(
                      _nodeStatusWords,
                      style: const TextStyle(
                          fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                    onPressed: _openNodeConnect,
                  ),
                )
              else
                IconButton(
                  icon: Icon(
                    nodeIsConnected(_nodeConnection)
                        ? Icons.link
                        : Icons.link_off,
                    color: const Color(0xFF00FFCC),
                    size: 18,
                  ),
                  tooltip: _nodeStatusWords,
                  onPressed: _openNodeConnect,
                ),
              PopupMenuButton<String>(
                tooltip: 'More',
                onSelected: (value) {
                  if (value == 'check_updates') OmniOta.checkAndPrompt(context);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem<String>(
                    value: 'check_updates',
                    child: ListTile(
                      leading: Icon(Icons.system_update),
                      title: Text('Check for updates'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ],
              ),
            ],
          ),
          body: Column(
            children: [
              // Industry Selector Ribbon
              Container(
                // Grows with the system font size so the chips aren't clipped.
                height: 12 + MediaQuery.textScalerOf(context).scale(36).clamp(36.0, 72.0).toDouble(),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                color: const Color(0xFF1E293B),
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: _industries.length,
                  itemBuilder: (context, index) {
                    final industry = _industries[index];
                    final isSelected = _selectedIndustry == industry;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8.0),
                      child: ChoiceChip(
                        label: Text(industry, style: TextStyle(fontSize: 12, color: isSelected ? Colors.black : Colors.white)),
                        selected: isSelected,
                        selectedColor: const Color(0xFF00FFCC),
                        backgroundColor: const Color(0xFF0F172A),
                        onSelected: (selected) {
                          if (selected) {
                            setState(() => _selectedIndustry = industry);
                          }
                        },
                      ),
                    );
                  },
                ),
              ),

              // Project type row: only Puzzle Vaults has a project type
              // in slice 1 — Maze Game, the 9x9 maze creator module.
              if (_selectedIndustry == 'Puzzle Vaults')
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  color: const Color(0xFF1E293B),
                  child: Row(
                    children: [
                      const Text(
                        'Project type:',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text(
                          'Maze Game',
                          style: TextStyle(fontSize: 12, color: Colors.black),
                        ),
                        selected: _projectType == 'Maze Game',
                        selectedColor: const Color(0xFF00FFCC),
                        backgroundColor: const Color(0xFF0F172A),
                        onSelected: (selected) {
                          if (selected) {
                            setState(() => _projectType = 'Maze Game');
                          }
                        },
                      ),
                    ],
                  ),
                ),

              // Main Workspace Body
              Expanded(child: _buildActiveWorkspace()),
            ],
          ),
          bottomNavigationBar: BottomNavigationBar(
            currentIndex: _activeTab,
            onTap: _switchTab,
            type: BottomNavigationBarType.fixed,
            backgroundColor: const Color(0xFF1E293B),
            selectedItemColor: const Color(0xFF00FFCC),
            unselectedItemColor: Colors.grey,
            items: const [
              BottomNavigationBarItem(icon: Icon(Icons.dashboard_customize), label: 'Canvas'),
              BottomNavigationBarItem(icon: Icon(Icons.collections), label: 'Assets'),
              BottomNavigationBarItem(icon: Icon(Icons.security), label: 'Manifest'),
              BottomNavigationBarItem(icon: Icon(Icons.wifi_tethering), label: 'LocalSend'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActiveWorkspace() {
    switch (_activeTab) {
      case 0:
        return _buildCanvasView();
      case 1:
        return _buildAssetInspectorView();
      case 2:
        return _buildManifestSecurityView();
      case 3:
        return _buildLocalSendExportView();
      default:
        return _buildCanvasView();
    }
  }

  // View 1: 2D Interactive Canvas Preview
  Widget _buildCanvasView() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 220,
            width: double.infinity,
            decoration: BoxDecoration(
              color: const Color(0xFF111827),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF00FFCC).withValues(alpha: 0.4), width: 1.5),
            ),
            child: Stack(
              children: [
                Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.videogame_asset, size: 48, color: Color(0xFF00FFCC)),
                      const SizedBox(height: 8),
                      Text(
                        '2D canvas preview — not live yet',
                        style: TextStyle(color: Colors.grey.shade400, fontSize: 13),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'The Brawler preview (engine spec S1) is the first live preview.',
                        style: TextStyle(color: Color(0xFF00FFCC), fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    color: Colors.black54,
                    child: const Text('PLACEHOLDER', style: TextStyle(color: Colors.greenAccent, fontSize: 10)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (_isMazeProject) _buildMazeConfigSection(),
        ],
      ),
    );
  }

  // Maze Game section (Canvas): the three engine-supported knobs, the
  // fixed engine facts as facts, Generate, and the 2D layer preview.
  Widget _buildMazeConfigSection() {
    final Maze? maze = _maze;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        const Text(
          'Maze Game',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
            color: Color(0xFF00FFCC),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Fixed by the engine: ${MazeConfig.structureSize}x${MazeConfig.structureSize}x${MazeConfig.structureSize} structure • '
          '${MazeConfig.roomCount} rooms • ${MazeConfig.bossCount} bosses • '
          '${MazeConfig.secretCount} secrets • fresh random every run (no seed).',
          style: const TextStyle(fontSize: 12, color: Colors.grey),
        ),
        const SizedBox(height: 12),
        const Text(
          'Difficulty band',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: DifficultyBand.values.map((DifficultyBand band) {
            final bool selected = _mazeConfig.band == band;
            return ChoiceChip(
              label: Text(
                '${_bandLabel(band)} (x${band.hazardMultiplier})',
                style: TextStyle(
                  color: selected ? Colors.black : Colors.white,
                ),
              ),
              selected: selected,
              selectedColor: const Color(0xFF00FFCC),
              backgroundColor: const Color(0xFF0F172A),
              onSelected: (value) {
                if (value) {
                  setState(() => _mazeConfig = _mazeConfig.withBand(band));
                }
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        Text(
          'Match length: ${_mazeConfig.matchLengthMinutes} min',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        Slider(
          value: _mazeConfig.matchLengthMinutes.toDouble(),
          min: 15,
          max: 180,
          divisions: 33,
          label: '${_mazeConfig.matchLengthMinutes} min',
          onChanged: (value) => setState(
            () => _mazeConfig = _mazeConfig.withMatchLength(value.toInt()),
          ),
        ),
        Text(
          'Secret unlock (midpoint): ${_mazeConfig.matchMidpointMinutes} min',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        Slider(
          value: _mazeConfig.matchMidpointMinutes.toDouble(),
          min: 1,
          max: _mazeConfig.matchLengthMinutes.toDouble(),
          divisions: _mazeConfig.matchLengthMinutes - 1,
          label: '${_mazeConfig.matchMidpointMinutes} min',
          onChanged: (value) => setState(
            () => _mazeConfig = _mazeConfig.withMatchMidpoint(value.toInt()),
          ),
        ),
        const SizedBox(height: 8),
        ElevatedButton.icon(
          onPressed: _generateMaze,
          icon: const Icon(Icons.casino),
          label: const Text('Generate maze'),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF00FFCC),
            foregroundColor: Colors.black,
            minimumSize: const Size(double.infinity, 48),
          ),
        ),
        if (maze != null) ...[
          const SizedBox(height: 16),
          Text(
            'Generated maze — ${_mazeConfig.band.name} band • match '
            '${_mazeConfig.matchLengthMinutes} min • secrets unlock at '
            '${_mazeConfig.matchMidpointMinutes} min',
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
          if (_roomEngine != null)
            Text(
              'Room engine ready — secrets unlock at '
              '${_roomEngine!.matchMidpoint.inMinutes} min.',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          const SizedBox(height: 8),
          MazeLayerPreview(
            key: ValueKey<int>(maze.hashCode),
            maze: maze,
          ),
        ],
      ],
    );
  }

  static String _bandLabel(DifficultyBand band) {
    final String name = band.name;
    return '${name[0].toUpperCase()}${name.substring(1)}';
  }

  // View 2: Asset Inspector & Mapping
  Widget _buildAssetInspectorView() {
    return ListView(
      padding: const EdgeInsets.all(16.0),
      children: [
        const Text('Spritesheets & Atlases', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF00FFCC))),
        const SizedBox(height: 8),
        ..._spritesheets.map((sprite) => Card(
              color: const Color(0xFF1E293B),
              child: ListTile(
                leading: const Icon(Icons.image, color: Color(0xFF00FFCC)),
                title: Text(sprite['key']!, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${sprite['path']} (${sprite['dims']})'),
              ),
            )),
        const SizedBox(height: 16),
        const Text('Tilemaps (Tiled JSON)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF00FFCC))),
        const SizedBox(height: 8),
        ..._tilemaps.map((map) => Card(
              color: const Color(0xFF1E293B),
              child: ListTile(
                leading: const Icon(Icons.map, color: Color(0xFF7209B7)),
                title: Text(map['key']!, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${map['path']} [${map['format']}]'),
              ),
            )),
        if (_isMazeProject) ...[
          const SizedBox(height: 16),
          const Text('Maze Theme', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF00FFCC))),
          const SizedBox(height: 4),
          const Text(
            'A theme supplies what the room state is — one asset key (and optional path) per room type.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 8),
          ...RoomType.values.map(_buildMazeThemeRow),
        ],
      ],
    );
  }

  /// One Maze Theme row: room-type swatch plus its asset key/path
  /// fields, reusing the Assets tab's key/path mapping pattern.
  Widget _buildMazeThemeRow(RoomType type) {
    return Card(
      color: const Color(0xFF1E293B),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  color: _mazeThemeSwatch(type),
                ),
                const SizedBox(width: 8),
                Text(
                  type.name,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _mazeThemeKeyControllers[type],
              decoration: const InputDecoration(
                labelText: 'Asset key',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _mazeThemePathControllers[type],
              decoration: const InputDecoration(
                labelText: 'Asset path (optional)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Color _mazeThemeSwatch(RoomType type) {
    return switch (type) {
      RoomType.normal => Colors.grey.shade800,
      RoomType.hazard => Colors.orange.shade800,
      RoomType.secret => Colors.purple.shade700,
      RoomType.boss => Colors.red.shade900,
      RoomType.heart => Colors.green.shade600,
    };
  }

  // View 3: Manifest & Zero-Trust Security Settings
  Widget _buildManifestSecurityView() {
    return ListView(
      padding: const EdgeInsets.all(16.0),
      children: [
        const Text('Mod Metadata Configuration', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF00FFCC))),
        const SizedBox(height: 12),
        TextField(controller: _titleController, decoration: const InputDecoration(labelText: 'Mod Title', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        TextField(controller: _modIdController, decoration: const InputDecoration(labelText: 'Unique Mod ID', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        TextField(controller: _authorHandleController, decoration: const InputDecoration(labelText: 'Author Handle', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        TextField(controller: _descController, maxLines: 2, decoration: const InputDecoration(labelText: 'Description', border: OutlineInputBorder())),
        if (_isMazeProject) ...[
          const SizedBox(height: 20),
          Card(
            color: const Color(0xFF1E293B),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Maze Game config', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF00FFCC))),
                  const SizedBox(height: 6),
                  Text('Band: ${_mazeConfig.band.name} (hazard x${_mazeConfig.band.hazardMultiplier})'),
                  Text('Match length: ${_mazeConfig.matchLengthMinutes} min'),
                  Text('Secret unlock: ${_mazeConfig.matchMidpointMinutes} min'),
                  Text('Theme: ${_mazeTheme.mappedCount}/5 room types with assets'),
                  const Text('Engine: nine_by_nine_maze 0.1.0 (tag nine_by_nine_maze-v0.1.0)'),
                  Text(_maze == null
                      ? 'No maze generated yet — generate one from the Canvas tab.'
                      : 'Maze generated — see the Canvas tab preview.'),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        const Text('Zero-Trust Sandbox Constraints', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF00FFCC))),
        SwitchListTile(
          title: const Text('Direct Internet Network Access'),
          subtitle: const Text('Strictly false. Network is routed through local IPC (127.0.0.1:9200).'),
          value: _networkAccess,
          onChanged: null, // Hard-locked false
          secondary: const Icon(Icons.block, color: Colors.redAccent),
        ),
        ListTile(
          title: const Text('P2P State Sync Frequency'),
          subtitle: Text('$_p2pSyncHz Hz (Updates per second)'),
          trailing: SizedBox(
            width: 120,
            child: Slider(
              value: _p2pSyncHz.toDouble(),
              min: 1,
              max: 30,
              divisions: 29,
              onChanged: (v) => setState(() => _p2pSyncHz = v.toInt()),
            ),
          ),
        ),
      ],
    );
  }

  // View 4: LocalSend Export & Subnet Broadcast
  Widget _buildLocalSendExportView() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Card(
            color: const Color(0xFF1E293B),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Creator key (session only)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF00FFCC))),
                  const SizedBox(height: 8),
                  if (_creatorKeyStore.currentKey == null) ...[
                    const Text('No creator key in this session. Create one to sign manifests — it lives in memory only and is forgotten when Studio closes. No private key is ever written to disk.', style: TextStyle(color: Colors.grey, fontSize: 12)),
                    const SizedBox(height: 8),
                    ElevatedButton.icon(
                      onPressed: () async {
                        await _creatorKeyStore.createKey();
                        setState(() {});
                      },
                      icon: const Icon(Icons.key),
                      label: const Text('Create creator key'),
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00FFCC), foregroundColor: Colors.black),
                    ),
                  ] else ...[
                    Text('Ed25519 Key: ${_creatorKeyStore.currentKey!.fingerprint}...', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                    const SizedBox(height: 4),
                    Text('Key ID: ${_creatorKeyStore.currentKey!.keyId}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                    const SizedBox(height: 8),
                    const Text('Session only — closes with Studio. No attestation yet: the platform key is not pinned, so nothing here is HUMAN_VERIFIED.', style: TextStyle(color: Colors.grey, fontSize: 12)),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () {
                        _creatorKeyStore.wipe();
                        setState(() {});
                      },
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Forget key'),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _compileAndExportPackage,
            icon: const Icon(Icons.archive),
            label: const Text('Compile & Sign .omnimod Archive (Simulated)'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00FFCC),
              foregroundColor: Colors.black,
              minimumSize: const Size(double.infinity, 48),
            ),
          ),
          const SizedBox(height: 16),
          Text(_statusMessage, style: TextStyle(fontSize: 12, color: _isCompiled ? Colors.greenAccent : Colors.grey)),
        ],
      ),
    );
  }
}
