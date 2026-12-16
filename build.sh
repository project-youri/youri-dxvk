#!/bin/sh
# Build DXVK (d3d8/9/10/11 + dxgi) for Winedroid with llvm-mingw.
set -e
: "${DXVK:?}" "${MINGW:?}" "${OUT:?}"
HERE=$(cd "$(dirname "$0")" && pwd)

export PATH="$MINGW:$PATH"

for p in "$HERE"/patches/*.patch; do
  ( cd "$DXVK" && git apply --check "$p" && git apply "$p" ) || { echo "patch failed: $p" >&2; exit 1; }
done

# --- Create ARM64EC import libraries for vulkan-1 and d3dcompiler_43 ---
mkdir -p "$OUT/arm64ec-libs"
VULKAN_DEF="$OUT/arm64ec-libs/vulkan-1.def"
VULKAN_LIB="$OUT/arm64ec-libs/libvulkan-1.a"

cat > "$VULKAN_DEF" <<'DEF'
LIBRARY vulkan-1.dll
EXPORTS
  vkGetInstanceProcAddr
  vkGetDeviceProcAddr
  vkCreateInstance
  vkDestroyInstance
  vkEnumeratePhysicalDevices
  vkGetPhysicalDeviceProperties
  vkGetPhysicalDeviceFeatures
  vkGetPhysicalDeviceQueueFamilyProperties
  vkCreateDevice
  vkDestroyDevice
  vkGetDeviceQueue
  vkQueueSubmit
  vkQueueWaitIdle
  vkDeviceWaitIdle
  vkAllocateMemory
  vkFreeMemory
  vkMapMemory
  vkUnmapMemory
  vkCreateBuffer
  vkDestroyBuffer
  vkCreateImage
  vkDestroyImage
  vkCreateImageView
  vkDestroyImageView
  vkCreateShaderModule
  vkDestroyShaderModule
  vkCreatePipelineLayout
  vkDestroyPipelineLayout
  vkCreateGraphicsPipelines
  vkCreateComputePipelines
  vkDestroyPipeline
  vkCreateDescriptorSetLayout
  vkDestroyDescriptorSetLayout
  vkCreateDescriptorPool
  vkDestroyDescriptorPool
  vkAllocateDescriptorSets
  vkUpdateDescriptorSets
  vkCreateCommandPool
  vkDestroyCommandPool
  vkAllocateCommandBuffers
  vkBeginCommandBuffer
  vkEndCommandBuffer
  vkCmdBeginRenderPass
  vkCmdEndRenderPass
  vkCmdBindPipeline
  vkCmdBindDescriptorSets
  vkCmdDraw
  vkCmdDrawIndexed
  vkCreateFence
  vkDestroyFence
  vkWaitForFences
  vkResetFences
  vkCreateSemaphore
  vkDestroySemaphore
  vkCreateSampler
  vkDestroySampler
  vkCreateFramebuffer
  vkDestroyFramebuffer
  vkCreateRenderPass
  vkDestroyRenderPass
  vkCreateQueryPool
  vkDestroyQueryPool
  vkGetQueryPoolResults
  vkCmdResetQueryPool
  vkCmdWriteTimestamp
  vkCreateSwapchainKHR
  vkDestroySwapchainKHR
  vkGetSwapchainImagesKHR
  vkAcquireNextImageKHR
  vkQueuePresentKHR
  vkCreateWin32SurfaceKHR
  vkDestroySurfaceKHR
  vkGetPhysicalDeviceSurfaceSupportKHR
  vkGetPhysicalDeviceSurfaceCapabilitiesKHR
  vkGetPhysicalDeviceSurfaceFormatsKHR
  vkGetPhysicalDeviceSurfacePresentModesKHR
DEF

llvm-dlltool -m arm64ec -d "$VULKAN_DEF" -l "$VULKAN_LIB"
echo "Created ARM64EC vulkan-1 import library: $VULKAN_LIB"

D3DC_DEF="$OUT/arm64ec-libs/d3dcompiler_43.def"
D3DC_LIB="$OUT/arm64ec-libs/libd3dcompiler_43.a"

cat > "$D3DC_DEF" <<'DEF'
LIBRARY d3dcompiler_43.dll
EXPORTS
  D3DCreateBlob
  D3DCompile
  D3DCompile2
  D3DCompileFromFile
  D3DCompressShaders
  D3DDecompressShaders
  D3DDisassemble
  D3DDisassemble10Effect
  D3DDisassembleRegion
  D3DGetBlobPart
  D3DGetDebugInfo
  D3DGetInputAndOutputSignatureBlob
  D3DGetInputSignatureBlob
  D3DGetOutputSignatureBlob
  D3DPreprocess
  D3DReflect
  D3DReflectLibrary
  D3DReturnFailure1
  D3DSetBlobPart
  D3DStripShader
  DebugSetMute
  GetD3DCompilerStrictModeVersion
  GetD3DCompilerVersion
DEF

llvm-dlltool -m arm64ec -d "$D3DC_DEF" -l "$D3DC_LIB"
echo "Created ARM64EC d3dcompiler_43 import library: $D3DC_LIB"

# Backup original libs for x64/x32
for f in vulkan-1 d3dcompiler_43; do
  if [ -f "$DXVK/lib32/$f.lib" ] && [ ! -f "$DXVK/lib32/$f.lib.orig" ]; then
    cp "$DXVK/lib32/$f.lib" "$DXVK/lib32/$f.lib.orig"
    echo "Backed up original $f.lib"
  fi
done

export LIBRARY_PATH="$OUT/arm64ec-libs:$LIBRARY_PATH"

# --- Patch DXVK sources for ARM64X ---
python3 - "$DXVK" <<'PY'
import sys, re, pathlib

dxvk = pathlib.Path(sys.argv[1])

# 1. util_bit.h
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
print("util_bit.h patched")

# 2. util_vector.h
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
print(f"util_vector.h patched ({n} replaceNaN)")
p.write_text(s2, encoding="utf-8")

# 3. sync_spinlock.h
p = dxvk / "src/util/sync/sync_spinlock.h"
s = p.read_text(encoding="utf-8")
s = s.replace(
    "_mm_pause();",
    "#if defined(__aarch64__) || defined(_M_ARM64) || defined(_M_ARM64EC)\n"
    "    __asm__ __volatile__(\"yield\" ::: \"memory\");\n"
    "#else\n"
    "    _mm_pause();\n"
    "#endif"
)
p.write_text(s, encoding="utf-8")
print("sync_spinlock.h patched")

# 4. config.cpp
p = dxvk / "src/util/config/config.cpp"
s = p.read_text(encoding="utf-8")
if "#include <algorithm>" not in s:
    lines = s.splitlines(keepends=True)
    for i, line in enumerate(lines):
        if line.startswith("#include"):
            lines.insert(i, "#include <algorithm>\n")
            break
    s = "".join(lines)
p.write_text(s, encoding="utf-8")
print("config.cpp patched")

# 5. d3d9_include.h
p = dxvk / "src/d3d9/d3d9_include.h"
s = p.read_text(encoding="utf-8")
pattern = re.compile(
    r"typedef\s+struct\s+_D3DDEVINFO_RESOURCEMANAGER\s*\{.*?\}\s*D3DDEVINFO_RESOURCEMANAGER\s*,\s*\*\s*LPD3DDEVINFO_RESOURCEMANAGER\s*;",
    re.S
)
s2, n = pattern.subn("/* removed: mingw d3d9types.h provides _D3DDEVINFO_RESOURCEMANAGER */", s)
print(f"d3d9_include.h patched: removed {n} duplicate typedef")
p.write_text(s2, encoding="utf-8")

