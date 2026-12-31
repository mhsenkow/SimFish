# Changelog

All notable releases of **walstad loom** (GitHub: [SimFish](https://github.com/mhsenkow/SimFish/releases)).

Format: version → highlights. For full diffs, see git tags and GitHub release notes.
Per-version stubs (GitHub Pages): e.g. [docs/RELEASE_v0.2.56.md](docs/RELEASE_v0.2.56.md); each entry below links its stub.
Historical pass measurements: [docs/archive/passes/](docs/archive/passes/).

## v0.2.61 — New ground

[GitHub release](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.61) · [Release notes](docs/RELEASE_v0.2.61.md)

Forty of the 46 tank templates have a new look, and raised ground finally shows up: rocky banks in Clown Loach River, a temple on a mound in Sunken Ruins. Start a new tank from the template picker to see them. Your existing tanks keep their layouts.

- **New templates:** Crane Marsh and Bronze Grotto join the picker.
- **Hills:** terrain set in a template now appears in the tank, and sculpting near the glass no longer piles substrate against the pane.
- **Calmer water:** six tanks that ran low on oxygen overnight, including both betta tanks, now start with a gentle air stone.
- **Talk to the tank (desktop):** press Enter to ask the tank or a followed fish a question. Replies come from the local Guardian model. Turn it on under Settings → AI.
- **Snails and floating plants:** snails have rebuilt shells and bodies, and floating plants have new pads and trailing roots.
- **Safer saves:** if a tank can't be read, you can restore the newest usable backup or start fresh without losing the old files.

## v0.2.60 — Room to swim

[GitHub release](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.60) · [Release notes](docs/RELEASE_v0.2.60.md)

The first view of Beginner Sandbox now takes in the whole aquarium, from the gravel bed to the lamp. Start a new tank to see the open swimming lane between two uneven banks of plants. Your existing tanks keep their layouts.

- Watch the blue backdrop change with daylight. Softer glass reflections and clearer stripes make it easier to follow fish through the plants.
- Look closely at the slender fern stems, twisting leaves, bubbles and patches of light on the gravel.
- Find a tank on the shelf by its time of day. Saves without a photo get a miniature illustration, and the template filters fit better on small screens.

## v0.2.59 — Fish that look around again

- **Shipped:** Moving eyes, gill covers, barbels and feelers are back, with fixes to snails, room light and the Esc key.
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.59) (macOS / Windows / Linux / Android). Stub: [docs/RELEASE_v0.2.59.md](docs/RELEASE_v0.2.59.md).

- **Fish faces:** Eyes follow what a fish is looking at, gill covers open with each breath, and barbels and long feelers trail behind a turn. The v0.2.56 body rebuild had dropped all three.
- **Fish colour:** Fry, old age and display colours ease in instead of switching on, speckled fish each get their own scatter, and lyre and crescent tail tips no longer float free of the fin.
- **Tank and room:** Snails no longer stack a second shell when rebuilt, the night window glow follows the room darkness setting, and the lamp handle sits at the centre of the fixture.
- **First launch:** Pressing Esc to close a welcome dialog no longer opens "Quit walstad loom?" as well.
- **CI:** All smokes and the architecture gate pass with an empty baseline.

## v0.2.58 — Fish in their own colours

- **Shipped:** 46 fish species that rendered as one flat colour now show their real markings, and the tank glass and water are clearer.
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.58) (macOS / Windows / Linux / Android). Stub: [docs/RELEASE_v0.2.58.md](docs/RELEASE_v0.2.58.md).

- **Fish coats:** The generic coat skipped every species with its own body contour, so genome patterns were never painted. Frontosa bars, dwarf gourami slashes, killifish spots, zebra danio stripes, jewel spangles, puffer loops and the rest now draw, with matching fin and tail colours.
- **Small fish:** Stripes and nets follow the voxel rows, so they no longer fall between them on fish three or four rows tall.
- **Morphs:** Platies and mollies with a black accent no longer roll a hot violet tail.
- **Glass and water:** Less grey haze where panes overlap, a softer lamp glare on the underside of the surface in wide views, and the water's own tint behind the plants.
- **CI:** Cleared the 10 GDScript warnings that stopped the v0.2.57 release builds before export.

