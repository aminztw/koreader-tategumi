#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
DEST_DIR="${REPO_ROOT}/plugins/bopomofo.koplugin"
RELEASE_BASE_URL="https://github.com/aminztw/bopomofo.koplugin/releases"

REQUIRED_FILES=(
    "_meta.lua"
    "main.lua"
    "LICENSE"
)

RUNTIME_FILES=(
    "_meta.lua"
    "main.lua"
    "bopomofo_keyboard.lua"
    "bopomofo_composition.lua"
    "bopomofo_dictionary.lua"
    "bopomofo_dictionary.sqlite3"
    "bopomofo_history.lua"
    "bopomofo_l10n.lua"
    "LICENSE"
    "BOPOMOFO_DICTIONARY_CREDITS.md"
    "licenses/LIBTABE-COPYING.txt"
    "licenses/MCBOPOMOFO-MIT.txt"
    "licenses/OPENCC-APACHE-2.0.txt"
)

CHECK_ONLY=0
FROM_RELEASE=0
RELEASE_TAG="latest"
SOURCE_DIR=""
TMP_DIR=""
STAGE_DIR=""

cleanup() {
    if [[ -n "${TMP_DIR}" && -d "${TMP_DIR}" ]]; then
        rm -rf "${TMP_DIR}"
    fi
    if [[ -n "${STAGE_DIR}" && -d "${STAGE_DIR}" ]]; then
        rm -rf "${STAGE_DIR}"
    fi
}
trap cleanup EXIT

usage() {
    cat <<'EOF'
Usage: scripts/sync-bopomofo-plugin.sh [OPTIONS] [SOURCE_DIR]

Sync or drift-check plugins/bopomofo.koplugin/ against the standalone
bopomofo.koplugin repository or a GitHub Release archive.

Options:
  --check                 Compare files without modifying the working tree.
  --from-release [TAG]    Fetch bopomofo.koplugin.zip from GitHub Releases
                          (defaults to "latest"; verify SHA-256 checksum).
  -h, --help              Show this help message.

Arguments:
  SOURCE_DIR              Local bopomofo.koplugin directory
                          (defaults to ../bopomofo.koplugin).
EOF
}

verify_sha256() {
    local dir="${1}"
    if command -v sha256sum >/dev/null 2>&1; then
        (cd "${dir}" && sha256sum -c bopomofo.koplugin.zip.sha256)
    elif command -v shasum >/dev/null 2>&1; then
        (cd "${dir}" && shasum -a 256 -c bopomofo.koplugin.zip.sha256)
    else
        echo "Error: neither sha256sum nor shasum is installed." >&2
        exit 1
    fi
}

while [[ $# -gt 0 ]]; do
    case "${1}" in
        --check)
            CHECK_ONLY=1
            shift
            ;;
        --from-release)
            FROM_RELEASE=1
            if [[ $# -ge 2 && "${2}" != -* ]]; then
                RELEASE_TAG="${2}"
                shift 2
            else
                RELEASE_TAG="latest"
                shift
            fi
            ;;
        -h | --help)
            usage
            exit 0
            ;;
        -*)
            echo "Unknown option: ${1}" >&2
            usage >&2
            exit 1
            ;;
        *)
            if [[ -n "${SOURCE_DIR}" ]]; then
                echo "Unexpected extra argument: ${1}" >&2
                usage >&2
                exit 1
            fi
            SOURCE_DIR="${1}"
            shift
            ;;
    esac
done

if [[ "${FROM_RELEASE}" -eq 1 ]]; then
    if [[ -n "${SOURCE_DIR}" ]]; then
        echo "Error: cannot specify both --from-release and SOURCE_DIR." >&2
        exit 1
    fi
    TMP_DIR="$(mktemp -d)"
    if [[ "${RELEASE_TAG}" == "latest" ]]; then
        download_prefix="${RELEASE_BASE_URL}/latest/download"
    else
        download_prefix="${RELEASE_BASE_URL}/download/${RELEASE_TAG}"
    fi
    curl -fsSL -o "${TMP_DIR}/bopomofo.koplugin.zip" "${download_prefix}/bopomofo.koplugin.zip"
    curl -fsSL -o "${TMP_DIR}/bopomofo.koplugin.zip.sha256" "${download_prefix}/bopomofo.koplugin.zip.sha256"
    verify_sha256 "${TMP_DIR}"
    unzip -q "${TMP_DIR}/bopomofo.koplugin.zip" -d "${TMP_DIR}/unpacked"
    SOURCE_DIR="${TMP_DIR}/unpacked/bopomofo.koplugin"
