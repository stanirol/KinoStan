import 'dart:async';
import 'dart:convert';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ble_log.dart';
import 'fitness_device.dart';

class BikeConfig {
  BikeConfig({this.resistanceTemplate = 'F0 AD {R}', this.rxIndices = const {},
    this.initFrames = const [], this.keepAliveFrame = ''});
  String resistanceTemplate;
  Map<String, int> rxIndices;
  List<String> initFrames;
  String keepAliveFrame;
  Map<String, dynamic> toJson() => {'resistanceTemplate': resistanceTemplate,
    'rxIndices': rxIndices, 'initFrames': initFrames, 'keepAliveFrame': keepAliveFrame};
  factory BikeConfig.fromJson(Map<String, dynamic> json) => BikeConfig(
    resistanceTemplate: json['resistanceTemplate'] as String? ?? 'F0 AD {R}',
    rxIndices: (json['rxIndices'] as Map?)?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())) ?? const {},
    initFrames: (json['initFrames'] as List?)?.map((e) => e.toString()).toList() ?? const [],
    keepAliveFrame: json['keepAliveFrame'] as String? ?? '',
  );
}

class DomyosBikeAdapter extends FitnessDevice {
  DomyosBikeAdapter(this.deviceId, this._service) {
    _write = _find('49535343-8841-43F4-A8D4-ECBE34729BB3');
    _notify = _find('49535343-1E4D-4BD9-BA61-23C647249616');
  }
  static const String serviceUuid = '49535343-fe7d-4ae5-8fa9-9fafd205e455';
  final String deviceId;
  final BluetoothService _service;
  late final BluetoothCharacteristic? _write, _notify;
  final BleLog _log = BleLog.instance;
  FitnessData _data = const FitnessData();
  FitnessData get data => _data;
  String get protocolName => 'Domyos • UART (à vérifier)';
  bool get isReady => _write != null && _notify != null;
  BikeConfig config = BikeConfig();
  StreamSubscription<List<int>>? _notifySub;
  Timer? _keepAlive;
  bool _disposed = false;
  BluetoothCharacteristic? _find(String id) {
    for (final characteristic in _service.characteristics) {
      if (characteristic.uuid.toString().toLowerCase() == id.toLowerCase()) return characteristic;
    }
    return null;
  }

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('bike_config_$deviceId');
    if (saved != null) {
      try { config = BikeConfig.fromJson(jsonDecode(saved) as Map<String, dynamic>); }
      catch (_) { _log.error('Configuration vélo invalide : valeurs prudentes chargées.'); }
    }
    if (_notify != null) {
      await _notify!.setNotifyValue(true);
      _notifySub = _notify!.onValueReceived.listen(_onData);
    }
    for (final frame in config.initFrames) {
      try { await sendHex(frame, includeChecksum: true); }
      catch (e) { _log.error('Trame d’initialisation invalide : $e'); }
    }
    if (config.keepAliveFrame.trim().isNotEmpty) {
      _keepAlive = Timer.periodic(const Duration(seconds: 5), (_) {
        if (!_disposed) sendHex(config.keepAliveFrame, includeChecksum: true);
      });
    }
    _log.info('UART vélo : commandes/trames à vérifier sur matériel réel.');
  }
  Future<void> saveConfig() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('bike_config_$deviceId', jsonEncode(config.toJson()));
    _log.info('Configuration vélo enregistrée pour $deviceId.');
  }
  Future<void> sendHex(String hex, {bool includeChecksum = false}) async {
    if (_write == null || _disposed) { _log.error('Émission ignorée : vélo non connecté.'); return; }
    final frame = BleLog.fromHex(hex);
    final output = includeChecksum ? withChecksum(frame) : frame;
    _log.tx('UART vélo', output);
    await _write!.write(output, withoutResponse: _write!.properties.writeWithoutResponse && !_write!.properties.write);
  }
  static List<int> withChecksum(List<int> frame) {
    if (frame.isEmpty) return frame;
    final sum = frame.fold<int>(0, (sum, value) => (sum + value) & 0xff);
    return <int>[...frame, sum];
  }
  Future<bool> setResistance(double value) async {
    if (_write == null || _disposed) { _log.error('Commande ignorée : vélo déconnecté.'); return false; }
    final byte = value.round().clamp(0, 255).toInt().toRadixString(16).padLeft(2, '0').toUpperCase();
    final frame = config.resistanceTemplate.replaceAll('{R}', byte);
    await sendHex(frame, includeChecksum: true);
    return true;
  }
  void _onData(List<int> value) {
    _log.rx('UART vélo • indices à vérifier', value);
    double? speed; int? cadence, hr, distance, resistance;
    int? read(String key) {
      final index = config.rxIndices[key];
      if (index == null || index < 0 || index >= value.length) return null;
      return value[index] & 0xff;
    }
    final s = read('speed'); if (s != null) speed = s / 10.0;
    cadence = read('cadence'); hr = read('heartRate'); distance = read('distance'); resistance = read('resistance');
    _data = FitnessData(speedKmh: speed, cadenceRpm: cadence,
      heartRate: hr, distanceMeters: distance, resistanceLevel: resistance?.toDouble());
    notifyListeners();
  }
  @override Future<void> disposeAdapter() async {
    _disposed = true; _keepAlive?.cancel(); await _notifySub?.cancel(); super.dispose();
  }
}
