#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

REQUIRED_FILES=(
    "_meta.lua"
    "main.lua"
    "LICENSE"
)

usage() {
    cat <<EOF
Usage: ${WRAPPER_NAME:-scripts/sync-plugin.sh <bopomofo|pocketdictionary|tcfontman|kaijuan>} [OPTIONS] [SOURCE_DIR]

Sync or drift-check plugins/${PLUGIN_DIR_NAME:-<plugin>.koplugin}/ against the standalone
${PLUGIN_DIR_NAME:-<plugin>.koplugin} repository or a GitHub Release archive.

Options:
  --check                 Compare files without modifying the working tree.
  --from-release [TAG]    Fetch ${PLUGIN_DIR_NAME:-<plugin>.koplugin}.zip from GitHub Releases
                          (defaults to "latest"; verify SHA-256 checksum).
  -h, --help              Show this help message.

Arguments:
  SOURCE_DIR              Local ${PLUGIN_DIR_NAME:-<plugin>.koplugin} directory
                          (defaults to ../${PLUGIN_DIR_NAME:-<plugin>.koplugin}).
EOF
}

if [[ "$#" -lt 1 ]]; then
    usage >&2
    exit 1
fi

PLUGIN_ID="${1}"
shift

if [[ "${PLUGIN_ID}" == "-h" || "${PLUGIN_ID}" == "--help" ]]; then
    usage
    exit 0
fi

case "${PLUGIN_ID}" in
    bopomofo)
        PLUGIN_DIR_NAME="bopomofo.koplugin"
        WRAPPER_NAME="scripts/sync-bopomofo-plugin.sh"
        RELEASE_BASE_URL="https://github.com/aminztw/bopomofo.koplugin/releases"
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
        OPTIONAL_FILES=()
        ;;
    pocketdictionary)
        PLUGIN_DIR_NAME="pocketdictionary.koplugin"
        WRAPPER_NAME="scripts/sync-pocketdictionary-plugin.sh"
        RELEASE_BASE_URL="https://github.com/aminztw/pocketdictionary.koplugin/releases"
        RUNTIME_FILES=(
            "_meta.lua"
            "main.lua"
            "zhdict_converter.lua"
            "zhdict_sdcv.lua"
            "zhdict_history.lua"
            "zhdict_fonts.lua"
            "zhdict_downloader.lua"
            "zhdict_progress.lua"
            "zhdict_dictmgr.lua"
            "zhdict_ui.lua"
            "zhdict_l10n.lua"
            "zhdict_tables.tsv"
            "resources/zhdict_emblem.svg"
            "LICENSE"
            "DICTIONARY_CREDITS.md"
            "licenses/OPENCC-APACHE-2.0.txt"
        )
        OPTIONAL_FILES=(
            "zhdict_updater.lua"
        )
        ;;
    tcfontman)
        PLUGIN_DIR_NAME="tcfontman.koplugin"
        WRAPPER_NAME="scripts/sync-tcfontman-plugin.sh"
        RELEASE_BASE_URL="https://github.com/aminztw/tcfontman.koplugin/releases"
        RUNTIME_FILES=(
            "_meta.lua"
            "main.lua"
            "platform.lua"
            "catalog.lua"
            "mirror.lua"
            "progress.lua"
            "downloader.lua"
            "ui.lua"
            "fonts.json"
            "LICENSE"
        )
        OPTIONAL_FILES=()
        ;;
    kaijuan)
        PLUGIN_DIR_NAME="kaijuan.koplugin"
        WRAPPER_NAME="scripts/sync-kaijuan-plugin.sh"
        RELEASE_BASE_URL="https://github.com/aminztw/kaijuan.koplugin/releases"
        RUNTIME_FILES=(
            "_meta.lua"
            "main.lua"
            "kaijuan.lua"
            "kaijuan_loader.lua"
            "version.txt"
            "LICENSE"
            "api/archive.lua"
            "api/book.lua"
            "api/epubtw.lua"
            "api/gutenberg.lua"
            "api/libraries.lua"
            "api/multisearch.lua"
            "api/opds.lua"
            "api/source.lua"
            "api/sources.lua"
            "api/wikisource.lua"
            "settings/settings.lua"
            "ui/bookdialog.lua"
            "ui/browserview.lua"
            "ui/format.lua"
            "ui/guideview.lua"
            "ui/homeview.lua"
            "ui/librarydialog.lua"
            "ui/mainmenu.lua"
            "ui/progress.lua"
            "ui/searchdialog.lua"
            "ui/settingsdialog.lua"
            "ui/uikit.lua"
            "util/cache.lua"
            "util/filecheck.lua"
            "util/http.lua"
            "util/opdsfeed.lua"
            "util/stringutil.lua"
            "util/zhutil.lua"
        )
        OPTIONAL_FILES=()
        ;;
    *)
        echo "Error: unknown plugin ID: ${PLUGIN_ID}" >&2
        usage >&2
        exit 1
        ;;
esac

DEST_DIR="${REPO_ROOT}/plugins/${PLUGIN_DIR_NAME}"
ZIP_NAME="${PLUGIN_DIR_NAME}.zip"
SHA_NAME="${ZIP_NAME}.sha256"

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

verify_sha256() {
    local dir="${1}"
    if command -v sha256sum >/dev/null 2>&1; then
        (cd "${dir}" && sha256sum -c "${SHA_NAME}")
    elif command -v shasum >/dev/null 2>&1; then
        (cd "${dir}" && shasum -a 256 -c "${SHA_NAME}")
    else
        echo "Error: neither sha256sum nor shasum is installed." >&2
        exit 1
    fi
}

