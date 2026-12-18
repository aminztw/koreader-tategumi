# Bopomofo dictionary data

The bundled SQLite dictionary is generated from the source data in
[openvanilla/McBopomofo](https://github.com/openvanilla/McBopomofo), release
3.1.1, commit `f5ba010ce8795d283ee336ca7d16380f200bd2ec` (tag `3.1.1`). The
generator records that immutable revision and can fetch it when rebuilding;
runtime use reads the checked-in database and has no network dependency.

McBopomofo's `BPMFMappings.txt` phrase entries were originally simplified from
libtabe's `tsi.src`. McBopomofo's official [data provenance
notice](https://mcbopomofo.openvanilla.org/textpool.html) identifies libtabe as
a BSD-licensed phrase-data source and says its published frequency data is
released under MIT. The checked-in database preserves the source phrase
spellings/readings and uses McBopomofo's frequency counts for Taiwan-oriented
ranking. It does not include or redistribute the original text corpus.

The applicable notices are retained in `licenses/MCBOPOMOFO-MIT.txt` and
`licenses/LIBTABE-COPYING.txt`. McBopomofo's source-code MIT license is also
included; the database is a derived data artifact, not a copy of its program.

The simplified candidate spellings are generated with the traditional-to-simplified
phrase and character mappings (`TSPhrases.txt` and `TSCharacters.txt`) from
[OpenCC 1.1.9](https://github.com/BYVoid/OpenCC/tree/556ed22496d650bd0b13b6c163be9814637970ae),
commit `556ed22496d650bd0b13b6c163be9814637970ae`. Conversion starts with the
longest matching phrase, uses the first listed conversion for each match, and
falls back to individual character mappings. The generated spellings retain the
Taiwan vocabulary, readings, and ranking from McBopomofo. The license for the
OpenCC mappings is retained in `licenses/OPENCC-APACHE-2.0.txt`.

Run `python3 tools/build_bopomofo_dictionary.py` to regenerate the SQLite file,
or supply pinned local checkouts with `--source` and `--opencc-source` to
rebuild offline.
