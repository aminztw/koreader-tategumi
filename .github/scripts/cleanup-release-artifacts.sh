#!/usr/bin/env bash
set -euo pipefail

repository_actions="repos/${GITHUB_REPOSITORY:?}/actions"
run_id=${GITHUB_RUN_ID:?}
artifact_ids=$(gh api --paginate "${repository_actions}/runs/${run_id}/artifacts?per_page=100" \
    --jq '.artifacts[].id')

if [[ -n "${artifact_ids}" ]]; then
    while IFS= read -r artifact_id; do
        gh api --method DELETE "${repository_actions}/artifacts/${artifact_id}"
    done <<< "${artifact_ids}"
fi
