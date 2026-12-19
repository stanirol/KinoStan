import 'package:flutter/foundation.dart';

@immutable
class FitnessData {
  const FitnessData({this.strokeRate, this.averageStrokeRate, this.strokeCount, this.distanceMeters,
    this.paceSecondsPer500m, this.powerWatts, this.resistanceLevel,
    this.energyKcal, this.heartRate, this.met, this.elapsedSeconds,
    this.remainingSeconds, this.speedKmh, this.cadenceRpm});
  final double? strokeRate;
  final double? averageStrokeRate;
  final int? strokeCount;
  final int? distanceMeters;
  final int? paceSecondsPer500m;
  final int? powerWatts;
  final double? resistanceLevel;
  final int? energyKcal;
  final int? heartRate;
  final double? met;
  final int? elapsedSeconds;
  final int? remainingSeconds;
  final double? speedKmh;
  final int? cadenceRpm;
}

@immutable
class ResistanceRange {
  const ResistanceRange({required this.minimum, required this.maximum,
    required this.increment, this.resolution = 0.1});
  final double minimum, maximum, increment, resolution;
  double clamp(double value) => value.clamp(minimum, maximum).toDouble();
}

enum ControlState { unavailable, notRequested, requesting, granted, lost, manualOnly }

abstract class FitnessDevice extends ChangeNotifier {
  FitnessData get data;
  String get protocolName;
  bool get isReady;
  Future<void> disposeAdapter();
}
