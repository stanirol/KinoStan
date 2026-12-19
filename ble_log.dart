import 'dart:typed_data';
import 'package:flutter/foundation.dart';

enum BleLogDirection { tx, rx, info, error }

class BleLogEntry {
  const BleLogEntry(this.time, this.direction, this.message, {this.bytes});
  final DateTime time;
  final BleLogDirection direction;
  final String message;
  final Uint8List? bytes;

  String get formatted => '${time.toIso8601String().substring(11, 23)} '
      '[${direction.name.toUpperCase()}] $message${bytes == null ? '' : '  ${BleLog.toHex(bytes!)}'}';
}

class BleLog extends ChangeNotifier {
  BleLog._();
  static final BleLog instance = BleLog._();
  final List<BleLogEntry> _entries = <BleLogEntry>[];
  final int maxEntries = 1500;
  List<BleLogEntry> get entries => List.unmodifiable(_entries);
  bool paused = false;

  void add(BleLogDirection direction, String message, [List<int>? bytes]) {
    if (paused) return;
    _entries.add(BleLogEntry(DateTime.now(), direction, message,
        bytes: bytes == null ? null : Uint8List.fromList(bytes)));
    if (_entries.length > maxEntries) _entries.removeRange(0, _entries.length - maxEntries);
    notifyListeners();
  }
  void tx(String label, List<int> bytes) => add(BleLogDirection.tx, label, bytes);
  void rx(String label, List<int> bytes) => add(BleLogDirection.rx, label, bytes);
  void info(String text) => add(BleLogDirection.info, text);
  void error(String text) => add(BleLogDirection.error, text);
  void clear() { _entries.clear(); notifyListeners(); }

  static String toHex(List<int> bytes) => bytes
      .map((b) => (b & 0xff).toRadixString(16).padLeft(2, '0').toUpperCase())
      .join(' ');

  /// Accepte espaces, virgules, deux-points, tirets et préfixes 0x.
  /// Une chaîne contiguë paire (ex. F0AD01) est également acceptée.
  static Uint8List fromHex(String input) {
    var normalized = input.trim().replaceAll(RegExp(r'0x', caseSensitive: false), '');
    normalized = normalized.replaceAll(RegExp(r'[\s,:;_-]'), '');
    if (normalized.isEmpty) return Uint8List(0);
    if (!RegExp(r'^[0-9a-fA-F]+$').hasMatch(normalized) || normalized.length.isOdd) {
      throw const FormatException('Hexadécimal invalide : utilisez des octets complets.');
    }
    return Uint8List.fromList(List<int>.generate(normalized.length ~/ 2,
        (i) => int.parse(normalized.substring(i * 2, i * 2 + 2), radix: 16)));
  }
}
