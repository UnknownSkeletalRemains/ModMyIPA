#!/usr/bin/env python3
"""Copy the App Store lookup sources and insert the field into EditAppInfoView."""
from pathlib import Path
import shutil
import sys

ROOT = Path(__file__).resolve().parents[1]
SOURCE_DIR = ROOT / "ModMyIPA"
PATCH_FILES = ("AppStoreBundleLookup.swift", "AppStoreBundleLinkField.swift")


def fail(message: str) -> None:
    print(f"ERROR: {message}", file=sys.stderr)
    raise SystemExit(1)


def main() -> None:
    if not SOURCE_DIR.is_dir():
        fail("Не найдена папка ModMyIPA с исходниками приложения.")

    for name in PATCH_FILES:
        src = ROOT / name
        if not src.is_file():
            fail(f"Не найден файл патча: {name}")
        dst = SOURCE_DIR / name
        shutil.copy2(src, dst)
        print(f"Copied {name} -> {dst.relative_to(ROOT)}")

    candidates = []
    for path in SOURCE_DIR.rglob("*.swift"):
        if path.name in PATCH_FILES:
            continue
        try:
            content = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            continue
        if "app_bundle" in content and "TextField" in content:
            candidates.append((path, content))

    if len(candidates) != 1:
        names = ", ".join(str(p.relative_to(ROOT)) for p, _ in candidates) or "none"
        fail(
            "Не удалось однозначно определить Swift-файл редактора бандла. "
            f"Кандидаты: {names}. Найдите TextField для $ipafile.app_bundle "
            "и вставьте AppStoreBundleLinkField(bundleID: $ipafile.app_bundle) "
            "непосредственно перед ним."
        )

    view_path, content = candidates[0]
    marker = "AppStoreBundleLinkField(bundleID: $ipafile.app_bundle)"
    if marker in content:
        print(f"Field already present in {view_path.relative_to(ROOT)}")
        return

    binding_pos = content.find("app_bundle")
    textfield_pos = content.rfind("TextField", 0, binding_pos)
    if textfield_pos < 0:
        fail(
            f"В {view_path.relative_to(ROOT)} найден app_bundle, но перед ним "
            "не найден TextField. Добавьте AppStoreBundleLinkField вручную."
        )

    line_start = content.rfind("\n", 0, textfield_pos) + 1
    line = content[line_start:textfield_pos]
    indent = line[: len(line) - len(line.lstrip())]
    insertion = f"{indent}{marker}\n"
    updated = content[:line_start] + insertion + content[line_start:]
    view_path.write_text(updated, encoding="utf-8")
    print(f"Inserted App Store URL field into {view_path.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
