import '../services/recorded_frame_errors.dart';

import '../detection/can_error_checker.dart';
import '../models/can_frame.dart';
import '../models/can_session.dart';
import '../models/can_stats.dart';
import '../models/can_session_event.dart';
import 'telemetry_diagnostics.dart';

/// Helpers and models to compute extended analytics for a saved session
class SessionAnalyticsData {
  final CanSession session;
  final HardwareSessionAnalytics? hardware;
  final Map<CanErrorType, int> errorStats;
  final List<TimeBucketPoint> errorsOverTime;
  final List<RatioBucketPoint> bitErrorRatioOverTime;
  final HeatmapData heatmap;
  final List<IdErrorStat> errorsPerId; // sorted desc by percent
  final List<String> recommendations;

  SessionAnalyticsData({
    required this.session,
    required this.hardware,
    required this.errorStats,
    required this.errorsOverTime,
    required this.bitErrorRatioOverTime,
    required this.heatmap,
    required this.errorsPerId,
    required this.recommendations,
  });
}

class TimeBucketPoint {
  final DateTime bucketStart;
  final int count;
  TimeBucketPoint(this.bucketStart, this.count);
}

class RatioBucketPoint {
  final DateTime bucketStart;
  final double ratio; // 0..1
  RatioBucketPoint(this.bucketStart, this.ratio);
}

class HeatmapData {
  // hour -> list of 6 buckets (10-min segments)
  final Map<int, List<int>> matrix;
  final int maxCount;
  HeatmapData(this.matrix, this.maxCount);
}

class IdErrorStat {
  final int id;
  final int totalFrames;
  final int errorFrames;
  double get percent =>
      totalFrames == 0 ? 0.0 : (errorFrames / totalFrames) * 100.0;
  IdErrorStat({
    required this.id,
    required this.totalFrames,
    required this.errorFrames,
  });
}

class SessionAnalyticsBuilder {
  final _checker = CanErrorChecker();

  SessionAnalyticsData build(
    CanSession original, {
    SessionAnalyticsFilter filter = const SessionAnalyticsFilter(),
  }) {
    final session = filter.apply(original);
    final frames = List<CanFrame>.from(session.frames);
    // Only recorded evidence; opening Analytics must never generate new errors.
    final errorStats = recordedErrorStatistics(frames);

    final errorsOverTime = _buildErrorsOverTime(frames);
    final bitErrorRatio = _buildBitErrorRatioOverTime(frames);
    final heatmap = _buildHeatmap(frames);
    final perId = _buildErrorsPerId(frames);
    final recs = _checker.getRecommendations(errorStats, session.totalFrames);

    perId.sort((a, b) => b.percent.compareTo(a.percent));

    return SessionAnalyticsData(
      session: session,
      hardware: HardwareSessionAnalytics.isHardware(original)
          ? HardwareSessionAnalytics.build(original, session, filter)
          : null,
      errorStats: errorStats,
      errorsOverTime: errorsOverTime,
      bitErrorRatioOverTime: bitErrorRatio,
      heatmap: heatmap,
      errorsPerId: perId.take(20).toList(),
      recommendations: recs,
    );
  }

  List<TimeBucketPoint> _buildErrorsOverTime(List<CanFrame> frames) {
    if (frames.isEmpty) return [];
    // Choose bucket size: for short sessions use seconds, otherwise minutes
    frames.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    final start = frames.first.timestamp;
    final end = frames.last.timestamp;
    final totalSeconds = end.difference(start).inSeconds.clamp(1, 1 << 31);
    final useSeconds = totalSeconds <= 180; // <= 3 minutes → second buckets
    final bucketDuration = Duration(seconds: useSeconds ? 1 : 60);
    final buckets = <DateTime, int>{};

    for (final f in frames) {
      final key = _bucketKey(f.timestamp, bucketDuration);
      final hasErr = recordedFrameErrors(f).isNotEmpty;
      if (hasErr) {
        buckets[key] = (buckets[key] ?? 0) + 1;
      } else {
        buckets.putIfAbsent(key, () => 0);
      }
    }

    final orderedKeys = buckets.keys.toList()..sort();
    return orderedKeys.map((k) => TimeBucketPoint(k, buckets[k] ?? 0)).toList();
  }