## v0.2.57 — Holistic visual confirmation

- **Shipped:** All 44 scenario templates captured and regraded; Wave B day/habitat matrices; vessel-preset framing apply; footprint exterior filter; Visual Truth confirmation cluster advanced.
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.57) (macOS / Windows / Linux / Android). Stub: [docs/RELEASE_v0.2.57.md](docs/RELEASE_v0.2.57.md). Steam App 4796460 + App Store Connect build **70**.

## v0.2.56 — Engineering pass

- **Shipped:** World-class 40-item engineering pass: save/leak/concurrency hardening, hot-path cuts, SimGate/AppServices architecture, CI and schema gates. Visual Truth (484/500) from [v0.2.55](docs/RELEASE_v0.2.55.md) remains.
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.56) (macOS / Windows / Linux / Android). Stub: [docs/RELEASE_v0.2.56.md](docs/RELEASE_v0.2.56.md).

- **Correctness:** Null/save clamps, transient hesitation state, glass/boids shader logic, recursive slot delete + backup rotation, atomic secondary I/O, Coral/Motion numerical guards, SimRng/sim-clock determinism.
- **Lifecycle:** RenderingDevice teardown, bounded static material caches, named disconnectable World/LibraryPanel signals, TankFlowField flush, GuardianLlm thread reaping, MindBrainPool mutex sync.
- **Hot paths:** Shared caustic/vibrancy includes, pruned dead uniforms (look contract preserved), Fish/main allocation storms removed, Plant pearling material isolation, World mote merge.
- **Architecture:** SimGate enforced (127 sites), `AppServices` for all autoload access, GuardianLlm↔AIDirector cycle broken via signals, TankConfig split (~1.9k LOC + catalogs/schema), `SpeciesCatalog` 100-key parity, public APIs replacing reflection, `PlantEcology` + `PanelTheme.flat_box`, mega-function strangler carve.
- **CI / Rust / schemas:** Release boot smokes assert exit 0 (incl. Windows), architecture gates + expanded gdlint + `.glsl` compile checks, four `vivarium_serve` security/panic fixes with tests, data-schemas 64-color + missing categories, `render_preview.py` 512×288 from `make_palette.py`.

## Unreleased

- Fish signatures: livebearers, cichlids, tetras, bottom dwellers, and centrepiece oddballs each keep the colour and pattern that names them. Morph palettes carry tail pattern, neon arrangement, and value separation. Females keep their hue. At night tetras pale and cichlids darken.
- Looks: pixel stays the default. Watercolor, ink, gouache, woodblock, stained glass, pastel, storybook, cyanotype, lantern, and oil are selectable in the Rendering panel. Shift+L cycles them.

## v0.2.55 — Visual Truth pass

- **Shipped:** 484 of 500 `VISUAL_TRUTH_500` items. The 16 still open (look sweeps, footprint gate, roster/day/aging captures, blind test, final judgment) are listed in [docs/VISUAL_TRUTH_LEDGER.md](docs/VISUAL_TRUTH_LEDGER.md).
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.55) (macOS / Windows / Linux / Android). Stub: [docs/RELEASE_v0.2.55.md](docs/RELEASE_v0.2.55.md).

- **Water & light:** Caustics and glare follow the live surface; depth fades smoothly instead of in bands; fish and stems bend at the waterline; protein film and bubbles read more like a real tank. Leaves take shadow when fish pass overhead; sun angle, beam warmth, and dusk golden hour track the day; murky water softens shadows instead of contradicting them.
- **Vessel & hardscape:** Trim kits, silicone, glass thickness, and equipment mounts match the vessel you pick. Substrate beds grade naturally; stones and driftwood use carved geology and wood forms instead of flat boxes.
- **Fish, plants & inverts:** Species silhouettes, fins, eyes, and plant leaf shapes are easier to name at a glance; shrimp, snails, and tiny tankmates got the same form pass.
- **Camera & photo mode:** Scenario hero framing, layout elevation, macro limits, photo grids, and near-glass fade make screenshots and reviews look intentional.
- **UI & accessibility:** Panels share one chrome and token set; focus rings, colour-blind checks, and reduced-motion gates keep new cues readable.

