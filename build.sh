#!/bin/sh
# Build DXVK (d3d8/9/10/11 + dxgi) for Winedroid with llvm-mingw.
#   DXVK=<upstream checkout, submodules initialised>  MINGW=<llvm-mingw bin>  OUT=<dir>
# Output: $OUT/{arm64x,x64,x32}/*.dll  ->  arm64ec/aarch64 system32, x64 system32, x86 syswow64
set -e
: "${DXVK:?}" "${MINGW:?}" "${OUT:?}"
HERE=$(cd "$(dirname "$0")" && pwd)
for p in "$HERE"/patches/*.patch; do ( cd "$DXVK" && git apply --check "$p" && git apply "$p" ) || { echo "patch failed: $p" >&2; exit 1; }; done
export PATH="$MINGW:$PATH"
for t in arm64x:build-android-arm64x.txt x64:build-win64.txt x32:build-win32.txt; do
  n=${t%%:*}; f=${t##*:}
  ( cd "$DXVK" && meson setup "$OUT/build-$n" --cross-file "$f" --buildtype release --strip -Denable_d3d8=true -Denable_d3d9=true -Denable_d3d10=true -Denable_d3d11=true -Denable_dxgi=true -Dbuild_id=false --prefix "$OUT/$n" --bindir "" --libdir "" )
  ninja -C "$OUT/build-$n" install
done
