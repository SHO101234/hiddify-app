#!/usr/bin/env bash
# Zixora Premium rebrand overlay — applies to a pristine Hiddify v5.9.15 checkout.
# Run from the repo root (the CI workflow runs ./zixora/rebrand.sh after checking
# out v5.9.15 and fetching zixora/ from fork main). Idempotent? NO — run once per
# pristine checkout; every edit fails loudly if its anchor is missing or duplicated.
set -euo pipefail

# Windows runners default Python stdio to cp1252, which cannot print the
# Persian brand string below — force UTF-8 stdio for every python3 call.
export PYTHONIOENCODING=utf-8

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
echo "rebrand: repo root $ROOT"

python3 - <<'PYEOF'
import json
import shutil
import sys
from pathlib import Path

# Same fix inside Python: the rebrand prints a Persian string (fa.i18n.json),
# and a cp1252 stdout would crash the run (UnicodeEncodeError).
sys.stdout.reconfigure(encoding="utf-8")
sys.stderr.reconfigure(encoding="utf-8")

def replace_once(path, old, new):
    p = Path(path)
    text = p.read_text(encoding="utf-8")
    n = text.count(old)
    if n != 1:
        sys.exit(f"FAIL: {path}: anchor found {n}x (expected exactly 1): {old!r}")
    p.write_text(text.replace(old, new), encoding="utf-8")
    print(f"  ok {path}: {old[:60]!r} -> {new[:60]!r}")

def replace_sub(path, old, new, expect):
    """Replace inside a JSON string VALUE only (keys untouched)."""
    p = Path(path)
    data = json.loads(p.read_text(encoding="utf-8"))
    count = [0]
    def walk(v):
        if isinstance(v, str):
            if old in v:
                count[0] += v.count(old)
                return v.replace(old, new)
            return v
        if isinstance(v, list):
            return [walk(x) for x in v]
        if isinstance(v, dict):
            return {k: walk(x) for k, x in v.items()}
        return v
    data = walk(data)
    # Round-trip fidelity: the dump must byte-match the original apart from our edits.
    p.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"  ok {path}: {count[0]}x {old!r} -> {new!r} (values only)")
    return count[0]

print("== version: Zixora Premium 1.0.0 (version reset for customers — same code as 1.0.13) ==")
# versionCode 50930: one above v1.0.13's 50929, so this installs as an
# update over it (same release key) instead of refusing.
# NOTE: pubspec needs full semver (major.minor.patch) — "1.0+50916" is REJECTED
# by `flutter pub get` ("Invalid version number"), so it is 1.0.0+50930.
# The header will show "1.0.0".
replace_once("pubspec.yaml",
             "version: 5.9.15+50915",
             "version: 1.0.0+50930")

print("== applicationId / label / shortcuts ==")
replace_once("android/app/build.gradle",
             'applicationId "app.hiddify.com"',
             'applicationId "com.zixora.premium"')
replace_once("android/app/src/main/AndroidManifest.xml",
             'android:label="Hiddify"',
             'android:label="Zixora Premium"')
replace_once("android/app/src/main/res/xml/shortcuts.xml",
             'android:targetPackage="app.hiddify.com"',
             'android:targetPackage="com.zixora.premium"')

print("== launcher / banner background colours ==")
replace_once("android/app/src/main/res/values/ic_launcher_background.xml",
             "#F0F3FA", "#091F5B")
replace_once("android/app/src/main/res/values/ic_banner_background.xml",
             "#F0F3FA", "#091F5B")

print("== constants.dart (brand + links) ==")
C = "lib/core/model/constants.dart"
for old, new in [
    ('static const appName = "Hiddify";', 'static const appName = "Zixora Premium";'),
    ('static const githubUrl = "https://github.com/hiddify/hiddify-next";',
     'static const githubUrl = "https://github.com/SHO101234/hiddify-app";'),
    ('static const licenseUrl = "https://github.com/hiddify/hiddify-next?tab=License-1-ov-file#readme";',
     'static const licenseUrl = "https://github.com/SHO101234/hiddify-app?tab=License-1-ov-file#readme";'),
    ('static const githubReleasesApiUrl = "https://api.github.com/repos/hiddify/hiddify-app/releases";',
     'static const githubReleasesApiUrl = "https://api.github.com/repos/SHO101234/hiddify-app/releases";'),
    ('static const githubLatestReleaseUrl = "https://github.com/hiddify/hiddify-app/releases/latest";',
     'static const githubLatestReleaseUrl = "https://github.com/SHO101234/hiddify-app/releases/latest";'),
    ('static const telegramChannelUrl = "https://t.me/hiddify";',
     'static const telegramChannelUrl = "https://t.me/zixoravpn";'),
    ('static const telegramChannelHandle = "@hiddify";',
     'static const telegramChannelHandle = "@zixoravpn";'),
    ('static const telegramChannelAppUrl = "tg://resolve?domain=hiddify";',
     'static const telegramChannelAppUrl = "tg://resolve?domain=zixoravpn";'),
    ('static const bugReportGithubIssueUrl = "https://github.com/hiddify/hiddify-app/issues/new";',
     'static const bugReportGithubIssueUrl = "https://github.com/SHO101234/hiddify-app/issues/new";'),
]:
    replace_once(C, old, new)

print("== support links: Telegram CS bot + Facebook Page (About page rows) ==")
# Titles are hardcoded English (no new slang keys -> no codegen risk); the
# Telegram channel row above already points at @zixoravpn via constants.
replace_once(C,
             '  static const bugReportEmail = "bug@hiddify.com";',
             '  /// Zixora customer service bot (Telegram) + Facebook Page.\n'
             '  static const customerServiceTelegramUrl = "https://t.me/ZixoracustomerserviceBot";\n'
             '  static const customerServiceTelegramAppUrl = "tg://resolve?domain=ZixoracustomerserviceBot";\n'
             '  static const facebookPageUrl = "https://www.facebook.com/zixorapremium";\n'
             '  static const bugReportEmail = "bug@hiddify.com";')
replace_once("lib/features/about/widget/about_page.dart",
             "              ListTile(\n                title: Text(t.pages.about.termsAndConditions),",
             "              ListTile(\n                title: const Text('Customer Service'),\n                trailing: const Icon(FluentIcons.open_24_regular),\n                onTap: () async {\n                  await UriUtils.tryLaunchAppOrWeb(\n                    Uri.parse(Constants.customerServiceTelegramAppUrl),\n                    Uri.parse(Constants.customerServiceTelegramUrl),\n                  );\n                },\n              ),\n              ListTile(\n                title: const Text('Facebook Page'),\n                trailing: const Icon(FluentIcons.open_24_regular),\n                onTap: () async {\n                  await UriUtils.tryLaunch(Uri.parse(Constants.facebookPageUrl));\n                },\n              ),\n              ListTile(\n                title: Text(t.pages.about.termsAndConditions),")

print("== splash logo (native_splash + pubspec) ==")
replace_once("lib/core/widget/native_splash.dart",
             "SvgPicture.asset('assets/images/logo.svg', width: 96, height: 96)",
             "Image.asset('assets/images/zixora_logo.png', width: 96, height: 96)")
replace_once("lib/core/widget/native_splash.dart",
             "import 'package:flutter_svg/flutter_svg.dart';\n",
             "")
replace_once("pubspec.yaml",
             "    - assets/images/logo.svg",
             "    - assets/images/logo.svg\n    - assets/images/zixora_logo.png\n    - assets/images/zixora_z_mark.png")
# v1.0.10: the Nowruz artwork leaves the bundle (the gradient Z shows all
# year now; see the button section below). Removing the lines here stops
# flutter_gen emitting connectNorouz/disconnectNorouz, so the code
# references must go too — they do, in the same version.
replace_once("pubspec.yaml",
             "    - assets/images/connect_norouz.PNG\n    - assets/images/disconnect_norouz.PNG\n",
             "")

print("== in-app logo (flutter_gen renames a logo.svg+logo.png clash to logoSvg/logoPng, killing Assets.images.logo) ==")
print("   -> one Z asset, zixora_logo.png; the five Assets.images.logo call sites move to it.")
replace_once("lib/features/about/widget/about_page.dart",
             "Assets.images.logo.svg(width: 64, height: 64),",
             "Assets.images.zixoraLogo.image(width: 64, height: 64),")
# NOTE: no home_page.dart edit here — v1.0.3 replaces the whole page (see the
# "home redesign" section below); the new page has no logo asset.
replace_once("lib/features/intro/widget/intro_page.dart",
             "return Assets.images.logo.svg(width: size, height: size);",
             "return Assets.images.zixoraLogo.image(width: size, height: size);")
replace_once("lib/features/common/qr_code_dialog.dart",
             "Assets.images.logo.svg(colorFilter: ColorFilter.mode(colors.onPrimary, BlendMode.srcIn))",
             "Assets.images.zixoraLogo.image(color: colors.onPrimary, colorBlendMode: BlendMode.srcIn)")
replace_once("lib/features/proxy/widget/proxy_tile.dart",
             "child: Assets.images.logo.svg(\n              width: size,\n              height: size,\n              colorFilter: ColorFilter.mode(colors[b], BlendMode.srcIn),\n            ),",
             "child: Assets.images.zixoraLogo.image(\n              width: size,\n              height: size,\n              color: colors[b],\n              colorBlendMode: BlendMode.srcIn,\n            ),")

