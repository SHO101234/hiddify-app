import 'package:flutter/material.dart';
import 'package:hiddify/core/router/bottom_sheets/bottom_sheets_notifier.dart';
import 'package:hiddify/features/home/widget/connected_timer.dart';
import 'package:hiddify/features/home/widget/connection_button.dart';
import 'package:hiddify/features/home/widget/connection_stats_card.dart';
import 'package:hiddify/features/home/widget/server_card.dart';
import 'package:hiddify/features/home/widget/world_map_panel.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Zixora Premium home, redesigned from the sample the user picked:
/// the big circular Z button, the connected timer under it, the world map
/// with the server's country marked, the current server, and live
/// download/upload — instead of Hiddify's full-screen map background with
/// the button floating on it.
///
/// v1.0.4: the status header above the button is gone — the "Connected"
/// under the button (green, from the button itself) is the only status
/// label on Home. A fresh install with no subscription yet gets an "Add
/// subscription" card here, opening the same add sheet the connect button
/// opens (paste a key/URL, or scan a QR code).
class HomePage extends HookConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Only once the profiles stream has answered with "none": before that
    // the card hides rather than flashing for users who have a profile.
    final noProfile = ref.watch(hasAnyProfileProvider).value == false;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 16),
              const Center(child: ConnectionButton()),
              const Center(child: ConnectedTimer()),
              const SizedBox(height: 4),
              if (noProfile)
                Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text(
                          'Add your subscription to connect',
                          style: Theme.of(context).textTheme.titleMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () => ref
                              .read(bottomSheetsNotifierProvider.notifier)
                              .showAddProfile(),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Add subscription'),
                        ),
                      ],
                    ),
                  ),
                ),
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
