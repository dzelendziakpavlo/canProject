import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../domain/services/session_analytics.dart';
import '../../core/l10n.dart';

/// Saved hardware evidence only. Does not infer protocol subtypes from buserr.
class HardwareSessionAnalyticsPanel extends StatelessWidget {
  const HardwareSessionAnalyticsPanel({super.key, required this.data});
  final HardwareSessionAnalytics data;

  @override
  Widget build(BuildContext context) {
    final charts = [
      _HistoryChart(
        title: 'TEC / REC',
        data: data,
        unit: 'counter',
        series: [
          _Series('TEC', data.tec, AppTheme.primaryOrange),
          _Series('REC', data.rec, Colors.cyanAccent),
        ],
      ),
      _HistoryChart(
        title: 'CAN bus errors per telemetry interval',
        data: data,
        unit: 'events',
        series: [_Series('Δ buserr', data.busErrors, AppTheme.accentRed)],
      ),
      _HistoryChart(
        title: 'Received frames per second',
        data: data,
        unit: 'frames/s',
        series: [_Series('Received', data.receivedRate, AppTheme.accentGreen)],
      ),
      _HistoryChart(
        title: 'RX losses per telemetry interval',
        data: data,
        unit: 'records',
        series: [
          _Series('Δ missed', data.rxMissed, AppTheme.primaryAmber),
          _Series('Δ overrun', data.rxOverrun, Colors.purpleAccent),
        ],
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const LText(
          'Hardware session history',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        if (!data.frameHistoryComplete)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: LText(
              'Incomplete frame history: only stored frames are plotted.',
              style: TextStyle(color: AppTheme.primaryAmber),
            ),
          ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 850 ? 2 : 1;
            final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final chart in charts)
                  SizedBox(width: width, child: chart),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        _DiagnosticTimeline(data: data),
      ],
    );
  }
}

class _Series {
  const _Series(this.label, this.points, this.color);
  final String label;
  final List<HardwareHistoryPoint> points;
  final Color color;
}

class _HistoryChart extends StatelessWidget {
  const _HistoryChart({
    required this.title,
    required this.data,
    required this.series,
    required this.unit,
  });
  final String title, unit;
  final HardwareSessionAnalytics data;
  final List<_Series> series;

