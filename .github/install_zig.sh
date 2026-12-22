#!/usr/bin/env bash
# CI: the pinned Zig (.zigversion) for the steps that follow, and FreeType's sources where the
# build looks for them first.
#
# ziglang.org drops an old master build after some weeks, so the engine keeps the pinned one in a
# release (zigame's zig-<version>), and that copy is asked first. An archive is used only when its
# SHA-256 is the one in .github/zig_sums.txt: a new .zigversion needs its two sums there.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
version="$(tr -d '[:space:]' < "$root/.zigversion")"
case "$(uname -s)" in
  MINGW* | MSYS* | CYGWIN*) os=windows ext=zip ;;
  *) os=linux ext=tar.xz ;;
esac
asset="zig-x86_64-${os}-${version}.${ext}"

# The first of the addresses whose file has this SHA-256, saved as <out>.
fetch() { # <sha256> <out> <url>...
  local sum="$1" out="$2" url
  shift 2
  for url in "$@"; do
    curl -fsSL --retry 3 --connect-timeout 15 -o "$out" "$url" || continue
    if [[ "$(sha256sum < "$out" | cut -d' ' -f1)" == "$sum" ]]; then
      echo "took $url"
      return 0
    fi
    echo "$url is not the file this SHA-256 names: $sum" >&2
  done
  return 1
}

sum="$(awk -v asset="$asset" '$2 == asset { print $1 }' "$root/.github/zig_sums.txt")"
[[ -n "$sum" ]] || { echo ".github/zig_sums.txt has no SHA-256 for $asset" >&2; exit 1; }
mkdir -p "$HOME/zig"
cd "$HOME/zig"
fetch "$sum" "$asset" \
  "https://github.com/Lightning-Studio-Soft/zigame/releases/download/zig-${version%%+*}/$asset" \
  "https://ziglang.org/builds/$asset"
# Git Bash's own tar cannot read a zip; Windows' can.
case "$ext" in
  zip) /c/Windows/System32/tar.exe -xf "$asset" ;;
  tar.xz) tar -xf "$asset" ;;
esac
rm -f "$asset"
dir="$HOME/zig/${asset%."$ext"}"
"$dir/zig" version
if [[ -n "${GITHUB_PATH:-}" ]]; then
  if [[ "$os" == windows ]]; then dir="$(cygpath -w "$dir")"; fi
  echo "$dir" >> "$GITHUB_PATH"
fi

# FreeType, through dvui: its own site often refuses Zig's fetch, above all on Windows, so its
# archive is put where the build would fetch it to. Without it the build tries the site itself.
freetype="releases/freetype/freetype-2.14.3.tar.xz"
slot="$root/zig-pkg/N-V-__8AAJo-LAHFNfa0p0oMQqmwlBEAZMOeo03azXgrKLTT"
if [[ ! -d "$slot" ]]; then
  tmp="$(mktemp -d)"
  if fetch 36bc4f1cc413335368ee656c42afca65c5a3987e8768cc28cf11ba775e785a5f "$tmp/freetype.tar.xz" \
    "https://download-mirror.savannah.gnu.org/$freetype" "https://download.savannah.gnu.org/$freetype"; then
    mkdir -p "$tmp/package" "$root/zig-pkg"
    tar -xJf "$tmp/freetype.tar.xz" -C "$tmp/package" --strip-components=1
    mv "$tmp/package" "$slot"
  fi
  rm -rf "$tmp"
fi
