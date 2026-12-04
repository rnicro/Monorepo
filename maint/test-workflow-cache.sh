#!/usr/bin/env bash
set -euo pipefail

workflow="${1:-.github/workflows/build.yml}"
musl_workflow="${2:-.github/workflows/build-musl.yml}"
for file in "$workflow" "$musl_workflow"; do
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

require_musl_line() {
  grep -Fq -- "$1" "$musl_workflow" || {
    echo "Musl workflow is missing required setting: $1" >&2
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

# Dispatch selects a package; the build target is always musl.
require_main_line 'default: none'
require_main_line '          - dwl'
require_main_line 'name: Prepare musl dependency cache'
require_main_line 'XBPS_TARGET_ARCH: x86_64-musl'
require_main_line 'maint/check-updates.sh --download-cache'
require_main_line 'build_musl:'
require_main_line 'Target: x86_64-musl'
require_main_line 'PACKAGE_SELECTION: ${{ inputs.package }}'
require_main_line 'run: bash maint/collect-release-artifacts.sh'
require_main_line 'needs: [validate, prepare, build_musl]'

# Keep exactly one build lane and no configurable libc selector.
build_lanes="$(grep -E '^  build_[a-z]+:' "$workflow" || true)"
[[ "$build_lanes" == '  build_musl:' ]] || {
  echo "The workflow must contain only the musl build lane." >&2
  exit 1
}
if grep -Eq 'inputs\.libc|matrix\.libc|LIBC_SELECTION' "$workflow" "$musl_workflow"; then
  echo "A selectable libc path remains in the workflow." >&2
  exit 1
fi

# Validation only needs this repository; it must not clone Void or install xbps.
validate_block="$(sed -n '/^  validate:/,/^  prepare:/p' "$workflow")"
if grep -Eq 'void-linux/void-packages|xbps-static|xbps-install|AppArmor' <<< "$validate_block"; then
  echo "Validation job contains build setup that it does not use." >&2
  exit 1
fi

# The reusable workflow builds one x86_64-musl package at a time.
require_musl_line 'workflow_call:'
require_musl_line '      package:'
require_musl_line 'max-parallel: 1'
require_musl_line 'XBPS_TARGET_ARCH: x86_64-musl'
require_musl_line 'XBPS_CCACHE: "1"'
require_musl_line 'void-packages/hostdir/repocache-*'
require_musl_line 'void-packages/hostdir/binpkgs'
require_musl_line 'void-packages/hostdir/ccache'
require_musl_line 'name: ${{ matrix.package }}-musl'
require_musl_line 'path: dist/*.xbps'
require_musl_line 'run: bash maint/build-package.sh "$PACKAGE" "$GITHUB_WORKSPACE/void-packages"'

artifact_block="$(sed -n '/- name: Upload compiled XBPS packages/,/retention-days:/p' "$musl_workflow")"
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
require_action "$musl_workflow" 'actions/checkout'
require_action "$musl_workflow" 'actions/cache'
require_action "$musl_workflow" 'actions/upload-artifact'

# Only binary dependency caches are refreshed.
if grep -Eq 'update-check|--source-only|Check upstream package versions' "$workflow" "$musl_workflow"; then
  echo "Workflow must not run upstream version checks for repository packages." >&2
  exit 1
fi

# Publication handles partial package failures within the musl lane.
require_main_line 'name: Publish available XBPS packages'
publish_block="$(sed -n '/^  publish:/,$p' "$workflow")"
grep -Eq '^[[:space:]]*uses: actions/checkout@v[0-9]+' <<< "$publish_block" || {
  echo "Publish job must check out the collector script." >&2
  exit 1
}
require_main_line 'needs.build_musl.result'
require_main_line 'continue-on-error: true'
require_main_line "if: steps.collect.outputs.has_packages == 'true'"
require_action "$workflow" 'softprops/action-gh-release'
require_main_line 'body: |'
require_main_line 'steps.collect.outputs.missing_packages'
require_main_line 'contents: write'

echo "musl-only build, serialized package cache, dependency checks and partial publication passed"