print("== connect-button logo: Z mark replaces the code-painted Hi mark ==")
# The big centre button does NOT use an image asset: EclipseButtonPainter
# draws Hiddify's "Hi" mark from SVG path data (_HiLogo). Replace the whole
# class with the Z mark traced from z_logo_clean.png (same 64x64 space).
def replace_span(path, start, end, new):
    p = Path(path)
    text = p.read_text(encoding="utf-8")
    si = text.find(start)
    ei = text.find(end, si + len(start)) if si != -1 else -1
    if si == -1 or ei == -1 or text.count(start) != 1 or text.count(end) != 1:
        sys.exit(f"FAIL: {path}: span markers not found exactly once: {start[:40]!r} / {end[:40]!r}")
    ei += len(end)
    p.write_text(text[:si] + new + text[ei:], encoding="utf-8")
    print(f"  ok {path}: replaced span {start[:40]!r}..{end[:40]!r}")

Z_LOGO_CLASS = '''abstract final class _HiLogo {
  // Zixora: the Z mark replaces Hiddify's "Hi" mark. Traced from
  // z_logo_clean.png into the same 64x64 space, in three pieces: the top
  // bar + diagonal (h), the bottom bar (stem); there is no dot.
  static final dot = _svgPath('');

  static final h = _svgPath(
    'M4.7 4.4 L27.6 4.4 L23.2 16.0 L8.8 15.6 Z '
    'M32.4 5.3 L50.2 15.6 L31.1 54.5 L6.0 54.3 Z',
  );

  static final stem = _svgPath('M40.8 43.2 L54.1 42.9 L59.6 54.3 L35.5 54.3 Z');

  static final all = Path.combine(PathOperation.union, h, stem);

  static Path pathOf(int part) => part < 2 ? h : (part == 2 ? stem : dot);

  static Rect clipOf(int part) => switch (part) {
    0 => const Rect.fromLTRB(3, 3, 29, 17),
    1 => const Rect.fromLTRB(5, 4, 52, 56),
    _ => const Rect.fromLTRB(-2, -2, 66, 66),
  };

  static const tops = [4.4, 5.3, 42.9, 54.3];
  static const bottoms = [16.0, 54.5, 54.3, 54.3];
  static const centersX = [16.1, 29.9, 47.5, 32.0];

  /// The signal bar each part belongs to: the stem and the dot are the third.
  static const bar = [0, 1, 2, 2];

  /// The order the parts light up in: the dot just after the stem.
  static const rank = [0.0, 1.0, 2.0, 2.6];
}'''
replace_span("lib/features/home/widget/eclipse_button_painter.dart",
             "abstract final class _HiLogo {",
             "  static const rank = [0.0, 1.0, 2.0, 2.6];\n}",
             Z_LOGO_CLASS)

print("== theme colours (zixora palette; system dynamic colour ignored) ==")
# Hiddify seeds its Material 3 scheme from 0xFF293CA0; the app also lets the
# system dynamic colour override the seed (DynamicColorBuilder), which would
# hide the brand colours on the user's phone — pass null so the seed wins.
replace_once("lib/core/theme/app_theme.dart",
             "ColorScheme.fromSeed(seedColor: const Color(0xFF293CA0));",
             "ColorScheme.fromSeed(seedColor: const Color(0xFF334DAE));")
replace_once("lib/core/theme/app_theme.dart",
             "ColorScheme.fromSeed(seedColor: const Color(0xFF293CA0), brightness: Brightness.dark);",
             "ColorScheme.fromSeed(seedColor: const Color(0xFF334DAE), brightness: Brightness.dark);")
replace_once("lib/core/theme/theme_extensions.dart",
             "idleColor: Color(0xFF4a4d8b),",
             "idleColor: Color(0xFF334DAE),")
# The same two lines also exist in a commented-out block below (themeMode
# AFTER them there, BEFORE them here) — anchor on the 3-line live block.
replace_once("lib/features/app/widget/app.dart",
             "                  themeMode: themeMode.flutterThemeMode,\n                  theme: theme.lightTheme(lightColorScheme),\n                  darkTheme: theme.darkTheme(darkColorScheme),",
             "                  themeMode: themeMode.flutterThemeMode,\n                  theme: theme.lightTheme(null),\n                  darkTheme: theme.darkTheme(null),")

print("== connect-button colours (v1.0.2: connected Z blue, rays green) ==")
# His order 2026-12-02: when connected, the Z must be BLUE (not the green
# connectedColor), and the radiating rings beside it must be GREEN.
# Surgical, button-only: the theme's connectedColor stays green for the
# other status indicators (health sheet, proxy card, delay indicator).
# The degraded (amber) and hop-pending (0xFF455FE9) arms are untouched.
replace_once("lib/features/home/widget/connection_button.dart",
             "        _Look.connected => buttonTheme.connectedColor!,",
             "        _Look.connected => const Color(0xFF334DAE),")
# The ripple ring ("One ring that leaves the button and fades") uses the
# frame colour (x.col) — now blue — so pin it to the old connected green.
replace_once("lib/features/home/widget/eclipse_button_painter.dart",
             "  x.ripple(s, x.col, duration: 1.4);",
             "  x.ripple(s, const Color(0xFF44a334), duration: 1.4);")

print("== home redesign (v1.0.3): new Home, 4 tabs, themes, green connected Z ==")
# His verdict on v1.0.2: colours alone do not fix it — the Home layout itself
# is Hiddify's. New Home follows the sample he picked: status header, big Z
# button, connected timer, world map with the server's country marked, server
# card, live download/upload. Bottom nav becomes Home / Customer Service /
# Speed / Settings (mobile only; the desktop rail is untouched).
# --- connected Z: green again (reverts the v1.0.2 blue) ---
# The v1.0.2 step above pinned the connected arm to 0xFF334DAE; put the theme
# connectedColor (green 0xFF44a334) back. The green ripple stays.
replace_once("lib/features/home/widget/connection_button.dart",
             "        _Look.connected => const Color(0xFF334DAE),",
             "        _Look.connected => buttonTheme.connectedColor!,")
# --- theme names + default ---
# Four themes, mapped onto the four existing modes (no new enum value, no
# slang/codegen risk): Black = black, Navy Blue = dark (the brand-navy dark
# theme, already seeded from 0xFF334DAE by the theme-colours step), Light
# Blue = light, White = system (follows the phone; white on a light-mode
# phone). Default is Navy Blue.
replace_once("lib/core/theme/app_theme_mode.dart",
             "    system => t.pages.settings.general.themeModes.system,\n    light => t.pages.settings.general.themeModes.light,\n    dark => t.pages.settings.general.themeModes.dark,\n    black => t.pages.settings.general.themeModes.black,",
             "    system => 'White',\n    light => 'Light Blue',\n    dark => 'Navy Blue',\n    black => 'Black',")
replace_once("lib/core/theme/theme_preferences.dart",
             "    if (persisted == null) return AppThemeMode.system;",
             "    // Zixora default: Navy Blue (was: system).\n    if (persisted == null) return AppThemeMode.dark;")
# --- new overlay files ---
for _src, _dst in [
    ("zixora/lib/features/home/widget/home_page.dart", "lib/features/home/widget/home_page.dart"),
    ("zixora/lib/features/home/widget/world_map_panel.dart", "lib/features/home/widget/world_map_panel.dart"),
    ("zixora/lib/features/home/widget/server_card.dart", "lib/features/home/widget/server_card.dart"),
    ("zixora/lib/features/home/widget/connection_stats_card.dart", "lib/features/home/widget/connection_stats_card.dart"),
    ("zixora/lib/features/home/widget/connected_timer.dart", "lib/features/home/widget/connected_timer.dart"),
    ("zixora/lib/features/support/widget/support_page.dart", "lib/features/support/widget/support_page.dart"),
    ("zixora/lib/features/speed/widget/speed_page.dart", "lib/features/speed/widget/speed_page.dart"),
    # v1.0.7: Renew (packages provider + bottom sheet).
    ("zixora/lib/features/renew/renew_packages.dart", "lib/features/renew/renew_packages.dart"),
    ("zixora/lib/features/renew/widget/renew_sheet.dart", "lib/features/renew/widget/renew_sheet.dart"),
]:
    _s, _d = Path(_src), Path(_dst)
    if not _s.exists():
        sys.exit(f"FAIL: overlay file missing: {_s}")
    _d.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(_s, _d)
    print(f"  copied {_s} -> {_d}")
# --- bottom nav: 4 tabs on mobile (Home / Customer Service / Speed / Settings) ---
# The two new branches are mobile-only and sit between Home and Settings, so
# the branch order matches the mobile bottom nav exactly; the desktop rail
# (Home / Profiles / Settings / Logs / About) is untouched.
replace_once("lib/core/router/go_router/routing_config_notifier.dart",
             "import 'package:hiddify/features/home/widget/home_page.dart';",
             "import 'package:hiddify/features/home/widget/home_page.dart';\nimport 'package:hiddify/features/speed/widget/speed_page.dart';\nimport 'package:hiddify/features/support/widget/support_page.dart';")
replace_once("lib/core/router/go_router/routing_config_notifier.dart",
             "final branchesScope = <String, FocusScopeNode>{\n  'home': FocusScopeNode(),\n  'profiles': FocusScopeNode(),\n  'settings': FocusScopeNode(),\n  'logs': FocusScopeNode(),\n  'about': FocusScopeNode(),\n};",
             "final branchesScope = <String, FocusScopeNode>{\n  'home': FocusScopeNode(),\n  'profiles': FocusScopeNode(),\n  'support': FocusScopeNode(),\n  'speed': FocusScopeNode(),\n  'settings': FocusScopeNode(),\n  'logs': FocusScopeNode(),\n  'about': FocusScopeNode(),\n};")
replace_once("lib/core/router/go_router/routing_config_notifier.dart",
             "    ? ['home', 'settings'][index]",
             "    ? ['home', 'support', 'speed', 'settings'][index]")
replace_once("lib/core/router/go_router/routing_config_notifier.dart",
             "    ? ['home', 'settings'].indexOf(name)",
             "    ? ['home', 'support', 'speed', 'settings'].indexOf(name)")
