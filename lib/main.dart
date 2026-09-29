import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'database_helper.dart';
import 'models/adlos_contact.dart';
import 'models/food_entry.dart';
import 'models/medication.dart';
import 'models/medication_log.dart';
import 'services/adlos_bot_service.dart';
import 'services/ai_nutrition_service.dart';
import 'services/food_database_service.dart';
import 'services/local_sync_service.dart';
import 'widgets/adlos_pairing_dialog.dart';
import 'widgets/barcode_scanner_dialog.dart';
import 'widgets/desktop_sync_dialog.dart';
import 'widgets/meal_planner_tab.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Color(0xFF161722),
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarDividerColor: Colors.transparent,
  ));
  await AdlosBotService.instance.init();
  await LocalSyncService.instance.init();
  runApp(const AdlosHealthApp());
}

class AdlosHealthApp extends StatelessWidget {
  const AdlosHealthApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Adlos Health',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF12131A),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF6366F1),
          secondary: Color(0xFF00D2FF),
          tertiary: Color(0xFF10B981),
          surface: Color(0xFF1A1B26),
          onSurface: Colors.white,
          surfaceContainerHighest: Color(0xFF242638),
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFF1A1B26),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFF2A2D40), width: 1),
          ),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF12131A),
          elevation: 0,
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
          systemOverlayStyle: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.light,
            statusBarBrightness: Brightness.dark,
          ),
          centerTitle: false,
          titleTextStyle: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      home: const MainHomeScreen(),
    );
  }
}

class MainHomeScreen extends StatefulWidget {
  const MainHomeScreen({super.key});

  @override
  State<MainHomeScreen> createState() => _MainHomeScreenState();
}

class _MainHomeScreenState extends State<MainHomeScreen> {
  int _selectedTab = 0;
  DateTime _selectedDate = DateTime.now();
  final GlobalKey<_FoodTrackerTabState> _foodTabKey = GlobalKey<_FoodTrackerTabState>();
  final GlobalKey<MealPlannerTabState> _mealPlannerKey = GlobalKey<MealPlannerTabState>();
  final GlobalKey<_MedicationTrackerTabState> _medTabKey = GlobalKey<_MedicationTrackerTabState>();
  final GlobalKey<_HistoryTabState> _historyTabKey = GlobalKey<_HistoryTabState>();

  @override
  void initState() {
    super.initState();
    LocalSyncService.instance.syncEventNotifier.addListener(_onSyncEvent);
  }

  @override
  void dispose() {
    LocalSyncService.instance.syncEventNotifier.removeListener(_onSyncEvent);
    super.dispose();
  }

  void _onSyncEvent() {
    if (mounted) {
      _foodTabKey.currentState?.reload();
      _medTabKey.currentState?.reload();
      _historyTabKey.currentState?.reload();
      _mealPlannerKey.currentState?.reload();
      setState(() {});
    }
  }

  void _changeDate(int offsetDays) {
    setState(() {
      _selectedDate = _selectedDate.add(Duration(days: offsetDays));
    });
  }

  void _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: Color(0xFF6366F1),
              onPrimary: Colors.white,
              surface: Color(0xFF1A1B26),
              onSurface: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  String get _formattedDateString {
    final now = DateTime.now();
    final isToday = _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
    final isYesterday = _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day - 1;
    final isTomorrow = _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day + 1;

    final dateStr = DateFormat('dd.MM.yyyy').format(_selectedDate);

    if (isToday) return 'Heute, $dateStr';
    if (isYesterday) return 'Gestern, $dateStr';
    if (isTomorrow) return 'Morgen, $dateStr';
    return DateFormat('EEEE, dd.MM.yyyy', 'de_DE').format(_selectedDate);
  }

  String get _dateDbKey {
    return DateFormat('yyyy-MM-dd').format(_selectedDate);
  }

  void _openSettingsDialog() {
    showDialog(
      context: context,
      builder: (context) => const AppSettingsDialog(),
    );
  }

  void _triggerAiScan() async {
    final picker = ImagePicker();
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: const Color(0xFF1A1B26),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt, color: Color(0xFF00D2FF)),
              title: const Text('Foto aufnehmen (Kamera)'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: Color(0xFF6366F1)),
              title: const Text('Aus Galerie wählen'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );

    if (source == null) return;

    final picked = await picker.pickImage(source: source, maxWidth: 1024, maxHeight: 1024, imageQuality: 85);
    if (picked == null) return;

    if (!mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: Card(
          color: Color(0xFF1A1B26),
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: Color(0xFF00D2FF)),
                SizedBox(height: 16),
                Text('KI analysiert Gericht...', style: TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      final bytes = await picked.readAsBytes();
      final aiResult = await AiNutritionService.analyzeFoodImage(bytes);
      if (mounted) Navigator.pop(context); // Close loading dialog

      if (mounted) {
        final prefilled = FoodEntry(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          date: _dateDbKey,
          time: DateFormat('HH:mm').format(DateTime.now()),
          mealType: aiResult.mealType,
          title: aiResult.title,
          portion: aiResult.portion,
          calories: aiResult.calories,
          protein: aiResult.protein,
          carbs: aiResult.carbs,
          fat: aiResult.fat,
          notes: aiResult.notes,
          created: DateTime.now().toIso8601String(),
          updated: DateTime.now().toIso8601String(),
        );

        _foodTabKey.currentState?.openAddEditDialogWithEntry(prefilled);
      }
    } catch (e) {
      if (mounted) Navigator.pop(context); // Close loading dialog
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.redAccent,
            content: Text('Fehler bei der KI-Analyse: $e'),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    }
  }

