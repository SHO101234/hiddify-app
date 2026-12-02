import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hiddify/core/model/constants.dart';
import 'package:hiddify/core/theme/theme_extensions.dart';
import 'package:hiddify/features/proxy/active/active_proxy_notifier.dart';
import 'package:hiddify/features/proxy/active/ip_widget.dart';
import 'package:hiddify/features/proxy/model/proxy_entity.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// The current server, as the sample shows it: flag, name, delay in ms.
/// A tap opens the proxy list, where the server is picked. Nothing shows
/// until the core has sent its list (i.e. while disconnected).
class ServerCard extends HookConsumerWidget {
  const ServerCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final card = ref.watch(activeProxyCardProvider);
    if (card == null) return const SizedBox.shrink();
    final server = card.server;
    final delay = server.urlTestDelay;
    final valid = ConnectionConst.isValidDelay(delay);
    final green = theme.extension<ConnectionButtonTheme>()!.connectedColor!;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.goNamed('proxies'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              IPCountryFlag(
                countryCode: server.hasIp ? server.ipinfo.countryCode : null,
                organization: server.hasIp ? server.ipinfo.org : null,
                size: 36,
                radius: 8,
              ),
              const Gap(12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      server.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(
                      valid ? '$delay ms' : (delay == 0 ? '…' : 'timeout'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: valid
                            ? green
                            : (delay == 0
                                  ? theme.colorScheme.onSurfaceVariant
                                  : theme.colorScheme.error),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
