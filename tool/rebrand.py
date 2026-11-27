#!/usr/bin/env python3
"""Replace FlClash identity with TotClash identity across the repository.

All values come from totclash.rebrand.json at the repository root.
Run: python tool/rebrand.py

This file is intentionally excluded from replacement so the rules stay intact.
"""

import json
import re
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONFIG_PATH = ROOT / "totclash.rebrand.json"

SKIP_DIRS = {
    ".git", ".dart_tool", ".idea", ".vscode", "build", "dist",
    "node_modules", ".pytest_cache", "__pycache__", "core/Clash.Meta",
}
SKIP_NAMES = {
    "LICENSE", "LICENSE.md", "COPYING", "NOTICE", "rebrand.py",
    "totclash.rebrand.json",
}
NO_SUFFIX_NAMES = {"Makefile", "Dockerfile", ".gitignore", ".gitattributes"}

TEXT_SUFFIXES = {
    ".dart", ".arb", ".yaml", ".yml", ".json", ".md", ".kt", ".kts",
    ".xml", ".go", ".rs", ".toml", ".gradle", ".pro", ".properties",
    ".iss", ".rc", ".cpp", ".h", ".cc", ".m", ".mm", ".swift",
    ".plist", ".pbxproj", ".xcconfig", ".html", ".js", ".mjs", ".sh",
    ".py", ".txt", ".cmake", ".rb", ".is", ".ts", ".tsx", ".cfg",
    ".prop", ".xcscheme",
}

SENTINELS = {
    "__UPSTREAM_CORE_LINK__": "chen08209/Clash.Meta/tree/FlClash",
    "__UPSTREAM_APP_LINK__": "github.com/chen08209/FlClash",
    "__UPSTREAM_APP_LABEL__": "基于 FlClash",
    "__UPSTREAM_APP_LABEL_EN__": "fork of [FlClash]",
    "__UPSTREAM_APP_LABEL_ZH__": "基于 [FlClash]",
    "__UPSTREAM_BADGE__": "based%20on-FlClash",
    "__UPSTREAM_BADGE_LABEL__": "Based on FlClash",
    "__UPSTREAM_PROJECT_NAME__": "upstream FlClash",
}


def load_config():
    with CONFIG_PATH.open(encoding="utf-8") as handle:
        return json.load(handle)


def build_rules(cfg):
    display = cfg["display_name"]
    lower = cfg["lower_name"]
    dart_pkg = cfg["dart_package"]
    app_id = cfg["app_id"]
    repo = cfg["repository"]
    owner = cfg["github_owner"]
    publisher = cfg["publisher"]
    email = cfg["email"]

    return [
        (re.compile(r"chen08209/Clash\.Meta/tree/FlClash"), "__UPSTREAM_CORE_LINK__"),
        (re.compile(r"github\.com/chen08209/FlClash"), "__UPSTREAM_APP_LINK__"),
        (re.compile(r"基于 FlClash"), "__UPSTREAM_APP_LABEL__"),
        (re.compile(r"fork of \[FlClash\]"), "__UPSTREAM_APP_LABEL_EN__"),
        (re.compile(r"基于 \[FlClash\]"), "__UPSTREAM_APP_LABEL_ZH__"),
        (re.compile(r"based%20on-FlClash"), "__UPSTREAM_BADGE__"),
        (re.compile(r"Based on FlClash"), "__UPSTREAM_BADGE_LABEL__"),
        (re.compile(r"upstream FlClash"), "__UPSTREAM_PROJECT_NAME__"),
        (re.compile(r"chen08209/FlClash"), repo),
        (re.compile(r"chen08209/tap"), f"{owner}/tap"),
        (re.compile(r"publisher:\s*chen08209"), f"publisher: {publisher}"),
        (re.compile(r"chen08209\.github\.io"), f"{owner}.github.io"),
        (re.compile(r"destination-github-username:\s*chen08209"),
         f"destination-github-username: {owner}"),
        (re.compile(r"user-email:\s*'[^']*'"), f"user-email: '{email}'"),
        (re.compile(r"owner:\s*'chen08209'"), f"owner: '{owner}'"),
        (re.compile(r"(?m)^(\s*name:\s*)chen08209\s*$"), rf"\g<1>{owner}"),
        (re.compile(r"(?m)^(\s*email:\s*)chen08209@gmail\.com\s*$"), rf"\g<1>{email}"),
        (re.compile(r"(?m)^(\s*packager:\s*)chen08209\s*$"), rf"\g<1>{owner}"),
        (re.compile(r"(?m)^(\s*packagerEmail:\s*)chen08209@gmail\.com\s*$"), rf"\g<1>{email}"),
        (re.compile(r"Copyright © \d{4} com\.follow\. All rights reserved\."),
         f"Copyright © 2026 {display}. All rights reserved."),
        (re.compile(r"com\.follow\\clash"), lambda m: "com\\totclash\\app"),
        (re.compile(r"Copyright \(C\) \d{4} com\.follow\. All rights reserved\."),
         f"Copyright (C) 2026 {display}. All rights reserved."),
        (re.compile(r"com\.follow\.clash"), app_id),
        (re.compile(r"com\.follow\.flClash"), app_id),
        (re.compile(r"com\.follow"), "com.totclash"),
        (re.compile(r"flClash"), "totClash"),
        (re.compile(r"package:fl_clash"), f"package:{dart_pkg}"),
        (re.compile(r"fl_clash"), dart_pkg),
        (re.compile(r"FLCLASH_"), f"{lower.upper()}_"),
        (re.compile(r"FlClash"), display),
        (re.compile(r"flclash"), lower),
    ]