  void _triggerBarcodeScan() async {
    final barcode = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (context) => const BarcodeScannerDialog()),
    );

    if (barcode == null || barcode.isEmpty) return;

    if (!mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: Card(
          color: Color(0xFF1A1B26),
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: Color(0xFF10B981)),
                SizedBox(height: 16),
                Text('Lade Produktdaten...', style: TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      final item = await FoodDatabaseService.getProductByBarcode(barcode);
      if (mounted) Navigator.pop(context); // Close loading dialog

      if (item != null && mounted) {
        final prefilled = FoodEntry(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          date: _dateDbKey,
          time: DateFormat('HH:mm').format(DateTime.now()),
          mealType: 'snack',
          title: item.displayName,
          portion: item.servingSize,
          calories: item.caloriesPer100g,
          protein: item.proteinPer100g,
          carbs: item.carbsPer100g,
          fat: item.fatPer100g,
          notes: 'Barcode: ${item.barcode}',
          created: DateTime.now().toIso8601String(),
          updated: DateTime.now().toIso8601String(),
        );

        _foodTabKey.currentState?.openAddEditDialogWithEntry(prefilled);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Kein Produkt für Barcode $barcode gefunden.')),
        );
      }
    } catch (e) {
      if (mounted) Navigator.pop(context);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Fehler beim Abrufen der Produktdaten: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        backgroundColor: const Color(0xFF12131A),
        titleSpacing: 12,
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
          systemNavigationBarColor: Color(0xFF161722),
          systemNavigationBarIconBrightness: Brightness.light,
          systemNavigationBarDividerColor: Colors.transparent,
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF6366F1), Color(0xFF00D2FF)],
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.bolt, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Adlos Health',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    LocalSyncService.isDesktop
                        ? 'Desktop-Viewer'
                        : _selectedTab == 0
                            ? 'Ernährung'
                            : _selectedTab == 1
                                ? 'Medizin'
                                : _selectedTab == 2
                                    ? 'Verlauf'
                                    : 'Wochenplan',
                    style: const TextStyle(fontSize: 11, color: Colors.white54, fontWeight: FontWeight.normal),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (LocalSyncService.isDesktop)
            ValueListenableBuilder<SyncStatus>(
              valueListenable: LocalSyncService.instance.statusNotifier,
              builder: (context, status, _) {
                if (!LocalSyncService.instance.isPaired) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.qr_code, color: Colors.black, size: 18),
                      label: const Text(
                        'Mit Smartphone koppeln',
                        style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF00D2FF),
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (context) => const DesktopSyncDialog(),
                        );
                      },
                    ),
                  );
                }
                Color color = const Color(0xFF10B981);
                String label = 'Live synchron';
                IconData icon = Icons.phonelink;
                if (status == SyncStatus.syncing) {
                  color = const Color(0xFF00D2FF);
                  label = 'Synchronisiere...';
                  icon = Icons.sync;
                } else if (status == SyncStatus.connecting) {
                  color = const Color(0xFFF59E0B);
                  label = 'Suche Handy...';
                  icon = Icons.sync;
                } else if (status == SyncStatus.error) {
                  color = Colors.redAccent;
                  label = 'Offline';
                  icon = Icons.phonelink_erase;
                }
                return InkWell(
                  onTap: () {
                    showDialog(
                      context: context,
                      builder: (context) => const DesktopSyncDialog(),
                    );
                  },
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: color.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 14, color: color),
                        const SizedBox(width: 6),
                        Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color)),
                      ],
                    ),
                  ),
                );
              },
            ),
          if (!LocalSyncService.isDesktop && _selectedTab == 0) ...[
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.qr_code_scanner, color: Color(0xFF10B981)),
              tooltip: 'Barcode scannen',
              onPressed: _triggerBarcodeScan,
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.auto_awesome, color: Color(0xFF00D2FF)),
              tooltip: 'KI-Foto-Scan (Gemini / Mistral)',
              onPressed: _triggerAiScan,
            ),
          ],
          if (!LocalSyncService.isDesktop && _selectedTab == 3) ...[
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.auto_awesome, color: Color(0xFF00D2FF)),
              tooltip: 'KI Essensplan erstellen',
              onPressed: () => _mealPlannerKey.currentState?.showAiPromptDialog(),
            ),
          ],
          if (!LocalSyncService.isDesktop)
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.laptop_chromebook, color: Color(0xFF00D2FF)),
              tooltip: 'Desktop synchronisieren (WLAN)',
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (context) => const DesktopSyncDialog(),
                );
              },
            ),
          // Adlos Integration / Pairing Button (nur auf Mobile)
          if (!LocalSyncService.isDesktop)
            ValueListenableBuilder<List<AdlosContact>>(
              valueListenable: AdlosBotService.instance.contactsNotifier,
              builder: (context, contacts, _) {
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.qr_code_2, color: Color(0xFF6366F1)),
                      tooltip: 'Adlos-Kopplung (QR-Code & Bot)',
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (context) => const AdlosPairingDialog(),
                        );
                      },
                    ),
                    if (contacts.isNotEmpty)
                      Positioned(
                        top: 4,
                        right: 4,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(
                            color: Color(0xFF10B981),
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${contacts.length}',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.settings_outlined, color: Colors.white70),
            tooltip: 'Einstellungen & KI-Keys',
            onPressed: _openSettingsDialog,
          ),
        ],
      ),
      body: Column(
        children: [
          // Date Selector Header
          if (_selectedTab != 3)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: const BoxDecoration(
                color: Color(0xFF161722),
                border: Border(bottom: BorderSide(color: Color(0xFF2A2D40), width: 1.0)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left, color: Colors.white70),
                    onPressed: () => _changeDate(-1),
                  ),
                  InkWell(
                    onTap: _pickDate,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.calendar_today_outlined, size: 16, color: Color(0xFF00D2FF)),
                          const SizedBox(width: 8),
                          Text(
                            _formattedDateString,
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right, color: Colors.white70),
                    onPressed: () => _changeDate(1),
                  ),
                ],
              ),
            ),
          // Tab Content
          Expanded(
            child: IndexedStack(
              index: _selectedTab,
              children: [
                FoodTrackerTab(key: _foodTabKey, dateKey: _dateDbKey),
                MedicationTrackerTab(key: _medTabKey, dateKey: _dateDbKey),
                HistoryTab(key: _historyTabKey, currentDateKey: _dateDbKey),
                MealPlannerTab(key: _mealPlannerKey),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Color(0xFF2A2D40), width: 1.0)),
        ),
        child: NavigationBar(
          selectedIndex: _selectedTab,
          onDestinationSelected: (index) {
            setState(() {
              _selectedTab = index;
            });
          },
          backgroundColor: const Color(0xFF161722),
          indicatorColor: const Color(0xFF6366F1).withValues(alpha: 0.3),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.restaurant_outlined),
              selectedIcon: Icon(Icons.restaurant, color: Color(0xFF00D2FF)),
              label: 'Nahrung',
            ),
            NavigationDestination(
              icon: Icon(Icons.medication_outlined),
              selectedIcon: Icon(Icons.medication, color: Color(0xFF10B981)),
              label: 'Medizin',
            ),
            NavigationDestination(
              icon: Icon(Icons.analytics_outlined),
              selectedIcon: Icon(Icons.analytics, color: Color(0xFFF59E0B)),
              label: 'Verlauf',
            ),
            NavigationDestination(
              icon: Icon(Icons.calendar_month_outlined),
              selectedIcon: Icon(Icons.calendar_month, color: Color(0xFF6366F1)),
              label: 'Planer',
            ),
          ],
        ),
      ),
    );
  }
}

// =========================================================================
// EINSTELLUNGEN-DIALOG (GEMINI / MISTRAL API KEYS)
// =========================================================================

class AppSettingsDialog extends StatefulWidget {
  const AppSettingsDialog({super.key});

  @override
  State<AppSettingsDialog> createState() => _AppSettingsDialogState();
}

class _AppSettingsDialogState extends State<AppSettingsDialog> {
  final _geminiKeyController = TextEditingController();
  final _mistralKeyController = TextEditingController();
  String _provider = 'gemini';
  String _geminiModel = 'gemini-2.0-flash';
  String _mistralModel = 'pixtral-12b-2409';
  bool _obscureGemini = true;
  bool _obscureMistral = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  static const List<String> _geminiOptions = [
    'gemini-2.0-flash',
    'gemini-1.5-flash',
    'gemini-1.5-pro',
    'gemini-3.5-flash-lite',
  ];

  static const List<String> _mistralOptions = [
    'pixtral-12b-2409',
    'pixtral-large-latest',
  ];

  void _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final loadedGemini = prefs.getString('gemini_model') ?? 'gemini-2.0-flash';
    final loadedMistral = prefs.getString('mistral_model') ?? 'pixtral-12b-2409';

