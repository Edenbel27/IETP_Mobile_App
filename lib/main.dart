import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'mock/mock_data.dart';


enum DataSource { mock, live }

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Seismic Monitor',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF6D4BFF),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF4F6FB),
        textTheme: ThemeData.light().textTheme.apply(
              fontFamily: 'Roboto',
              bodyColor: const Color(0xFF1C1F26),
              displayColor: const Color(0xFF1C1F26),
            ),
      ),
      home: const SplashScreen(),
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 3), () {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (context) => const SeismicDashboardPage()),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF6D4BFF),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.ssid_chart, color: Colors.white, size: 80),
            const SizedBox(height: 24),
            const Text(
              'Seismic Monitor',
              style: TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Low-Cost Seismometer System',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SeismicDashboardPage extends StatefulWidget {
  const SeismicDashboardPage({super.key});

  @override
  State<SeismicDashboardPage> createState() => _SeismicDashboardPageState();
}

class _SeismicDashboardPageState extends State<SeismicDashboardPage> {
  late SeismicMockData data;
  late double threshold;
  late List<VibrationSample> samples;
  late double currentMagnitude;
  late double maximumMagnitude;
  late double averageMagnitude;
  late double lowMagnitude;
  late int alertCountRecent;
  late int alertCountToday;
  late DateTime lastAlert;
  late double lastAlertMagnitude;

  Timer? _ticker;
  final Random _rng = Random();
  Timer? _statusTimer;
  String _lastLiveError = '';

  // ESP32 AP IP (default softAP is usually 192.168.4.1). Change if you use STA mode.
  static const String _espBaseUrl = 'http://192.168.4.1';

  DataSource dataSource = DataSource.mock;

  bool get isLiveConnected =>
      dataSource == DataSource.live && _statusTimer != null && _lastLiveError.isEmpty;

  Color get primary => const Color(0xFF6D4BFF);
  Color get danger => const Color(0xFFFF4D67);
  Color get success => const Color(0xFF12B76A);
  Color get warning => const Color(0xFFFFB020);

