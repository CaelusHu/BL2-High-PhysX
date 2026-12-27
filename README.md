# BL2 High PhysX for Borderlands 2

A reversible graphics and performance preset for the **Windows Steam edition of Borderlands 2**. DXVK translates the game's Direct3D 9 calls to Vulkan. UnhobbleX runs High PhysX fluid and collision work across eight CPU threads. You keep the original 32-bit game executable and launch through Steam as usual.

| 2560 × 1440, high preset with High PhysX | Average FPS | 1% Low | Heaviest 5 seconds, average FPS |
|---|---:|---:|---:|
| Original D3D9 renderer and PhysX loader | 102.4 | 48.6 | 94.9 |
| DXVK alone | 125.6 | 65.5 | 113.0 |
| **DXVK + 8-thread CPU PhysX, overlay off** | **161.7** | **77.6** | **114.0** |

On the test PC, the combined preset increased average FPS by 58% and the 1% low by 60% over the original rendering and physics paths. **The heaviest five seconds averaged 114 FPS**, just 1 FPS above DXVK alone. If you want a steady 144 or 180 FPS, that stretch is the most relevant result. Each configuration had one run in this comparison. Driver caches, background load, and scene variation can affect the numbers. [See the frame traces and methods](benchmarks/README.md).

**Already using the earlier manual installation?** Run `Verify.cmd` to check the files. Keep the backup and restore tool from that installation.

## Install the player package

