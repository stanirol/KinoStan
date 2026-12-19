import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ble_log.dart';
import 'domyos_bike_adapter.dart';
import 'fitness_device.dart';
import 'ftms_rower_adapter.dart';

class BleManager extends ChangeNotifier {
  BleManager._();
  static final BleManager instance = BleManager._();
  final BleLog log = BleLog.instance;
  final List<ScanResult> scanResults = <ScanResult>[];
  final Set<String> favoriteIds = <String>{};
  BluetoothDevice? device;
  FitnessDevice? fitnessDevice;
  bool scanning = false, connecting = false, connected = false, sessionActive = false;
  String? lastError;
  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<BluetoothConnectionState>? _connectionSub;
  Timer? _retryTimer;
  bool _disposed = false, _reconnecting = false, _wasControlGranted = false;
  double? _lastResistance;
  int _immediateRetries = 0;

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    favoriteIds.addAll(prefs.getStringList('ble_favorites') ?? const []);
    _scanSub ??= FlutterBluePlus.scanResults.listen(_onScanResults, onError: (Object e) {
      lastError = 'Erreur de balayage : $e'; log.error(lastError!); notifyListeners();
    });
    notifyListeners();
  }
  Future<bool> _requestPermissions() async {
    if (!Platform.isAndroid) return true; // iOS présente son dialogue Bluetooth natif.
    final statuses = await <Permission>[Permission.bluetoothScan, Permission.bluetoothConnect,
      Permission.locationWhenInUse].request();
    final scan = statuses[Permission.bluetoothScan]?.isGranted ?? true;
    final connect = statuses[Permission.bluetoothConnect]?.isGranted ?? true;
    final location = statuses[Permission.locationWhenInUse]?.isGranted ?? true;
    if (!scan || !connect || !location) {
      log.error('Autorisations Bluetooth/localisation manquantes.'); return false;
    }
    return true;
  }
  Future<void> startScan() async {
    await initialize();
    if (!await _requestPermissions()) return;
    try {
      scanResults.clear(); scanning = true; lastError = null; notifyListeners();
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 12),
        withServices: [Guid('1826')], androidUsesFineLocation: true);
      // Avec un filtre FTMS, un vélo UART peut ne pas apparaître : lance aussi un balayage général après.
    } catch (e) {
      // Certains téléphones refusent le filtre de service : balayage sans filtre.
      try { await FlutterBluePlus.startScan(timeout: const Duration(seconds: 12), androidUsesFineLocation: true); }
      catch (fallback) { scanning = false; lastError = '$e'; log.error('Balayage impossible : $fallback'); }
      notifyListeners();
    }
  }
  Future<void> scanAll() async {
    await initialize();
    if (!await _requestPermissions()) return;
    try {
      scanResults.clear(); scanning = true; notifyListeners();
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 12), androidUsesFineLocation: true);
    } catch (e) { scanning = false; lastError = '$e'; log.error('Balayage impossible : $e'); notifyListeners(); }
  }
  void _onScanResults(List<ScanResult> results) {
    for (final r in results) {
      final i = scanResults.indexWhere((e) => e.device.remoteId == r.device.remoteId);
      if (i < 0) scanResults.add(r); else scanResults[i] = r;
    }
    scanning = FlutterBluePlus.isScanningNow;
    notifyListeners();
  }
  bool isCandidate(ScanResult r) {
    final name = r.device.platformName.toLowerCase();
    final uuids = r.advertisementData.serviceUuids.map((e) => e.toString().toLowerCase());
    return name.startsWith('domyos') || uuids.any((u) => u.endsWith('1826') || u == DomyosBikeAdapter.serviceUuid);
  }
  Future<void> toggleFavorite(String id) async {
    if (!favoriteIds.add(id)) favoriteIds.remove(id);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('ble_favorites', favoriteIds.toList()); notifyListeners();
  }
  Future<void> connect(BluetoothDevice target) async {
    sessionActive = true; _retryTimer?.cancel(); _immediateRetries = 0;
    if (device != null && device!.remoteId != target.remoteId) await disconnect();
    sessionActive = true;
    await _connectAttempt(target, reconnect: false);
  }
  Future<void> _connectAttempt(BluetoothDevice target, {required bool reconnect}) async {
    if (_disposed || connecting) return;
    connecting = true; device = target; lastError = null; notifyListeners();
    try {
      if (!reconnect) {
        try { await target.connect(timeout: const Duration(seconds: 15), autoConnect: false); }
        on Object catch (e) { if (!e.toString().contains('already connected')) rethrow; }
      } else {
        try { await target.connect(timeout: const Duration(seconds: 12), autoConnect: false); }
        on Object catch (e) { if (!e.toString().contains('already connected')) rethrow; }
      }
      connected = true;
      await _connectionSub?.cancel();
      _connectionSub = target.connectionState.listen((state) {
        connected = state == BluetoothConnectionState.connected;
        if (!connected) { _disposeAdapter(); log.info('Connexion BLE interrompue.'); if (sessionActive) _scheduleReconnect(target); }
        notifyListeners();
      });
      final services = await target.discoverServices();
      final ftms = services.where((s) => s.uuid.toString().toLowerCase().endsWith('1826')).toList();
      final bike = services.where((s) => s.uuid.toString().toLowerCase() == DomyosBikeAdapter.serviceUuid).toList();
      await _disposeAdapter();
      if (ftms.isNotEmpty) {
        fitnessDevice = FtmsRowerAdapter(target.remoteId.str, ftms.first);
        await (fitnessDevice! as FtmsRowerAdapter).initialize();
      } else if (bike.isNotEmpty) {
        fitnessDevice = DomyosBikeAdapter(target.remoteId.str, bike.first);
        await (fitnessDevice! as DomyosBikeAdapter).initialize();
      } else {
        throw StateError('Aucun service FTMS (1826) ou UART Domyos reconnu.');
      }
      log.info('Connecté à ${target.platformName.isEmpty ? target.remoteId.str : target.platformName} • ${fitnessDevice!.protocolName}');
      _reconnecting = false; _immediateRetries = 0;
      if (reconnect && _wasControlGranted && fitnessDevice is FtmsRowerAdapter) {
        final rower = fitnessDevice! as FtmsRowerAdapter;
        final restored = await rower.requestControl();
        if (restored && _lastResistance != null) await rower.setResistance(_lastResistance!);
        log.info(restored ? 'Contrôle FTMS redemandé après reconnexion${_lastResistance == null ? '.' : ' ; résistance précédente restaurée.'}' : 'Contrôle FTMS à redemander manuellement après reconnexion.');
      }
      notifyListeners();
    } catch (e) {
      connected = false; lastError = '$e'; log.error('Connexion impossible : $e');
      if (!reconnect && sessionActive) _scheduleReconnect(target);
    } finally { connecting = false; notifyListeners(); }
  }
  Future<void> authorizeControl() async {
    if (!connected || fitnessDevice is! FtmsRowerAdapter) return;
    final adapter = fitnessDevice! as FtmsRowerAdapter;
    _wasControlGranted = adapter.controlState == ControlState.granted;
    final result = await adapter.requestControl();
    _wasControlGranted = result;
    if (result) log.info('Contrôle FTMS autorisé par l’utilisateur.');
  }
  Future<bool> setResistance(double level) async {
    if (!connected || fitnessDevice == null) { log.error('Commande ignorée : appareil déconnecté.'); return false; }
    _lastResistance = level;
    if (fitnessDevice is FtmsRowerAdapter) {
      final a = fitnessDevice! as FtmsRowerAdapter;
      if (a.controlState != ControlState.granted) { log.error('Commande ignorée : appuyez d’abord sur « Autoriser le contrôle ».'); return false; }
      return a.setResistance(level);
    }
    if (fitnessDevice is DomyosBikeAdapter) return (fitnessDevice! as DomyosBikeAdapter).setResistance(level);
    return false;
  }
  void _scheduleReconnect(BluetoothDevice target) {
    if (!sessionActive || _reconnecting || _disposed) return;
    _reconnecting = true;
    _retryTimer?.cancel();
    Future<void> attempt() async {
      if (!sessionActive || _disposed) { _reconnecting = false; return; }
      if (connected || connecting) { _reconnecting = false; return; }
      if (_immediateRetries >= 3) {
        log.info('Nouvelle série de reconnexion dans 15 s.');
        _reconnecting = false;
        _retryTimer = Timer(const Duration(seconds: 15), () {
          if (!sessionActive || connected) return;
          _immediateRetries = 0;
          _scheduleReconnect(target);
        });
        return;
      }
      _immediateRetries++;
      log.info('Reconnexion immédiate $_immediateRetries/3…');
      _reconnecting = false;
      await _connectAttempt(target, reconnect: true);
      if (!connected && sessionActive) {
        _reconnecting = true;
        _retryTimer = Timer(const Duration(milliseconds: 300), attempt);
      }
    }
    _retryTimer = Timer(const Duration(milliseconds: 300), attempt);
  }
  Future<void> disconnect() async {
    sessionActive = false; _retryTimer?.cancel(); _reconnecting = false; _immediateRetries = 0;
    await _disposeAdapter(); await _connectionSub?.cancel(); _connectionSub = null;
    final current = device; device = null; connected = false;
    if (current != null) { try { await current.disconnect(); } catch (_) {} }
    notifyListeners();
  }
  Future<void> _disposeAdapter() async {
    final old = fitnessDevice; fitnessDevice = null;
    if (old is FtmsRowerAdapter) _wasControlGranted = old.controlState == ControlState.granted || _wasControlGranted;
    await old?.disposeAdapter();
  }
  @override void dispose() {
    _disposed = true; sessionActive = false; _retryTimer?.cancel();
    _scanSub?.cancel(); _connectionSub?.cancel(); _disposeAdapter(); super.dispose();
  }
}
