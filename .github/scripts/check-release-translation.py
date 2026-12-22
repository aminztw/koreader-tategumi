#!/usr/bin/env python3
"""Verify the Traditional Chinese catalog and Kindle library launcher."""

import subprocess
import sys
import tempfile
from pathlib import Path
from zipfile import ZipFile

CATALOG = "l10n/zh_TW/koreader.mo"
EXPECTED_CJK_FONT = "fonts/noto/NotoSansCJKtc-Regular.otf"
FORBIDDEN_CJK_FONT = "fonts/noto/NotoSansCJKsc-Regular.otf"
SOURCE_PO = Path("l10n_custom/zh_TW/koreader.po")


def canonicalize_mo(mo_bytes):
    with tempfile.NamedTemporaryFile(suffix=".mo") as tmp:
        tmp.write(mo_bytes)
        tmp.flush()
        return subprocess.check_output(["msgunfmt", tmp.name])


def expected_catalog():
    with tempfile.TemporaryDirectory() as directory:
        compiled = Path(directory) / "koreader.mo"
        subprocess.check_call(["msgfmt", "--no-hash", "-o", str(compiled), str(SOURCE_PO)])
        return subprocess.check_output(["msgunfmt", str(compiled)])


EXPECTED = expected_catalog()


def read_catalog(package):
    with ZipFile(package) as archive:
        if package.suffix == ".zip":
            catalogs = [
                entry for entry in archive.namelist()
                if entry == CATALOG or entry.endswith("/" + CATALOG)
            ]
            if len(catalogs) != 1:
                raise SystemExit(f"{package}: expected exactly one Traditional Chinese catalog")
            if package.name.startswith(("koreader-kindlehf-", "koreader-kindlepw2-")):
                scriptlet = "documents/KOReader-TW.sh"
                required = {scriptlet, "koreader/koreader.sh", "extensions/koreader/menu.json"}
                missing = required.difference(archive.namelist())
                if missing:
                    raise SystemExit(f"{package}: missing Kindle launcher files: {', '.join(sorted(missing))}")
                expected = Path("platform/kindle/library-launcher.sh").read_bytes()
                if archive.read(scriptlet) != expected:
                    raise SystemExit(f"{package}: incorrect {scriptlet}")
            return archive.read(catalogs[0])

        with tempfile.TemporaryDirectory() as directory:
            nested = archive.extract("assets/module/koreader.7z", directory)
            return subprocess.check_output(["7z", "x", "-so", nested, CATALOG])


def verify_cjk_font(package):
    with ZipFile(package) as archive:
        if package.suffix == ".zip":
            entries = archive.namelist()
        else:
            with tempfile.TemporaryDirectory() as directory:
                nested = archive.extract("assets/module/koreader.7z", directory)
                listing = subprocess.check_output(["7z", "l", "-ba", "-slt", nested], text=True)
                entries = [
                    line[len("Path = "):]
                    for line in listing.splitlines()
                    if line.startswith("Path = ")
                ]

    def matches(relpath):
        return [entry for entry in entries if entry == relpath or entry.endswith("/" + relpath)]

    if len(matches(EXPECTED_CJK_FONT)) != 1:
        raise SystemExit(f"{package}: expected exactly one {EXPECTED_CJK_FONT}")
    if matches(FORBIDDEN_CJK_FONT):
        raise SystemExit(f"{package}: unexpected {FORBIDDEN_CJK_FONT} found")


if len(sys.argv) == 1:
    raise SystemExit("Provide at least one release ZIP or APK to verify.")

for argument in sys.argv[1:]:
    package = Path(argument)
    if canonicalize_mo(read_catalog(package)) != EXPECTED:
        raise SystemExit(f"{package}: incorrect Traditional Chinese catalog")
    verify_cjk_font(package)
    print(f"{package}: Traditional Chinese catalog and CJK TC font verified")
