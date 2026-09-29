import 'package:flutter/material.dart';
import '../models/meal_plan.dart';
import '../services/meal_ai_service.dart';

class MealPlannerTab extends StatefulWidget {
  const MealPlannerTab({super.key});

  @override
  State<MealPlannerTab> createState() => MealPlannerTabState();
}

class MealPlannerTabState extends State<MealPlannerTab> {
  NutritionProfile _profile = const NutritionProfile();
  MealPlan? _activePlan;
  bool _isLoading = false;
  bool _isGenerating = false;

  // Ansichtsmodus: 0 = Woche, 1 = Tag
  int _viewMode = 0;
  int _selectedDayIndex = 0;

  final TextEditingController _weightController = TextEditingController();
  final TextEditingController _customCaloriesController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _weightController.dispose();
    _customCaloriesController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    setState(() => _isLoading = true);
    final profile = await MealAiService.loadProfile();
    var plan = await MealAiService.loadActivePlan();

    plan ??= await MealAiService.generateMealPlan(
      profile: profile,
      userPrompt: 'Initialer Standard-Wochenplan, einfache Rezepte, 2x Whey',
    );

    if (mounted) {
      setState(() {
        _profile = profile;
        _activePlan = plan;
        _weightController.text = profile.weightKg.toStringAsFixed(0);
        if (profile.customDailyCalories != null) {
          _customCaloriesController.text = profile.customDailyCalories.toString();
        }
        _isLoading = false;
      });
    }
  }

  Future<void> _updateProfile(NutritionProfile newProfile) async {
    setState(() => _profile = newProfile);
    await MealAiService.saveProfile(newProfile);
  }

  /// Öffentliche Methode zum Neuladen der Plandaten bei Synchronisation
  void reload() {
    _loadInitialData();
  }

  /// Öffentliche Methode, um von der AppBar aus aufgerufen werden zu können
  void showAiPromptDialog() {
    final promptController = TextEditingController(
      text: 'erstelle mir einen wochenplan mit folgenden zutaten und ich kann noch was kaufen. aber alles soll sehr einfach zum kochen sein und ich trinke morgens und abends einen becher whey mit 25g protein',
    );
    final ingredientsController = TextEditingController();
    bool isSingleDay = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1B26),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (modalCtx, setModalState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.auto_awesome, color: Color(0xFF00D2FF), size: 24),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('KI Essensplaner', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                          Text('Personalisierten Plan mit deiner eingestellten KI erstellen', style: TextStyle(fontSize: 12, color: Colors.white60)),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white54),
                      onPressed: () => Navigator.pop(modalCtx),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const Text('Umfang des Plans:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white70)),
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment<bool>(value: false, label: Text('Wochenplan (7 Tage)'), icon: Icon(Icons.calendar_view_week)),
                    ButtonSegment<bool>(value: true, label: Text('Tagesplan (1 Tag)'), icon: Icon(Icons.today)),
                  ],
                  selected: {isSingleDay},
                  onSelectionChanged: (set) {
                    setModalState(() => isSingleDay = set.first);
                  },
                ),
                const SizedBox(height: 16),
                const Text('Deine Anweisung an die KI:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white70)),
                const SizedBox(height: 8),
                TextField(
                  controller: promptController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    hintText: 'z.B. Erstelle mir einen Wochenplan mit folgenden Zutaten xyz und ich kann noch was kaufen...',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('Vorhandene Zutaten (optional):', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white70)),
                const SizedBox(height: 8),
                TextField(
                  controller: ingredientsController,
                  decoration: const InputDecoration(
                    hintText: 'z.B. Hähnchenbrust, Reis, Eier, Haferflocken, Magerquark',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.kitchen_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.flash_on, size: 16, color: Color(0xFF00D2FF)),
                      label: const Text('Sehr einfach & schnell', style: TextStyle(fontSize: 12)),
                      onPressed: () {
                        promptController.text = 'Gerichte müssen extrem einfach und in maximal 15 Minuten kochbar sein. 2x 25g Whey am Tag.';
                      },
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.fitness_center, size: 16, color: Color(0xFF10B981)),
                      label: const Text('High Protein Muskelaufbau', style: TextStyle(fontSize: 12)),
                      onPressed: () {
                        promptController.text = 'Hoher Proteinanteil für optimalen Muskelaufbau, mindestens 160g Protein, 2x Whey Shakes.';
                      },
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.trending_down, size: 16, color: Color(0xFFF59E0B)),
                      label: const Text('Abnehmen & Sättigung', style: TextStyle(fontSize: 12)),
                      onPressed: () {
                        promptController.text = 'Fettabbau mit moderatem Defizit, viel Volumen und Ballaststoffen, einfacher Kochaufwand.';
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('Plan jetzt generieren', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF6366F1),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: () async {
                      final prompt = promptController.text.trim();
                      final ingredients = ingredientsController.text.trim();
                      Navigator.pop(modalCtx);
                      _triggerPlanGeneration(userPrompt: prompt, extraIngredients: ingredients, isSingleDay: isSingleDay);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _triggerPlanGeneration({
    String? userPrompt,
    String? extraIngredients,
    bool isSingleDay = false,
  }) async {
    setState(() => _isGenerating = true);
    try {
      final newPlan = await MealAiService.generateMealPlan(
        profile: _profile,
        userPrompt: userPrompt,
        extraIngredients: extraIngredients,
        isSingleDay: isSingleDay,
      );
      if (mounted) {
        setState(() {
          _activePlan = newPlan;
          _selectedDayIndex = 0;
          if (isSingleDay) {
            _viewMode = 1;
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF10B981),
            content: Text('✅ ${newPlan.title} erfolgreich erstellt!'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: Colors.redAccent, content: Text('Fehler bei der Generierung: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  void _showMealDetailSheet(MealItem meal) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1B26),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.75,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, scrollController) => Padding(
          padding: const EdgeInsets.all(20.0),
          child: ListView(
            controller: scrollController,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(_getMealIcon(meal.type), color: const Color(0xFF00D2FF), size: 28),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(meal.typeLabel.toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF00D2FF), letterSpacing: 1.1)),
                        const SizedBox(height: 2),
                        Text(meal.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                      ],
                    ),
                  ),
                ],
              ),
              if (meal.description.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(meal.description, style: const TextStyle(fontSize: 14, color: Colors.white70, height: 1.4)),
              ],
              const SizedBox(height: 18),
              // Makro Übersicht
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF12131A),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF2A2D40)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildMacroBadge('Kalorien', '${meal.calories}', 'kcal', const Color(0xFF00D2FF)),
                    _buildMacroBadge('Protein', '${meal.proteinGrams}', 'g', const Color(0xFF10B981)),
                    _buildMacroBadge('Kohlenhydrate', '${meal.carbsGrams}', 'g', const Color(0xFFF59E0B)),
                    _buildMacroBadge('Fett', '${meal.fatGrams}', 'g', Colors.orangeAccent),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _buildTagBadge(Icons.timer_outlined, '${meal.preparationTimeMinutes} Min.'),
                  const SizedBox(width: 8),
                  _buildTagBadge(Icons.speed, meal.difficulty),
                ],
              ),
              const SizedBox(height: 20),
              const Divider(color: Colors.white12),
              const SizedBox(height: 12),
              // Zutaten
              const Text('Zutaten', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.white)),
              const SizedBox(height: 8),
              if (meal.ingredients.isEmpty)
                const Text('Keine spezifischen Zutaten angegeben.', style: TextStyle(color: Colors.white54))
              else
                ...meal.ingredients.map((ing) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4.0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 6.0, right: 10.0),
                        child: Icon(Icons.check_circle_outline, size: 16, color: Color(0xFF00D2FF)),
                      ),
                      Expanded(
                        child: Text(ing, style: const TextStyle(fontSize: 14, color: Colors.white, height: 1.3)),
                      ),
                    ],
                  ),
                )),
              const SizedBox(height: 20),
              const Divider(color: Colors.white12),
              const SizedBox(height: 12),
              // Zubereitung
              const Text('Zubereitung', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.white)),
              const SizedBox(height: 8),
              if (meal.preparationSteps.isEmpty)
                const Text('Zubereitung: Zutaten nach Geschmack kombinieren und warm servieren.', style: TextStyle(color: Colors.white54))
              else
                ...meal.preparationSteps.asMap().entries.map((entry) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6.0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        margin: const EdgeInsets.only(right: 10, top: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text('${entry.key + 1}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF00D2FF))),
                        ),
                      ),
                      Expanded(
                        child: Text(entry.value, style: const TextStyle(fontSize: 14, color: Colors.white, height: 1.4)),
                      ),
                    ],
                  ),
                )),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Schließen'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _getMealIcon(MealType type) {
    switch (type) {
      case MealType.breakfast:
        return Icons.free_breakfast_outlined;
      case MealType.lunch:
        return Icons.lunch_dining_outlined;
      case MealType.dinner:
        return Icons.dinner_dining_outlined;
      case MealType.snack:
        return Icons.fitness_center;
    }
  }

  Widget _buildMacroBadge(String label, String value, String unit, Color color) {
    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(width: 2),
            Text(unit, style: const TextStyle(fontSize: 11, color: Colors.white60)),
          ],
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.white54)),
      ],
    );
  }

  Widget _buildTagBadge(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white10,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white70),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(fontSize: 12, color: Colors.white70)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Profil- & Makroberechnungskarte
          _buildProfileSection(),

          if (_isGenerating)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
              child: LinearProgressIndicator(color: Color(0xFF00D2FF), backgroundColor: Color(0xFF1A1B26)),
            ),

          const SizedBox(height: 12),

          // 2. Ansicht-Umschalter (Woche vs. Tag)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment<int>(value: 0, label: Text('Woche'), icon: Icon(Icons.calendar_view_week)),
                  ButtonSegment<int>(value: 1, label: Text('Tag'), icon: Icon(Icons.view_day)),
                ],
                selected: {_viewMode},
                onSelectionChanged: (set) {
                  setState(() => _viewMode = set.first);
                },
              ),
            ),
          ),

          const SizedBox(height: 14),

          // 3. Inhalt: Woche oder Tag
          if (_activePlan == null || _activePlan!.days.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32.0),
              child: Center(
                child: Column(
                  children: [
                    const Icon(Icons.restaurant, size: 48, color: Colors.white30),
                    const SizedBox(height: 12),
                    const Text('Noch kein Essensplan vorhanden.', style: TextStyle(color: Colors.white70, fontSize: 16)),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('Plan mit KI erstellen'),
                      onPressed: showAiPromptDialog,
                    ),
                  ],
                ),
              ),
            )
          else if (_viewMode == 0)
            _buildWeekView()
          else
            _buildDayView(),

          const SizedBox(height: 32),
        ],
      ),
    );
  }

  /// Profil- und Makrokarte oben auf der Seite
  Widget _buildProfileSection() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1B26),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF2A2D40)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.monitor_weight_outlined, size: 20, color: Color(0xFF00D2FF)),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Körper & Ernährung',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.fitness_center, size: 13, color: Color(0xFF10B981)),
                    const SizedBox(width: 4),
                    Text(
                      '${_profile.targetCalories} kcal • ${_profile.targetProteinGrams}g Protein',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF10B981)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Eingaben: Gewicht, Ziel, Muskelaufbau
          Row(
            children: [
              // Gewicht Eingabe
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _weightController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Gewicht (kg)',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    isDense: true,
                  ),
                  onChanged: (val) {
                    final w = double.tryParse(val.replaceAll(',', '.'));
                    if (w != null && w > 20 && w < 300) {
                      _updateProfile(_profile.copyWith(weightKg: w));
                    }
                  },
                ),
              ),
              const SizedBox(width: 10),
              // Ziel (Halten / Abnehmen)
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<NutritionGoal>(
                  initialValue: _profile.goal,
                  decoration: const InputDecoration(
                    labelText: 'Ziel',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(value: NutritionGoal.maintainWeight, child: Text('Halten', style: TextStyle(fontSize: 13))),
                    DropdownMenuItem(value: NutritionGoal.loseWeight, child: Text('Abnehmen', style: TextStyle(fontSize: 13))),
                  ],
                  onChanged: (newGoal) {
                    if (newGoal != null) {
                      _updateProfile(_profile.copyWith(goal: newGoal));
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              // Muskelaufbau Switch
              Expanded(
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF12131A),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF2A2D40), width: 0.8),
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Muskelaufbau',
                          style: TextStyle(fontSize: 12, color: Colors.white70),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Transform.scale(
                        scale: 0.75,
                        child: Switch(
                          value: _profile.muscleBuilding,
                          activeThumbColor: const Color(0xFF00D2FF),
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          onChanged: (val) {
                            _updateProfile(_profile.copyWith(muscleBuilding: val));
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              // Wunschkalorien optional
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: TextField(
                    controller: _customCaloriesController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Wunsch-kcal',
                      hintText: '${_profile.calculatedCalories}',
                      border: const OutlineInputBorder(),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      isDense: true,
                      suffixIcon: _profile.customDailyCalories != null
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 16),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: () {
                                _customCaloriesController.clear();
                                _updateProfile(_profile.copyWith(clearCustomCalories: true));
                              },
                            )
                          : null,
                    ),
                    onChanged: (val) {
                      final c = int.tryParse(val);
                      if (c != null && c >= 1000 && c <= 6000) {
                        _updateProfile(_profile.copyWith(customDailyCalories: c));
                      } else if (val.isEmpty) {
                        _updateProfile(_profile.copyWith(clearCustomCalories: true));
                      }
                    },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Whey Hinweis-Zeile
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF6366F1).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Row(
              children: [
                Icon(Icons.check_circle, size: 16, color: Color(0xFF00D2FF)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Fester Bestandteil: 2x Becher Whey am Tag (Morgens 25g + Abends 25g Protein)',
                    style: TextStyle(fontSize: 11, color: Colors.white70),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Wochenansicht: Grobe Übersicht über alle 7 Tage
  Widget _buildWeekView() {
    final days = _activePlan!.days;
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      itemCount: days.length,
      itemBuilder: (ctx, index) {
        final day = days[index];
        final isSelected = index == _selectedDayIndex;

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          color: const Color(0xFF1A1B26),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isSelected ? const Color(0xFF00D2FF) : const Color(0xFF2A2D40),
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              setState(() {
                _selectedDayIndex = index;
                _viewMode = 1; // Zum Tag wechseln
              });
            },
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          day.dayName,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${day.totalCalories} kcal',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF00D2FF)),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${day.totalProtein}g Protein',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF10B981)),
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.chevron_right, size: 20, color: Colors.white38),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildWeekMealRow(Icons.free_breakfast_outlined, 'Frühstück', day.breakfast.title),
                  const SizedBox(height: 6),
                  _buildWeekMealRow(Icons.lunch_dining_outlined, 'Mittag', day.lunch.title),
                  const SizedBox(height: 6),
                  _buildWeekMealRow(Icons.dinner_dining_outlined, 'Abend', day.dinner.title),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.fitness_center, size: 14, color: Color(0xFF10B981)),
                      const SizedBox(width: 8),
                      Text(
                        'Whey: 2x 25g (${day.morningWheyGrams + day.eveningWheyGrams}g Protein)',
                        style: const TextStyle(fontSize: 12, color: Colors.white54),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildWeekMealRow(IconData icon, String label, String title) {
    return Row(
      children: [
        Icon(icon, size: 14, color: const Color(0xFF00D2FF)),
        const SizedBox(width: 8),
        Text('$label: ', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white70)),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, color: Colors.white),
          ),
        ),
      ],
    );
  }

  /// Tagesansicht: 3 Hauptmahlzeiten + Whey Shakes mit Details
  Widget _buildDayView() {
    final days = _activePlan!.days;
    if (_selectedDayIndex >= days.length) _selectedDayIndex = 0;
    final currentDay = days[_selectedDayIndex];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Wochentag-Auswahlleiste (Horizontal scrollbar)
          SizedBox(
            height: 42,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: days.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (ctx, index) {
                final isSelected = index == _selectedDayIndex;
                final d = days[index];
                return ChoiceChip(
                  label: Text(d.dayName, style: TextStyle(fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
                  selected: isSelected,
                  selectedColor: const Color(0xFF6366F1),
                  backgroundColor: const Color(0xFF1A1B26),
                  onSelected: (val) {
                    if (val) setState(() => _selectedDayIndex = index);
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 16),

          // Tages-Zusammenfassung Banner
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1B26),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF2A2D40)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(currentDay.dayName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                      const Text('3 Mahlzeiten + 2 Whey Shakes', style: TextStyle(fontSize: 12, color: Colors.white60)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildDaySummaryPill('${currentDay.totalCalories}', 'kcal', const Color(0xFF00D2FF)),
                    const SizedBox(width: 8),
                    _buildDaySummaryPill('${currentDay.totalProtein}g', 'Protein', const Color(0xFF10B981)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 1. Whey Morgens
          _buildWheyCard(
            title: 'Morgens: Whey Protein Shake',
            grams: currentDay.morningWheyGrams,
            timing: 'Direkt nach dem Aufstehen / vor dem Frühstück',
          ),
          const SizedBox(height: 12),

          // 2. Frühstück
          _buildMealCard(currentDay.breakfast),
          const SizedBox(height: 12),

          // 3. Mittagessen
          _buildMealCard(currentDay.lunch),
          const SizedBox(height: 12),

          // 4. Abendessen
          _buildMealCard(currentDay.dinner),
          const SizedBox(height: 12),

          // 5. Whey Abends
          _buildWheyCard(
            title: 'Abends: Whey Protein Shake',
            grams: currentDay.eveningWheyGrams,
            timing: '1-2 Stunden vor dem Schlafen oder nach dem Training',
          ),
        ],
      ),
    );
  }

  Widget _buildDaySummaryPill(String val, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Text(val, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: color)),
          Text(label, style: const TextStyle(fontSize: 10, color: Colors.white70)),
        ],
      ),
    );
  }

  Widget _buildWheyCard({required String title, required int grams, required String timing}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1B26),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.fitness_center, color: Color(0xFF10B981), size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)),
                const SizedBox(height: 2),
                Text(timing, style: const TextStyle(fontSize: 11, color: Colors.white60)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$grams g Protein',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF10B981)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMealCard(MealItem meal) {
    return Card(
      color: const Color(0xFF1A1B26),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 0,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _showMealDetailSheet(meal),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(_getMealIcon(meal.type), color: const Color(0xFF00D2FF), size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          meal.typeLabel.toUpperCase(),
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF00D2FF), letterSpacing: 0.8),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          meal.title,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.white38),
                ],
              ),
              if (meal.description.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  meal.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ],
              const SizedBox(height: 12),
              // Makros & Kochzeit
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildMiniBadge('${meal.calories} kcal', const Color(0xFF00D2FF)),
                      const SizedBox(width: 6),
                      _buildMiniBadge('${meal.proteinGrams}g Prot.', const Color(0xFF10B981)),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.timer_outlined, size: 13, color: Colors.white54),
                      const SizedBox(width: 4),
                      Text('${meal.preparationTimeMinutes} Min.', style: const TextStyle(fontSize: 12, color: Colors.white54)),
                      const SizedBox(width: 8),
                      Text(
                        'Rezept anzeigen',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF00D2FF).withValues(alpha: 0.9)),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMiniBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color)),
    );
  }
}
