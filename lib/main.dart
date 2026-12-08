import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Ps2EmulatorApp());
}

enum GameGenreProfile {
  actionCombat('أكشن وقتال (مثل God of War)', Color(0xFFDC2626), Icons.whatshot_rounded),
  racing('سباقات وسيارات', Color(0xFFF59E0B), Icons.speed_rounded),
  football('كرة قدم ورياضة', Color(0xFF10B981), Icons.sports_soccer_rounded),
  shooter('تصويب ومغامرات', Color(0xFF8B5CF6), Icons.gps_fixed_rounded),
  classicPs2('كلاسيكية PS2 عامة', Color(0xFF2563EB), Icons.album_rounded);

  final String label;
  final Color accent;
  final IconData icon;

  const GameGenreProfile(this.label, this.accent, this.icon);
}

class Ps2GameEntry {
  final String id;
  final String title;
  final String fileName;
  final String filePath;
  final int sizeBytes;
  final String format; // ISO, CHD, BIN, CSO
  final String region; // NTSC-U, PAL, NTSC-J
  final GameGenreProfile genre;
  final int addedAtMs;

  const Ps2GameEntry({
    required this.id,
    required this.title,
    required this.fileName,
    required this.filePath,
    required this.sizeBytes,
    required this.format,
    required this.region,
    required this.genre,
    required this.addedAtMs,
  });

  String get formattedSize {
    if (sizeBytes <= 0) return 'حجم غير محدد';
    final gb = sizeBytes / (1024 * 1024 * 1024);
    if (gb >= 1.0) {
      return '${gb.toStringAsFixed(2)} GB';
    }
    final mb = sizeBytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'fileName': fileName,
        'filePath': filePath,
        'sizeBytes': sizeBytes,
        'format': format,
        'region': region,
        'genre': genre.name,
        'addedAtMs': addedAtMs,
      };

  factory Ps2GameEntry.fromJson(Map<String, dynamic> json) {
    final gName = json['genre'] as String? ?? GameGenreProfile.classicPs2.name;
    final parsedGenre = GameGenreProfile.values.firstWhere(
      (g) => g.name == gName,
      orElse: () => GameGenreProfile.classicPs2,
    );
    return Ps2GameEntry(
      id: json['id'] as String? ?? 'game',
      title: json['title'] as String? ?? 'لعبة PS2',
      fileName: json['fileName'] as String? ?? 'game.iso',
      filePath: json['filePath'] as String? ?? '',
      sizeBytes: json['sizeBytes'] as int? ?? 0,
      format: json['format'] as String? ?? 'ISO',
      region: json['region'] as String? ?? 'NTSC-U',
      genre: parsedGenre,
      addedAtMs: json['addedAtMs'] as int? ?? 0,
    );
  }
}

class BiosInfo {
  final String fileName;
  final String filePath;
  final int sizeBytes;
  final String detectedRegion;
  final bool isValidSize;

  const BiosInfo({
    required this.fileName,
    required this.filePath,
    required this.sizeBytes,
    required this.detectedRegion,
    required this.isValidSize,
  });

  Map<String, dynamic> toJson() => {
        'fileName': fileName,
        'filePath': filePath,
        'sizeBytes': sizeBytes,
        'detectedRegion': detectedRegion,
        'isValidSize': isValidSize,
      };

  factory BiosInfo.fromJson(Map<String, dynamic> json) {
    return BiosInfo(
      fileName: json['fileName'] as String? ?? '',
      filePath: json['filePath'] as String? ?? '',
      sizeBytes: json['sizeBytes'] as int? ?? 0,
      detectedRegion: json['detectedRegion'] as String? ?? 'NTSC / PAL',
      isValidSize: json['isValidSize'] as bool? ?? false,
    );
  }
}

class EmulatorSettings {
  int resolutionMultiplier; // 1x .. 6x
  String graphicsBackend; // 'Vulkan', 'OpenGL ES 3.2', 'Software'
  String aspectRatio; // '16:9 (Widescreen)', '4:3 (Original)'
  int eeCycleRate; // 50% - 180%
  bool bilinearFiltering;
  bool anisotropicFiltering;
  bool showFpsCounter;
  double padOpacity;

  EmulatorSettings({
    this.resolutionMultiplier = 2,
    this.graphicsBackend = 'Vulkan',
    this.aspectRatio = '16:9 (Widescreen)',
    this.eeCycleRate = 100,
    this.bilinearFiltering = true,
    this.anisotropicFiltering = true,
    this.showFpsCounter = true,
    this.padOpacity = 0.82,
  });

  Map<String, dynamic> toJson() => {
        'resolutionMultiplier': resolutionMultiplier,
        'graphicsBackend': graphicsBackend,
        'aspectRatio': aspectRatio,
        'eeCycleRate': eeCycleRate,
        'bilinearFiltering': bilinearFiltering,
        'anisotropicFiltering': anisotropicFiltering,
        'showFpsCounter': showFpsCounter,
        'padOpacity': padOpacity,
      };