  List<RatioBucketPoint> _buildBitErrorRatioOverTime(List<CanFrame> frames) {
    if (frames.isEmpty) return [];
    frames.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    final start = frames.first.timestamp;
    final end = frames.last.timestamp;
    final totalSeconds = end.difference(start).inSeconds.clamp(1, 1 << 31);
    final useSeconds = totalSeconds <= 180;
    final bucketDuration = Duration(seconds: useSeconds ? 1 : 60);
    final bitsByBucket = <DateTime, int>{};
    final errBitsByBucket = <DateTime, int>{};

    for (final f in frames) {
      final key = _bucketKey(f.timestamp, bucketDuration);
      const totalBits = 1;
      bitsByBucket[key] = (bitsByBucket[key] ?? 0) + totalBits;

      final errors = recordedFrameErrors(f);
      final errBits = errors.isEmpty ? 0 : 1;
      errBitsByBucket[key] = (errBitsByBucket[key] ?? 0) + errBits;
    }

    final keys = bitsByBucket.keys.toList()..sort();
    return keys.map((k) {
      final total = bitsByBucket[k] ?? 1;
      final err = errBitsByBucket[k] ?? 0;
      final ratio = total == 0 ? 0.0 : err / total;
      return RatioBucketPoint(k, ratio.clamp(0.0, 1.0));
    }).toList();
  }

  HeatmapData _buildHeatmap(List<CanFrame> frames) {
    // 24 x 6 (hour x 10-minute slots)
    final matrix = <int, List<int>>{
      for (var h = 0; h < 24; h++) h: List.filled(6, 0),
    };
    var maxCount = 0;
    for (final f in frames) {
      final hasErr = recordedFrameErrors(f).isNotEmpty;
      if (!hasErr) continue;
      final hour = f.timestamp.hour;
      final slot = (f.timestamp.minute / 10).floor().clamp(0, 5);
      final newVal = ++matrix[hour]![slot];
      if (newVal > maxCount) maxCount = newVal;
    }
    return HeatmapData(matrix, maxCount);
  }

  List<IdErrorStat> _buildErrorsPerId(List<CanFrame> frames) {
    final perIdTotal = <int, int>{};
    final perIdErr = <int, int>{};
    for (final f in frames) {
      perIdTotal[f.id] = (perIdTotal[f.id] ?? 0) + 1;
      final hasErr = recordedFrameErrors(f).isNotEmpty;
      if (hasErr) perIdErr[f.id] = (perIdErr[f.id] ?? 0) + 1;
    }
    final list = <IdErrorStat>[];
    for (final entry in perIdTotal.entries) {
      list.add(
        IdErrorStat(
          id: entry.key,
          totalFrames: entry.value,
          errorFrames: perIdErr[entry.key] ?? 0,
        ),
      );
    }
    list.sort((a, b) => b.percent.compareTo(a.percent));
    return list;
  }

  DateTime _bucketKey(DateTime ts, Duration bucket) {
    final micros = ts.microsecondsSinceEpoch;
    final bucketMicros = bucket.inMicroseconds;
    final start = (micros ~/ bucketMicros) * bucketMicros;
    return DateTime.fromMicrosecondsSinceEpoch(start);
  }
}

/// Time applies to every record. ID/type/severity apply only to frames: TWAI
/// snapshots and bus events do not contain a verified association with CAN ID.
class SessionAnalyticsFilter {
  const SessionAnalyticsFilter({
    this.start,
    this.end,
    this.idMin,
    this.idMax,
    this.errorTypes = const {},
    this.minSeverity = 1,
  });
  final DateTime? start, end;
  final int? idMin, idMax;
  final Set<CanErrorType> errorTypes;
  final int minSeverity;
  bool contains(DateTime at) =>
      (start == null || !at.isBefore(start!)) &&
      (end == null || !at.isAfter(end!));

  CanSession apply(CanSession original) {
    final active =
        start != null ||
        end != null ||
        idMin != null ||
        idMax != null ||
        errorTypes.isNotEmpty ||
        minSeverity > 1;
    if (!active) return original;
    final frames = original.frames.where((frame) {
      if (!contains(frame.timestamp) ||
          (idMin != null && frame.id < idMin!) ||
          (idMax != null && frame.id > idMax!)) {
        return false;
      }
      final errors = recordedFrameErrors(frame);
      if (errorTypes.isNotEmpty &&
          !errors.any((e) => errorTypes.contains(e.type))) {
        return false;
      }
      return minSeverity <= 1 || errors.any((e) => e.severity >= minSeverity);
    }).toList();
    final errorFrames = frames
        .where((f) => recordedFrameErrors(f).isNotEmpty)
        .length;
    return CanSession(
      id: original.id,
      name: original.name,
      sourceName: original.sourceName,
      schemaVersion: original.schemaVersion,
      captureMetadata: original.captureMetadata,
      startTime: start ?? original.startTime,
      endTime: end ?? original.endTime,
      isActive: original.isActive,
      frames: frames,
      statsSnapshots: original.statsSnapshots
          .where((s) => contains(s.timestamp))
          .toList(),
      events: original.events.where((e) => contains(e.timestamp)).toList(),
      errorStats: recordedErrorStatistics(frames),
      totalFrames: frames.length,
      errorFrames: errorFrames,
      errorRate: frames.isEmpty ? 0 : errorFrames / frames.length * 100,
    );
  }
}

