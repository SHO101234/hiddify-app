import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/utils/uri_utils.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Speed test: the real Ookla Speedtest site, embedded in a WebView.
///
/// The built-in test is gone on purpose. The core's speedTest calls
/// return near-instantly without transferring the requested bytes, so no
/// in-app test built on them can show real numbers: v1.0.6 computed
/// bytes/wall-time itself and exploded to 7.6/11.6 Gbps on a 20–30 Mbps
/// line, and v1.0.7's fallback — the core's own stored speed — still
/// came back wrong on-device. This is not a hidden core bug (upstream
/// AGENTS.md forbids hiding one): the app assumed something the core
/// never guaranteed, and the fix stops assuming it entirely.
///
/// Ookla's own page runs its test through the tunnel — the device's
/// traffic, WebView included, goes through the VPN — so the ping /
/// download / upload it shows are the VPN connection's real speeds, the
/// same numbers as testing on speedtest.net in a browser.
///
/// The Ookla page carries its own ads and a "get the app" banner; that
/// is their site, shown as-is. If it ever refuses to load inside a
/// WebView, the fallback is fast.com, not another in-app test.
class ZixoraSpeedPage extends HookConsumerWidget {
  const ZixoraSpeedPage({super.key});

  static final _speedtestUrl = Uri.parse('https://www.speedtest.net');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final theme = Theme.of(context);
    final loading = useState(true);
    final loadFailed = useState(false);

    final controller = useMemoized(
      () => WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageStarted: (_) {
              loading.value = true;
              loadFailed.value = false;
            },
            onPageFinished: (_) => loading.value = false,
            onWebResourceError: (error) {
              // Subresources (ads, trackers) fail all the time on this
              // page — only a main-frame failure means the test itself
              // did not load.
              if (error.isForMainFrame == true) {
                loading.value = false;
                loadFailed.value = true;
              }
            },
          ),
        )
        ..loadRequest(_speedtestUrl),
      [],
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(t.pages.proxies.speedTest.title),
        actions: [
          IconButton(icon: const Icon(Icons.refresh_rounded), tooltip: 'Reload', onPressed: () => controller.reload()),
          IconButton(
            icon: const Icon(Icons.open_in_new_rounded),
            tooltip: 'Open in browser',
            onPressed: () => UriUtils.tryLaunch(_speedtestUrl),
          ),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: controller),
          if (loading.value) const Center(child: CircularProgressIndicator()),
          if (loadFailed.value)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.wifi_off_rounded, size: 40),
                    const SizedBox(height: 12),
                    Text(
                      'Could not load the speed test. Check your connection and try again.',
                      style: theme.textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: () => controller.reload(), child: const Text('Retry')),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
