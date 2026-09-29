import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class AiNutritionAnalysisResult {
  final String title;
  final String portion;
  final double calories;
  final double protein;
  final double carbs;
  final double fat;
  final String mealType;
  final String notes;

  AiNutritionAnalysisResult({
    required this.title,
    this.portion = '',
    this.calories = 0.0,
    this.protein = 0.0,
    this.carbs = 0.0,
    this.fat = 0.0,
    this.mealType = 'lunch',
    this.notes = '',
  });

  factory AiNutritionAnalysisResult.fromMap(Map<String, dynamic> map) {
    return AiNutritionAnalysisResult(
      title: map['title']?.toString() ?? 'Erkanntes Gericht',
      portion: map['portion']?.toString() ?? '',
      calories: (map['calories'] as num?)?.toDouble() ?? 0.0,
      protein: (map['protein'] as num?)?.toDouble() ?? 0.0,
      carbs: (map['carbs'] as num?)?.toDouble() ?? 0.0,
      fat: (map['fat'] as num?)?.toDouble() ?? 0.0,
      mealType: map['meal_type']?.toString() ?? 'lunch',
      notes: map['notes']?.toString() ?? '',
    );
  }
}

class AiNutritionService {
  static const String _prompt = '''
Analysiere dieses Foto einer Mahlzeit oder eines Lebensmittels sehr genau.
Schätze die Nährwerte und Mengenangaben so realistisch wie möglich.

Antworte AUSSCHLIESSLICH im folgenden JSON-Format ohne zusätzlichen Text, ohne Markdown-Formatierung und ohne Backticks:
{
  "title": "Prägnanter Name des Gerichts oder Lebensmittels auf Deutsch",
  "portion": "Geschätzte Portionsgröße, z.B. 1 Teller (ca. 350g) oder 1 Portion",
  "calories": 450,
  "protein": 25.5,
  "carbs": 50.0,
  "fat": 12.0,
  "meal_type": "breakfast | lunch | dinner | snack",
  "notes": "Kurze Notiz zu den erkannten Zutaten / Komponenten"
}
''';

  static String _createTextPrompt(String text, {String? mealTypeHint}) {
    final typeStr = (mealTypeHint != null && mealTypeHint.isNotEmpty)
        ? ' (Kontext: $mealTypeHint)'
        : '';
    return '''
Analysiere die folgende Beschreibung einer Mahlzeit oder eines Lebensmittels sehr genau$typeStr.
Schätze die Nährwerte und Mengenangaben so realistisch wie möglich basierend auf der angegebenen Menge und Zubereitung.
Falls Mengenangaben wie "drei Scheiben", "3 Brote", "2 Tassen", "ein Teller" etc. genannt sind, berechne die Nährwerte für die gesamte angegebene Menge!

Beschreibung: "$text"

Antworte AUSSCHLIESSLICH im folgenden JSON-Format ohne zusätzlichen Text, ohne Markdown-Formatierung und ohne Backticks:
{
  "title": "Prägnanter Name des Gerichts oder Lebensmittels auf Deutsch (z.B. Leberwurstbrot)",
  "portion": "Geschätzte Portionsgröße, z.B. 3 Brote (ca. 210g)",
  "calories": 450,
  "protein": 18.0,
  "carbs": 50.0,
  "fat": 15.0,
  "meal_type": "breakfast | lunch | dinner | snack",
  "notes": "Kurze Notiz zur Zusammensetzung und Berechnungsgrundlage"
}
''';
  }

  /// Führt die Analyse eines Fotos wahlweise mit Gemini oder Mistral durch
  static Future<AiNutritionAnalysisResult> analyzeFoodImage(Uint8List imageBytes) async {
    final prefs = await SharedPreferences.getInstance();
    final provider = prefs.getString('ai_provider') ?? 'gemini';

    if (provider == 'mistral') {
      return _analyzeWithMistral(imageBytes, prefs);
    } else {
      return _analyzeWithGemini(imageBytes, prefs);
    }
  }

