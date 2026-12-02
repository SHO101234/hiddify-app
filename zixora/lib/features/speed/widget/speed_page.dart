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
import 'package:hiddify/features/connection/model/connection_status.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/proxy/active/active_proxy_notifier.dart';
import 'package:hiddify/features/proxy/data/proxy_data_providers.dart';
import 'package:hiddify/features/proxy/widget/upload_speed.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Speed test, as the sample shows it: a gauge with the download speed, then
/// Ping / Download / Upload and the server it was measured through.
///
/// The numbers are REAL, measured by the core through the tunnel: the same
/// downloadTest / uploadTest the proxy rows use, run one after the other. The
/// gauge fills only to a measured value — while a test runs it shows the last
/// result (or 0) with a progress bar, never an animated guess.
///
/// 10 MB per test: the setting defaults to 1 MB, which a fast proxy finishes
/// in a fraction of a second — too short to read a speed from.
class ZixoraSpeedPage extends HookConsumerWidget {
  const ZixoraSpeedPage({super.key});

  static const _testBytes = 10 << 20;

  /// The gauge's full scale, in Mbit/s.
  static const _gaugeMaxMbps = 200.0;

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
    final phase = useState('');
    final downloadTesting = server?.downloadTesting ?? false;
    final uploadTesting = server?.uploadTesting ?? false;
    final busy = testing.value || downloadTesting || uploadTesting;

    final downMbps = (server?.downloadSpeed.toInt() ?? 0) * 8 / 1e6;
    final delay = server?.urlTestDelay ?? 0;
    final delayValid = ConnectionConst.isValidDelay(delay);

    Future<void> runTest() async {
      if (testing.value || !running) return;
      testing.value = true;
      final repo = ref.read(proxyRepositoryProvider);
      void fail() {
        ref
            .read(inAppNotificationControllerProvider)
            .showErrorToast(t.pages.proxies.upload.failed);
      }

      phase.value = t.pages.proxies.speedTest.download;
      await repo.downloadTest("", _testBytes).getOrElse((_) {
        fail();
        return unit;
      }).run();
      if (ref.read(activeProxyNotifierProvider).valueOrNull == null) {
        testing.value = false;
        phase.value = '';
        return;
      }
      phase.value = t.pages.proxies.speedTest.upload;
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
                        fraction: (downMbps / _gaugeMaxMbps).clamp(0.0, 1.0),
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
                          downMbps <= 0
                              ? '—'
                              : formatMbps(server!.downloadSpeed.toInt()),
                          style: theme.textTheme.displayMedium?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text('Mbps', style: theme.textTheme.titleMedium),
                        if (busy)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              phase.value.isEmpty
                                  ? '…'
                                  : '${t.pages.proxies.speedTest.title} · ${phase.value}',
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
                value: delay == 0 ? '—' : '$delay ms',
                color: delay == 0
                    ? theme.colorScheme.onSurfaceVariant
                    : (delayValid ? green : theme.colorScheme.error),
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
                value: server == null
                    ? '—'
                    : (server.tagDisplay.isEmpty
                          ? server.tag
                          : server.tagDisplay),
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
