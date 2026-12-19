import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:can_debug/core/theme.dart';
import 'package:can_debug/presentation/screens/session_analytics_detail_screen.dart';
import 'package:can_debug/presentation/widgets/hardware_session_analytics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:can_debug/domain/models/can_frame.dart';
import 'package:can_debug/domain/models/can_session.dart';
import 'package:can_debug/domain/models/can_stats.dart';
import 'package:can_debug/domain/models/can_session_event.dart';
import 'package:can_debug/domain/services/session_analytics.dart';

final origin = DateTime.utc(2026, 11, 25, 12);
DateTime at(int second) => origin.add(Duration(seconds: second));
CanStats stats(
  int second, {
  int? uptime,
  int buserr = 0,
  int missed = 0,
  int? overrun = 0,
  int tec = 0,
  int rec = 0,
  String node = 'receiver',
}) {
  final wire = CanStats.fromJson({
    't': 's',
    'node': node,
    'rx': 10,
    'txe': tec,
    'rxe': rec,
    'state': 'RUNNING',
    'buserr': buserr,
    'missed': missed,
    if (overrun != null) 'ovr': overrun,
    'uptime': uptime ?? second * 1000 + 1000,
  });
  return CanStats.fromStoredJson({
    ...wire.toJson(),
    'timestamp': at(second).toIso8601String(),
  });
}

CanFrame frame(int second, {int id = 192}) =>
    CanFrame.create(id: id, dlc: 2, data: [1, 3], timestamp: at(second));
CanSessionEvent traffic(int second, String phase) => CanSessionEvent.create(
  type: CanSessionEventType.diagnostic,
  message: phase,
  timestamp: at(second),
  evidence: DiagnosticEvidence.inferred,
  diagnosticCause: DiagnosticCause.silentBus,
  data: {
    'eventCode': 'can_traffic',
    'phase': phase,
    'node': 'RECEIVER',
    'timestampSource': 'host_observed_utc',
  },
);
CanSessionEvent transport(int second, String state) => CanSessionEvent.create(
  type: CanSessionEventType.sourceStateChanged,
  message: state,
  timestamp: at(second),
  data: {'newState': state},
);
CanSession session({
  List<CanStats> snapshots = const [],
  List<CanFrame> frames = const [],
  List<CanSessionEvent> events = const [],
  int? total,
  String source = 'USB Serial — COM4 @ 460800',
  int end = 6,
}) => CanSession(
  id: 'hardware',
  name: 'logical analytics control',
  sourceName: source,
  startTime: origin,
  endTime: at(end),
  frames: frames,
  statsSnapshots: snapshots,
  events: events,
  totalFrames: total ?? frames.length,
  errorFrames: 0,
  errorStats: const {},
  errorRate: 0,
);

