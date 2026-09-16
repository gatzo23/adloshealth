import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class FoodDatabaseItem {
  final String name;
  final String brand;
  final double caloriesPer100g;
  final double proteinPer100g;
  final double carbsPer100g;
  final double fatPer100g;
  final String servingSize;
  final String barcode;

  const FoodDatabaseItem({
    required this.name,
    this.brand = '',
    this.caloriesPer100g = 0.0,
    this.proteinPer100g = 0.0,
    this.carbsPer100g = 0.0,
    this.fatPer100g = 0.0,
    this.servingSize = '100g',
    this.barcode = '',
  });

  String get displayName {
    if (brand.isNotEmpty) {
      return '$name ($brand)';
    }
    return name;
  }
}

class FoodDatabaseService {
  static const String _userAgent = 'AdlosHealth-Flutter/1.0 (Android; Linux; contact@adlos.de) Mozilla/5.0';

  // Integrierte, hochpräzise Datenbank für gängige Mahlzeiten und Lebensmittel (Offline & Schnellsuche)
  static final List<FoodDatabaseItem> _curatedCommonFoods = [
    // --- Pasta & Italienische Gerichte ---
    const FoodDatabaseItem(
      name: 'Spaghetti Bolognese',
      brand: 'Klassisch / Hausgemacht',
      caloriesPer100g: 145.0,
      proteinPer100g: 7.2,
      carbsPer100g: 18.0,
      fatPer100g: 4.8,
      servingSize: '350g',
    ),
    const FoodDatabaseItem(
      name: 'Spaghetti Bolognese (Rinderhack)',
      brand: 'Standard',
      caloriesPer100g: 155.0,
      proteinPer100g: 8.5,
      carbsPer100g: 17.5,
      fatPer100g: 5.5,
      servingSize: '350g',
    ),
    const FoodDatabaseItem(
      name: 'Spaghetti Carbonara',
      brand: 'Traditionell mit Ei & Guanciale/Speck',
      caloriesPer100g: 215.0,
      proteinPer100g: 8.8,
      carbsPer100g: 22.0,
      fatPer100g: 10.5,
      servingSize: '350g',
    ),
    const FoodDatabaseItem(
      name: 'Spaghetti Napoli / mit Tomatensauce',
      brand: 'Klassisch',
      caloriesPer100g: 110.0,
      proteinPer100g: 3.5,
      carbsPer100g: 19.5,
      fatPer100g: 2.0,
      servingSize: '350g',
    ),
    const FoodDatabaseItem(
      name: 'Spaghetti Aglio e Olio',
      brand: 'mit Knoblauch & Olivenöl',
      caloriesPer100g: 195.0,
      proteinPer100g: 4.5,
      carbsPer100g: 25.0,
      fatPer100g: 8.5,
      servingSize: '300g',
    ),
    const FoodDatabaseItem(
      name: 'Lasagne al Forno (Bolognese)',
      brand: 'mit Béchamel & Rindfleisch',
      caloriesPer100g: 165.0,
      proteinPer100g: 8.5,
      carbsPer100g: 15.5,
      fatPer100g: 7.8,
      servingSize: '350g',
    ),
    const FoodDatabaseItem(
      name: 'Penne all\'Arrabbiata',
      brand: 'Scharfe Tomatensauce',
      caloriesPer100g: 125.0,
      proteinPer100g: 4.2,
      carbsPer100g: 21.0,
      fatPer100g: 2.8,
      servingSize: '300g',
    ),
    const FoodDatabaseItem(
      name: 'Tortellini mit Schinken-Sahne-Sauce',
      brand: 'Panna e Prosciutto',
      caloriesPer100g: 225.0,
      proteinPer100g: 7.8,
      carbsPer100g: 23.5,
      fatPer100g: 11.2,
      servingSize: '300g',
    ),
    const FoodDatabaseItem(
      name: 'Gnocchi mit Butter & Salbei',
      brand: 'Klassisch',
      caloriesPer100g: 175.0,
      proteinPer100g: 3.5,
      carbsPer100g: 28.0,
      fatPer100g: 5.5,
      servingSize: '250g',
    ),

    // --- Pizza & Fast Food ---
    const FoodDatabaseItem(
      name: 'Pizza Margherita',
      brand: 'Steinofen / Restaurant',
      caloriesPer100g: 230.0,
      proteinPer100g: 9.5,
      carbsPer100g: 29.0,
      fatPer100g: 8.0,
      servingSize: '350g',
    ),
    const FoodDatabaseItem(
      name: 'Pizza Salami',
      brand: 'Steinofen / Restaurant',
      caloriesPer100g: 265.0,
      proteinPer100g: 10.5,
      carbsPer100g: 28.0,
      fatPer100g: 12.0,
      servingSize: '380g',
    ),
    const FoodDatabaseItem(
      name: 'Pizza Schinken (Prosciutto)',
      brand: 'Steinofen / Restaurant',
      caloriesPer100g: 240.0,
      proteinPer100g: 11.0,
      carbsPer100g: 28.0,
      fatPer100g: 9.0,
      servingSize: '380g',
    ),
    const FoodDatabaseItem(
      name: 'Pizza Tonno (Thunfisch & Zwiebeln)',
      brand: 'Steinofen / Restaurant',
      caloriesPer100g: 235.0,
      proteinPer100g: 12.0,
      carbsPer100g: 27.5,
      fatPer100g: 8.5,
      servingSize: '380g',
    ),
    const FoodDatabaseItem(
      name: 'Döner Kebab (Fladenbrot komplett)',
      brand: 'Imbiss',
      caloriesPer100g: 215.0,
      proteinPer100g: 11.0,
      carbsPer100g: 21.0,
      fatPer100g: 9.5,
      servingSize: '350g',
    ),
    const FoodDatabaseItem(
      name: 'Döner Teller mit Pommes & Salat',
      brand: 'Imbiss',
      caloriesPer100g: 185.0,
      proteinPer100g: 10.5,
      carbsPer100g: 17.0,
      fatPer100g: 8.5,
      servingSize: '450g',
    ),
    const FoodDatabaseItem(
      name: 'Dürüm Döner / Yufka',
      brand: 'Imbiss',
      caloriesPer100g: 210.0,
      proteinPer100g: 11.5,
      carbsPer100g: 22.0,
      fatPer100g: 8.5,
      servingSize: '350g',
    ),
    const FoodDatabaseItem(
      name: 'Falafel Sandwich / Dürüm',
      brand: 'Vegetarisch',
      caloriesPer100g: 220.0,
      proteinPer100g: 7.5,
      carbsPer100g: 28.0,
      fatPer100g: 9.0,
      servingSize: '300g',
    ),
    const FoodDatabaseItem(
      name: 'Currywurst mit Pommes Frites',
      brand: 'Imbiss',
      caloriesPer100g: 255.0,
      proteinPer100g: 7.5,
      carbsPer100g: 23.0,
      fatPer100g: 14.5,
      servingSize: '350g',
    ),
    const FoodDatabaseItem(
      name: 'Currywurst (ohne Beilage)',
      brand: 'Imbiss',
      caloriesPer100g: 240.0,
      proteinPer100g: 12.0,
      carbsPer100g: 4.5,
      fatPer100g: 19.5,
      servingSize: '180g',
    ),
    const FoodDatabaseItem(
      name: 'Pommes Frites',
      brand: 'Frittiert',
      caloriesPer100g: 290.0,
      proteinPer100g: 3.4,
      carbsPer100g: 36.0,
      fatPer100g: 14.0,
      servingSize: '150g',
    ),
    const FoodDatabaseItem(
      name: 'Cheeseburger',
      brand: 'Fast Food Standard',
      caloriesPer100g: 260.0,
      proteinPer100g: 13.0,
      carbsPer100g: 27.0,
      fatPer100g: 11.0,
      servingSize: '120g',
    ),
    const FoodDatabaseItem(
      name: 'Hamburger',
      brand: 'Fast Food Standard',
      caloriesPer100g: 250.0,
      proteinPer100g: 12.0,
      carbsPer100g: 29.0,
      fatPer100g: 9.0,
      servingSize: '110g',
    ),

    // --- Fleisch, Fisch & Proteinquellen ---
    const FoodDatabaseItem(
      name: 'Wiener Schnitzel (vom Schwein/Kalb)',
      brand: 'Paniert & gebraten',
      caloriesPer100g: 225.0,
      proteinPer100g: 18.0,
      carbsPer100g: 12.0,
      fatPer100g: 11.5,
      servingSize: '200g',
    ),
    const FoodDatabaseItem(
      name: 'Hähnchenbrustfilet (gegrillt/gebraten)',
      brand: 'Natur',
      caloriesPer100g: 165.0,
      proteinPer100g: 31.0,
      carbsPer100g: 0.0,
      fatPer100g: 3.6,
      servingSize: '160g',
    ),
    const FoodDatabaseItem(
      name: 'Hähnchenschnitzel (paniert)',
      brand: 'Gebraten',
      caloriesPer100g: 195.0,
      proteinPer100g: 21.0,
      carbsPer100g: 11.0,
      fatPer100g: 7.0,
      servingSize: '180g',
    ),
    const FoodDatabaseItem(
      name: 'Rindersteak / Rumpsteak (gebraten)',
      brand: 'Natur',
      caloriesPer100g: 210.0,
      proteinPer100g: 28.0,
      carbsPer100g: 0.0,
      fatPer100g: 10.5,
      servingSize: '220g',
    ),
    const FoodDatabaseItem(
      name: 'Rinderhackfleisch (gebraten)',
      brand: 'Natur',
      caloriesPer100g: 250.0,
      proteinPer100g: 26.0,
      carbsPer100g: 0.0,
      fatPer100g: 16.0,
      servingSize: '150g',
    ),
    const FoodDatabaseItem(
      name: 'Lachsfilet (gebraten/Ofen)',
      brand: 'Natur',
      caloriesPer100g: 205.0,
      proteinPer100g: 22.0,
      carbsPer100g: 0.0,
      fatPer100g: 13.0,
      servingSize: '180g',
    ),
    const FoodDatabaseItem(
      name: 'Thunfisch (Dose im eigenen Saft)',
      brand: 'Natur / Konserve',
      caloriesPer100g: 110.0,
      proteinPer100g: 25.5,
      carbsPer100g: 0.0,
      fatPer100g: 0.8,
      servingSize: '150g',
    ),
    const FoodDatabaseItem(
      name: 'Thunfisch (Dose in Pflanzenöl)',
      brand: 'Konserve abgetropft',
      caloriesPer100g: 190.0,
      proteinPer100g: 26.0,
      carbsPer100g: 0.0,
      fatPer100g: 9.5,
      servingSize: '150g',
    ),
    const FoodDatabaseItem(
      name: 'Gekochtes Ei (Hühnerei)',
      brand: 'Größe M',
      caloriesPer100g: 155.0,
      proteinPer100g: 13.0,
      carbsPer100g: 1.1,
      fatPer100g: 11.0,
      servingSize: '55g',
    ),
    const FoodDatabaseItem(
      name: 'Rührei (2 Eier mit etwas Butter)',
      brand: 'Zubereitet',
      caloriesPer100g: 170.0,
      proteinPer100g: 12.0,
      carbsPer100g: 1.5,
      fatPer100g: 13.0,
      servingSize: '120g',
    ),
    const FoodDatabaseItem(
      name: 'Spiegelei',
      brand: 'In Pfanne gebraten',
      caloriesPer100g: 185.0,
      proteinPer100g: 13.5,
      carbsPer100g: 0.8,
      fatPer100g: 14.5,
      servingSize: '60g',
    ),
    const FoodDatabaseItem(
      name: 'Tofu Natur',
      brand: 'Bio',
      caloriesPer100g: 125.0,
      proteinPer100g: 13.0,
      carbsPer100g: 1.5,
      fatPer100g: 7.5,
      servingSize: '150g',
    ),

    // --- Beilagen, Getreide & Hülsenfrüchte ---
    const FoodDatabaseItem(
      name: 'Basmatireis (gekocht)',
      brand: 'Standard',
      caloriesPer100g: 130.0,
      proteinPer100g: 2.7,
      carbsPer100g: 28.0,
      fatPer100g: 0.3,
      servingSize: '200g',
    ),
    const FoodDatabaseItem(
      name: 'Jasminreis / Weißer Reis (gekocht)',
      brand: 'Standard',
      caloriesPer100g: 130.0,
      proteinPer100g: 2.5,
      carbsPer100g: 28.5,
      fatPer100g: 0.3,
      servingSize: '200g',
    ),
    const FoodDatabaseItem(
      name: 'Hartweizennudeln / Pasta (gekocht)',
      brand: 'Standard',
      caloriesPer100g: 150.0,
      proteinPer100g: 5.0,
      carbsPer100g: 30.0,
      fatPer100g: 0.9,
      servingSize: '220g',
    ),
    const FoodDatabaseItem(
      name: 'Vollkornnudeln (gekocht)',
      brand: 'Standard',
      caloriesPer100g: 140.0,
      proteinPer100g: 5.5,
      carbsPer100g: 26.0,
      fatPer100g: 1.0,
      servingSize: '220g',
    ),
    const FoodDatabaseItem(
      name: 'Kartoffeln (gekocht / Salzkartoffeln)',
      brand: 'Frisch',
      caloriesPer100g: 77.0,
      proteinPer100g: 2.0,
      carbsPer100g: 16.5,
      fatPer100g: 0.1,
      servingSize: '200g',
    ),
    const FoodDatabaseItem(
      name: 'Kartoffelpüree / Kartoffelbrei',
      brand: 'mit Milch & Butter',
      caloriesPer100g: 90.0,
      proteinPer100g: 2.0,
      carbsPer100g: 13.5,
      fatPer100g: 3.0,
      servingSize: '200g',
    ),
    const FoodDatabaseItem(
      name: 'Süßkartoffel (gebacken/gekocht)',
      brand: 'Frisch',
      caloriesPer100g: 86.0,
      proteinPer100g: 1.6,
      carbsPer100g: 20.0,
      fatPer100g: 0.1,
      servingSize: '200g',
    ),
    const FoodDatabaseItem(
      name: 'Haferflocken (Zart / Kernig)',
      brand: 'Vollkorn',
      caloriesPer100g: 370.0,
      proteinPer100g: 13.5,
      carbsPer100g: 58.0,
      fatPer100g: 7.0,
      servingSize: '50g',
    ),
    const FoodDatabaseItem(
      name: 'Müsli / Früchtemüsli',
      brand: 'Standard',
      caloriesPer100g: 365.0,
      proteinPer100g: 10.0,
      carbsPer100g: 64.0,
      fatPer100g: 6.5,
      servingSize: '60g',
    ),
    const FoodDatabaseItem(
      name: 'Quinoa (gekocht)',
      brand: 'Bio',
      caloriesPer100g: 120.0,
      proteinPer100g: 4.4,
      carbsPer100g: 21.3,
      fatPer100g: 1.9,
      servingSize: '180g',
    ),
    const FoodDatabaseItem(
      name: 'Linseneintopf / Linsensuppe',
      brand: 'Hausgemacht',
      caloriesPer100g: 95.0,
      proteinPer100g: 6.0,
      carbsPer100g: 12.5,
      fatPer100g: 2.5,
      servingSize: '350g',
    ),
    const FoodDatabaseItem(
      name: 'Chili con Carne (mit Rindhack & Bohnen)',
      brand: 'Klassisch',
      caloriesPer100g: 130.0,
      proteinPer100g: 9.5,
      carbsPer100g: 12.0,
      fatPer100g: 4.5,
      servingSize: '350g',
    ),
    const FoodDatabaseItem(
      name: 'Käsespätzle',
      brand: 'mit Röstzwiebeln & Bergkäse',
      caloriesPer100g: 240.0,
      proteinPer100g: 11.0,
      carbsPer100g: 24.0,
      fatPer100g: 11.0,
      servingSize: '350g',
    ),

    // --- Brot & Backwaren ---
    const FoodDatabaseItem(
      name: 'Vollkornbrot',
      brand: 'Bäcker',
      caloriesPer100g: 220.0,
      proteinPer100g: 8.0,
      carbsPer100g: 40.0,
      fatPer100g: 1.5,
      servingSize: '50g',
    ),
    const FoodDatabaseItem(
      name: 'Roggenmischbrot / Graubrot',
      brand: 'Bäcker',
      caloriesPer100g: 230.0,
      proteinPer100g: 6.5,
      carbsPer100g: 45.0,
      fatPer100g: 1.2,
      servingSize: '50g',
    ),
    const FoodDatabaseItem(
      name: 'Toastbrot / Weizentoast',
      brand: 'Standard',
      caloriesPer100g: 265.0,
      proteinPer100g: 8.5,
      carbsPer100g: 50.0,
      fatPer100g: 3.2,
      servingSize: '30g',
    ),
    const FoodDatabaseItem(
      name: 'Weizenbrötchen / Semmel / Schrippe',
      brand: 'Bäcker',
      caloriesPer100g: 270.0,
      proteinPer100g: 8.5,
      carbsPer100g: 53.0,
      fatPer100g: 1.5,
      servingSize: '60g',
    ),
    const FoodDatabaseItem(
      name: 'Brezel / Laugenbrezel',
      brand: 'Bäcker',
      caloriesPer100g: 290.0,
      proteinPer100g: 9.0,
      carbsPer100g: 56.0,
      fatPer100g: 3.0,
      servingSize: '85g',
    ),
    const FoodDatabaseItem(
      name: 'Croissant (Butter)',
      brand: 'Bäcker',
      caloriesPer100g: 410.0,
      proteinPer100g: 8.0,
      carbsPer100g: 45.0,
      fatPer100g: 22.0,
      servingSize: '60g',
    ),

    // --- Milchprodukte & Alternativen ---
    const FoodDatabaseItem(
      name: 'Magerquark (Speisequark mager)',
      brand: 'Standard',
      caloriesPer100g: 68.0,
      proteinPer100g: 12.0,
      carbsPer100g: 4.0,
      fatPer100g: 0.2,
      servingSize: '250g',
    ),
    const FoodDatabaseItem(
      name: 'Griechischer Joghurt (10% Fett)',
      brand: 'Natur',
      caloriesPer100g: 125.0,
      proteinPer100g: 6.5,
      carbsPer100g: 3.5,
      fatPer100g: 10.0,
      servingSize: '150g',
    ),
    const FoodDatabaseItem(
      name: 'Naturjoghurt (1.5% / 3.5% Fett)',
      brand: 'Standard',
      caloriesPer100g: 62.0,
      proteinPer100g: 4.5,
      carbsPer100g: 5.0,
      fatPer100g: 3.5,
      servingSize: '150g',
    ),
    const FoodDatabaseItem(
      name: 'Milch (1.5% Fett)',
      brand: 'H-Milch / Frischmilch',
      caloriesPer100g: 47.0,
      proteinPer100g: 3.4,
      carbsPer100g: 4.9,
      fatPer100g: 1.5,
      servingSize: '250ml',
    ),
    const FoodDatabaseItem(
      name: 'Vollmilch (3.5% Fett)',
      brand: 'Frischmilch',
      caloriesPer100g: 64.0,
      proteinPer100g: 3.3,
      carbsPer100g: 4.8,
      fatPer100g: 3.5,
      servingSize: '250ml',
    ),
    const FoodDatabaseItem(
      name: 'Hafermilch / Haferdrink (Barista/Natur)',
      brand: 'Pflanzendrink',
      caloriesPer100g: 45.0,
      proteinPer100g: 1.0,
      carbsPer100g: 7.5,
      fatPer100g: 1.5,
      servingSize: '250ml',
    ),
    const FoodDatabaseItem(
      name: 'Sojamilch / Sojadrink',
      brand: 'Pflanzendrink',
      caloriesPer100g: 42.0,
      proteinPer100g: 3.8,
      carbsPer100g: 2.0,
      fatPer100g: 2.0,
      servingSize: '250ml',
    ),
    const FoodDatabaseItem(
      name: 'Mandelmilch (ungesüßt)',
      brand: 'Pflanzendrink',
      caloriesPer100g: 15.0,
      proteinPer100g: 0.5,
      carbsPer100g: 0.3,
      fatPer100g: 1.2,
      servingSize: '250ml',
    ),
    const FoodDatabaseItem(
      name: 'Gouda (mittelalt / jung, 48% i.Tr.)',
      brand: 'Käse',
      caloriesPer100g: 355.0,
      proteinPer100g: 24.0,
      carbsPer100g: 0.0,
      fatPer100g: 29.0,
      servingSize: '30g',
    ),
    const FoodDatabaseItem(
      name: 'Mozzarella',
      brand: 'Kuhmilch / Kugel',
      caloriesPer100g: 260.0,
      proteinPer100g: 19.0,
      carbsPer100g: 1.0,
      fatPer100g: 20.0,
      servingSize: '125g',
    ),
    const FoodDatabaseItem(
      name: 'Feta / Schafskäse',
      brand: 'Griechisch',
      caloriesPer100g: 280.0,
      proteinPer100g: 17.0,
      carbsPer100g: 1.0,
      fatPer100g: 23.0,
      servingSize: '100g',
    ),
    const FoodDatabaseItem(
      name: 'Butter (Deutsche Markenbutter)',
      brand: 'Standard',
      caloriesPer100g: 740.0,
      proteinPer100g: 0.7,
      carbsPer100g: 0.7,
      fatPer100g: 82.0,
      servingSize: '15g',
    ),
    const FoodDatabaseItem(
      name: 'Olivenöl (Natives Olivenöl Extra)',
      brand: 'Öl',
      caloriesPer100g: 884.0,
      proteinPer100g: 0.0,
      carbsPer100g: 0.0,
      fatPer100g: 100.0,
      servingSize: '10g',
    ),

    // --- Obst & Gemüse ---
    const FoodDatabaseItem(
      name: 'Banane',
      brand: 'Frischobst',
      caloriesPer100g: 89.0,
      proteinPer100g: 1.1,
      carbsPer100g: 22.8,
      fatPer100g: 0.3,
      servingSize: '120g',
    ),
    const FoodDatabaseItem(
      name: 'Apfel',
      brand: 'Frischobst',
      caloriesPer100g: 52.0,
      proteinPer100g: 0.3,
      carbsPer100g: 13.8,
      fatPer100g: 0.2,
      servingSize: '150g',
    ),
    const FoodDatabaseItem(
      name: 'Orange / Clementine',
      brand: 'Frischobst',
      caloriesPer100g: 47.0,
      proteinPer100g: 0.9,
      carbsPer100g: 11.8,
      fatPer100g: 0.1,
      servingSize: '130g',
    ),
    const FoodDatabaseItem(
      name: 'Erdbeeren',
      brand: 'Frischobst',
      caloriesPer100g: 32.0,
      proteinPer100g: 0.7,
      carbsPer100g: 7.7,
      fatPer100g: 0.3,
      servingSize: '200g',
    ),
    const FoodDatabaseItem(
      name: 'Heidelbeeren / Blaubeeren',
      brand: 'Frischobst',
      caloriesPer100g: 57.0,
      proteinPer100g: 0.7,
      carbsPer100g: 14.5,
      fatPer100g: 0.3,
      servingSize: '125g',
    ),
    const FoodDatabaseItem(
      name: 'Himbeeren',
      brand: 'Frischobst',
      caloriesPer100g: 52.0,
      proteinPer100g: 1.2,
      carbsPer100g: 11.9,
      fatPer100g: 0.7,
      servingSize: '125g',
    ),
    const FoodDatabaseItem(
      name: 'Weintrauben (hell / rot)',
      brand: 'Frischobst',
      caloriesPer100g: 69.0,
      proteinPer100g: 0.7,
      carbsPer100g: 18.1,
      fatPer100g: 0.2,
      servingSize: '150g',
    ),
    const FoodDatabaseItem(
      name: 'Avocado',
      brand: 'Frisch',
      caloriesPer100g: 160.0,
      proteinPer100g: 2.0,
      carbsPer100g: 8.5,
      fatPer100g: 14.7,
      servingSize: '100g',
    ),
    const FoodDatabaseItem(
      name: 'Tomate',
      brand: 'Frischgemüse',
      caloriesPer100g: 18.0,
      proteinPer100g: 0.9,
      carbsPer100g: 3.9,
      fatPer100g: 0.2,
      servingSize: '100g',
    ),
    const FoodDatabaseItem(
      name: 'Salatgurke / Gurke',
      brand: 'Frischgemüse',
      caloriesPer100g: 15.0,
      proteinPer100g: 0.7,
      carbsPer100g: 3.6,
      fatPer100g: 0.1,
      servingSize: '200g',
    ),
    const FoodDatabaseItem(
      name: 'Paprika (rot / gelb)',
      brand: 'Frischgemüse',
      caloriesPer100g: 31.0,
      proteinPer100g: 1.0,
      carbsPer100g: 6.0,
      fatPer100g: 0.3,
      servingSize: '150g',
    ),
    const FoodDatabaseItem(
      name: 'Brokkoli (gekocht / gedünstet)',
      brand: 'Frischgemüse',
      caloriesPer100g: 35.0,
      proteinPer100g: 2.4,
      carbsPer100g: 7.0,
      fatPer100g: 0.4,
      servingSize: '150g',
    ),
    const FoodDatabaseItem(
      name: 'Gemischter Blattsalat mit Dressing',
      brand: 'Frisch',
      caloriesPer100g: 85.0,
      proteinPer100g: 1.5,
      carbsPer100g: 5.0,
      fatPer100g: 6.5,
      servingSize: '180g',
    ),

    // --- Snacks & Fitness ---
    const FoodDatabaseItem(
      name: 'Proteinshake Whey (30g in Wasser)',
      brand: 'Fitness',
      caloriesPer100g: 120.0,
      proteinPer100g: 24.0,
      carbsPer100g: 1.5,
      fatPer100g: 1.0,
      servingSize: '300ml',
    ),
    const FoodDatabaseItem(
      name: 'Proteinriegel',
      brand: 'Fitness Standard',
      caloriesPer100g: 370.0,
      proteinPer100g: 33.0,
      carbsPer100g: 32.0,
      fatPer100g: 12.0,
      servingSize: '50g',
    ),
    const FoodDatabaseItem(
      name: 'Reiswaffeln',
      brand: 'Natur',
      caloriesPer100g: 385.0,
      proteinPer100g: 8.0,
      carbsPer100g: 82.0,
      fatPer100g: 2.5,
      servingSize: '16g',
    ),
    const FoodDatabaseItem(
      name: 'Walnüsse / Mandeln (Nüsse gemischt)',
      brand: 'Natur',
      caloriesPer100g: 620.0,
      proteinPer100g: 18.0,
      carbsPer100g: 15.0,
      fatPer100g: 58.0,
      servingSize: '30g',
    ),
    const FoodDatabaseItem(
      name: 'Schokolade Vollmilch',
      brand: 'Süßigkeit',
      caloriesPer100g: 535.0,
      proteinPer100g: 7.5,
      carbsPer100g: 56.0,
      fatPer100g: 31.0,
      servingSize: '25g',
    ),
  ];

