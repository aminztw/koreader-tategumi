#!/bin/sh
# Name: Install KOReaderTW for Kobo
# Author: aminztw

# Standalone USB one-click installer and repair tool for KOReaderTW + NickelMenu
# on Kobo e-readers (macOS / Linux).

set -eu

REPOSITORY="${KOREADER_TW_REPO:-aminztw/koreader-tategumi}"
CHANNEL="${KOREADER_TW_CHANNEL:-stable}"
KOBO_MOUNT="${KOREADER_TW_KOBO_MOUNT:-}"
TARGET_OVERRIDE="${KOREADER_TW_TARGET:-}"
REPAIR_ONLY="0"
NO_REBOOT_PATCH="0"
EXCLUDE_LINE='ExcludeSyncFolders=(\\.(?!kobo|adobe).+|([^.][^/]*/)+\\..+)'

usage() {
    cat <<'EOF'
Usage: install-kobo.sh [options]

Install or repair KOReaderTW and NickelMenu on a USB-connected Kobo e-reader.

Options:
  --stable               Install the latest stable release (default)
  --nightly              Install the latest development (nightly) release
  --development          Alias for --nightly
  --repair-only          Reinstall NickelMenu and repair config/patches only
  --no-reboot-patch      Do not install 9-exit-to-reboot.lua
  --mount <path>         Specify KOBOeReader mount path manually
  --target <kobo|kobov5> Override firmware package target (kobo or kobov5)
  -h, --help             Show this help message
EOF
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --stable)
            CHANNEL="stable"
            ;;
        --nightly | --development)
            CHANNEL="nightly"
            ;;
        --repair-only)
            REPAIR_ONLY="1"
            ;;
        --no-reboot-patch)
            NO_REBOOT_PATCH="1"
            ;;
        --mount)
            if [ "$#" -lt 2 ]; then
                echo "Error: --mount requires a path argument." >&2
                exit 1
            fi
            KOBO_MOUNT="$2"
            shift
            ;;
        --mount=*)
            KOBO_MOUNT="${1#--mount=}"
            ;;
        --target)
            if [ "$#" -lt 2 ]; then
                echo "Error: --target requires kobo or kobov5." >&2
                exit 1
            fi
            TARGET_OVERRIDE="$2"
            shift
            ;;
        --target=*)
            TARGET_OVERRIDE="${1#--target=}"
            ;;
        -h | --help)
            usage
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
    shift
done

case "${CHANNEL}" in
    stable | nightly) ;;
    *)
        echo "Unsupported channel: ${CHANNEL} (expected stable or nightly)." >&2
        exit 1
        ;;
esac

if ! command -v curl >/dev/null 2>&1; then
    echo "Error: curl is required." >&2
    exit 1
fi

if ! command -v tar >/dev/null 2>&1; then
    echo "Error: tar is required." >&2
    exit 1
fi

detect_mount() {
    for candidate in \
        "/Volumes/KOBOeReader" \
        /media/*/KOBOeReader \
        /run/media/*/KOBOeReader \
        "/mnt/KOBOeReader"; do
        if [ -d "${candidate}/.kobo" ]; then
            printf '%s\n' "${candidate}"
            return 0
        fi
    done
    return 1
}

if [ -z "${KOBO_MOUNT}" ]; then
    if ! KOBO_MOUNT="$(detect_mount)"; then
        echo "Error: Could not find a mounted Kobo e-reader (expected .kobo directory)." >&2
        echo "Connect your Kobo via USB and tap Connect, or pass --mount <path>." >&2
        exit 1
    fi
fi

if [ ! -d "${KOBO_MOUNT}/.kobo" ]; then
    echo "Error: ${KOBO_MOUNT} does not look like a Kobo drive (missing .kobo directory)." >&2
    exit 1
fi