class HardwareHistoryPoint {
  const HardwareHistoryPoint(
    this.at,
    this.value, {
    this.epoch = 0,
    this.node = 'Unknown',
    this.intervalStart,
  });
  final DateTime at;
  final double? value; // null is unavailable; never a fabricated zero
  final int epoch;
  final String node;
  final DateTime? intervalStart;
}

class DiagnosticInterval {
  const DiagnosticInterval({
    required this.start,
    required this.end,
    required this.label,
    required this.event,
    required this.open,
    required this.clipped,
  });
  final DateTime start, end;
  final String label;
  final CanSessionEvent event;
  final bool open, clipped;
}

class HardwareSessionAnalytics {
  HardwareSessionAnalytics({
    required this.start,
    required this.end,
    required this.tec,
    required this.rec,
    required this.busErrors,
    required this.rxMissed,
    required this.rxOverrun,
    required this.receivedRate,
    required this.intervals,
    required this.frameHistoryComplete,
    required this.bucketSeconds,
  });
  final DateTime start, end;
  final List<HardwareHistoryPoint> tec,
      rec,
      busErrors,
      rxMissed,
      rxOverrun,
      receivedRate;
  final List<DiagnosticInterval> intervals;
  final bool frameHistoryComplete;
  final int bucketSeconds;

  static bool isHardware(CanSession session) {
    final name = session.sourceName?.toLowerCase() ?? '';
    if (name.contains('simulator') || name.contains('симулятор')) return false;
    return session.statsSnapshots.isNotEmpty ||
        name.startsWith('ble') ||
        name.startsWith('usb serial');
  }

  static HardwareSessionAnalytics build(
    CanSession original,
    CanSession visible,
    SessionAnalyticsFilter filter,
  ) {
    final dates = [
      original.startTime,
      if (original.endTime != null) original.endTime!,
      ...original.frames.map((f) => f.timestamp),
      ...original.statsSnapshots.map((s) => s.timestamp),
      ...original.events.map((e) => e.timestamp),
    ]..sort();
    final start = (filter.start ?? dates.first).toUtc();
    final proposedEnd = (filter.end ?? dates.last).toUtc();
    final end = proposedEnd.isBefore(start) ? start : proposedEnd;
    final allEvents = List<CanSessionEvent>.of(original.events)
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    final boundaries = allEvents
        .where(_breaksTelemetry)
        .map((e) => e.timestamp)
        .toList();
    final stats = List<CanStats>.of(visible.statsSnapshots)
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    final tec = <HardwareHistoryPoint>[],
        rec = <HardwareHistoryPoint>[],
        bus = <HardwareHistoryPoint>[],
        missed = <HardwareHistoryPoint>[],
        overrun = <HardwareHistoryPoint>[];
    CanStats? previous;
    var epoch = 0, boundaryIndex = 0;
    for (final current in stats) {
      final before = previous;
      var crossedBoundary = false;
      while (boundaryIndex < boundaries.length &&
          !boundaries[boundaryIndex].isAfter(current.timestamp)) {
        if (before != null &&
            boundaries[boundaryIndex].isAfter(before.timestamp)) {
          crossedBoundary = true;
        }
        boundaryIndex++;
      }
      final reset =
          before != null && (crossedBoundary || _epochChanged(before, current));
      if (reset) epoch++;
      if (before != null &&
          !reset &&
          current.uptimeMs != null &&
          current.uptimeMs == before.uptimeMs &&
          current.toString() == before.toString()) {
        continue;
      }
      HardwareHistoryPoint absolute(String key, int count) =>
          HardwareHistoryPoint(
            current.timestamp.toUtc(),
            current.hasWireCounter(key) ? count.toDouble() : null,
            epoch: epoch,
            node: current.nodeName,
          );
      HardwareHistoryPoint delta(String key, int count, int? prior) =>
          HardwareHistoryPoint(
            current.timestamp.toUtc(),
            before != null &&
                    !reset &&
                    prior != null &&
                    current.timestamp.isAfter(before.timestamp) &&
                    current.hasWireCounter(key) &&
                    before.hasWireCounter(key)
                ? (count - prior).toDouble()
                : null,
            epoch: epoch,
            node: current.nodeName,
            intervalStart: before != null && !reset
                ? before.timestamp.toUtc()
                : null,
          );
      tec.add(absolute('txe', current.txErrorCounter));
      rec.add(absolute('rxe', current.rxErrorCounter));
      bus.add(delta('buserr', current.busErrorCount, before?.busErrorCount));
      missed.add(delta('missed', current.rxMissed, before?.rxMissed));
      overrun.add(delta('ovr', current.rxOverrunCount, before?.rxOverrunCount));
      previous = current;
    }
    final complete =
        original.totalFrames <= original.frames.length &&
        original.captureMetadata['interrupted'] != true;
    final spanSeconds = end.difference(start).inMilliseconds / 1000;
    final bucket = (spanSeconds / 300).ceil().clamp(1, 86400000);
    final buckets = <int, int>{};
    for (final frame in visible.frames) {
      final index =
          frame.timestamp.toUtc().difference(start).inMilliseconds ~/
          (bucket * 1000);
      if (index >= 0 && !frame.timestamp.isAfter(end)) {
        buckets[index] = (buckets[index] ?? 0) + 1;
      }
    }
    final rate = <HardwareHistoryPoint>[];
    final count = ((spanSeconds / bucket).floor() + 1).clamp(1, 301);
    for (var i = 0; i < count; i++) {
      rate.add(
        HardwareHistoryPoint(
          start.add(Duration(seconds: i * bucket)),
          complete || buckets.containsKey(i)
              ? (buckets[i] ?? 0) / bucket
              : null,
          node: 'host',
        ),
      );
    }
    return HardwareSessionAnalytics(
      start: start,
      end: end,
      tec: tec,
      rec: rec,
      busErrors: bus,
      rxMissed: missed,
      rxOverrun: overrun,
      receivedRate: rate,
      intervals: _intervals(allEvents, start, end),
      frameHistoryComplete: complete,
      bucketSeconds: bucket,
    );
  }

