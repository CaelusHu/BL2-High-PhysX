# Third-party components

| Component | Upstream release | Included in the player package | License |
| --- | --- | --- | --- |
| DXVK | [3.2.1](https://github.com/doitsujin/dxvk/releases/tag/v3.2.1) | The unmodified 32-bit `x32/d3d9.dll` from the upstream release archive | [zlib/libpng](licenses/DXVK.txt) |
| UnhobbleX | [0.0.2](https://github.com/villevu/UnhobbleX/releases/tag/v0.0.2) | A locally modified x86 build of `PhysXLoader.dll` from the upstream source archive | [MIT](licenses/UnhobbleX.txt) |

The [seven-line patch](patches/bl2-cpu.patch) checks for `par_bl2_cpu.txt` next to the loader. When the file exists and `PXPAR_PHYSX_PROCESSOR` is empty or unset, the loader requests CPU PhysX through its existing CPU branch. Explicit CPU or GPU requests take precedence. The parallel simulation, Exact mode, worker pool, and crash fixes come from upstream.

The release includes the [original copyright and license notice](licenses/UnhobbleX.txt), the [overlay font notice](licenses/overlay-font.txt), and the [Jolt license](licenses/Jolt.txt).

[Source archives and checksums](dependencies.json)