replace_once("lib/core/router/go_router/routing_config_notifier.dart",
             "            if (showProfilesAction)\n              StatefulShellBranch(",
             "            if (isMobileBreakpoint) ...[\n              StatefulShellBranch(\n                routes: <GoRoute>[\n                  GoRoute(\n                    name: 'support',\n                    path: '/support',\n                    builder: (_, _) => FocusScope(node: branchesScope['support'], child: const ZixoraSupportPage()),\n                  ),\n                ],\n              ),\n              StatefulShellBranch(\n                routes: <GoRoute>[\n                  GoRoute(\n                    name: 'speed',\n                    path: '/speed',\n                    builder: (_, _) => FocusScope(node: branchesScope['speed'], child: const ZixoraSpeedPage()),\n                  ),\n                ],\n              ),\n            ],\n            if (showProfilesAction)\n              StatefulShellBranch(")
replace_once("lib/core/router/adaptive_layout/my_adaptive_layout.dart",
             "    if (showProfilesAction && !isMobileBreakpoint) ShellRouteAction(Icons.view_list_rounded, t.pages.profiles.title),\n    ShellRouteAction(Icons.settings_rounded, t.pages.settings.title),",
             "    if (showProfilesAction && !isMobileBreakpoint) ShellRouteAction(Icons.view_list_rounded, t.pages.profiles.title),\n    if (isMobileBreakpoint) ShellRouteAction(Icons.support_agent_rounded, 'Customer Service'),\n    if (isMobileBreakpoint) ShellRouteAction(Icons.speed_rounded, 'Speed'),\n    ShellRouteAction(Icons.settings_rounded, t.pages.settings.title),")
replace_once("lib/core/router/adaptive_layout/my_adaptive_layout.dart",
             "                      selectedIndex: navigationShell.currentIndex <= 1 ? navigationShell.currentIndex : 0,",
             "                      selectedIndex: navigationShell.currentIndex <= 3 ? navigationShell.currentIndex : 0,")

print("== expiry notification: scheduled reminder on the expiry day ==")
# flutter_local_notifications 22.x needs Flutter >= 3.38.1 (CI uses 3.38.x);
# timezone is a direct dep per the plugin's lint rule. No manifest change:
# POST_NOTIFICATIONS + RECEIVE_BOOT_COMPLETED are already declared.
# v1.0.8: the Speed tab embedded a real speed-test site (webview_flutter)
# instead of the built-in test — the core's speedTest calls never
# transferred the requested bytes, so no in-app test could show real
# numbers (v1.0.6's 7.6 Gbps, v1.0.7's still-wrong stored speed). The
# WebView ran the test through the tunnel, so the result was the VPN
# speed. No manifest change: INTERNET is already declared.
# v1.0.9: Ookla refused to load inside the WebView on-device
# (2026-12-03), so the tab is now our own speed test — the app moves
# real bytes over plain HTTP through the tunnel and measures bytes ÷
# elapsed itself, with no WebView and no third-party site. webview_flutter
# is dropped: nothing else in the overlay uses it (verified by grep).
replace_once("pubspec.yaml",
             "  shared_preferences: ^2.5.2",
             "  shared_preferences: ^2.5.2\n  flutter_local_notifications: ^22.0.0\n  timezone: ^0.11.0")
# New overlay Dart file -> lib/.
_src = Path("zixora/lib/core/notification/expiry_reminder_service.dart")
if not _src.exists():
    sys.exit(f"FAIL: overlay file missing: {_src}")
shutil.copyfile(_src, "lib/core/notification/expiry_reminder_service.dart")
print(f"  copied {_src} -> lib/core/notification/expiry_reminder_service.dart")
# Wire it: the profiles stream re-syncs reminders on every emission (add,
# refresh, delete, app start), so no other hook is needed.
replace_once("lib/features/profile/overview/profiles_notifier.dart",
             "import 'package:hiddify/core/notification/in_app_notification_controller.dart';",
             "import 'package:hiddify/core/notification/expiry_reminder_service.dart';\nimport 'package:hiddify/core/notification/in_app_notification_controller.dart';")
replace_once("lib/features/profile/overview/profiles_notifier.dart",
             "    return _profilesRepo.watchAll(sort: sort.by, sortMode: sort.mode).map((event) => event.getOrElse((l) => throw l));",
             "    return _profilesRepo.watchAll(sort: sort.by, sortMode: sort.mode).map((event) {\n      final profiles = event.getOrElse((l) => throw l);\n      // Zixora: keep the expiry-day reminders in step with the subscriptions.\n      unawaited(ExpiryReminderService.instance.syncAll(profiles));\n      return profiles;\n    });")

print("== core library desugaring (flutter_local_notifications requires it) ==")
# Run #8 failed at :app:checkReleaseAarMetadata: the notifications plugin
# needs core library desugaring (AGP 8.6.0; desugar_jdk_libs 2.1.4 — run #9
# proved 2.0.4 is too old: flutter_local_notifications requires >= 2.1.4).
replace_once("android/app/build.gradle",
             "        sourceCompatibility JavaVersion.VERSION_17\n        targetCompatibility JavaVersion.VERSION_17",
             "        sourceCompatibility JavaVersion.VERSION_17\n        targetCompatibility JavaVersion.VERSION_17\n        coreLibraryDesugaringEnabled true")
replace_once("android/app/build.gradle",
             "dependencies {\n    implementation fileTree(dir: 'libs', include: ['*.jar', '*.aar'])",
             "dependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n    implementation fileTree(dir: 'libs', include: ['*.jar', '*.aar'])")

print("== extra user-visible literals (found during verification) ==")
# Notification title fallback (Android service notification, shown with no profile).
replace_once("android/app/src/main/kotlin/com/hiddify/hiddify/bg/ServiceNotification.kt",
             'profile.ifBlank { "Hiddify" }',
             'profile.ifBlank { "Zixora Premium" }')
# Crash-report dialog: the upload-channel label and the report title.
replace_once("lib/features/crash_report/widget/crash_report_dialog.dart",
             "label: 'Hiddify'", "label: 'Zixora Premium'")
replace_once("lib/features/crash_report/widget/crash_report_dialog.dart",
             "'problem': 'Hiddify crashed: ${crash.headline}',",
             "'problem': 'Zixora Premium crashed: ${crash.headline}',")
# Phone/TV import web page brand wordmark.
replace_once("lib/features/profile/add/phone_import/phone_import_page.dart",
             '<span class="word">Hiddify</span>',
             '<span class="word">Zixora Premium</span>')
# Phone/TV import web page brand logo: the inline SVG next to the wordmark
# was still Hiddify's H mark. Same 64x64 space, white fill, using the
# traced Z paths (same geometry as the connect button).
Z_LOGO_SVG = """/// The Zixora Z mark, in white for its tile.
final _logo = [
  '<svg viewBox="0 0 64 64" aria-hidden="true"><g fill="#fff">',
  '<path d="M4.7 4.4 L27.6 4.4 L23.2 16.0 L8.8 15.6 Z"/>',
  '<path d="M32.4 5.3 L50.2 15.6 L31.1 54.5 L6.0 54.3 Z"/>',
  '<path d="M40.8 43.2 L54.1 42.9 L59.6 54.3 L35.5 54.3 Z"/>',
  '</g></svg>',
].join();"""
replace_span("lib/features/profile/add/phone_import/phone_import_page.dart",
             "/// The Hiddify mark (assets/images/logo.svg), in white for its tile.\nfinal _logo = [",
             "'</g></svg>',\n].join();",
             Z_LOGO_SVG)
# Same page, doc comment above the page class still names the old mark.
replace_once("lib/features/profile/add/phone_import/phone_import_page.dart",
             "/// The page a phone opens: the Hiddify mark, then a guide of four steps,",
             "/// The page a phone opens: the Zixora Z mark, then a guide of four steps,")

print("== translations (slang JSON sources; generated .g.dart files regenerate in CI) ==")
total = 0
for f in sorted(Path("assets/translations").glob("*.i18n.json")):
    # Round-trip fidelity guard: parse+dump must reproduce the file exactly
    # before we touch it, so the edit changes ONLY the brand strings.
    orig = f.read_text(encoding="utf-8")
    data = json.loads(orig)
    if json.dumps(data, indent=2, ensure_ascii=False) + "\n" != orig:
        sys.exit(f"FAIL: {f}: JSON round-trip would reformat the file; refusing to edit")
    total += replace_sub(str(f), "Hiddify", "Zixora Premium", 0)
    if f.name == "fa.i18n.json":
        total += replace_sub(str(f), "هیدیفای", "Zixora Premium", 0)
if total == 0:
    sys.exit("FAIL: no Hiddify strings replaced in translations")
print(f"  translations total: {total} replacements")

print("== icon / drawable files ==")
import shutil
RES = Path("android/app/src/main/res")
OVER = Path("zixora/icons")
# Same resource name, different type: the vector XMLs MUST go before the PNGs land.
for xml in (RES / "drawable/ic_launcher_foreground.xml",
            RES / "drawable/ic_banner_foreground.xml"):
    if xml.exists():
        xml.unlink()
        print(f"  deleted {xml}")
    else:
        print(f"  note: {xml} already absent")