# 6. dxso_options + dxso_common
for rel in [
    "src/dxso/dxso_options.cpp",
    "src/dxso/dxso_options.h",
    "src/dxso/dxso_common.cpp",
    "src/dxso/dxso_common.h",
]:
    p = dxvk / rel
    if not p.exists():
        continue
    s = p.read_text(encoding="utf-8")
    if "#include <algorithm>" not in s:
        lines = s.splitlines(keepends=True)
        for i, line in enumerate(lines):
            if line.startswith("#include"):
                lines.insert(i, "#include <algorithm>\n")
                break
        s = "".join(lines)
        p.write_text(s, encoding="utf-8")
        print(f"{rel} patched (+algorithm)")

# 7. d3d10_interfaces.h (removed in newer upstream)
p = dxvk / "src/d3d10/d3d10_interfaces.h"
if p.exists():
    s = p.read_text(encoding="utf-8")
    pattern = re.compile(
        r"^__CRT_UUID_DECL\(ID3D10StateBlock,.*?\);",
        re.M | re.S
    )
    replacement = "// __CRT_UUID_DECL(ID3D10StateBlock, ...) removed: mingw d3d10effect.h already defines it"
    s2, n = pattern.subn(replacement, s)
    print(f"d3d10_interfaces.h patched: commented {n} duplicate UUID decl")
    p.write_text(s2, encoding="utf-8")
