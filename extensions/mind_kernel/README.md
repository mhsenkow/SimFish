# MindKernelNative (optional / in-progress GDExtension)

Doc map: [docs/INDEX.md](../../docs/INDEX.md) (sentience / perf campaigns).

**Status: optional and in progress.** This directory currently holds documentation
only — there is no checked-in native source, SCons project, or built binary yet.
Do not expect `ClassDB` to expose `MindKernelNative` on a stock checkout.

Optional native acceleration for `MindKernel` (#49). The game ships with a
full GDScript twin (`scripts/mind_kernel.gd`); that path is the production
implementation. This extension is **not required** for play, CI, or releases,
and leaving it unbuilt changes nothing for players.

When (and if) a native build exists and is enabled in `project.godot`,
`ClassDB` would expose `MindKernelNative` with:

- `competition(saliences: PackedFloat32Array, coal_masks: PackedInt32Array, labels: PackedStringArray) -> Dictionary`
- `dot_top_k(query, entries, k) -> Array`

## Intended build (Godot 4.6+, SCons) — not wired yet

```bash
cd extensions/mind_kernel
scons platform=macos target=template_release
```

Copy the resulting `.dylib`/`.so`/`.dll` beside this folder and register in
`mind_kernel.gdextension` (file not present until the native scaffold lands).

## Verify (GDScript twin — always)

The smoke below exercises the shipped GDScript kernel and fallback discipline;
it does **not** require this GDExtension:

```bash
./scripts/godot.sh --headless --path shaders-godot/godot-project \
  --script res://scripts/smoke_mind_kernel.gd
```
