#!/usr/bin/env bash
# Zixora Premium rebrand overlay — applies to a pristine Hiddify v5.9.15 checkout.
# Run from the repo root (the CI workflow runs ./zixora/rebrand.sh after checking
# out v5.9.15 and fetching zixora/ from fork main). Idempotent? NO — run once per
# pristine checkout; every edit fails loudly if its anchor is missing or duplicated.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
echo "rebrand: repo root $ROOT"

python3 - <<'PYEOF'
import json
import shutil
import sys
from pathlib import Path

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

print("== version: Zixora Premium 1.0.3 (home redesign; 1.0.2 was the connect-button colours) ==")
# versionCode 50919: one above v1.0.2's 50918, so this installs as an
# update over it (same release key) instead of refusing.
# NOTE: pubspec needs full semver (major.minor.patch) — "1.0+50916" is REJECTED
# by `flutter pub get` ("Invalid version number"), so it is 1.0.3+50919.
# The header will show "1.0.3".
replace_once("pubspec.yaml",
             "version: 5.9.15+50915",
             "version: 1.0.3+50919")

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
             "    - assets/images/logo.svg\n    - assets/images/zixora_logo.png")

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

  static final stem = _svgPath(
    'M40.8 43.2 L54.1 42.9 L59.6 54.3 L35.5 54.3 Z',
  );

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
