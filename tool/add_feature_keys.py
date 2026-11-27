#!/usr/bin/env python3
"""Add l10n keys used by the rule-hit and merge features."""

from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

TRANSLATIONS = {
    "en": ("Rule hits", "Merge"),
    "zh": ("规则命中", "配置合并"),
    "es": ("Coincidencias de reglas", "Fusión"),
    "fr": ("Correspondances de règles", "Fusion"),
    "ja": ("ルール命中", "マージ"),
    "ko": ("규칙 적중", "병합"),
    "ru": ("Срабатывания правил", "Объединение"),
}


def insert_after(text, marker, addition):
    index = text.index(marker)
    end = text.index("\n", index) + 1
    return text[:end] + addition + text[end:]


def main():
    for locale, (hits, merge) in TRANSLATIONS.items():
        arb = ROOT / f"arb/intl_{locale}.arb"
        text = arb.read_text(encoding="utf-8")
        addition = f'  "ruleHits": "{hits}",\n  "mergeConfig": "{merge}",\n'
        arb.write_text(insert_after(text, '  "rule": ', addition), encoding="utf-8")
        print("ARB", arb.name)

    base = ROOT / "lib/l10n/l10n.dart"
    text = base.read_text(encoding="utf-8")
    addition = (
        "\n  /// No description provided for @ruleHits.\n"
        "  String get ruleHits;\n"
        "\n  /// No description provided for @mergeConfig.\n"
        "  String get mergeConfig;\n"
    )
    base.write_text(insert_after(text, "  String get rule;", addition), encoding="utf-8")
    print("DART", base.name)

    for locale, (hits, merge) in TRANSLATIONS.items():
        path = ROOT / f"lib/l10n/l10n_{locale}.dart"
        text = path.read_text(encoding="utf-8")
        addition = (
            "\n  @override\n"
            f"  String get ruleHits => '{hits}';\n"
            "\n  @override\n"
            f"  String get mergeConfig => '{merge}';\n"
        )
        path.write_text(
            insert_after(text, "  String get rule => ", addition),
            encoding="utf-8",
        )
        print("DART", path.name)


if __name__ == "__main__":
    main()
