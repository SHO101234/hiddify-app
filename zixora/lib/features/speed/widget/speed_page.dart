import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:fpdart/fpdart.dart' show unit;
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/model/constants.dart';
import 'package:hiddify/core/notification/in_app_notification_controller.dart';
import 'package:hiddify/core/theme/theme_extensions.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/proxy/active/active_proxy_notifier.dart';
import 'package:hiddify/features/proxy/data/proxy_data_providers.dart';
import 'package:hiddify/features/proxy/keep_top/country_names.dart';
import 'package:hiddify/features/proxy/model/proxy_entity.dart';
import 'package:hiddify/features/proxy/widget/upload_speed.dart';
import 'package:hiddify/features/stats/notifier/stats_notifier.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Speed test, as the sample shows it: a gauge with the speed, then Ping /
/// Download / Upload and the server it was measured through.
///
/// The numbers are REAL, measured by the core through the tunnel: the same
/// downloadTest / uploadTest the proxy rows use, run one after the other,
/// with a real ping (the core's url test) first.
///
/// While a phase runs, the gauge follows the core's stats stream — live
/// download while downloading, live upload while uploading, once a second
/// from the core and eased to a few updates a second so the needle moves
/// smoothly. It never shows the last result while testing, and never an
/// animated guess. The gauge's full scale adapts: the smallest of 50 / 100 /
/// 250 / 500 / 1000 Mbps above the measured peak, so the needle moves
/// meaningfully at any speed.
///
/// 10 MB per test: the setting defaults to 1 MB, which a fast proxy finishes
/// in a fraction of a second — too short to read a speed from.
class ZixoraSpeedPage extends HookConsumerWidget {
  const ZixoraSpeedPage({super.key});

  static const _testBytes = 10 << 20;

  /// Gauge scales, in Mbit/s: the smallest one above the measured peak wins.
  static const _gaugeSteps = [50.0, 100.0, 250.0, 500.0, 1000.0];

