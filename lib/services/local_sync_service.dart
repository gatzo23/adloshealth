import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database_helper.dart';

enum SyncStatus {
  notPaired,
  waitingForPairing,
  connecting,
  connected,
  syncing,
  error,
}

class LocalSyncService {
  static final LocalSyncService instance = LocalSyncService._init();
  LocalSyncService._init();

  static const int defaultPort = 8765;

  String? _deviceId;
  String? _deviceName;
  bool _isDesktop = false;

  // Gekoppeltes Partner-Gerät
  String? _pairedId;
  String? _pairedName;
  String? _pairedIp;
  int _pairedPort = defaultPort;
  String? _pairedSecret;

  HttpServer? _server;
  Timer? _pollingTimer;
  bool _isSyncing = false;
  String? _lastPhoneModTimestamp;

  final ValueNotifier<SyncStatus> statusNotifier = ValueNotifier<SyncStatus>(SyncStatus.notPaired);
  final ValueNotifier<String> statusMessageNotifier = ValueNotifier<String>('Nicht gekoppelt');
  final ValueNotifier<int> syncEventNotifier = ValueNotifier<int>(0);
  final ValueNotifier<String?> pairingQrPayloadNotifier = ValueNotifier<String?>(null);
  String? lastPairingError;

  static bool get isDesktop => !kIsWeb && (Platform.isMacOS || Platform.isWindows || Platform.isLinux);
  bool get isPaired => _pairedId != null && _pairedSecret != null;
  String? get pairedName => _pairedName;
  String? get pairedIp => _pairedIp;

  Future<void> init() async {
    _isDesktop = !kIsWeb && (Platform.isMacOS || Platform.isWindows || Platform.isLinux);
    final prefs = await SharedPreferences.getInstance();

    _deviceId = prefs.getString('adlos_sync_device_id');
    if (_deviceId == null) {
      _deviceId = '${_isDesktop ? "desktop" : "phone"}_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(9999)}';
      await prefs.setString('adlos_sync_device_id', _deviceId!);
    }

    _deviceName = prefs.getString('adlos_sync_device_name');
    if (_deviceName == null) {
      _deviceName = _isDesktop ? 'Adlos Mac' : 'Adlos Smartphone';
      await prefs.setString('adlos_sync_device_name', _deviceName!);
    }

    _pairedId = prefs.getString('adlos_paired_id');
    _pairedName = prefs.getString('adlos_paired_name');
    _pairedIp = prefs.getString('adlos_paired_ip');
    _pairedPort = prefs.getInt('adlos_paired_port') ?? defaultPort;
    _pairedSecret = prefs.getString('adlos_paired_secret');
    _lastPhoneModTimestamp = prefs.getString('adlos_last_phone_mod');

    if (_isDesktop) {
      if (isPaired) {
        statusNotifier.value = SyncStatus.connected;
        statusMessageNotifier.value = 'Gekoppelt mit ${_pairedName ?? "Smartphone"}';
        _startDesktopSyncLoop();
      } else {
        statusNotifier.value = SyncStatus.notPaired;
        statusMessageNotifier.value = 'Noch nicht mit Smartphone gekoppelt';
      }
    } else {
      // Auf dem Smartphone: Server starten, damit Desktop im WLAN anfragen kann
      await _startPhoneServer();
      if (isPaired) {
        statusNotifier.value = SyncStatus.connected;
        statusMessageNotifier.value = 'Gekoppelt mit ${_pairedName ?? "Desktop"}';
      }
    }
  }

  void dispose() {
    _pollingTimer?.cancel();
    _server?.close(force: true);
  }

  // ==================== IP-ERMITTLUNG ====================

