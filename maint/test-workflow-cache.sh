#!/usr/bin/env bash
set -euo pipefail

workflow="${1:-.github/workflows/build.yml}"
[ -s "$workflow" ] || {
  echo "Missing GitHub Actions workflow: $workflow" >&2
  exit 1
}

require_line() {
  local pattern="$1"
  grep -Fq -- "$pattern" "$workflow" || {
    echo "Workflow is missing required cache/artifact setting: $pattern" >&2
    exit 1
  }
}

require_action() {
  local action="$1"
  grep -Eq "^[[:space:]]*uses: ${action}@v[0-9]+([.]|$)" "$workflow" || {
    echo "Workflow is missing a versioned action reference: ${action}" >&2
    exit 1
  }
}

# Every package build must enable the compiler cache.
require_line 'XBPS_CCACHE: "1"'
require_line 'libc:'
require_line 'default: glibc'
require_line '          - glibc'
require_line '          - musl'
require_line '          - foot'
require_line '          - both'
require_line 'XBPS_TARGET_ARCH: ${{ matrix.libc == '\''glibc'\'' && '\''x86_64'\'' || '\''x86_64-musl'\'' }}'
require_line 'name: Prepare ${{ matrix.libc }} dependency cache'
require_line 'libc: ${{ fromJSON(inputs.libc == '\''both'\'' && '\''["glibc","musl"]'\'' || format('\''["{0}"]'\'', inputs.libc)) }}'

# Serial execution is required because GitHub caches are immutable snapshots:
# each package must finish/save before the next one restores the shared prefix.
require_line 'max-parallel: 1'

# Cache the three distinct xbps-src inputs used across package builds.
require_line 'void-packages/hostdir/repocache-*'
require_line 'void-packages/hostdir/binpkgs'
require_line 'void-packages/hostdir/ccache'

# The cache key is unique per job but its restore prefix is shared across packages.
require_line 'key: xbps-shared-${{ runner.os }}-${{ env.XBPS_TARGET_ARCH }}-${{ steps.void-revision.outputs.commit }}-${{ github.run_id }}-${{ matrix.package }}'
require_line 'name: ${{ matrix.package }}-${{ matrix.libc }}'
require_line 'xbps-shared-${{ runner.os }}-${{ env.XBPS_TARGET_ARCH }}-${{ steps.void-revision.outputs.commit }}-'

# Upload only the current build output. The shared local binary repository is a
# cache and may contain older package versions, so it must not be published.
require_line 'path: dist/*.xbps'
# Check action identity, not pinned major versions that Dependabot routinely updates.
require_action 'actions/checkout'
require_action 'actions/cache'
require_action 'actions/upload-artifact'
require_action 'actions/download-artifact'
require_line 'if-no-files-found: ignore'
artifact_block="$(sed -n '/- name: Upload compiled XBPS packages/,/retention-days:/p' "$workflow")"
grep -Fq 'if: ${{ always() }}' <<< "$artifact_block" || {
  echo "package artifact upload must still run after a failed build step" >&2
  exit 1
}
if grep -Fq 'hostdir/binpkgs/**/*.xbps' <<< "$artifact_block"; then
  echo "Stale cached XBPS packages must not be included in release artifacts." >&2
  exit 1
fi

# Only binary dependency caches are refreshed; local package templates are not update-checked.
require_line 'maint/check-updates.sh --download-cache'
if grep -Eq 'update-check|--source-only|Check upstream package versions' "$workflow"; then
  echo "Workflow must not run upstream version checks for repository packages." >&2
  exit 1
fi

# Manual builds publish available package artifacts even when one matrix leg fails.
require_line 'name: Publish available XBPS packages'
publish_block="$(sed -n '/^  publish:/,$p' "$workflow")"
grep -Eq '^[[:space:]]*uses: actions/checkout@v[0-9]+' <<< "$publish_block" || {
  echo "publish job must check out the collector script before running it" >&2
  exit 1
}
require_line "always() && github.ref == 'refs/heads/main'"
require_line "needs.build.result == 'success' || needs.build.result == 'failure'"
require_line 'continue-on-error: true'
require_line 'PACKAGE_SELECTION: ${{ inputs.package }}'
require_line 'LIBC_SELECTION: ${{ inputs.libc }}'
require_line 'run: bash maint/collect-release-artifacts.sh'
require_line 'bash maint/test-collect-release-artifacts.sh'
require_line "if: steps.collect.outputs.has_packages == 'true'"
require_action 'softprops/action-gh-release'
require_line 'body: |'
require_line 'steps.collect.outputs.missing_packages'
require_line 'foot'
require_line 'permissions:'
require_line 'contents: write'

echo "shared dependency caches, binary dependency cache checks and public release checks passed"
