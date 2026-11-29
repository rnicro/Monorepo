#!/usr/bin/env bash
set -euo pipefail

packages="aria2 brightnessctl labwc librewolf linux7.3 noctalia tofi velotype wlsunset"

for package in $packages; do
  template="srcpkgs/$package/template"
  guide="srcpkgs/$package/README.$package.md"
  [ -s "$template" ] && [ -s "$guide" ] || {
    echo "$package: template or package guide is missing" >&2
    exit 1
  }

  version="$(sed -n 's/^version=//p' "$template" | head -n 1)"
  revision="$(sed -n 's/^revision=//p' "$template" | head -n 1)"
  [[ "$version" =~ ^[0-9]+(\.[0-9]+)+$ ]] || {
    echo "$package: invalid upstream version: $version" >&2
    exit 1
  }
  [[ "$revision" =~ ^[1-9][0-9]*$ ]] || {
    echo "$package: invalid package revision: $revision" >&2
    exit 1
  }

  grep -Eq "Upstream version.*$version" "$guide" || {
    echo "$package: README upstream version does not match template ($version)" >&2
    exit 1
  }
  grep -Eq "Package revision.*$revision" "$guide" || {
    echo "$package: README package revision does not match template ($revision)" >&2
    exit 1
  }

  checksum_count="$(sed -n '/^checksum=/,$p' "$template" | grep -Eo '[0-9a-f]{64}' | wc -l | tr -d ' ')"
  [[ "$checksum_count" -ge 1 ]] || {
    echo "$package: template has no 64-character SHA-256 checksum" >&2
    exit 1
  }

  printf '%-14s version=%-12s revision=%s\n' "$package" "$version" "$revision"
done

librewolf_source_revision="$(sed -n 's/^_rev=//p' srcpkgs/librewolf/template)"
grep -Eq "Source revision.*$librewolf_source_revision" srcpkgs/librewolf/README.librewolf.md || {
  echo "librewolf: README source revision does not match _rev=$librewolf_source_revision" >&2
  exit 1
}

echo "all package guides match template versions, revisions and checksums"
