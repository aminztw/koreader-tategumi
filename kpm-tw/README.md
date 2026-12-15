# KOReader TW KPM repository

This directory is a static KPM repository for the Traditional Chinese fork
(`aminztw/koreader-tategumi`), kept separate from upstream `kpm/` so upstream
syncs from `m-tky/koreader-tategumi` remain conflict-free.

On a Kindle with KPM, add this repository once from kTerm or a scriptlet
(Amazon's search bar currently rejects `:` and `.` before KPM starts; see
[KindleModding/KPM#5](https://github.com/KindleModding/KPM/issues/5)):

```sh
curl -fL https://aminztw.github.io/kpm | sh
```

Or run the full `kpm add-repo` command directly:

```sh
/var/local/kmc/bin/kpm add-repo "https://raw.githubusercontent.com/aminztw/koreader-tategumi/koreader-tw/product/kpm-tw/manifest.json"
```

Then install one channel from the Kindle search bar:

```text
;kpm install koreader-tw
;kpm install koreader-tw-nightly
```

Both packages share `/mnt/us/koreader` and the bundled library launcher
`/mnt/us/documents/KOReader-TW.sh`. Installing either channel replaces program
files while keeping user settings and reading progress intact. `uninstall` only
removes `/mnt/us/documents/KOReader-TW.sh` and preserves `/mnt/us/koreader`.

`source/` holds the package sources. Run `sh kpm-tw/build-packages.sh` to
rebuild the tracked `.kpkg` archives (KPM manifest v2, matching KPM 0.2.x on
current Kindle devices) and `sh kpm-tw/test-packages.sh` to validate them.
