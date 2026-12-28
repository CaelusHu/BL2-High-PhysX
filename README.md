# BL2 High PhysX

A performance mod for **Borderlands 2 on Windows (only Steam for now)**. DXVK translates Direct3D 9 to Vulkan. UnhobbleX runs fluid and collision work in parallel on the CPU.

**The all-in-one installer `BL2-High-PhysX.exe` is available in the Releases section.**

The installer manages seven files in `Binaries\Win32` and backs up the original PhysX loader. All four commands leave your INI files and saves alone.


Unofficial community project. Gearbox, 2K, NVIDIA, and the upstream projects have no affiliation with this package. [Third-party notices](THIRD_PARTY.md)

## Install

Use Windows 10 or 11 with 32-bit Vulkan support. `Check.cmd` verifies the original Steam PhysX loader. Close the game and launcher first. **Extract the entire ZIP outside the game folder.**

1. Run `Check.cmd` to preview the PhysX thread count. If game detection fails, drag the folder containing `Binaries\Win32\Borderlands2.exe` onto each command file you run.
2. Run `Install.cmd`. It detects available logical processors and selects up to eight PhysX threads. Type `YES`. Launch through Steam as usual.
3. After playing, exit normally and run `Verify.cmd` to check the files and review the latest DXVK and PhysX logs.


<!-- maintainer-section -->
## Build from source

Run `python scripts/build.py` on Windows with Python 3.11+, Git, MSVC x86 and the Windows SDK. The player ZIP and checksum go to `dist/`.

[Tests](tests/README.md) · [Release guide](RELEASING.md) · [Changelog](CHANGELOG.md)
