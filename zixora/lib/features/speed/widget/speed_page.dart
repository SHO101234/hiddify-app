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
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/proxy/active/active_proxy_notifier.dart';
import 'package:hiddify/features/proxy/data/proxy_data_providers.dart';
import 'package:hiddify/features/proxy/keep_top/country_names.dart';
import 'package:hiddify/features/proxy/model/proxy_entity.dart';
import 'package:hiddify/features/stats/notifier/stats_notifier.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Speed test, laid out like the Ookla Speedtest app the user pointed at:
/// live DOWNLOAD / UPLOAD at the top, a Ping row, four usage icons with
/// dot ratings, a big circular gauge, and the server at the bottom.
///
/// The numbers are REAL, measured by the core through the tunnel: a real
/// ping (the core's url test) first, then downloadTest / uploadTest of
/// 10 MB each, with the gauge following the core's stats stream live.
///
/// The gauge is Ookla's own scale: fixed 0–1000 Mbps on a log scale, with
/// tick marks at 0 / 5 / 10 / 50 / 100 / 250 / 500 / 750 / 1000 and a
/// cyan-to-blue arc. (v1.0.4 used an adaptive linear scale; the fixed log
/// scale replaces it — it is what makes a 20 Mbps needle sit a third of
/// the way round the dial instead of at 2%, and it is how Ookla does it.)
/// The arc is cyan-blue, never green.
///
/// What the core does NOT expose, so this page does not show it: jitter
/// and packet loss — no `jitter` field exists anywhere in the app's core
/// model, so the Ping row is ping only, never an invented second value.
/// The server IP comes from the proxy's ipinfo lookup and is shown only
/// when the core has a fresh one (`hasIp`); otherwise the IP line is
/// omitted, never a made-up address.
///
/// The four usage ratings are rough guides from the measured results
/// (thresholds below); they are not the core's measurements.
class ZixoraSpeedPage extends HookConsumerWidget {
  const ZixoraSpeedPage({super.key});

  static const _testBytes = 10 << 20;

  /// Where a speed sits on the dial: log scale, so low speeds stay readable.
  static double _dialFraction(double mbps) {
    if (mbps <= 0) return 0;
    return (math.log(mbps + 1) / math.log(1001)).clamp(0.0, 1.0);
  }

  static String _fmt(double mbps) => mbps <= 0 ? '—' : mbps.toStringAsFixed(2);

  // Usage ratings, 0–5 dots. Thresholds: browsing and streaming run on
  // download; gaming on ping; video calls on upload + ping. 0 = no result yet.
  static int _browsingDots(double down) {
    if (down <= 0) return 0;
    if (down >= 10) return 5;
    if (down >= 5) return 4;
    if (down >= 3) return 3;
    if (down >= 1) return 2;
    return 1;
  }

  static int _gamingDots(int ping) {
    if (ping <= 0) return 0;
    if (ping <= 30) return 5;
    if (ping <= 50) return 4;
    if (ping <= 80) return 3;
    if (ping <= 120) return 2;
    return 1;
  }

  static int _streamingDots(double down) {
    if (down <= 0) return 0;
    if (down >= 25) return 5;
    if (down >= 15) return 4;
    if (down >= 8) return 3;
    if (down >= 3) return 2;
    return 1;
  }