## v0.2.54

- **Species shelf:** dozens more playable fish templates (morph colour ways for mollies/platies) plus new habitat presets (livebearer show, mbuna, discus, betta, pea puffer, cory, oscar, hillstream, gar, and restocked classics).
- **Template previews:** menu cards use real captured tank screenshots under `assets/template_previews/`.
- **Start / HUD:** clearer walkthrough, top-bar shelf layout, metric chips that keep their numbers, day-night strip reserved beside the chip row.
- **Swim ↔ music:** dance envelopes, species dance vocab, pose accents on drops/holds; freeze keeps pec/breath/eyes alive.
- **Performance:** sim fast-forward cost closer to live time; off-camera fauna body work skipped.
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.54) (macOS / Windows / Linux / Android). Stub: [docs/RELEASE_v0.2.54.md](docs/RELEASE_v0.2.54.md).

## v0.2.53

- **Smoke suite:** seven regressions since v0.2.38 fixed; GDScript analyzer warnings cleared (zero warnings).
- **Fish mesh / CPU:** tails stay on the body; heads stay square; behaviour restored after the v0.2.50 store build with fish/snail CPU cut for crowded tanks.
- **Mind and felt water:** Mind panel binds through `MindState`; live fish get felt oxygen; voice cooldown no longer freezes when AI is off; dawn latch and spark expression restored.
- **Desktop camera:** NaN guards; review demo path hardened.
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.53) (macOS / Windows / Linux / Android). Stub: [docs/RELEASE_v0.2.53.md](docs/RELEASE_v0.2.53.md).

## v0.2.52

- **Creature motion (phases 0–3):** one stroke clock with travelling-wave body bend; anticipation/follow-through; pose library and timing curves; invertebrate pedal/antenna motion.
- **Crowded-tank GPU skinning:** bone-palette skinning (~14× fauna sync cut on the measured probe); legacy CPU path retained for A/B.
- **Store:** Steam capsule refresh; Android Play notes under `docs/ANDROID_PLAY.md`.
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.52). Stub: [docs/RELEASE_v0.2.52.md](docs/RELEASE_v0.2.52.md).

## v0.2.51

- **Incompressible fluid current** on a worker thread drives plants, bubbles, food, and fish station-keeping.
- **Tank lights its room:** room dims around a lit tank; Tank glow slider; milky multi-glass veil removed.
- **Depth / surface:** haze builds with water column; underside mirror; topside room reflection.
- **Established look:** planted stands, spindle fish profiles, mulm/biofilm on hardscape, gravel-over-soil at the glass, stacked live rock on reef templates.
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.51). Stub: [docs/RELEASE_v0.2.51.md](docs/RELEASE_v0.2.51.md).

## v0.2.50

- **Long-run ecology:** soil deposits survive terrain re-sync; algae follows the lamp; dead clumps return litter; births/succession respect carrying capacity.
- **Quieter first night:** shrimp skip full tank-mind snapshots; mind cadence stretches under population pressure; intro dialogs share one FIFO queue.
- **Silhouette polish:** stepped muzzle, denser tail pigment, shared foliage lighting include.
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.50). Stub: [docs/RELEASE_v0.2.50.md](docs/RELEASE_v0.2.50.md).

## v0.2.41

- **No black bars:** viewport fills non-16:9 desktops (taller/wider room framing).
- Carries drawn nav icons from v0.2.40 for iPad/iPhone.
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.41). Stub: [docs/RELEASE_v0.2.41.md](docs/RELEASE_v0.2.41.md).

## v0.2.40

- **Drawn nav icons:** 12×12 nearest-pixel icons for rail and touch cluster (IBM Plex lacked gear/corners symbols on iPad).
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.40). Stub: [docs/RELEASE_v0.2.40.md](docs/RELEASE_v0.2.40.md).

## v0.2.39

- **Color and light:** planted palette / day-night LUTs / runtime banks agree; gentler fixture wash; shared analytic beam cones.
- **Living habitats and locomotion:** foliage shelters, grazer/snail plant recovery, continuous species-aware locomotion.
- **Performance and retention:** school merges, instance-upload guards, long-session fauna/material reclaim, mind/tending handoffs.
- Pass notes: [archive/passes/](docs/archive/passes/). Stub: [docs/RELEASE_v0.2.39.md](docs/RELEASE_v0.2.39.md).
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.39).

