# Benchmarks and configuration choices

[Results](results.csv) · [Test settings](settings.json) · [Calculation script](recalculate.py)

The built-in Borderlands 2 benchmark ran on Windows 11 with a Ryzen 5 9600X, a GeForce RTX 5060 Ti 16 GB, and NVIDIA driver 621.47. The game ran at 2560 × 1440 in borderless mode with High PhysX, VSync off, and no frame-rate limit.

Each run started a separate process in a copy of the game and ran the built-in Benchmark map for 60 seconds with audio disabled. A PythonSDK viewport Tick sampler recorded frame intervals from second 5 up to second 55. Seconds 35–40 were the slowest aligned five-second window in this batch.

| Trace | Configuration |
|---|---|
| [native](native.csv) | Original D3D9 renderer and physics loader |
| [dxvk](dxvk.csv) | Default DXVK settings with a warm driver cache |
| [high-6](high-6.csv), [high-8](high-8.csv), [high-12](high-12.csv) | DXVK with CPU PhysX in Exact mode. Six, eight, or twelve total threads. Plugin overlay and frame statistics disabled. |
| [overlay-8](overlay-8.csv) | Initial eight-thread run with the overlay and statistics enabled. The cache state also differed on the repeat run. |

The installer caps PhysX at eight threads based on this batch. Six threads came close. Twelve had a lower 1% low, with most long frames near the start. The game-local CPU marker enables parallel processing when the driver would select GPU PhysX. The overlay and statistics are off by default. Cache state varied between runs, so the overlay comparison is inconclusive.

| Available logical processors at installation | Total PhysX threads |
|---|---|
| 1 | Parallel processing off |
| 2–4 | 2 |
| 5–6 | 4 |
| 7–11 | 6 |
| 12+ | 8 |

The installer counts processors available to its process. The total includes the calling thread. The lower tiers are conservative defaults for smaller CPUs.

Run `python benchmarks/recalculate.py` from the source root to rebuild the summary. The script uses viewport frame intervals, averages the slowest 1% for 1% low and measures the heavy scene from 35 to 40 seconds. Most configurations ran once on a modded game copy.