  static int _callsDots(double up, int ping) {
    if (up <= 0 || ping <= 0) return 0;
    if (up >= 10 && ping <= 50) return 5;
    if (up >= 5 && ping <= 80) return 4;
    if (up >= 2.5 && ping <= 120) return 3;
    if (up >= 1) return 2;
    return 1;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final theme = Theme.of(context);
    final running = ref.watch(connectionNotifierProvider.select((s) => s.valueOrNull?.isRunning ?? false));
    final server = ref.watch(activeProxyNotifierProvider).valueOrNull;
    final testing = useState(false);
    // '', 'ping', 'download', 'upload'
    final phase = useState('');
    final downloadTesting = server?.downloadTesting ?? false;
    final uploadTesting = server?.uploadTesting ?? false;
    final busy = testing.value || downloadTesting || uploadTesting;

    // The live value the gauge shows, in Mbit/s.
    final liveMbps = useState(0.0);
    // The ping measured by this test, in ms (0 = not measured yet).
    final pingMs = useState(0);
    // The newest stats sample; the 200 ms timer eases liveMbps towards it.
    final targetRef = useRef(0.0);

    // The core's stats stream, once a second: downlink while downloading,
    // uplink while uploading. Outside a test it is ignored.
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
    final upMbps = (server?.uploadSpeed.toInt() ?? 0) * 8 / 1e6;
    final delay = server?.urlTestDelay ?? 0;
    final delayValid = ConnectionConst.isValidDelay(delay);
    final pingShown = pingMs.value > 0 ? pingMs.value : (delayValid ? delay : 0);
    // While testing, the column of the running phase shows the live value;
    // the other column and the idle gauge show the last finished result.
    final downValue = testing.value && phase.value == 'download' ? liveMbps.value : downMbps;
    final upValue = testing.value && phase.value == 'upload' ? liveMbps.value : upMbps;
    final displayMbps = testing.value ? liveMbps.value : downMbps;

    // The server this test runs through: country + server name, never the
    // selector tag ("balance") — the tag names the group, not the server.
    // The IP is the proxy's fresh ipinfo lookup; when the core has none,
    // the IP line is left out rather than guessed.
    final card = ref.watch(activeProxyCardProvider);
    final proxy = card?.server;
    final code = (proxy != null && proxy.hasIp) ? proxy.ipinfo.countryCode : null;
    final country = (code == null || code.isEmpty) ? null : countryNames[code.toUpperCase()];
    final serverName = proxy == null ? '—' : proxy.name;
    final serverIp = (proxy != null && proxy.hasIp && proxy.ipinfo.ip.isNotEmpty) ? proxy.ipinfo.ip : null;
    // The core's ipinfo is the protobuf IpInfo: org/city are plain
    // Strings (empty when unknown), never null.
    final org = (proxy == null || proxy.ipinfo.org.isEmpty) ? null : proxy.ipinfo.org;
    final city = (proxy == null || proxy.ipinfo.city.isEmpty) ? null : proxy.ipinfo.city;
    final location = country == null ? null : (city == null ? country : '$city, $country');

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
      pingMs.value = 0;
      targetRef.value = 0;
      final repo = ref.read(proxyRepositoryProvider);
      void fail() {
        ref.read(inAppNotificationControllerProvider).showErrorToast(t.pages.proxies.upload.failed);
      }

      // Ping first: the core's url test on the main group, timed. (The
      // notifier throttles url tests to one a second: if this call is
      // dropped as a repeat, its wall time is ~0 and the core's last
      // measured delay is used instead.)
      phase.value = 'ping';
      final sw = Stopwatch()..start();
      await ref.read(activeProxyNotifierProvider.notifier).urlTest("");
      sw.stop();
      final delayNow = ref.read(activeProxyNotifierProvider).valueOrNull?.urlTestDelay ?? 0;
      pingMs.value = sw.elapsedMilliseconds >= 2
          ? sw.elapsedMilliseconds
          : (ConnectionConst.isValidDelay(delayNow) ? delayNow : sw.elapsedMilliseconds);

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
                      Text(t.connection.tapToConnect, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
                    ],
                  ),
                ),
              ),
              const Gap(16),
              FilledButton(onPressed: () => context.go('/home'), child: Text(t.pages.home.title)),
            ] else ...[
              // Live DOWNLOAD / UPLOAD at the top, like Ookla.
              Row(
                children: [
                  Expanded(
                    child: _TopSpeed(
                      icon: Icons.arrow_downward_rounded,
                      label: t.pages.proxies.speedTest.download,
                      value: _fmt(downValue),
                    ),
                  ),
                  Expanded(
                    child: _TopSpeed(
                      icon: Icons.arrow_upward_rounded,
                      label: t.pages.proxies.speedTest.upload,
                      value: _fmt(upValue),
                    ),
                  ),
                ],
              ),
              const Gap(12),
              // Ping only — the core exposes no jitter or loss to show here.
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Ping', style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                  const Gap(8),
                  Text(
                    pingShown > 0 ? '$pingShown ms' : '—',
                    style: theme.textTheme.titleLarge?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ],
              ),
              const Gap(16),
              // What the measured speed is good for — rough guides, not core data.
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _UsageMeter(icon: Icons.web_rounded, rating: _browsingDots(downValue)),
                  _UsageMeter(icon: Icons.sports_esports_rounded, rating: _gamingDots(pingShown)),
                  _UsageMeter(icon: Icons.ondemand_video_rounded, rating: _streamingDots(downValue)),
                  _UsageMeter(icon: Icons.videocam_rounded, rating: _callsDots(upValue, pingShown)),
                ],
              ),
              const Gap(8),
              SizedBox(
                height: 300,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: const Size.square(300),
                      painter: _OoklaGaugePainter(
                        fraction: _dialFraction(displayMbps),
                        track: theme.colorScheme.onSurface.withValues(alpha: .12),
                        arcStart: const Color(0xFF00D9FF),
                        arcEnd: const Color(0xFF2E7CF6),
                        needle: theme.colorScheme.onSurface.withValues(alpha: .7),
                        labelStyle:
                            theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant) ??
                            const TextStyle(),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _fmt(displayMbps),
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
                              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const Gap(16),
              // Server at the bottom: name + IP on the left, ISP + place
              // on the right — the shape of Ookla's server row.
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          serverName,
                          style: theme.textTheme.titleMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (serverIp != null)
                          Text(
                            serverIp,
                            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          org ?? country ?? '—',
                          style: theme.textTheme.titleMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                        ),
                        if (org != null && location != null)
                          Text(
                            location,
                            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                            textAlign: TextAlign.end,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const Gap(24),
              FilledButton(onPressed: busy ? null : runTest, child: Text(t.pages.proxies.speedTest.start)),
            ],
          ],
        ),
      ),
    );
  }
}