  /// Führt die Nährwert-Schätzung anhand einer Textbeschreibung durch (Gemini oder Mistral)
  static Future<AiNutritionAnalysisResult> analyzeFoodText(
    String text, {
    String? mealTypeHint,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final provider = prefs.getString('ai_provider') ?? 'gemini';

    if (provider == 'mistral') {
      return _analyzeTextWithMistral(text, prefs, mealTypeHint: mealTypeHint);
    } else {
      return _analyzeTextWithGemini(text, prefs, mealTypeHint: mealTypeHint);
    }
  }

  /// Textanalyse via Google Gemini API
  static Future<AiNutritionAnalysisResult> _analyzeTextWithGemini(
    String text,
    SharedPreferences prefs, {
    String? mealTypeHint,
  }) async {
    final apiKey = prefs.getString('gemini_api_key') ?? '';
    if (apiKey.isEmpty) {
      throw Exception('Kein Gemini API-Key hinterlegt. Bitte trage ihn in den Einstellungen ein.');
    }

    final model = prefs.getString('gemini_model') ?? 'gemini-2.0-flash';
    final url = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$apiKey',
    );

    final prompt = _createTextPrompt(text, mealTypeHint: mealTypeHint);
    final requestBody = {
      "contents": [
        {
          "parts": [
            {"text": prompt}
          ]
        }
      ],
      "generationConfig": {
        "temperature": 0.2,
        "response_mime_type": "application/json",
      }
    };

    final response = await http.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(requestBody),
    );

    if (response.statusCode != 200) {
      debugPrint("Gemini API Error: ${response.statusCode} - ${response.body}");
      throw Exception('Gemini API Fehler (${response.statusCode}): ${response.body}');
    }

    final decoded = jsonDecode(response.body);
    final candidates = decoded['candidates'] as List?;
    if (candidates == null || candidates.isEmpty) {
      throw Exception('Keine Antwort von Gemini erhalten.');
    }

    final content = candidates[0]['content'];
    final parts = content['parts'] as List?;
    if (parts == null || parts.isEmpty) {
      throw Exception('Leere Antwort von Gemini.');
    }

