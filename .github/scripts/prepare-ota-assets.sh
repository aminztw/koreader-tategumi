#!/usr/bin/env bash
set -euo pipefail

usage() {
    echo "Usage: ${0} ARTIFACTS_DIR nightly|stable VERSION OTA_BASE_URL [--include-installers]" >&2
    exit 1
}

if [[ "$#" -lt 4 || "$#" -gt 5 ]]; then
    usage
fi

ARTIFACTS_DIR="${1}"
CHANNEL="${2}"
VERSION="${3}"
OTA_BASE_URL="${4}"
INCLUDE_INSTALLERS=0

if [[ "${CHANNEL}" != "nightly" && "${CHANNEL}" != "stable" ]]; then
    usage
fi
if [[ ! "${VERSION}" =~ ^v[0-9][A-Za-z0-9._-]*$ ]]; then
    echo "Invalid version: ${VERSION}" >&2
    exit 1
fi
if [[ "$#" -eq 5 ]]; then
    if [[ "${5}" == "--include-installers" ]]; then
        INCLUDE_INSTALLERS=1
    else
        usage
    fi
fi

shopt -s globstar nullglob

sudo apt-get update -qq
sudo apt-get install -y p7zip-full gettext zsync meson

# 1. Verify shipped translations and derive .tar.xz / .targz OTA archives from ZIPs.
python3 .github/scripts/check-release-translation.py "${ARTIFACTS_DIR}"/*/*.zip "${ARTIFACTS_DIR}"/*/*.apk
bash .github/scripts/convert-ota-assets.sh "${ARTIFACTS_DIR}" "${CHANNEL}" "${VERSION}"

# 2. Create model aliases, versioned copies, and Android "link" OTA index files.
cp "${ARTIFACTS_DIR}/kobo/koreader-kobo-latest-${CHANNEL}.zip" \
    "${ARTIFACTS_DIR}/kobo/koreader-kobov5-latest-${CHANNEL}.zip"
cp "${ARTIFACTS_DIR}/kobo/koreader-kobo-latest-${CHANNEL}.targz" \
    "${ARTIFACTS_DIR}/kobo/koreader-kobov5-latest-${CHANNEL}.targz"
cp "${ARTIFACTS_DIR}/kindle/koreader-kindle-latest-${CHANNEL}.zip" \
    "${ARTIFACTS_DIR}/kindle/koreader-kindle-legacy-latest-${CHANNEL}.zip"
cp "${ARTIFACTS_DIR}/kindle/koreader-kindle-latest-${CHANNEL}.targz" \
    "${ARTIFACTS_DIR}/kindle/koreader-kindle-legacy-latest-${CHANNEL}.targz"

for f in "${ARTIFACTS_DIR}"/**/*-latest-"${CHANNEL}".zip "${ARTIFACTS_DIR}"/**/*-latest-"${CHANNEL}".targz; do
    cp "${f}" "${f/latest-${CHANNEL}/${VERSION}}"
done

for f in "${ARTIFACTS_DIR}"/**/*-latest-"${CHANNEL}".apk; do
    cp "${f}" "${f/latest-${CHANNEL}/${VERSION}}"
done

echo "koreader-android-arm64-${VERSION}.apk" \
    >"${ARTIFACTS_DIR}/android-arm64/koreader-android-arm64-latest-${CHANNEL}"
echo "koreader-android-${VERSION}.apk" \
    >"${ARTIFACTS_DIR}/android-arm/koreader-android-latest-${CHANNEL}"

# 3. Generate zsync metadata and versioned copies.
for f in "${ARTIFACTS_DIR}"/**/*-"${VERSION}".targz; do
    name="$(basename "${f}")"
    channel_name="${name/${VERSION}/latest-${CHANNEL}}"
    dir="$(dirname "${f}")"
    zsyncmake -u "${OTA_BASE_URL}/${channel_name}" \
        -o "${dir}/${channel_name%.targz}.zsync" \
        "${f}"
done

for f in "${ARTIFACTS_DIR}"/**/*-latest-"${CHANNEL}".zsync; do
    cp "${f}" "${f/latest-${CHANNEL}/${VERSION}}"
done

# 4. Build kotasync manifest tool and generate manifests for .tar.xz archives.
make -C base/kotasync PARALLEL_JOBS="${PARALLEL_JOBS:-3}" OUTPUT_DIR=build appdir
KOTASYNC="$(find "${PWD}/base/kotasync/build" -path '*/AppDir/AppRun' -type f -print -quit)"
test -n "${KOTASYNC}"

cp "${ARTIFACTS_DIR}/kobo/koreader-kobo-${VERSION}.tar.xz" \
    "${ARTIFACTS_DIR}/kobo/koreader-kobov5-${VERSION}.tar.xz"
cp "${ARTIFACTS_DIR}/kindle/koreader-kindle-${VERSION}.tar.xz" \
    "${ARTIFACTS_DIR}/kindle/koreader-kindle-legacy-${VERSION}.tar.xz"

for package in "${ARTIFACTS_DIR}"/**/*.tar.xz; do
    name="$(basename "${package}")"
    latest_name="${name%%-"${VERSION}"*}-latest-${CHANNEL}.kotasync"
    "${KOTASYNC}" make "${package}" "$(dirname "${package}")/${latest_name}"
done

# 5. Include legacy zsync migration helper and (for stable releases) installers.
mkdir -p "${ARTIFACTS_DIR}/migration"
cp tools/migration/otamanager.lua "${ARTIFACTS_DIR}/migration/otamanager.lua"

if [[ "${INCLUDE_INSTALLERS}" -eq 1 ]]; then
    mkdir -p "${ARTIFACTS_DIR}/installer"
    cp scripts/install-kindle.sh "${ARTIFACTS_DIR}/installer/install-kindle.sh"
    cp scripts/install-kobo.sh "${ARTIFACTS_DIR}/installer/install-kobo.sh"
    cp scripts/install-kobo.ps1 "${ARTIFACTS_DIR}/installer/install-kobo.ps1"
fi

find "${ARTIFACTS_DIR}/" -type f | sort