for src, dst in [
    ("mipmap-mdpi/ic_launcher.webp", "mipmap-mdpi/ic_launcher.webp"),
    ("mipmap-mdpi/ic_launcher_round.webp", "mipmap-mdpi/ic_launcher_round.webp"),
    ("mipmap-hdpi/ic_launcher.webp", "mipmap-hdpi/ic_launcher.webp"),
    ("mipmap-hdpi/ic_launcher_round.webp", "mipmap-hdpi/ic_launcher_round.webp"),
    ("mipmap-xhdpi/ic_launcher.webp", "mipmap-xhdpi/ic_launcher.webp"),
    ("mipmap-xhdpi/ic_launcher_round.webp", "mipmap-xhdpi/ic_launcher_round.webp"),
    ("mipmap-xxhdpi/ic_launcher.webp", "mipmap-xxhdpi/ic_launcher.webp"),
    ("mipmap-xxhdpi/ic_launcher_round.webp", "mipmap-xxhdpi/ic_launcher_round.webp"),
    ("mipmap-xxxhdpi/ic_launcher.webp", "mipmap-xxxhdpi/ic_launcher.webp"),
    ("mipmap-xxxhdpi/ic_launcher_round.webp", "mipmap-xxxhdpi/ic_launcher_round.webp"),
    ("drawable/ic_launcher_foreground.png", "drawable/ic_launcher_foreground.png"),
    ("mipmap-xhdpi/ic_banner.png", "mipmap-xhdpi/ic_banner.png"),
    ("drawable/ic_banner_foreground.png", "drawable/ic_banner_foreground.png"),
    ("drawable-mdpi/ic_stat_logo.png", "drawable-mdpi/ic_stat_logo.png"),
    ("drawable-hdpi/ic_stat_logo.png", "drawable-hdpi/ic_stat_logo.png"),
    ("drawable-xxxhdpi/splash.png", "drawable-xxxhdpi/splash.png"),
]:
    s, d = OVER / src, RES / dst
    if not s.exists():
        sys.exit(f"FAIL: overlay file missing: {s}")
    shutil.copyfile(s, d)
    print(f"  copied {s} -> {d}")
# Android 12 splash vector (Z) replaces the H vector; launch splash PNG is above.
shutil.copyfile("zixora/drawable/android12splash.xml", RES / "drawable/android12splash.xml")
print("  copied zixora/drawable/android12splash.xml -> res/drawable/android12splash.xml")
# Flutter splash logo (desktop splash widget).
shutil.copyfile("zixora/logo.png", "assets/images/zixora_logo.png")
print("  copied zixora/logo.png -> assets/images/zixora_logo.png")
# v1.0.10: the transparent gradient Z crop for the Home connect button
# (z_mark.png is the Z-only crop of the new brand kit; logo.png has a solid
# #334DAE background and must NOT be used on the button).
shutil.copyfile("zixora/z_mark.png", "assets/images/zixora_z_mark.png")
print("  copied zixora/z_mark.png -> assets/images/zixora_z_mark.png")
# v1.0.10: the Nowruz artwork (1,799,150 + 170,520 bytes) is dead weight
# once the gradient Z shows all year — delete both PNGs from the tree.
for _norouz in ("assets/images/connect_norouz.PNG", "assets/images/disconnect_norouz.PNG"):
    _p = Path(_norouz)
    if _p.exists():
        _p.unlink()
        print(f"  deleted {_p}")
    else:
        print(f"  note: {_p} already absent")

print("== v1.0.4 (user verdict on 1.0.3, 2026-12-03) ==")
# (1) Subscription entry: the redesign removed the Profiles tab, so a fresh
# install had no way to add a key. Settings gets a top-level Subscription
# tile opening the profiles page (nested under Settings on mobile; the
# desktop rail keeps its own top-level profiles route), and Home offers
# "Add subscription" while no profile exists. The connect flow is untouched.
# The add sheet offers QR code scan FIRST, then Clipboard, then a local
# file, then manual entry — matching the first app's Config "+" menu shape.
# Hiddify has no per-protocol manual entries (VMess/VLESS/...): Manually is
# one name+URL form, and stays that way.
# (2) Speed test feels real, like Ookla: live gauge from the core stats
# stream during the test, a real ping phase, server as country + name,
# adaptive gauge scale. (The new speed_page.dart is copied by the v1.0.3
# section above, from the overlay.)
# (3) Colourful world map: the grey asset is colourised by landmass (see
# zixora/images/colourise_map.py) — same 2550x1208, same coastlines, so the
# marker projection is untouched. (The new world_map_panel.dart, without
# the srcIn tint that would flatten the colours, is copied above too.)
# (4) Connect button: the Z goes back to blue, the green ripple ring and
# the amber sun + blue plasma glows go away — no rays at all — and the
# whole button glows blue instead. The "Connected" text stays green.
# (f) "Connected" was on Home twice: the top status header is gone (the
# new home_page.dart, copied above, has no header) and the "Connected"
# under the button turns green.
# (g) Theme moves out of General to a top-level Settings entry.
# (h) Bottom nav: "Customer Service" wrapped to two lines and read as
# slanted next to the one-line labels — it is "Support" now, one line,
# same style as the others. (The Support page's own title stays
# "Customer Service"; the About page's Customer Service row is untouched.)

print("== v1.0.4: connected Z back to blue (reverts the v1.0.3 green) ==")
# The theme's connectedColor stays green for the health sheet / proxy card /
# delay indicator — only the button Z changes. Degraded amber and
# hop-pending 0xFF455FE9 are untouched.
replace_once("lib/features/home/widget/connection_button.dart",
             "        _Look.connected => buttonTheme.connectedColor!,",
             "        _Look.connected => const Color(0xFF334DAE),")
# The "Connected" under the button: green when connected (the header above
# the button is gone, so this is the only status label on Home).
replace_once("lib/features/home/widget/connection_button.dart",
             "            AnimatedText(label, style: theme.textTheme.titleMedium),",
             "            AnimatedText(\n              label,\n              style: theme.textTheme.titleMedium?.copyWith(\n                color: look == _Look.connected ? theme.extension<ConnectionButtonTheme>()!.connectedColor : null,\n              ),\n            ),")

print("== v1.0.4: connected button glows blue, no rays ==")
# The whole _connected look: the sun/plasma glows, the ripple ring and the
# traffic-coloured edge ring go away; a soft blue halo round the entire
# disc, gently pulsing, with the disc slightly lit, takes their place. The
# logo's settle/breathe/shine stays as it was. _Light is no longer called
# from here (its mesh machinery stays, for the button body).
CONNECTED_HALO = '''/// Connected, without Hiddify's eclipse: the whole button glows blue.
///
/// A soft blue halo ring round the entire disc, gently pulsing, with the
/// disc itself slightly lit. No sun, no plasma, no rays, no ripple ring:
/// the traffic no longer paints light round the button.
void _connected(_Ctx x) {
  final s = x.f.since;
  final t = x.p.traffic;

  // the halo: layered soft rings in Zixora blue, pulsing slowly on the
  // button's clock (frozen while the button stands still), a little
  // brighter while traffic flows
  final pulse = .5 + .5 * math.sin(x.f.time * 2 * math.pi / 2.4);
  final outer = .10 + .06 * pulse + .04 * t.total;
  final mid = .18 + .10 * pulse + .06 * t.total;
  final edge = .45 + .15 * pulse;
  x.c.drawCircle(
    x.center,
    x.r + 14,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16
      ..color = _alpha(const Color(0xFF334DAE), outer),
  );
  x.c.drawCircle(
    x.center,
    x.r + 6,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..color = _alpha(const Color(0xFF334DAE), mid),
  );
  x.disc();
  // the disc itself, slightly lit in blue, and a thin bright edge where
  // the halo meets it
  x.c.drawCircle(x.center, x.r, Paint()..color = _alpha(const Color(0xFF334DAE), .05));
  x.ring(x.r - .5, _alpha(const Color(0xFF334DAE), edge), 1.6);

  // the bars settle with a spring, then breathe in a slow wave, a little taller with more traffic,
  // and the dot floats; a button that stands still keeps them at rest
  final alive = _easeInOut((s - 1.2) / 1.2);
  final motion = x.p.simple ? 0.0 : alive;
  final h = [for (var b = 0; b < 3; b++) .75 + .25 * _spring(s * 1.1 - b * .12)];
  double breathe(int bar) => 1 - motion * (.035 * _osc(x.f.time, 3.2, -bar * .12) - .03 * t.total);
  final stem = h[2] * breathe(2);
  x.logo(
    parts: [
      _Part(scaleY: h[0] * breathe(0)),
      _Part(scaleY: h[1] * breathe(1)),
      _Part(scaleY: stem),
      _Part(dy: (1 - stem) * 35.2 - 1.2 * motion * _osc(x.f.time, 2.6)),
    ],
  );
  x.star(x.toPx(const Offset(67, -2)), 6 * _bump((s - .5) / .9));
  if (alive <= 0 || !x.p.drawLogo) return;
  x.logoSpace((c) {
    // Both are white over the logo's box, and show only on the logo: the button under it is
    // white already. So the box is clip enough, and far cheaper than the logo's outline.
    c.clipRect(const Rect.fromLTRB(-2, -2, 66, 66));
    // some depth: a little lighter at the top
    c.drawRect(
      const Rect.fromLTRB(-2, -2, 66, 66),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: .16 * alive),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(const Rect.fromLTRB(0, 0, 64, 64)),
    );
    // a faint shine every 6 s
    final p = ((s - 1.5) % 6) / 1.6;
    if (p <= 0 || p >= 1) return;
    final cx = _lerp(-30, 94, _easeInOut(p));
    c.translate(32, 32);
    c.rotate(.35);
    c.translate(-32, -32);
    final band = Rect.fromLTWH(cx - 12, -30, 24, 124);
    c.drawRect(
      band,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: .28 * alive),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(band),
    );
  });
}'''
replace_span("lib/features/home/widget/eclipse_button_painter.dart",
             "void _connected(_Ctx x) {",
             "        ).createShader(band),\n    );\n  });\n}",
             CONNECTED_HALO)