  @override
  Widget build(BuildContext context) {
    final hasValues = series.any((s) => s.points.any((p) => p.value != null));
    final maxY = series
        .expand((s) => s.points)
        .fold<double>(0, (v, p) => math.max(v, p.value ?? 0));
    final maxX = math.max(
      1.0,
      data.end.difference(data.start).inMilliseconds / 1000,
    );
    return _HistoryCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LText(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              for (final s in series)
                LText(
                  '${s.label}${s.points.any((p) => p.value != null) ? '' : ': N/A'}',
                  style: TextStyle(color: s.color, fontSize: 12),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 200,
            child: !hasValues
                ? const Center(child: LText('Not recorded / N/A'))
                : LineChart(
                    LineChartData(
                      minX: 0,
                      maxX: maxX,
                      minY: 0,
                      maxY: math.max(1, maxY * 1.15),
                      clipData: const FlClipData.all(),
                      gridData: FlGridData(show: true, drawVerticalLine: false),
                      borderData: FlBorderData(
                        show: true,
                        border: Border.all(color: Colors.white12),
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 42,
                            getTitlesWidget: (value, meta) => LText(
                              _number(value),
                              style: const TextStyle(fontSize: 9),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 25,
                            interval: math.max(1, maxX / 3),
                            getTitlesWidget: (value, meta) => LText(
                              '${_number(value)}s',
                              style: const TextStyle(fontSize: 9),
                            ),
                          ),
                        ),
                      ),
                      lineTouchData: LineTouchData(
                        touchTooltipData: LineTouchTooltipData(
                          // Dark, opaque background so the text is readable
                          // over the chart lines.
                          tooltipBgColor: const Color(0xF2202020),
                          tooltipRoundedRadius: 8,
                          tooltipPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          fitInsideHorizontally: true,
                          fitInsideVertically: true,
                          getTooltipItems: (spots) => spots.map((spot) {
                            final s = series[spot.barIndex];
                            final at = data.start.add(
                              Duration(milliseconds: (spot.x * 1000).round()),
                            );
                            final recorded = s.points.where(
                              (p) => p.value != null,
                            );
                            if (recorded.isEmpty) return null;
                            final point = recorded.reduce(
                              (a, b) =>
                                  a.at.difference(at).abs() <=
                                      b.at.difference(at).abs()
                                  ? a
                                  : b,
                            );
                            return LineTooltipItem(
                              '${s.label}: ${_number(point.value!)} $unit',
                              TextStyle(
                                color: s.color,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.left,
                              children: [
                                TextSpan(
                                  text:
                                      '\n${point.at.toIso8601String()}\nNode: ${point.node}'
                                      '${point.intervalStart == null ? '' : '\nFrom: ${point.intervalStart!.toIso8601String()}'}',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 10,
                                    fontWeight: FontWeight.normal,
                                  ),
                                ),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
                      lineBarsData: [
                        for (final s in series)
                          LineChartBarData(
                            spots: _spots(s.points),
                            isCurved: false,
                            color: s.color,
                            barWidth: 2,
                            dotData: FlDotData(show: s.points.length < 40),
                          ),
                      ],
                    ),
                  ),
          ),
          const SizedBox(height: 6),
          LText(
            'UTC start: ${data.start.toIso8601String()}\n'
            'Gaps = unavailable data / new baseline; counter deltas are not error rates.',
            style: const TextStyle(fontSize: 10, color: AppTheme.textMuted),
          ),
        ],
      ),
    );
  }

  List<FlSpot> _spots(List<HardwareHistoryPoint> points) {
    final spots = <FlSpot>[];
    int? lastEpoch;
    for (final p in points) {
      if (lastEpoch != null && lastEpoch != p.epoch) spots.add(FlSpot.nullSpot);
      spots.add(
        p.value == null
            ? FlSpot.nullSpot
            : FlSpot(
                p.at.difference(data.start).inMilliseconds / 1000,
                p.value!,
              ),
      );
      lastEpoch = p.epoch;
    }
    return spots;
  }

  String _number(double n) =>
      n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(2);
}

class _DiagnosticTimeline extends StatelessWidget {
  const _DiagnosticTimeline({required this.data});
  final HardwareSessionAnalytics data;
  @override
  Widget build(BuildContext context) => _HistoryCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const LText(
          'Silent / transport timeline',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const LText(
          'Recorded observations; a transport interruption does not prove a CAN fault.',
          style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 8),
        if (data.intervals.isEmpty)
          const LText('No recorded Silent / transport intervals')
        else ...[
          SizedBox(
            height: 76,
            width: double.infinity,
            child: CustomPaint(painter: _TimelinePainter(data)),
          ),
          for (final interval in data.intervals.reversed.take(8))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: LText(
                '${interval.label}\n${interval.start.toIso8601String()} → ${interval.end.toIso8601String()}\n'
                '${interval.event.evidence.name} · node: ${interval.event.data['node'] ?? 'Unknown'} · '
                '${interval.event.data['timestampSource'] ?? 'host event time / legacy source unknown'}'
                '${interval.open ? ' · end unconfirmed' : ''}${interval.clipped ? ' · clipped to time range' : ''}',
                style: const TextStyle(fontSize: 11),
              ),
            ),
          if (data.intervals.length > 8)
            LText(
              'Showing latest 8 of ${data.intervals.length} intervals; all are included in the timeline.',
            ),
        ],
      ],
    ),
  );
}

class _TimelinePainter extends CustomPainter {
  _TimelinePainter(this.data);
  final HardwareSessionAnalytics data;
  @override
  void paint(Canvas canvas, Size size) {
    final span = math.max(1, data.end.difference(data.start).inMilliseconds);
    final paint = Paint()..color = AppTheme.darkSurface;
    for (var row = 0; row < 2; row++) {
      canvas.drawRect(Rect.fromLTWH(0, row * 36, size.width, 28), paint);
    }
    for (final interval in data.intervals) {
      final silent = interval.label.startsWith('Silent');
      final left =
          interval.start.difference(data.start).inMilliseconds /
          span *
          size.width;
      final right =
          interval.end.difference(data.start).inMilliseconds /
          span *
          size.width;
      paint.color = silent ? AppTheme.accentRed : AppTheme.primaryAmber;
      canvas.drawRect(
        Rect.fromLTWH(left, silent ? 0 : 36, math.max(2, right - left), 28),
        paint,
      );
    }
    for (var row = 0; row < 2; row++) {
      final label = TextPainter(
        text: TextSpan(
          text: row == 0 ? 'Silent' : 'Transport',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            backgroundColor: Colors.black54,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width);
      label.paint(canvas, Offset(4, row * 36 + 7));
    }
  }

  @override
  bool shouldRepaint(_TimelinePainter oldDelegate) => oldDelegate.data != data;
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppTheme.darkContainer,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Colors.white12),
    ),
    child: child,
  );
}
