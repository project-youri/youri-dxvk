#!/bin/sh
# Build vkd3d-proton (Direct3D 12 over Vulkan) for Winedroid with llvm-mingw.
#   VKD3D=<vkd3d-proton checkout with submodules>  MINGW=<llvm-mingw bin>  OUT=<dir>
set -e
: "${VKD3D:?}" "${MINGW:?}" "${OUT:?}"
HERE=$(cd "$(dirname "$0")" && pwd)
export PATH="$MINGW:$PATH"

for p in "$HERE"/patches/*.patch; do
  if git -C "$VKD3D" apply --reverse --check "$p" 2>/dev/null; then
    continue  # already applied
  fi
  git -C "$VKD3D" apply "$p" || { echo "patch failed: $p" >&2; exit 1; }
done

# upstream tunes the ARM64X build for one core; keep it generic
sed -i 's/-mtune=cortex-x3/-mtune=generic/g' "$VKD3D/build-arm64x.txt"

for t in arm64x:build-arm64x.txt x64:build-win64.txt x32:build-win32.txt; do
  n=${t%%:*}; f=${t##*:}
  ( cd "$VKD3D" && meson setup "$OUT/build-$n" \
      --cross-file "$f" \
      --buildtype release --strip \
      --prefix "$OUT/$n" --bindir "" --libdir "" )
  ninja -C "$OUT/build-$n" install
  find "$OUT/$n" -type f ! -name '*.dll' -delete
done
