import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/features/proxy/active/active_proxy_notifier.dart';
import 'package:hiddify/features/proxy/active/ip_widget.dart';
import 'package:hiddify/features/proxy/model/proxy_entity.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Speed test: our own, in-app. No Ookla, no fast.com, no WebView.
///
/// How it measures: the app itself moves real bytes over plain HTTP
/// through the VPN tunnel (the device's traffic, this app's included,
/// goes through the sing-box tun) and measures bytes ÷ elapsed time.
/// The test server is Cloudflare's free public speed-test endpoint —
/// its name appears nowhere in the UI.
///
/// This deliberately NEVER calls the core's speedTest and NEVER trusts
/// the core's stored speed. That is the lesson of v1.0.6/v1.0.7: the
/// core's speedTest calls return near-instantly without transferring
/// the requested bytes, so v1.0.6's bytes/wall-time exploded to
/// 7.6/11.6 Gbps on a 20–30 Mbps line and v1.0.7's stored-speed
/// fallback still came back wrong on-device. v1.0.8 embedded Ookla in
/// a WebView instead, but Ookla refused to load inside a WebView
/// on-device (2026-12-03, error shown). So the test is now built
/// here, from our own bytes.
///
/// One test moves ~35 MB (25 MB down + 10 MB up), so it starts ONLY
/// when the user taps Start — never automatically on tab open.
class ZixoraSpeedPage extends HookConsumerWidget {
  const ZixoraSpeedPage({super.key});

  static final _pingUrl = Uri.parse('https://speed.cloudflare.com/__down?bytes=0');
  static final _downUrl = Uri.parse('https://speed.cloudflare.com/__down?bytes=25000000');
  static final _upUrl = Uri.parse('https://speed.cloudflare.com/__up');

  static const _downBytes = 25 * 1024 * 1024;
  static const _upBytes = 10 * 1024 * 1024;
  static const _phaseCap = Duration(seconds: 12);
  static const _uiThrottle = Duration(milliseconds: 200);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final theme = Theme.of(context);
    final card = ref.watch(activeProxyCardProvider);

    final phase = useState(_Phase.idle);
    final liveMbps = useState(0.0);
    final peakMbps = useState(0.0);
    final pingMs = useState<double?>(null);
    final downMbps = useState<double?>(null);
    final upMbps = useState<double?>(null);
    final error = useState<String?>(null);
    final cancel = useRef(false);
    final client = useRef<HttpClient?>(null);

    bool isRunning() => phase.value == _Phase.ping || phase.value == _Phase.download || phase.value == _Phase.upload;

    useEffect(
      () =>
          () => client.value?.close(force: true),
      const [],
    );

    void pushLive(double mbps) {
      liveMbps.value = mbps;
      if (mbps > peakMbps.value) peakMbps.value = mbps;
    }

    Future<void> startTest() async {
      if (isRunning()) return;
      cancel.value = false;
      error.value = null;
      pingMs.value = null;
      downMbps.value = null;
      upMbps.value = null;
      liveMbps.value = 0;
      peakMbps.value = 0;
      final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
      client.value = c;
      try {
        phase.value = _Phase.ping;
        final ping = await _runPing(c, () => cancel.value);
        if (cancel.value) return;
        pingMs.value = ping;

        phase.value = _Phase.download;
        final down = await _runDownload(c, pushLive, () => cancel.value);
        if (cancel.value) return;
        downMbps.value = down;
        liveMbps.value = 0;

        phase.value = _Phase.upload;
        final up = await _runUpload(c, pushLive, () => cancel.value);
        if (cancel.value) return;
        upMbps.value = up;
        liveMbps.value = 0;

        phase.value = _Phase.done;
      } catch (e) {
        if (!cancel.value) {
          error.value = e.toString();
          phase.value = _Phase.error;
        }
      } finally {
        c.close(force: true);
        client.value = null;
        if (cancel.value && phase.value != _Phase.done) {
          phase.value = _Phase.idle;
        }
      }
    }

    void stopTest() {
      cancel.value = true;
      client.value?.close(force: true);
    }

    final server = card?.server;
    final gaugeValue = isRunning() ? liveMbps.value : (phase.value == _Phase.done ? (downMbps.value ?? 0.0) : 0.0);
    final scaledPeak = peakMbps.value * 1.25;
    final gaugeMax = scaledPeak > 100.0 ? scaledPeak : 100.0;

