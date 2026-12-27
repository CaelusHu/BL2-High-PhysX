# Changelog

## 1.0.0

### Rendering and physics

- Added the 32-bit DXVK D3D9 component with its default queue and compiler settings. The original 32-bit game executable still uses Direct3D 9. DXVK translates its calls to Vulkan.
- Configured UnhobbleX in Exact mode with eight CPU threads. Disabled its overlay, frame counter, and main hotkeys.
- Added a game-local `par_bl2_cpu.txt` marker to select CPU PhysX when the processor override is unset. Explicit `cpu` and `gpu` values in `PXPAR_PHYSX_PROCESSOR` take priority. The global NVIDIA setting stays unchanged.

### Installation and recovery

- Added Steam library detection, a read-only preflight, file and log checks, conflict detection, backups, and restore. The installer checks the original Steam loader against the tested SHA-256.
- Applied [ten graphics settings](profiles/high.json), including High PhysX. Resolution, display mode, VSync, and frame-rate preferences stay under player control.
- Added rollback on detected installation errors and selective restore for later player edits.

### Performance and scope

- Published [frame traces and results](benchmarks/README.md) for native D3D9, DXVK, three physics thread counts, and the overlay comparison. At 2560 × 1440 with High PhysX, the tested configuration averaged 161.7 FPS with a 1% low of 77.6 FPS. The heaviest five seconds averaged 114.0 FPS.
- Kept the upstream Exact scheduler. The experimental dense-fluid and collision schedulers were tested separately and are excluded from this release.
