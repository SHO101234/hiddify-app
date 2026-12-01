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
replace_once("lib/features/home/widget/home_page.dart",
             "Assets.images.logo.svg(height: 24),",
             "Assets.images.zixoraLogo.image(height: 24),")
replace_once("lib/features/intro/widget/intro_page.dart",
             "return Assets.images.logo.svg(width: size, height: size);",
             "return Assets.images.zixoraLogo.image(width: size, height: size);")
replace_once("lib/features/common/qr_code_dialog.dart",
             "Assets.images.logo.svg(colorFilter: ColorFilter.mode(colors.onPrimary, BlendMode.srcIn))",
             "Assets.images.zixoraLogo.image(color: colors.onPrimary, colorBlendMode: BlendMode.srcIn)")
replace_once("lib/features/proxy/widget/proxy_tile.dart",
             "child: Assets.images.logo.svg(\n              width: size,\n              height: size,\n              colorFilter: ColorFilter.mode(colors[b], BlendMode.srcIn),\n            ),",
             "child: Assets.images.zixoraLogo.image(\n              width: size,\n              height: size,\n              color: colors[b],\n              colorBlendMode: BlendMode.srcIn,\n            ),")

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