/// One of the top DOWNLOAD / UPLOAD columns: label with an arrow, live value.
class _TopSpeed extends StatelessWidget {
  const _TopSpeed({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: const Color(0xFF00D9FF)),
            const Gap(4),
            Flexible(
              child: Text(
                label.toUpperCase(),
                style: theme.textTheme.labelLarge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Gap(4),
            Text('Mbps', style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
        const Gap(4),
        Text(value, style: theme.textTheme.titleLarge?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
      ],
    );
  }
}

/// One usage icon (browsing / gaming / streaming / video calls) with its
/// 0–5 dot rating underneath.
class _UsageMeter extends StatelessWidget {
  const _UsageMeter({required this.icon, required this.rating});
  final IconData icon;
  final int rating;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const filled = Color(0xFF00D9FF);
    final empty = theme.colorScheme.onSurface.withValues(alpha: .18);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 30, color: theme.colorScheme.onSurfaceVariant),
        const Gap(6),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 5; i++) ...[
              if (i > 0) const Gap(3),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(shape: BoxShape.circle, color: i < rating ? filled : empty),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// Ookla's gauge: a 270-degree arc with fixed log-scale tick marks
/// (0 / 5 / 10 / 50 / 100 / 250 / 500 / 750 / 1000), a cyan-to-blue
/// gradient arc for the measured value, and a needle.
class _OoklaGaugePainter extends CustomPainter {
  _OoklaGaugePainter({
    required this.fraction,
    required this.track,
    required this.arcStart,
    required this.arcEnd,
    required this.needle,
    required this.labelStyle,
  });
  final double fraction;
  final Color track;
  final Color arcStart;
  final Color arcEnd;
  final Color needle;
  final TextStyle labelStyle;

  static const _start = math.pi * .75;
  static const _sweep = math.pi * 1.5;
  static const _ticks = [0.0, 5.0, 10.0, 50.0, 100.0, 250.0, 500.0, 750.0, 1000.0];

  static double _tickFraction(double tick) {
    if (tick <= 0) return 0;
    return (math.log(tick + 1) / math.log(1001)).clamp(0.0, 1.0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    // Room for the tick labels outside the arc.
    final radius = size.shortestSide / 2 - 34;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, _start, _sweep, false, base..color = track);
    if (fraction > 0) {
      final shader = SweepGradient(
        startAngle: _start,
        endAngle: _start + _sweep,
        colors: [arcStart, arcEnd],
      ).createShader(rect);
      canvas.drawArc(rect, _start, _sweep * fraction, false, base..shader = shader);
    }
    // Tick marks and labels, on the same log scale as the needle.
    final tickPaint = Paint()
      ..color = labelStyle.color ?? track
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (final tick in _ticks) {
      final f = _tickFraction(tick);
      final angle = _start + _sweep * f;
      final dir = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(center + dir * (radius + 10), center + dir * (radius + 18), tickPaint);
      final label = tick == tick.truncateToDouble() ? tick.toInt().toString() : tick.toString();
      final tp = TextPainter(
        text: TextSpan(text: label, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final at = center + dir * (radius + 30);
      tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
    }
    // The needle, pointing at the measured value.
    if (fraction > 0) {
      final angle = _start + _sweep * fraction;
      final dir = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        center,
        center + dir * (radius - 26),
        Paint()
          ..color = needle
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(center, 5, Paint()..color = needle);
    }
  }

  @override
  bool shouldRepaint(_OoklaGaugePainter old) =>
      old.fraction != fraction ||
      old.track != track ||
      old.arcStart != arcStart ||
      old.arcEnd != arcEnd ||
      old.needle != needle ||
      old.labelStyle != labelStyle;
}
