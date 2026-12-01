#!/usr/bin/env bash
set -euo pipefail

repo_root="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

downloads="$tmp/downloads"
assets="$tmp/assets"
output="$tmp/github-output"
mkdir -p "$downloads/a-different-download-folder"
printf 'mock aria2 glibc package\n' > "$downloads/a-different-download-folder/aria2-1.37.0_1.x86_64.xbps"
printf 'wrong ABI must not be selected\n' > "$downloads/a-different-download-folder/aria2-1.37.0_1.x86_64-musl.xbps"
: > "$output"

# Reproduce the case where package files exist but the artifact directory label
# does not match the name assumed by the old release collector.
PACKAGE_SELECTION=aria2 \
LIBC_SELECTION=glibc \
DOWNLOAD_DIR="$downloads" \
ASSET_DIR="$assets" \
GITHUB_OUTPUT="$output" \
  bash "$repo_root/maint/collect-release-artifacts.sh"

grep -Fxq 'built_packages=aria2 (glibc)' "$output"
grep -Fxq 'missing_packages=' "$output"
grep -Fxq 'has_packages=true' "$output"
[[ -s "$assets/aria2-1.37.0_1.x86_64.xbps" ]]
[[ ! -e "$assets/aria2-1.37.0_1.x86_64-musl.xbps" ]]

# Foot emits the main binary and a terminfo subpackage for both ABIs.
mkdir -p "$downloads/second-artifact-name"
printf 'mock foot executable\n' > "$downloads/second-artifact-name/foot-1.28.0_1.x86_64.xbps"
printf 'mock foot terminfo\n' > "$downloads/second-artifact-name/foot-terminfo-1.28.0_1.x86_64.xbps"
printf 'mock foot musl executable\n' > "$downloads/second-artifact-name/foot-1.28.0_1.x86_64-musl.xbps"
printf 'mock foot musl terminfo\n' > "$downloads/second-artifact-name/foot-terminfo-1.28.0_1.x86_64-musl.xbps"
: > "$output"

PACKAGE_SELECTION=foot \
LIBC_SELECTION=both \
DOWNLOAD_DIR="$downloads" \
ASSET_DIR="$assets" \
GITHUB_OUTPUT="$output" \
  bash "$repo_root/maint/collect-release-artifacts.sh"

grep -Fxq 'built_packages=foot (glibc) foot (musl)' "$output"
grep -Fxq 'missing_packages=' "$output"
for file in \
  foot-1.28.0_1.x86_64.xbps \
  foot-terminfo-1.28.0_1.x86_64.xbps \
  foot-1.28.0_1.x86_64-musl.xbps \
  foot-terminfo-1.28.0_1.x86_64-musl.xbps; do
  [[ -s "$assets/$file" ]]
done

# dwl emits one package for each selected ABI.
mkdir -p "$downloads/dwl-artifact"
printf 'mock dwl glibc package\n' > "$downloads/dwl-artifact/dwl-20261201.102936_1.x86_64.xbps"
printf 'mock dwl musl package\n' > "$downloads/dwl-artifact/dwl-20261201.102936_1.x86_64-musl.xbps"
: > "$output"

PACKAGE_SELECTION=dwl \
LIBC_SELECTION=both \
DOWNLOAD_DIR="$downloads" \
ASSET_DIR="$assets" \
GITHUB_OUTPUT="$output" \
  bash "$repo_root/maint/collect-release-artifacts.sh"

grep -Fxq 'built_packages=dwl (glibc) dwl (musl)' "$output"
grep -Fxq 'missing_packages=' "$output"
[[ -s "$assets/dwl-20261201.102936_1.x86_64.xbps" ]]
[[ -s "$assets/dwl-20261201.102936_1.x86_64-musl.xbps" ]]

echo "release artifact classification and subpackage collection tests passed"
