# BL2 High PhysX

A performance mod for **Borderlands 2 on Windows (Steam)**. DXVK translates Direct3D 9 to Vulkan. UnhobbleX runs fluid and collision work in parallel on the CPU.

**Your graphics settings stay intact.** You control resolution, display mode, frame limit, visual quality and PhysX effects in the game. The installer manages seven files in `Binaries\Win32` and backs up the original PhysX loader. All four commands leave your INI files and saves alone.

## Install

Use Windows 10 or 11 with 32-bit Vulkan support. `Check.cmd` verifies the original Steam PhysX loader. Close the game and launcher first.

1. Check the `v1.1.0` player ZIP against its `.sha256` file with `Get-FileHash` in PowerShell. Extract the entire ZIP outside the game folder.
2. Run `Check.cmd` to preview the PhysX thread count. If game detection fails, drag the folder containing `Binaries\Win32\Borderlands2.exe` onto each command file you run.
3. Run `Install.cmd`. It detects available logical processors and selects up to eight PhysX threads. Type `YES`. Launch through Steam as usual.
4. After playing, exit normally and run `Verify.cmd` to check the files and review the latest DXVK and PhysX logs.

## Restore or upgrade

Keep the exact player ZIP and the `.BL2-High-PhysX-backup` folder in the game directory. Close the game and launcher, run `Restore.cmd` from that package and type `YES`. If a file has changed, save a copy before resolving the conflict.

**Upgrading from v1.0.0?** Back up your current `WillowEngine.ini` first. The old restore script can revert its ten graphics settings. Use the original package to restore. Copy your saved INI back to keep your current preferences before installing this version.

[Benchmarks and configuration choices](https://github.com/CaelusHu/BL2-High-PhysX/tree/main/benchmarks) · [Third-party notices](THIRD_PARTY.md)

Unofficial community project. Gearbox, 2K, NVIDIA, and the upstream projects have no affiliation with this package.

<!-- maintainer-section -->
## Build from source

Run `python scripts/build.py` on Windows with Python 3.11+, Git, MSVC x86 and the Windows SDK. The player ZIP and checksum go to `dist/`.

[Tests](tests/README.md) · [Release guide](RELEASING.md) · [Changelog](CHANGELOG.md)
