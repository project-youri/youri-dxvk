#!/bin/sh
# Build DXVK (d3d8/9/10/11 + dxgi) for Winedroid with llvm-mingw.
# Upstream builds ARM64EC by itself now: no source rewriting and no
# hand-made import libraries are needed. Keep changes in patches/.
set -e
: "${DXVK:?}" "${MINGW:?}" "${OUT:?}"
HERE=$(cd "$(dirname "$0")" && pwd)
export PATH="$MINGW:$PATH"

for p in "$HERE"/patches/*.patch; do
  if git -C "$DXVK" apply --reverse --check "$p" 2>/dev/null; then
    continue  # already applied
  fi
  git -C "$DXVK" apply "$p" || { echo "patch failed: $p" >&2; exit 1; }
done

sh "$HERE/droiddeck.sh" "$DXVK" tools/dxvk/patches '0*.patch' "$HERE/droiddeck.skip" "${REPORT:-$OUT.droiddeck.txt}"
for p in "$HERE"/ported/*.patch; do
  if git -C "$DXVK" apply --whitespace=nowarn "$p"; then echo "ported: ${p##*/}"; else echo "ported, did not fit: ${p##*/}"; fi >> "${REPORT:-$OUT.droiddeck.txt}"
done

for t in arm64x:build-android-arm64x.txt x64:build-win64.txt x32:build-win32.txt; do
  n=${t%%:*}; f=${t##*:}
  ( cd "$DXVK" && meson setup "$OUT/build-$n" \
      --cross-file "$f" \
      --buildtype release --strip \
      -Dbuild_id=false \
      --prefix "$OUT/$n" --bindir "" --libdir "" )
  ninja -C "$OUT/build-$n" install
done