    return Scaffold(
      appBar: AppBar(title: Text(t.pages.proxies.speedTest.title)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (server != null)
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      IPCountryFlag(
                        countryCode: server.hasIp ? server.ipinfo.countryCode : null,
                        organization: server.hasIp ? server.ipinfo.org : null,
                        size: 32,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          server.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              Text(
                'Not connected — this measures your direct connection.',
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
            const SizedBox(height: 24),
            Center(
              child: _SpeedGauge(valueMbps: gaugeValue, maxMbps: gaugeMax, label: _phaseLabel(phase.value)),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _ResultCell(label: 'Ping', value: pingMs.value == null ? '—' : '${pingMs.value!.round()} ms'),
                _ResultCell(
                  label: 'Download',
                  value: downMbps.value == null ? '—' : '${_fmtMbps(downMbps.value!)} Mbps',
                ),
                _ResultCell(label: 'Upload', value: upMbps.value == null ? '—' : '${_fmtMbps(upMbps.value!)} Mbps'),
              ],
            ),
            const SizedBox(height: 24),
            if (isRunning())
              FilledButton.icon(onPressed: stopTest, icon: const Icon(Icons.stop_rounded), label: const Text('Stop'))
            else if (phase.value == _Phase.done)
              FilledButton.icon(
                onPressed: startTest,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Test again'),
              )
            else
              FilledButton.icon(
                onPressed: startTest,
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Start test'),
              ),
            if (phase.value == _Phase.error && error.value != null) ...[
              const SizedBox(height: 16),
              Card(
                color: theme.colorScheme.errorContainer,
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Text(
                        'Could not run the speed test. Check your connection and try again.',
                        style: theme.textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(error.value!, style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              'One test uses about 35 MB of data.',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  static String _phaseLabel(_Phase phase) => switch (phase) {
    _Phase.idle => 'Tap Start to measure your connection',
    _Phase.ping => 'Measuring ping…',
    _Phase.download => 'Measuring download…',
    _Phase.upload => 'Measuring upload…',
    _Phase.done => 'Done',
    _Phase.error => 'Test failed',
  };

  static String _fmtMbps(double v) => v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
}

enum _Phase { idle, ping, download, upload, done, error }

/// Ping: 5 small requests, median round-trip time in ms.
Future<double> _runPing(HttpClient client, bool Function() isCancelled) async {
  final samples = <double>[];
  for (var i = 0; i < 5; i++) {
    if (isCancelled()) break;
    final sw = Stopwatch()..start();
    try {
      final req = await client.getUrl(ZixoraSpeedPage._pingUrl);
      final resp = await req.close();
      await resp.drain<void>();
      sw.stop();
      samples.add(sw.elapsedMicroseconds / 1000);
    } catch (_) {
      // A failed sample is dropped, not fatal.
    }
    if (i < 4) await Future.delayed(const Duration(milliseconds: 150));
  }
  if (samples.isEmpty) throw const HttpException('Ping failed: no response');
  samples.sort();
  return samples[samples.length ~/ 2];
}

/// Download: stream a 25 MB body, count bytes as they arrive.
/// Capped at ~12 s; the average uses whatever arrived by then.
Future<double> _runDownload(HttpClient client, void Function(double mbps) onLive, bool Function() isCancelled) async {
  final sw = Stopwatch()..start();
  final req = await client.getUrl(ZixoraSpeedPage._downUrl);
  final resp = await req.close();
  var bytes = 0;
  var lastPush = DateTime.now();
  final deadline = DateTime.now().add(ZixoraSpeedPage._phaseCap);
  await for (final chunk in resp) {
    if (isCancelled()) break;
    bytes += chunk.length;
    final now = DateTime.now();
    if (now.difference(lastPush) >= ZixoraSpeedPage._uiThrottle) {
      lastPush = now;
      final seconds = sw.elapsedMicroseconds / 1e6;
      if (seconds > 0) onLive(bytes * 8 / seconds / 1e6);
    }
    if (now.isAfter(deadline) || bytes >= ZixoraSpeedPage._downBytes) break;
  }
  sw.stop();
  final seconds = sw.elapsedMicroseconds / 1e6;
  return seconds > 0 ? bytes * 8 / seconds / 1e6 : 0;
}

/// Upload: POST a generated body (~10 MB, chunked so it can stop
/// early on the ~12 s cap), count bytes as they are written.
Future<double> _runUpload(HttpClient client, void Function(double mbps) onLive, bool Function() isCancelled) async {
  var sentBytes = 0;
  var lastPush = DateTime.now();
  final sw = Stopwatch()..start();
  final req = await client.postUrl(ZixoraSpeedPage._upUrl);
  // No contentLength: chunked transfer, so stopping early is legal.
  await req.addStream(
    _uploadBody(ZixoraSpeedPage._upBytes, isCancelled, DateTime.now().add(ZixoraSpeedPage._phaseCap), (
      sent,
      elapsedSec,
    ) {
      sentBytes = sent;
      final now = DateTime.now();
      if (now.difference(lastPush) >= ZixoraSpeedPage._uiThrottle && elapsedSec > 0) {
        lastPush = now;
        onLive(sent * 8 / elapsedSec / 1e6);
      }
    }),
  );
  final resp = await req.close();
  await resp.drain<void>();
  sw.stop();
  final seconds = sw.elapsedMicroseconds / 1e6;
  return seconds > 0 ? sentBytes * 8 / seconds / 1e6 : 0;
}

Stream<List<int>> _uploadBody(
  int targetBytes,
  bool Function() isCancelled,
  DateTime deadline,
  void Function(int sent, double elapsedSec) onProgress,
) async* {
  const chunkSize = 64 * 1024;
  final chunk = List<int>.filled(chunkSize, 0x61);
  final sw = Stopwatch()..start();
  var sent = 0;
  while (sent < targetBytes) {
    if (isCancelled() || DateTime.now().isAfter(deadline)) break;
    final n = math.min(chunkSize, targetBytes - sent);
    yield n == chunkSize ? chunk : chunk.sublist(0, n);
    sent += n;
    onProgress(sent, sw.elapsedMicroseconds / 1e6);
  }
  sw.stop();
}

/// Ookla-style gauge: 240° sweep, live needle, centre readout.
class _SpeedGauge extends StatelessWidget {
  const _SpeedGauge({required this.valueMbps, required this.maxMbps, required this.label});

  final double valueMbps;
  final double maxMbps;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 280,
      height: 210,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size(280, 210),
            painter: _GaugePainter(
              fraction: (valueMbps / maxMbps).clamp(0, 1).toDouble(),
              color: theme.colorScheme.primary,
              trackColor: theme.colorScheme.surfaceContainerHighest,
              tickColor: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Positioned(
            bottom: 34,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  valueMbps >= 100 ? valueMbps.toStringAsFixed(0) : valueMbps.toStringAsFixed(1),
                  style: theme.textTheme.displayMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
                Text('Mbps', style: theme.textTheme.titleMedium),
              ],
            ),
          ),
          Positioned(
            bottom: 0,
            child: Text(label, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ),
        ],
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({required this.fraction, required this.color, required this.trackColor, required this.tickColor});

  final double fraction;
  final Color color;
  final Color trackColor;
  final Color tickColor;

  static const _startAngle = math.pi * 0.75; // 135°
  static const _sweep = math.pi * 1.5; // 270°

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.62);
    final radius = size.width * 0.42;
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), _startAngle, _sweep, false, trackPaint);
    if (fraction > 0) {
      final valuePaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        _startAngle,
        _sweep * fraction,
        false,
        valuePaint,
      );
    }
    final tickPaint = Paint()
      ..color = tickColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (var i = 0; i <= 10; i++) {
      final a = _startAngle + _sweep * i / 10;
      final inner = center + Offset(math.cos(a), math.sin(a)) * (radius - 16);
      final outer = center + Offset(math.cos(a), math.sin(a)) * (radius - 26);
      canvas.drawLine(inner, outer, tickPaint);
    }
    final needleAngle = _startAngle + _sweep * fraction;
    final needlePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final tip = center + Offset(math.cos(needleAngle), math.sin(needleAngle)) * (radius - 30);
    canvas.drawLine(center, tip, needlePaint);
    canvas.drawCircle(center, 6, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _GaugePainter old) =>
      old.fraction != fraction || old.color != color || old.trackColor != trackColor;
}

class _ResultCell extends StatelessWidget {
  const _ResultCell({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 4),
        Text(value, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
      ],
    );
  }
}
