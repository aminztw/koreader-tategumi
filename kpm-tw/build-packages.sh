#!/bin/sh

set -eu

for package_id in koreader-tw koreader-tw-nightly; do
    source_dir="kpm-tw/source/${package_id}"
    artifact_dir="kpm-tw/packages/${package_id}/artifacts"
    artifact="${artifact_dir}/${package_id}_1.0.0_kindlehf-kindlepw2.kpkg"

    mkdir -p "${artifact_dir}"
    COPYFILE_DISABLE=1 tar --format=ustar -C "${source_dir}" -czf "${artifact}" \
        channel install.sh launch.sh manifest.json uninstall.sh
done