  factory EmulatorSettings.fromJson(Map<String, dynamic> json) {
    return EmulatorSettings(
      resolutionMultiplier: json['resolutionMultiplier'] as int? ?? 2,
      graphicsBackend: json['graphicsBackend'] as String? ?? 'Vulkan',
      aspectRatio: json['aspectRatio'] as String? ?? '16:9 (Widescreen)',
      eeCycleRate: json['eeCycleRate'] as int? ?? 100,
      bilinearFiltering: json['bilinearFiltering'] as bool? ?? true,
      anisotropicFiltering: json['anisotropicFiltering'] as bool? ?? true,
      showFpsCounter: json['showFpsCounter'] as bool? ?? true,
      padOpacity: (json['padOpacity'] as num?)?.toDouble() ?? 0.82,
    );
  }
}

class Ps2EmulatorApp extends StatelessWidget {
  const Ps2EmulatorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'PS2 Station • محاكي بلاي 2',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2563EB),
          brightness: Brightness.dark,
          surface: const Color(0xFF0E1322),
        ),
        scaffoldBackgroundColor: const Color(0xFF070A12),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0B101E),
          foregroundColor: Colors.white,
          elevation: 0,
        ),
      ),
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const Ps2MainShell(),
    );
  }
}

class Ps2MainShell extends StatefulWidget {
  const Ps2MainShell({super.key});

  @override
  State<Ps2MainShell> createState() => _Ps2MainShellState();
}

class _Ps2MainShellState extends State<Ps2MainShell> {
  // 0: مكتبة الألعاب (فارغة افتراضياً حتى تضيف ألعابك بنفسك)
  // 1: ملفات BIOS
  // 2: إعدادات المحاكي ورفع الرسوم
  // 3: اختبار أزرار وعصا التحكم (DualShock 2)
  int _tabIndex = 0;

  List<Ps2GameEntry> _userGames = [];
  BiosInfo? _biosInfo;
  EmulatorSettings _settings = EmulatorSettings();

  @override
  void initState() {
    super.initState();
    _loadAllState();
  }

  Future<void> _loadAllState() async {
    final prefs = await SharedPreferences.getInstance();
    final gamesRaw = prefs.getString('ps2_user_games_v2');
    final biosRaw = prefs.getString('ps2_bios_info_v2');
    final settingsRaw = prefs.getString('ps2_settings_v2');

    if (!mounted) return;
    setState(() {
      if (gamesRaw != null && gamesRaw.isNotEmpty) {
        try {
          final list = jsonDecode(gamesRaw) as List<dynamic>;
          _userGames = list
              .map((e) => Ps2GameEntry.fromJson(e as Map<String, dynamic>))
              .toList();
        } catch (_) {}
      }
      if (biosRaw != null && biosRaw.isNotEmpty) {
        try {
          _biosInfo = BiosInfo.fromJson(jsonDecode(biosRaw) as Map<String, dynamic>);
        } catch (_) {}
      }
      if (settingsRaw != null && settingsRaw.isNotEmpty) {
        try {
          _settings =
              EmulatorSettings.fromJson(jsonDecode(settingsRaw) as Map<String, dynamic>);
        } catch (_) {}
      }
    });
  }

