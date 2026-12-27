# Benchmark results

The built-in Borderlands 2 benchmark ran on Windows 11 with a Ryzen 5 9600X, a GeForce RTX 5060 Ti 16 GB, and NVIDIA driver 621.47. The game ran at 2560 × 1440 in borderless mode with High PhysX, VSync off, and no frame-rate limit. See [settings.json](settings.json) for the tested graphics settings.

The Steam test copy retained the machine's existing content, PythonSDK, BL2Fix, and other active mods. The native baseline used the game's original D3D9 rendering and physics paths.

## Test method

Each run started a separate process in a copy of the game and ran the built-in Benchmark map for 60 seconds with audio disabled. A PythonSDK viewport Tick sampler recorded frame intervals from second 5 up to second 55. Seconds 35–40 were the slowest aligned five-second window in this batch.

CPU tests set `PXPAR_PHYSX_PROCESSOR=cpu` for the test process. The release loader uses a game-local marker for the same choice. Logs from the live installation confirmed DXVK, CPU selection, and parallel fluid processing. The FPS measurements came from the test copy. The release package was checked separately for file integrity, loading, and restore.

| Trace | Configuration |
|---|---|
| [native](native.csv) | Original D3D9 renderer and physics loader |
| [dxvk](dxvk.csv) | Default DXVK settings with a warm driver cache |
| [high-6](high-6.csv), [high-8](high-8.csv), [high-12](high-12.csv) | DXVK with CPU PhysX in Exact mode. Six, eight, or twelve total threads. Plugin overlay and frame statistics disabled. |
| [overlay-8](overlay-8.csv) | Initial eight-thread run with the overlay and statistics enabled. The cache state also differed on the repeat run. |

The columns record the viewport frame number, elapsed scene time in seconds, measured time between samples in milliseconds, and the engine's own time delta in milliseconds. The calculations use the third column. Individual stalls can affect the 99th percentile and the slowest-frame average.

## Recalculate the results

From the project or player package root, run `python benchmarks/recalculate.py`. Python 3 and its standard library are sufficient. The script regenerates [results.csv](results.csv) from the traces.

- **Average FPS** equals 1,000 divided by the mean frame interval in milliseconds.
- **1% Low** equals 1,000 divided by the mean duration of the slowest 1% of frames. The sample count rounds up.
- **Heavy-scene FPS** uses the same average FPS formula for 35.0 ≤ scene time < 40.0 seconds.

The CSV intervals are rounded to the recorded precision. These viewport measurements describe engine updates. The interval between frames shown on a monitor can differ.

## Interpreting the data

DXVK raised average FPS from 102.4 to 125.6. Adding eight-thread CPU physics with the overlay disabled raised it to 161.7. The same three runs averaged 94.9, 113.0, and 114.0 FPS in the heavy window.

Six threads produced 160.2 FPS and a 1% low of 77.0 FPS, close to the eight-thread result. At twelve threads, the 1% low fell to 57.8 FPS. The first overlay run and the later run also differed in driver cache state, so the comparison cannot isolate the overlay's effect.

Earlier experiments covered lower presets, other translation layers, queue limits, compiler thread counts, physics memory settings, and disabling mods. This directory contains the same-quality traces used to choose the release configuration.

Most configurations ran once. Later benchmark batches sometimes averaged around 100 FPS in the heavy window. Cache state, scene variation, and background load matter. The benchmark stresses debris and fluids. Combat AI, multiplayer, and specific player saves need separate testing.
