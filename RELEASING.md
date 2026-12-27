# Releasing BL2 High PhysX

This guide is for maintainers. Players can follow the [installation instructions](README.md).

## Prepare the build

1. Use this directory as the repository root. Keep the Steam installation, the original game loader, backups, and user configuration outside the checkout.
2. On Windows, install Git, Python 3.11 or later, the Visual Studio C++ desktop tools with x86 MSVC, and the Windows SDK. Open a regular terminal in the repository root.
3. Review the [pinned assets and checksums](dependencies.json), [local patch](patches/bl2-cpu.patch), and [third-party notices](THIRD_PARTY.md). Run `python scripts/build.py` to build the player ZIP and its SHA-256 file under `dist/`. To use previously downloaded upstream archives, pass `--cache PATH`.
4. For a release that must match the original tested loader, pass `--reference-loader PATH` with the previously built **modified** DLL. The builder checks its pinned hash. A fresh MSVC build may produce a different hash even with the same patched source. Use the new build's own manifest and test that build.

## Test the exact ZIP

1. Verify the ZIP against the adjacent `.sha256` file, then extract it outside the game directory.
2. Run the [installer sandbox](tests/README.md) with a pristine `PhysXLoader.dll` from your own Steam installation. Keep this original DLL private. The sandbox uses it to check the supported Steam hash and exercise restore.
3. Check the seven payload files and the ten settings in [the profile](profiles/high.json). Confirm that the package contains the notices and license texts listed in [THIRD_PARTY.md](THIRD_PARTY.md). Test installation and restore on a disposable copy before recommending the package to players.
4. Run the game, inspect the DXVK and PhysX logs, and check the current frame traces against the [benchmark protocol](benchmarks/README.md). Record the build, GPU driver, test conditions, and any regressions. Keep old benchmark batches separate.

## Publish when approved

Review `git ls-files` and the archive contents. Keep game binaries, user INIs, saves, account identifiers, logs, access tokens, and private backups out of the repository and release. The player ZIP ships the two optimization DLLs and the local settings files.

Push the reviewed commit to the intended GitHub repository. Create a release for the matching tag, copy that version's entry from [CHANGELOG.md](CHANGELOG.md) into the release notes, then attach the player ZIP and its SHA-256 file. Label the player download clearly so it is easy to distinguish from GitHub's automatic source archives. Keep this guide and the changelog in the source tree. Include THIRD_PARTY.md and the full license texts in the player archive.

For an update, assign a new version and review all version checks, upstream URLs, hashes, licenses, the patch, and Steam loader compatibility. Repeat the tests. Tell players to retain the exact package they installed. Restore checks the manifest against the installation record.
