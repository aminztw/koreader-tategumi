#!/bin/sh

set -eu

SCRIPT="scripts/install-kobo.sh"

sh -n "${SCRIPT}"

TMP_DIR="$(mktemp -d)"
cleanup() {
    rm -rf "${TMP_DIR}"
}
trap cleanup EXIT INT TERM

# Create a mock Kobo release archive (.targz extracts koreader/ into .adds/).
PKG_SRC="${TMP_DIR}/pkg-src"
mkdir -p "${PKG_SRC}/koreader"
printf '#!/bin/sh\necho koreader\n' >"${PKG_SRC}/koreader/koreader.sh"
printf 'new-kobo-version\n' >"${PKG_SRC}/koreader/git-rev"
chmod 755 "${PKG_SRC}/koreader/koreader.sh"

GOOD_ARCHIVE="${TMP_DIR}/koreader-kobo-latest-stable.targz"
tar -C "${PKG_SRC}" -czf "${GOOD_ARCHIVE}" koreader

# Create a mock NickelMenu .tgz archive.
NM_SRC="${TMP_DIR}/nm-src"
mkdir -p "${NM_SRC}/usr/local/Kobo/imageformats" "${NM_SRC}/mnt/onboard/.adds/nm"
printf 'libnm\n' >"${NM_SRC}/usr/local/Kobo/imageformats/libnm.so"
printf 'doc\n' >"${NM_SRC}/mnt/onboard/.adds/nm/doc"

GOOD_NM="${TMP_DIR}/KoboRoot.tgz"
tar -C "${NM_SRC}" -czf "${GOOD_NM}" usr mnt

BAD_ARCHIVE="${TMP_DIR}/corrupt.tgz"
printf 'not-a-gzip-archive\n' >"${BAD_ARCHIVE}"

# Provide a mock curl binary that copies local fixtures and records requested URLs.
MOCK_BIN="${TMP_DIR}/bin"
mkdir -p "${MOCK_BIN}"
URL_LOG="${TMP_DIR}/curl-urls.log"
cat <<'EOF' >"${MOCK_BIN}/curl"
#!/bin/sh
set -eu
out=""
url=""
while [ "$#" -gt 0 ]; do
    case "$1" in
        -o)
            out="$2"
            shift 2
            ;;
        --retry | --connect-timeout)
            shift 2
            ;;
        -*)
            shift
            ;;
        *)
            url="$1"
            shift
            ;;
    esac
done
printf '%s\n' "${url}" >>"${MOCK_CURL_LOG}"
case "${url}" in
    *corrupt*)
        cp "${MOCK_BAD_ARCHIVE}" "${out}"
        ;;
    *KoboRoot.tgz* | *Kobo.tgz*)
        cp "${MOCK_GOOD_NM}" "${out}"
        ;;
    *)
        cp "${MOCK_GOOD_ARCHIVE}" "${out}"
        ;;
esac
EOF
chmod 755 "${MOCK_BIN}/curl"

export PATH="${MOCK_BIN}:${PATH}"
export MOCK_CURL_LOG="${URL_LOG}"
export MOCK_GOOD_ARCHIVE="${GOOD_ARCHIVE}"
export MOCK_GOOD_NM="${GOOD_NM}"
export MOCK_BAD_ARCHIVE="${BAD_ARCHIVE}"

EXPECTED_EXCLUDE='ExcludeSyncFolders=(\\.(?!kobo|adobe).+|([^.][^/]*/)+\\..+)'

# 1. Fresh 4.x install: downloads kobo stable + KoboRoot.tgz, preserves user settings,
#    creates .adds/nm/config, fixes broken ExcludeSyncFolders, installs reboot patch, cleans ._*.
: >"${URL_LOG}"
KOBO_4X="${TMP_DIR}/kobo-4x"
mkdir -p "${KOBO_4X}/.kobo/Kobo" "${KOBO_4X}/.adds/koreader" "${KOBO_4X}/.adds/nm"
printf 'N367,4.9.77,4.46.23852,4.9.77,4.9.77,0000\n' >"${KOBO_4X}/.kobo/version"
printf 'user-settings\n' >"${KOBO_4X}/.adds/koreader/settings.reader.lua"
printf 'stray\n' >"${KOBO_4X}/.adds/nm/._uninstall"
printf 'stray\n' >"${KOBO_4X}/.kobo/._KoboRoot.tgz"
cat <<'EOF' >"${KOBO_4X}/.kobo/Kobo/Kobo eReader.conf"
[ApplicationPreferences]
CurrentLocale=zh-TW

