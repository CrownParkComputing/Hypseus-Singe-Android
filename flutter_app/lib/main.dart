import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hypseus_bridge/hypseus_bridge.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

void main() {
  runApp(const RetroBluthApp());
}

class RetroBluthApp extends StatelessWidget {
  const RetroBluthApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Retro-Bluth',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xff55d6be),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xff10131a),
        useMaterial3: true,
      ),
      home: const LibraryScreen(),
    );
  }
}

class GamePack {
  GamePack({
    required this.id,
    required this.title,
    required this.directory,
    required this.framefile,
    required this.gameType,
    this.script,
    this.scriptIsZip = false,
    this.isDemo = false,
  });

  final String id;
  final String title;
  final String directory;
  final String framefile;
  final String gameType;
  final String? script;
  final bool scriptIsZip;
  final bool isDemo;

  bool get isSinge => script != null;
}

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  bool _loading = true;
  bool _launching = false;
  String _status = 'Preparing the Hypseus runtime…';
  String _documentsPath = '';
  String _homeDir = '';
  String _demoDir = '';
  List<GamePack> _packs = const [];

  @override
  void initState() {
    super.initState();
    HypseusBridge.setExitHandler((code) {
      SystemChrome.setPreferredOrientations(const []);
      if (!mounted) return;
      setState(() {
        _launching = false;
        _status = 'Emulator exited with code $code.';
      });
    });
    _prepare();
  }

  Future<void> _prepare() async {
    setState(() {
      _loading = true;
      _status = 'Preparing the Hypseus runtime…';
    });
    try {
      final support = await getApplicationSupportDirectory();
      final documents = await getApplicationDocumentsDirectory();
      _documentsPath = documents.path;
      _homeDir = p.join(support.path, 'hypseus-home');
      _demoDir = p.join(support.path, 'demo-disc');
      await Directory(_homeDir).create(recursive: true);
      await Directory(_demoDir).create(recursive: true);
      await _copyBundledTree('assets/runtime/', _homeDir);
      await _copyBundledTree('assets/demo_disc/', _demoDir);
      for (final name in ['ram', 'roms', 'logs', 'screenshots']) {
        await Directory(p.join(_homeDir, name)).create(recursive: true);
      }
      await _scan();
    } catch (error) {
      setState(() {
        _loading = false;
        _status = 'Setup failed: $error';
      });
    }
  }

  Future<void> _copyBundledTree(String prefix, String destinationRoot) async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final keys = manifest.listAssets().where((key) => key.startsWith(prefix)).toList();
    for (final key in keys) {
      final relative = key.substring(prefix.length);
      if (relative.isEmpty) continue;
      final target = File(p.join(destinationRoot, relative));
      await target.parent.create(recursive: true);
      final data = await rootBundle.load(key);
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      if (!await target.exists() || await target.length() != bytes.length) {
        await target.writeAsBytes(bytes, flush: true);
      }
    }
  }

  Future<void> _scan() async {
    setState(() {
      _loading = true;
      _status = 'Scanning laserdisc packs…';
    });
    final packs = <GamePack>[];
    final demo = await _demoPack();
    if (demo != null) packs.add(demo);

    final documents = Directory(_documentsPath);
    if (await documents.exists()) {
      await for (final entity in documents.list(followLinks: false)) {
        if (entity is! Directory) continue;
        await _scanDirectoryTree(entity, packs, depth: 0);
      }
    }

    packs.sort((a, b) {
      if (a.isDemo != b.isDemo) return a.isDemo ? -1 : 1;
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });
    setState(() {
      _packs = packs;
      _loading = false;
      _status = packs.isEmpty
          ? 'No laserdisc packs found.'
          : '${packs.length} pack${packs.length == 1 ? '' : 's'} ready.';
    });
  }

  Future<void> _scanDirectoryTree(Directory directory, List<GamePack> packs, {required int depth}) async {
    final pack = await _inspectPackDirectory(directory);
    if (pack != null) {
      final key = pack.framefile;
      if (!packs.any((existing) => existing.framefile == key)) packs.add(pack);
      return;
    }
    if (depth >= 3) return;
    await for (final child in directory.list(followLinks: false)) {
      if (child is Directory) {
        await _scanDirectoryTree(child, packs, depth: depth + 1);
      }
    }
  }

  Future<GamePack?> _inspectPackDirectory(Directory directory) async {
    final entries = await directory.list(followLinks: false).toList();
    final files = entries.whereType<File>().toList();
    File? framefile;
    for (final file in files.where((file) => file.path.toLowerCase().endsWith('.txt'))) {
      if (await _looksLikeFramefile(file)) {
        framefile = file;
        break;
      }
    }
    if (framefile == null) return null;

    final stem = p.basenameWithoutExtension(framefile.path);
    final folder = p.basename(directory.path);
    final singeScripts = files.where((file) => file.path.toLowerCase().endsWith('.singe')).toList();
    File? script = _bestNamed(singeScripts, stem, folder);
    var scriptIsZip = false;
    if (script == null) {
      final zips = files.where((file) => file.path.toLowerCase().endsWith('.zip')).toList();
      script = _bestNamed(zips, stem, folder);
      scriptIsZip = script != null;
    }

    final id = stem.toLowerCase();
    final gameType = script == null ? _nativeGameType(id) : 'singe';
    return GamePack(
      id: id,
      title: _displayTitle(stem),
      directory: directory.path,
      framefile: framefile.path,
      gameType: gameType,
      script: script?.path,
      scriptIsZip: scriptIsZip,
    );
  }

  File? _bestNamed(List<File> files, String stem, String folder) {
    if (files.isEmpty) return null;
    final stemLower = stem.toLowerCase();
    final folderLower = folder.toLowerCase();
    files.sort((a, b) {
      final an = p.basenameWithoutExtension(a.path).toLowerCase();
      final bn = p.basenameWithoutExtension(b.path).toLowerCase();
      int score(String name) {
        if (name == stemLower) return 0;
        if (name == folderLower) return 1;
        if (name.contains(stemLower) || stemLower.contains(name)) return 2;
        return 3;
      }
      final byScore = score(an).compareTo(score(bn));
      if (byScore != 0) return byScore;
      return an.length.compareTo(bn.length);
    });
    final first = files.first;
    final firstName = p.basenameWithoutExtension(first.path).toLowerCase();
    if (files.length == 1 || firstName == stemLower || firstName == folderLower) return first;
    return first;
  }

  Future<bool> _looksLikeFramefile(File file) async {
    try {
      final lines = (await file.readAsString()).split(RegExp(r'\r?\n')).where((line) => line.trim().isNotEmpty).toList();
      if (lines.length < 2) return false;
      return RegExp(r'^\s*\d+\s+\S+\.(m2v|mpg|mpeg)\s*$', caseSensitive: false).hasMatch(lines[1]);
    } catch (_) {
      return false;
    }
  }

  String _nativeGameType(String stem) {
    const aliases = {
      'dragons_lair_classic': 'lair',
      'dle': 'dle21',
      'dl2e': 'lair2',
      'sae': 'sae',
    };
    return aliases[stem] ?? stem;
  }

  String _displayTitle(String stem) {
    const names = {
      'dle': "Dragon's Lair Enhanced",
      'dl2e': "Dragon's Lair II Enhanced",
      'sae': 'Space Ace Enhanced',
      'dragons_lair_classic': "Dragon's Lair Classic",
      'lair': "Dragon's Lair",
      'lair2': "Dragon's Lair II",
      'ace': 'Space Ace',
      'maddog': 'Mad Dog McCree',
      'titan_ae': 'Titan A.E.',
      'demo': 'Retro-Bluth Demo Disc',
    };
    final key = stem.toLowerCase();
    return names[key] ?? stem.replaceAll('_', ' ').split(' ').map((word) => word.isEmpty ? word : word[0].toUpperCase() + word.substring(1)).join(' ');
  }

  Future<GamePack?> _demoPack() async {
    final framefile = File(p.join(_demoDir, 'demo.txt'));
    final script = File(p.join(_demoDir, 'demo.singe'));
    if (!await framefile.exists() || !await script.exists()) return null;
    return GamePack(
      id: 'demo',
      title: 'Retro-Bluth Demo Disc',
      directory: _demoDir,
      framefile: framefile.path,
      gameType: 'singe',
      script: script.path,
      isDemo: true,
    );
  }

  Future<String> _preparedFramefile(GamePack pack) async {
    final file = File(pack.framefile);
    final lines = (await file.readAsString()).split(RegExp(r'\r?\n'));
    final nonEmpty = lines.where((line) => line.trim().isNotEmpty).toList();
    if (nonEmpty.length < 2) return pack.framefile;

    final mediaLine = nonEmpty[0].trim();
    final videoLine = nonEmpty[1].trim();
    final match = RegExp(r'^(\d+)\s+(\S+\.(?:m2v|mpg|mpeg))\s*$', caseSensitive: false).firstMatch(videoLine);
    if (match == null) return pack.framefile;

    final mediaDir = Directory(p.normalize(p.isAbsolute(mediaLine) ? mediaLine : p.join(p.dirname(pack.framefile), mediaLine)));
    if (!await mediaDir.exists()) return pack.framefile;
    final expectedName = match.group(2)!;
    final expected = File(p.join(mediaDir.path, expectedName));
    if (await expected.exists()) return pack.framefile;

    String? replacementName;
    await for (final entity in mediaDir.list(followLinks: false)) {
      if (entity is File && entity.path.toLowerCase().endsWith('.m2v')) {
        replacementName = p.basename(entity.path);
        break;
      }
    }
    if (replacementName == null) return pack.framefile;

    final patchedDir = Directory(p.join(_homeDir, 'patched-framefiles', pack.id));
    await patchedDir.create(recursive: true);
    final patched = File(p.join(patchedDir.path, p.basename(pack.framefile)));
    final output = <String>[];
    var replaced = false;
    for (final line in lines) {
      if (!replaced && line.trim() == videoLine) {
        output.add(line.replaceFirst(expectedName, replacementName));
        replaced = true;
      } else {
        output.add(line);
      }
    }
    await patched.writeAsString(output.join('\n'), flush: true);
    return patched.path;
  }

  Future<List<String>> _argsFor(GamePack pack) async {
    final framefile = await _preparedFramefile(pack);
    final launchGame = pack.isSinge ? 'singe' : pack.gameType;
    final args = <String>[
      launchGame,
      'vldp',
      '-framefile', framefile,
      '-fullscreen',
      '-homedir', _homeDir,
      '-datadir', _homeDir,
      '-gamepad',
    ];
    if (launchGame != 'lair' && launchGame != 'laireuro') args.add('-opengl');
    if (launchGame == 'lair' || launchGame == 'laireuro') {
      args.addAll(['-fastboot', '-teardown_window']);
    }
    if (launchGame != 'singe') {
      args.add('-sram_continuous_update');
      final packRoms = Directory(p.join(pack.directory, 'roms'));
      final sharedRoms = Directory(p.join(_documentsPath, 'roms'));
      if (await packRoms.exists()) {
        args.addAll(['-romdir', packRoms.path]);
      } else if (await sharedRoms.exists()) {
        args.addAll(['-romdir', sharedRoms.path]);
      }
    } else if (pack.script != null) {
      args.add(pack.scriptIsZip ? '-zlua' : '-script');
      args.add(pack.script!);
      if (!pack.scriptIsZip) {
        args.addAll(['-singedir', p.dirname(pack.script!)]);
      } else {
        // Framework-based zipped packs drive hypseus's digital LED score
        // panel when it is enabled, and fall back to sprite scores when it
        // is not; turn it on so scores/lives/credits show arcade-style.
        args.add('-scorebezel');
      }
    }
    return args;
  }

  Future<void> _launch(GamePack pack) async {
    if (_launching) return;
    setState(() {
      _launching = true;
      _status = 'Launching ${pack.title}…';
    });
    try {
      final args = await _argsFor(pack);
      // Laserdisc games are 4:3 landscape content; rotate the device
      // landscape for the duration of play so the frame uses the screen.
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      // Pick the on-screen control profile for the game: gun games get a
      // minimal layout (tap-to-shoot on the video area), action games get
      // the dpad with an appropriately labelled action button.
      final id = pack.id.toLowerCase();
      final controls = id.contains('maddog') || id.contains('mad_dog')
          ? 'gun'
          : id.startsWith('sae') || id.contains('space')
              ? 'fire'
              : 'sword';
      final ok = await HypseusBridge.launch(args, _homeDir, controls: controls);
      if (!mounted) return;
      setState(() {
        _launching = ok;
        _status = ok
            ? '${pack.title} is running. Use EXIT on the touch controls to return.'
            : 'The emulator did not start.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _launching = false;
        _status = 'Launch failed: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(28, 24, 28, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 54,
                          height: 54,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            gradient: const LinearGradient(colors: [Color(0xff55d6be), Color(0xff3d66f5)]),
                          ),
                          child: const Icon(Icons.videogame_asset, size: 32),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Retro-Bluth', style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                              Text('Laserdisc arcade workbench', style: theme.textTheme.titleMedium?.copyWith(color: Colors.white70)),
                            ],
                          ),
                        ),
                        IconButton.filledTonal(
                          tooltip: 'Rescan library',
                          onPressed: _loading ? null : _scan,
                          icon: const Icon(Icons.refresh),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(_status, style: theme.textTheme.bodyLarge),
                    const SizedBox(height: 10),
                    Text(
                      'Add your own game packs with the Files app: copy each extracted pack folder into On My iPad → Retro-Bluth. Game data is never bundled; the demo disc is original and included for first-run testing.',
                      style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ),
            if (_loading)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_packs.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      'No packs yet. Copy a folder such as DLe, DL2e or SAe into the app documents folder, then rescan.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 420,
                    mainAxisExtent: 178,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final pack = _packs[index];
                      return Card(
                        elevation: 0,
                        color: const Color(0xff1a2030),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(pack.isSinge ? Icons.movie_filter : Icons.album, color: const Color(0xff55d6be)),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      pack.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${pack.isSinge ? (pack.scriptIsZip ? 'Singe zipped script' : 'Singe script') : 'Daphne native'} • ${p.basename(pack.framefile)}',
                                style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white70),
                              ),
                              const Spacer(),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      pack.isDemo ? 'Included original demo' : p.basename(pack.directory),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall?.copyWith(color: Colors.white54),
                                    ),
                                  ),
                                  FilledButton.icon(
                                    onPressed: _launching ? null : () => _launch(pack),
                                    icon: const Icon(Icons.play_arrow),
                                    label: const Text('Launch'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                    childCount: _packs.length,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
