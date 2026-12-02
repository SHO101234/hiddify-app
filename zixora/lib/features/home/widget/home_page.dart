import 'package:flutter/material.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/theme/theme_extensions.dart';
import 'package:hiddify/features/connection/model/connection_status.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/home/widget/connected_timer.dart';
import 'package:hiddify/features/home/widget/connection_button.dart';
import 'package:hiddify/features/home/widget/connection_stats_card.dart';
import 'package:hiddify/features/home/widget/server_card.dart';
import 'package:hiddify/features/home/widget/world_map_panel.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Zixora Premium home, redesigned from the sample the user picked:
/// status at the top, the big circular Z button, the connected timer under
/// it, the world map with the server's country marked, the current server,
/// and live download/upload — instead of Hiddify's full-screen map
/// background with the button floating on it.
class HomePage extends HookConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final theme = Theme.of(context);
    final connection = ref.watch(connectionNotifierProvider).valueOrNull;
    final connected = connection is Connected;
    final green = theme.extension<ConnectionButtonTheme>()!.connectedColor!;
    final label = connection?.present(t) ?? t.connection.tapToConnect;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: connected ? green : theme.colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Center(child: ConnectionButton(size: 200)),
              const Center(child: ConnectedTimer()),
              const SizedBox(height: 4),
              const WorldMapPanel(),
              const ServerCard(),
              const ConnectionStatsCard(),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
