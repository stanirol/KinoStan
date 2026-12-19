import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ble_log.dart';
import 'fitness_device.dart';

class FtmsRowerAdapter extends FitnessDevice {
  FtmsRowerAdapter(this.deviceId, this._service) {
    _rowerData = _find('2AD1');
    _controlPoint = _find('2AD9');
    _controlStatus = _find('2ADA');
    _trainingStatus = _find('2AD3');
    _features = _find('2ACC');
    _rangeCharacteristic = _find('2AD6');
  }
  final String deviceId;
  final BluetoothService _service;
  late final BluetoothCharacteristic? _rowerData, _controlPoint, _controlStatus,
      _trainingStatus, _features, _rangeCharacteristic;
  final BleLog _log = BleLog.instance;
  FitnessData _data = const FitnessData();
  FitnessData get data => _data;
  String get protocolName => 'FTMS • rameur';
  bool get isReady => _rowerData != null;
  ResistanceRange? resistanceRange;
  int? targetSettingFeatures;
  int? _rangeMaximumRaw;
  bool supportsResistance = false;
  bool supportsPower = false;
  ControlState controlState = ControlState.notRequested;
  int consecutiveRefusals = 0;
  int _scale = 10;
  bool _alternateScaleNext = false;
  bool _disposed = false;
  StreamSubscription<List<int>>? _dataSub, _controlSub, _statusSub, _trainingSub;
  BluetoothCharacteristic? _find(String id) {
    for (final c in _service.characteristics) {
      if (c.uuid.toString().toLowerCase().endsWith(id.toLowerCase())) return c;
    }
    return null;
  }

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    _scale = prefs.getInt('ftms_scale_$deviceId') ?? 10;
    if (_rowerData != null) {
      await _rowerData!.setNotifyValue(true);
      _dataSub = _rowerData!.onValueReceived.listen(_parseRowerData);
    }
    if (_controlPoint != null) {
      await _controlPoint!.setNotifyValue(true);
      _controlSub = _controlPoint!.onValueReceived.listen(_parseControlResponse);
    }
    if (_controlStatus != null) {
      await _controlStatus!.setNotifyValue(true);
      _statusSub = _controlStatus!.onValueReceived.listen((v) => _parseStatus('2ADA', v));
    }
    if (_trainingStatus != null) {
      await _trainingStatus!.setNotifyValue(true);
      _trainingSub = _trainingStatus!.onValueReceived.listen((v) => _parseStatus('2AD3', v));
    }
    final featureBytes = _features == null ? null : await _features!.read();
    if (featureBytes != null && featureBytes.length >= 8) {
      targetSettingFeatures = _u32(featureBytes, 4);
      supportsResistance = (targetSettingFeatures! & (1 << 2)) != 0;
      supportsPower = (targetSettingFeatures! & (1 << 3)) != 0;
      _log.info('FTMS 2ACC : fonctions de réglage 0x${targetSettingFeatures!.toRadixString(16).toUpperCase()}');
    }
    final rangeBytes = _rangeCharacteristic == null ? null : await _rangeCharacteristic!.read();
    if (rangeBytes != null && rangeBytes.length >= 6) {
      final min = _s16(rangeBytes, 0) / 10.0;
      _rangeMaximumRaw = _s16(rangeBytes, 2);
      final max = _rangeMaximumRaw! / 10.0;
      final inc = _u16(rangeBytes, 4) / 10.0;
      resistanceRange = ResistanceRange(minimum: min, maximum: max,
        increment: inc <= 0 ? 0.1 : inc, resolution: 0.1);
      _log.info('Plage FTMS 2AD6 : $min–$max, pas ${resistanceRange!.increment}');
    }
    if (_controlPoint == null) controlState = ControlState.unavailable;
    notifyListeners();
  }

  static int _u16(List<int> b, int o) => (b[o] & 0xff) | ((b[o + 1] & 0xff) << 8);
  static int _s16(List<int> b, int o) { final v = _u16(b, o); return v >= 0x8000 ? v - 0x10000 : v; }
  static int _u24(List<int> b, int o) => (b[o] & 255) | ((b[o + 1] & 255) << 8) | ((b[o + 2] & 255) << 16);
  static int _u32(List<int> b, int o) => _u16(b, o) | (_u16(b, o + 2) << 16);

  void _parseRowerData(List<int> value) {
    if (value.length < 2) return;
    final flags = _u16(value, 0);
    var i = 2;
    double? strokeRate, averageStrokeRate; int? strokeCount, distance, pace, power, energy, hr, elapsed, remaining;
    double? resistance, met;
    if ((flags & 1) == 0) {
      if (i + 3 > value.length) return;
      strokeRate = (value[i] & 255) / 2.0; i++;
      strokeCount = _u16(value, i); i += 2;
    }
    if ((flags & (1 << 1)) != 0) {
      if (i + 1 > value.length) return;
      averageStrokeRate = (value[i++] & 255) / 2.0;
    }
    if ((flags & (1 << 2)) != 0) { if (i + 3 > value.length) return; distance = _u24(value, i); i += 3; }
    if ((flags & (1 << 3)) != 0) { if (i + 2 > value.length) return; pace = _u16(value, i); i += 2; }
    if ((flags & (1 << 4)) != 0) { if (i + 2 > value.length) return; i += 2; } // allure moyenne
    if ((flags & (1 << 5)) != 0) { if (i + 2 > value.length) return; power = _s16(value, i); i += 2; }
    if ((flags & (1 << 6)) != 0) { if (i + 2 > value.length) return; i += 2; } // puissance moyenne
    if ((flags & (1 << 7)) != 0) { if (i + 2 > value.length) return; resistance = _s16(value, i).toDouble(); i += 2; }
    if ((flags & (1 << 8)) != 0) {
      if (i + 5 > value.length) return;
      energy = _u16(value, i); i += 5; // total, kcal/h, cal/min
    }
    if ((flags & (1 << 9)) != 0) { if (i + 1 > value.length) return; hr = value[i++] & 255; }
    if ((flags & (1 << 10)) != 0) { if (i + 1 > value.length) return; met = (value[i++] & 255) / 10.0; }
    if ((flags & (1 << 11)) != 0) { if (i + 2 > value.length) return; elapsed = _u16(value, i); i += 2; }
    if ((flags & (1 << 12)) != 0) { if (i + 2 > value.length) return; remaining = _u16(value, i); }
    _data = FitnessData(strokeRate: strokeRate, averageStrokeRate: averageStrokeRate, strokeCount: strokeCount,
      distanceMeters: distance, paceSecondsPer500m: pace, powerWatts: power,
      resistanceLevel: resistance, energyKcal: energy, heartRate: hr, met: met,
      elapsedSeconds: elapsed, remainingSeconds: remaining);
    _log.rx('Rameur Data 2AD1', value);
    notifyListeners();
  }

  void _parseStatus(String uuid, List<int> value) {
    _log.rx('Statut $uuid${value.isNotEmpty && value[0] == 0xff ? ' • 0xFF contrôle perdu' : ''}', value);
    if (value.isNotEmpty && value[0] == 0xff) {
      controlState = ControlState.lost;
      notifyListeners();
    }
  }
  void _parseControlResponse(List<int> value) {
    _log.rx('Control Point 2AD9 réponse', value);
    if (value.length < 3 || value[0] != 0x80) return;
    final pending = _pendingResponse;
    if (pending == null || pending.isCompleted) return;
    final success = value[2] == 0x01;
    if (success) {
      if (controlState == ControlState.requesting) controlState = ControlState.granted;
    } else {
      consecutiveRefusals++;
      _alternateScaleNext = true;
      _log.error('Commande refusée (résultat 0x${value[2].toRadixString(16)}), refus consécutifs : $consecutiveRefusals');
      if (consecutiveRefusals >= 5) controlState = ControlState.manualOnly;
    }
    pending.complete(success);
    notifyListeners();
  }

  Completer<bool>? _pendingResponse;

  Future<bool> requestControl() async {
    if (_disposed || _controlPoint == null || controlState == ControlState.manualOnly) return false;
    controlState = ControlState.requesting; notifyListeners();
    final granted = await _exchange([0x00]);
    if (!granted) {
      if (controlState != ControlState.manualOnly) controlState = ControlState.notRequested;
      notifyListeners();
      return false;
    }
    controlState = ControlState.granted;
    final started = await _exchange([0x07]);
    if (!started && controlState != ControlState.manualOnly) controlState = ControlState.notRequested;
    notifyListeners();
    return started;
  }

  Future<bool> _exchange(List<int> bytes) async {
    if (_controlPoint == null) return false;
    final waiter = Completer<bool>();
    _pendingResponse = waiter;
    _log.tx('Control Point', bytes);
    await _controlPoint!.write(bytes, withoutResponse: false);
    try { return await waiter.future.timeout(const Duration(seconds: 3)); }
    on TimeoutException { _log.error('Délai dépassé en attente de la réponse FTMS.'); return false; }
    finally { if (identical(_pendingResponse, waiter)) _pendingResponse = null; }
  }
  Future<bool> authorizeAndSet(double level) async {
    final granted = await requestControl();
    if (!granted) return false;
    return setResistance(level);
  }
  Future<bool> setResistance(double level) async {
    if (controlState != ControlState.granted || _controlPoint == null || _disposed) {
      _log.error('Commande ignorée : le contrôle FTMS n’est pas accordé.'); return false;
    }
    if (consecutiveRefusals >= 5) { controlState = ControlState.manualOnly; notifyListeners(); return false; }
    if (resistanceRange != null) level = resistanceRange!.clamp(level);
    final useRaw = (_rangeMaximumRaw == 15 || _rangeMaximumRaw == 32);
    var scale = _alternateScaleNext ? (_scale == 1 ? 10 : 1) : (useRaw ? 1 : _scale);
    var success = await _setScaled(level, scale);
    if (!success && consecutiveRefusals < 5) {
      scale = scale == 1 ? 10 : 1;
      success = await _setScaled(level, scale);
    }
    if (success) {
      _scale = scale; _alternateScaleNext = false; consecutiveRefusals = 0;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('ftms_scale_$deviceId', _scale);
    }
    notifyListeners();
    return success;
  }
  Future<bool> _setScaled(double level, int scale) async {
    final raw = (level * scale).round().clamp(-32768, 32767).toInt();
    final bytes = <int>[0x04, raw & 0xff, (raw >> 8) & 0xff];
    final ok = await _exchange(bytes);
    if (!ok && consecutiveRefusals >= 5) controlState = ControlState.manualOnly;
    return ok;
  }
  void restoreControlState(bool wasGranted) {
    if (wasGranted && controlState != ControlState.manualOnly) controlState = ControlState.notRequested;
  }
  @override Future<void> disposeAdapter() async {
    _disposed = true;
    await _dataSub?.cancel(); await _controlSub?.cancel(); await _statusSub?.cancel(); await _trainingSub?.cancel();
    super.dispose();
  }
}
