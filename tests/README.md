# Installer sandbox

Use a clean copy of `PhysXLoader.dll` from your own Windows Steam installation of Borderlands 2. Close the game and launcher first. The script checks the loader's SHA-256 against the release manifest before it creates a temporary game directory. It uses a placeholder executable and a synthetic INI. It requires no login or player saves and never starts the game.

## Run the tests

From the repository root, open PowerShell and run the commands below. Replace the example loader path with the path to your own original file. For a release check, extract the exact player ZIP you plan to distribute.

~~~powershell
python scripts/build.py
Expand-Archive .\dist\BL2-High-PhysX-v1.0.0.zip .\dist\test
.\tests\Sandbox.ps1 -Package '.\dist\test\BL2-High-PhysX-v1.0.0' -CleanLoader 'D:\Original\PhysXLoader.dll'
~~~

## What the sandbox checks

- Read-only preflight and paths containing Chinese characters, spaces, and brackets.
- Conflicts with an existing D3D9 wrapper, an unknown physics loader, duplicate INI sections, or a previous installation.
- Rollback when another process holds the INI open after both DLLs have been staged.
- File verification, refusal to overwrite a changed component, and byte-for-byte restore.
- Preservation of later player edits, other INI sections, encoding, and the SDK placeholder.

## Release validation

A separate isolated test used the real loader and INI saved before the original installation. All seven installed files and the complete high-settings INI matched the live installation byte for byte. Restore returned the original DLL and INI to their exact starting bytes.

The installer also checked the existing installation in read-only Verify mode. Runtime evidence for DXVK, the modified loader, and CPU PhysX came from the earlier in-game logs. The existing manual installation retains its own backup and restore procedure.

A fresh install into a live Steam directory, extended gameplay, and multiplayer remain untested with this installer.
