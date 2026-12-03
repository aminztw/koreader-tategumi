#!/usr/bin/env python3
"""Build the bundled Zhuyin dictionary from pinned McBopomofo and OpenCC data.

The source checkouts are fetched only while regenerating the artifact. The reader
uses the tracked SQLite file and never needs network access.
"""

from __future__ import annotations

import argparse
from functools import cache
import os
import pathlib
import sqlite3
import subprocess
import tempfile


REPOSITORY = "https://github.com/openvanilla/McBopomofo.git"
REVISION = "f5ba010ce8795d283ee336ca7d16380f200bd2ec"  # release 3.1.1
OPENCC_REPOSITORY = "https://github.com/BYVoid/OpenCC.git"
OPENCC_REVISION = "556ed22496d650bd0b13b6c163be9814637970ae"  # ver.1.1.9
TONE_MARKS = "ˉˊˇˋ˙"
ROOT = pathlib.Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "frontend/ui/data/keyboardlayouts/zhuyin_dictionary.sqlite3"


def source_directory(repo: pathlib.Path, revision: str, directory: str, files: tuple[str, ...]) -> pathlib.Path:
    actual = subprocess.check_output(["git", "-C", str(repo), "rev-parse", "HEAD"], text=True).strip()
    if actual != revision:
        raise SystemExit(f"Expected {repo} at {revision}, got {actual}")
    paths = [f"{directory}/{name}" for name in files]
    subprocess.run(["git", "-C", str(repo), "diff", "--quiet", revision, "--", *paths], check=True)
    return repo / directory


def clone_source(repo: pathlib.Path, url: str, tag: str) -> pathlib.Path:
    subprocess.run(["git", "clone", "--quiet", "--depth", "1", "--branch", tag, url, str(repo)], check=True)
    return repo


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


def load_mappings(path: pathlib.Path) -> dict[str, str]:
    mappings = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        source, targets = line.split("\t")
        mappings[source] = targets.split()[0]
    return mappings


def build(data_dir: pathlib.Path, opencc_data_dir: pathlib.Path, output: pathlib.Path) -> int:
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

    phrases = load_mappings(opencc_data_dir / "TSPhrases.txt")
    characters = load_mappings(opencc_data_dir / "TSCharacters.txt")
    max_phrase_length = max(map(len, phrases))

    @cache
    def simplified_form(candidate: str) -> str | None:
        # OpenCC t2s uses longest phrase matches and the first listed conversion.
        converted = []
        start = 0
        while start < len(candidate):
            end = min(start + max_phrase_length, len(candidate))
            for stop in range(end, start, -1):
                phrase = candidate[start:stop]
                if phrase in phrases:
                    converted.append(phrases[phrase])
                    start = stop
                    break
            else:
                char = candidate[start]
                converted.append(characters.get(char, char))
                start += 1
        result = "".join(converted)
        # Store only overrides. Identical spellings use the existing candidate.
        return result if result != candidate else None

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
                frequency INTEGER NOT NULL,
                simplified TEXT
            );
        """)
        db.executemany(
            "INSERT INTO candidates VALUES (?, ?, ?, ?, ?)",
            ((code, toneless(code), candidate, frequency, simplified_form(candidate))
             for (code, candidate), frequency in sorted(entries.items())),
        )
        db.executescript("""
            CREATE INDEX candidates_toneless_rank ON candidates(toneless, frequency DESC, candidate);
            PRAGMA user_version = 2;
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
    parser.add_argument("--opencc-source", type=pathlib.Path, help="OpenCC 1.1.9 checkout at the pinned commit")
    parser.add_argument("--output", type=pathlib.Path, default=OUTPUT)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="zhuyin-data-") as temp:
        workspace = pathlib.Path(temp)
        repo = args.source or clone_source(workspace / "McBopomofo", REPOSITORY, "3.1.1")
        opencc_repo = args.opencc_source or clone_source(workspace / "OpenCC", OPENCC_REPOSITORY, "ver.1.1.9")
        data_dir = source_directory(repo, REVISION, "Source/Data", ("BPMFBase.txt", "BPMFMappings.txt", "phrase.occ"))
        opencc_data_dir = source_directory(opencc_repo, OPENCC_REVISION, "data/dictionary", ("TSPhrases.txt", "TSCharacters.txt"))
        count = build(data_dir, opencc_data_dir, args.output)
    print(f"Wrote {count:,} pronunciation/candidate pairs to {args.output}")


if __name__ == "__main__":
    main()
