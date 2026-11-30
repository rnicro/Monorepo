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

# Every package build must enable the compiler cache.
require_line 'XBPS_CCACHE: "1"'

# Serial execution is required because GitHub caches are immutable snapshots:
# each package must finish/save before the next one restores the shared prefix.
require_line 'max-parallel: 1'

# Cache the three distinct xbps-src inputs used across package builds.
require_line 'void-packages/hostdir/repocache-*'
require_line 'void-packages/hostdir/binpkgs'
require_line 'void-packages/hostdir/ccache'

# The cache key is unique per job but its restore prefix is shared across packages.
require_line 'key: xbps-shared-${{ runner.os }}-${{ env.XBPS_TARGET_ARCH }}-${{ steps.void-revision.outputs.commit }}-${{ github.run_id }}-${{ matrix.package }}'
require_line 'xbps-shared-${{ runner.os }}-${{ env.XBPS_TARGET_ARCH }}-${{ steps.void-revision.outputs.commit }}-'

# Upload only the current build output. The shared local binary repository is a
# cache and may contain older package versions, so it must not be published.
require_line 'path: dist/*.xbps'
require_line 'uses: actions/upload-artifact@v7'
require_line 'uses: actions/download-artifact@v8'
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

# The update check must finish in validation before the build matrix starts.
require_line 'name: Check upstream releases and refresh build dependency cache'
require_line 'maint/check-updates.sh --download-cache'

# Manual builds publish available package artifacts even when one matrix leg fails.
require_line 'name: Publish available XBPS packages'
require_line "always() && github.ref == 'refs/heads/main'"
require_line "needs.build.result == 'success' || needs.build.result == 'failure'"
require_line 'continue-on-error: true'
require_line 'PACKAGE_SELECTION: ${{ inputs.package }}'
require_line "if: steps.collect.outputs.has_packages == 'true'"
require_line 'uses: softprops/action-gh-release@v3'
require_line "Selected packages without artifacts: ${{ steps.collect.outputs.missing_packages || 'none' }}"
require_line 'permissions:'
require_line 'contents: write'

echo "shared dependency caches, pre-build update checks and public release checks passed"