    setState(() {
      _geminiKeyController.text = prefs.getString('gemini_api_key') ?? '';
      _mistralKeyController.text = prefs.getString('mistral_api_key') ?? '';
      _provider = prefs.getString('ai_provider') ?? 'gemini';
      _geminiModel = _geminiOptions.contains(loadedGemini) ? loadedGemini : 'gemini-2.0-flash';
      _mistralModel = _mistralOptions.contains(loadedMistral) ? loadedMistral : 'pixtral-12b-2409';
    });
  }

  void _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('gemini_api_key', _geminiKeyController.text.trim());
    await prefs.setString('mistral_api_key', _mistralKeyController.text.trim());
    await prefs.setString('ai_provider', _provider);
    await prefs.setString('gemini_model', _geminiModel);
    await prefs.setString('mistral_model', _mistralModel);

    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Einstellungen gespeichert!')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1A1B26),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: const Row(
        children: [
          Icon(Icons.settings, color: Color(0xFF6366F1)),
          SizedBox(width: 10),
          Text('KI- & App-Einstellungen'),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Bevorzugter KI-Dienst:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white70),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'gemini', label: Text('Google Gemini', overflow: TextOverflow.ellipsis)),
                    ButtonSegment(value: 'mistral', label: Text('Mistral AI', overflow: TextOverflow.ellipsis)),
                  ],
                  selected: {_provider},
                  onSelectionChanged: (val) {
                    setState(() => _provider = val.first);
                  },
                ),
              ),
              const SizedBox(height: 18),
              // Gemini Settings
              const Text(
                'Google Gemini API',
                style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF00D2FF)),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _geminiKeyController,
                obscureText: _obscureGemini,
                decoration: InputDecoration(
                  labelText: 'Gemini API-Key',
                  hintText: 'AIzaSy...',
                  filled: true,
                  fillColor: const Color(0xFF14151E),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  suffixIcon: IconButton(
                    icon: Icon(_obscureGemini ? Icons.visibility_off : Icons.visibility, size: 18),
                    onPressed: () => setState(() => _obscureGemini = !_obscureGemini),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _geminiOptions.contains(_geminiModel) ? _geminiModel : 'gemini-2.0-flash',
                decoration: InputDecoration(
                  labelText: 'Gemini Modell',
                  filled: true,
                  fillColor: const Color(0xFF14151E),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                dropdownColor: const Color(0xFF1A1B26),
                items: const [
                  DropdownMenuItem(value: 'gemini-2.0-flash', child: Text('gemini-2.0-flash (Schnell & Neueste)', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 'gemini-1.5-flash', child: Text('gemini-1.5-flash', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 'gemini-1.5-pro', child: Text('gemini-1.5-pro', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 'gemini-3.5-flash-lite', child: Text('gemini-3.5-flash-lite', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _geminiModel = val);
                },
              ),
              const SizedBox(height: 18),
              // Mistral Settings
              const Text(
                'Mistral AI (Pixtral)',
                style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFFF9500)),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _mistralKeyController,
                obscureText: _obscureMistral,
                decoration: InputDecoration(
                  labelText: 'Mistral API-Key',
                  hintText: 'mis_...',
                  filled: true,
                  fillColor: const Color(0xFF14151E),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  suffixIcon: IconButton(
                    icon: Icon(_obscureMistral ? Icons.visibility_off : Icons.visibility, size: 18),
                    onPressed: () => setState(() => _obscureMistral = !_obscureMistral),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _mistralOptions.contains(_mistralModel) ? _mistralModel : 'pixtral-12b-2409',
                decoration: InputDecoration(
                  labelText: 'Mistral Modell',
                  filled: true,
                  fillColor: const Color(0xFF14151E),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                dropdownColor: const Color(0xFF1A1B26),
                items: const [
                  DropdownMenuItem(value: 'pixtral-12b-2409', child: Text('pixtral-12b-2409 (Vision)', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 'pixtral-large-latest', child: Text('pixtral-large-latest', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _mistralModel = val);
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Abbrechen'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF6366F1)),
          onPressed: _saveSettings,
          child: const Text('Speichern', style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}

// =========================================================================
// TAB 1: NAHRUNGS- & KALORIENTRACKER
// =========================================================================

class FoodTrackerTab extends StatefulWidget {
  final String dateKey;
  const FoodTrackerTab({super.key, required this.dateKey});

  @override
  State<FoodTrackerTab> createState() => _FoodTrackerTabState();
}

class _FoodTrackerTabState extends State<FoodTrackerTab> {
  List<FoodEntry> _entries = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadEntries();
  }

  @override
  void didUpdateWidget(covariant FoodTrackerTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dateKey != widget.dateKey) {
      _loadEntries();
    }
  }

  /// Öffentliche Methode zum Neuladen bei Synchronisation
  void reload() {
    _loadEntries();
  }

  Future<void> _loadEntries() async {
    setState(() => _isLoading = true);
    final list = await DatabaseHelper.instance.getFoodEntriesForDate(widget.dateKey);
    if (mounted) {
      setState(() {
        _entries = list;
        _isLoading = false;
      });
    }
  }

  double get _totalCalories => _entries.fold(0.0, (sum, e) => sum + e.calories);
  double get _totalProtein => _entries.fold(0.0, (sum, e) => sum + e.protein);
  double get _totalCarbs => _entries.fold(0.0, (sum, e) => sum + e.carbs);
  double get _totalFat => _entries.fold(0.0, (sum, e) => sum + e.fat);

  void openAddEditDialogWithEntry(FoodEntry entry) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1B26),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => AddEditFoodModal(
        dateKey: widget.dateKey,
        existingEntry: entry,
        defaultMealType: entry.mealType,
      ),
    );
    if (result == true) {
      _loadEntries();
    }
  }

  void _openAddEditDialog([FoodEntry? entry, String? defaultMealType]) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1B26),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => AddEditFoodModal(
        dateKey: widget.dateKey,
        existingEntry: entry,
        defaultMealType: defaultMealType ?? 'breakfast',
      ),
    );
    if (result == true) {
      _loadEntries();
    }
  }

  void _deleteEntry(FoodEntry entry) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1B26),
        title: const Text('Eintrag löschen?'),
        content: Text('Möchtest du "${entry.title}" wirklich löschen?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Löschen', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await DatabaseHelper.instance.deleteFoodEntry(entry.id);
      _loadEntries();
    }
  }

  void _toggleFavorite(FoodEntry entry) async {
    final newStatus = !entry.isFavorite;
    await DatabaseHelper.instance.toggleFoodEntryFavorite(entry.id, newStatus);
    await _loadEntries();
    if (mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(
            newStatus
                ? '⭐ "${entry.title}" als Favorit markiert.'
                : 'Aus Favoriten entfernt: "${entry.title}".',
          ),
        ),
      );
    }
  }

  void _openFavoritesForMealType(String mealType) async {
    final favs = await DatabaseHelper.instance.getFavoriteFoodEntries();
    if (!mounted) return;
    if (favs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Noch keine Favoriten vorhanden. Markiere eine Mahlzeit mit dem Stern ⭐!'),
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1B26),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.star, color: Color(0xFFFFC107), size: 22),
                    const SizedBox(width: 8),
                    const Text(
                      'Favorit auswählen',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20, color: Colors.white70),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: favs.length,
                    separatorBuilder: (context, idx) => const Divider(height: 1, color: Color(0xFF2A2D40)),
                    itemBuilder: (context, idx) {
                      final f = favs[idx];
                      return ListTile(
                        leading: const Icon(Icons.star, color: Color(0xFFFFC107)),
                        title: Text(f.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          [
                            if (f.portion.isNotEmpty) f.portion,
                            '${f.calories.toStringAsFixed(0)} kcal',
                            if (f.protein > 0) 'P: ${f.protein.toStringAsFixed(1)}g',
                            if (f.carbs > 0) 'K: ${f.carbs.toStringAsFixed(1)}g',
                            if (f.fat > 0) 'F: ${f.fat.toStringAsFixed(1)}g',
                          ].join(' • '),
                          style: const TextStyle(fontSize: 12, color: Colors.white54),
                        ),
                        trailing: const Icon(Icons.add_circle_outline, color: Color(0xFF00D2FF)),
                        onTap: () {
                          Navigator.pop(ctx);
                          final timeStr = '${TimeOfDay.now().hour.toString().padLeft(2, '0')}:${TimeOfDay.now().minute.toString().padLeft(2, '0')}';
                          final prefilled = f.copyWith(
                            id: DateTime.now().millisecondsSinceEpoch.toString(),
                            date: widget.dateKey,
                            time: timeStr,
                            mealType: mealType,
                            isFavorite: true,
                            created: DateTime.now().toIso8601String(),
                            updated: DateTime.now().toIso8601String(),
                          );
                          openAddEditDialogWithEntry(prefilled);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: _loadEntries,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Nährwert-Tageskarte
          _buildSummaryCard(),
          const SizedBox(height: 20),

          // Mahlzeiten-Kategorien
          _buildMealSection('breakfast', 'Frühstück', '🥣', const Color(0xFFF59E0B)),
          const SizedBox(height: 14),
          _buildMealSection('lunch', 'Mittagessen', '🍲', const Color(0xFF10B981)),
          const SizedBox(height: 14),
          _buildMealSection('dinner', 'Abendessen', '🍽️', const Color(0xFF6366F1)),
          const SizedBox(height: 14),
          _buildMealSection('snack', 'Snacks & Getränke', '🍎', const Color(0xFFEC4899)),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Widget _buildSummaryCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF242638),
            const Color(0xFF1A1B26).withValues(alpha: 0.8),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF33364D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Tagesübersicht',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white70),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.local_fire_department, color: Color(0xFFFF7A00), size: 16),
                    const SizedBox(width: 4),
                    Text(
                      '${_totalCalories.toStringAsFixed(0)} kcal',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildMacroStat('Protein', '${_totalProtein.toStringAsFixed(1)} g', const Color(0xFF10B981)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMacroStat('Kohlenhydrate', '${_totalCarbs.toStringAsFixed(1)} g', const Color(0xFF00D2FF)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMacroStat('Fett', '${_totalFat.toStringAsFixed(1)} g', const Color(0xFFF59E0B)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMacroStat(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF14151E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: Colors.white54)),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: color),
          ),
        ],
      ),
    );
  }

  Widget _buildMealSection(String mealType, String title, String emoji, Color accentColor) {
    final mealEntries = _entries.where((e) => e.mealType == mealType).toList();
    final mealCalories = mealEntries.fold(0.0, (sum, e) => sum + e.calories);

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1A1B26),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF2A2D40)),
      ),
      child: Column(
        children: [
          // Section Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Row(
              children: [
                Text(emoji, style: const TextStyle(fontSize: 18)),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const Spacer(),
                if (mealCalories > 0)
                  Text(
                    '${mealCalories.toStringAsFixed(0)} kcal',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: accentColor),
                  ),
                if (!LocalSyncService.isDesktop) ...[
                  IconButton(
                    icon: const Icon(Icons.star_rounded, size: 20, color: Color(0xFFFFC107)),
                    tooltip: '$title aus Favoriten wählen',
                    onPressed: () => _openFavoritesForMealType(mealType),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline, size: 20, color: Color(0xFF00D2FF)),
                    tooltip: '$title hinzufügen',
                    onPressed: () => _openAddEditDialog(null, mealType),
                  ),
                ],
              ],
            ),
          ),
          if (mealEntries.isNotEmpty) const Divider(height: 1, color: Color(0xFF2A2D40)),
          // Items List
          if (mealEntries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Keine Einträge',
                style: TextStyle(fontSize: 13, color: Colors.white.withValues(alpha: 0.3)),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: mealEntries.length,
              separatorBuilder: (context, idx) => const Divider(height: 1, color: Color(0xFF242638), indent: 16, endIndent: 16),
              itemBuilder: (context, idx) {
                final item = mealEntries[idx];
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                  onTap: LocalSyncService.isDesktop ? null : () => _openAddEditDialog(item),
                  title: Row(
                    children: [
                      Flexible(
                        child: Text(
                          item.title,
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (item.isAiEstimated) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF00D2FF).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFF00D2FF).withValues(alpha: 0.4), width: 0.8),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.auto_awesome, size: 10, color: Color(0xFF00D2FF)),
                              SizedBox(width: 3),
                              Text(
                                'KI',
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF00D2FF)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  subtitle: Text(
                    [
                      if (item.portion.isNotEmpty) item.portion,
                      if (item.protein > 0) 'P: ${item.protein.toStringAsFixed(1)}g',
                      if (item.carbs > 0) 'K: ${item.carbs.toStringAsFixed(1)}g',
                      if (item.fat > 0) 'F: ${item.fat.toStringAsFixed(1)}g',
                    ].join(' • '),
                    style: const TextStyle(fontSize: 12, color: Colors.white54),
                  ),
                  trailing: LocalSyncService.isDesktop
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (item.isFavorite)
                              const Padding(
                                padding: EdgeInsets.only(right: 6),
                                child: Icon(Icons.star, size: 18, color: Color(0xFFFFC107)),
                              ),
                            Text(
                              '${item.calories.toStringAsFixed(0)} kcal',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white70),
                            ),
                          ],
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: Icon(
                                item.isFavorite ? Icons.star : Icons.star_border,
                                size: 20,
                                color: item.isFavorite ? const Color(0xFFFFC107) : Colors.white38,
                              ),
                              tooltip: item.isFavorite ? 'Favorit entfernen' : 'Als Favorit markieren',
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                              onPressed: () => _toggleFavorite(item),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${item.calories.toStringAsFixed(0)} kcal',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white70),
                            ),
                            const SizedBox(width: 4),
                            PopupMenuButton<String>(
                              icon: const Icon(Icons.more_vert, size: 18, color: Colors.white38),
                              color: const Color(0xFF242638),
                              onSelected: (val) {
                                if (val == 'toggle_fav') _toggleFavorite(item);
                                if (val == 'edit') _openAddEditDialog(item);
                                if (val == 'delete') _deleteEntry(item);
                              },
                              itemBuilder: (context) => [
                                PopupMenuItem(
                                  value: 'toggle_fav',
                                  child: Row(
                                    children: [
                                      Icon(item.isFavorite ? Icons.star_border : Icons.star, size: 16, color: const Color(0xFFFFC107)),
                                      const SizedBox(width: 8),
                                      Text(item.isFavorite ? 'Aus Favoriten entfernen' : 'Als Favorit speichern'),
                                    ],
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: 'edit',
                                  child: Row(children: [Icon(Icons.edit, size: 16), SizedBox(width: 8), Text('Bearbeiten')]),
                                ),
                                const PopupMenuItem(
                                  value: 'delete',
                                  child: Row(children: [Icon(Icons.delete, size: 16, color: Colors.redAccent), SizedBox(width: 8), Text('Löschen', style: TextStyle(color: Colors.redAccent))]),
                                ),
                              ],
                            ),
                          ],
                        ),
                );
              },
            ),
        ],
      ),
    );
  }
}