else
    if [[ -z "${SOURCE_DIR}" ]]; then
        SOURCE_DIR="${REPO_ROOT}/../bopomofo.koplugin"
    fi
fi

if [[ ! -d "${SOURCE_DIR}" ]]; then
    echo "Error: source directory does not exist: ${SOURCE_DIR}" >&2
    exit 1
fi

for rel in "${REQUIRED_FILES[@]}"; do
    if [[ ! -f "${SOURCE_DIR}/${rel}" ]]; then
        echo "Error: missing required source file: ${SOURCE_DIR}/${rel}" >&2
        exit 1
    fi
done

is_excluded_release_file() {
    local rel="${1}"
    local base
    base="$(basename "${rel}")"
    case "${base}" in
        .DS_Store | ._*)
            return 0
            ;;
    esac
    case "${rel}" in
        spec/* | */spec/* | tools/* | */tools/* | .git/* | */.git/* | __pycache__/* | */__pycache__/* | dist/* | */dist/*)
            return 0
            ;;
    esac
    return 1
}

SYNC_FILES=()
if [[ "${FROM_RELEASE}" -eq 1 ]]; then
    while IFS= read -r src_path; do
        rel="${src_path#"${SOURCE_DIR}/"}"
        if ! is_excluded_release_file "${rel}"; then
            SYNC_FILES+=("${rel}")
        fi
    done < <(find "${SOURCE_DIR}" -type f | sort)
    if [[ "${#SYNC_FILES[@]}" -eq 0 ]]; then
        echo "Error: no runtime files found in ${SOURCE_DIR}" >&2
        exit 1
    fi
else
    for rel in "${RUNTIME_FILES[@]}"; do
        if [[ ! -f "${SOURCE_DIR}/${rel}" ]]; then
            echo "Error: missing required source file: ${SOURCE_DIR}/${rel}" >&2
            exit 1
        fi
        SYNC_FILES+=("${rel}")
    done
fi

is_sync_file() {
    local target="${1}"
    local item
    for item in "${SYNC_FILES[@]}"; do
        if [[ "${item}" == "${target}" ]]; then
            return 0
        fi
    done
    return 1
}

if [[ "${CHECK_ONLY}" -eq 1 ]]; then
    drift=0
    for rel in "${SYNC_FILES[@]}"; do
        if [[ ! -f "${DEST_DIR}/${rel}" ]]; then
            echo "MISSING: plugins/bopomofo.koplugin/${rel}" >&2
            drift=1
        elif ! cmp -s "${SOURCE_DIR}/${rel}" "${DEST_DIR}/${rel}"; then
            echo "DIFF: plugins/bopomofo.koplugin/${rel}" >&2
            drift=1
        fi
    done
    if [[ -d "${DEST_DIR}" ]]; then
        while IFS= read -r existing_path; do
            rel="${existing_path#"${DEST_DIR}/"}"
            if ! is_sync_file "${rel}"; then
                echo "EXTRA: plugins/bopomofo.koplugin/${rel}" >&2
                drift=1
            fi
        done < <(find "${DEST_DIR}" -type f | sort)
    fi
    if [[ "${drift}" -ne 0 ]]; then
        exit 1
    fi
    echo "OK: plugins/bopomofo.koplugin matches ${SOURCE_DIR} (${#SYNC_FILES[@]} files)"
    exit 0
fi

STAGE_DIR="$(mktemp -d "${REPO_ROOT}/plugins/.bopomofo.koplugin.sync.XXXXXXXX")"
for rel in "${SYNC_FILES[@]}"; do
    mkdir -p "${STAGE_DIR}/$(dirname "${rel}")"
    cp "${SOURCE_DIR}/${rel}" "${STAGE_DIR}/${rel}"
done
rm -rf "${DEST_DIR}"
mv "${STAGE_DIR}" "${DEST_DIR}"
STAGE_DIR=""

echo "Synced ${#SYNC_FILES[@]} files into plugins/bopomofo.koplugin from ${SOURCE_DIR}"