print("== v1.0.4: flag placeholder is a globe, not '?' ==")
# In the first seconds after connect the country is not resolved yet and the
# flag slot showed a "?" circle. A neutral globe now, the real flag once it
# resolves. FluentIcons was only used for that "?" — drop the import.
replace_once("lib/features/proxy/active/ip_widget.dart",
             "            ? Icon(FluentIcons.question_circle_20_regular, size: size)",
             "            ? Icon(Icons.public, size: size, color: Theme.of(context).colorScheme.onSurfaceVariant)")
replace_once("lib/features/proxy/active/ip_widget.dart",
             "import 'package:fluentui_system_icons/fluentui_system_icons.dart';\n",
             "")

print("== v1.0.4: profiles page under Settings on mobile ==")
# Mobile never has the top-level profiles branch (showProfilesAction is
# always false there), so the name 'profiles' is free for this nested
# route — same pattern as the nested logs/about routes below it. Desktop
# keeps its own top-level profiles route and never sees this one.
replace_once("lib/core/router/go_router/routing_config_notifier.dart",
             "                    if (isMobileBreakpoint) ...[\n                      GoRoute(\n                        name: 'logs',",
             "                    if (isMobileBreakpoint) ...[\n                      // Zixora v1.0.4: the Profiles tab is gone on mobile, so\n                      // the profiles page lives under Settings now.\n                      GoRoute(\n                        name: 'profiles',\n                        path: 'profiles',\n                        pageBuilder: (_, state) =>\n                            customTransition(TransitionType.slide, state.pageKey, const ProfilesPage()),\n                      ),\n                      GoRoute(\n                        name: 'logs',")

# v1.0.3 put the speed/support imports after home_page, ahead of intro —
# out of alphabetical order (info lint). Move them to their sorted place.
replace_once("lib/core/router/go_router/routing_config_notifier.dart",
             "import 'package:hiddify/features/home/widget/home_page.dart';\nimport 'package:hiddify/features/speed/widget/speed_page.dart';\nimport 'package:hiddify/features/support/widget/support_page.dart';",
             "import 'package:hiddify/features/home/widget/home_page.dart';")
replace_once("lib/core/router/go_router/routing_config_notifier.dart",
             "import 'package:hiddify/features/settings/overview/settings_page.dart';",
             "import 'package:hiddify/features/settings/overview/settings_page.dart';\nimport 'package:hiddify/features/speed/widget/speed_page.dart';\nimport 'package:hiddify/features/support/widget/support_page.dart';")

print("== v1.0.4: Subscription + Theme at the top level of Settings ==")
replace_once("lib/features/settings/overview/settings_page.dart",
             "import 'package:hiddify/core/router/go_router/helper/active_breakpoint_notifier.dart';",
             "import 'package:hiddify/core/router/go_router/helper/active_breakpoint_notifier.dart';\nimport 'package:hiddify/features/common/general_pref_tiles.dart';")
replace_once("lib/features/settings/overview/settings_page.dart",
             "          // TipCard(message: t.settings.experimentalMsg),\n          SettingsSection(\n            title: t.pages.settings.general.title,",
             "          // TipCard(message: t.settings.experimentalMsg),\n          // Zixora v1.0.4: Subscription (add a key — paste or QR scan) and\n          // Theme sit at the top level now, not inside General.\n          SettingsSection(\n            title: 'Subscription',\n            icon: Icons.view_list_rounded,\n            namedLocation: context.namedLocation('profiles'),\n          ),\n          const ThemeModePrefTile(),\n          SettingsSection(\n            title: t.pages.settings.general.title,")
# Theme out of General (it now lives at the top level of Settings).
replace_once("lib/features/settings/overview/sections/general_page.dart",
             "          const LocalePrefTile(),\n          const ThemeModePrefTile(),\n",
             "          const LocalePrefTile(),\n")

print("== v1.0.4: profiles page stays open with no profiles ==")
# The page used to bounce home whenever the profile count hit zero — which
# is also the state of a fresh install opening it to add its first key.
# Bounce only on a real delete (true -> false); opening with none stays.
replace_once("lib/features/profile/overview/profiles_page.dart",
             "    ref.listen(hasAnyProfileProvider, (_, next) {\n      if (next.value == false) {\n        context.goNamed('home');\n      }\n    });",
             "    // Zixora v1.0.4: only bounce home when a profile is DELETED\n    // (true -> false). A fresh install opens this page with no profiles\n    // at all, and must stay here to add one.\n    ref.listen(hasAnyProfileProvider, (previous, next) {\n      if (previous?.value == true && next.value == false) {\n        context.goNamed('home');\n      }\n    });")

print("== v1.0.4: add-profile menu offers QR code first ==")
# The add sheet's buttons were Clipboard, File, QR code (mobile only),
# Manually. QR code moves first — the shape of the first app's Config "+"
# menu — the rest keep their order. Desktop is unchanged (no QR block).
FIX_BTNS_QR_FIRST = '''          if (!isDesktop && canScan) ...[
            const Gap(AddProfileModalConst.fixBtnsGap),
            FixBtn(
              key: const ValueKey('add_by_qr_code_button'),
              height: height,
              title: t.common.qrCode,
              icon: Icons.qr_code_scanner,
              onTap: () async {
                final cr = await ref.read(dialogNotifierProvider.notifier).showQrScanner();
                if (cr == null) return;
                ref.read(addProfileNotifierProvider.notifier).addClipboard(cr);
              },
            ),
          ],
          const Gap(AddProfileModalConst.fixBtnsGap),
          FixBtn(
            key: const ValueKey('add_from_clipboard_button'),
            height: height,
            title: t.common.clipboard,
            icon: Icons.content_paste,
            onTap: () async {
              final cr = await Clipboard.getData(Clipboard.kTextPlain).then((value) => value?.text ?? '');
              ref.read(addProfileNotifierProvider.notifier).addClipboard(cr);
            },
          ),
          const Gap(AddProfileModalConst.fixBtnsGap),
          FixBtn(
            key: const ValueKey('add_from_file_button'),
            height: height,
            title: t.common.file,
            icon: Icons.insert_drive_file,
            onTap: () async {
              final result = await pickProfileFile();
              if (result == null) return;
              final picked = result.files.single;
              var bytes = picked.bytes;
              if (bytes == null) {
                final path = picked.path;
                if (path == null) return;
                final file = File(path);
                if (!await file.exists()) return;
                bytes = await file.readAsBytes();
              }
              final notifier = ref.read(addProfileNotifierProvider.notifier);
              if (picked.extension?.toLowerCase() == 'zip') {
                notifier.addArchive(bytes, name: picked.name.replaceFirst(RegExp(r'\\.zip$', caseSensitive: false), ''));
              } else {
                notifier.addClipboard(decodeTextBytes(bytes));
              }
            },
          ),
          const Gap(AddProfileModalConst.fixBtnsGap),
          FixBtn(
            key: const ValueKey('add_manually_button'),
            height: height,
            title: t.common.manually,
            icon: Icons.add,
            onTap: () {
              ref.read(addProfilePageNotifierProvider.notifier).goManual();
            },
          ),'''
replace_span("lib/features/profile/add/widgets/fix_btns.dart",
             "          const Gap(AddProfileModalConst.fixBtnsGap),\n          FixBtn(\n            key: const ValueKey('add_from_clipboard_button'),",
             "              ref.read(addProfilePageNotifierProvider.notifier).goManual();\n            },\n          ),",
             FIX_BTNS_QR_FIRST)

print("== v1.0.4: colourful world map asset ==")
# The grey asset is colourised by landmass (see zixora/images/colourise_map.py):
# same 2550x1208, same coastlines, so the marker projection is untouched.
_map_src = Path("zixora/images/world_map.png")
if not _map_src.exists():
    sys.exit(f"FAIL: overlay file missing: {_map_src}")
shutil.copyfile(_map_src, "assets/images/world_map.png")
print(f"  copied {_map_src} -> assets/images/world_map.png")

print("== v1.0.4: bottom-nav label 'Support', one line ==")
# "Customer Service" was too long for its slot at the user's font scale, so
# it wrapped to two centred lines — which read as slanted next to the three
# one-line labels. The glyphs were never italic (same widget, style and
# font as the others); the wrap was the difference. "Support" fits on one
# line in the same style. The Support page's own title stays
# "Customer Service".
replace_once("lib/core/router/adaptive_layout/my_adaptive_layout.dart",
             "    if (isMobileBreakpoint) ShellRouteAction(Icons.support_agent_rounded, 'Customer Service'),",
             "    if (isMobileBreakpoint) ShellRouteAction(Icons.support_agent_rounded, 'Support'),")

print("== v1.0.5 (user verdict on 1.0.4, 2026-12-03) ==")
# (1) Speed tab, Ookla-style. The Speed tab works (Ping 46 ms / 20 down /
# 30 up on-device) but the user wants the page to LOOK like the Ookla
# Speedtest app. The new speed_page.dart (copied by the v1.0.3 section
# above, from the overlay) lays it out that way: live DOWNLOAD / UPLOAD
# at the top, a Ping row, four usage icons with dot ratings, a big gauge
# with Ookla's 0–1000 log scale and tick marks and a cyan-to-blue arc
# plus a needle, and the server at the bottom (name + IP on the left,
# ISP + place on the right). The test itself is unchanged: real ping
# first, 10 MB up/down samples, live gauge from the core stats stream,
# server = country + name, never the group tag "balance".
# NOTE: the v1.0.4 adaptive linear gauge max is gone — Ookla's fixed
# 0–1000 log scale replaces it. A 20 Mbps needle sits a third of the way
# round the dial on the log scale (2% on a linear 1000 scale), which is
# the readability the adaptive max was there for.
# The core exposes no jitter or loss, so the Ping row is ping only; the
# server IP is shown only when the core has a fresh ipinfo lookup.
# (2) Connected button goes GREEN (supersedes the v1.0.4 "keep Z blue"
# order): the whole button green, the Z green too — disc filled dark
# green, Z in the bright theme green, halo green.
# (3) The four themes must look different: Navy Blue looked identical to
# Black and Light Blue identical to White, because both pairs shared one
# seed scheme. Each named theme now gets its own palette (see
# app_theme.dart below).
# (4) Key entry on Home: a profile row above the connect button (the new
# home_page.dart, copied above), showing the active profile's name or
# "Add subscription" — one tap to the profiles page / add sheet. The
# Settings Subscription tile stays.
# (5) Home layout: the button block sits a little lower (same file).

