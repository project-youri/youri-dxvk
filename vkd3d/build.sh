#!/bin/sh
# Build vkd3d-proton (Direct3D 12 over Vulkan) for Winedroid with llvm-mingw.
#   VKD3D=<vkd3d-proton checkout with submodules>  MINGW=<llvm-mingw bin>  OUT=<dir>
set -e
: "${VKD3D:?}" "${MINGW:?}" "${OUT:?}"
HERE=$(cd "$(dirname "$0")" && pwd)
export PATH="$MINGW:$PATH"

sh "$HERE/../droiddeck.sh" "$VKD3D" tools/vkd3d-proton/patches '0*.patch' "$HERE/droiddeck.skip" "${REPORT:-$OUT.droiddeck.txt}"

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