  @override
  void initState() {
    super.initState();
    _loadMockDataset();
    _startMockTicker();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _statusTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showAlert = currentMagnitude >= threshold || lastAlertMagnitude >= threshold;
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _dataSourceToggle(),
              const SizedBox(height: 12),
              _headerCard(),
              const SizedBox(height: 12),
              if (showAlert) ...[
                _alertBanner(),
                const SizedBox(height: 12),
              ],
              _thresholdCard(),
              const SizedBox(height: 12),
              _currentMagnitudeCard(),
              const SizedBox(height: 12),
              _statRow(),
              const SizedBox(height: 12),
              _realTimeChart(),
              const SizedBox(height: 12),
              _summaryCard(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _headerCard() {
    final statusLabel = dataSource == DataSource.mock
        ? 'Mock'
        : (isLiveConnected
            ? 'Live'
            : (_lastLiveError.isEmpty ? 'Connecting' : 'Retrying'));
    final statusColor = dataSource == DataSource.mock
        ? primary
        : (isLiveConnected
            ? success
            : (_lastLiveError.isEmpty ? warning : danger));

    return _seismicCard(
      gradient: const LinearGradient(
        colors: [Color(0xFF6D4BFF), Color(0xFF8E5DFF)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.ssid_chart, color: Colors.white, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data.sensorName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  data.sensorModel,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.access_time, color: Colors.white70, size: 14),
                    const SizedBox(width: 4),
                    Text(
                      'Last alert ${_formatTime(lastAlert)}',
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),
          _statusPill(label: statusLabel, color: statusColor),
        ],
      ),
    );
  }

  Widget _alertBanner() {
    return _seismicCard(
      color: danger.withValues(alpha: 0.12),
      borderColor: danger.withValues(alpha: 0.25),
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, color: danger, size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Threshold Exceeded',
                  style: TextStyle(
                    color: danger,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Magnitude ${lastAlertMagnitude.toStringAsFixed(3)} g at ${_formatTime(lastAlert)}',
                  style: TextStyle(
                    color: danger.withValues(alpha: 0.9),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _statusPill(label: 'Recent alert', color: danger),
                    const SizedBox(width: 8),
                    Text(
                      'Current threshold ${threshold.toStringAsFixed(1)} g',
                      style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _thresholdCard() {
    return _seismicCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.tune, color: Color(0xFF2B2F38)),
              const SizedBox(width: 8),
              const Text(
                'Alert Threshold Configuration',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Text('${threshold.toStringAsFixed(1)} g',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF2B2F38),
                  )),
            ],
          ),
          const SizedBox(height: 8),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: primary,
              inactiveTrackColor: primary.withValues(alpha: 0.15),
              thumbColor: primary,
              overlayColor: primary.withValues(alpha: 0.1),
            ),
            child: Slider(
              value: threshold,
              min: 0.1,
              max: 20.0,
              divisions: 199, // 0.1g steps
              label: '${threshold.toStringAsFixed(1)} g',
              onChanged: (value) {
                setState(() {
                  threshold = double.parse(value.toStringAsFixed(1));
                  _recomputeStats(DateTime.now());
                });
                if (dataSource == DataSource.live) {
                  _pushThresholdToEsp(threshold);
                }
              },
            ),
          ),
          Text(
            'Alerts trigger when vibration magnitude exceeds this threshold value.',
            style: TextStyle(color: Colors.grey.shade700, fontSize: 12.5),
          ),
        ],
      ),
    );
  }

  Widget _currentMagnitudeCard() {
    final isAboveThreshold = currentMagnitude >= threshold;
    final stateColor = isAboveThreshold ? danger : success;
    final stateLabel = isAboveThreshold ? 'Alert' : 'Normal';

    return _seismicCard(
      gradient: const LinearGradient(
        colors: [Color(0xFF2E5BFF), Color(0xFF944EFF)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Current Magnitude',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              _statusPill(label: stateLabel, color: stateColor.withValues(alpha: 0.9)),
              const Spacer(),
              Text(
                'Threshold: ${threshold.toStringAsFixed(1)} g',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            currentMagnitude.toStringAsFixed(3),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 42,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.gps_fixed, color: Colors.white.withValues(alpha: 0.9), size: 16),
              const SizedBox(width: 6),
              Text(
                'Measured in g-force',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statRow() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          SizedBox(
            width: 160,
            child: _statCard(
              label: 'Maximum',
              value: maximumMagnitude,
              subtitle: 'last 30s',
              color: warning,
              icon: Icons.area_chart,
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 160,
            child: _statCard(
              label: 'Average',
              value: averageMagnitude,
              subtitle: 'last 30s',
              color: success,
              icon: Icons.trending_down,
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 160,
            child: _statCard(
              label: 'Alert Count',
              value: alertCountToday.toDouble(),
              subtitle: 'today | recent: $alertCountRecent',
              color: danger,
              icon: Icons.notification_important,
              isInteger: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _realTimeChart() {
    final spots = _buildSpots();
    final maxY = _maxMagnitude(spots);
    return _seismicCard(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.show_chart, color: Color(0xFF2B2F38)),
              const SizedBox(width: 8),
              const Text(
                'Real-Time Vibration',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              _statusPill(label: 'Last 35 min', color: primary),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Live seismic activity (g)',
            style: TextStyle(color: Colors.grey.shade700, fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 240,
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: spots.isEmpty ? 1 : spots.last.x,
                minY: 0,
                maxY: maxY,
                lineTouchData: LineTouchData(
                  handleBuiltInTouches: true,
                  touchTooltipData: LineTouchTooltipData(
                    tooltipRoundedRadius: 10,
                    tooltipPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((spot) {
                        // Hide tooltips for the threshold line.
                        if (spot.barIndex == 1) return null;
                        final value = spot.y.toStringAsFixed(3);
                        final time = '${spot.x.toStringAsFixed(0)}s';
                        return LineTooltipItem(
                          '$value g\n$time',
                          TextStyle(
                            color: Colors.black87,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        );
                      }).toList();
                    },
                  ),
                ),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: (maxY / 4).clamp(0.2, 2.0),
                  getDrawingHorizontalLine: (value) => FlLine(
                    color: Colors.grey.shade300,
                    strokeWidth: 0.8,
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: (maxY / 4).clamp(0.2, 2.0),
                      reservedSize: 40,
                      getTitlesWidget: (value, meta) => Text(
                        value.toStringAsFixed(1),
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 32,
                      interval: (spots.length / 4).clamp(1, 8).toDouble(),
                      getTitlesWidget: (value, meta) => Text(
                        '${value.toInt()}s',
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
                      ),
                    ),
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    curveSmoothness: 0.12, // gentle smoothing without exaggerated arcs
                    barWidth: 3,
                    color: primary,
                    belowBarData: BarAreaData(
                      show: true,
                      color: primary.withValues(alpha: 0.18),
                    ),
                    // Show a dot when there's only a single point so it's visible.
                    dotData: FlDotData(show: spots.length <= 1),
                  ),
                  LineChartBarData(
                    spots: [
                      FlSpot(0, threshold),
                      FlSpot(spots.isEmpty ? 1 : spots.last.x, threshold),
                    ],
                    isCurved: false,
                    color: danger,
                    barWidth: 1.5,
                    dashArray: [8, 6],
                    dotData: FlDotData(show: false),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryCard() {
    final peak = maximumMagnitude;
    final avg = averageMagnitude;
    final low = lowMagnitude;

    return _seismicCard(
      gradient: const LinearGradient(
        colors: [Color(0xFF6D4BFF), Color(0xFFFF3F72)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.description, color: Colors.white),
              const SizedBox(width: 8),
              const Text(
                "Today's Summary Report",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              _statusPill(
                label: dataSource == DataSource.live
                    ? (isLiveConnected ? 'Live' : 'Connecting')
                    : 'Mock',
                color: dataSource == DataSource.live
                    ? (isLiveConnected ? success : warning)
                    : primary,
              ),
            ],
          ),
          const SizedBox(height: 10),
          _summaryItem(
            label: 'Date',
            value: _formatDate(data.summary.date),
            icon: Icons.calendar_today,
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                SizedBox(
                  width: 120,
                  child: _summaryItem(
                    label: 'Peak Magnitude',
                    value: peak.toStringAsFixed(3),
                    icon: Icons.ssid_chart,
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 120,
                  child: _summaryItem(
                    label: 'Avg Magnitude',
                    value: avg.toStringAsFixed(3),
                    icon: Icons.analytics_outlined,
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 120,
                  child: _summaryItem(
                    label: 'Low Magnitude',
                    value: low.toStringAsFixed(3),
                    icon: Icons.trending_down,
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 120,
                  child: _summaryItem(
                    label: 'Alerts Today',
                    value: alertCountToday.toString(),
                    icon: Icons.notification_important,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Low-Cost Seismometer System',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            'Addis Ababa Science and Technology University\nIntegrated Engineering Team Project (IETP 4115)',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _statCard({
    required String label,
    required double value,
    required String subtitle,
    required Color color,
    required IconData icon,
    bool isInteger = false,
  }) {
    return _seismicCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isInteger ? value.toInt().toString() : value.toStringAsFixed(3),
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _summaryItem({
    required String label,
    required String value,
    required IconData icon,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: Colors.white70, size: 16),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
      ],
    );
  }

  Widget _statusPill({required String label, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _dataSourceToggle() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: const [
            Icon(Icons.wifi_tethering, color: Color(0xFF2B2F38)),
            SizedBox(width: 8),
            Text(
              'Data Source',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        SegmentedButton<DataSource>(
          segments: const [
            ButtonSegment(value: DataSource.mock, label: Text('Mock')),
            ButtonSegment(value: DataSource.live, label: Text('Live')),
          ],
          selected: {dataSource},
          onSelectionChanged: (selection) {
            final chosen = selection.first;
            if (chosen == dataSource) return;
            setState(() {
              dataSource = chosen;
            });
            _switchSource(chosen);
          },
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
        ),
      ],
    );
  }

  Widget _seismicCard({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(12),
    Color? color,
    Color? borderColor,
    Gradient? gradient,
  }) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: gradient,
        color: gradient == null ? color ?? Colors.white : null,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: borderColor ?? Colors.transparent,
          width: borderColor == null ? 0 : 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  void _startMockTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), _onMockTick);
  }

  void _onMockTick(Timer timer) {
    final now = DateTime.now();
    _ingestSample(
      VibrationSample(timestamp: now, magnitude: _nextMagnitude()),
      now,
    );
  }

  double _nextMagnitude() {
    // Bias toward small jitters with occasional spikes to feel live.
    final spikeChance = _rng.nextDouble();
    if (spikeChance < 0.15) {
      return 4.0 + _rng.nextDouble() * 16.0; // 4.0 - 20.0g spikes
    }
    return 0.02 + _rng.nextDouble() * 4.0; // 0.02 - 4.02g ambient
  }

  void _recomputeStats(DateTime now) {
    if (samples.isEmpty) {
      maximumMagnitude = 0;
      averageMagnitude = 0;
      alertCountRecent = 0;
      return;
    }

    final windowStart = now.subtract(const Duration(minutes: 35));
    final recent = samples.where((s) => s.timestamp.isAfter(windowStart)).toList();
    final magnitudes = recent.isEmpty ? samples : recent;

    maximumMagnitude = magnitudes.map((s) => s.magnitude).reduce(max);
    averageMagnitude = magnitudes
            .map((s) => s.magnitude)
            .fold<double>(0, (sum, m) => sum + m) /
        magnitudes.length;
    lowMagnitude = magnitudes.map((s) => s.magnitude).reduce(min);
    alertCountRecent = recent
        .where((s) => s.magnitude >= threshold)
        .length;
  }

  Future<void> _fetchEspStatus() async {
    try {
      final res = await http
          .get(Uri.parse('$_espBaseUrl/status'))
          .timeout(const Duration(seconds: 3));

      if (res.statusCode != 200) {
        _recordLiveError('HTTP ${res.statusCode}');
        return;
      }

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final maxMag = (body['maxMag'] as num?)?.toDouble() ?? 0.0;
      final rawAlert = body['alertActive'];
      final alertActive = rawAlert == true || rawAlert == 'true';
      final deviceThreshold = (body['threshold'] as num?)?.toDouble();
      final now = DateTime.now();

      _ingestSample(
        VibrationSample(timestamp: now, magnitude: maxMag),
        now,
      );

      if (deviceThreshold != null && (deviceThreshold - threshold).abs() > 1e-6) {
        setState(() {
          threshold = deviceThreshold;
        });
      }

      if (alertActive && maxMag < threshold) {
        setState(() {
          lastAlert = now;
          lastAlertMagnitude = max(threshold, maxMag);
        });
      }

      if (_lastLiveError.isNotEmpty) {
        setState(() => _lastLiveError = '');
      }
    } catch (e) {
      _recordLiveError(e.toString());
    }
  }

  void _recordLiveError(String message) {
    if (_lastLiveError == message) return;
    setState(() {
      _lastLiveError = message;
    });
    _showToast('ESP status: $message');
  }

  Future<void> _pushThresholdToEsp(double value) async {
    try {
      final uri = Uri.parse('$_espBaseUrl/set_threshold?g=${value.toStringAsFixed(2)}');
      final res = await http.get(uri).timeout(const Duration(seconds: 3));
      if (res.statusCode != 200) {
        _showToast('Set threshold failed: ${res.statusCode}');
      }
    } catch (e) {
      _showToast('Set threshold error: $e');
    }
  }

  Future<void> _switchSource(DataSource source) async {
    if (source == DataSource.mock) {
      await _stopLive();
      _loadMockDataset();
      _startMockTicker();
      return;
    }
    await _startLive();
  }

  Future<void> _startLive() async {
    _ticker?.cancel();
    _statusTimer?.cancel();
    _resetLiveMetrics();
    _lastLiveError = '';

    _statusTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _fetchEspStatus(),
    );
  }

  Future<void> _stopLive() async {
    _statusTimer?.cancel();
    _statusTimer = null;
    _lastLiveError = '';
  }

  void _ingestSample(VibrationSample sample, DateTime now) {
    final updated = [...samples, sample];
    final windowStart = now.subtract(const Duration(minutes: 35));
    final windowed = updated.where((s) => s.timestamp.isAfter(windowStart)).toList();
    final newAlertCountToday = alertCountToday + (sample.magnitude >= threshold ? 1 : 0);

    setState(() {
      samples = windowed;
      currentMagnitude = sample.magnitude;
      alertCountToday = newAlertCountToday;
      if (sample.magnitude >= threshold) {
        lastAlert = sample.timestamp;
        lastAlertMagnitude = sample.magnitude;
      }
      _recomputeStats(now);
    });
  }

  void _resetLiveMetrics() {
    setState(() {
      samples = [];
      currentMagnitude = 0;
      maximumMagnitude = 0;
      averageMagnitude = 0;
      lowMagnitude = 0;
      alertCountRecent = 0;
      alertCountToday = 0;
      lastAlert = DateTime.now();
      lastAlertMagnitude = 0;
    });
  }

  void _loadMockDataset() {
    data = MockDataSource.dashboard();
    threshold = data.threshold;
    samples = List.of(data.samples);
    currentMagnitude = samples.isNotEmpty ? samples.last.magnitude : 0;
    maximumMagnitude = samples.isNotEmpty
        ? samples.map((s) => s.magnitude).reduce(max)
        : 0;
    averageMagnitude = samples.isNotEmpty
        ? samples.map((s) => s.magnitude).reduce((a, b) => a + b) /
            samples.length
        : 0;
    lowMagnitude = samples.isNotEmpty
      ? samples.map((s) => s.magnitude).reduce(min)
      : 0;
    alertCountToday = data.alertCountToday;
    lastAlert = data.lastAlert;
    lastAlertMagnitude = data.lastAlertMagnitude;
    _recomputeStats(DateTime.now());
  }

  void _showToast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  List<FlSpot> _buildSpots() {
    final ordered = [...samples]
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    if (ordered.isEmpty) return [];
    final start = ordered.first.timestamp;
    return ordered
        .map((sample) => FlSpot(
              sample.timestamp.difference(start).inSeconds.toDouble(),
              sample.magnitude,
            ))
        .toList();
  }

  double _maxMagnitude(List<FlSpot> spots) {
    if (spots.isEmpty) return (threshold + 1).clamp(1.0, 22.0);
    final maxSpot = spots.reduce((a, b) => a.y > b.y ? a : b);
    final ceiling = max(maxSpot.y + 0.8, threshold + 0.8).clamp(1.0, 22.0);
    return ceiling;
  }

  String _formatTime(DateTime time) {
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final minute = time.minute.toString().padLeft(2, '0');
    final second = time.second.toString().padLeft(2, '0');
    final period = time.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute:$second $period';
  }

  String _formatDate(DateTime date) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final day = date.day.toString().padLeft(2, '0');
    return '${months[date.month - 1]} $day, ${date.year}';
  }
}
