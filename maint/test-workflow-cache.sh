#!/usr/bin/env bash
set -euo pipefail

workflow="${1:-.github/workflows/build.yml}"
abi_workflow="${2:-.github/workflows/build-abi.yml}"
for file in "$workflow" "$abi_workflow"; do
  [ -s "$file" ] || {
    echo "Missing GitHub Actions workflow: $file" >&2
    exit 1
  }
done

require_main_line() {
  grep -Fq -- "$1" "$workflow" || {
    echo "Main workflow is missing required setting: $1" >&2
    exit 1
  }
}

require_abi_line() {
  grep -Fq -- "$1" "$abi_workflow" || {
    echo "ABI workflow is missing required setting: $1" >&2
    exit 1
  }
}

require_action() {
  local file="$1" action="$2"
  grep -Eq "^[[:space:]]*uses: ${action}@v[0-9]+([.]|$)" "$file" || {
    echo "$file is missing a versioned action reference: $action" >&2
    exit 1
  }
}

# Dispatch still exposes all packages and both ABI choices.
require_main_line 'default: glibc'
require_main_line '          - glibc'
require_main_line '          - musl'
require_main_line '          - both'
require_main_line '          - dwl'
require_main_line '          - foot'
require_main_line 'name: Prepare ${{ matrix.libc }} dependency cache'
require_main_line 'maint/check-updates.sh --download-cache'

# Validation only needs this repository; it must not clone Void or install xbps.
validate_block="$(sed -n '/^  validate:/,/^  prepare:/p' "$workflow")"
if grep -Eq 'void-linux/void-packages|xbps-static|xbps-install|AppArmor' <<< "$validate_block"; then
  echo "Validation job contains build setup that it does not use." >&2
  exit 1
fi

# Independent reusable jobs allow glibc and musl to run concurrently.
require_main_line 'build_glibc:'
require_main_line 'build_musl:'
require_main_line 'uses: ./.github/workflows/build-abi.yml'
require_main_line 'libc: glibc'
require_main_line 'libc: musl'
require_main_line 'needs: [validate, prepare, build_glibc, build_musl]'

# Within each ABI, package jobs remain serial so immutable GitHub cache snapshots
# are saved before the next package restores the shared ABI-specific prefix.
require_abi_line 'workflow_call:'
require_abi_line '["aria2","brightnessctl","dwl","foot"'
require_abi_line '      package:'
require_abi_line '      libc:'
require_abi_line 'max-parallel: 1'
require_abi_line 'XBPS_CCACHE: "1"'
require_abi_line "XBPS_TARGET_ARCH: \${{ inputs.libc == 'glibc' && 'x86_64' || 'x86_64-musl' }}"
require_abi_line 'void-packages/hostdir/repocache-*'
require_abi_line 'void-packages/hostdir/binpkgs'
require_abi_line 'void-packages/hostdir/ccache'
require_abi_line 'key: xbps-shared-${{ runner.os }}-${{ env.XBPS_TARGET_ARCH }}-${{ steps.void-revision.outputs.commit }}-${{ github.run_id }}-${{ matrix.package }}'
require_abi_line 'xbps-shared-${{ runner.os }}-${{ env.XBPS_TARGET_ARCH }}-${{ steps.void-revision.outputs.commit }}-'
require_abi_line 'name: ${{ matrix.package }}-${{ inputs.libc }}'
require_abi_line 'path: dist/*.xbps'
require_abi_line 'run: bash maint/build-package.sh "$PACKAGE" "$GITHUB_WORKSPACE/void-packages"'

artifact_block="$(sed -n '/- name: Upload compiled XBPS packages/,/retention-days:/p' "$abi_workflow")"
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

require_action "$workflow" 'actions/checkout'
require_action "$workflow" 'actions/download-artifact'
require_action "$abi_workflow" 'actions/checkout'
require_action "$abi_workflow" 'actions/cache'
require_action "$abi_workflow" 'actions/upload-artifact'

# Only binary dependency caches are refreshed; no repository package update-check runs.
if grep -Eq 'update-check|--source-only|Check upstream package versions' "$workflow" "$abi_workflow"; then
  echo "Workflow must not run upstream version checks for repository packages." >&2
  exit 1
fi

# Publication handles either ABI selection and still publishes successful work
# when the other selected ABI lane has a package failure.
require_main_line 'name: Publish available XBPS packages'
publish_block="$(sed -n '/^  publish:/,$p' "$workflow")"
grep -Eq '^[[:space:]]*uses: actions/checkout@v[0-9]+' <<< "$publish_block" || {
  echo "Publish job must check out the collector script." >&2
  exit 1
}
require_main_line 'needs.build_glibc.result'
require_main_line 'needs.build_musl.result'
require_main_line 'continue-on-error: true'
require_main_line 'PACKAGE_SELECTION: ${{ inputs.package }}'
require_main_line 'LIBC_SELECTION: ${{ inputs.libc }}'
require_main_line 'run: bash maint/collect-release-artifacts.sh'
require_main_line 'bash maint/test-collect-release-artifacts.sh'
require_main_line "if: steps.collect.outputs.has_packages == 'true'"
require_action "$workflow" 'softprops/action-gh-release'
require_main_line 'body: |'
require_main_line 'steps.collect.outputs.missing_packages'
require_main_line 'contents: write'

echo "two ABI build lanes, serialized package caches, dependency-only checks and partial publication passed"
