# youri-dxvk
DXVK (Direct3D 8/9/10/11 over Vulkan) for Winedroid.

This repository holds **no copy of DXVK**, only our changes:

- `patches/*.patch` — ARM64X cross file for the Android build of Wine; `dxgi` video-memory cap for unified-memory phones
- `build.sh` — builds arm64x / x64 / x32 DLLs with llvm-mingw
- `UPSTREAM` — upstream commit of the latest release
- `.github/workflows/sync.yml` — weekly: take upstream [doitsujin/dxvk](https://github.com/doitsujin/dxvk) `master`, apply the patches, build, publish a Release (`dxvk-android.tar.xz`); opens an issue if a patch stops applying.

DXVK is zlib-licensed (see `LICENSE`).

## Patches from DroidDeck

Each build fetches the current patches from [DroidDeck](https://github.com/Droid-Deck/DroidDeck) (GPL-3.0; authors in the patch files) with `droiddeck.sh` and applies the ones that fit; the release notes list them. New patches there start a build the same day. `droiddeck.skip` names the ones left out.

## Direct3D 12

`vkd3d/` builds [vkd3d-proton](https://github.com/HansKristian-Work/vkd3d-proton) (LGPL-2.1) with the current DroidDeck patches and publishes it as the `vkd3d` release (`vkd3d-android.tar.xz`).

`ported/` holds DroidDeck patches rewritten by hand for the current source (GPL-3.0, origin named at the top of each file). They are applied after the fetched ones.