def restore_sentinels(text):
    for token, original in SENTINELS.items():
        text = text.replace(token, original)
    return text


def fix_about_attribution(path):
    if not path.exists():
        return False
    text = path.read_text(encoding="utf-8")
    if "基于 FlClash" in text:
        return False
    old = """              _buildLinkItem(
                glyph: AppGlyphs.send,
                title: 'Telegram',
                url: 'https://t.me/TotClash',
                label: 't.me/TotClash',
              ),"""
    new = """              _buildLinkItem(
                glyph: AppGlyphs.code,
                title: '基于 FlClash',
                url: 'https://github.com/chen08209/FlClash',
                label: 'github.com/chen08209/FlClash',
              ),"""
    if old not in text:
        return False
    path.write_text(text.replace(old, new), encoding="utf-8")
    return True


def rename_android_packages(cfg):
    parts = cfg["app_id"].split(".")
    target = Path("com") / parts[1] / parts[2]
    sources = [
        ROOT / "android/app/src/main/kotlin/com/follow/clash",
        ROOT / "android/common/src/main/java/com/follow/clash",
        ROOT / "android/core/src/main/java/com/follow/clash",
        ROOT / "android/service/src/main/java/com/follow/clash",
    ]
    moved = []
    for source in sources:
        if not source.exists():
            continue
        destination = source.parent.parent.parent / target
        destination.parent.mkdir(parents=True, exist_ok=True)
        if destination.exists():
            shutil.rmtree(destination)
        shutil.move(str(source), str(destination))
        moved.append(str(destination.relative_to(ROOT)).replace("\\", "/"))
    return moved


def cleanup_empty_dirs():
    removed = []
    for parent in [ROOT / "android/app/src/main/kotlin/com",
                   ROOT / "android/common/src/main/java/com",
                   ROOT / "android/core/src/main/java/com",
                   ROOT / "android/service/src/main/java/com"]:
        for name in ["com", "follow"]:
            nested = parent / name
            if nested.exists() and not any(nested.rglob("*")):
                nested.rmdir()
                removed.append(str(nested.relative_to(ROOT)).replace("\\", "/"))
    return removed


def rename_branded_files(cfg):
    renamed = []
    for path in sorted(ROOT.rglob("*FlClash*")):
        if not path.is_file() or ".git" in path.parts:
            continue
        new_name = path.name.replace("FlClash", cfg["display_name"])
        destination = path.with_name(new_name)
        if destination != path:
            path.rename(destination)
            renamed.append(str(destination.relative_to(ROOT)).replace("\\", "/"))
    return renamed


def main():
    cfg = load_config()
    rules = build_rules(cfg)
    changed = []

    for path in sorted(ROOT.rglob("*")):
        if not path.is_file():
            continue
        rel = path.relative_to(ROOT)
        if any(part in SKIP_DIRS for part in rel.parts):
            continue
        if path.name in SKIP_NAMES or path.name.startswith("LICENSE"):
            continue
        if path.suffix.lower() not in TEXT_SUFFIXES and path.name not in NO_SUFFIX_NAMES:
            continue
        try:
            original = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            continue
        updated = original
        for pattern, replacement in rules:
            updated = pattern.sub(replacement, updated)
        if path.name == "make_config.yaml" and "app_id:" in updated:
            updated = re.sub(
                r"(?m)^app_id:\s*\S+",
                f"app_id: {cfg['windows_app_id']}",
                updated,
            )
        updated = restore_sentinels(updated)
        if updated != original:
            path.write_text(updated, encoding="utf-8")
            changed.append(str(rel).replace("\\", "/"))

    attribution_fixed = fix_about_attribution(ROOT / "lib/views/about.dart")
    moved = rename_android_packages(cfg)
    renamed_files = rename_branded_files(cfg)
    removed = cleanup_empty_dirs()

    print(f"changed files: {len(changed)}")
    for name in changed:
        print(f"  M {name}")
    print(f"android package dirs moved: {len(moved)}")
    for name in moved:
        print(f"  R {name}")
    print(f"branded files renamed: {len(renamed_files)}")
    for name in renamed_files:
        print(f"  F {name}")
    print(f"empty dirs removed: {len(removed)}")
    print(f"about attribution fixed: {attribution_fixed}")


if __name__ == "__main__":
    main()