detect_firmware_major() {
    version_file="${KOBO_MOUNT}/.kobo/version"
    if [ ! -f "${version_file}" ]; then
        printf '4\n'
        return 0
    fi
    fw_ver="$(awk -F',' '{print $3; exit}' "${version_file}" 2>/dev/null || true)"
    fw_major="${fw_ver%%.*}"
    case "${fw_major}" in
        '' | *[!0-9]*)
            printf '4\n'
            ;;
        *)
            printf '%s\n' "${fw_major}"
            ;;
    esac
}

FW_MAJOR="$(detect_firmware_major)"

if [ -n "${TARGET_OVERRIDE}" ]; then
    TARGET="${TARGET_OVERRIDE}"
elif [ "${FW_MAJOR}" -ge 5 ]; then
    TARGET="kobov5"
else
    TARGET="kobo"
fi

case "${TARGET}" in
    kobo)
        NM_FILENAME="KoboRoot.tgz"
        DEFAULT_NM_URL="https://github.com/pgaskin/NickelMenu/releases/latest/download/KoboRoot.tgz"
        ;;
    kobov5)
        NM_FILENAME="Kobo.tgz"
        DEFAULT_NM_URL="https://github.com/nicoverbruggen/NickelMenu/releases/latest/download/Kobo.tgz"
        ;;
    *)
        echo "Unsupported target: ${TARGET} (expected kobo or kobov5)." >&2
        exit 1
        ;;
esac

if [ -n "${KOREADER_TW_ARCHIVE_URL:-}" ]; then
    ARCHIVE_URL="${KOREADER_TW_ARCHIVE_URL}"
elif [ "${CHANNEL}" = "nightly" ]; then
    ARCHIVE_URL="https://github.com/${REPOSITORY}/releases/download/nightly/koreader-${TARGET}-latest-nightly.targz"
else
    ARCHIVE_URL="https://github.com/${REPOSITORY}/releases/latest/download/koreader-${TARGET}-latest-stable.targz"
fi

NM_URL="${KOREADER_TW_NM_URL:-${DEFAULT_NM_URL}}"

TMP_DIR="$(mktemp -d)"
cleanup() {
    rm -rf "${TMP_DIR}"
}
trap cleanup EXIT INT TERM

ADDS_DIR="${KOBO_MOUNT}/.adds"
KOBO_DIR="${KOBO_MOUNT}/.kobo"
NM_DIR="${ADDS_DIR}/nm"

if [ "${REPAIR_ONLY}" = "0" ]; then
    TMP_ARCHIVE="${TMP_DIR}/koreader.targz"
    echo "Downloading KOReaderTW (${CHANNEL}, ${TARGET})..."
    curl -fsSL --retry 3 --connect-timeout 20 "${ARCHIVE_URL}" -o "${TMP_ARCHIVE}"

    echo "Verifying KOReaderTW archive..."
    tar -tzf "${TMP_ARCHIVE}" >/dev/null

    echo "Extracting KOReaderTW to ${ADDS_DIR}..."
    mkdir -p "${ADDS_DIR}"
    tar -xzf "${TMP_ARCHIVE}" -C "${ADDS_DIR}"
fi

TMP_NM="${TMP_DIR}/${NM_FILENAME}"
echo "Downloading NickelMenu (${NM_FILENAME})..."
curl -fsSL --retry 3 --connect-timeout 20 "${NM_URL}" -o "${TMP_NM}"

echo "Verifying NickelMenu archive..."
tar -tzf "${TMP_NM}" >/dev/null

mkdir -p "${KOBO_DIR}" "${NM_DIR}"
rm -f "${NM_DIR}/uninstall"