  Future<String?> getLocalIpAddress() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLinkLocal: false,
      );
      for (final interface in interfaces) {
        // Ignoriere typische virtuelle / Docker / Loopback Adapter
        final name = interface.name.toLowerCase();
        if (name.contains('docker') || name.contains('vbox') || name.contains('vmnet')) {
          continue;
        }
        for (final addr in interface.addresses) {
          if (!addr.isLoopback && addr.address.startsWith(RegExp(r'^(192\.168|10\.|172\.(1[6-9]|2[0-9]|3[0-1]))'))) {
            return addr.address;
          }
        }
      }
      // Fallback auf erste gefundene nicht-Loopback Adresse
      for (final interface in interfaces) {
        for (final addr in interface.addresses) {
          if (!addr.isLoopback) return addr.address;
        }
      }
    } catch (e) {
      debugPrint("Fehler beim Ermitteln der lokalen IP: $e");
    }
    return null;
  }

  // ==================== PAIRING (EINMALIG) ====================

  /// Startet den Pairing-Server auf dem Desktop und generiert den QR-Code-Payload
  Future<String?> startDesktopPairing() async {
    if (!_isDesktop) return null;
    await _server?.close(force: true);

    final localIp = await getLocalIpAddress();
    if (localIp == null) {
      statusNotifier.value = SyncStatus.error;
      statusMessageNotifier.value = 'Keine lokale WLAN-Verbindung gefunden';
      return null;
    }

    final secret = _generateSecret();
    int listenPort = defaultPort;
    try {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, defaultPort, shared: true);
    } catch (_) {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, 0, shared: true);
      listenPort = _server!.port;
    }
    debugPrint("[LocalSync] Desktop Pairing-Server läuft auf $localIp:$listenPort");

    final qrPayload = jsonEncode({
      'action': 'adlos_health_pair',
      'desktop_id': _deviceId,
      'desktop_name': _deviceName,
      'ip': localIp,
      'port': listenPort,
      'secret': secret,
    });

    pairingQrPayloadNotifier.value = qrPayload;
    statusNotifier.value = SyncStatus.waitingForPairing;
    statusMessageNotifier.value = 'Warte auf QR-Code Scan durch Smartphone...';

    _server!.listen((HttpRequest request) async {
      final path = request.uri.path;
      debugPrint("[LocalSync] Desktop empfängt Request: ${request.method} $path von ${request.connectionInfo?.remoteAddress.address}");
      if (path == '/pair' && request.method == 'POST') {
        try {
          final body = await utf8.decoder.bind(request).join();
          final data = jsonDecode(body) as Map<String, dynamic>;

          if (data['secret'] == secret) {
            final phoneId = data['phone_id']?.toString() ?? '';
            final phoneName = data['phone_name']?.toString() ?? 'Pixel Smartphone';
            final phoneIp = data['phone_ip']?.toString() ?? request.connectionInfo?.remoteAddress.address ?? '';
            final phonePort = (data['phone_port'] as num?)?.toInt() ?? defaultPort;

            await _savePairing(
              id: phoneId,
              name: phoneName,
              ip: phoneIp,
              port: phonePort,
              secret: secret,
            );

            request.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write(jsonEncode({'status': 'ok', 'message': 'Erfolgreich gekoppelt'}));
            await request.response.close();

            statusNotifier.value = SyncStatus.connected;
            statusMessageNotifier.value = 'Erfolgreich gekoppelt mit $phoneName';
            pairingQrPayloadNotifier.value = null;

            debugPrint("[LocalSync] Desktop: Erfolgreich gekoppelt mit $phoneName ($phoneIp:$phonePort)");

            // Sofort initialer Sync
            await pollPhoneForUpdates();
            _startDesktopSyncLoop();
            return;
          } else {
            debugPrint("[LocalSync] Secret stimmt nicht überein! Empfangen: ${data['secret']}, Erwartet: $secret");
          }
        } catch (e) {
          debugPrint("[LocalSync] Pairing-Fehler auf Desktop: $e");
        }
      }
      request.response
        ..statusCode = HttpStatus.forbidden
        ..write('Ungültige Anfrage');
      await request.response.close();
    });

    return qrPayload;
  }

  /// Wird auf dem Smartphone aufgerufen, wenn der QR-Code des Desktops gescannt wird
  Future<bool> pairWithDesktopFromQr(String qrContent) async {
    lastPairingError = null;
    try {
      debugPrint("[LocalSync] Starte pairWithDesktopFromQr mit Payload: $qrContent");
      final data = jsonDecode(qrContent) as Map<String, dynamic>;
      if (data['action'] == 'adlos_contact') {
        lastPairingError = 'Falscher QR-Code gescannt! Das ist der Adlos-Bot QR-Code. Bitte klicke auf dem Desktop auf "Mit Smartphone koppeln".';
        debugPrint("[LocalSync] $lastPairingError");
        return false;
      }
      if (data['action'] != 'adlos_health_pair') {
        lastPairingError = 'Ungültiger QR-Code für die Desktop-Synchronisation.';
        debugPrint("[LocalSync] Ungültige Action in QR-Code: ${data['action']}");
        return false;
      }

      final desktopId = data['desktop_id']?.toString() ?? '';
      final desktopName = data['desktop_name']?.toString() ?? 'Adlos Desktop';
      final desktopIp = data['ip']?.toString() ?? '';
      final desktopPort = (data['port'] as num?)?.toInt() ?? defaultPort;
      final secret = data['secret']?.toString() ?? '';

      final myIp = await getLocalIpAddress() ?? '';
      debugPrint("[LocalSync] Sende Handshake an Desktop $desktopIp:$desktopPort (eigene IP: $myIp)...");

      // Smartphone sendet Handshake-Antwort an Desktop
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
      final req = await client.post(desktopIp, desktopPort, '/pair');
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({
        'phone_id': _deviceId,
        'phone_name': _deviceName,
        'phone_ip': myIp,
        'phone_port': defaultPort,
        'secret': secret,
      }));

      final res = await req.close();
      debugPrint("[LocalSync] Handshake Antwort: StatusCode ${res.statusCode}");
      if (res.statusCode == HttpStatus.ok) {
        await _savePairing(
          id: desktopId,
          name: desktopName,
          ip: desktopIp,
          port: desktopPort,
          secret: secret,
        );

        statusNotifier.value = SyncStatus.connected;
        statusMessageNotifier.value = 'Gekoppelt mit $desktopName';
        debugPrint("[LocalSync] Smartphone erfolgreich gekoppelt mit $desktopName ($desktopIp)!");
        return true;
      } else {
        final resBody = await utf8.decoder.bind(res).join();
        debugPrint("[LocalSync] Desktop antwortete mit Fehler: ${res.statusCode} - $resBody");
      }
    } catch (e, stack) {
      debugPrint("[LocalSync] Fehler beim Smartphone-Pairing: $e\n$stack");
    }
    return false;
  }

  Future<void> _savePairing({
    required String id,
    required String name,
    required String ip,
    required int port,
    required String secret,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    _pairedId = id;
    _pairedName = name;
    _pairedIp = ip;
    _pairedPort = port;
    _pairedSecret = secret;

    await prefs.setString('adlos_paired_id', id);
    await prefs.setString('adlos_paired_name', name);
    await prefs.setString('adlos_paired_ip', ip);
    await prefs.setInt('adlos_paired_port', port);
    await prefs.setString('adlos_paired_secret', secret);
  }

  Future<void> unpair() async {
    final prefs = await SharedPreferences.getInstance();
    _pairedId = null;
    _pairedName = null;
    _pairedIp = null;
    _pairedSecret = null;

    await prefs.remove('adlos_paired_id');
    await prefs.remove('adlos_paired_name');
    await prefs.remove('adlos_paired_ip');
    await prefs.remove('adlos_paired_port');
    await prefs.remove('adlos_paired_secret');
    await prefs.remove('adlos_last_phone_mod');
    _lastPhoneModTimestamp = null;

    _pollingTimer?.cancel();
    _server?.close(force: true);

    statusNotifier.value = SyncStatus.notPaired;
    statusMessageNotifier.value = 'Nicht gekoppelt';
  }

  // ==================== SMARTPHONE SERVER (HINTERGRUND) ====================

  Future<void> _startPhoneServer() async {
    try {
      await _server?.close(force: true);
      _server = await HttpServer.bind(InternetAddress.anyIPv4, defaultPort, shared: true);
      debugPrint("[LocalSync] Smartphone Sync-Server läuft auf Port $defaultPort");

      _server!.listen((HttpRequest request) async {
        final path = request.uri.path;

        // Status-Ping
        if (path == '/status' && request.method == 'GET') {
          final latestMod = await DatabaseHelper.instance.getLatestModificationTimestamp();
          request.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'status': 'ok',
              'phone_id': _deviceId,
              'phone_name': _deviceName,
              'latest_mod': latestMod,
            }));
          await request.response.close();
          return;
        }

        // Daten-Sync Abfrage durch Desktop
        if (path == '/sync' && request.method == 'GET') {
          final token = request.uri.queryParameters['token'];
          if (_pairedSecret != null && token == _pairedSecret) {
            final since = request.uri.queryParameters['since'];
            final exportData = await DatabaseHelper.instance.exportFullDatabaseJson(since: since);

            request.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write(jsonEncode(exportData));
            await request.response.close();
            debugPrint("Smartphone: Daten erfolgreich an Desktop übermittelt.");
            return;
          } else {
            request.response
              ..statusCode = HttpStatus.unauthorized
              ..write('Nicht autorisiert');
            await request.response.close();
            return;
          }
        }

        request.response
          ..statusCode = HttpStatus.notFound
          ..write('Not found');
        await request.response.close();
      });
    } catch (e) {
      debugPrint("Fehler beim Starten des Smartphone-Servers: $e");
    }
  }

  // ==================== DESKTOP POLLING LOOP (ALLE 10 SEKUNDEN) ====================

  void _startDesktopSyncLoop() {
    _pollingTimer?.cancel();
    // Sofortiger Check
    pollPhoneForUpdates();

    // Alle 10 Sekunden prüfen
    _pollingTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      pollPhoneForUpdates();
    });
  }

  Future<void> pollPhoneForUpdates({bool force = false}) async {
    if (!_isDesktop || !isPaired || _isSyncing) return;
    _isSyncing = true;

    try {
      String ip = _pairedIp!;

      // 1. Prüfe Erreichbarkeit & Status des Smartphones
      var phoneStatus = await _checkPhoneStatus(ip);

      // Falls IP gewechselt hat (DHCP): Subnetz scannen
      if (phoneStatus == null) {
        statusNotifier.value = SyncStatus.connecting;
        statusMessageNotifier.value = 'Suche Smartphone im WLAN...';
        final foundIp = await _discoverPhoneIp();
        if (foundIp != null) {
          ip = foundIp;
          _pairedIp = foundIp;
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('adlos_paired_ip', foundIp);
          phoneStatus = await _checkPhoneStatus(foundIp);
        }
      }

      if (phoneStatus == null) {
        statusNotifier.value = SyncStatus.error;
        statusMessageNotifier.value = 'Smartphone offline oder nicht im selben WLAN';
        _isSyncing = false;
        return;
      }

      final latestMod = phoneStatus['latest_mod']?.toString();
      if (!force &&
          _lastPhoneModTimestamp != null &&
          latestMod != null &&
          latestMod == _lastPhoneModTimestamp) {
        // Desktop ist bereits synchron mit dem Smartphone
        statusNotifier.value = SyncStatus.connected;
        _isSyncing = false;
        return;
      }

      // 2. Daten abrufen (Full-Sync mit automatischer Reconciliation für Löschungen)
      statusNotifier.value = SyncStatus.syncing;
      statusMessageNotifier.value = 'Synchronisiere Änderungen...';

      final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
      final uri = Uri.http('$ip:$_pairedPort', '/sync', {
        'token': _pairedSecret!,
      });

      final req = await client.getUrl(uri);
      final res = await req.close();

      if (res.statusCode == HttpStatus.ok) {
        final body = await utf8.decoder.bind(res).join();
        final data = jsonDecode(body) as Map<String, dynamic>;

        final importedCount = await DatabaseHelper.instance.importFullDatabaseJson(data);

        _lastPhoneModTimestamp = latestMod;
        final prefs = await SharedPreferences.getInstance();
        if (latestMod != null) {
          await prefs.setString('adlos_last_phone_mod', latestMod);
        }

        statusNotifier.value = SyncStatus.connected;
        final now = DateTime.now();
        final timeStr = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
        statusMessageNotifier.value = 'Aktuell (Letzter Sync: $timeStr)';

        debugPrint("Desktop Sync: $importedCount Datensätze aktualisiert/bereinigt.");
        syncEventNotifier.value++;
      } else {
        statusNotifier.value = SyncStatus.error;
        statusMessageNotifier.value = 'Sync-Fehler (Status: ${res.statusCode})';
      }
    } catch (e) {
      statusNotifier.value = SyncStatus.error;
      statusMessageNotifier.value = 'Verbindungsunterbrechung';
      debugPrint("Desktop Sync Fehler: $e");
    } finally {
      _isSyncing = false;
    }
  }

  Future<Map<String, dynamic>?> _checkPhoneStatus(String ip) async {
    try {
      final client = HttpClient()..connectionTimeout = const Duration(milliseconds: 1500);
      final req = await client.getUrl(Uri.http('$ip:$_pairedPort', '/status'));
      final res = await req.close();
      if (res.statusCode == HttpStatus.ok) {
        final body = await utf8.decoder.bind(res).join();
        final data = jsonDecode(body);
        if (data is Map && data['status'] == 'ok') {
          return Map<String, dynamic>.from(data);
        }
      }
    } catch (_) {}
    return null;
  }

  /// Automatischer Subnetz-Scan, falls der Router dem Smartphone eine neue IP zugewiesen hat
  Future<String?> _discoverPhoneIp() async {
    final localIp = await getLocalIpAddress();
    if (localIp == null) return null;

    final parts = localIp.split('.');
    if (parts.length != 4) return null;
    final subnet = '${parts[0]}.${parts[1]}.${parts[2]}';

    final futures = <Future<String?>>[];
    for (int i = 1; i <= 254; i++) {
      final targetIp = '$subnet.$i';
      futures.add(() async {
        try {
          final client = HttpClient()..connectionTimeout = const Duration(milliseconds: 600);
          final req = await client.getUrl(Uri.http('$targetIp:$_pairedPort', '/status'));
          final res = await req.close();
          if (res.statusCode == HttpStatus.ok) {
            final body = await utf8.decoder.bind(res).join();
            final data = jsonDecode(body);
            if (data is Map && data['status'] == 'ok' && data['phone_id'] == _pairedId) {
              return targetIp;
            }
          }
        } catch (_) {}
        return null;
      }());
    }

    final results = await Future.wait(futures);
    for (final ip in results) {
      if (ip != null) return ip;
    }
    return null;
  }

  String _generateSecret() {
    final rand = Random.secure();
    final bytes = List<int>.generate(24, (_) => rand.nextInt(256));
    return base64Url.encode(bytes);
  }
}