You need Windows 10 or 11, the Steam edition, a graphics driver with 32-bit Vulkan support, and write access to the game and user configuration directories. The installer recognizes one tested Steam loader hash. If you already use ReShade, DXVK, or a different physics loader, read [Conflicts and recovery](#conflicts-and-recovery) first.

1. **Initialize the game.** Install Borderlands 2 through Steam and let it set up the bundled PhysX runtime. Start the game once, reach the main menu, choose your resolution and display mode, then close the game and launcher.
2. **Download and verify.** Get `BL2-High-PhysX-v1.0.0.zip` and its `.sha256` file from GitHub Releases. In the download directory, run `Get-FileHash .\BL2-High-PhysX-v1.0.0.zip -Algorithm SHA256` in PowerShell. Compare the result with the checksum file. After verifying the source, unblock the ZIP in Windows Properties if that option appears. Extract the entire archive outside the game folder. The player ZIP includes both components and works offline. GitHub's automatic source archive requires a build.
3. **Check and install.** Double-click `Check.cmd` to preview the paths and settings. Run `Install.cmd` and type `YES` to confirm. If detection fails, drag the game root folder onto the appropriate CMD file. The folder should contain `Binaries\Win32\Borderlands2.exe`.
4. **Play and verify.** Launch through Steam. Visit a scene with fluid, explosions, or debris, then exit normally and run `Verify.cmd`. The first run can stutter briefly while DXVK compiles shaders.
5. **Keep the ZIP.** Restore checks the package manifest against the installation record. Retain the exact archive you installed and the backup it creates.

The package is unsigned. Follow your system's script execution policy.

## What changes

Steam provides the game executable, your owned DLC, and the original physics libraries. We tested the original renderer against DXVK, then compared 6, 8, and 12 CPU physics threads at the same quality settings. Six and eight threads were close. This preset uses the tested eight-thread configuration. Changes to the frame queue, compiler thread count, and physics memory pool gave inconsistent results, so this package leaves them at their defaults.

The installer manages seven files under `Binaries\Win32` in the game directory.

| File | Purpose |
|---|---|
| `d3d9.dll` | DXVK 3.2.1, 32-bit D3D9 bridge. The game keeps its DX9 interface and uses Vulkan through this component. |
| `PhysXLoader.dll` | The installer backs up the original loader and replaces it with a locally patched x86 build of UnhobbleX 0.0.2. It uses the game's PhysXCore and the upstream Exact scheduler for fluid and collision work. |
| `physx_par.txt` | `8 0` selects eight threads in total and disables additional statistics. |
| `par_bl2_cpu.txt` | Requests CPU PhysX for this game when `PXPAR_PHYSX_PROCESSOR` is unset or empty. Explicit processor choices take priority. |
| `par_overlay.txt` | `off` disables the physics overlay. |
| `par_nofps.txt` | An empty marker that disables the plugin's frame counter and Present capture. |
| `par_nokeys.txt` | An empty marker that disables the plugin's main hotkeys to reduce conflicts with mods. |

### Why select CPU PhysX?

On the test PC, the NVIDIA driver selected GPU PhysX automatically. That disabled the plugin's CPU parallelism. Our [seven-line loader patch](patches/bl2-cpu.patch) checks for the local marker at startup and selects the existing CPU path. The global NVIDIA settings stay unchanged.

To compare with the driver's selection, close the game, move `par_bl2_cpu.txt` outside the game directory, and restart. Check the log for the selected processor. Put the marker back before running Verify or Restore.

DXVK provides the rendering translation. UnhobbleX provides the parallel physics implementation. This project adds the local switch, graphics preset, installer, restore logic, compatibility checks, and benchmarks. The game still runs on 32-bit UE3. The experimental dense-fluid and collision schedulers are excluded from this release.

## Graphics settings

The installer applies ten values in `[SystemSettings]` in the current user's `Documents\My Games\Borderlands 2\WillowGame\Config\WillowEngine.ini`. The original values below came from the test PC. The installer backs up your own settings before applying [the preset](profiles/high.json).

| Setting | INI key | Test PC before installation | Target |
|---|---|---:|---:|
| Depth of field | `DepthOfField` | False | True |
| Ambient occlusion | `AmbientOcclusion` | False | True |
| Anisotropic filtering | `MaxAnisotropy` | 2 | 16 |
| Fast approximate anti-aliasing | `FXAA` | False | True |
| Foliage draw radius multiplier | `FoliageDrawRadiusMultiplier` | 0.500000 | 1.000000 |
| Population adjustment | `PopulationAdjustment` | -40 | 0 |
| Texture quality | `TextureQuality` | 1 | 0 |
| View distance | `ViewDistance` | 1 | 3 |
| Decal count | `NumberOfDecals` | 1 | 2 |
| PhysX effects | `PhysXLevel` | 1 | 2 |

Your resolution, display mode, VSync, and frame-rate cap stay as you set them. For the [benchmark configuration](benchmarks/settings.json), use 2560 × 1440 at 100% render scale, borderless mode, VSync off, and an unlimited frame rate. Dynamic shadows, lighting, and decals were already enabled on the test PC. All tests used the installed game content with no extra UHD texture pack.

## Verify the installation

Run `Verify.cmd` after a normal game exit. Check the timestamps on the logs in `Binaries\Win32` so you know which launch produced them.

- **Rendering** — Look for DXVK, your GPU, and your resolution in `Borderlands2_d3d9.log`. The title bar may still say DX9.
- **Physics** — Look for `PhysX processor: CPU` and `8 threads total` in `physx_loader.log`. The `par/sph` and `par/bl2: calls parallel` summaries usually appear after a fluid-heavy scene and a normal exit. The engine's GPU support flag reports capability. The loader log shows the selected processor.
- **Quality** — If the game greys out the PhysX control, check for `PhysXLevel=2` in the engine INI and check the loader log for fluid activity.

## Conflicts and recovery

- **Existing components.** The installer stops if it finds a conflicting `d3d9.dll`, an unknown loader, or certain custom graphics or physics settings. Back up the existing installation and use the original tool to restore it before proceeding. The installer accepts only the tested hash of the original Steam loader.
- **Restore.** Close the game and launcher. Extract the same player ZIP you used for installation, double-click `Restore.cmd`, and type `YES`. The installer checks component hashes and preserves settings that you changed after installation. The original loader, INI, and restore record are in `.BL2-High-PhysX-backup` under the game root. Restore renames this folder for archival. Keep it until you have checked the result. Keep personal backups out of the repository.
- **Steam updates.** Game updates and Steam file verification can replace the loader. If restore reports a hash conflict, save the current files and compare each one with the backup. Steam verification can leave extra DLLs in place.
- **Manual recovery.** With the game closed, move the six files added by this package out of `Binaries\Win32`, put back the original `PhysXLoader.dll` from your own backup, and restore the ten settings from the backed-up INI. Use your own original loader.

### Specify a custom path

From the extracted player package, open Windows PowerShell or PowerShell 7 and run the following command. Use `-Action Install`, `-Action Verify`, or `-Action Restore` for the other operations. The default `Check` action is read-only. Install and restore prompt for `YES`.

~~~powershell
.\scripts\BL2.ps1 -Action Check -GameRoot 'D:\SteamLibrary\steamapps\common\Borderlands 2'
~~~

The installer uses the Windows Documents location, including redirected folders. Use `-EngineIni` to specify an alternative path to `WillowEngine.ini`. If access is denied, check write permissions on the Steam library and configuration directory.

## Test coverage and compatibility

The test system used a Ryzen 5 9600X and a GeForce RTX 5060 Ti 16 GB. The test copy retained a community translation, PythonSDK, BL2Fix, and the player's existing mods. All three configurations in the table used the same graphics settings. The original renderer ran with the same mods enabled.

Starting with the original loader and INI from the test machine, an isolated installation reproduced all seven live files and the full optimized INI byte for byte. Restore reproduced the original loader and INI exactly. Logs from the live installation confirmed DXVK, CPU PhysX, and parallel fluid processing.

The package excludes game files, DLC, translations, PythonSDK, BL2Fix, saves, player profiles, driver caches, and Steam account data. The existing SDK loaded successfully. Full DLC coverage, multiplayer, long-term save compatibility, and other mod combinations remain untested. Upstream reports limitations with cloth. Exact mode still warrants visual comparison.

When filing an issue, include the package version, CPU, graphics driver, display mode, resolution, and relevant log lines. Redact names, local paths, and Steam identifiers first.

<!-- maintainer-section -->
## Build from source

On Windows, install Git, Python 3.11 or later, the Visual Studio C++ desktop tools with x86 MSVC, and the Windows SDK. Run the following from the repository root in a regular terminal.

~~~powershell
python scripts/build.py
~~~

The builder downloads [pinned release assets](dependencies.json), verifies SHA-256 checksums, extracts the 32-bit DXVK bridge, applies the local patch, verifies the patched source, and runs the upstream x86 build script. The output ZIP and checksum go to `dist/`. Use `--cache PATH` for previously downloaded archives.

Compiler versions and build timestamps can change DLL hashes. The original player release used `--reference-loader PATH` to select the exact tested custom build by its pinned hash. See [installer tests](tests/README.md) for local validation.

[Release guide](RELEASING.md) · [Changelog](CHANGELOG.md) · [Third-party notices](THIRD_PARTY.md) · [Performance data](benchmarks/results.csv)

Unofficial community project. Gearbox, 2K, NVIDIA, and the upstream projects have no affiliation with this package.
