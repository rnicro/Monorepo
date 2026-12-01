#!/usr/bin/env bash
set -euo pipefail

package_selection="${PACKAGE_SELECTION:?PACKAGE_SELECTION is required}"
libc_selection="${LIBC_SELECTION:?LIBC_SELECTION is required}"
download_dir="${DOWNLOAD_DIR:-release-downloads}"
asset_dir="${ASSET_DIR:-release-assets}"
github_output="${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"

if [[ "$package_selection" == all ]]; then
  expected_packages=(aria2 brightnessctl dwl foot labwc librewolf linux7.3 tofi velotype wlsunset)
else
  expected_packages=("$package_selection")
fi

case "$libc_selection" in
  glibc) selected_libcs=(glibc) ;;
  musl) selected_libcs=(musl) ;;
  both) selected_libcs=(glibc musl) ;;
  *) echo "Unsupported libc selection: $libc_selection" >&2; exit 2 ;;
esac

for package in "${expected_packages[@]}"; do
  case "$package" in
    aria2|brightnessctl|dwl|foot|labwc|librewolf|linux7.3|tofi|velotype|wlsunset) ;;
    *) echo "Unsupported package selection: $package" >&2; exit 2 ;;
  esac
done

mkdir -p -- "$download_dir"
rm -rf -- "$asset_dir"
mkdir -p -- "$asset_dir"

# Discover files recursively: download-artifact's directory layout is not the
# source of truth. A valid XBPS filename identifies both its package and ABI.
downloaded_files=()
while IFS= read -r -d '' file; do
  downloaded_files+=("$file")
done < <(find "$download_dir" -type f -name '*.xbps' -print0)

built_packages=()
missing_packages=()
for package in "${expected_packages[@]}"; do
  for libc in "${selected_libcs[@]}"; do
    case "$libc" in
      glibc) target_arch=x86_64 ;;
      musl) target_arch=x86_64-musl ;;
    esac
    label="$package ($libc)"
    matches=()

    for file in "${downloaded_files[@]}"; do
      name="${file##*/}"
      case "$name" in
        "$package"-*."$target_arch".xbps) matches+=("$file") ;;
      esac
    done

    if ((${#matches[@]} == 0)); then
      missing_packages+=("$label")
      continue
    fi

    built_packages+=("$label")
    for file in "${matches[@]}"; do
      name="${file##*/}"
      destination="$asset_dir/$name"
      if [[ -e "$destination" ]]; then
        if ! cmp -s -- "$file" "$destination"; then
          echo "Conflicting compiled packages have the same filename: $name" >&2
          exit 1
        fi
        continue
      fi
      cp -- "$file" "$destination"
    done
  done
done

shopt -s nullglob
assets=("$asset_dir"/*.xbps)
shopt -u nullglob
count="${#assets[@]}"
printf 'built_packages=%s\n' "${built_packages[*]}" >> "$github_output"
printf 'missing_packages=%s\n' "${missing_packages[*]}" >> "$github_output"

if (( count == 0 )); then
  echo "has_packages=false" >> "$github_output"
  echo "::warning::No selected package produced an XBPS artifact; no release will be created."
  exit 0
fi

echo "has_packages=true" >> "$github_output"
echo "Publishing $count unique XBPS package(s):"
printf '%s\n' "${assets[@]##*/}" | sort
echo "Package jobs with artifacts: ${built_packages[*]}"
if ((${#missing_packages[@]} > 0)); then
  echo "::warning::No matching XBPS artifacts were found for: ${missing_packages[*]}"
fi