## v0.2.38

- **+ Living tank** starts a populated Quick Garden with automatic feeding and gentle lo-fi defaults.
- **Softer sound / individual life:** filtered hats, musical associations, smoother swim bouts.
- **Reproduction and restore:** seed subclass recovery, coral tip colors, seedling floor height, plant-limit germination.
- **Shelf photos and sheen:** palette-correct shelf captures; stable fish highlights; atomic save workers.
- **Performance microbenchmarks** for music reads, plant queries, chemical totals, neighbour scans; smoke suite green with empty known-failure file.
- Pass notes: [archive/passes/](docs/archive/passes/). Stub: [docs/RELEASE_v0.2.38.md](docs/RELEASE_v0.2.38.md).
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.38).

## v0.2.37

- **Scenario contact sheet:** day fit/close/front for all 18 templates; Holistic #040 ledgered.
- **Iwagumi / long-tank fish flash fixed:** aquarium MeshInstance fauna LOD never distance-culls; silver flank flash and MultiMesh irid turn flash gated to metallic fauna.
- **Camera polish:** usable-region framing with side panels, stand cap in hero view, less snap/orbit chatter, vessel-scaled input speeds, swim-corridor composition measure.
- **Fish motion:** one water-column depth contract; emergency interrupts; body/speed-bounded turns; swim-linked fin effort; softer school speed matching; reachable pecks.
- **Plants / ecology:** unified plant + floater biomass budget; Valli tip variation; form-aware far foliage LOD; food-web meal trace; snail corner continuity.
- **Stone-garden grading:** sparse Iwagumi no longer fails mid/upper band fills.
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.37) (macOS / Windows / Linux / Android).

## v0.2.36

- **Real-tank look:** lit tanks no longer dimmed with the room; the rear backlight actually lights the tank; lamp-coloured haze; pink grow-LED tint.
- **Plants:** narrow, upright, many-bladed vallisneria with per-blade colour, working leaf transmission, aufwuchs fuzz, torn tips; hair-algae mounds; no lily-pad rods in the jungle presets.
- **Water:** total-internal-reflection mirror under the surface; frogbit / water lettuce root curtains; film, trapped bubbles, light-catching motes.
- **Fish:** readable vivid colour; new endler, rummy-nose, ember tetra; guppy dimorphism; species depth bands, individual pacing and darts, livebearer display, pecking.
- **Hex Jungle** scenario (glass cloche, red ramshorns, mystery snail).
- **Bigger tanks:** every template ~1.25x; stocking and plants scale with volume; camera fits the tank; Compact/Standard/Large/Grand chooser.
- **Light move mode fixed:** the beam no longer changes on touch and the lamp no longer flies off.
- **UI pass:** one region layout (no overlapping panels), one header-x close on every panel, actions-only footers, shared scroll/style; water-chemistry popup and Help-Escape fixed.
- **Saves:** captures can no longer delete a save slot's state.
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.36) (macOS / Windows / Linux / Android).

## v0.2.35

- **Light shaping:** fixture cone on every surface; bar lights as segments; directional key (Render → Light shaping).
- **Palette lock:** final nearest-palette snap after post — ~39 colours out of a 48 ramp, not 15k+.
- **Occluder shadows:** fish / plants / hardscape cast on each other with contact hardening.
- **Depth legibility:** visible water-column extinction without cyan wash (Render → Depth).
- **Night restage:** room darkens on the clock; tank becomes the light source.
- **Subject framing:** follow zooms to the creature, restores your shot on exit.
- **Care feedback:** water change / filter rinse bursts at the action site.
- **Duotone themes,** render-panel tab split, readable footer labels, coalesced notifications, toast dismiss + dock.
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.35) (macOS / Windows / Linux / Android).

## v0.2.34

- **Driftwood forms:** log / branch / spider / stump climb into the water column (`driftwood_form.gd`) instead of one floor arc.
- **Settings:** wood form override or auto-from-preset; plant establish polish.
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.34) (macOS / Windows / Linux / Android).

