# Release guide

1. Match the version in `scripts/build.py` and `scripts/BL2.ps1`. Review the [dependencies](dependencies.json), [loader patch](patches/bl2-cpu.patch) and [notices](THIRD_PARTY.md).
2. Run `python scripts/build.py`. Use `--cache PATH` for cached archives or `--reference-loader PATH` for the previously tested modified DLL. The builder checks the pinned hashes.
3. Verify the ZIP checksum and run the [sandbox](tests/README.md) on that archive. Check the six packaged files, generated `physx_par.txt`, licenses and links. Test the game and restore on a disposable copy.
4. Review the tracked files for personal data and game assets. Attach the tested player ZIP and SHA-256 file to the matching GitHub release. Use the [changelog](CHANGELOG.md) for release notes.
