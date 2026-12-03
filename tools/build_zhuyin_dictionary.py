#!/usr/bin/env python3
"""Build the bundled read-only Zhuyin dictionary from pinned McBopomofo data.

The source checkout is fetched only while regenerating the artifact. The reader
uses the tracked SQLite file and never needs network access.
"""

from __future__ import annotations

import argparse
import os
import pathlib
import sqlite3
import subprocess
import tempfile


REPOSITORY = "https://github.com/openvanilla/McBopomofo.git"
REVISION = "f5ba010ce8795d283ee336ca7d16380f200bd2ec"  # release 3.1.1
TONE_MARKS = "ˉˊˇˋ˙"
ROOT = pathlib.Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "frontend/ui/data/keyboardlayouts/zhuyin_dictionary.sqlite3"


def source_directory(repo: pathlib.Path) -> pathlib.Path:
    actual = subprocess.check_output(["git", "-C", str(repo), "rev-parse", "HEAD"], text=True).strip()
    if actual != REVISION:
        raise SystemExit(f"Expected McBopomofo {REVISION}, got {actual}")
    for name in ("BPMFBase.txt", "BPMFMappings.txt", "phrase.occ"):
        subprocess.run(["git", "-C", str(repo), "diff", "--quiet", REVISION, "--", f"Source/Data/{name}"], check=True)
    return repo / "Source/Data"


def toneless(code: str) -> str:
    return "".join(char for char in code if char not in TONE_MARKS)


def canonical_syllable(code: str) -> str:
    return code if any(mark in code for mark in TONE_MARKS) else code + "ˉ"


def load_occurrences(path: pathlib.Path) -> dict[str, int]:
    occurrences: dict[str, int] = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        fields = line.split()
        if len(fields) >= 2:
            try:
                occurrences[fields[0]] = int(fields[1])
            except ValueError:
                continue
    return occurrences


def build(data_dir: pathlib.Path, output: pathlib.Path) -> int:
    occurrences = load_occurrences(data_dir / "phrase.occ")
    entries: dict[tuple[str, str], int] = {}

    for line in (data_dir / "BPMFBase.txt").read_text(encoding="utf-8").splitlines():
        fields = line.split()
        if len(fields) >= 2:
            candidate, code = fields[:2]
            code = canonical_syllable(code)
            entries[(code, candidate)] = max(entries.get((code, candidate), 0), occurrences.get(candidate, 0))

    for line in (data_dir / "BPMFMappings.txt").read_text(encoding="utf-8").splitlines():
        fields = line.split()
        if len(fields) >= 2:
            candidate, syllables = fields[0], fields[1:]
            code = "".join(canonical_syllable(syllable) for syllable in syllables)
            entries[(code, candidate)] = max(entries.get((code, candidate), 0), occurrences.get(candidate, 0))

    output.parent.mkdir(parents=True, exist_ok=True)
    fd, temp_name = tempfile.mkstemp(prefix=output.name + ".", suffix=".tmp", dir=output.parent)
    os.close(fd)
    temp_output = pathlib.Path(temp_name)
    temp_output.unlink()
    db = sqlite3.connect(temp_output)
    try:
        db.executescript("""
            PRAGMA page_size = 4096;
            PRAGMA journal_mode = OFF;
            PRAGMA synchronous = OFF;
            CREATE TABLE candidates (
                code TEXT NOT NULL,
                toneless TEXT NOT NULL,
                candidate TEXT NOT NULL,
                frequency INTEGER NOT NULL
            );
        """)
        db.executemany(
            "INSERT INTO candidates VALUES (?, ?, ?, ?)",
            ((code, toneless(code), candidate, frequency)
             for (code, candidate), frequency in sorted(entries.items())),
        )
        db.executescript("""
            CREATE INDEX candidates_toneless_rank ON candidates(toneless, frequency DESC, candidate);
            PRAGMA user_version = 1;
            VACUUM;
        """)
        db.close()
        os.replace(temp_output, output)
    except BaseException:
        db.close()
        if temp_output.exists():
            temp_output.unlink()
        raise
    return len(entries)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=pathlib.Path, help="McBopomofo 3.1.1 checkout at the pinned commit")
    parser.add_argument("--output", type=pathlib.Path, default=OUTPUT)
    args = parser.parse_args()
    if args.source:
        data_dir = source_directory(args.source)
        count = build(data_dir, args.output)
    else:
        with tempfile.TemporaryDirectory(prefix="mcbopomofo-data-") as temp:
            repo = pathlib.Path(temp) / "McBopomofo"
            subprocess.run(
                ["git", "clone", "--quiet", "--depth", "1", "--branch", "3.1.1", REPOSITORY, str(repo)],
                check=True,
            )
            data_dir = source_directory(repo)
            count = build(data_dir, args.output)
    print(f"Wrote {count:,} pronunciation/candidate pairs to {args.output}")


if __name__ == "__main__":
    main()
