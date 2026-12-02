import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hiddify/core/theme/theme_extensions.dart';
import 'package:hiddify/features/connection/model/connection_status.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// How long the tunnel has been up, ticking once a second, under the connect
/// button. The core reports no start time, so the clock starts when this
/// widget first sees Connected; a resume blip restarts it.
class ConnectedTimer extends HookConsumerWidget {
  const ConnectedTimer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connected = ref.watch(
      connectionNotifierProvider.select((s) => s.valueOrNull is Connected),
    );
    final since = useRef<DateTime?>(null);
    final tick = useState(0);
    useEffect(() {
      if (!connected) {
        since.value = null;
        return null;
      }
      since.value ??= DateTime.now();
      final timer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => tick.value++,
      );
      return timer.cancel;
    }, [connected]);
    if (!connected || since.value == null) return const SizedBox.shrink();

    final d = DateTime.now().difference(since.value!);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        _format(d),
        style: theme.textTheme.titleMedium?.copyWith(
          color: theme.extension<ConnectionButtonTheme>()!.connectedColor!,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }

  static String _format(Duration d) {
    final h = d.inHours.toString().padLeft(2, '0');
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}
