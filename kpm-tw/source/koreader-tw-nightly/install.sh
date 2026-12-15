#!/bin/sh

# KPM invokes this from the unpacked package directory, so CHANNEL is part of
# this package.
set -eu

REPOSITORY="aminztw/koreader-tategumi"
PACKAGE_ID="koreader-tw-nightly"
CHANNEL="$(cat ./channel)"
TMP_ARCHIVE="/mnt/us/kmc/kpm/tmp/${PACKAGE_ID}.targz"

mkdir -p /mnt/us/kmc/kpm/tmp

cleanup() {
    rm -f "${TMP_ARCHIVE}"
}
trap cleanup EXIT INT TERM

if [ -f /lib/ld-linux-armhf.so.3 ]; then
    TARGET="kindlehf"
else
    TARGET="kindlepw2"
fi

if [ "${CHANNEL}" = "nightly" ]; then
    URL="https://github.com/${REPOSITORY}/releases/download/nightly/koreader-${TARGET}-latest-nightly.targz"
else
    URL="https://github.com/${REPOSITORY}/releases/latest/download/koreader-${TARGET}-latest-stable.targz"
fi

echo "Installing KOReader TW (${CHANNEL}, ${TARGET})..."
curl -fsSL --retry 3 --connect-timeout 20 "${URL}" -o "${TMP_ARCHIVE}"

tar -tzf "${TMP_ARCHIVE}" >/dev/null

# The Kindle release archive owns koreader/, extensions/, and
# documents/KOReader-TW.sh.
tar -xzf "${TMP_ARCHIVE}" -C /mnt/us
rm -f "${TMP_ARCHIVE}"

if [ -f '/mnt/us/documents/KOReader-TW.sh' ]; then
    chmod 755 '/mnt/us/documents/KOReader-TW.sh'
fi

echo "KOReader TW installation complete."
