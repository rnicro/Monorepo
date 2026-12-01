#!/usr/bin/env bash
set -euo pipefail

repo_root="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
void_packages="$tmp/void-packages"
fake_bin="$tmp/bin"
mkdir -p "$void_packages/srcpkgs" "$void_packages/hostdir" "$fake_bin"

cat > "$void_packages/xbps-src" <<'XBPS_SRC'
#!/usr/bin/env bash
set -euo pipefail
case "$3" in
  binary-bootstrap)
    mkdir -p "$FAKE_VOID/masterdir/etc/xbps.d" "$FAKE_VOID/masterdir/var/db/xbps" "$FAKE_VOID/hostdir"
    ;;
  show-var)
    case "$4" in
      XBPS_MASTERDIR) printf '%s\n' "$FAKE_VOID/masterdir" ;;
      XBPS_HOSTDIR) printf '%s\n' "$FAKE_VOID/hostdir" ;;
      XBPS_MACHINE) printf '%s\n' "$FAKE_TARGET" ;;
      *) exit 64 ;;
    esac
    ;;
  update-check)
    printf 'NO VERSION found for %s (test stub)\n' "$4"
    ;;
  *)
    echo "unexpected xbps-src call: $*" >&2
    exit 64
    ;;
esac
XBPS_SRC
chmod +x "$void_packages/xbps-src"

cat > "$fake_bin/xbps-install" <<'XBPS_INSTALL'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$XBPS_INSTALL_LOG"
XBPS_INSTALL
chmod +x "$fake_bin/xbps-install"

export PATH="$fake_bin:$PATH"
export FAKE_VOID="$void_packages"
export FAKE_TARGET="x86_64-musl"
export XBPS_TARGET_ARCH=x86_64-musl
export XBPS_INSTALL_LOG="$tmp/xbps-install.log"

for target in x86_64 x86_64-musl; do
  export FAKE_TARGET="$target"
  export XBPS_TARGET_ARCH="$target"

  : > "$XBPS_INSTALL_LOG"
  bash "$repo_root/maint/check-updates.sh" --cache-only "$void_packages"
  grep -Fq -- '-Sy' "$XBPS_INSTALL_LOG"
  grep -Fq -- '-un' "$XBPS_INSTALL_LOG"
  if grep -Fq -- '-uDy' "$XBPS_INSTALL_LOG"; then
    echo "$target cache check unexpectedly downloaded package upgrades" >&2
    exit 1
  fi

  : > "$XBPS_INSTALL_LOG"
  bash "$repo_root/maint/check-updates.sh" --cache-only --download-cache "$void_packages"
  grep -Fq -- '-uDy' "$XBPS_INSTALL_LOG"

  : > "$XBPS_INSTALL_LOG"
  bash "$repo_root/maint/check-updates.sh" --source-only "$void_packages" > "$tmp/source-report-$target.log"
  [[ ! -s "$XBPS_INSTALL_LOG" ]]
  [[ "$(grep -c '^--- ' "$tmp/source-report-$target.log")" -eq 9 ]]
  for package in aria2 brightnessctl foot labwc librewolf linux7.3 tofi velotype wlsunset; do
    [[ -s "$void_packages/srcpkgs/$package/template" ]]
  done
done

echo "source update checks and download-only binary-cache checks passed"