## v0.2.33

- **Music reactivity:** ambient bed filter/timbre follows tank health (`music_reactivity.gd`) — muffled when struggling, open when thriving.
- **Ambient gain staging:** drum/synth/air bus trims so the bed sits near -30 dBFS RMS instead of disappearing under UI.
- **HUD layout:** stats bar left edge follows menu cluster width (`hud_layout.gd`) — survives translation / UI scale.
- **Visual polish:** foliage MultiMesh sway, caustics and water shader refinements.
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.33) (macOS / Windows / Linux / Android).

## v0.2.32

- **Adopt arrivals:** free in-game hatchery panel (`adopt_panel.gd`) — no IAP / shop language.
- **Gooseneck lamp:** clamp stays on the rim; neck bends when you drag the head.
- **Fish growth:** continuous size curve from newborn → adult (`fish_growth.gd`).
- **Steamworks:** achievements / stats / cloud / rich-presence contract + partner manifest docs.
- **Settings curation:** state vs settings vs internal knobs separated (`config_curation.gd`).
- **i18n scaffold:** localization module + English string table.
- **World / tank:** footprint probes, lighting rig + light gizmo, snail shell polish, chemistry oracle ADR.
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.32) (macOS / Windows / Linux / Android).

## v0.2.31

- **Plant Systems 50:** foliage caustics, canopy blob shadows, spatial gusts, desync leaf sway, golden-hour rim, senescence batching, flowering tip stability.
- **Fish alive:** body-first fear/habit kits (`fish_alive.gd`) — readable motion before LLM voice.
- **Comms inbox:** toast policy, quiet mute, death window, kind filters (`comms_inbox.gd`).
- **Spawn settle:** new fish ease into position instead of hard teleports.
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.31) (macOS / Windows / Linux / Android).

## v0.2.30

- **Frame budget follows the fps cap.** `PerfGovernor` measured every frame
  against a hardcoded 16.6 ms. Mobile ships `fps_cap = 30`, so a device hitting
  its target exactly read as a 100% budget overrun: `budget_pressure` pinned at
  1.0, MindLOD demoted every fish to its lowest cognition tier, and the adaptive
  scaler ratcheted shader cost to maximum — permanently, on healthy hardware.
  The budget now tracks `Engine.max_fps`, and the adaptive resolution target is
  clamped to the cap so it cannot chase a frame rate the cap forbids.
- **Safe-area insets (`scripts/safe_area.gd`).** Only `mobile_hud.gd` knew about
  notches; the stats bar, menu cluster, footer, right rail and side panels all
  laid out against the raw viewport and slid under the cutout / home indicator.
  One shared module now feeds every edge, and the footer re-lays on rotation.
- **Physically-sized touch targets.** Rail and HUD buttons were 48 render pixels
  on a 1536-wide viewport — about 27 pt once stretched onto a phone, well under
  the 44 pt floor. `PanelTheme.min_touch_px()` converts a ~7 mm finger into
  viewport pixels for the actual screen; the rail widens to match.
- **First-launch render budget** seeded from the detected `device_tier` instead
  of booting every handheld at the desktop default and stuttering down.
- **Generative coats:** four new heritable flank motifs — rosette, chevron,
  countershaded ramp, and a hash-scattered constellation speckle that gives each
  individual its own star-map. Reachable from breeding, the reef/store rolls and
  the creature creator.
- **Per-individual asymmetry:** pectorals, eye catchlight and an occasional
  healed caudal nick deviate per fish, deterministically, so a shoal stops
  reading as one mesh repeated.
- **Panel motion:** side panels fade and settle instead of popping, with
  `PanelTheme.is_panel_open()` so a second Escape can't re-open a closing panel.
  Reduced motion collapses it to instant.
- **Hot-path allocations:** `PerfGovernor.record_frame()` no longer allocates or
  sorts every frame; ~90 per-frame `"/root/TankConfig"` path resolutions in
  `main.gd`, `fish.gd`, `sim_driver.gd` and `accessibility_runtime.gd` are
  memoised.
