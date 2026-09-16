import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/meal_plan.dart';

class MealAiService {
  static const String _keyActivePlan = 'active_meal_plan';
  static const String _keyProfile = 'nutrition_profile';

  /// Lädt das gespeicherte Ernährungsprofil
  static Future<NutritionProfile> loadProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyProfile);
    if (raw != null && raw.isNotEmpty) {
      try {
        final map = jsonDecode(raw);
        if (map is Map<String, dynamic>) {
          return NutritionProfile.fromJson(map);
        }
      } catch (e) {
        debugPrint("Fehler beim Laden des Ernährungsprofils: $e");
      }
    }
    return const NutritionProfile();
  }

  /// Speichert das Ernährungsprofil
  static Future<void> saveProfile(NutritionProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyProfile, jsonEncode(profile.toJson()));
  }

  /// Lädt den aktiven Wochen- oder Tagesplan
  static Future<MealPlan?> loadActivePlan() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyActivePlan);
    if (raw != null && raw.isNotEmpty) {
      return MealPlan.decode(raw);
    }
    return null;
  }

  /// Speichert den aktiven Plan
  static Future<void> saveActivePlan(MealPlan plan) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyActivePlan, plan.encode());
  }

  /// Erstellt einen Wochenplan (oder Tagesplan) anhand der Vorgaben mit der in Adlos Health eingestellten KI
  static Future<MealPlan> generateMealPlan({
    required NutritionProfile profile,
    String? userPrompt,
    String? extraIngredients,
    bool isSingleDay = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final provider = prefs.getString('ai_provider') ?? 'gemini';

    MealPlan? remotePlan;
    if (provider == 'mistral') {
      remotePlan = await _callMistral(
        prefs: prefs,
        profile: profile,
        userPrompt: userPrompt,
        extraIngredients: extraIngredients,
        isSingleDay: isSingleDay,
      );
    } else {
      remotePlan = await _callGemini(
        prefs: prefs,
        profile: profile,
        userPrompt: userPrompt,
        extraIngredients: extraIngredients,
        isSingleDay: isSingleDay,
      );
    }

    if (remotePlan != null && remotePlan.days.isNotEmpty) {
      await saveActivePlan(remotePlan);
      return remotePlan;
    }

    // 2. Intelligenter lokaler Plan-Generator als Ausfallsicherung & Sofort-Ergebnis
    final localPlan = _generateSmartLocalPlan(
      profile: profile,
      userPrompt: userPrompt,
      extraIngredients: extraIngredients,
      isSingleDay: isSingleDay,
    );
    await saveActivePlan(localPlan);
    return localPlan;
  }

  /// Ruft Gemini API auf
  static Future<MealPlan?> _callGemini({
    required SharedPreferences prefs,
    required NutritionProfile profile,
    String? userPrompt,
    String? extraIngredients,
    required bool isSingleDay,
  }) async {
    final apiKey = prefs.getString('gemini_api_key') ?? '';
    if (apiKey.isEmpty) return null;

    final model = prefs.getString('gemini_model') ?? 'gemini-2.0-flash';
    final url = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$apiKey',
    );

    final prompt = _buildSystemPrompt(
      profile: profile,
      userPrompt: userPrompt,
      extraIngredients: extraIngredients,
      isSingleDay: isSingleDay,
    );

    try {
      final resp = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          "contents": [
            {
              "parts": [
                {"text": prompt}
              ]
            }
          ]
        }),
      ).timeout(const Duration(seconds: 25));

      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
        final text = decoded['candidates']?[0]?['content']?['parts']?[0]?['text']?.toString() ?? '';
        final parsed = _extractJsonFromText(text);
        if (parsed != null) {
          return MealPlan.fromJson(parsed);
        }
      } else {
        debugPrint("Gemini Meal Plan Error: ${resp.statusCode} - ${resp.body}");
      }
    } catch (e) {
      debugPrint("Gemini Meal Plan Exception: $e");
    }
    return null;
  }

  /// Ruft Mistral API auf
  static Future<MealPlan?> _callMistral({
    required SharedPreferences prefs,
    required NutritionProfile profile,
    String? userPrompt,
    String? extraIngredients,
    required bool isSingleDay,
  }) async {
    final apiKey = prefs.getString('mistral_api_key') ?? '';
    if (apiKey.isEmpty) return null;

    final model = prefs.getString('mistral_model') ?? 'pixtral-12b-2409';
    final url = Uri.parse('https://api.mistral.ai/v1/chat/completions');

    final prompt = _buildSystemPrompt(
      profile: profile,
      userPrompt: userPrompt,
      extraIngredients: extraIngredients,
      isSingleDay: isSingleDay,
    );

    try {
      final resp = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $apiKey',
        },
        body: jsonEncode({
          "model": model,
          "messages": [
            {
              "role": "system",
              "content": "Du bist ein professioneller Ernährungsberater und Koch. Antworte ausschließlich in validem JSON."
            },
            {"role": "user", "content": prompt}
          ],
          "temperature": 0.3,
          "response_format": {"type": "json_object"}
        }),
      ).timeout(const Duration(seconds: 25));

      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
        final content = decoded['choices']?[0]?['message']?['content'] ?? '';
        final parsed = _extractJsonFromText(content);
        if (parsed != null) {
          return MealPlan.fromJson(parsed);
        }
      } else {
        debugPrint("Mistral Meal Plan Error: ${resp.statusCode} - ${resp.body}");
      }
    } catch (e) {
      debugPrint("Mistral Meal Plan Exception: $e");
    }
    return null;
  }

  static String _buildSystemPrompt({
    required NutritionProfile profile,
    String? userPrompt,
    String? extraIngredients,
    required bool isSingleDay,
  }) {
    return '''
Erstelle einen ${isSingleDay ? "Tagesplan" : "vollständigen 7-Tage Wochenplan (Montag bis Sonntag)"} für eine Person mit:
- Körpergewicht: ${profile.weightKg} kg
- Ziel: ${profile.goal == NutritionGoal.loseWeight ? "Abnehmen (Fettabbau)" : "Gewicht halten"}
- Muskelaufbau: ${profile.muscleBuilding ? "Ja (hoher Proteinbedarf)" : "Nein"}
- Gesamtkalorienziel: ca. ${profile.targetCalories} kcal pro Tag
- Gesamtproteinziel: ca. ${profile.targetProteinGrams} g pro Tag
- Fester Bestandteil: Morgens und abends je 1 Becher Whey Protein (${profile.morningWheyProteinGrams}g morgens + ${profile.eveningWheyProteinGrams}g abends = ${profile.totalWheyProteinGrams}g Protein gesamt).
${extraIngredients != null && extraIngredients.isNotEmpty ? "- Verfügbare Zutaten: $extraIngredients" : ""}
${userPrompt != null && userPrompt.isNotEmpty ? "- Nutzerwunsch: $userPrompt" : ""}
Wichtig: Alle Gerichte müssen sehr einfach und schnell zuzubereiten sein!

Antworte ausschließlich im folgenden JSON-Format ohne Markdown-Codeblöcke:
{
  "id": "plan_${DateTime.now().millisecondsSinceEpoch}",
  "title": "Ernährungsplan",
  "created_at": "${DateTime.now().toIso8601String()}",
  "days": [
    {
      "day_name": "Montag",
      "day_code": "mon",
      "morning_whey_grams": 25,
      "evening_whey_grams": 25,
      "breakfast": {
        "id": "b1",
        "type": "breakfast",
        "title": "Gerichtname",
        "description": "Kurzbeschreibung",
        "calories": 500,
        "protein_grams": 35,
        "carbs_grams": 60,
        "fat_grams": 12,
        "preparation_time_minutes": 10,
        "difficulty": "Sehr einfach",
        "ingredients": ["Zutat 1", "Zutat 2"],
        "preparation_steps": ["Schritt 1", "Schritt 2"]
      },
      "lunch": { ... },
      "dinner": { ... }
    }
  ]
}
''';
  }

  static Map<String, dynamic>? _extractJsonFromText(String text) {
    try {
      String clean = text.trim();
      if (clean.startsWith('```json')) {
        clean = clean.substring(7);
      } else if (clean.startsWith('```')) {
        clean = clean.substring(3);
      }
      if (clean.endsWith('```')) {
        clean = clean.substring(0, clean.length - 3);
      }
      clean = clean.trim();
      final start = clean.indexOf('{');
      final end = clean.lastIndexOf('}');
      if (start != -1 && end != -1 && end > start) {
        clean = clean.substring(start, end + 1);
      }
      final parsed = jsonDecode(clean);
      if (parsed is Map<String, dynamic>) return parsed;
    } catch (_) {}
    return null;
  }

  /// Intelligenter lokaler Plan-Generator mit leckeren, einfachen Rezepten
  static MealPlan _generateSmartLocalPlan({
    required NutritionProfile profile,
    String? userPrompt,
    String? extraIngredients,
    bool isSingleDay = false,
  }) {
    final targetKcal = profile.targetCalories;
    final targetProt = profile.targetProteinGrams;
    final wheyProt = profile.totalWheyProteinGrams; // 50g
    final wheyKcal = (wheyProt * 4.2).round(); // ~210 kcal

    // Verbleibende Kalorien und Protein auf 3 Hauptmahlzeiten aufgeteilt:
    final remainingKcal = max(1000, targetKcal - wheyKcal);
    final remainingProt = max(40, targetProt - wheyProt);

    final breakfastKcal = (remainingKcal * 0.28).round();
    final lunchKcal = (remainingKcal * 0.40).round();
    final dinnerKcal = remainingKcal - breakfastKcal - lunchKcal;

    final breakfastProt = (remainingProt * 0.28).round();
    final lunchProt = (remainingProt * 0.42).round();
    final dinnerProt = remainingProt - breakfastProt - lunchProt;

    final daysTemplate = [
      ('Montag', 'mon'),
      ('Dienstag', 'tue'),
      ('Mittwoch', 'wed'),
      ('Donnerstag', 'thu'),
      ('Freitag', 'fri'),
      ('Samstag', 'sat'),
      ('Sonntag', 'sun'),
    ];

    final breakfastOptions = [
      (
        'High-Protein Haferflocken-Bowl mit Beeren & Nüssen',
        'Cremige Haferflocken mit Mandelmilch, Beeren und Chiasamen für langanhaltende Energie.',
        10,
        [
          '80g zarte Haferflocken',
          '200ml ungesüßte Mandelmilch oder fettarme Milch',
          '100g Magerquark oder Skyr',
          '80g Beeren (TK oder frisch)',
          '15g Walnüsse oder Mandeln',
          '1 Prise Zimt',
        ],
        [
          'Haferflocken mit Milch in einem kleinen Topf oder in der Mikrowelle 2-3 Minuten erwärmen.',
          'Magerquark oder Skyr unterrühren, bis eine cremige Konsistenz entsteht.',
          'Mit Beeren, Nüssen und etwas Zimt toppen und sofort genießen.',
        ],
      ),
      (
        'Rührei Deluxe mit Vollkorntoast & Avocado',
        'Schnelles Pfannengericht mit Eiern, frischem Schnittlauch und gesunden Fetten.',
        8,
        [
          '3 frische Eier (Größe M)',
          '50ml Milch oder ein Schuss Mineralwasser',
          '2 Scheiben Vollkornbrot oder Toast',
          '40g Avocado (ca. 1/4 Stück)',
          'Frischer Schnittlauch, Salz & Pfeffer',
          '1 TL Olivenöl',
        ],
        [
          'Eier mit Milch, Salz und Pfeffer mit einer Gabel verquirlen.',
          'Pfanne auf mittlerer Stufe erhitzen, Olivenöl hineingeben und die Eiermasse sanft stocken lassen.',
          'Vollkornbrot toasten, mit Avocado bestreichen und das warme Rührei darauf anrichten.',
        ],
      ),
      (
        'Skyr-Power-Bowl mit Banane & Honig',
        'Proteinbombe ohne Kochen: Isländischer Skyr mit Früchten und Knusper-Topping.',
        5,
        [
          '350g Skyr natur oder Magerquark',
          '1 reife Banane',
          '30g Haferflocken oder zuckerfreies Granola',
          '1 TL Honig oder Ahornsirup',
          '1 EL Chiasamen oder Leinsamen',
        ],
        [
          'Skyr in eine Schüssel geben und mit einem Löffel cremig rühren.',
          'Banane in Scheiben schneiden und auf dem Skyr verteilen.',
          'Mit Haferflocken, Chiasamen und einem Faden Honig garnieren.',
        ],
      ),
    ];

    final lunchOptions = [
      (
        'Hähnchenbrust mit Reis & Brokkoli-Pfanne',
        'Der Fitness-Klassiker: Zartes Hähnchenfilet mit Basmatireis und knackigem Brokkoli.',
        18,
        [
          '200g Hähnchenbrustfilet',
          '80g Basmatireis (Rohgewicht)',
          '200g Brokkoli (frisch oder TK)',
          '1 EL Olivenöl',
          '1 EL Sojasauce',
          'Paprikapulver, Knoblauch, Salz & Pfeffer',
        ],
        [
          'Reis nach Packungsanleitung in kochendem Salzwasser garen.',
          'Hähnchenbrust in mundgerechte Streifen schneiden und mit Paprika, Salz und Pfeffer würzen.',
          'Öl in der Pfanne erhitzen, Hähnchen 6-7 Minuten scharf anbraten.',
          'Brokkoliröschen dazugeben, mit 50ml Wasser ablöschen und 5 Minuten dünsten.',
          'Mit einem Schuss Sojasauce abschmecken und zusammen mit dem Reis servieren.',
        ],
      ),
      (
        'Thunfisch-Pasta mit Tomaten & Basilikum',
        'Blitzgericht in 12 Minuten: Vollkornnudeln in fruchtiger Thunfisch-Tomaten-Sauce.',
        12,
        [
          '100g Vollkorn-Penne oder Spaghetti',
          '1 Dose Thunfisch im eigenen Saft (Abtropfgewicht ca. 140g)',
          '200g stückige Tomaten (Dose)',
          '1 kleine Zwiebel & 1 Knoblauchzehe',
          '1 TL Olivenöl',
          'Italienische Kräuter, Salz & Pfeffer',
        ],
        [
          'Nudeln nach Packungsangabe al dente kochen.',
          'Zwiebel und Knoblauch fein hacken, im Olivenöl kurz glasig anbraten.',
          'Stückige Tomaten und abgetropften Thunfisch einrühren, 5 Minuten leicht köcheln lassen.',
          'Mit Kräutern abschmecken und die abgetropften Nudeln direkt in die Sauce schwenken.',
        ],
      ),
      (
        'Rindfleisch-Wrap mit buntem Gemüse & Quark-Dip',
        'Saftiges Magerhack im Vollkorn-Wrap mit frischem Salat und Kräuterquark.',
        15,
        [
          '180g Rinderhackfleisch (mager, max. 5% Fett)',
          '2 große Vollkorn-Tortilla-Wraps',
          '100g Magerquark gemischt mit etwas Wasser und Kräutern',
          '1 Tomate gewürfelt',
          '1 Handvoll Rucola oder Eisbergsalat',
          'Salz, Pfeffer, Kreuzkümmel',
        ],
        [
          'Hackfleisch kräftig in der Pfanne krümelig anbraten und würzen.',
          'Wraps kurz in der Pfanne oder Mikrowelle erwärmen.',
          'Wraps mit Kräuterquark bestreichen, mit Salat, Tomaten und warmem Hackfleisch belegen.',
          'Fest zusammenrollen und schräg halbieren.',
        ],
      ),
      (
        'Lachsfilet aus dem Ofen mit Ofenkartoffeln & Zucchini',
        'Gesunde Omega-3-Fettsäuren und hochwertiges Eiweiß, ganz einfach auf einem Blech.',
        22,
        [
          '180g Lachsfilet',
          '250g kleine Kartoffeln',
          '150g Zucchini oder grüner Spargel',
          '1 EL Olivenöl',
          'Zitronensaft, Rosmarin, grobes Meersalz',
        ],
        [
          'Backofen auf 200°C Ober-/Unterhitze vorheizen.',
          'Kartoffeln vierteln, mit Olivenöl, Salz und Rosmarin vermengen und 15 Minuten vorbacken.',
          'Lachsfilet und Zucchinischeiben dazugeben, mit Zitrone beträufeln und weitere 12-14 Minuten fertig garen.',
        ],
      ),
    ];

    final dinnerOptions = [
      (
        'Fitness-Omelett mit Feta & Blattspinat',
        'Leichtes, proteinreiches Abendessen, das in 10 Minuten auf dem Tisch steht.',
        10,
        [
          '3 Eier + 2 Eiklar',
          '120g Blattspinat (frisch oder aufgetaut)',
          '50g Feta light oder fettarmer Hirtenkäse',
          '1 TL Rapsöl oder Olivenöl',
          'Muskatnuss, Salz & schwarzer Pfeffer',
        ],
        [
          'Eier und Eiklar verquirlen, mit einer Prise Muskatnuss, Salz und Pfeffer würzen.',
          'Spinat in der geölten Pfanne 2 Minuten zusammenfallen lassen.',
          'Eiermasse darübergießen, Feta darüberbröckeln und bei schwacher Hitze mit Deckel stocken lassen.',
        ],
      ),
      (
        'Kichererbsen-Hähnchen-Salat mediterran',
        'Erfrischend, sättigend und ideal auch zum Vorbereiten.',
        12,
        [
          '150g gebratene Hähnchenbruststreifen',
          '150g Kichererbsen (Dose, abgespült)',
          '1/2 Gurke & 1 Paprika gewürfelt',
          '1 EL Olivenöl + 1 EL Zitronensaft',
          'Frische Petersilie, Salz & Pfeffer',
        ],
        [
          'Kichererbsen abspülen und in eine Schüssel geben.',
          'Gurke, Paprika und warmes oder kaltes Hähnchen untermischen.',
          'Mit Olivenöl, Zitronensaft, gehackter Petersilie, Salz und Pfeffer anmachen.',
        ],
      ),
      (
        'Ofengemüse mit gebackenem Schafskäse & Putenstreifen',
        'Wärmendes Abendgericht mit minimalem Abwasch.',
        20,
        [
          '150g Putenbrust in Streifen',
          '80g Feta / Schafskäse light',
          '1 rote Paprika, 1 Zucchini, Cherrytomaten',
          '1 EL Olivenöl',
          'Oregano, Knoblauch, Salz & Pfeffer',
        ],
        [
          'Gemüse und Putenbrust in mundgerechte Stücke schneiden, auf einem Backblech verteilen.',
          'Feta in die Mitte setzen, alles mit Olivenöl und Oregano beträufeln.',
          'Bei 200°C für 18-20 Minuten im Ofen rösten.',
        ],
      ),
      (
        'Cremige Linsensuppe mit Wiener Würstchen (Geflügel)',
        'Sättigendes Wohlfühlessen mit vielen Ballaststoffen und Proteinen.',
        15,
        [
          '1 Dose braune Linsen oder Tellerlinsen (ca. 240g Abtropfgewicht)',
          '200ml Gemüsebrühe',
          '1 Karotte gewürfelt',
          '2 Geflügel-Wiener (ca. 100g)',
          '1 Spritzer Essig, Salz & Pfeffer',
        ],
        [
          'Karottenwürfel in etwas Wasser 5 Minuten andünsten.',
          'Linsen und Gemüsebrühe dazugeben und kurz aufkochen lassen.',
          'Würstchen in Scheiben schneiden, 3 Minuten in der Suppe ziehen lassen und mit Essig abschmecken.',
        ],
      ),
    ];

    final daysToGenerate = isSingleDay ? [daysTemplate.first] : daysTemplate;
    final generatedDays = <DailyPlan>[];

    for (int i = 0; i < daysToGenerate.length; i++) {
      final (dayName, dayCode) = daysToGenerate[i];

      final b = breakfastOptions[i % breakfastOptions.length];
      final l = lunchOptions[i % lunchOptions.length];
      final d = dinnerOptions[i % dinnerOptions.length];

      final breakfast = MealItem(
        id: 'b_${dayCode}_$i',
        type: MealType.breakfast,
        title: b.$1,
        description: b.$2,
        calories: breakfastKcal,
        proteinGrams: breakfastProt,
        carbsGrams: (breakfastKcal * 0.45 / 4).round(),
        fatGrams: (breakfastKcal * 0.25 / 9).round(),
        preparationTimeMinutes: b.$3,
        difficulty: 'Sehr einfach',
        ingredients: b.$4,
        preparationSteps: b.$5,
      );

      final lunch = MealItem(
        id: 'l_${dayCode}_$i',
        type: MealType.lunch,
        title: l.$1,
        description: l.$2,
        calories: lunchKcal,
        proteinGrams: lunchProt,
        carbsGrams: (lunchKcal * 0.40 / 4).round(),
        fatGrams: (lunchKcal * 0.25 / 9).round(),
        preparationTimeMinutes: l.$3,
        difficulty: 'Einfach',
        ingredients: l.$4,
        preparationSteps: l.$5,
      );

      final dinner = MealItem(
        id: 'd_${dayCode}_$i',
        type: MealType.dinner,
        title: d.$1,
        description: d.$2,
        calories: dinnerKcal,
        proteinGrams: dinnerProt,
        carbsGrams: (dinnerKcal * 0.30 / 4).round(),
        fatGrams: (dinnerKcal * 0.30 / 9).round(),
        preparationTimeMinutes: d.$3,
        difficulty: 'Sehr einfach',
        ingredients: d.$4,
        preparationSteps: d.$5,
      );

      generatedDays.add(DailyPlan(
        dayName: dayName,
        dayCode: dayCode,
        breakfast: breakfast,
        lunch: lunch,
        dinner: dinner,
        morningWheyGrams: profile.morningWheyProteinGrams,
        eveningWheyGrams: profile.eveningWheyProteinGrams,
      ));
    }

    return MealPlan(
      id: 'plan_${DateTime.now().millisecondsSinceEpoch}',
      title: isSingleDay ? 'Tagesplan' : 'Wochenplan Ernährung',
      createdAt: DateTime.now(),
      days: generatedDays,
      userPrompt: userPrompt,
    );
  }
}