// Modal zum Hinzufügen / Bearbeiten von Nahrung mit Live-Suche & Scanner
class AddEditFoodModal extends StatefulWidget {
  final String dateKey;
  final FoodEntry? existingEntry;
  final String defaultMealType;

  const AddEditFoodModal({
    super.key,
    required this.dateKey,
    this.existingEntry,
    required this.defaultMealType,
  });

  @override
  State<AddEditFoodModal> createState() => _AddEditFoodModalState();
}

class _AddEditFoodModalState extends State<AddEditFoodModal> {
  final _titleController = TextEditingController();
  final _portionController = TextEditingController();
  final _caloriesController = TextEditingController();
  final _proteinController = TextEditingController();
  final _carbsController = TextEditingController();
  final _fatController = TextEditingController();
  final _notesController = TextEditingController();

  late String _selectedMealType;
  TimeOfDay _selectedTime = TimeOfDay.now();

  bool _isFavorite = false;
  List<FoodEntry> _savedFavorites = [];

  List<FoodDatabaseItem> _searchResults = [];
  bool _isSearchingDb = false;
  bool _isEstimatingAi = false;
  bool _isAiEstimated = false;
  Timer? _searchDebounce;

  double? _baseCaloriesPer100g;
  double? _baseProteinPer100g;
  double? _baseCarbsPer100g;
  double? _baseFatPer100g;

  @override
  void initState() {
    super.initState();
    if (widget.existingEntry != null) {
      final e = widget.existingEntry!;
      _isFavorite = e.isFavorite;
      _isAiEstimated = e.isAiEstimated;
      _titleController.text = e.title;
      _portionController.text = e.portion;
      _caloriesController.text = e.calories > 0 ? e.calories.toStringAsFixed(0) : '';
      _proteinController.text = e.protein > 0 ? e.protein.toStringAsFixed(1) : '';
      _carbsController.text = e.carbs > 0 ? e.carbs.toStringAsFixed(1) : '';
      _fatController.text = e.fat > 0 ? e.fat.toStringAsFixed(1) : '';
      _notesController.text = e.notes;
      _selectedMealType = e.mealType;

      final grams = _extractNumber(e.portion) ?? 100.0;
      final factor = grams > 0 ? (100.0 / grams) : 1.0;
      _baseCaloriesPer100g = e.calories * factor;
      _baseProteinPer100g = e.protein * factor;
      _baseCarbsPer100g = e.carbs * factor;
      _baseFatPer100g = e.fat * factor;

      try {
        final parts = e.time.split(':');
        _selectedTime = TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
      } catch (_) {}
    } else {
      _selectedMealType = widget.defaultMealType;
    }
    _loadFavorites();
  }

  void _loadFavorites() async {
    final favs = await DatabaseHelper.instance.getFavoriteFoodEntries();
    if (mounted) {
      setState(() => _savedFavorites = favs);
    }
  }

  List<FoodEntry> get _matchingFavorites {
    final q = _titleController.text.trim().toLowerCase();
    if (q.length < 2) return [];
    return _savedFavorites.where((f) => f.title.toLowerCase().contains(q)).toList();
  }

  void _selectFavorite(FoodEntry fav) {
    final grams = _extractNumber(fav.portion) ?? 100.0;
    final factor = grams > 0 ? (100.0 / grams) : 1.0;
    _baseCaloriesPer100g = fav.calories * factor;
    _baseProteinPer100g = fav.protein * factor;
    _baseCarbsPer100g = fav.carbs * factor;
    _baseFatPer100g = fav.fat * factor;

    setState(() {
      _titleController.text = fav.title;
      _portionController.text = fav.portion.isNotEmpty ? fav.portion : '${grams.toStringAsFixed(0)}g';
      _caloriesController.text = fav.calories > 0 ? fav.calories.toStringAsFixed(0) : '';
      _proteinController.text = fav.protein > 0 ? fav.protein.toStringAsFixed(1) : '';
      _carbsController.text = fav.carbs > 0 ? fav.carbs.toStringAsFixed(1) : '';
      _fatController.text = fav.fat > 0 ? fav.fat.toStringAsFixed(1) : '';
      _notesController.text = fav.notes;
      _selectedMealType = fav.mealType;
      _isFavorite = true;
      _isAiEstimated = fav.isAiEstimated;
      _searchResults = [];
    });
  }

