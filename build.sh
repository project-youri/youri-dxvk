#!/bin/sh
# Build DXVK (d3d8/9/10/11 + dxgi) for Winedroid with llvm-mingw.
#   DXVK=<upstream checkout, submodules initialised>  MINGW=<llvm-mingw bin>  OUT=<dir>
# Output: $OUT/{arm64x,x64,x32}/*.dll  ->  arm64ec/aarch64 system32, x64 system32, x86 syswow64
set -e
: "${DXVK:?}" "${MINGW:?}" "${OUT:?}"
HERE=$(cd "$(dirname "$0")" && pwd)

# Apply patches (only adds the cross-file now; no fragile diffs)
for p in "$HERE"/patches/*.patch; do
  ( cd "$DXVK" && git apply --check "$p" && git apply "$p" ) || { echo "patch failed: $p" >&2; exit 1; }
done

# --- Patch util_bit.h safely with Python (no diff/line-number fragility) ---
python3 - "$DXVK/src/util/util_bit.h" <<'PY'
import sys, re, pathlib

p = pathlib.Path(sys.argv[1])
s = p.read_text(encoding="utf-8")

# 1) Guard x86intrin.h include on ARM64/ARM64EC
s = s.replace(
    "#include <x86intrin.h>",
    "#if defined(__aarch64__) || defined(_M_ARM64) || defined(_M_ARM64EC)\n"
    "#include <intrin.h>\n"
    "#else\n"
    "#include <x86intrin.h>\n"
    "#endif"
)

# 2) Disable BMI tzcnt path on ARM
s = s.replace(
    "#elif defined(__BMI__)",
    "#elif defined(__BMI__) && !defined(__aarch64__) && !defined(_M_ARM64) && !defined(_M_ARM64EC)"
)

# 3) Avoid x86 inline asm (bsf) in tzcnt: use __builtin_ctz on ARM
#    Replace the block that starts with "uint32_t res;" and ends with "return res;"
s = re.sub(
    r"(#elif defined\(__GNUC__\) \|\| defined\(__clang__\)\s*\n)(\s*)uint32_t res;.*?return res;",
    lambda m: (
        m.group(1)
        + m.group(2) + "#if defined(__aarch64__) || defined(_M_ARM64) || defined(_M_ARM64EC)\n"
        + m.group(2) + "return n != 0 ? __builtin_ctz(n) : 32;\n"
        + m.group(2) + "#else\n"
        + m.group(2) + "uint32_t res;\n"
        + m.group(2) + "uint32_t tmp;\n"
        + m.group(2) + "asm (\n"
        + m.group(2) + "  \"mov  $32, %1;\"\n"
        + m.group(2) + "  \"bsf   %2, %0;\"\n"
        + m.group(2) + "  \"cmovz %1, %0;\"\n"
        + m.group(2) + "  : \"=&r\" (res), \"=&r\" (tmp)\n"
        + m.group(2) + "  : \"r\" (n));\n"
        + m.group(2) + "return res;\n"
        + m.group(2) + "#endif"
    ),
    s, flags=re.S
)

# 4) Disable SSE bcmpeq on ARM (fallback to std::memcmp already present)
s = s.replace(
    "#if defined(__GNUC__) || defined(__clang__) || defined(_MSC_VER)\n    auto ai = reinterpret_cast<const __m128i*>(a);",
    "#if (defined(__GNUC__) || defined(__clang__) || defined(_MSC_VER)) && !defined(__aarch64__) && !defined(_M_ARM64) && !defined(_M_ARM64EC)\n    auto ai = reinterpret_cast<const __m128i*>(a);"
)

p.write_text(s, encoding="utf-8")
print("util_bit.h patched for ARM64X")
PY

export PATH="$MINGW:$PATH"
for t in arm64x:build-android-arm64x.txt x64:build-win64.txt x32:build-win32.txt; do
  n=${t%%:*}; f=${t##*:}
  ( cd "$DXVK" && meson setup "$OUT/build-$n" --cross-file "$f" --buildtype release --strip -Denable_d3d9=true -Denable_d3d10=true -Denable_d3d11=true -Denable_dxgi=true -Dbuild_id=false --prefix "$OUT/$n" --bindir "" --libdir "" )
  ninja -C "$OUT/build-$n" install
done
