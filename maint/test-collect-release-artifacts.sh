#!/usr/bin/env bash
set -euo pipefail

repo_root="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

downloads="$tmp/downloads"
assets="$tmp/assets"
output="$tmp/github-output"
mkdir -p "$downloads/first-artifact" "$downloads/second-artifact" "$downloads/dwl-artifact"
: > "$output"

# Collect a package from an artifact directory whose name is not significant.
printf 'mock aria2 musl package\n' > "$downloads/first-artifact/aria2-1.37.0_1.x86_64-musl.xbps"
PACKAGE_SELECTION=aria2 \
DOWNLOAD_DIR="$downloads" \
ASSET_DIR="$assets" \
GITHUB_OUTPUT="$output" \
  bash "$repo_root/maint/collect-release-artifacts.sh"

grep -Fxq 'built_packages=aria2 (musl)' "$output"
grep -Fxq 'missing_packages=' "$output"
grep -Fxq 'has_packages=true' "$output"
[[ -s "$assets/aria2-1.37.0_1.x86_64-musl.xbps" ]]

# Foot emits the main executable and a terminfo subpackage.
printf 'mock foot executable\n' > "$downloads/second-artifact/foot-1.28.0_1.x86_64-musl.xbps"
printf 'mock foot terminfo\n' > "$downloads/second-artifact/foot-terminfo-1.28.0_1.x86_64-musl.xbps"
: > "$output"
PACKAGE_SELECTION=foot \
DOWNLOAD_DIR="$downloads" \
ASSET_DIR="$assets" \
GITHUB_OUTPUT="$output" \
  bash "$repo_root/maint/collect-release-artifacts.sh"

grep -Fxq 'built_packages=foot (musl)' "$output"
grep -Fxq 'missing_packages=' "$output"
[[ -s "$assets/foot-1.28.0_1.x86_64-musl.xbps" ]]
[[ -s "$assets/foot-terminfo-1.28.0_1.x86_64-musl.xbps" ]]

# dwl emits one musl package.
printf 'mock dwl compositor\n' > "$downloads/dwl-artifact/dwl-0.9_1.x86_64-musl.xbps"
: > "$output"
PACKAGE_SELECTION=dwl \
DOWNLOAD_DIR="$downloads" \
ASSET_DIR="$assets" \
GITHUB_OUTPUT="$output" \
  bash "$repo_root/maint/collect-release-artifacts.sh"

grep -Fxq 'built_packages=dwl (musl)' "$output"
grep -Fxq 'missing_packages=' "$output"
[[ -s "$assets/dwl-0.9_1.x86_64-musl.xbps" ]]

echo "musl release artifact classification and subpackage collection tests passed"
