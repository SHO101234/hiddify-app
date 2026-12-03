import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hiddify/core/theme/theme_extensions.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/stats/notifier/stats_notifier.dart';
import 'package:hiddify/utils/number_formatters.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Live download / upload, measured here from the core's cumulative
/// totals — NOT from the stats stream's own per-second rate fields.
/// Those rate fields do not track real throughput on-device: the card
/// stayed at KB/s on a 20 Mbps line while the phone's status bar showed
/// far more, and the Speed-test gauge (same fields) did not move live
/// either. The core sends the cumulative totals with every sample, so
/// the rate is derived from (total now − total before) over real elapsed
/// time: still the core's own measured bytes, never invented numbers.
/// A stalled stream shows 0 (no new bytes in the last second) instead of
/// a frozen stale value, and a burst of late samples averages over the
/// real gap instead of showing one idle second's slice. Counters reset
/// on reconnect: a negative delta re-baselines instead of going negative.
/// Only while the tunnel runs.
class ConnectionStatsCard extends HookConsumerWidget {
  const ConnectionStatsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final running = ref.watch(
      connectionNotifierProvider.select(
        (s) => s.valueOrNull?.isRunning ?? false,
      ),
    );
    // Watch the cumulative totals (fields 8/9 of SystemInfo) so the
    // stats provider stays subscribed; the timer below reads them too.
    // The selected value itself is not displayed — the sampler derives
    // the rate from it over real time.
    ref.watch(
      statsNotifierProvider.select((stats) {
        final s = stats.valueOrNull;
        return s == null ? (0, 0) : (s.downlinkTotal.toInt(), s.uplinkTotal.toInt());
      }),
    );
    // Last totals seen + when, and the derived live rate in bytes/second.
    final prevRef = useRef<(int, int, DateTime)?>(null);
    final rate = useState((0.0, 0.0));

    useEffect(() {
      if (!running) {
        prevRef.value = null;
        rate.value = (0.0, 0.0);
        return null;
      }
      final timer = Timer.periodic(const Duration(seconds: 1), (_) {
        final s = ref.read(statsNotifierProvider).valueOrNull;
        if (s == null) {
          prevRef.value = null;
          rate.value = (0.0, 0.0);
          return;
        }
        final now = DateTime.now();
        final cur = (s.downlinkTotal.toInt(), s.uplinkTotal.toInt());
        final prev = prevRef.value;
        if (prev == null) {
          prevRef.value = (cur.$1, cur.$2, now);
          return;
        }
        final dt = now.difference(prev.$3).inMilliseconds / 1000;
        if (dt <= 0) return;
        final dDown = cur.$1 - prev.$1;
        final dUp = cur.$2 - prev.$2;
        if (dDown < 0 || dUp < 0) {
          // Counters reset (reconnect): re-baseline, never negative.
          prevRef.value = (cur.$1, cur.$2, now);
          rate.value = (0.0, 0.0);
          return;
        }
        rate.value = (dDown / dt, dUp / dt);
        prevRef.value = (cur.$1, cur.$2, now);
      });
      return timer.cancel;
    }, [running]);

    if (!running) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final green = theme.extension<ConnectionButtonTheme>()!.connectedColor!;
    // Honest units via the existing formatter (B/s, KiB/s, MiB/s).
    final down = rate.value.$1.round().speed();
    final up = rate.value.$2.round().speed();

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: _Stat(
                icon: Icons.arrow_downward_rounded,
                color: green,
                label: 'Download',
                value: down,
              ),
            ),
            Expanded(
              child: _Stat(
                icon: Icons.arrow_upward_rounded,
                color: theme.colorScheme.primary,
                label: 'Upload',
                value: up,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