print("== v1.0.5: connected button goes green (supersedes v1.0.4 blue) ==")
# The arm v1.0.4 set to blue goes back to the theme's connected green
# (0xFF44a334) — the Z takes this colour. The disc and halo are painted
# green in _connected below; the "Connected" text is already green.
replace_once("lib/features/home/widget/connection_button.dart",
             "        _Look.connected => const Color(0xFF334DAE),",
             "        _Look.connected => buttonTheme.connectedColor!,")
CONNECTED_HALO_GREEN = '''/// Connected, all green: the disc is filled dark green, the Z is the
/// bright theme green, and a soft green halo rings the whole button.
///
/// v1.0.5 supersedes the v1.0.4 blue button (the user asked for green
/// on-device). Two greens, so the Z still reads: the disc is dark green
/// 0xFF1B5E20, the Z is the theme's connected green 0xFF44a334. No sun,
/// no plasma, no rays, no ripple ring: the traffic no longer paints light
/// round the button.
void _connected(_Ctx x) {
  final s = x.f.since;
  final t = x.p.traffic;

  // the halo: layered soft rings in the theme green, pulsing slowly on the
  // button's clock (frozen while the button stands still), a little
  // brighter while traffic flows
  final pulse = .5 + .5 * math.sin(x.f.time * 2 * math.pi / 2.4);
  final outer = .10 + .06 * pulse + .04 * t.total;
  final mid = .18 + .10 * pulse + .06 * t.total;
  final edge = .45 + .15 * pulse;
  x.c.drawCircle(
    x.center,
    x.r + 14,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16
      ..color = _alpha(const Color(0xFF44a334), outer),
  );
  x.c.drawCircle(
    x.center,
    x.r + 6,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..color = _alpha(const Color(0xFF44a334), mid),
  );
  x.disc();
  // the disc itself, filled dark green — the white disc under it is only
  // the base (its shadow still shows round the edge). The Z, in the bright
  // theme green, reads against it.
  x.c.drawCircle(x.center, x.r, Paint()..color = const Color(0xFF1B5E20));
  x.ring(x.r - .5, _alpha(const Color(0xFF44a334), edge), 1.6);

  // the bars settle with a spring, then breathe in a slow wave, a little taller with more traffic,
  // and the dot floats; a button that stands still keeps them at rest
  final alive = _easeInOut((s - 1.2) / 1.2);
  final motion = x.p.simple ? 0.0 : alive;
  final h = [for (var b = 0; b < 3; b++) .75 + .25 * _spring(s * 1.1 - b * .12)];
  double breathe(int bar) => 1 - motion * (.035 * _osc(x.f.time, 3.2, -bar * .12) - .03 * t.total);
  final stem = h[2] * breathe(2);
  x.logo(
    parts: [
      _Part(scaleY: h[0] * breathe(0)),
      _Part(scaleY: h[1] * breathe(1)),
      _Part(scaleY: stem),
      _Part(dy: (1 - stem) * 35.2 - 1.2 * motion * _osc(x.f.time, 2.6)),
    ],
  );
  x.star(x.toPx(const Offset(67, -2)), 6 * _bump((s - .5) / .9));
  if (alive <= 0 || !x.p.drawLogo) return;
  x.logoSpace((c) {
    // Both are white over the logo's box, and show only on the logo: the button under it is
    // white already. So the box is clip enough, and far cheaper than the logo's outline.
    c.clipRect(const Rect.fromLTRB(-2, -2, 66, 66));
    // some depth: a little lighter at the top
    c.drawRect(
      const Rect.fromLTRB(-2, -2, 66, 66),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: .16 * alive),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(const Rect.fromLTRB(0, 0, 64, 64)),
    );
    // a faint shine every 6 s
    final p = ((s - 1.5) % 6) / 1.6;
    if (p <= 0 || p >= 1) return;
    final cx = _lerp(-30, 94, _easeInOut(p));
    c.translate(32, 32);
    c.rotate(.35);
    c.translate(-32, -32);
    final band = Rect.fromLTWH(cx - 12, -30, 24, 124);
    c.drawRect(
      band,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: .28 * alive),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(band),
    );
  });
}'''
replace_span("lib/features/home/widget/eclipse_button_painter.dart",
             "void _connected(_Ctx x) {",
             "        ).createShader(band),\n    );\n  });\n}",
             CONNECTED_HALO_GREEN)

print("== v1.0.5: each theme gets its own palette ==")
# Navy Blue looked identical to Black and Light Blue identical to White:
# each pair shared one seed scheme, and only Black's scaffold differed.
# Now the light scheme is tinted per mode (Light Blue = light-blue tint,
# White = pure white) and the dark scheme per mode (Navy Blue = deep navy,
# Black = true black; White on a dark phone keeps the default dark scheme).
replace_once("lib/core/theme/app_theme.dart",
             '''  ThemeData lightTheme(ColorScheme? lightColorScheme) {
    final ColorScheme scheme = lightColorScheme ?? ColorScheme.fromSeed(seedColor: const Color(0xFF334DAE));
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: fontFamily,
      extensions: const <ThemeExtension<dynamic>>{ConnectionButtonTheme.light},
    );
  }''',
             '''  ThemeData lightTheme(ColorScheme? lightColorScheme) {
    // Zixora v1.0.5: Light Blue is a light-blue tint throughout; White is
    // pure white. (Upstream both used the same seed scheme, so switching
    // between them changed nothing.)
    final lightBlue = mode == AppThemeMode.light;
    final ColorScheme scheme =
        lightColorScheme ??
        ColorScheme.fromSeed(seedColor: lightBlue ? const Color(0xFF6F96D1) : const Color(0xFF334DAE));
    final ColorScheme tinted = scheme.copyWith(
      surface: lightBlue ? const Color(0xFFE8F2FE) : Colors.white,
      surfaceContainerLowest: lightBlue ? const Color(0xFFE8F2FE) : Colors.white,
      surfaceContainerLow: lightBlue ? const Color(0xFFDDEAFB) : const Color(0xFFF7F7F7),
      surfaceContainer: lightBlue ? const Color(0xFFD0E4FD) : const Color(0xFFF2F2F2),
      surfaceContainerHigh: lightBlue ? const Color(0xFFC4DAF8) : const Color(0xFFEBEBEB),
      surfaceContainerHighest: lightBlue ? const Color(0xFFB7D0F5) : const Color(0xFFE4E4E4),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: tinted,
      scaffoldBackgroundColor: lightBlue ? const Color(0xFFD0E4FD) : Colors.white,
      fontFamily: fontFamily,
      extensions: const <ThemeExtension<dynamic>>{ConnectionButtonTheme.light},
    );
  }''')
replace_once("lib/core/theme/app_theme.dart",
             '''  ThemeData darkTheme(ColorScheme? darkColorScheme) {
    final ColorScheme scheme =
        darkColorScheme ?? ColorScheme.fromSeed(seedColor: const Color(0xFF334DAE), brightness: Brightness.dark);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: mode.trueBlack ? Colors.black : scheme.surface,
      fontFamily: fontFamily,
      extensions: const <ThemeExtension<dynamic>>{ConnectionButtonTheme.light},
    );
  }''',
             '''  ThemeData darkTheme(ColorScheme? darkColorScheme) {
    // Zixora v1.0.5: Navy Blue is deep navy throughout; Black is true black;
    // White on a dark phone keeps the default dark scheme. (Upstream Navy
    // and Black shared one dark seed scheme, so the two looked identical.)
    final ColorScheme scheme =
        darkColorScheme ?? ColorScheme.fromSeed(seedColor: const Color(0xFF334DAE), brightness: Brightness.dark);
    final ColorScheme tinted = switch (mode) {
      AppThemeMode.dark => scheme.copyWith(
        surface: const Color(0xFF12295E),
        surfaceContainerLowest: const Color(0xFF081740),
        surfaceContainerLow: const Color(0xFF0C2050),
        surfaceContainer: const Color(0xFF12295E),
        surfaceContainerHigh: const Color(0xFF1A3468),
        surfaceContainerHighest: const Color(0xFF22407A),
      ),
      AppThemeMode.black => scheme.copyWith(
        surface: Colors.black,
        surfaceContainerLowest: Colors.black,
        surfaceContainerLow: const Color(0xFF0A0A0A),
        surfaceContainer: const Color(0xFF111111),
        surfaceContainerHigh: const Color(0xFF181818),
        surfaceContainerHighest: const Color(0xFF1F1F1F),
      ),
      _ => scheme,
    };
    final scaffold = switch (mode) {
      AppThemeMode.dark => const Color(0xFF091F5B),
      AppThemeMode.black => Colors.black,
      _ => scheme.surface,
    };
    return ThemeData(
      useMaterial3: true,
      colorScheme: tinted,
      scaffoldBackgroundColor: scaffold,
      fontFamily: fontFamily,
      extensions: const <ThemeExtension<dynamic>>{ConnectionButtonTheme.light},
    );
  }''')

