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

# Upload both the selected package output and local binary packages produced by xbps-src.
require_line 'dist/*.xbps'
require_line 'void-packages/hostdir/binpkgs/**/*.xbps'
require_line 'uses: actions/upload-artifact@v7'
require_line 'if-no-files-found: error'

echo "shared xbps binary-package, ccache, sequential restore/save and artifact upload checks passed"
