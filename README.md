# youri-dxvk
DXVK (Direct3D 8/9/10/11 over Vulkan) for Winedroid.

This repository holds **no copy of DXVK**, only our changes:

- `patches/*.patch` — ARM64X cross file for the Android build of Wine; `dxgi` video-memory cap for unified-memory phones
- `build.sh` — builds arm64x / x64 / x32 DLLs with llvm-mingw
- `UPSTREAM` — upstream commit of the latest release
- `.github/workflows/sync.yml` — weekly: take upstream [doitsujin/dxvk](https://github.com/doitsujin/dxvk) `master`, apply the patches, build, publish a Release (`dxvk-android.tar.xz`); opens an issue if a patch stops applying.

DXVK is zlib-licensed (see `LICENSE`).

## Patches from DroidDeck

0002, 0014, 0018 and 0019 come from DroidDeck (tools/dxvk/patches, GPL-3.0). The authors are named in the patch files.

## Direct3D 12

`vkd3d/` builds [vkd3d-proton](https://github.com/HansKristian-Work/vkd3d-proton) (LGPL-2.1) with four DroidDeck patches (tools/vkd3d-proton, GPL-3.0; authors in the patch files) and publishes it as the `vkd3d` release (`vkd3d-android.tar.xz`).