  /// Holt Produktdetails zu einem gescannten Barcode von Open Food Facts
  static Future<FoodDatabaseItem?> getProductByBarcode(String barcode) async {
    final cleanBarcode = barcode.trim();
    if (cleanBarcode.isEmpty) return null;

    final endpoints = [
      'https://de.openfoodfacts.net/api/v2/product/$cleanBarcode.json',
      'https://world.openfoodfacts.net/api/v2/product/$cleanBarcode.json',
      'https://world.openfoodfacts.org/api/v2/product/$cleanBarcode.json',
    ];

    for (final ep in endpoints) {
      try {
        final url = Uri.parse(ep);
        final response = await http
            .get(url, headers: {'User-Agent': _userAgent})
            .timeout(const Duration(seconds: 4));
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          if (data['status'] == 1 && data['product'] != null) {
            final item = _parseProduct(data['product'], cleanBarcode);
            if (item != null) return item;
          }
        }
      } catch (e) {
        debugPrint("Barcode Endpoint $ep fehlgeschlagen: $e");
      }
    }
    return null;
  }

  /// Sucht nach Lebensmitteln per Freitext (Kombiniert Offline-Katalog & Live Open Food Facts Suche)
  static Future<List<FoodDatabaseItem>> searchProducts(String query, {int limit = 15}) async {
    final cleanQuery = query.trim().toLowerCase();
    if (cleanQuery.length < 2) return [];

    final List<FoodDatabaseItem> results = [];
    final Set<String> seenNames = {};

    // 1. Suche im kuratierten Offline-Katalog (Sofort-Treffer)
    final queryTokens = cleanQuery.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    for (final item in _curatedCommonFoods) {
      final nameLower = item.name.toLowerCase();
      final brandLower = item.brand.toLowerCase();
      final fullText = '$nameLower $brandLower';

      bool matchesAll = true;
      for (final token in queryTokens) {
        if (!fullText.contains(token)) {
          matchesAll = false;
          break;
        }
      }

      if (matchesAll) {
        final key = '${item.name.toLowerCase()}_${item.brand.toLowerCase()}';
        if (!seenNames.contains(key)) {
          seenNames.add(key);
          results.add(item);
        }
      }
    }

    // 2. Suche in Open Food Facts (mit resilienten Server-Endpunkten & Timeout)
    final onlineEndpoints = [
      'https://de.openfoodfacts.net/cgi/search.pl?search_terms=${Uri.encodeComponent(cleanQuery)}&search_simple=1&action=process&json=1&page_size=$limit',
      'https://world.openfoodfacts.net/cgi/search.pl?search_terms=${Uri.encodeComponent(cleanQuery)}&search_simple=1&action=process&json=1&page_size=$limit',
    ];

    for (final ep in onlineEndpoints) {
      try {
        final url = Uri.parse(ep);
        final response = await http
            .get(url, headers: {'User-Agent': _userAgent})
            .timeout(const Duration(seconds: 4));
        if (response.statusCode == 200 && response.body.startsWith('{')) {
          final data = jsonDecode(response.body);
          final products = data['products'] as List?;
          if (products != null && products.isNotEmpty) {
            for (final p in products) {
              if (p is Map<String, dynamic>) {
                final item = _parseProduct(p, p['code']?.toString() ?? '');
                if (item != null && item.name.trim().isNotEmpty) {
                  final key = '${item.name.toLowerCase()}_${item.brand.toLowerCase()}';
                  if (!seenNames.contains(key)) {
                    seenNames.add(key);
                    results.add(item);
                  }
                }
              }
              if (results.length >= limit) break;
            }
            if (results.isNotEmpty) break;
          }
        }
      } catch (e) {
        debugPrint("Open Food Facts Online-Suche bei $ep fehlgeschlagen: $e");
      }
    }

    return results;
  }

  static FoodDatabaseItem? _parseProduct(Map<String, dynamic> product, String barcode) {
    final name = product['product_name_de']?.toString() ??
        product['product_name']?.toString() ??
        product['generic_name_de']?.toString() ??
        product['generic_name']?.toString() ??
        '';

    if (name.trim().isEmpty) return null;

    final brand = product['brands']?.toString() ?? '';
    final nutriments = product['nutriments'] as Map<String, dynamic>? ?? {};

    // Kalorien ermitteln (kcal)
    double calories = (nutriments['energy-kcal_100g'] as num?)?.toDouble() ??
        (nutriments['energy-kcal_value'] as num?)?.toDouble() ??
        (nutriments['energy-kcal'] as num?)?.toDouble() ??
        0.0;

    if (calories == 0.0 && nutriments['energy_100g'] != null) {
      final kj = (nutriments['energy_100g'] as num).toDouble();
      calories = kj / 4.184; // Umrechnung kJ in kcal
    }

    final protein = (nutriments['proteins_100g'] as num?)?.toDouble() ??
        (nutriments['proteins_value'] as num?)?.toDouble() ??
        0.0;

    final carbs = (nutriments['carbohydrates_100g'] as num?)?.toDouble() ??
        (nutriments['carbohydrates_value'] as num?)?.toDouble() ??
        0.0;

    final fat = (nutriments['fat_100g'] as num?)?.toDouble() ??
        (nutriments['fat_value'] as num?)?.toDouble() ??
        0.0;

    final servingSize = product['serving_size']?.toString() ??
        product['quantity']?.toString() ??
        '100g';

    return FoodDatabaseItem(
      name: name,
      brand: brand,
      caloriesPer100g: calories,
      proteinPer100g: protein,
      carbsPer100g: carbs,
      fatPer100g: fat,
      servingSize: servingSize,
      barcode: barcode,
    );
  }
}