has_nm_config="0"
for entry in "${NM_DIR}"/*; do
    [ -f "${entry}" ] || continue
    base_name="$(basename "${entry}")"
    case "${base_name}" in
        doc | uninstall | ._*)
            continue
            ;;
        *)
            has_nm_config="1"
            break
            ;;
    esac
done

if [ "${has_nm_config}" = "0" ]; then
    if [ -f "${ADDS_DIR}/config" ]; then
        echo "Migrating misplaced ${ADDS_DIR}/config to ${NM_DIR}/config..."
        mv "${ADDS_DIR}/config" "${NM_DIR}/config"
    else
        echo "Creating default NickelMenu config at ${NM_DIR}/config..."
        cat <<'EOF' >"${NM_DIR}/config"
menu_item : main : KOReader : cmd_spawn : quiet : exec /mnt/onboard/.adds/koreader/koreader.sh
menu_item : main : 重新掃描書庫 : nickel_misc : rescan_books_full
menu_item : main : 切換深色模式 : nickel_setting : toggle : dark_mode
menu_item : main : 重新開機 : power : reboot
EOF
    fi
fi

CONF_DIR="${KOBO_DIR}/Kobo"
CONF_FILE="${CONF_DIR}/Kobo eReader.conf"
mkdir -p "${CONF_DIR}"

if [ ! -f "${CONF_FILE}" ]; then
    printf '[FeatureSettings]\n%s\n' "${EXCLUDE_LINE}" >"${CONF_FILE}"
else
    TMP_CONF="${TMP_DIR}/kobo.conf"
    EXCLUDE_LINE="${EXCLUDE_LINE}" awk '
        BEGIN {
            target = ENVIRON["EXCLUDE_LINE"]
            replaced = 0
            in_feature = 0
            inserted = 0
        }
        {
            sub(/\r$/, "")
            if ($0 ~ /^ExcludeSyncFolders=/) {
                if (!replaced) {
                    print target
                    replaced = 1
                }
                next
            }
            if ($0 == "[FeatureSettings]") {
                print $0
                in_feature = 1
                next
            }
            if (in_feature && $0 ~ /^\[/ && !replaced && !inserted) {
                print target
                inserted = 1
                in_feature = 0
            }
            print $0
        }
        END {
            if (!replaced && !inserted) {
                if (!in_feature) {
                    print ""
                    print "[FeatureSettings]"
                }
                print target
            }
        }
    ' "${CONF_FILE}" >"${TMP_CONF}"
    cp "${TMP_CONF}" "${CONF_FILE}"
fi

if [ "${NO_REBOOT_PATCH}" = "0" ] && [ -d "${ADDS_DIR}/koreader" ]; then
    PATCH_DIR="${ADDS_DIR}/koreader/patches"
    mkdir -p "${PATCH_DIR}"
    cat <<'EOF' >"${PATCH_DIR}/9-exit-to-reboot.lua"
-- Safety net for Kobo firmware 4.45+/4.46+ Bluetooth + soft-exit crash that triggers NickelMenu failsafe.
-- Converts soft exits back to Nickel (exit code 0 or nil) into a clean device reboot (exit code 88),
-- while preserving Restart KOReader (85), USBMS (86), and Reboot/PowerOff (88).
local Device = require("device")
local UIManager = require("ui/uimanager")
local logger = require("logger")

if Device:isKobo() and Device:canReboot() then
    local rc = UIManager._exit_code
    if rc == nil or rc == 0 then
        logger.info("9-exit-to-reboot: converting exit code", rc, "to clean reboot")
        Device:reboot()
        os.exit(88, true)
    end
end
EOF
fi

cp "${TMP_NM}" "${KOBO_DIR}/${NM_FILENAME}"

if command -v dot_clean >/dev/null 2>&1; then
    dot_clean -m "${KOBO_MOUNT}" 2>/dev/null || true
fi
find "${ADDS_DIR}" "${KOBO_DIR}" -name '._*' -delete 2>/dev/null || true

echo ""
echo "Kobo setup complete (${KOBO_MOUNT}, target=${TARGET})."
echo "1. Safely eject ${KOBO_MOUNT} before unplugging USB."
echo "2. Let your Kobo reboot automatically to install ${NM_FILENAME}."
echo "3. After reaching the home screen, wait at least 30 seconds before interacting or rebooting."
