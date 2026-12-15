#!/bin/sh

set -eu

SCRIPT="scripts/install-kindle.sh"

sh -n "${SCRIPT}"

TMP_DIR="$(mktemp -d)"
cleanup() {
    rm -rf "${TMP_DIR}"
}
trap cleanup EXIT INT TERM

# Create a minimal realistic Kindle release archive.
PKG_SRC="${TMP_DIR}/pkg-src"
mkdir -p "${PKG_SRC}/koreader" "${PKG_SRC}/extensions/koreader/bin" "${PKG_SRC}/documents"
printf '#!/bin/sh\necho koreader\n' >"${PKG_SRC}/koreader/koreader.sh"
printf 'new-version\n' >"${PKG_SRC}/koreader/git-rev"
printf '#!/bin/sh\n# Name: KOReaderTW\nexec /mnt/us/koreader/koreader.sh --asap\n' >"${PKG_SRC}/documents/KOReader-TW.sh"
printf 'launcher\n' >"${PKG_SRC}/extensions/koreader/bin/launcher"
chmod 755 "${PKG_SRC}/koreader/koreader.sh" "${PKG_SRC}/documents/KOReader-TW.sh"

GOOD_ARCHIVE="${TMP_DIR}/koreader-kindlehf-latest-stable.targz"
tar -C "${PKG_SRC}" -czf "${GOOD_ARCHIVE}" koreader extensions documents

BAD_ARCHIVE="${TMP_DIR}/corrupt.targz"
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
    *install-kindle.sh*)
        cp "${MOCK_SCRIPT_FIXTURE}" "${out}"
        ;;
    *corrupt*)
        cp "${MOCK_BAD_ARCHIVE}" "${out}"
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
export MOCK_BAD_ARCHIVE="${BAD_ARCHIVE}"
export MOCK_SCRIPT_FIXTURE="${PWD}/${SCRIPT}"

# 1. Fresh install on KindleHF preserves user settings and installs launcher.
ROOT_HF="${TMP_DIR}/mnt-hf"
mkdir -p "${ROOT_HF}/koreader"
printf 'user-settings\n' >"${ROOT_HF}/koreader/settings.reader.lua"
ARMHF_MARK="${TMP_DIR}/ld-linux-armhf.so.3"
: >"${ARMHF_MARK}"

KOREADER_TW_INSTALL_ROOT="${ROOT_HF}" \
    KOREADER_TW_ARMHF_LOADER="${ARMHF_MARK}" \
    KOREADER_TW_IS_RUNNING="0" \
    sh "${SCRIPT}" >/dev/null

test -f "${ROOT_HF}/koreader/koreader.sh"
test -x "${ROOT_HF}/documents/KOReader-TW.sh"
grep -Fx 'user-settings' "${ROOT_HF}/koreader/settings.reader.lua" >/dev/null
grep -Fx 'https://github.com/aminztw/koreader-tategumi/releases/latest/download/koreader-kindlehf-latest-stable.targz' "${URL_LOG}" >/dev/null

# 2. PW2 auto-detection and nightly channel flag.
: >"${URL_LOG}"
ROOT_PW2="${TMP_DIR}/mnt-pw2"
KOREADER_TW_INSTALL_ROOT="${ROOT_PW2}" \
    KOREADER_TW_ARMHF_LOADER="${TMP_DIR}/missing-armhf-loader" \
    KOREADER_TW_IS_RUNNING="0" \
    sh "${SCRIPT}" --nightly >/dev/null

grep -Fx 'https://github.com/aminztw/koreader-tategumi/releases/download/nightly/koreader-kindlepw2-latest-nightly.targz' "${URL_LOG}" >/dev/null

# 3. Running KOReader stages a library scriptlet instead of overwriting.
: >"${URL_LOG}"
ROOT_RUN="${TMP_DIR}/mnt-running"
mkdir -p "${ROOT_RUN}/koreader"
printf 'old-version\n' >"${ROOT_RUN}/koreader/git-rev"

KOREADER_TW_INSTALL_ROOT="${ROOT_RUN}" \
    KOREADER_TW_ARMHF_LOADER="${ARMHF_MARK}" \
    KOREADER_TW_IS_RUNNING="1" \
    sh -s <"${SCRIPT}" >/dev/null

test -x "${ROOT_RUN}/documents/Install-KOReaderTW.sh"
grep -Fx 'old-version' "${ROOT_RUN}/koreader/git-rev" >/dev/null

# 4. Running the staged scriptlet after exiting KOReader installs and cleans itself up.
KOREADER_TW_INSTALL_ROOT="${ROOT_RUN}" \
    KOREADER_TW_ARMHF_LOADER="${ARMHF_MARK}" \
    KOREADER_TW_IS_RUNNING="0" \
    "${ROOT_RUN}/documents/Install-KOReaderTW.sh" >/dev/null

grep -Fx 'new-version' "${ROOT_RUN}/koreader/git-rev" >/dev/null
test ! -e "${ROOT_RUN}/documents/Install-KOReaderTW.sh"

# 5. Corrupt archive aborts before touching existing installation or leaving temp files.
ROOT_BAD="${TMP_DIR}/mnt-bad"
mkdir -p "${ROOT_BAD}/koreader"
printf 'existing-good\n' >"${ROOT_BAD}/koreader/git-rev"

if KOREADER_TW_INSTALL_ROOT="${ROOT_BAD}" \
    KOREADER_TW_ARMHF_LOADER="${ARMHF_MARK}" \
    KOREADER_TW_IS_RUNNING="0" \
    KOREADER_TW_ARCHIVE_URL="https://example.invalid/corrupt.targz" \
    sh "${SCRIPT}" >/dev/null 2>&1; then
    echo "Expected corrupt archive to fail" >&2
    exit 1
fi

grep -Fx 'existing-good' "${ROOT_BAD}/koreader/git-rev" >/dev/null
if ls "${ROOT_BAD}"/.koreader-tw-install.tmp.* >/dev/null 2>&1; then
    echo "Expected temp archive cleanup after failure" >&2
    exit 1
fi

echo "install-kindle.sh tests passed."
