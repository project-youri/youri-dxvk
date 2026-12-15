#!/bin/sh
# Build DXVK (d3d8/9/10/11 + dxgi) for Winedroid with llvm-mingw.
#   DXVK=<upstream checkout, submodules initialised>  MINGW=<llvm-mingw bin>  OUT=<dir>
# Output: $OUT/{arm64x,x64,x32}/*.dll  ->  arm64ec/aarch64 system32, x64 system32, x86 syswow64
set -e
: "${DXVK:?}" "${MINGW:?}" "${OUT:?}"
HERE=$(cd "$(dirname "$0")" && pwd)

# Apply upstream patches (only adds the cross file now)
for p in "$HERE"/patches/*.patch; do
  ( cd "$DXVK" && git apply --check "$p" && git apply "$p" ) || { echo "patch failed: $p" >&2; exit 1; }
done

# --- Safely patch util_bit.h & util_vector.h for ARM64X with Python ---
python3 - "$DXVK" <<'PY'
import sys, re, pathlib

dxvk = pathlib.Path(sys.argv[1])

# ================= 1. util_bit.h =================
p = dxvk / "src/util/util_bit.h"
s = p.read_text(encoding="utf-8")

s = s.replace(
    "#include <x86intrin.h>",
    "#if defined(__aarch64__) || defined(_M_ARM64) || defined(_M_ARM64EC)\n"
    "#include <intrin.h>\n"
    "#else\n"
    "#include <x86intrin.h>\n"
    "#endif"
)

s = s.replace(
    "#elif defined(__BMI__)",
    "#elif defined(__BMI__) && !defined(__aarch64__) && !defined(_M_ARM64) && !defined(_M_ARM64EC)"
)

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

s = s.replace(
    "#if defined(__GNUC__) || defined(__clang__) || defined(_MSC_VER)\n    auto ai = reinterpret_cast<const __m128i*>(a);",
    "#if (defined(__GNUC__) || defined(__clang__) || defined(_MSC_VER)) && !defined(__aarch64__) && !defined(_M_ARM64) && !defined(_M_ARM64EC)\n    auto ai = reinterpret_cast<const __m128i*>(a);"
)

p.write_text(s, encoding="utf-8")
print("util_bit.h patched for ARM64X")

# ================= 2. util_vector.h =================
p = dxvk / "src/util/util_vector.h"
s = p.read_text(encoding="utf-8")

old_fn_re = re.compile(
    r"[ \t]*inline Vector4 replaceNaN\(Vector4 a\)\s*\{\s*\n"
    r".*?"
    r"[ \t]*return result;\s*\n"
    r"[ \t]*\}\s*\n",
    re.S
)

new_fn = """  inline Vector4 replaceNaN(Vector4 a) {
#if defined(__aarch64__) || defined(_M_ARM64) || defined(_M_ARM64EC)
    Vector4 result;
    for (int i = 0; i < 4; i++)
      result.data[i] = (a.data[i] == a.data[i]) ? a.data[i] : 0.0f;
    return result;
#else
    Vector4 result;
    __m128 value = _mm_load_ps(a.data);
    __m128 mask  = _mm_cmpeq_ps(value, value);
           value = _mm_and_ps(value, mask);
    _mm_store_ps(result.data, value);
    return result;
#endif
  }
"""

s2, n = old_fn_re.subn(new_fn, s)
if n == 0:
    print("WARNING: replaceNaN not matched, check file")
else:
    print(f"util_vector.h patched ({n} replaceNaN)")

p.write_text(s2, encoding="utf-8")
PY

export PATH="$MINGW:$PATH"
for t in arm64x:build-android-arm64x.txt x64:build-win64.txt x32:build-win32.txt; do
  n=${t%%:*}; f=${t##*:}
  ( cd "$DXVK" && meson setup "$OUT/build-$n" --cross-file "$f" --buildtype release --strip -Denable_d3d9=true -Denable_d3d10=true -Denable_d3d11=true -Denable_dxgi=true -Dbuild_id=false --prefix "$OUT/$n" --bindir "" --libdir "" )
  ninja -C "$OUT/build-$n" install
done