print("== v1.0.6: connected button light green, Z + rim only (user verdict on 1.0.5) ==")
# The user, on-device: the white sheen rect in _connected reads as a
# lighter square panel inside the Z on the dark-green disc — remove it.
# And the whole button must not be green: only the Z and the circle's rim
# are green, in a LIGHT green, not the dark/bright green of v1.0.5.
# So: the dark-green disc fill and the halo rings go away (the normal
# theme disc shows instead), the logoSpace sheen block goes away, the Z
# becomes light green 0xFF81C784, the rim is the same light green, and
# the "Connected" text + timer use one step deeper (0xFF66BB6A) so small
# text still reads on the white theme. The theme's connectedColor is
# NOT changed: the health sheet / proxy card / delay indicator keep it.
# Idle / connecting / waiting are untouched, as are the map marker and
# the server-card ping text. (The timer itself is the overlay
# connected_timer.dart, already 0xFF66BB6A; the label below is here.)
replace_once("lib/features/home/widget/connection_button.dart",
             "        _Look.connected => buttonTheme.connectedColor!,",
             "        _Look.connected => const Color(0xFF81C784),")
# The "Connected" label under the button: light green, same family as
# the Z (0xFF66BB6A — 0xFF81C784 is too faint for small text on white).
replace_once("lib/features/home/widget/connection_button.dart",
             "                color: look == _Look.connected ? theme.extension<ConnectionButtonTheme>()!.connectedColor : null,",
             "                color: look == _Look.connected ? const Color(0xFF66BB6A) : null,")
CONNECTED_LIGHT_GREEN = '''/// Connected, light green on the Z and the rim only.
///
/// v1.0.6 supersedes the v1.0.5 all-green button (the user asked for
/// light green, and only the Z and the rim — not the whole button).
/// The disc is the normal theme disc, the rim is light green
/// 0xFF81C784, and the Z is the same light green (set in
/// connection_button.dart). No halo, no dark-green fill, and no white
/// sheen rect: that rect read as a lighter square panel inside the Z.
/// The logo's settle/breathe stays as it was.
void _connected(_Ctx x) {
  final s = x.f.since;
  final t = x.p.traffic;

  x.disc();
  // the rim, light green — the only green on the button besides the Z
  x.ring(x.r - .5, const Color(0xFF81C784), 1.6);

  // the bars settle with a spring, then breathe in a slow wave, a little taller with more traffic,
  // and the dot floats; a button that stands still keeps them at rest
  final alive = _easeInOut((s - 1.2) / 1.2);
  final motion = x.p.simple ? 0.0 : alive;
  final h = [for (var b = 0; b < 3; b++) .75 + .25 * _spring(s * 1.1 - b * .12)];
  double breathe(int bar) => 1 - motion * (.035 * _osc(x.f.time, 3.2, -bar * .12) - .03 * t.total);
  final stem = h[2] * breathe(2);
  x.logo(
    parts: [
      _Part(scaleY: h[0] * breathe(0)),
      _Part(scaleY: h[1] * breathe(1)),
      _Part(scaleY: stem),
      _Part(dy: (1 - stem) * 35.2 - 1.2 * motion * _osc(x.f.time, 2.6)),
    ],
  );
  x.star(x.toPx(const Offset(67, -2)), 6 * _bump((s - .5) / .9));
  if (alive <= 0 || !x.p.drawLogo) return;
}'''
replace_span("lib/features/home/widget/eclipse_button_painter.dart",
             "void _connected(_Ctx x) {",
             "        ).createShader(band),\n    );\n  });\n}",
             CONNECTED_LIGHT_GREEN)

print("== v1.0.10: connect button shows the gradient Z image ==")
# His verdict on v1.0.9: the Home button Z still looked like the old Z,
# because EclipseButtonPainter draws it from traced paths in a flat solid
# colour. The button now shows the new gradient Z image instead; the painted
# logo is switched off, the disc goes navy (the light end of the gradient
# would wash out on the old white disc), and the rim colour per state +
# "Connected" label + timer still carry the state — the Z itself no longer
# changes colour per state. Button size, tap behaviour and layout unchanged.
# The image is sized to the old logo's ink box: logoRect is 74x74 and the
# crop's Z fills ~90% of its frame, so 70x65 matches the painted ink
# (~64 wide, ~58 tall).
replace_once("lib/features/home/widget/connection_button.dart",
             "    final today = DateTime.now();\n",
             "")
replace_once("lib/features/home/widget/connection_button.dart",
             "      image: switch (look) {\n        _Look.connected || _Look.noProxies || _Look.hotReloading => Assets.images.connectNorouz,\n        _ => Assets.images.disconnectNorouz,\n      },\n      useImage: today.day >= 19 && today.day <= 23 && today.month == 3,",
             "      // Zixora: the Nowruz artwork is gone (v1.0.10 size trim); the gradient\n      // Z image below shows all year, so the seasonal branch is always off.\n      image: Assets.images.zixoraZMark,\n      useImage: false,")
replace_once("lib/features/home/widget/connection_button.dart",
             "                                    drawLogo: !useImage,",
             "                                    // Zixora: the gradient Z image below replaces the painted logo.\n                                    drawLogo: false,")
BUTTON_Z_IMAGE = '''                      // Zixora: the gradient Z image replaces the code-painted flat Z. It
                      // sits above the painted disc and below the tap inkwell, and fades to
                      // 38% while loading exactly like the painted logo did.
                      Positioned.fill(
                        child: IgnorePointer(
                          child: Center(
                            child: Opacity(
                              opacity: look == _Look.loading ? .38 : 1,
                              child: Image.asset('assets/images/zixora_z_mark.png', width: 70, height: 65),
                            ),
                          ),
                        ),
                      ),
'''
replace_once("lib/features/home/widget/connection_button.dart",
             "                      // the ink only tints the face a little: a solid hover or focus color would hide the logo\n",
             BUTTON_Z_IMAGE + "                      // the ink only tints the face a little: a solid hover or focus color would hide the logo\n")
# The disc face: navy so the light gradient reads.
replace_once("lib/features/home/widget/eclipse_button_painter.dart",
             "  /// The white button with its soft shadow and bevel.",
             "  /// The navy button with its soft shadow and bevel.")
replace_once("lib/features/home/widget/eclipse_button_painter.dart",
             "    canvas.drawCircle(_center, _r, Paint()..color = Colors.white);",
             "    // Zixora: navy disc so the light end of the gradient Z reads (on the\n    // old white disc it washed out).\n    canvas.drawCircle(_center, _r, Paint()..color = const Color(0xFF091F5B));")

print("== v1.0.12: connect button Z green when connected, pale rim gone ==")
# His verdict on v1.0.11 (2026-12-04): (1) the light-green rim round the
# navy disc reads as a WHITE ring on-device — it goes away entirely; the
# green Z carries the connected state now. (2) The Z no longer turns green
# when connected: v1.0.6 set the connected Z to light green 0xFF81C784 in
# connection_button.dart, but that only coloured the PAINTED logo, and
# v1.0.10 switched the painted logo off (drawLogo: false) for the static
# gradient image — so the green silently stopped working. Tint the image
# itself: flat light green while connected (BlendMode.srcIn keeps the
# image's alpha, so the Z stays crisp), gradient while disconnected.
# Disc stays navy; "Connected" label + timer unchanged.
replace_once("lib/features/home/widget/connection_button.dart",
             "child: Image.asset('assets/images/zixora_z_mark.png', width: 70, height: 65),",
             "child: Image.asset(\n                                'assets/images/zixora_z_mark.png',\n                                width: 70,\n                                height: 65,\n                                // Zixora v1.0.12: green while connected, like the old\n                                // painted Z — the gradient shows while disconnected.\n                                color: look == _Look.connected ? const Color(0xFF81C784) : null,\n                                colorBlendMode: BlendMode.srcIn,\n                              ),")
# The rim itself: drop the ring call + its comment from _connected.
replace_once("lib/features/home/widget/eclipse_button_painter.dart",
             "  x.disc();\n  // the rim, light green — the only green on the button besides the Z\n  x.ring(x.r - .5, const Color(0xFF81C784), 1.6);\n",
             "  x.disc();\n  // v1.0.12: the light-green rim read as a white ring round the disc\n  // on-device, so it is gone — the green Z carries the state now.\n")
# Keep the _connected doc comment honest about the rim being gone.
replace_once("lib/features/home/widget/eclipse_button_painter.dart",
             "/// The disc is the normal theme disc, the rim is light green\n/// 0xFF81C784, and the Z is the same light green (set in\n/// connection_button.dart). No halo, no dark-green fill, and no white\n/// sheen rect: that rect read as a lighter square panel inside the Z.",
             "/// The disc is the normal theme disc. v1.0.12: the light-green rim\n/// read as a white ring on-device, so it is gone; the Z is light green\n/// 0xFF81C784 when connected (tinted in connection_button.dart).\n/// No halo, no dark-green fill, and no white sheen rect: that rect\n/// read as a lighter square panel inside the Z.")

print("== v1.0.13: white bevel arc gone, green rim restored, gradient splash Z ==")
# His on-device verdict on v1.0.12 (2026-12-04): (1) the white arc on the
# button is STILL there, top-left, in the disconnected state; (2) when
# connected only the Z glows green — the whole circle used to glow green;
# (3) on a new phone the launch splash shows a big flat blue Z, not our
# real gradient Z. All three are cosmetic; no connect/launch-path change.
# (1) The arc: the _Body bevel always drew a thin white shine arc on the
# upper left (opacity .8). Invisible on the old white disc; visible once
# v1.0.10 made the disc navy. Remove ONLY that arc call (the dark shade
# arc at the lower edge stays). _Soft.shine's definition stays: it is
# still listed in _Soft.all, which _Atlas bakes.
replace_once("lib/features/home/widget/eclipse_button_painter.dart",
             "    // the bevel: darker towards the edge, a soft shade inside the lower edge and a thin\n    // highlight on the upper left\n",
             "    // the bevel: darker towards the edge, a soft shade inside the lower edge.\n    // v1.0.13: the thin white highlight on the upper left is gone — it was\n    // invisible on the old white disc and read as a pale arc once the disc\n    // went navy in v1.0.10.\n")