[FeatureSettings]
ExcludeSyncFolders=((?!kobo|adobe).+|([^.][^/]*/)+.*)

[Reading]
DarkMode=false
EOF

sh "${SCRIPT}" --mount "${KOBO_4X}" >/dev/null

test -f "${KOBO_4X}/.adds/koreader/koreader.sh"
test -f "${KOBO_4X}/.kobo/KoboRoot.tgz"
test -f "${KOBO_4X}/.adds/nm/config"
test -f "${KOBO_4X}/.adds/koreader/patches/9-exit-to-reboot.lua"
grep -Fx 'user-settings' "${KOBO_4X}/.adds/koreader/settings.reader.lua" >/dev/null
grep -Fx 'new-kobo-version' "${KOBO_4X}/.adds/koreader/git-rev" >/dev/null
grep -Fx "${EXPECTED_EXCLUDE}" "${KOBO_4X}/.kobo/Kobo/Kobo eReader.conf" >/dev/null
grep -Fx 'DarkMode=false' "${KOBO_4X}/.kobo/Kobo/Kobo eReader.conf" >/dev/null
grep -Fx 'https://github.com/aminztw/koreader-tategumi/releases/latest/download/koreader-kobo-latest-stable.targz' "${URL_LOG}" >/dev/null
grep -Fx 'https://github.com/pgaskin/NickelMenu/releases/latest/download/KoboRoot.tgz' "${URL_LOG}" >/dev/null
test ! -e "${KOBO_4X}/.adds/nm/._uninstall"
test ! -e "${KOBO_4X}/.kobo/._KoboRoot.tgz"

if command -v luajit >/dev/null 2>&1; then
    luajit -bl "${KOBO_4X}/.adds/koreader/patches/9-exit-to-reboot.lua" >/dev/null
fi

# 2. 6.x firmware + --nightly + --no-reboot-patch selects kobov5 and nicoverbruggen Kobo.tgz.
: >"${URL_LOG}"
KOBO_6X="${TMP_DIR}/kobo-6x"
mkdir -p "${KOBO_6X}/.kobo"
printf 'N367,4.9.77,6.0.279225,4.9.77,4.9.77,0000\n' >"${KOBO_6X}/.kobo/version"

sh "${SCRIPT}" --mount "${KOBO_6X}" --nightly --no-reboot-patch >/dev/null

test -f "${KOBO_6X}/.kobo/Kobo.tgz"
test ! -e "${KOBO_6X}/.adds/koreader/patches/9-exit-to-reboot.lua"
grep -Fx 'https://github.com/aminztw/koreader-tategumi/releases/download/nightly/koreader-kobov5-latest-nightly.targz' "${URL_LOG}" >/dev/null
grep -Fx 'https://github.com/nicoverbruggen/NickelMenu/releases/latest/download/Kobo.tgz' "${URL_LOG}" >/dev/null

# 3. --repair-only skips KOReader download, migrates misplaced .adds/config, removes nm/uninstall.
: >"${URL_LOG}"
KOBO_REPAIR="${TMP_DIR}/kobo-repair"
mkdir -p "${KOBO_REPAIR}/.kobo/Kobo" "${KOBO_REPAIR}/.adds/koreader" "${KOBO_REPAIR}/.adds/nm"
printf 'N367,4.9.77,4.46.23852,4.9.77,4.9.77,0000\n' >"${KOBO_REPAIR}/.kobo/version"
printf 'keep-existing-rev\n' >"${KOBO_REPAIR}/.adds/koreader/git-rev"
printf 'menu_item : main : Custom : power : reboot\n' >"${KOBO_REPAIR}/.adds/config"
: >"${KOBO_REPAIR}/.adds/nm/uninstall"

sh "${SCRIPT}" --mount "${KOBO_REPAIR}" --repair-only >/dev/null