    final responseText = parts[0]['text']?.toString() ?? '';
    return _parseJsonResponse(responseText);
  }

  /// Textanalyse via Mistral API
  static Future<AiNutritionAnalysisResult> _analyzeTextWithMistral(
    String text,
    SharedPreferences prefs, {
    String? mealTypeHint,
  }) async {
    final apiKey = prefs.getString('mistral_api_key') ?? '';
    if (apiKey.isEmpty) {
      throw Exception('Kein Mistral API-Key hinterlegt. Bitte trage ihn in den Einstellungen ein.');
    }

    final configuredModel = prefs.getString('mistral_model') ?? 'pixtral-12b-2409';
    final url = Uri.parse('https://api.mistral.ai/v1/chat/completions');

    final prompt = _createTextPrompt(text, mealTypeHint: mealTypeHint);
    final requestBody = {
      "model": configuredModel,
      "messages": [
        {
          "role": "user",
          "content": prompt,
        }
      ],
      "temperature": 0.2,
      "response_format": {"type": "json_object"}
    };

    final response = await http.post(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $apiKey',
      },
      body: jsonEncode(requestBody),
    );

    if (response.statusCode != 200) {
      debugPrint("Mistral API Error: ${response.statusCode} - ${response.body}");
      throw Exception('Mistral API Fehler (${response.statusCode}): ${response.body}');
    }

    final decoded = jsonDecode(response.body);
    final choices = decoded['choices'] as List?;
    if (choices == null || choices.isEmpty) {
      throw Exception('Keine Antwort von Mistral erhalten.');
    }

    final message = choices[0]['message'];
    final content = message['content']?.toString() ?? '';
    return _parseJsonResponse(content);
  }

  /// Analyse via Google Gemini API (gemini-2.0-flash / gemini-1.5-flash)
  static Future<AiNutritionAnalysisResult> _analyzeWithGemini(
    Uint8List imageBytes,
    SharedPreferences prefs,
  ) async {
    final apiKey = prefs.getString('gemini_api_key') ?? '';
    if (apiKey.isEmpty) {
      throw Exception('Kein Gemini API-Key hinterlegt. Bitte trage ihn in den Einstellungen ein.');
    }

    final model = prefs.getString('gemini_model') ?? 'gemini-2.0-flash';
    final url = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$apiKey',
    );

    final base64Image = base64Encode(imageBytes);

    final requestBody = {
      "contents": [
        {
          "parts": [
            {"text": _prompt},
            {
              "inline_data": {
                "mime_type": "image/jpeg",
                "data": base64Image,
              }
            }
          ]
        }
      ],
      "generationConfig": {
        "temperature": 0.2,
        "response_mime_type": "application/json",
      }
    };

    final response = await http.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(requestBody),
    );

    if (response.statusCode != 200) {
      debugPrint("Gemini API Error: ${response.statusCode} - ${response.body}");
      throw Exception('Gemini API Fehler (${response.statusCode}): ${response.body}');
    }

    final decoded = jsonDecode(response.body);
    final candidates = decoded['candidates'] as List?;
    if (candidates == null || candidates.isEmpty) {
      throw Exception('Keine Antwort von Gemini erhalten.');
    }

    final content = candidates[0]['content'];
    final parts = content['parts'] as List?;
    if (parts == null || parts.isEmpty) {
      throw Exception('Leere Antwort von Gemini.');
    }

    final text = parts[0]['text']?.toString() ?? '';
    return _parseJsonResponse(text);
  }

  /// Analyse via Mistral Pixtral API (pixtral-12b-2409)
  static Future<AiNutritionAnalysisResult> _analyzeWithMistral(
    Uint8List imageBytes,
    SharedPreferences prefs,
  ) async {
    final apiKey = prefs.getString('mistral_api_key') ?? '';
    if (apiKey.isEmpty) {
      throw Exception('Kein Mistral API-Key hinterlegt. Bitte trage ihn in den Einstellungen ein.');
    }

    final model = prefs.getString('mistral_model') ?? 'pixtral-12b-2409';
    final url = Uri.parse('https://api.mistral.ai/v1/chat/completions');

    final base64Image = base64Encode(imageBytes);
    final dataUri = 'data:image/jpeg;base64,$base64Image';

    final requestBody = {
      "model": model,
      "messages": [
        {
          "role": "user",
          "content": [
            {"type": "text", "text": _prompt},
            {
              "type": "image_url",
              "image_url": {"url": dataUri}
            }
          ]
        }
      ],
      "temperature": 0.2,
      "response_format": {"type": "json_object"}
    };

    final response = await http.post(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $apiKey',
      },
      body: jsonEncode(requestBody),
    );

    if (response.statusCode != 200) {
      debugPrint("Mistral API Error: ${response.statusCode} - ${response.body}");
      throw Exception('Mistral API Fehler (${response.statusCode}): ${response.body}');
    }

    final decoded = jsonDecode(response.body);
    final choices = decoded['choices'] as List?;
    if (choices == null || choices.isEmpty) {
      throw Exception('Keine Antwort von Mistral erhalten.');
    }

    final message = choices[0]['message'];
    final content = message['content']?.toString() ?? '';
    return _parseJsonResponse(content);
  }

  static AiNutritionAnalysisResult _parseJsonResponse(String raw) {
    String cleaned = raw.trim();
    if (cleaned.startsWith('```json')) {
      cleaned = cleaned.substring(7);
    }
    if (cleaned.startsWith('```')) {
      cleaned = cleaned.substring(3);
    }
    if (cleaned.endsWith('```')) {
      cleaned = cleaned.substring(0, cleaned.length - 3);
    }
    cleaned = cleaned.trim();

    try {
      final map = jsonDecode(cleaned);
      if (map is Map<String, dynamic>) {
        return AiNutritionAnalysisResult.fromMap(map);
      }
    } catch (e) {
      debugPrint("JSON Parse Error: $e in raw string: $raw");
    }

    return AiNutritionAnalysisResult(
      title: 'Erkanntes Gericht',
      notes: raw,
    );
  }
}