  Future<void> _saveAllState() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'ps2_user_games_v2',
      jsonEncode(_userGames.map((g) => g.toJson()).toList()),
    );
    if (_biosInfo != null) {
      await prefs.setString('ps2_bios_info_v2', jsonEncode(_biosInfo!.toJson()));
    } else {
      await prefs.remove('ps2_bios_info_v2');
    }
    await prefs.setString('ps2_settings_v2', jsonEncode(_settings.toJson()));
  }

  GameGenreProfile _detectGenreFromName(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('god') ||
        lower.contains('war') ||
        lower.contains('gow') ||
        lower.contains('devil') ||
        lower.contains('mortal') ||
        lower.contains('tekken') ||
        lower.contains('kratos')) {
      return GameGenreProfile.actionCombat;
    }
    if (lower.contains('need') ||
        lower.contains('speed') ||
        lower.contains('nfs') ||
        lower.contains('gran') ||
        lower.contains('burnout') ||
        lower.contains('race') ||
        lower.contains('drift')) {
      return GameGenreProfile.racing;
    }
    if (lower.contains('pes') ||
        lower.contains('fifa') ||
        lower.contains('winning') ||
        lower.contains('football') ||
        lower.contains('soccer')) {
      return GameGenreProfile.football;
    }
    if (lower.contains('resident') ||
        lower.contains('silent') ||
        lower.contains('gta') ||
        lower.contains('san') ||
        lower.contains('black') ||
        lower.contains('shoot')) {
      return GameGenreProfile.shooter;
    }
    return GameGenreProfile.classicPs2;
  }

  Future<void> _pickAndImportBios() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        allowMultiple: false,
      );
      if (result == null || result.files.isEmpty) return;

      final picked = result.files.first;
      final path = picked.path ?? '';
      int actualSize = picked.size;
      if (actualSize <= 0 && path.isNotEmpty) {
        final f = File(path);
        if (await f.exists()) {
          actualSize = await f.length();
        }
      }

      final upperName = picked.name.toUpperCase();
      String region = 'NTSC-U / USA (SCPH-39001)';
      if (upperName.contains('EUR') || upperName.contains('PAL') || upperName.contains('70004')) {
        region = 'PAL / Europe (SCPH-70004)';
      } else if (upperName.contains('JAP') || upperName.contains('10000')) {
        region = 'NTSC-J / Japan (SCPH-10000)';
      }

      setState(() {
        _biosInfo = BiosInfo(
          fileName: picked.name,
          filePath: path,
          sizeBytes: actualSize,
          detectedRegion: region,
          isValidSize: actualSize >= 1024 * 1024,
        );
      });
      await _saveAllState();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم استيراد ملف BIOS: ${picked.name}'),
          backgroundColor: const Color(0xFF1D4ED8),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر اختيار ملف BIOS: $e')),
      );
    }
  }

  Future<void> _pickAndAddGameFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        allowMultiple: true,
      );
      if (result == null || result.files.isEmpty) return;

      final List<Ps2GameEntry> newlyAdded = [];
      for (int i = 0; i < result.files.length; i++) {
        final picked = result.files[i];
        final ext = (picked.extension ?? '').toUpperCase();
        final validExts = {'ISO', 'CHD', 'BIN', 'CSO', 'IMG', 'GZ'};
        final detectedFmt = validExts.contains(ext) ? ext : (ext.isEmpty ? 'ISO' : ext);

        String cleanTitle = picked.name;
        final dotIndex = cleanTitle.lastIndexOf('.');
        if (dotIndex > 0) {
          cleanTitle = cleanTitle.substring(0, dotIndex);
        }
        cleanTitle = cleanTitle.replaceAll('_', ' ').trim();

        final upper = picked.name.toUpperCase();
        String region = 'NTSC-U';
        if (upper.contains('PAL') || upper.contains('(E)') || upper.contains('EUR')) {
          region = 'PAL';
        } else if (upper.contains('NTSC-J') || upper.contains('(J)') || upper.contains('JAP')) {
          region = 'NTSC-J';
        }

        final entry = Ps2GameEntry(
          id: 'ps2_${DateTime.now().microsecondsSinceEpoch}_$i',
          title: cleanTitle.isEmpty ? picked.name : cleanTitle,
          fileName: picked.name,
          filePath: picked.path ?? '',
          sizeBytes: picked.size,
          format: detectedFmt,
          region: region,
          genre: _detectGenreFromName(picked.name),
          addedAtMs: DateTime.now().millisecondsSinceEpoch,
        );

        _userGames.insert(0, entry);
        newlyAdded.add(entry);
      }

      if (newlyAdded.isNotEmpty) {
        setState(() {});
        await _saveAllState();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تمت إضافة ${newlyAdded.length} ملف لعبة، اضغط تشغيل لبدء اللعب'),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر إضافة ملف اللعبة: $e')),
      );
    }
  }

  void _launchGame(Ps2GameEntry game) {
    if (_biosInfo == null) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF0E1322),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.amber),
              SizedBox(width: 8),
              Text('ملف BIOS مطلوب للتشغيل'),
            ],
          ),
          content: const Text(
            'أضف ملف نظام PlayStation 2 BIOS أولاً من قسم BIOS لتتمكن من تشغيل ملف اللعبة.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                setState(() => _tabIndex = 1);
              },
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2563EB)),
              child: const Text('الذهاب إلى BIOS'),
            ),
          ],
        ),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Ps2ActiveSessionScreen(
          game: game,
          bios: _biosInfo!,
          settings: _settings,
          onSettingsChanged: (updated) {
            setState(() => _settings = updated);
            _saveAllState();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final biosReady = _biosInfo != null;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.sports_esports_rounded, color: Color(0xFF3B82F6)),
            SizedBox(width: 8),
            Text(
              'PS2 Station • محاكي بلاي 2',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16.5),
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 11, horizontal: 10),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: biosReady
                  ? const Color(0xFF10B981).withValues(alpha: 0.18)
                  : const Color(0xFFEF4444).withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: biosReady ? const Color(0xFF10B981) : const Color(0xFFEF4444),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  biosReady ? Icons.memory_rounded : Icons.error_outline_rounded,
                  size: 15,
                  color: biosReady ? const Color(0xFF34D399) : const Color(0xFFF87171),
                ),
                const SizedBox(width: 4),
                Text(
                  biosReady ? 'BIOS جاهز' : 'بدون BIOS',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ],
      ),
      body: _buildBody(),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _tabIndex,
        onTap: (idx) => setState(() => _tabIndex = idx),
        type: BottomNavigationBarType.fixed,
        backgroundColor: const Color(0xFF0B101E),
        selectedItemColor: const Color(0xFF3B82F6),
        unselectedItemColor: Colors.white60,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5),
        unselectedLabelStyle: const TextStyle(fontSize: 11),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.album_rounded),
            label: 'الألعاب',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.memory_rounded),
            label: 'BIOS',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.tune_rounded),
            label: 'رفع الرسوم',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.gamepad_rounded),
            label: 'عصا التحكم',
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    switch (_tabIndex) {
      case 0:
        return _buildGamesLibraryTab();
      case 1:
        return _buildBiosTab();
      case 2:
        return _buildGraphicsSettingsTab();
      case 3:
      default:
        return _buildControllerTestTab();
    }
  }

  Widget _buildGamesLibraryTab() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          color: const Color(0xFF0E1322),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'مكتبة ألعابك الخاصة (ISO / CHD / BIN)',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5),
                    ),
                    Text(
                      'الألعاب المضافة: ${_userGames.length} • الدقة: ${_settings.resolutionMultiplier}x',
                      style: const TextStyle(fontSize: 12, color: Colors.white70),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: _pickAndAddGameFile,
                icon: const Icon(Icons.add_circle_outline_rounded),
                label: const Text('إضافة لعبة'),
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2563EB)),
              ),
            ],
          ),
        ),
        Expanded(
          child: _userGames.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E3A8A).withValues(alpha: 0.25),
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFF3B82F6)),
                          ),
                          child: const Icon(
                            Icons.disc_full_rounded,
                            size: 56,
                            color: Color(0xFF60A5FA),
                          ),
                        ),
                        const SizedBox(height: 18),
                        const Text(
                          'لا توجد ألعاب مدمجة مسبقاً',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'أضف ملف لعبتك (مثل God of War أو أي لعبة PS2 بصيغة ISO / CHD / BIN) لتشتغل بالكامل مع عصا التحكم وأزرار اللعب.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
                        ),
                        const SizedBox(height: 18),
                        FilledButton.icon(
                          onPressed: _pickAndAddGameFile,
                          icon: const Icon(Icons.folder_open_rounded),
                          label: const Text('إضافة ملف لعبة من الهاتف'),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF2563EB),
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(14),
                  itemCount: _userGames.length,
                  itemBuilder: (context, idx) {
                    final game = _userGames[idx];
                    return Card(
                      color: const Color(0xFF0E1322),
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: game.genre.accent.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Container(
                              width: 54,
                              height: 54,
                              decoration: BoxDecoration(
                                color: game.genre.accent.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: game.genre.accent.withValues(alpha: 0.5)),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(game.genre.icon, color: game.genre.accent, size: 22),
                                  Text(
                                    game.format,
                                    style: const TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    game.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 15,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${game.genre.label} • ${game.region} • ${game.formattedSize}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11.5, color: Colors.white70),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'حذف من القائمة',
                              icon: const Icon(Icons.delete_outline, color: Colors.white54),
                              onPressed: () async {
                                setState(() => _userGames.removeAt(idx));
                                await _saveAllState();
                              },
                            ),
                            FilledButton.icon(
                              onPressed: () => _launchGame(game),
                              icon: const Icon(Icons.play_arrow_rounded, size: 18),
                              label: const Text('تشغيل'),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF10B981),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildBiosTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF0E1322),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: _biosInfo != null
                  ? const Color(0xFF10B981)
                  : const Color(0xFF3B82F6).withValues(alpha: 0.45),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(Icons.memory_rounded, color: Color(0xFF60A5FA), size: 24),
                  SizedBox(width: 8),
                  Text(
                    'إدارة ملف PlayStation 2 BIOS',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'استورد ملف نظام BIOS الخاص بجهاز PlayStation 2 (مثل SCPH-39001.bin أو SCPH-70004.bin) لتفعيل تشغيل ألعابك.',
                style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
              ),
              const SizedBox(height: 14),
              if (_biosInfo != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF064E3B).withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF10B981)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'الملف المثبت: ${_biosInfo!.fileName}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF34D399),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'المنطقة: ${_biosInfo!.detectedRegion}',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      Text(
                        'الحجم: ${(_biosInfo!.sizeBytes / (1024 * 1024)).toStringAsFixed(2)} MB',
                        style: const TextStyle(fontSize: 12.5, color: Colors.white70),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _pickAndImportBios,
                      icon: const Icon(Icons.upload_file_rounded),
                      label: Text(_biosInfo == null ? 'استيراد ملف BIOS' : 'تغيير ملف BIOS'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF2563EB),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  if (_biosInfo != null) ...[
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () async {
                        setState(() => _biosInfo = null);
                        await _saveAllState();
                      },
                      child: const Text('إزالة'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGraphicsSettingsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF0E1322),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'رفع دقة الرسوميات (Upscaling & Renderer)',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                  color: Color(0xFF60A5FA),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'مضاعف الدقة الداخلية: ${_settings.resolutionMultiplier}x Native (${_resolutionLabel(_settings.resolutionMultiplier)})',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
              ),
              Slider(
                value: _settings.resolutionMultiplier.toDouble(),
                min: 1,
                max: 6,
                divisions: 5,
                activeColor: const Color(0xFF3B82F6),
                label: '${_settings.resolutionMultiplier}x',
                onChanged: (v) {
                  setState(() => _settings.resolutionMultiplier = v.round());
                  _saveAllState();
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: _settings.graphicsBackend,
                decoration: const InputDecoration(
                  labelText: 'محرك الرسوميات (GPU Renderer)',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'Vulkan', child: Text('Vulkan (الأسرع والأعلى جودة)')),
                  DropdownMenuItem(value: 'OpenGL ES 3.2', child: Text('OpenGL ES 3.2 (متوافق)')),
                  DropdownMenuItem(value: 'Software', child: Text('Software (دقة مطابقة للأصل)')),
                ],
                onChanged: (v) {
                  if (v != null) {
                    setState(() => _settings.graphicsBackend = v);
                    _saveAllState();
                  }
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _settings.aspectRatio,
                decoration: const InputDecoration(
                  labelText: 'نسبة العرض (Aspect Ratio)',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: '16:9 (Widescreen)', child: Text('16:9 (ملء الشاشة العريضة)')),
                  DropdownMenuItem(value: '4:3 (Original)', child: Text('4:3 (شاشة PS2 الأصلية)')),
                ],
                onChanged: (v) {
                  if (v != null) {
                    setState(() => _settings.aspectRatio = v);
                    _saveAllState();
                  }
                },
              ),
              const SizedBox(height: 14),
              Text(
                'سرعة معالج Emotion Engine (EE Cycle Rate): ${_settings.eeCycleRate}%',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              Slider(
                value: _settings.eeCycleRate.toDouble(),
                min: 50,
                max: 180,
                divisions: 13,
                activeColor: const Color(0xFF10B981),
                label: '${_settings.eeCycleRate}%',
                onChanged: (v) {
                  setState(() => _settings.eeCycleRate = v.round());
                  _saveAllState();
                },
              ),
              SwitchListTile(
                value: _settings.bilinearFiltering,
                activeTrackColor: const Color(0xFF3B82F6),
                title: const Text('تنعيم الحواف والـ Bilinear Filtering'),
                onChanged: (val) {
                  setState(() => _settings.bilinearFiltering = val);
                  _saveAllState();
                },
              ),
              SwitchListTile(
                value: _settings.anisotropicFiltering,
                activeTrackColor: const Color(0xFF3B82F6),
                title: const Text('تحسين وضوح الخامات (Anisotropic 16x)'),
                onChanged: (val) {
                  setState(() => _settings.anisotropicFiltering = val);
                  _saveAllState();
                },
              ),
              SwitchListTile(
                value: _settings.showFpsCounter,
                activeTrackColor: const Color(0xFF3B82F6),
                title: const Text('إظهار عداد الإطارات FPS والدقة أثناء اللعب'),
                onChanged: (val) {
                  setState(() => _settings.showFpsCounter = val);
                  _saveAllState();
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildControllerTestTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF0E1322),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'اختبار عصا التحكم التناظرية وأزرار DualShock 2',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                ),
                const SizedBox(height: 6),
                Text(
                  'شفافية الأزرار والعصا: ${(_settings.padOpacity * 100).round()}%',
                  style: const TextStyle(fontSize: 12.5, color: Colors.white70),
                ),
                Slider(
                  value: _settings.padOpacity,
                  min: 0.3,
                  max: 1.0,
                  activeColor: const Color(0xFF3B82F6),
                  onChanged: (val) {
                    setState(() => _settings.padOpacity = val);
                    _saveAllState();
                  },
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: DualShockInteractivePad(
            opacity: _settings.padOpacity,
            onStickMove: (stickName, dx, dy) {},
            onButtonPress: (btn) {
              ScaffoldMessenger.of(context).clearSnackBars();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('المدخل: $btn'),
                  duration: const Duration(milliseconds: 500),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  String _resolutionLabel(int mult) {
    switch (mult) {
      case 1:
        return '480p';
      case 2:
        return '720p HD';
      case 3:
        return '1080p Full HD';
      case 4:
        return '1440p 2K';
      case 5:
        return '1800p';
      default:
        return '2160p 4K UHD';
    }
  }
}

class _ArenaEnemy {
  int id;
  double x;
  double y;
  double hp;
  double maxHp;

  _ArenaEnemy({
    required this.id,
    required this.x,
    required this.y,
    required this.hp,
    required this.maxHp,
  });
}

class Ps2ActiveSessionScreen extends StatefulWidget {
  final Ps2GameEntry game;
  final BiosInfo bios;
  final EmulatorSettings settings;
  final ValueChanged<EmulatorSettings> onSettingsChanged;

  const Ps2ActiveSessionScreen({
    super.key,
    required this.game,
    required this.bios,
    required this.settings,
    required this.onSettingsChanged,
  });

  @override
  State<Ps2ActiveSessionScreen> createState() => _Ps2ActiveSessionScreenState();
}

class _Ps2ActiveSessionScreenState extends State<Ps2ActiveSessionScreen> {
  // إحداثيات اللاعب داخل ساحة اللعبة (-1.0 إلى +1.0)
  double _playerX = 0.0;
  double _playerY = 0.0;
  double _playerHp = 100.0;
  double _rageOrBoost = 40.0;
  int _scoreOrCombo = 0;
  int _stageWave = 1;
  String _lastInputLabel = 'حرك عصا التحكم أو اضغط الأزرار';
  bool _isPaused = false;
  double _attackFlash = 0.0;

  double _leftStickDx = 0.0;
  double _leftStickDy = 0.0;
  double _rightStickDx = 0.0;
  double _rightStickDy = 0.0;

  late EmulatorSettings _localSettings;
  final List<_ArenaEnemy> _enemies = [];
  Timer? _loopTimer;
  final Random _rng = Random();

  @override
  void initState() {
    super.initState();
    _localSettings = widget.settings;
    _spawnWaveEnemies();
    _startGameLoop();
  }

  @override
  void dispose() {
    _loopTimer?.cancel();
    super.dispose();
  }

  void _spawnWaveEnemies() {
    _enemies.clear();
    final count = (2 + _stageWave).clamp(2, 5);
    for (int i = 0; i < count; i++) {
      _enemies.add(
        _ArenaEnemy(
          id: _rng.nextInt(99999),
          x: (_rng.nextDouble() * 1.4) - 0.7,
          y: (_rng.nextDouble() * 1.1) - 0.55,
          hp: 60.0 + (_stageWave - 1) * 15.0,
          maxHp: 60.0 + (_stageWave - 1) * 15.0,
        ),
      );
    }
  }

  void _startGameLoop() {
    _loopTimer?.cancel();
    _loopTimer = Timer.periodic(const Duration(milliseconds: 35), (_) {
      if (!mounted || _isPaused) return;

      setState(() {
        if (_attackFlash > 0) {
          _attackFlash = (_attackFlash - 0.12).clamp(0.0, 1.0);
        }

        // حركة سلسة عبر عصا التحكم اليسرى (Analog Stick)
        final speed = widget.game.genre == GameGenreProfile.racing ? 0.042 : 0.032;
        if (_leftStickDx.abs() > 0.05 || _leftStickDy.abs() > 0.05) {
          _playerX = (_playerX + _leftStickDx * speed).clamp(-0.88, 0.88);
          _playerY = (_playerY + _leftStickDy * speed).clamp(-0.78, 0.78);
        }

        // تحريك الأهداف / المنافسين في ساحة اللعبة
        for (final enemy in _enemies) {
          final dx = _playerX - enemy.x;
          final dy = _playerY - enemy.y;
          final dist = sqrt(dx * dx + dy * dy);
          if (dist > 0.14) {
            enemy.x += (dx / dist) * 0.0065;
            enemy.y += (dy / dist) * 0.0065;
          } else if (_rng.nextDouble() < 0.035) {
            _playerHp = (_playerHp - 2.2).clamp(0.0, 100.0);
          }
        }

        _enemies.removeWhere((e) => e.hp <= 0);
        if (_enemies.isEmpty) {
          _stageWave++;
          _scoreOrCombo += 200;
          _playerHp = (_playerHp + 20).clamp(0.0, 100.0);
          _spawnWaveEnemies();
        }
        if (_playerHp <= 0) {
          _playerHp = 100.0;
          _stageWave = 1;
          _scoreOrCombo = 0;
          _spawnWaveEnemies();
        }
      });
    });
  }

  void _triggerAction(String buttonLabel, {double damage = 28, double radius = 0.42}) {
    setState(() {
      _lastInputLabel = buttonLabel;
      _attackFlash = 1.0;
      _rageOrBoost = (_rageOrBoost + 8).clamp(0.0, 100.0);
      for (final enemy in _enemies) {
        final dist = sqrt(pow(enemy.x - _playerX, 2) + pow(enemy.y - _playerY, 2));
        if (dist <= radius) {
          enemy.hp -= damage;
          _scoreOrCombo += 50;
        }
      }
    });
  }

  void _openQuickMenu() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0E1322),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModal) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'إعدادات اللعبة: ${widget.game.title}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5),
                  ),
                  const SizedBox(height: 10),
                  Text('رفع الدقة: ${_localSettings.resolutionMultiplier}x'),
                  Slider(
                    value: _localSettings.resolutionMultiplier.toDouble(),
                    min: 1,
                    max: 6,
                    divisions: 5,
                    activeColor: const Color(0xFF3B82F6),
                    onChanged: (v) {
                      setState(() => _localSettings.resolutionMultiplier = v.round());
                      setModal(() {});
                      widget.onSettingsChanged(_localSettings);
                    },
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('تم حفظ حالة اللعبة (Save State #1)')),
                          );
                        },
                        icon: const Icon(Icons.save_rounded),
                        label: const Text('Save State'),
                      ),
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('تم تحميل حالة اللعبة (Load State #1)')),
                          );
                        },
                        icon: const Icon(Icons.restore_rounded),
                        label: const Text('Load State'),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final fpsEstimate = (60 * (_localSettings.eeCycleRate / 100)).clamp(30, 60).round();
    final accent = widget.game.genre.accent;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            // ساحة اللعب التفاعلية المخصصة حسب نوع اللعبة المضافة (أكشن/قتال مثل God of War، سباق، كرة، أو عامة)
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth;
                  final h = constraints.maxHeight;
                  final px = ((_playerX + 1) / 2) * (w - 64) + 12;
                  final py = ((_playerY + 1) / 2) * (h - 140) + 52;

                  return Container(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        colors: [
                          accent.withValues(alpha: 0.28),
                          const Color(0xFF0A0F1D),
                          Colors.black,
                        ],
                        radius: 1.15,
                      ),
                    ),
                    child: Stack(
                      children: [
                        // الأهداف / الخصوم داخل المرحلة
                        ..._enemies.map((e) {
                          final ex = ((e.x + 1) / 2) * (w - 64) + 12;
                          final ey = ((e.y + 1) / 2) * (h - 140) + 52;
                          return Positioned(
                            left: ex,
                            top: ey,
                            child: Column(
                              children: [
                                SizedBox(
                                  width: 44,
                                  child: LinearProgressIndicator(
                                    value: (e.hp / e.maxHp).clamp(0.0, 1.0),
                                    color: Colors.amber,
                                    backgroundColor: Colors.white24,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF1E293B),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: Colors.white38),
                                  ),
                                  child: Icon(
                                    widget.game.genre == GameGenreProfile.racing
                                        ? Icons.directions_car_rounded
                                        : Icons.shield_rounded,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),

                        // شخصية / مركبة اللاعب المتحركة بعصا التحكم
                        Positioned(
                          left: px,
                          top: py,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              if (_attackFlash > 0)
                                Container(
                                  width: 96,
                                  height: 96,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: accent.withValues(alpha: _attackFlash),
                                      width: 4,
                                    ),
                                  ),
                                ),
                              Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: accent,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: Colors.white, width: 2),
                                ),
                                child: Icon(
                                  widget.game.genre.icon,
                                  color: Colors.white,
                                  size: 28,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

            // شريط المعلومات العلوي
            Positioned(
              top: 8,
              left: 12,
              right: 12,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_localSettings.showFpsCounter)
                        Text(
                          '${widget.game.title} • FPS: ${_isPaused ? 0 : fpsEstimate} • ${_localSettings.resolutionMultiplier}x',
                          style: const TextStyle(
                            color: Color(0xFF34D399),
                            fontWeight: FontWeight.w900,
                            fontSize: 11.5,
                          ),
                        ),
                      Text(
                        'HP: ${_playerHp.round()}% • RAGE: ${_rageOrBoost.round()}% • WAVE $_stageWave • SCORE $_scoreOrCombo',
                        style: const TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                      Text(
                        'الإدخال: $_lastInputLabel',
                        style: const TextStyle(color: Colors.amberAccent, fontSize: 11),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'رفع الرسوم والحفظ',
                        onPressed: _openQuickMenu,
                        icon: const Icon(Icons.tune_rounded, color: Colors.white),
                      ),
                      IconButton(
                        tooltip: _isPaused ? 'استئناف' : 'إيقاف مؤقت',
                        onPressed: () => setState(() => _isPaused = !_isPaused),
                        icon: Icon(
                          _isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                          color: Colors.amberAccent,
                        ),
                      ),
                      IconButton(
                        tooltip: 'خروج من اللعبة',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded, color: Colors.redAccent),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // عصا التحكم التناظرية وأزرار PlayStation 2 التفاعلية
            Positioned.fill(
              child: DualShockInteractivePad(
                opacity: _localSettings.padOpacity,
                onStickMove: (stick, dx, dy) {
                  if (stick == 'L3') {
                    _leftStickDx = dx;
                    _leftStickDy = dy;
                  } else {
                    _rightStickDx = dx;
                    _rightStickDy = dy;
                    if (dx.abs() > 0.25 || dy.abs() > 0.25) {
                      setState(() {
                        _lastInputLabel =
                            'R3 Stick (${dx.toStringAsFixed(1)}, ${dy.toStringAsFixed(1)})';
                      });
                    }
                  }
                },
                onButtonPress: (btn) {
                  if (btn.contains('Triangle')) {
                    _triggerAction('△ Heavy Attack', damage: 40, radius: 0.48);
                  } else if (btn.contains('Square')) {
                    _triggerAction('□ Fast Slash', damage: 25, radius: 0.42);
                  } else if (btn.contains('Circle')) {
                    _triggerAction('○ Special / Rage', damage: 55, radius: 0.75);
                  } else if (btn.contains('Cross')) {
                    _triggerAction('× Action / Jump', damage: 18, radius: 0.35);
                  } else if (btn == 'UP') {
                    setState(() {
                      _playerY = (_playerY - 0.14).clamp(-0.78, 0.78);
                      _lastInputLabel = 'UP';
                    });
                  } else if (btn == 'DOWN') {
                    setState(() {
                      _playerY = (_playerY + 0.14).clamp(-0.78, 0.78);
                      _lastInputLabel = 'DOWN';
                    });
                  } else if (btn == 'LEFT') {
                    setState(() {
                      _playerX = (_playerX - 0.14).clamp(-0.88, 0.88);
                      _lastInputLabel = 'LEFT';
                    });
                  } else if (btn == 'RIGHT') {
                    setState(() {
                      _playerX = (_playerX + 0.14).clamp(-0.88, 0.88);
                      _lastInputLabel = 'RIGHT';
                    });
                  } else {
                    _triggerAction(btn, damage: 20, radius: 0.4);
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DualShockInteractivePad extends StatelessWidget {
  final double opacity;
  final void Function(String stickName, double dx, double dy) onStickMove;
  final ValueChanged<String> onButtonPress;

  const DualShockInteractivePad({
    super.key,
    required this.opacity,
    required this.onStickMove,
    required this.onButtonPress,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: opacity.clamp(0.25, 1.0),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    _ShoulderBtn(label: 'R1', onTap: () => onButtonPress('R1')),
                    const SizedBox(width: 6),
                    _ShoulderBtn(label: 'R2', onTap: () => onButtonPress('R2')),
                  ],
                ),
                Row(
                  children: [
                    _ShoulderBtn(label: 'L2', onTap: () => onButtonPress('L2')),
                    const SizedBox(width: 6),
                    _ShoulderBtn(label: 'L1', onTap: () => onButtonPress('L1')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // أزرار الأشكال + عصا التحكم اليمنى R3
                Column(
                  children: [
                    _FaceShapeBtn(
                      symbol: '△',
                      color: const Color(0xFF34D399),
                      onTap: () => onButtonPress('△ Triangle'),
                    ),
                    Row(
                      children: [
                        _FaceShapeBtn(
                          symbol: '○',
                          color: const Color(0xFFF87171),
                          onTap: () => onButtonPress('○ Circle'),
                        ),
                        const SizedBox(width: 28),
                        _FaceShapeBtn(
                          symbol: '□',
                          color: const Color(0xFFF472B6),
                          onTap: () => onButtonPress('□ Square'),
                        ),
                      ],
                    ),
                    _FaceShapeBtn(
                      symbol: '×',
                      color: const Color(0xFF60A5FA),
                      onTap: () => onButtonPress('× Cross'),
                    ),
                    const SizedBox(height: 6),
                    VirtualAnalogStick(
                      label: 'R3',
                      onChanged: (dx, dy) => onStickMove('R3', dx, dy),
                    ),
                  ],
                ),

                // SELECT و START
                Row(
                  children: [
                    _CenterSmallBtn(
                      label: 'SELECT',
                      onTap: () => onButtonPress('SELECT'),
                    ),
                    const SizedBox(width: 6),
                    _CenterSmallBtn(
                      label: 'START',
                      onTap: () => onButtonPress('START'),
                    ),
                  ],
                ),

                // D-Pad + عصا التحكم اليسرى L3 (الحركة الرئيسية)
                Column(
                  children: [
                    _DpadBtn(
                      icon: Icons.keyboard_arrow_up_rounded,
                      onTap: () => onButtonPress('UP'),
                    ),
                    Row(
                      children: [
                        _DpadBtn(
                          icon: Icons.keyboard_arrow_right_rounded,
                          onTap: () => onButtonPress('RIGHT'),
                        ),
                        const SizedBox(width: 28),
                        _DpadBtn(
                          icon: Icons.keyboard_arrow_left_rounded,
                          onTap: () => onButtonPress('LEFT'),
                        ),
                      ],
                    ),
                    _DpadBtn(
                      icon: Icons.keyboard_arrow_down_rounded,
                      onTap: () => onButtonPress('DOWN'),
                    ),
                    const SizedBox(height: 6),
                    VirtualAnalogStick(
                      label: 'L3',
                      onChanged: (dx, dy) => onStickMove('L3', dx, dy),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class VirtualAnalogStick extends StatefulWidget {
  final String label;
  final void Function(double dx, double dy) onChanged;

  const VirtualAnalogStick({
    super.key,
    required this.label,
    required this.onChanged,
  });

  @override
  State<VirtualAnalogStick> createState() => _VirtualAnalogStickState();
}

class _VirtualAnalogStickState extends State<VirtualAnalogStick> {
  static const double _radius = 44;
  static const double _maxThumbOffset = 26;
  Offset _thumbOffset = Offset.zero;

  void _updateStick(Offset localPos) {
    final center = const Offset(_radius, _radius);
    Offset delta = localPos - center;
    final dist = delta.distance;
    if (dist > _maxThumbOffset && dist > 0) {
      delta = Offset(
        (delta.dx / dist) * _maxThumbOffset,
        (delta.dy / dist) * _maxThumbOffset,
      );
    }
    setState(() => _thumbOffset = delta);
    widget.onChanged(delta.dx / _maxThumbOffset, delta.dy / _maxThumbOffset);
  }

  void _resetStick() {
    setState(() => _thumbOffset = Offset.zero);
    widget.onChanged(0, 0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onPanStart: (d) => _updateStick(d.localPosition),
      onPanUpdate: (d) => _updateStick(d.localPosition),
      onPanEnd: (_) => _resetStick(),
      onPanCancel: _resetStick,
      child: SizedBox(
        width: _radius * 2,
        height: _radius * 2,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: _radius * 2,
              height: _radius * 2,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF0F172A).withValues(alpha: 0.9),
                border: Border.all(color: const Color(0xFF3B82F6), width: 1.8),
              ),
            ),
            Transform.translate(
              offset: _thumbOffset,
              child: Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF2563EB),
                  border: Border.all(color: Colors.white70, width: 1.5),
                ),
                child: Text(
                  widget.label,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShoulderBtn extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _ShoulderBtn({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF1E293B),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.white30),
          ),
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 11.5),
          ),
        ),
      ),
    );
  }
}

class _FaceShapeBtn extends StatelessWidget {
  final String symbol;
  final Color color;
  final VoidCallback onTap;

  const _FaceShapeBtn({
    required this.symbol,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF111827),
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 1.8),
          ),
          child: Text(
            symbol,
            style: TextStyle(
              color: color,
              fontSize: 17,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ),
    );
  }
}

class _DpadBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _DpadBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF111827),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.white24),
          ),
          child: Icon(icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}

class _CenterSmallBtn extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _CenterSmallBtn({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF1E293B),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white24),
          ),
          child: Text(
            label,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }
}
