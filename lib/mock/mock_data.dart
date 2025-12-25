class VibrationSample {
  const VibrationSample({required this.timestamp, required this.magnitude});

  final DateTime timestamp;
  final double magnitude;
}

class SeismicDailySummary {
  const SeismicDailySummary({
    required this.date,
    required this.peakMagnitude,
    required this.averageMagnitude,
    required this.lowMagnitude,
  });

  final DateTime date;
  final double peakMagnitude;
  final double averageMagnitude;
  final double lowMagnitude;
}

class SeismicMockData {
  const SeismicMockData({
    required this.sensorName,
    required this.sensorModel,
    required this.lastAlert,
    required this.lastAlertMagnitude,
    required this.threshold,
    required this.currentMagnitude,
    required this.maximumMagnitude,
    required this.averageMagnitude,
    required this.alertCountRecent,
    required this.alertCountToday,
    required this.samples,
    required this.summary,
  });

  final String sensorName;
  final String sensorModel;
  final DateTime lastAlert;
  final double lastAlertMagnitude;
  final double threshold;
  final double currentMagnitude;
  final double maximumMagnitude;
  final double averageMagnitude;
  final int alertCountRecent;
  final int alertCountToday;
  final List<VibrationSample> samples;
  final SeismicDailySummary summary;
}

class MockDataSource {
  static SeismicMockData dashboard() {
    final now = DateTime.now();
    final magnitudes = <double>[
      0.11,
      0.18,
      0.43,
      0.91,
      2.10,
      3.10,
      3.47,
      1.80,
      0.95,
      0.48,
      0.33,
      0.20,
      2.20,
      3.05,
      0.55,
      0.15,
      0.09,
      0.45,
      0.88,
      1.45,
      1.78,
      0.90,
      0.70,
      0.30,
      0.25,
      0.22,
      0.18,
      1.40,
      0.40,
      0.15,
    ];

    final samples = List.generate(
      magnitudes.length,
      (index) => VibrationSample(
        timestamp: now.subtract(Duration(seconds: magnitudes.length - index)),
        magnitude: magnitudes[index],
      ),
    );

    return SeismicMockData(
      sensorName: 'Seismic Monitor',
      sensorModel: 'ADXL335 Tri-Axial Accelerometer',
      lastAlert: now.subtract(const Duration(minutes: 1, seconds: 14)),
      lastAlertMagnitude: 3.47,
      threshold: 2.5,
      currentMagnitude: magnitudes.last,
      maximumMagnitude: magnitudes.reduce((a, b) => a > b ? a : b),
      averageMagnitude:
          magnitudes.reduce((a, b) => a + b) / magnitudes.length,
      alertCountRecent: 18,
      alertCountToday: 18,
      samples: samples,
      summary: SeismicDailySummary(
        date: DateTime(now.year, now.month, now.day),
        peakMagnitude: 3.47,
        averageMagnitude: 0.355,
        lowMagnitude: magnitudes.reduce((a, b) => a < b ? a : b),
      ),
    );
  }
}