  static double _gaugeMaxFor(double peakMbps) {
    for (final step in _gaugeSteps) {
      if (peakMbps <= step) return step;
    }
    return _gaugeSteps.last;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final theme = Theme.of(context);
    final green = theme.extension<ConnectionButtonTheme>()!.connectedColor!;
    final running = ref.watch(
      connectionNotifierProvider.select(
        (s) => s.valueOrNull?.isRunning ?? false,
      ),
    );
    final server = ref.watch(activeProxyNotifierProvider).valueOrNull;
    final testing = useState(false);
    // '', 'ping', 'download', 'upload'
    final phase = useState('');
    final downloadTesting = server?.downloadTesting ?? false;
    final uploadTesting = server?.uploadTesting ?? false;
    final busy = testing.value || downloadTesting || uploadTesting;

    // The live value the gauge shows, and the peak it has reached, in Mbit/s.
    final liveMbps = useState(0.0);
    final peakMbps = useState(0.0);
    // The peak of the last finished test, for the idle gauge's scale.
    final lastPeak = useState(0.0);
    // The ping measured by this test, in ms (0 = not measured yet).
    final pingMs = useState(0);
    // The newest stats sample; the 200 ms timer eases liveMbps towards it.
    final targetRef = useRef(0.0);

    // The core's stats stream, once a second: downlink while downloading,
    // uplink while uploading. Outside a test it is ignored. The peak is
    // tracked in an effect (after build), never during it.
    final stats = ref.watch(statsNotifierProvider).valueOrNull;
    final downlink = stats?.downlink.toInt() ?? 0;
    final uplink = stats?.uplink.toInt() ?? 0;
    useEffect(() {
      if (!testing.value) return null;
      final current = switch (phase.value) {
        'download' => downlink * 8 / 1e6,
        'upload' => uplink * 8 / 1e6,
        _ => 0.0,
      };
      targetRef.value = current;
      if (current > peakMbps.value) peakMbps.value = current;
      return null;
    }, [downlink, uplink, testing.value, phase.value]);

    useEffect(() {
      if (!testing.value) return null;
      final timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        final target = targetRef.value;
        final next = liveMbps.value + (target - liveMbps.value) * 0.4;
        liveMbps.value = (target - next).abs() < 0.5 ? target : next;
      });
      return timer.cancel;
    }, [testing.value]);

    final downMbps = (server?.downloadSpeed.toInt() ?? 0) * 8 / 1e6;
    final delay = server?.urlTestDelay ?? 0;
    final delayValid = ConnectionConst.isValidDelay(delay);
    // While testing the gauge shows the live value on the live peak's scale;
    // idle, it shows the last result on the last peak's scale.
    final displayMbps = testing.value ? liveMbps.value : downMbps;
    final gaugeMax = testing.value
        ? _gaugeMaxFor(peakMbps.value)
        : _gaugeMaxFor(math.max(lastPeak.value, downMbps));

    // The server this test runs through: country + server name, never the
    // selector tag ("balance") — the tag names the group, not the server.
    final card = ref.watch(activeProxyCardProvider);
    final proxy = card?.server;
    final code = (proxy != null && proxy.hasIp)
        ? proxy.ipinfo.countryCode
        : null;
    final country = (code == null || code.isEmpty)
        ? null
        : countryNames[code.toUpperCase()];
    final serverLabel = proxy == null
        ? '—'
        : (country == null ? proxy.name : '$country · ${proxy.name}');

    final phaseLabel = switch (phase.value) {
      'ping' => 'Ping…',
      'download' => '${t.pages.proxies.speedTest.download}…',
      'upload' => '${t.pages.proxies.speedTest.upload}…',
      _ => '…',
    };

    Future<void> runTest() async {
      if (testing.value || !running) return;
      testing.value = true;
      liveMbps.value = 0;
      peakMbps.value = 0;
      pingMs.value = 0;
      targetRef.value = 0;
      final repo = ref.read(proxyRepositoryProvider);
      void fail() {
        ref
            .read(inAppNotificationControllerProvider)
            .showErrorToast(t.pages.proxies.upload.failed);
      }

      // Ping first: the core's url test on the main group, timed. (The
      // notifier throttles url tests to one a second: if this call is
      // dropped as a repeat, its wall time is ~0 and the core's last
      // measured delay is used instead.)
      phase.value = 'ping';
      final sw = Stopwatch()..start();
      await ref.read(activeProxyNotifierProvider.notifier).urlTest("");
      sw.stop();
      final delayNow =
          ref.read(activeProxyNotifierProvider).valueOrNull?.urlTestDelay ?? 0;
      pingMs.value = sw.elapsedMilliseconds >= 2
          ? sw.elapsedMilliseconds
          : (ConnectionConst.isValidDelay(delayNow)
                ? delayNow
                : sw.elapsedMilliseconds);

      phase.value = 'download';
      await repo.downloadTest("", _testBytes).getOrElse((_) {
        fail();
        return unit;
      }).run();
      if (ref.read(activeProxyNotifierProvider).valueOrNull == null) {
        testing.value = false;
        phase.value = '';
        return;
      }
      phase.value = 'upload';
      await repo.uploadTest("", _testBytes).getOrElse((_) {
        fail();
        return unit;
      }).run();
      lastPeak.value = peakMbps.value;
      testing.value = false;
      phase.value = '';
    }

    return Scaffold(
      appBar: AppBar(title: Text(t.pages.proxies.speedTest.title)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!running) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      const Icon(Icons.wifi_off_rounded, size: 40),
                      const Gap(8),
                      Text(
                        t.connection.tapToConnect,
                        style: theme.textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
              const Gap(16),
              FilledButton(
                onPressed: () => context.go('/home'),
                child: Text(t.pages.home.title),
              ),
            ] else ...[
              const Gap(8),
              SizedBox(
                height: 240,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: const Size.square(240),
                      painter: _GaugePainter(
                        fraction: (displayMbps / gaugeMax).clamp(0.0, 1.0),
                        track: theme.colorScheme.onSurface.withValues(
                          alpha: .12,
                        ),
                        value: green,
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          displayMbps <= 0
                              ? '—'
                              : formatMbps((displayMbps * 1e6 / 8).toInt()),
                          style: theme.textTheme.displayMedium?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text('Mbps', style: theme.textTheme.titleMedium),
                        if (busy)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              phaseLabel,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (busy) ...[const Gap(8), const LinearProgressIndicator()],
              const Gap(24),
              _ResultRow(
                label: 'Ping',
                value: pingMs.value > 0
                    ? '${pingMs.value} ms'
                    : (delay == 0 ? '—' : '$delay ms'),
                color: (pingMs.value > 0 || delayValid)
                    ? green
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const Divider(),
              _ResultRow(
                label: t.pages.proxies.speedTest.download,
                value: server == null || server.downloadSpeed.toInt() <= 0
                    ? '—'
                    : '${formatMbps(server.downloadSpeed.toInt())} Mbps',
                color: theme.colorScheme.onSurface,
              ),
              const Divider(),
              _ResultRow(
                label: t.pages.proxies.speedTest.upload,
                value: server == null || server.uploadSpeed.toInt() <= 0
                    ? '—'
                    : '${formatMbps(server.uploadSpeed.toInt())} Mbps',
                color: theme.colorScheme.onSurface,
              ),
              const Divider(),
              _ResultRow(
                label: 'Server',
                value: serverLabel,
                color: theme.colorScheme.onSurface,
              ),
              const Gap(24),
              FilledButton(
                onPressed: busy ? null : runTest,
                child: Text(t.pages.proxies.speedTest.start),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({
    required this.label,
    required this.value,
    required this.color,
  });
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: theme.textTheme.titleMedium),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A 270-degree arc gauge. The arc fills only to the measured fraction.
class _GaugePainter extends CustomPainter {
  _GaugePainter({
    required this.fraction,
    required this.track,
    required this.value,
  });
  final double fraction;
  final Color track;
  final Color value;

  static const _start = math.pi * .75;
  static const _sweep = math.pi * 1.5;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.shortestSide / 2 - 10,
    );
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, _start, _sweep, false, base..color = track);
    if (fraction > 0) {
      canvas.drawArc(
        rect,
        _start,
        _sweep * fraction,
        false,
        base..color = value,
      );
    }
  }

  @override
  bool shouldRepaint(_GaugePainter old) =>
      old.fraction != fraction || old.track != track || old.value != value;
}