test -f "${KOBO_REPAIR}/.kobo/KoboRoot.tgz"
test ! -e "${KOBO_REPAIR}/.adds/config"
test ! -e "${KOBO_REPAIR}/.adds/nm/uninstall"
grep -Fx 'menu_item : main : Custom : power : reboot' "${KOBO_REPAIR}/.adds/nm/config" >/dev/null
grep -Fx 'keep-existing-rev' "${KOBO_REPAIR}/.adds/koreader/git-rev" >/dev/null
if grep -q 'koreader-kobo-latest' "${URL_LOG}"; then
    echo "Expected --repair-only to skip KOReader download" >&2
    exit 1
fi

# 4. Preserves existing custom .adds/nm/myconfig without creating duplicate config.
KOBO_CUSTOM_NM="${TMP_DIR}/kobo-custom-nm"
mkdir -p "${KOBO_CUSTOM_NM}/.kobo" "${KOBO_CUSTOM_NM}/.adds/nm"
printf 'menu_item : main : MyItem : power : reboot\n' >"${KOBO_CUSTOM_NM}/.adds/nm/myconfig"

sh "${SCRIPT}" --mount "${KOBO_CUSTOM_NM}" --repair-only >/dev/null

test -f "${KOBO_CUSTOM_NM}/.adds/nm/myconfig"
test ! -e "${KOBO_CUSTOM_NM}/.adds/nm/config"

# 5. Creates Kobo eReader.conf from scratch when missing, and appends [FeatureSettings] when absent.
KOBO_NO_CONF="${TMP_DIR}/kobo-no-conf"
mkdir -p "${KOBO_NO_CONF}/.kobo"
sh "${SCRIPT}" --mount "${KOBO_NO_CONF}" --repair-only >/dev/null
grep -Fx '[FeatureSettings]' "${KOBO_NO_CONF}/.kobo/Kobo/Kobo eReader.conf" >/dev/null
grep -Fx "${EXPECTED_EXCLUDE}" "${KOBO_NO_CONF}/.kobo/Kobo/Kobo eReader.conf" >/dev/null

KOBO_NO_SECTION="${TMP_DIR}/kobo-no-section"
mkdir -p "${KOBO_NO_SECTION}/.kobo/Kobo"
printf '[Reading]\nDarkMode=true\n' >"${KOBO_NO_SECTION}/.kobo/Kobo/Kobo eReader.conf"
sh "${SCRIPT}" --mount "${KOBO_NO_SECTION}" --repair-only >/dev/null
grep -Fx 'DarkMode=true' "${KOBO_NO_SECTION}/.kobo/Kobo/Kobo eReader.conf" >/dev/null
grep -Fx '[FeatureSettings]' "${KOBO_NO_SECTION}/.kobo/Kobo/Kobo eReader.conf" >/dev/null
grep -Fx "${EXPECTED_EXCLUDE}" "${KOBO_NO_SECTION}/.kobo/Kobo/Kobo eReader.conf" >/dev/null

# 6. Corrupt KOReader archive aborts before touching existing files or placing KoboRoot.tgz.
KOBO_BAD_KO="${TMP_DIR}/kobo-bad-ko"
mkdir -p "${KOBO_BAD_KO}/.kobo" "${KOBO_BAD_KO}/.adds/koreader"
printf 'existing-good\n' >"${KOBO_BAD_KO}/.adds/koreader/git-rev"

if KOREADER_TW_ARCHIVE_URL="https://example.invalid/corrupt-ko.targz" \
    sh "${SCRIPT}" --mount "${KOBO_BAD_KO}" >/dev/null 2>&1; then
    echo "Expected corrupt KOReader archive to fail" >&2
    exit 1
fi

grep -Fx 'existing-good' "${KOBO_BAD_KO}/.adds/koreader/git-rev" >/dev/null
test ! -e "${KOBO_BAD_KO}/.kobo/KoboRoot.tgz"

# 7. Corrupt NickelMenu archive aborts before placing .kobo/KoboRoot.tgz.
KOBO_BAD_NM="${TMP_DIR}/kobo-bad-nm"
mkdir -p "${KOBO_BAD_NM}/.kobo"

if KOREADER_TW_NM_URL="https://example.invalid/corrupt-nm.tgz" \
    sh "${SCRIPT}" --mount "${KOBO_BAD_NM}" --repair-only >/dev/null 2>&1; then
    echo "Expected corrupt NickelMenu archive to fail" >&2
    exit 1
fi

test ! -e "${KOBO_BAD_NM}/.kobo/KoboRoot.tgz"

echo "install-kobo.sh tests passed."