  static bool _epochChanged(CanStats a, CanStats b) =>
      b.nodeName != a.nodeName ||
      b.timestamp.difference(a.timestamp) >
          TelemetryDiagnostics.telemetryTimeout ||
      (a.uptimeMs != null && b.uptimeMs != null && b.uptimeMs! < a.uptimeMs!) ||
      b.rxTotal < a.rxTotal ||
      b.busErrorCount < a.busErrorCount ||
      b.rxMissed < a.rxMissed ||
      (a.hasWireCounter('ovr') &&
          b.hasWireCounter('ovr') &&
          b.rxOverrunCount < a.rxOverrunCount);

  static String? _transport(CanSessionEvent e) {
    if (e.data['eventCode'] == 'transport') {
      return e.data['transportState']?.toString();
    }
    if (e.type == CanSessionEventType.sourceStateChanged) {
      return (e.data['newState'] ?? e.data['state'])
          ?.toString()
          .split('.')
          .last;
    }
    return null;
  }

  static bool _breaksTelemetry(CanSessionEvent e) => const {
    'stale',
    'disconnected',
    'lost',
    'error',
    'connecting',
    'reconnecting',
    'scanning',
    'idle',
    'stopped',
  }.contains(_transport(e));

  static List<DiagnosticInterval> _intervals(
    List<CanSessionEvent> events,
    DateTime start,
    DateTime end,
  ) {
    final result = <DiagnosticInterval>[];
    CanSessionEvent? silent, transport;
    String? transportLabel;
    void add(
      CanSessionEvent e,
      DateTime until,
      String label, {
      bool open = false,
    }) {
      final begin = e.timestamp.toUtc();
      final finish = until.toUtc();
      if (finish.isBefore(start) || begin.isAfter(end)) return;
      result.add(
        DiagnosticInterval(
          start: begin.isBefore(start) ? start : begin,
          end: finish.isAfter(end) ? end : finish,
          label: label,
          event: e,
          open: open,
          clipped: begin.isBefore(start) || finish.isAfter(end),
        ),
      );
    }

    for (final e in events) {
      if (e.data['eventCode'] == 'can_traffic') {
        final phase = e.data['phase'];
        if (phase == 'started') {
          silent ??= e;
        } else if ((phase == 'recovered' || phase == 'interrupted') &&
            silent != null) {
          add(
            silent,
            e.timestamp,
            phase == 'recovered'
                ? 'Silent → traffic restored'
                : 'Silent → observation interrupted',
          );
          silent = null;
        }
      }
      final state = _transport(e);
      if (state != null) {
        if (transport != null) add(transport, e.timestamp, transportLabel!);
        transport = _breaksTelemetry(e) ? e : null;
        transportLabel = transport != null ? 'Transport: $state' : null;
        if (transport != null && silent != null) {
          add(silent, e.timestamp, 'Silent → observation interrupted');
          silent = null;
        }
      }
    }
    if (silent != null) {
      add(silent, end, 'Silent — end unconfirmed', open: true);
    }
    if (transport != null) add(transport, end, transportLabel!, open: true);
    result.sort((a, b) => a.start.compareTo(b.start));
    return result;
  }
}