- **Steam client icon:** added `steam/store/assets/icons/clienticon.ico` (16–256 px,
  multi-resolution). The exported Windows `.exe` and macOS `.app` already carried
  the game icon, but Linux ELF binaries carry none and Steamworks' *Client Icon*
  field rejects PNG — so the only icon Steam had was a placeholder. The asset
  generator now emits the `.ico`, the uploader globs `.ico` as well as `.png`,
  and `STEAMWORKS.md` documents the (manual, publish-gated) upload step.
- **GDScript warnings cleared:** 43 `const X = preload(...)` declarations that
  shadowed a global `class_name` (`TankFidelityRuntime`, `PerfGovernor`,
  `MindContext`, …) removed — the global already binds the identifier, so the
  const only produced SHADOWED_GLOBAL_IDENTIFIER. Also fixed the remaining
  shadowed locals (`show` vs `Node3D.show()`, `size` vs `Control.size`, a
  parameter shadowing `SafeArea.insets()`), unused parameters/locals, and made
  the deliberate integer divisions explicit.
- **Generative plants:** real phyllotaxis (golden-angle spiral, distichous,
  decussate, whorled) replaces the two-plane `% 2` leaf alternation, with a
  per-individual phase so a bed of one species no longer lines up leaf-for-leaf
  and each stem leans its own way. Leaves now record the conditions they grew
  in — shade leaves are larger and held flatter, the biggest leaves sit
  mid-stem, and each blade twists part-way toward the lamp. Arrangement is
  heritable, re-derives on a leaf-form mutation, and has a rare architecture
  sport. Offspring also get their own asymmetry seed (they used to inherit the
  parent's verbatim and grow as clones).
- **Epiphytes grow sideways:** rhizomes creep one segment along their host
  every third growth node instead of stacking leaves in place, and
  scatter-spawned epiphytes finally attach to driftwood/rock — that placement
  rule existed but only ran on the library-spawn path, so moss and java fern
  spawned on open sand.
- **Snail shells dissolve in soft water.** KH and pH were simulated and unread;
  now they erode shells apex-first — chalky, then pitted, then holed — at a rate
  set by the heritable `shell_thickness` (derived per shell shape, so trochus
  outlasts ramshorn). Damage is near one-way: good water lets a snail
  re-deposit, but the scar caps the recovery. Eroded snails will not breed, and
  a story-log line tells the player why their snails went white.
- **The carbonate loop closes.** Shells now *draw* carbonate
  (`WaterChemistry.draw_carbonate`) in proportion to size, so a heavy colony
  softens its own tank, the crash erodes those shells, and the population
  self-limits instead of growing without a brake.
- **Snails aggregate on food** — with nothing to eat they follow a neighbour
  that is mid-rasp, which piles them onto a wafer the way real snails do.
- **Trackpad zoom rebuilt.** Wheel/trackpad/pinch now feed one log-zoom budget
  drained at a bounded rate. The old code switched between three different step
  formulas inside a single flick (12% → 4.7% → 0.85% per event), which is why it
  felt jumpy and hit the clamp instantly. Zoom is also cursor-anchored now.
- **Water actually behaves like water.** Added per-channel Beer–Lambert
  extinction to every in-tank surface (`apply_water_column` in
  `palette_tint.gdshaderinc`): light loses red first, so depth and distance
  desaturate toward the water's own colour. That single change gives the tank
  atmospheric perspective — near fish read warm and close, the back wall
  recedes — and it makes planted tanks read *green* instead of tan, because the
  red the plants were reflecting is exactly what the water eats. Tannins invert
  the curve to amber (blackwater); turbidity adds broadband haze so a murky tank
  reads milky rather than dark. Exposed as **Render → Water depth colour**.
- **Trackpad two-finger scroll works.** Godot's macOS backend routes a precise
  scrolling device to `InputEventPanGesture`, not to wheel buttons, and nothing
  consumed it — which is why two fingers up/down did nothing on a MacBook while
  the same motion on a mouse zoomed. Now: vertical = zoom, horizontal = orbit
  yaw, Shift + two fingers = pan.
- **Shift + drag pans.** It was already wired as a pan modifier but could never
  fire: Shift + press startled the fish and set `_suppress_drag_until_release`,
  killing the drag before it started. The startle now fires on *release* and
  only if the pointer stayed inside the deadzone, so Shift + drag pans and
  Shift + click still startles.
- **Fixed the smoke runner hanging.** Four *helper* files were named `smoke_*`
  (`smoke_aquascape_stub`, `smoke_aquascape_ui_host`, `smoke_night_watch_stub`,
  `smoke_sim_stub`), so `run_smokes.sh` / `smoke_runner.gd` executed them as
  smokes; with no `SceneTree` MainLoop each booted the whole game and never
  exited. Renamed to `*_test_stub` / `*_test_ui_host`, taking the suite from
  five hangs to one (the `tank_balance` soak).
- **New smokes:** `smoke_frame_budget`, `smoke_mobile_chrome`,
  `smoke_panel_motion`, `smoke_fauna_patterns`, `smoke_plant_architecture`,
  `smoke_snail_shell`, `smoke_water_column`.
- **Docs:** `CONTRIBUTING.md`, `docs/INDEX.md`, `docs/ENGINEERING_CREED.md`.
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.30) (macOS / Windows / Linux / Android).