else:
    print("d3d10_interfaces.h not in this upstream, skipped")

# 8. d3d9_device.cpp
p = dxvk / "src/d3d9/d3d9_device.cpp"
s = p.read_text(encoding="utf-8")
old1 = '__asm__ __volatile__("fnstcw %0" : "=m" (*&control));'
new1 = ('#if defined(__aarch64__) || defined(_M_ARM64) || defined(_M_ARM64EC)\n'
        '    // fnstcw skipped on ARM\n'
        '#else\n'
        '    __asm__ __volatile__("fnstcw %0" : "=m" (*&control));\n'
        '#endif')
if old1 in s:
    s = s.replace(old1, new1)
    print("fnstcw replaced")
else:
    print("WARNING: fnstcw not found")

old2 = '__asm__ __volatile__("fldcw %0" : : "m" (*&control));'
new2 = ('#if defined(__aarch64__) || defined(_M_ARM64) || defined(_M_ARM64EC)\n'
        '    // fldcw skipped on ARM\n'
        '#else\n'
        '    __asm__ __volatile__("fldcw %0" : : "m" (*&control));\n'
        '#endif')
if old2 in s:
    s = s.replace(old2, new2)
    print("fldcw replaced")
else:
    print("WARNING: fldcw not found")

p.write_text(s, encoding="utf-8")
PY

for t in arm64x:build-android-arm64x.txt x64:build-win64.txt x32:build-win32.txt; do
  n=${t%%:*}; f=${t##*:}

  if [ "$n" = "arm64x" ]; then
    cp "$VULKAN_LIB" "$DXVK/lib32/vulkan-1.lib"
    cp "$D3DC_LIB" "$DXVK/lib32/d3dcompiler_43.lib"
    echo "Using ARM64EC import libs for arm64x"
  else
    for f2 in vulkan-1 d3dcompiler_43; do
      if [ -f "$DXVK/lib32/$f2.lib.orig" ]; then
        cp "$DXVK/lib32/$f2.lib.orig" "$DXVK/lib32/$f2.lib"
      fi
    done
    echo "Restored original import libs for $n"
  fi

  ( cd "$DXVK" && meson setup "$OUT/build-$n" \
      --cross-file "$f" \
      --buildtype release --strip \
      -Denable_d3d9=true -Denable_d3d10=true -Denable_d3d11=true -Denable_dxgi=true \
      -Dbuild_id=false \
      -Dc_link_args="-L$OUT/arm64ec-libs" \
      -Dcpp_link_args="-L$OUT/arm64ec-libs" \
      --prefix "$OUT/$n" --bindir "" --libdir "" )
  ninja -C "$OUT/build-$n" install
done
