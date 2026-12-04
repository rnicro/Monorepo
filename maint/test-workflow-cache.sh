#!/usr/bin/env bash
set -euo pipefail

workflow="${1:-.github/workflows/build.yml}"
[ -s "$workflow" ] || {
  echo "Missing GitHub Actions workflow: $workflow" >&2
  exit 1
}
if [[ -e .github/workflows/build-musl.yml ]]; then
  echo "The redundant reusable musl workflow still exists." >&2
  exit 1
fi

require_line() {
  grep -Fq -- "$1" "$workflow" || {
    echo "Workflow is missing required setting: $1" >&2
    exit 1
  }
}

require_action() {
  local action="$1"
  grep -Eq "^[[:space:]]*uses: ${action}@v[0-9]+([.]|$)" "$workflow" || {
    echo "Workflow is missing a versioned action reference: $action" >&2
    exit 1
  }
}

# One workflow handles validation, dependency preparation, building and publishing.
require_line 'name: Build Void packages'
require_line 'default: none'
require_line '          - dwl'
require_line 'name: Prepare musl dependency cache'
require_line 'XBPS_TARGET_ARCH: x86_64-musl'
require_line 'maint/check-updates.sh --download-cache'
require_line 'name: Build ${{ matrix.package }} (musl)'
require_line 'needs: [validate, prepare]'
require_line 'max-parallel: 1'
require_line 'XBPS_CCACHE: "1"'
require_line 'void-packages/hostdir/repocache-*'
require_line 'void-packages/hostdir/binpkgs'
require_line 'void-packages/hostdir/ccache'
require_line 'name: ${{ matrix.package }}-musl'
require_line 'path: dist/*.xbps'
require_line 'run: bash maint/build-package.sh "$PACKAGE" "$GITHUB_WORKSPACE/void-packages"'
require_line 'Target: x86_64-musl'
require_line 'PACKAGE_SELECTION: ${{ inputs.package }}'
require_line 'run: bash maint/collect-release-artifacts.sh'
require_line 'needs: [validate, prepare, build]'

if grep -Eq 'workflow_call:|uses: ./.github/workflows/build-musl.yml|inputs.libc|matrix.libc|LIBC_SELECTION' "$workflow"; then
  echo "A reusable workflow or configurable libc path remains." >&2
  exit 1
fi

# Validation only needs this repository; it must not clone Void or install xbps.
validate_block="$(sed -n '/^  validate:/,/^  prepare:/p' "$workflow")"
if grep -Eq 'void-linux/void-packages|xbps-static|xbps-install|AppArmor' <<< "$validate_block"; then
  echo "Validation job contains build setup that it does not use." >&2
  exit 1
fi

build_block="$(sed -n '/^  build:/,/^  publish:/p' "$workflow")"
artifact_block="$(sed -n '/- name: Upload compiled XBPS packages/,/retention-days:/p' <<< "$build_block")"
grep -Fq 'if: ${{ always() }}' <<< "$artifact_block" || {
  echo "Package artifacts must still upload after a failed build." >&2
  exit 1
}
grep -Fq 'if-no-files-found: ignore' <<< "$artifact_block" || {
  echo "Artifact upload must tolerate packages that produced no files." >&2
  exit 1
}
if grep -Fq 'hostdir/binpkgs/**/*.xbps' <<< "$artifact_block"; then
  echo "Stale cached XBPS packages must not be published." >&2
  exit 1
fi

require_action 'actions/checkout'
require_action 'actions/cache'
require_action 'actions/upload-artifact'
require_action 'actions/download-artifact'
require_action 'softprops/action-gh-release'

# Only binary dependency caches are refreshed.
if grep -Eq 'update-check|--source-only|Check upstream package versions' "$workflow"; then
  echo "Workflow must not run upstream version checks for repository packages." >&2
  exit 1
fi

# Publication preserves artifacts from successful matrix jobs after partial failures.
require_line 'name: Publish available XBPS packages'
require_line 'needs.build.result'
require_line 'continue-on-error: true'
require_line "if: steps.collect.outputs.has_packages == 'true'"
require_line 'body: |'
require_line 'steps.collect.outputs.missing_packages'
require_line 'contents: write'

echo "single musl workflow, serialized package cache, dependency checks and partial publication passed"