  void _showFavoritesPicker() async {
    final favs = await DatabaseHelper.instance.getFavoriteFoodEntries();
    if (!mounted) return;
    if (favs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Noch keine Favoriten gespeichert. Markiere eine Mahlzeit mit dem Stern ⭐!'),
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1B26),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.star, color: Color(0xFFFFC107), size: 22),
                    const SizedBox(width: 8),
                    const Text(
                      'Meine Favoriten',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20, color: Colors.white70),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: favs.length,
                    separatorBuilder: (context, idx) => const Divider(height: 1, color: Color(0xFF2A2D40)),
                    itemBuilder: (context, idx) {
                      final f = favs[idx];
                      return ListTile(
                        leading: const Icon(Icons.star, color: Color(0xFFFFC107)),
                        title: Text(f.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          [
                            if (f.portion.isNotEmpty) f.portion,
                            '${f.calories.toStringAsFixed(0)} kcal',
                            if (f.protein > 0) 'P: ${f.protein.toStringAsFixed(1)}g',
                            if (f.carbs > 0) 'K: ${f.carbs.toStringAsFixed(1)}g',
                            if (f.fat > 0) 'F: ${f.fat.toStringAsFixed(1)}g',
                          ].join(' • '),
                          style: const TextStyle(fontSize: 12, color: Colors.white54),
                        ),
                        trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.white30),
                        onTap: () {
                          Navigator.pop(ctx);
                          _selectFavorite(f);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _titleController.dispose();
    _portionController.dispose();
    _caloriesController.dispose();
    _proteinController.dispose();
    _carbsController.dispose();
    _fatController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  double? _extractNumber(String text) {
    final match = RegExp(r'([\d]+(?:[.,]\d+)?)').firstMatch(text);
    if (match != null) {
      final numStr = match.group(1)!.replaceAll(',', '.');
      return double.tryParse(numStr);
    }
    return null;
  }

  void _onPortionChanged(String val) {
    final grams = _extractNumber(val);
    if (grams != null && grams > 0) {
      _calculateAndApplyNutrients(grams);
    }
  }

  void _calculateAndApplyNutrients(double grams) {
    if (_baseCaloriesPer100g == null) {
      final curCal = double.tryParse(_caloriesController.text.replaceAll(',', '.')) ?? 0;
      final curProt = double.tryParse(_proteinController.text.replaceAll(',', '.')) ?? 0;
      final curCarbs = double.tryParse(_carbsController.text.replaceAll(',', '.')) ?? 0;
      final curFat = double.tryParse(_fatController.text.replaceAll(',', '.')) ?? 0;
      if (curCal > 0 || curProt > 0 || curCarbs > 0 || curFat > 0) {
        _baseCaloriesPer100g = curCal;
        _baseProteinPer100g = curProt;
        _baseCarbsPer100g = curCarbs;
        _baseFatPer100g = curFat;
      }
    }

    if (_baseCaloriesPer100g != null) {
      final factor = grams / 100.0;
      final newCal = _baseCaloriesPer100g! * factor;
      final newProt = (_baseProteinPer100g ?? 0) * factor;
      final newCarbs = (_baseCarbsPer100g ?? 0) * factor;
      final newFat = (_baseFatPer100g ?? 0) * factor;

      setState(() {
        _caloriesController.text = newCal.toStringAsFixed(0);
        _proteinController.text = newProt > 0 ? newProt.toStringAsFixed(1) : '0.0';
        _carbsController.text = newCarbs > 0 ? newCarbs.toStringAsFixed(1) : '0.0';
        _fatController.text = newFat > 0 ? newFat.toStringAsFixed(1) : '0.0';
      });
    }
  }

  void _setQuickPortion(double grams) {
    _portionController.text = '${grams.toStringAsFixed(0)}g';
    _calculateAndApplyNutrients(grams);
  }

  void _searchFoodDb(String query) {
    _searchDebounce?.cancel();
    final clean = query.trim();
    if (clean.length < 2) {
      setState(() {
        _searchResults = [];
        _isSearchingDb = false;
      });
      return;
    }

    setState(() => _isSearchingDb = true);
    _searchDebounce = Timer(const Duration(milliseconds: 180), () async {
      final results = await FoodDatabaseService.searchProducts(clean);
      if (mounted) {
        setState(() {
          _searchResults = results;
          _isSearchingDb = false;
        });
      }
    });
  }

  void _selectSearchResult(FoodDatabaseItem item) {
    _baseCaloriesPer100g = item.caloriesPer100g;
    _baseProteinPer100g = item.proteinPer100g;
    _baseCarbsPer100g = item.carbsPer100g;
    _baseFatPer100g = item.fatPer100g;

    final grams = _extractNumber(item.servingSize) ?? 100.0;
    final factor = grams / 100.0;

    setState(() {
      _titleController.text = item.displayName;
      _portionController.text = item.servingSize.isNotEmpty ? item.servingSize : '${grams.toStringAsFixed(0)}g';
      _caloriesController.text = (item.caloriesPer100g * factor).toStringAsFixed(0);
      _proteinController.text = (item.proteinPer100g * factor).toStringAsFixed(1);
      _carbsController.text = (item.carbsPer100g * factor).toStringAsFixed(1);
      _fatController.text = (item.fatPer100g * factor).toStringAsFixed(1);
      if (item.barcode.isNotEmpty) {
        _notesController.text = 'Barcode: ${item.barcode}';
      }
      _isAiEstimated = false;
      _searchResults = [];
    });
  }

  void _scanBarcode() async {
    final barcode = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (context) => const BarcodeScannerDialog()),
    );
    if (barcode != null && barcode.isNotEmpty) {
      setState(() => _isSearchingDb = true);
      final item = await FoodDatabaseService.getProductByBarcode(barcode);
      setState(() => _isSearchingDb = false);
      if (item != null) {
        _selectSearchResult(item);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Kein Produkt für Barcode $barcode gefunden.')),
        );
      }
    }
  }

  void _scanAiPhoto() async {
    final picker = ImagePicker();
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: const Color(0xFF1A1B26),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt, color: Color(0xFF00D2FF)),
              title: const Text('Foto aufnehmen (Kamera)'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: Color(0xFF6366F1)),
              title: const Text('Aus Galerie wählen'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );

    if (source == null) return;

    final picked = await picker.pickImage(source: source, maxWidth: 1024, maxHeight: 1024, imageQuality: 85);
    if (picked == null) return;

    if (!mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: Card(
          color: Color(0xFF1A1B26),
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: Color(0xFF00D2FF)),
                SizedBox(height: 16),
                Text('KI analysiert Gericht...', style: TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      final bytes = await picked.readAsBytes();
      final aiResult = await AiNutritionService.analyzeFoodImage(bytes);
      if (mounted) Navigator.pop(context); // Close loading

      if (mounted) {
        final grams = _extractNumber(aiResult.portion) ?? 100.0;
        final factor = grams > 0 ? (100.0 / grams) : 1.0;
        _baseCaloriesPer100g = aiResult.calories * factor;
        _baseProteinPer100g = aiResult.protein * factor;
        _baseCarbsPer100g = aiResult.carbs * factor;
        _baseFatPer100g = aiResult.fat * factor;

        setState(() {
          _titleController.text = aiResult.title;
          _portionController.text = aiResult.portion.isNotEmpty ? aiResult.portion : '${grams.toStringAsFixed(0)}g';
          _caloriesController.text = aiResult.calories.toStringAsFixed(0);
          _proteinController.text = aiResult.protein.toStringAsFixed(1);
          _carbsController.text = aiResult.carbs.toStringAsFixed(1);
          _fatController.text = aiResult.fat.toStringAsFixed(1);
          _selectedMealType = aiResult.mealType;
          final notePrefix = '✨ KI-Schätzung (Foto)';
          _notesController.text = aiResult.notes.isNotEmpty ? '$notePrefix: ${aiResult.notes}' : notePrefix;
          _isAiEstimated = true;
          _searchResults = [];
        });
      }
    } catch (e) {
      if (mounted) Navigator.pop(context);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: Colors.redAccent, content: Text('Fehler bei der KI-Analyse: $e')),
        );
      }
    }
  }

  void _estimateWithAi([String? customQuery]) async {
    final query = (customQuery ?? _titleController.text).trim();
    if (query.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bitte gib zuerst eine Speise oder ein Lebensmittel ein.')),
      );
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _isEstimatingAi = true;
      _searchResults = [];
    });

    try {
      final aiResult = await AiNutritionService.analyzeFoodText(
        query,
        mealTypeHint: _selectedMealType,
      );

      if (!mounted) return;

      final grams = _extractNumber(aiResult.portion) ?? 100.0;
      final factor = grams > 0 ? (100.0 / grams) : 1.0;
      _baseCaloriesPer100g = aiResult.calories * factor;
      _baseProteinPer100g = aiResult.protein * factor;
      _baseCarbsPer100g = aiResult.carbs * factor;
      _baseFatPer100g = aiResult.fat * factor;

      setState(() {
        _titleController.text = aiResult.title;
        _portionController.text = aiResult.portion.isNotEmpty ? aiResult.portion : '${grams.toStringAsFixed(0)}g';
        _caloriesController.text = aiResult.calories.toStringAsFixed(0);
        _proteinController.text = aiResult.protein.toStringAsFixed(1);
        _carbsController.text = aiResult.carbs.toStringAsFixed(1);
        _fatController.text = aiResult.fat.toStringAsFixed(1);
        if (aiResult.mealType.isNotEmpty && ['breakfast', 'lunch', 'dinner', 'snack'].contains(aiResult.mealType)) {
          _selectedMealType = aiResult.mealType;
        }
        final notePrefix = '✨ KI-Schätzung';
        _notesController.text = aiResult.notes.isNotEmpty ? '$notePrefix: ${aiResult.notes}' : notePrefix;
        _isAiEstimated = true;
        _isEstimatingAi = false;
        _searchResults = [];
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF10B981),
          content: Text('Nährwerte für "${aiResult.title}" mit KI geschätzt!'),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isEstimatingAi = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.redAccent,
            content: Text('Fehler bei der KI-Berechnung: $e'),
          ),
        );
      }
    }
  }

  void _save() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bitte gib eine Bezeichnung ein.')),
      );
      return;
    }

    final timeStr = '${_selectedTime.hour.toString().padLeft(2, '0')}:${_selectedTime.minute.toString().padLeft(2, '0')}';
    final now = DateTime.now().toIso8601String();

    final entry = FoodEntry(
      id: widget.existingEntry?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      date: widget.dateKey,
      time: timeStr,
      mealType: _selectedMealType,
      title: title,
      portion: _portionController.text.trim(),
      calories: double.tryParse(_caloriesController.text.replaceAll(',', '.')) ?? 0.0,
      protein: double.tryParse(_proteinController.text.replaceAll(',', '.')) ?? 0.0,
      carbs: double.tryParse(_carbsController.text.replaceAll(',', '.')) ?? 0.0,
      fat: double.tryParse(_fatController.text.replaceAll(',', '.')) ?? 0.0,
      notes: _notesController.text.trim(),
      isFavorite: _isFavorite,
      created: widget.existingEntry?.created ?? now,
      updated: now,
    );

    await DatabaseHelper.instance.insertOrUpdateFoodEntry(entry);
    if (mounted) {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        left: 20,
        right: 20,
        top: 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          widget.existingEntry == null ? 'Nahrung eintragen' : 'Eintrag bearbeiten',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          _isFavorite ? Icons.star : Icons.star_border,
                          color: _isFavorite ? const Color(0xFFFFC107) : Colors.white60,
                          size: 24,
                        ),
                        tooltip: _isFavorite ? 'Favorit (Klicken zum Entfernen)' : 'Als Favorit markieren',
                        onPressed: () => setState(() => _isFavorite = !_isFavorite),
                      ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.star_rounded, color: Color(0xFFFFC107)),
                      tooltip: 'Aus Favoriten wählen',
                      onPressed: _showFavoritesPicker,
                    ),
                    IconButton(
                      icon: const Icon(Icons.qr_code_scanner, color: Color(0xFF10B981)),
                      tooltip: 'Barcode scannen',
                      onPressed: _scanBarcode,
                    ),
                    IconButton(
                      icon: const Icon(Icons.auto_awesome, color: Color(0xFF00D2FF)),
                      tooltip: 'KI-Foto-Scan',
                      onPressed: _scanAiPhoto,
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Mahlzeit Typ Segmented Button
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'breakfast', label: Text('Frühst.')),
                ButtonSegment(value: 'lunch', label: Text('Mittag')),
                ButtonSegment(value: 'dinner', label: Text('Abend')),
                ButtonSegment(value: 'snack', label: Text('Snack')),
              ],
              selected: {_selectedMealType},
              onSelectionChanged: (val) {
                setState(() => _selectedMealType = val.first);
              },
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _titleController,
              autofocus: widget.existingEntry == null,
              onChanged: (val) {
                _searchFoodDb(val);
                if (val.trim().isEmpty) {
                  setState(() => _isAiEstimated = false);
                }
              },
              onSubmitted: (val) {
                if (_searchResults.isEmpty && val.trim().isNotEmpty && !_isEstimatingAi) {
                  _estimateWithAi(val);
                }
              },
              decoration: InputDecoration(
                labelText: 'Bezeichnung / Lebensmittel suchen *',
                hintText: 'z.B. 3 Brote mit Leberwurst, Haferflocken...',
                prefixIcon: const Icon(Icons.search, color: Color(0xFF00D2FF)),
                suffixIcon: _isSearchingDb || _isEstimatingAi
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF00D2FF))),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_titleController.text.trim().isNotEmpty)
                            IconButton(
                              icon: const Icon(Icons.clear, size: 18, color: Colors.white38),
                              tooltip: 'Text löschen',
                              onPressed: () {
                                _titleController.clear();
                                setState(() {
                                  _searchResults = [];
                                  _isAiEstimated = false;
                                });
                              },
                            ),
                          IconButton(
                            icon: const Icon(Icons.auto_awesome, color: Color(0xFF00D2FF), size: 20),
                            tooltip: 'Nährwerte mit KI schätzen',
                            onPressed: _isEstimatingAi ? null : () => _estimateWithAi(),
                          ),
                        ],
                      ),
                filled: true,
                fillColor: const Color(0xFF14151E),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            // Live Search Suggestions & Favorites List
            if (_matchingFavorites.isNotEmpty || _searchResults.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 6),
                constraints: const BoxConstraints(maxHeight: 200),
                decoration: BoxDecoration(
                  color: const Color(0xFF242638),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF33364D)),
                ),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final fav in _matchingFavorites)
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.star, color: Color(0xFFFFC107), size: 18),
                        title: Row(
                          children: [
                            Flexible(
                              child: Text(
                                fav.title,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFFFFD54F)),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFC107).withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text('Favorit', style: TextStyle(fontSize: 9, color: Color(0xFFFFC107), fontWeight: FontWeight.bold)),
                            ),
                            if (fav.isAiEstimated) ...[
                              const SizedBox(width: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF00D2FF).withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: const Color(0xFF00D2FF).withValues(alpha: 0.4), width: 0.8),
                                ),
                                child: const Text('KI', style: TextStyle(fontSize: 9, color: Color(0xFF00D2FF), fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ],
                        ),
                        subtitle: Text(
                          [
                            if (fav.portion.isNotEmpty) fav.portion,
                            '${fav.calories.toStringAsFixed(0)} kcal',
                            if (fav.protein > 0) 'P: ${fav.protein.toStringAsFixed(1)}g',
                            if (fav.carbs > 0) 'K: ${fav.carbs.toStringAsFixed(1)}g',
                            if (fav.fat > 0) 'F: ${fav.fat.toStringAsFixed(1)}g',
                          ].join(' • '),
                          style: const TextStyle(fontSize: 11, color: Colors.white70),
                        ),
                        onTap: () => _selectFavorite(fav),
                      ),
                    if (_matchingFavorites.isNotEmpty && _searchResults.isNotEmpty)
                      const Divider(height: 1, color: Color(0xFF33364D)),
                    for (final item in _searchResults)
                      ListTile(
                        dense: true,
                        title: Text(item.displayName, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                        subtitle: Text(
                          '${item.caloriesPer100g.toStringAsFixed(0)} kcal • P: ${item.proteinPer100g.toStringAsFixed(1)}g • K: ${item.carbsPer100g.toStringAsFixed(1)}g • F: ${item.fatPer100g.toStringAsFixed(1)}g',
                          style: const TextStyle(fontSize: 11, color: Colors.white54),
                        ),
                        onTap: () => _selectSearchResult(item),
                      ),
                  ],
                ),
              ),
            // KI-Vorschlag wenn nicht in lokaler Datenbank gefunden
            if (_titleController.text.trim().length >= 2 &&
                !_isSearchingDb &&
                !_isEstimatingAi &&
                _searchResults.isEmpty &&
                _matchingFavorites.isEmpty)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B1D2C),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF00D2FF).withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF00D2FF).withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.auto_awesome, color: Color(0xFF00D2FF), size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Nicht in Datenbank gefunden',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Nährwerte für "${_titleController.text.trim()}" automatisch mit KI berechnen?',
                            style: const TextStyle(fontSize: 11, color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF00D2FF),
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () => _estimateWithAi(),
                      icon: const Icon(Icons.auto_awesome, size: 14),
                      label: const Text('KI-Berechnung', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    ),
                  ],
                ),
              ),
            // Anzeige, dass Eintrag mit KI geschätzt wurde
            if (_isAiEstimated)
              Container(
                margin: const EdgeInsets.only(top: 10, bottom: 2),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF00D2FF).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF00D2FF).withValues(alpha: 0.35)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.auto_awesome, size: 16, color: Color(0xFF00D2FF)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Nährwerte wurden mit KI geschätzt (nicht aus lokaler Datenbank)',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF00D2FF)),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            // Schnellauswahl Portionen
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final g in [50.0, 100.0, 150.0, 200.0, 250.0, 300.0, 500.0])
                    Padding(
                      padding: const EdgeInsets.only(right: 6, bottom: 8),
                      child: ActionChip(
                        label: Text('${g.toStringAsFixed(0)}g', style: const TextStyle(fontSize: 12)),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        visualDensity: VisualDensity.compact,
                        backgroundColor: const Color(0xFF242638),
                        onPressed: () => _setQuickPortion(g),
                      ),
                    ),
                ],
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _portionController,
                    onChanged: _onPortionChanged,
                    decoration: InputDecoration(
                      labelText: 'Portion / Menge',
                      hintText: 'z.B. 100g, 250g',
                      filled: true,
                      fillColor: const Color(0xFF14151E),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _caloriesController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Kalorien (kcal)',
                      hintText: '0',
                      prefixIcon: const Icon(Icons.local_fire_department, color: Color(0xFFFF7A00)),
                      filled: true,
                      fillColor: const Color(0xFF14151E),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Makros
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _proteinController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Protein (g)',
                      hintText: '0.0',
                      filled: true,
                      fillColor: const Color(0xFF14151E),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _carbsController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Kohlenh. (g)',
                      hintText: '0.0',
                      filled: true,
                      fillColor: const Color(0xFF14151E),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _fatController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Fett (g)',
                      hintText: '0.0',
                      filled: true,
                      fillColor: const Color(0xFF14151E),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notesController,
              decoration: InputDecoration(
                labelText: 'Notizen / Zutaten',
                hintText: 'z.B. Selbst gekocht, ohne Zucker...',
                filled: true,
                fillColor: const Color(0xFF14151E),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6366F1),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _save,
              child: const Text('Speichern', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
}

// =========================================================================
// TAB 2: MEDIZINEINNAHME-TRACKER
// =========================================================================

class MedicationTrackerTab extends StatefulWidget {
  final String dateKey;
  const MedicationTrackerTab({super.key, required this.dateKey});

  @override
  State<MedicationTrackerTab> createState() => _MedicationTrackerTabState();
}

class _MedicationTrackerTabState extends State<MedicationTrackerTab> {
  List<Medication> _medications = [];
  List<MedicationLog> _todayLogs = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void didUpdateWidget(covariant MedicationTrackerTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dateKey != widget.dateKey) {
      _loadData();
    }
  }

  /// Öffentliche Methode zum Neuladen bei Synchronisation
  void reload() {
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final meds = await DatabaseHelper.instance.getActiveMedications();
    final logs = await DatabaseHelper.instance.getMedicationLogsForDate(widget.dateKey);
    if (mounted) {
      setState(() {
        _medications = meds;
        _todayLogs = logs;
        _isLoading = false;
      });
    }
  }

  bool _isMedTaken(String medId) {
    return _todayLogs.any((l) => l.medicationId == medId && l.isTaken == 1);
  }

  String? _getTakenTime(String medId) {
    try {
      return _todayLogs.firstWhere((l) => l.medicationId == medId && l.isTaken == 1).takenTime;
    } catch (_) {
      return null;
    }
  }

  void _toggleTaken(Medication med) async {
    final currentStatus = _isMedTaken(med.id);
    final willBeTaken = !currentStatus;
    await DatabaseHelper.instance.toggleMedicationTaken(med, widget.dateKey, willBeTaken);
    if (willBeTaken && med.intervalHours > 0) {
      await AdlosBotService.instance.scheduleMedicationReminder(med);
      if (mounted) {
        final hoursStr = med.intervalHours.toString().replaceAll('.0', '');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF10B981),
            content: Text(
              '${med.name} eingenommen. Erinnerung an Adlos in $hoursStr Std. geplant!',
            ),
          ),
        );
      }
    }
    _loadData();
  }

  void _openAddEditMedDialog([Medication? med]) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1B26),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => AddEditMedicationModal(existingMed: med),
    );
    if (result == true) {
      _loadData();
    }
  }

  void _deleteMed(Medication med) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1B26),
        title: const Text('Medikament entfernen?'),
        content: Text('Möchtest du "${med.name}" wirklich aus deinem Plan entfernen?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Entfernen', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await DatabaseHelper.instance.deleteMedication(med.id);
      _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final takenCount = _medications.where((m) => _isMedTaken(m.id)).length;
    final totalCount = _medications.length;

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Header Status Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xFF10B981).withValues(alpha: 0.2),
                  const Color(0xFF1A1B26),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.check_circle_outline, color: Color(0xFF10B981), size: 28),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Tägliche Einnahme',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        totalCount == 0
                            ? 'Noch keine Medikamente angelegt'
                            : '$takenCount von $totalCount Medikamenten eingenommen',
                        style: const TextStyle(fontSize: 13, color: Colors.white70),
                      ),
                    ],
                  ),
                ),
                if (!LocalSyncService.isDesktop)
                  IconButton.filled(
                    icon: const Icon(Icons.add, color: Colors.white),
                    style: IconButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                    tooltip: 'Medikament anlegen',
                    onPressed: () => _openAddEditMedDialog(),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Adlos Bot Status Banner
          ValueListenableBuilder<List<AdlosContact>>(
            valueListenable: AdlosBotService.instance.contactsNotifier,
            builder: (context, contacts, _) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF161722),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: contacts.isNotEmpty
                        ? const Color(0xFF6366F1).withValues(alpha: 0.5)
                        : const Color(0xFF2A2D40),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.smart_toy_outlined, color: Color(0xFF6366F1), size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Text(
                                'Adlos-Bot: ',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
                              ),
                              Text(
                                AdlosBotService.instance.botName,
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF00D2FF)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            contacts.isEmpty
                                ? 'Noch kein Adlos gekoppelt (QR-Code scannen)'
                                : '${contacts.length} Kontakt(e) gekoppelt • Erinnerungen aktiv',
                            style: TextStyle(
                              fontSize: 11,
                              color: contacts.isEmpty ? Colors.orangeAccent : const Color(0xFF10B981),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!LocalSyncService.isDesktop)
                      TextButton.icon(
                        icon: const Icon(Icons.qr_code, size: 16),
                        label: Text(contacts.isEmpty ? 'Koppeln' : 'QR-Code'),
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFF6366F1),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        ),
                        onPressed: () {
                          showDialog(
                            context: context,
                            builder: (context) => const AdlosPairingDialog(),
                          );
                        },
                      ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 16),

          // Sektionen nach Tageszeit
          _buildTimeCategorySection('morning', 'Morgens', '🌅', const Color(0xFFF59E0B)),
          const SizedBox(height: 14),
          _buildTimeCategorySection('noon', 'Mittags', '☀️', const Color(0xFF00D2FF)),
          const SizedBox(height: 14),
          _buildTimeCategorySection('evening', 'Abends', '🌇', const Color(0xFF6366F1)),
          const SizedBox(height: 14),
          _buildTimeCategorySection('night', 'Zur Nacht', '🌙', const Color(0xFF8B5CF6)),
          const SizedBox(height: 14),
          _buildTimeCategorySection('as_needed', 'Bei Bedarf', '💊', const Color(0xFFEC4899)),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Widget _buildTimeCategorySection(String category, String title, String emoji, Color accentColor) {
    final list = _medications.where((m) => m.timeCategory == category).toList();
    if (list.isEmpty) return const SizedBox.shrink();

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1A1B26),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF2A2D40)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Text(emoji, style: const TextStyle(fontSize: 18)),
                const SizedBox(width: 8),
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const Spacer(),
                Text(
                  '${list.where((m) => _isMedTaken(m.id)).length}/${list.length}',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: accentColor),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFF2A2D40)),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: list.length,
            separatorBuilder: (context, idx) => const Divider(height: 1, color: Color(0xFF242638), indent: 16, endIndent: 16),
            itemBuilder: (context, idx) {
              final med = list[idx];
              final isTaken = _isMedTaken(med.id);
              final takenTime = _getTakenTime(med.id);

              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                leading: Checkbox(
                  value: isTaken,
                  activeColor: const Color(0xFF10B981),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  onChanged: LocalSyncService.isDesktop ? null : (val) => _toggleTaken(med),
                ),
                title: Text(
                  med.name,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                    decoration: isTaken ? TextDecoration.lineThrough : null,
                    color: isTaken ? Colors.white54 : Colors.white,
                  ),
                ),
                subtitle: Text(
                  [
                    if (med.dosage.isNotEmpty) med.dosage,
                    if (med.intervalHours > 0) 'Alle ${med.intervalHours.toString().replaceAll(".0", "")}h wieder erlaubt',
                    if (med.notes.isNotEmpty) med.notes,
                    if (isTaken && takenTime != null) 'Genommen um $takenTime Uhr',
                  ].join(' • '),
                  style: TextStyle(
                    fontSize: 12,
                    color: isTaken ? const Color(0xFF10B981) : Colors.white54,
                  ),
                ),
                trailing: LocalSyncService.isDesktop
                    ? null
                    : PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert, size: 18, color: Colors.white38),
                        color: const Color(0xFF242638),
                        onSelected: (val) {
                          if (val == 'edit') _openAddEditMedDialog(med);
                          if (val == 'delete') _deleteMed(med);
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: 'edit',
                            child: Row(children: [Icon(Icons.edit, size: 16), SizedBox(width: 8), Text('Bearbeiten')]),
                          ),
                          const PopupMenuItem(
                            value: 'delete',
                            child: Row(children: [Icon(Icons.delete, size: 16, color: Colors.redAccent), SizedBox(width: 8), Text('Entfernen', style: TextStyle(color: Colors.redAccent))]),
                          ),
                        ],
                      ),
              );
            },
          ),
        ],
      ),
    );
  }
}

