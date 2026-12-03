import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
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
/// ping (the core's url test) first, then download / upload in 10 MB
/// chunks until each phase has run at least ~6 s (or 50 MB is spent), with
/// the gauge following the core's stats stream live. A single 10 MB chunk
/// lasts ~1 s at 75 Mbps, so one call alone is over before the needle
/// moves — the old test only ever showed the final number. The longer
/// phases are what make the dial visibly work while it tests.
///
/// v1.0.7: the result of each phase is the CORE's own stored speed
/// (server.downloadSpeed/uploadSpeed), re-read fresh after the phase's
/// test calls finish. v1.0.6 computed bytes/wall-time itself, assuming
/// each speedTest call moves exactly the requested 10 MB — the core's
/// calls return near-instantly without moving that data, so the division
/// exploded to 7.6/11.6 Gbps on a 20–30 Mbps line. That app-side
/// assumption is gone entirely: the core's measurement is the result,
/// and 0/unset shows '—'. This is not a hidden core bug (upstream
/// AGENTS.md forbids hiding one): the app assumed something the core
/// never guaranteed, and the fix uses the core's own measurement.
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

  /// One test chunk. A phase runs chunks back to back until it has lasted
  /// at least [_minPhaseSeconds] — long enough to watch the dial move —
  /// or [_maxPhaseBytes] is spent, so a very fast connection does not
  /// burn hundreds of megabytes. On the user's 20–30 Mbps lines a phase
  /// is ~6–8 s; at 75 Mbps it is ~5 s (byte cap), still watchable.
  static const _chunkBytes = 10 << 20;
  static const _minPhaseSeconds = 6;
  static const _maxPhaseBytes = 50 << 20;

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
    // The phase results (Mbit/s): the core's stored speed after this
    // test's phase, re-read fresh (see readCoreSpeedAfterPhase below).
    // 0 = no finished phase yet; the core's stored speed from an earlier
    // test is used then.
    final downResult = useState(0.0);
    final upResult = useState(0.0);
    // The newest stats sample; the 200 ms timer eases liveMbps towards it.
    final targetRef = useRef(0.0);
    // The last cumulative totals seen, for the live-rate sampler below.
    final prevTotalsRef = useRef<(int, int, DateTime)?>(null);

    // The core's stats stream, once a second. The live rate is derived
    // here from the cumulative totals (fields 8/9), NOT from the
    // stream's own per-second rate fields (6/7): on-device those do not
    // track real throughput — the Home card stays at KB/s on a 20 Mbps
    // line, and this gauge did not move live either. Same root cause.
    // Totals over real elapsed time are the true measured throughput.
    final stats = ref.watch(statsNotifierProvider).valueOrNull;
    final downTotal = stats?.downlinkTotal.toInt() ?? 0;
    final upTotal = stats?.uplinkTotal.toInt() ?? 0;
    useEffect(() {
      if (!testing.value) return null;
      final now = DateTime.now();
      final prev = prevTotalsRef.value;
      if (prev != null) {
        final dt = now.difference(prev.$3).inMilliseconds / 1000;
        if (dt > 0) {
          final dDown = downTotal - prev.$1;
          final dUp = upTotal - prev.$2;
          // Counters reset on reconnect: a negative delta re-baselines
          // instead of showing a negative rate.
          final current = switch (phase.value) {
            'download' => dDown >= 0 ? dDown / dt * 8 / 1e6 : 0.0,
            'upload' => dUp >= 0 ? dUp / dt * 8 / 1e6 : 0.0,
            _ => 0.0,
          };
          // Between 10 MB chunks the tunnel is briefly idle and a sample
          // can read 0; holding the last rate keeps the needle from
          // crashing to zero between chunks.
          if (current > 0) targetRef.value = current;
        }
      }
      prevTotalsRef.value = (downTotal, upTotal, now);
      return null;
    }, [downTotal, upTotal, testing.value, phase.value]);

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
    // otherwise a column shows this test's phase result when it has one,
    // falling back to the core's stored speed from an earlier test.
    final downValue = testing.value && phase.value == 'download'
        ? liveMbps.value
        : (downResult.value > 0 ? downResult.value : downMbps);
    final upValue = testing.value && phase.value == 'upload'
        ? liveMbps.value
        : (upResult.value > 0 ? upResult.value : upMbps);
    final displayMbps = testing.value ? liveMbps.value : (downResult.value > 0 ? downResult.value : downMbps);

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
      downResult.value = 0;
      upResult.value = 0;
      prevTotalsRef.value = null;
      final repo = ref.read(proxyRepositoryProvider);
      void fail() {
        ref.read(inAppNotificationControllerProvider).showErrorToast(t.pages.proxies.upload.failed);
      }

      // One phase (download or upload): 10 MB chunks back to back until
      // the phase has run at least [_minPhaseSeconds] or [_maxPhaseBytes]
      // is spent. The chunks refresh the core's own speed measurement and
      // keep the gauge moving; the result itself is read from the core
      // afterwards (see readCoreSpeedAfterPhase) — never computed here
      // from assumed bytes over wall time (v1.0.6's 7.6 Gbps bug).
      // A failed chunk ends the phase (toast already shown).
      Future<void> runPhase(bool download) async {
        var phaseBytes = 0;
        final phaseStart = DateTime.now();
        while (true) {
          final phaseElapsed = DateTime.now().difference(phaseStart);
          if (phaseElapsed >= const Duration(seconds: _minPhaseSeconds) || phaseBytes >= _maxPhaseBytes) {
            break;
          }
          final result = download
              ? await repo.downloadTest("", _chunkBytes).run()
              : await repo.uploadTest("", _chunkBytes).run();
          if (result.isRight()) {
            phaseBytes += _chunkBytes;
          } else {
            fail();
            break;
          }
        }
      }

      // The core's stored speed for the phase that just ran, re-read
      // fresh from the active proxy. The core pushes the new speed over
      // its outbound-list stream, which can lag the last test call's
      // return, so this waits briefly for the settled value (test flag
      // clear and a positive speed); on timeout it returns whatever the
      // core holds now, clamped to 0 — shown as '—', never a stale or
      // invented number.
      Future<double> readCoreSpeedAfterPhase(bool download) async {
        double readSpeed() {
          final s = ref.read(activeProxyNotifierProvider).valueOrNull;
          if (s == null) return 0;
          final bytes = (download ? s.downloadSpeed : s.uploadSpeed).toInt();
          final mbps = bytes * 8 / 1e6;
          return mbps > 0 ? mbps : 0;
        }

        final deadline = DateTime.now().add(const Duration(seconds: 3));
        while (DateTime.now().isBefore(deadline)) {
          final s = ref.read(activeProxyNotifierProvider).valueOrNull;
          final testing = s != null && (download ? s.downloadTesting : s.uploadTesting);
          if (!testing && readSpeed() > 0) return readSpeed();
          await Future.delayed(const Duration(milliseconds: 200));
        }
        return readSpeed();
      }

      try {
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
        await runPhase(true);
        downResult.value = await readCoreSpeedAfterPhase(true);
        if (ref.read(activeProxyNotifierProvider).valueOrNull == null) return;
        phase.value = 'upload';
        await runPhase(false);
        upResult.value = await readCoreSpeedAfterPhase(false);
      } finally {
        testing.value = false;
        phase.value = '';
      }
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