void main() {
  final builder = SessionAnalyticsBuilder();
  test(
    'hardware charts use measured telemetry even without any error frames',
    () {
      final source = session(
        snapshots: [
          stats(0),
          stats(1, buserr: 3, tec: 120, rec: 140, missed: 2, overrun: 1),
          stats(2, buserr: 3, missed: 2, overrun: 1),
        ],
        frames: [frame(0), frame(2)],
      );
      final before = jsonEncode(source.toJson());
      final result = builder.build(source);
      final hardware = result.hardware!;
      expect(hardware.tec.map((p) => p.value), [0, 120, 0]);
      expect(hardware.rec.map((p) => p.value), [0, 140, 0]);
      expect(hardware.busErrors.map((p) => p.value), [null, 3, 0]);
      expect(hardware.rxMissed.map((p) => p.value), [null, 2, 0]);
      expect(hardware.rxOverrun.map((p) => p.value), [null, 1, 0]);
      expect(result.errorStats.values.every((n) => n == 0), isTrue);
      expect(jsonEncode(source.toJson()), before);
    },
  );

  for (final next in [
    stats(2, buserr: 0),
    stats(2, buserr: 9, uptime: 1),
    stats(6, buserr: 9),
    stats(2, buserr: 9, node: 'sender'),
  ]) {
    test(
      'new baseline after reset, long gap or node change: ${next.timestamp} ${next.nodeName} ${next.uptimeMs}',
      () {
        final h = builder
            .build(session(snapshots: [stats(0, buserr: 5), next]))
            .hardware!;
        expect(h.busErrors.last.value, isNull);
        expect(h.tec.last.epoch, 1);
      },
    );
  }

  test('short transport interruption breaks delta continuity', () {
    final h = builder
        .build(
          session(
            snapshots: [stats(0, buserr: 5), stats(2, buserr: 9)],
            events: [transport(1, 'disconnected'), transport(2, 'streaming')],
          ),
        )
        .hardware!;
    expect(h.busErrors.last.value, isNull);
    expect(h.tec.last.epoch, 1);
    expect(h.intervals.single.label, 'Transport: disconnected');
  });

  test(
    'missing optional overrun remains unknown, measured zero stays zero',
    () {
      final h = builder
          .build(
            session(
              snapshots: [stats(0, overrun: null), stats(1, overrun: null)],
            ),
          )
          .hardware!;
      expect(h.rxOverrun.every((p) => p.value == null), isTrue);
      expect(h.rxMissed.last.value, 0);
    },
  );

  test(
    'complete received history includes zero buckets and the last timestamp',
    () {
      final h = builder
          .build(session(frames: [frame(0), frame(3)], end: 3))
          .hardware!;
      expect(h.bucketSeconds, 1);
      expect(h.receivedRate.map((p) => p.value), [1, 0, 0, 1]);
    },
  );
  test(
    'truncated history does not fabricate zero reception in missing buckets',
    () {
      final h = builder
          .build(session(frames: [frame(0), frame(3)], total: 100, end: 3))
          .hardware!;
      expect(h.frameHistoryComplete, isFalse);
      expect(h.receivedRate.map((p) => p.value), [1, null, null, 1]);
    },
  );

  test(
    'time filters frames, stats, events and clips a spanning Silent interval',
    () {
      final original = session(
        frames: [frame(0), frame(2), frame(5)],
        snapshots: [
          stats(0),
          stats(2, buserr: 7),
          stats(3, buserr: 9),
          stats(5, buserr: 10),
        ],
        events: [
          traffic(0, 'started'),
          traffic(4, 'recovered'),
          transport(6, 'disconnected'),
        ],
      );
      final data = builder.build(
        original,
        filter: SessionAnalyticsFilter(start: at(1), end: at(3)),
      );
      expect(data.session.frames.map((f) => f.timestamp), [at(2)]);
      expect(data.session.statsSnapshots.map((s) => s.timestamp), [
        at(2),
        at(3),
      ]);
      expect(data.session.events, isEmpty);
      final h = data.hardware!;
      expect(h.busErrors.map((p) => p.value), [null, 2]);
      expect(h.intervals.single.start, at(1));
      expect(h.intervals.single.end, at(3));
      expect(h.intervals.single.clipped, isTrue);
      expect(h.intervals.single.event.evidence, DiagnosticEvidence.inferred);
      expect(original.frames, hasLength(3));
      expect(original.events, hasLength(3));
    },
  );
  test('ID filter has no invented association with controller telemetry', () {
    final data = builder.build(
      session(
        frames: [frame(0, id: 192), frame(1, id: 208)],
        snapshots: [stats(0), stats(1, buserr: 1)],
        events: [traffic(2, 'started')],
      ),
      filter: const SessionAnalyticsFilter(idMin: 208, idMax: 208),
    );
    expect(data.session.frames.single.id, 208);
    expect(data.session.statsSnapshots, hasLength(2));
    expect(data.session.events, hasLength(1));
    expect(data.hardware!.busErrors.last.value, 1);
  });
  test('disconnect ends observation without claiming traffic recovery', () {
    final h = builder
        .build(
          session(
            events: [traffic(1, 'started'), transport(3, 'disconnected')],
          ),
        )
        .hardware!;
    expect(h.intervals.first.label, 'Silent → observation interrupted');
    expect(h.intervals.first.end, at(3));
    expect(h.intervals.last.open, isTrue);
  });
  test('duplicate uptime is not new measured telemetry', () {
    final h = builder
        .build(
          session(
            snapshots: [
              stats(0, uptime: 10),
              stats(1, uptime: 10),
              stats(2, uptime: 20),
            ],
          ),
        )
        .hardware!;
    expect(h.tec, hasLength(2));
    expect(h.busErrors.map((p) => p.value), [null, 0]);
  });
  test('long recordings use bounded reception buckets', () {
    final h = builder
        .build(session(frames: [frame(0), frame(200000)], end: 200000))
        .hardware!;
    expect(h.receivedRate.length, lessThanOrEqualTo(301));
    expect(h.bucketSeconds, greaterThan(1));
  });
  test('simulator keeps recorded frame charts and no hardware dashboard', () {
    final data = builder.build(
      session(
        source: 'CAN Simulator',
        frames: [
          CanFrame.create(
            id: 192,
            dlc: 1,
            data: [3],
            isCorrupted: true,
            timestamp: origin,
          ),
        ],
      ),
    );
    expect(data.hardware, isNull);
    expect(data.errorStats.values.reduce((a, b) => a + b), greaterThan(0));
    expect(data.errorsOverTime.single.count, 1);
  });
  test(
    'hardware source without telemetry stays available with unknown metrics',
    () {
      final data = builder.build(session());
      expect(data.hardware, isNotNull);
      expect(data.hardware!.tec, isEmpty);
      expect(data.hardware!.busErrors, isEmpty);
    },
  );

  for (final width in [320.0, 600.0, 1280.0]) {
    for (final withTelemetry in [true, false]) {
      testWidgets('hardware charts at width $width; telemetry $withTelemetry', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final control = session(
          snapshots: withTelemetry
              ? [
                  stats(0, overrun: null),
                  stats(
                    1,
                    buserr: 5,
                    tec: 120,
                    rec: 140,
                    missed: 2,
                    overrun: null,
                  ),
                  stats(6, buserr: 5, overrun: null),
                ]
              : [],
          frames: [frame(0), frame(2)],
          events: [traffic(1, 'started'), traffic(4, 'recovered')],
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(1.5)),
              child: child!,
            ),
            home: SessionAnalyticsDetailScreen(session: control),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(HardwareSessionAnalyticsPanel), findsOneWidget);
        expect(find.text('TEC / REC'), findsOneWidget);
        expect(
          find.textContaining('CRC / Stuff / Form / ACK / Bit: N/A'),
          findsOneWidget,
        );
        expect(find.text('Stored Frame Error Ratio'), findsNothing);
        expect(
          find.text('CAN bus errors per telemetry interval'),
          findsOneWidget,
        );
        expect(find.text('Received frames per second'), findsOneWidget);
        expect(find.text('RX losses per telemetry interval'), findsOneWidget);
        expect(find.textContaining('Silent → traffic restored'), findsWidgets);
        if (!withTelemetry) {
          expect(find.text('Not recorded / N/A'), findsNWidgets(3));
        }
        if (width == 320 && withTelemetry) {
          final chart = tester.widget<LineChart>(find.byType(LineChart).first);
          final tooltip = chart.data.lineTouchData.touchTooltipData
              .getTooltipItems([
                LineBarSpot(
                  chart.data.lineBarsData.first,
                  0,
                  const FlSpot(0.5, 4),
                ),
              ]);
          expect(tooltip.single!.text, contains('TEC: 0 counter'));
          await tester.tap(find.text('Filters'));
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextField).first, '208');
          await tester.tap(find.text('Apply'));
          await tester.pumpAndSettle();
          final filtered = tester
              .widget<HardwareSessionAnalyticsPanel>(
                find.byType(HardwareSessionAnalyticsPanel),
              )
              .data;
          expect(filtered.receivedRate.every((p) => p.value == 0), isTrue);
          expect(filtered.busErrors[1].value, 5);
          expect(filtered.intervals, hasLength(1));
        }
        expect(tester.takeException(), isNull);
        await tester.drag(
          find.byType(SingleChildScrollView).first,
          const Offset(0, -1800),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