// Modal zum Hinzufügen / Bearbeiten von Medikamenten
class AddEditMedicationModal extends StatefulWidget {
  final Medication? existingMed;
  const AddEditMedicationModal({super.key, this.existingMed});

  @override
  State<AddEditMedicationModal> createState() => _AddEditMedicationModalState();
}

class _AddEditMedicationModalState extends State<AddEditMedicationModal> {
  final _nameController = TextEditingController();
  final _dosageController = TextEditingController();
  final _notesController = TextEditingController();
  final _intervalController = TextEditingController();
  String _selectedCategory = 'morning';

  @override
  void initState() {
    super.initState();
    if (widget.existingMed != null) {
      _nameController.text = widget.existingMed!.name;
      _dosageController.text = widget.existingMed!.dosage;
      _notesController.text = widget.existingMed!.notes;
      _selectedCategory = widget.existingMed!.timeCategory;
      if (widget.existingMed!.intervalHours > 0) {
        _intervalController.text =
            widget.existingMed!.intervalHours.toString().replaceAll('.0', '');
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _dosageController.dispose();
    _notesController.dispose();
    _intervalController.dispose();
    super.dispose();
  }

  void _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bitte gib einen Medikamentennamen ein.')),
      );
      return;
    }

    final interval = double.tryParse(
            _intervalController.text.trim().replaceAll(',', '.')) ??
        0.0;