replace_once("lib/features/home/widget/eclipse_button_painter.dart",
             "    mesh.paintIn(Colors.white);\n    mesh.arc(\n      _Soft.shine,\n      radius: r - 2.5,\n      start: math.pi * 1.1,\n      sweep: math.pi * .5,\n      opacity: .8,\n      cap: _Soft.shine.cap,\n    );\n",
             "    // v1.0.13: no white shine arc — see the bevel comment above.\n")
# (2) The rim: v1.0.12 removed it by misreading his "pale/white ring"
# feedback — that pale arc was the bevel shine, not the rim. Restore it,
# in a deeper green (0xFF44A334) and slightly thicker (2.0), so it reads
# green on-device instead of pale.
replace_once("lib/features/home/widget/eclipse_button_painter.dart",
             "  x.disc();\n  // v1.0.12: the light-green rim read as a white ring round the disc\n  // on-device, so it is gone — the green Z carries the state now.\n",
             "  x.disc();\n  // v1.0.13: the rim is back — v1.0.12 removed it by misreading the\n  // pale arc as the rim; the arc was the bevel shine (removed above).\n  // Deeper green + thicker, so it reads green on-device, not pale.\n  x.ring(x.r - .5, const Color(0xFF44A334), 2.0);\n")
# Keep the _connected doc comment honest about the rim being back.
replace_once("lib/features/home/widget/eclipse_button_painter.dart",
             "/// The disc is the normal theme disc. v1.0.12: the light-green rim\n/// read as a white ring on-device, so it is gone; the Z is light green\n/// 0xFF81C784 when connected (tinted in connection_button.dart).\n/// No halo, no dark-green fill, and no white sheen rect: that rect\n/// read as a lighter square panel inside the Z.",
             "/// The disc is the normal theme disc, the rim is green\n/// 0xFF44A334, and the Z is light green 0xFF81C784 when connected\n/// (tinted in connection_button.dart). v1.0.13 restores the rim that\n/// v1.0.12 removed by mistake; the pale arc was the bevel shine, not\n/// the rim. No halo, no dark-green fill, and no white sheen rect:\n/// that rect read as a lighter square panel inside the Z.")

# v1.0.10 changed the default connection-test-url to Google's
# generate_204; v1.0.11 REVERTS that: the v1.0.10 build could not connect
# on the user's phone, and the default test URL was one of the two
# connect-path changes in v1.0.10. The upstream default (Apple's captive
# portal check) stays untouched now, exactly as in v1.0.9. No patch here
# on purpose.

# v1.0.10 deferred the hiddify-core native setup to after the first frame
# (unawaited) to make the app open faster; v1.0.11 REVERTS that: the
# v1.0.10 build could not connect on the user's phone, and the deferred
# core init was the other connect-path change in v1.0.10. The upstream
# awaited setup before runApp stays untouched now, exactly as in v1.0.9.
# The faster-start work needs a safer approach later — not re-attempted
# here. No patch here on purpose.

print("== v1.0.10: smaller APK — split debug info out of libapp.so ==")
# The 132 MB sing-box core dominates the APK and cannot shrink from here.
# What can: Dart debug symbols leave libapp.so with split-debug-info (the
# symbols land in build/symbols, which the workflow does NOT upload — see
# the report; Sentry stack traces lose function names until that dir is
# archived). No --obfuscate: renaming would break the symbolication the
# crash reports still get from the unstripped names. R8/minify is NOT
# enabled: no ProGuard rules exist in the project and the gRPC/reflection
# breakage risk outweighs the small dex saving.
# The dart-define line is shared by five build targets (apk, aab, windows,
# macos, linux); anchor on the apk-only --build-target-platform line above it.
replace_once("Makefile",
             "  --build-target-platform=android-arm,android-arm64,android-x64 \\\n\t  --build-dart-define=sentry_dsn=$(SENTRY_DSN) --build-dart-define=commit=$(APP_COMMIT)",
             "  --build-target-platform=android-arm,android-arm64,android-x64 \\\n\t  --build-dart-define=sentry_dsn=$(SENTRY_DSN) --build-dart-define=commit=$(APP_COMMIT) --flutter-build-args split-debug-info=build/symbols")

print("== windows branding (v1.0.0-windows): first Windows build ==")
# The Windows app ships from the same tree: BINARY_NAME is the exe name,
# Runner.rc is the exe's version info (what Explorer / Task Manager show),
# main.cpp is the window title + single-instance strings (they must match
# each other), make_config.yaml is the Inno Setup installer config, and
# the .ico is the exe + installer + taskbar icon. MSIX is skipped.
# NOTE: the portable zip's inner folder stays "Hiddify" — the Makefile's
# zip repack hardcodes that name, and renaming it needs nested
# make/sh/pwsh quoting that cannot be tested on this VM. Known v1 gap.
# BINARY_NAME must stay space-free: it is the CMake target name, and
# "Zixora Premium" breaks CMake configure ("target name ... is reserved
# or not valid"). The user-facing name stays "Zixora Premium" (window
# title, installer display name, version info).
replace_once("windows/CMakeLists.txt",
             'set(BINARY_NAME "Hiddify")',
             'set(BINARY_NAME "ZixoraPremium")')
for old, new in [
    ('VALUE "CompanyName", "Hiddify" "\\0"', 'VALUE "CompanyName", "Zixora" "\\0"'),
    ('VALUE "FileDescription", "Hiddify" "\\0"', 'VALUE "FileDescription", "Zixora Premium" "\\0"'),
    ('VALUE "InternalName", "hiddify" "\\0"', 'VALUE "InternalName", "Zixora Premium" "\\0"'),
    ('VALUE "LegalCopyright", "Copyright (C) 2023 Hiddify.com. All rights reserved." "\\0"',
     'VALUE "LegalCopyright", "Copyright (C) 2026 Zixora. All rights reserved." "\\0"'),
    ('VALUE "OriginalFilename", "Hiddify.exe" "\\0"', 'VALUE "OriginalFilename", "ZixoraPremium.exe" "\\0"'),
    ('VALUE "ProductName", "hiddify" "\\0"', 'VALUE "ProductName", "Zixora Premium" "\\0"'),
]:
    replace_once("windows/runner/Runner.rc", old, new)
for old, new in [
    ('::FindWindow(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Hiddify")',
     '::FindWindow(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Zixora Premium")'),
    ('  if (SendAppLinkToInstance(L"Hiddify"))',
     '  if (SendAppLinkToInstance(L"Zixora Premium"))'),
    ('CreateMutex(NULL, TRUE, L"HiddifyMutex")',
     'CreateMutex(NULL, TRUE, L"ZixoraPremiumMutex")'),
    ('FindWindowA(NULL, "Hiddify")', 'FindWindowA(NULL, "Zixora Premium")'),
    ('    if (window.SendAppLinkToInstance(L"Hiddify"))',
     '    if (window.SendAppLinkToInstance(L"Zixora Premium"))'),
    ('window.Create(L"Hiddify", origin, size)',
     'window.Create(L"Zixora Premium", origin, size)'),
]:
    replace_once("windows/runner/main.cpp", old, new)
for old, new in [
    ('app_id: 6L903538-42B1-4596-G479-BJ779F21A65D',
     'app_id: cf1f375b-ac74-469a-8f61-4e7e19adc2a6'),
    ('publisher_name: Hiddify', 'publisher_name: Zixora'),
    ('publisher_url: https://github.com/hiddify/hiddify-app',
     'publisher_url: https://github.com/SHO101234/zixora-premium'),
    ('display_name: Hiddify', 'display_name: Zixora Premium'),
    ('install_dir_name: "{autopf64}\\\\Hiddify"',
     'install_dir_name: "{autopf64}\\\\Zixora Premium"'),
]:
    replace_once("windows/packaging/exe/make_config.yaml", old, new)
_ico_src = Path("zixora/windows/app_icon.ico")
if not _ico_src.exists():
    sys.exit(f"FAIL: overlay file missing: {_ico_src}")
shutil.copyfile(_ico_src, "windows/runner/resources/app_icon.ico")
print(f"  copied {_ico_src} -> windows/runner/resources/app_icon.ico")
for _p, _need in [
    ("windows/CMakeLists.txt", 'set(BINARY_NAME "ZixoraPremium")'),
    ("windows/runner/Runner.rc", 'VALUE "ProductName", "Zixora Premium"'),
    ("windows/runner/main.cpp", 'window.Create(L"Zixora Premium", origin, size)'),
    ("windows/packaging/exe/make_config.yaml", "display_name: Zixora Premium"),
]:
    if _need not in Path(_p).read_text(encoding="utf-8"):
        sys.exit(f"FAIL: {_p}: missing branded string: {_need!r}")
print("  windows branding verified (exe name, version info, window title, installer config)")

print("== post-checks ==")
left = []
for p in Path("android").rglob("*"):
    if p.is_file() and p.suffix in (".gradle", ".xml", ".kt", ".java"):
        if "app.hiddify.com" in p.read_text(encoding="utf-8", errors="ignore"):
            left.append(str(p))
if left:
    sys.exit(f"FAIL: app.hiddify.com still present in android/: {left}")
print("  no app.hiddify.com remains under android/")
print("rebrand: DONE")
PYEOF