## v0.2.29

- **Real-tank fidelity:** Stratified substrate at the glass, valli surface-lie, green dust + graze tracks, turbidity, floater mat, gooseneck LED, airline, counter mirror; reference scenarios `snail_bar` / `valli_jungle` / `counter_nano`.
- **Lived-in tank:** Translucent pond shells, hair on old leaves, empty-shell trough, backlight jungle preset, scum line, equipment-in-frame toggle.
- **HUD:** Clear gutters so feed/speed and creature card/rail stop overlapping; shorter feed chips.
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.29) (macOS / Windows / Linux / Android).

## v0.2.28

- **macOS Metal:** Force MSAA Off, skip screen-texture water/glass (black-slab fix), safe MultiMesh uploads, skip GPU boids.
- **Look polish:** Soft waterline, warmer room lamp, softer god rays, dusk dither ease, display FXAA/deband, **Mac Safe** render preset.
- **Icons:** Wire `res://icon.png` into macOS/Windows/web/Android export presets (no more Godot robot in Steam).
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.28) (macOS / Windows / Linux / Android).

## v0.2.26

- **Scenario balance:** Iwagumi gets a discreet sponge filter so dawn O2 holds; pico reef uses new `nano_reef` preset (3 fish, not 16).
- **Established tanks:** Founding plants mature to 70–100% height on cold start — real biofilter biomass from frame one.
- **Ambient audio:** Richer layered bed synthesis and music-context sync.
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.26) (macOS / Windows / Linux / Android).

## v0.2.25

- **macOS:** Disable volumetric fog on Metal (fence-timeout fix); shader-based light beams.
- **Spawn:** Body-radius-aware fish placement; chemistry visuals flush on load.
- **Keeper UI:** Feed dock status, time-pause stack, governor-driven shader tier steps.
- **Atmosphere:** Filter-jet flow lanes, foliage shimmer, room lighting sync.
- **Docs:** README status table + new gameplay screenshots.
- Binaries: [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.25) (macOS / Windows / Linux / Android).

## v0.2.24

- **Performance:** `mind_kernel` unified tick, perf governor, GPU boids, batched fauna/waste, potato shader tier.
- **Soul / spark:** Three-pass soul mind, fish spark behavior + expression, ΔG felt-self curves.
- **Visual:** Eight biome palettes with per-band shader globals.
- **macOS:** Developer ID signed + notarized release pipeline in CI.
- See [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.24).

## v0.2.23

- **Cognition:** Active inference, GRU-lite world model, inter-fish signal bus, emotional contagion, sentience eval harness.
- **UI:** Panel focus stacking, keeper input vs notification toast layout.
- See [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.23).

## v0.2.22

Keeper care loop, Guardian advisor, aquascaping craft, pond view. See
[GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.22).

## Earlier

See [releases](https://github.com/mhsenkow/SimFish/releases) for v0.2.x history.

> **Note:** This file is maintained manually for now. Automated assembly from idea-doc
> checkmarks is tracked in SYSTEMIC_IMPROVEMENTS #61.