    final now = DateTime.now().toIso8601String();
    final med = Medication(
      id: widget.existingMed?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      name: name,
      dosage: _dosageController.text.trim(),
      timeCategory: _selectedCategory,
      notes: _notesController.text.trim(),
      intervalHours: interval,
      created: widget.existingMed?.created ?? now,
      updated: now,
    );

    await DatabaseHelper.instance.insertOrUpdateMedication(med);
    if (mounted) {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        left: 20,
        right: 20,
        top: 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.existingMed == null ? 'Medikament hinzufügen' : 'Medikament bearbeiten',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white70),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameController,
              autofocus: widget.existingMed == null,
              decoration: InputDecoration(
                labelText: 'Name des Medikaments *',
                hintText: 'z.B. Ibuprofen, Paracetamol, Vitamin D3',
                filled: true,
                fillColor: const Color(0xFF14151E),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _dosageController,
              decoration: InputDecoration(
                labelText: 'Dosierung',
                hintText: 'z.B. 400mg, 1 Tablette, 20 Tropfen',
                filled: true,
                fillColor: const Color(0xFF14151E),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _intervalController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Mindestabstand bis zur nächsten Einnahme (Stunden)',
                hintText: 'z.B. 5 (erinnert 5 Std. nach Einnahme via Adlos)',
                helperText: 'Erinnert automatisch via Adlos, sobald die nächste Dosis erlaubt ist',
                helperStyle: const TextStyle(fontSize: 11, color: Color(0xFF00D2FF)),
                prefixIcon: const Icon(Icons.timer_outlined, size: 20, color: Color(0xFF00D2FF)),
                filled: true,
                fillColor: const Color(0xFF14151E),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: const ['morning', 'noon', 'evening', 'night', 'as_needed'].contains(_selectedCategory)
                  ? _selectedCategory
                  : 'morning',
              decoration: InputDecoration(
                labelText: 'Einnahmezeitpunkt',
                filled: true,
                fillColor: const Color(0xFF14151E),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              dropdownColor: const Color(0xFF1A1B26),
              items: const [
                DropdownMenuItem(value: 'morning', child: Text('🌅 Morgens')),
                DropdownMenuItem(value: 'noon', child: Text('☀️ Mittags')),
                DropdownMenuItem(value: 'evening', child: Text('🌇 Abends')),
                DropdownMenuItem(value: 'night', child: Text('🌙 Zur Nacht')),
                DropdownMenuItem(value: 'as_needed', child: Text('💊 Bei Bedarf')),
              ],
              onChanged: (val) {
                if (val != null) setState(() => _selectedCategory = val);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notesController,
              decoration: InputDecoration(
                labelText: 'Hinweise / Notizen',
                hintText: 'z.B. Nüchtern mit einem Glas Wasser einnehmen',
                filled: true,
                fillColor: const Color(0xFF14151E),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _save,
              child: const Text('Speichern', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
}

// =========================================================================
// TAB 3: VERLAUF & HISTORIE
// =========================================================================

class HistoryTab extends StatefulWidget {
  final String currentDateKey;
  const HistoryTab({super.key, required this.currentDateKey});

  @override
  State<HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<HistoryTab> {
  List<FoodEntry> _allEntries = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  /// Öffentliche Methode zum Neuladen bei Synchronisation
  void reload() {
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() => _isLoading = true);
    final list = await DatabaseHelper.instance.getAllFoodEntries();
    if (mounted) {
      setState(() {
        _allEntries = list;
        _isLoading = false;
      });
    }
  }

  Map<String, List<FoodEntry>> get _groupedByDate {
    final Map<String, List<FoodEntry>> map = {};
    for (final entry in _allEntries) {
      map.putIfAbsent(entry.date, () => []).add(entry);
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final grouped = _groupedByDate;

    if (grouped.isEmpty) {
      return const Center(
        child: Text(
          'Noch keine historischen Einträge vorhanden.',
          style: TextStyle(color: Colors.white54),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadHistory,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: grouped.keys.length,
        itemBuilder: (context, idx) {
          final dateKey = grouped.keys.elementAt(idx);
          final entries = grouped[dateKey]!;
          final totalKcal = entries.fold(0.0, (sum, e) => sum + e.calories);
          final totalProt = entries.fold(0.0, (sum, e) => sum + e.protein);

          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        dateKey,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${totalKcal.toStringAsFixed(0)} kcal',
                          style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF00D2FF)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${entries.length} Mahlzeiten erfasst • Protein: ${totalProt.toStringAsFixed(1)}g',
                    style: const TextStyle(fontSize: 13, color: Colors.white54),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}