while [[ "$#" -gt 0 ]]; do
    case "${1}" in
        --check)
            CHECK_ONLY=1
            shift
            ;;
        --from-release)
            FROM_RELEASE=1
            if [[ "$#" -ge 2 && "${2}" != -* ]]; then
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

write_sha256_from_release_api() {
    local api_url
    local json_path="${TMP_DIR}/release.json"
    local sha_hex=""
    local curl_args=(-fsSL -H "Accept: application/vnd.github+json")
    if [[ -n "${GH_TOKEN:-}" ]]; then
        curl_args+=(-H "Authorization: Bearer ${GH_TOKEN}")
    fi
    if [[ "${RELEASE_TAG}" == "latest" ]]; then
        api_url="https://api.github.com/repos/aminztw/${PLUGIN_DIR_NAME}/releases/latest"
    else
        api_url="https://api.github.com/repos/aminztw/${PLUGIN_DIR_NAME}/releases/tags/${RELEASE_TAG}"
    fi
    if ! curl "${curl_args[@]}" -o "${json_path}" "${api_url}"; then
        return 1
    fi
    if command -v jq >/dev/null 2>&1; then
        sha_hex="$(jq -r --arg name "${ZIP_NAME}" '.assets[] | select(.name == $name) | .digest // empty' "${json_path}" | head -n 1)"
    elif command -v python3 >/dev/null 2>&1; then
        sha_hex="$(python3 -c '
import json, sys
data = json.load(open(sys.argv[1], encoding="utf-8"))
target = sys.argv[2]
for asset in data.get("assets") or []:
    if asset.get("name") == target:
        print(asset.get("digest") or "")
        break
' "${json_path}" "${ZIP_NAME}")"
    else
        echo "Error: neither jq nor python3 is installed to parse GitHub Releases API response." >&2
        return 1
    fi
    sha_hex="${sha_hex#sha256:}"
    sha_hex="$(printf '%s' "${sha_hex}" | tr '[:upper:]' '[:lower:]')"
    if [[ ! "${sha_hex}" =~ ^[0-9a-f]{64}$ ]]; then
        return 1
    fi
    printf '%s  %s\n' "${sha_hex}" "${ZIP_NAME}" >"${TMP_DIR}/${SHA_NAME}"
}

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
    curl -fsSL -o "${TMP_DIR}/${ZIP_NAME}" "${download_prefix}/${ZIP_NAME}"
    if ! curl -fsSL -o "${TMP_DIR}/${SHA_NAME}" "${download_prefix}/${SHA_NAME}"; then
        echo "Sidecar ${SHA_NAME} not found; falling back to GitHub Releases API digest." >&2
        if ! write_sha256_from_release_api; then
            echo "Error: failed to obtain a valid SHA-256 digest for ${ZIP_NAME}." >&2
            exit 1
        fi
    fi
    verify_sha256 "${TMP_DIR}"
    unzip -q "${TMP_DIR}/${ZIP_NAME}" -d "${TMP_DIR}/unpacked"
    SOURCE_DIR="${TMP_DIR}/unpacked/${PLUGIN_DIR_NAME}"
else
    if [[ -z "${SOURCE_DIR}" ]]; then
        SOURCE_DIR="${REPO_ROOT}/../${PLUGIN_DIR_NAME}"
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
        .DS_Store | ._* | README.md | README.*.md | CHANGELOG.md | DEVELOPMENT.md)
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
    if [[ "${#OPTIONAL_FILES[@]}" -gt 0 ]]; then
        for rel in "${OPTIONAL_FILES[@]}"; do
            if [[ -f "${SOURCE_DIR}/${rel}" ]]; then
                SYNC_FILES+=("${rel}")
            fi
        done
    fi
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
            echo "MISSING: plugins/${PLUGIN_DIR_NAME}/${rel}" >&2
            drift=1
        elif ! cmp -s "${SOURCE_DIR}/${rel}" "${DEST_DIR}/${rel}"; then
            echo "DIFF: plugins/${PLUGIN_DIR_NAME}/${rel}" >&2
            drift=1
        fi
    done
    if [[ -d "${DEST_DIR}" ]]; then
        while IFS= read -r existing_path; do
            rel="${existing_path#"${DEST_DIR}/"}"
            if ! is_sync_file "${rel}"; then
                echo "EXTRA: plugins/${PLUGIN_DIR_NAME}/${rel}" >&2
                drift=1
            fi
        done < <(find "${DEST_DIR}" -type f | sort)
    fi
    if [[ "${drift}" -ne 0 ]]; then
        exit 1
    fi
    echo "OK: plugins/${PLUGIN_DIR_NAME} matches ${SOURCE_DIR} (${#SYNC_FILES[@]} files)"
    exit 0
fi

STAGE_DIR="$(mktemp -d "${REPO_ROOT}/plugins/.${PLUGIN_DIR_NAME}.sync.XXXXXXXX")"
for rel in "${SYNC_FILES[@]}"; do
    mkdir -p "${STAGE_DIR}/$(dirname "${rel}")"
    cp "${SOURCE_DIR}/${rel}" "${STAGE_DIR}/${rel}"
done
rm -rf "${DEST_DIR}"
mv "${STAGE_DIR}" "${DEST_DIR}"
STAGE_DIR=""

echo "Synced ${#SYNC_FILES[@]} files into plugins/${PLUGIN_DIR_NAME} from ${SOURCE_DIR}"
