extends RefCounted

# class_name intentionally omitted — every caller preloads via
# `const RealSpeciesLibrary = preload(...)`. Keeping a class_name on top
# would fire "constant shadows global class" warnings in the editor.

# Curated catalog of real-world aquarium plants with parameter presets that
# drive Plant.init() to reproduce each species visually + behaviorally.
#
# Each entry is the union of:
#   - identification: id, common_name, latin_name, category, role
#   - care metadata: light, co2, substrate, difficulty, origin
#   - description text shown in the library panel
#   - genome: the Plant.init() params (leaf_form, ramp, growth_rate, etc.)
#
# Used by:
#   - library_panel.gd "Species" tab to render the catalog
#   - world.gd spawn helpers to instantiate a real-species plant by id
#   - species_library.gd match_real_species() to label emergent plants
#     that drift close to one of these genomes ("Looks like Anubias barteri")
#
# Color ramps are 6 entries (light->shade) sampled from real photo references
# of each species. We tune for "reads as this plant at a glance" — pixel-
# perfect matching isn't the goal; recognition + variety is.


# Category id -> human label. Library panel uses this to group entries.
const CATEGORIES: Dictionary = {
	"anubias":    "Anubias",
	"buce":       "Bucephalandra",
	"crypt":      "Cryptocoryne",
	"stem":       "Stem Plants",
	"carpet":     "Carpets",
	"moss":       "Mosses",
	"fern":       "Ferns",
	"sword":      "Echinodorus (Swords)",
	"floating":   "Floating Plants",
	"specialty":  "Specialty",
}


# Short color helper — the table below uses these so it stays readable.
static func _c(r: int, g: int, b: int) -> Color:
	return Color8(r, g, b)


# Master catalog. Each entry: {
#   id, common_name, latin_name, category, role, origin,
#   light: "low"|"med"|"high", co2: "no"|"opt"|"yes",
#   substrate: "yes"|"epi"|"surface", difficulty: "easy"|"med"|"hard",
#   description: short paragraph,
#   genome: { max_height, growth_rate, sway_amplitude, leaf_form, leaf_length,
#             leaf_size_mult, is_epiphyte, is_carpet, whorled_leaves,
#             variegation, quilted, wavy_edges, iridescence,
#             red_potential, co2_demand, melt_susceptibility, has_plantlets,
#             growth_habit, phyllotaxis, whorl_count, repro_mode, auxin_dominance,
#             internode_len, ramp_override }
# }
static func entries() -> Array:
	return [
		# ─── ANUBIAS (rhizome epiphytes, slow, low light, no CO2) ────────────
		{
			"id": "anubias_barteri",
			"common_name": "Anubias barteri",
			"latin_name": "Anubias barteri",
			"category": "anubias",
			"role": "Epiphyte / Midground",
			"origin": "West Africa",
			"light": "low", "co2": "no", "substrate": "epi", "difficulty": "easy",
			"description": "Classic broad-spade anubias. Thick waxy dark green leaves on a horizontal rhizome attached to wood or rock. The most forgiving aquarium plant — survives anything except buried rhizomes.",
			"genome": {
				"growth_habit": "epiphyte",
				"repro_mode": "rhizome", "repro_mode_secondary": "seed",
				"leaf_form": "oval", "max_height": 8, "leaf_length": 5,
				"leaf_size_mult": 1.45, "leaf_thickness": 0.95, "growth_rate": 0.06,
				"is_epiphyte": true, "sway_amplitude": 0.18,
				"quilted": true,
				"succession_stage": 0.85, "disturbance_affinity": 0.15,
				"red_potential": 0.0, "co2_demand": 0.1,
				"ramp_override": [
					_c(18, 42, 22), _c(28, 60, 32), _c(40, 86, 44),
					_c(56, 112, 58), _c(78, 138, 76), _c(102, 162, 90),
				],
			},
		},
		{
			"id": "anubias_nana",
			"common_name": "Anubias nana",
			"latin_name": "Anubias barteri var. nana",
			"category": "anubias",
			"role": "Epiphyte / Midground",
			"origin": "West Africa",
			"light": "low", "co2": "no", "substrate": "epi", "difficulty": "easy",
			"description": "Smaller-leafed sibling of barteri. The workhorse epiphyte for mid-to-foreground attachment — small enough to fit on driftwood crooks and rock crevices.",
			"genome": {
				"growth_habit": "epiphyte",
				"repro_mode": "rhizome", "repro_mode_secondary": "seed",
				"leaf_form": "oval", "max_height": 4, "leaf_length": 3,
				"leaf_size_mult": 0.95, "growth_rate": 0.06,
				"is_epiphyte": true, "sway_amplitude": 0.16,
				"ramp_override": [
					_c(20, 46, 24), _c(30, 64, 34), _c(46, 92, 50),
					_c(62, 120, 64), _c(82, 145, 80), _c(108, 168, 96),
				],
			},
		},
		{
			"id": "anubias_petite",
			"common_name": "Anubias nana 'Petite'",
			"latin_name": "Anubias barteri var. nana 'Petite'",
			"category": "anubias",
			"role": "Foreground Epiphyte",
			"origin": "West Africa",
			"light": "low", "co2": "no", "substrate": "epi", "difficulty": "easy",
			"description": "Miniature anubias with thumbnail-sized leaves. Foreground epiphyte — small enough to dot across hardscape like sculpture.",
			"genome": {
				"growth_habit": "epiphyte",
				"repro_mode": "rhizome", "repro_mode_secondary": "seed",
				"leaf_form": "oval", "max_height": 3, "leaf_length": 2,
				"leaf_size_mult": 0.38, "growth_rate": 0.05,
				"is_epiphyte": true, "sway_amplitude": 0.14,
				"ramp_override": [
					_c(22, 50, 26), _c(32, 68, 36), _c(48, 96, 52),
					_c(66, 124, 68), _c(86, 150, 84), _c(112, 172, 98),
				],
			},
		},
		{
			"id": "anubias_coffeefolia",
			"common_name": "Anubias 'Coffeefolia'",
			"latin_name": "Anubias barteri 'Coffeefolia'",
			"category": "anubias",
			"role": "Epiphyte / Midground",
			"origin": "West Africa",
			"light": "low", "co2": "no", "substrate": "epi", "difficulty": "easy",
			"description": "Distinctive bullate (hammered) leaf texture with bronze-to-coffee new growth that matures to green. The quilted surface is the visual signature.",
			"genome": {
				"growth_habit": "epiphyte",
				"repro_mode": "rhizome", "repro_mode_secondary": "seed",
				"leaf_form": "spade", "max_height": 7, "leaf_length": 4,
				"leaf_size_mult": 1.0, "growth_rate": 0.05,
				"is_epiphyte": true, "sway_amplitude": 0.16,
				"quilted": true, "red_potential": 0.62,
				"ramp_override": [
					_c(28, 48, 26), _c(40, 62, 32), _c(62, 72, 36),
					_c(96, 64, 32), _c(128, 72, 36), _c(150, 78, 40),
				],
			},
		},
		{
			"id": "anubias_stardust",
			"common_name": "Anubias 'Stardust'",
			"latin_name": "Anubias barteri 'Stardust'",
			"category": "anubias",
			"role": "Accent Epiphyte",
			"origin": "Cultivar",
			"light": "low", "co2": "no", "substrate": "epi", "difficulty": "med",
			"description": "Variegated cultivar with white speckles dusted across the dark green leaves. Slow grower; the variegation stabilizes with maturity.",
			"genome": {
				"growth_habit": "epiphyte",
				"repro_mode": "rhizome", "repro_mode_secondary": "seed",
				"leaf_form": "spade", "max_height": 4, "leaf_length": 3,
				"leaf_size_mult": 0.7, "growth_rate": 0.04,
				"is_epiphyte": true, "variegation": 0.7, "sway_amplitude": 0.14,
				"ramp_override": [
					_c(12, 28, 16), _c(18, 36, 20), _c(28, 48, 28),
					_c(36, 58, 34), _c(48, 70, 42), _c(62, 84, 50),
				],
			},
		},

		# ─── BUCEPHALANDRA (rhizome epiphytes, iridescent) ───────────────────
		{
			"id": "buce_kedagang",
			"common_name": "Bucephalandra 'Kedagang'",
			"latin_name": "Bucephalandra sp. 'Kedagang'",
			"category": "buce",
			"role": "Epiphyte / Foreground Accent",
			"origin": "Borneo",
			"light": "low", "co2": "opt", "substrate": "epi", "difficulty": "easy",
			"description": "Long, slightly wavy dark-green leaves with subtle iridescent sheen. Iconic buce — the one most hobbyists meet first. White root hairs visible on rhizome.",
			"genome": {
				"growth_habit": "epiphyte",
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"leaf_form": "lance", "max_height": 5, "leaf_length": 5,
				"leaf_size_mult": 0.7, "growth_rate": 0.05,
				"is_epiphyte": true, "wavy_edges": true, "iridescence": 0.85,
				"red_potential": 0.15, "sway_amplitude": 0.18,
				"ramp_override": [
					_c(16, 32, 22), _c(26, 50, 32), _c(40, 76, 44),
					_c(58, 108, 60), _c(80, 138, 82), _c(108, 162, 102),
				],
			},
		},
		{
			"id": "buce_brownie_ghost",
			"common_name": "Bucephalandra 'Brownie Ghost'",
			"latin_name": "Bucephalandra sp. 'Brownie Ghost'",
			"category": "buce",
			"role": "Epiphyte / Foreground Accent",
			"origin": "Borneo",
			"light": "low", "co2": "opt", "substrate": "epi", "difficulty": "med",
			"description": "Small elongated leaves in deep brown-green that ghost toward purple-iridescent under good light. Slow, compact, premium.",
			"genome": {
				"growth_habit": "epiphyte",
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"leaf_form": "lance", "max_height": 4, "leaf_length": 3,
				"leaf_size_mult": 0.75, "growth_rate": 0.04,
				"is_epiphyte": true, "iridescence": 0.45,
				"red_potential": 0.8, "sway_amplitude": 0.14,
				"ramp_override": [
					_c(92, 58, 48), _c(140, 96, 88), _c(176, 140, 132),
					_c(210, 180, 176), _c(232, 214, 210), _c(246, 240, 236),
				],
			},
		},
		{
			"id": "buce_wavy_green",
			"common_name": "Bucephalandra 'Wavy Green'",
			"latin_name": "Bucephalandra sp. 'Wavy Green'",
			"category": "buce",
			"role": "Epiphyte / Midground Accent",
			"origin": "Borneo",
			"light": "low", "co2": "opt", "substrate": "epi", "difficulty": "easy",
			"description": "Ruffled emerald margins — the wave is in the leaf edge itself, not the sway. Reads as movement even in still water.",
			"genome": {
				"growth_habit": "epiphyte",
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"leaf_form": "lance", "max_height": 5, "leaf_length": 4,
				"leaf_size_mult": 1.0, "growth_rate": 0.05,
				"is_epiphyte": true, "wavy_edges": true, "iridescence": 0.12,
				"sway_amplitude": 0.20,
				"ramp_override": [
					_c(40, 120, 48), _c(56, 150, 58), _c(72, 176, 70),
					_c(96, 198, 86), _c(140, 220, 110), _c(176, 236, 140),
				],
			},
		},
		{
			"id": "buce_theia",
			"common_name": "Bucephalandra 'Theia'",
			"latin_name": "Bucephalandra sp. 'Theia'",
			"category": "buce",
			"role": "Accent Epiphyte",
			"origin": "Borneo",
			"light": "low", "co2": "opt", "substrate": "epi", "difficulty": "med",
			"description": "Deep purple-iridescent flat oval leaves. The most dramatic color shift under high light — looks black at angles, electric purple head-on.",
			"genome": {
				"growth_habit": "epiphyte",
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"leaf_form": "oval", "max_height": 3, "leaf_length": 2,
				"leaf_size_mult": 0.5, "growth_rate": 0.04,
				"is_epiphyte": true, "variegation": 0.45, "iridescence": 0.55,
				"red_potential": 0.55, "sway_amplitude": 0.14,
				"ramp_override": [
					_c(36, 18, 38), _c(52, 28, 56), _c(64, 46, 76),
					_c(76, 70, 96), _c(94, 100, 122), _c(120, 132, 148),
				],
			},
		},

		# ─── CRYPTOCORYNE (substrate rosettes with runners) ─────────────────
		{
			"id": "crypt_wendtii_green",
			"common_name": "Cryptocoryne wendtii (Green)",
			"latin_name": "Cryptocoryne wendtii 'green'",
			"category": "crypt",
			"role": "Midground rosette",
			"origin": "Sri Lanka",
			"light": "low", "co2": "no", "substrate": "yes", "difficulty": "easy",
			"description": "Ruffled lance leaves emerging from a basal crown. Spreads slowly via runners. Famous for 'melt' — drops all leaves when relocated, regrows from roots over days.",
			"genome": {
				"growth_habit": "rosette",
				"internode_len": 0.05,
				"phyllotaxis": "spiral",
				"leaf_form": "lance", "max_height": 6, "leaf_length": 5,
				"leaf_size_mult": 1.15, "growth_rate": 0.10,
				"wavy_edges": true, "melt_susceptibility": 0.7,
				"juvenile_leaf_form": "oval", "adult_leaf_form": "lance",
				"heteroblasty_node": 2, "emersed_leaf_form": "oval",
				"sway_amplitude": 0.22,
				"succession_stage": 0.80, "disturbance_affinity": 0.20,
				"ramp_override": [
					_c(22, 48, 26), _c(34, 70, 36), _c(52, 100, 52),
					_c(76, 132, 74), _c(102, 156, 96), _c(130, 180, 116),
				],
			},
		},
		{
			"id": "crypt_wendtii_brown",
			"common_name": "Cryptocoryne wendtii (Brown)",
			"latin_name": "Cryptocoryne wendtii 'brown'",
			"category": "crypt",
			"role": "Midground rosette",
			"origin": "Sri Lanka",
			"light": "low", "co2": "no", "substrate": "yes", "difficulty": "easy",
			"description": "Bronze-brown wavy lance leaves. The most popular wendtii variant — new growth comes in distinctly red-brown before maturing.",
			"genome": {
				"growth_habit": "rosette",
				"internode_len": 0.05,
				"phyllotaxis": "spiral",
				"leaf_form": "lance", "max_height": 8, "leaf_length": 5,
				"leaf_size_mult": 1.0, "growth_rate": 0.10,
				"wavy_edges": true, "quilted": true, "melt_susceptibility": 0.7,
				"juvenile_leaf_form": "oval", "adult_leaf_form": "lance",
				"heteroblasty_node": 2, "emersed_leaf_form": "oval",
				"red_potential": 0.4, "sway_amplitude": 0.22,
				"underside_tone": [0.55, 0.16, 0.12],
				"ramp_override": [
					_c(38, 24, 18), _c(60, 42, 28), _c(82, 66, 40),
					_c(96, 96, 58), _c(118, 130, 84), _c(150, 162, 110),
				],
			},
		},
		{
			"id": "crypt_parva",
			"common_name": "Cryptocoryne parva",
			"latin_name": "Cryptocoryne parva",
			"category": "crypt",
			"role": "Foreground rosette",
			"origin": "Sri Lanka",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "med",
			"description": "True dwarf crypt — 2 inches max. Tiny grass-like rosettes that spread slowly into a foreground mat. The only crypt small enough for true foreground use.",
			"genome": {
				"growth_habit": "rosette",
				"internode_len": 0.05,
				"phyllotaxis": "spiral",
				"leaf_form": "needle", "max_height": 3, "leaf_length": 2,
				"leaf_size_mult": 0.42, "growth_rate": 0.08,
				"melt_susceptibility": 0.5,
				"juvenile_leaf_form": "round", "adult_leaf_form": "needle",
				"heteroblasty_node": 2, "emersed_leaf_form": "needle",
				"sway_amplitude": 0.16,
				"ramp_override": [
					_c(24, 56, 28), _c(38, 80, 40), _c(58, 110, 56),
					_c(82, 140, 76), _c(108, 162, 96), _c(134, 184, 116),
				],
			},
		},
		{
			"id": "crypt_spiralis",
			"common_name": "Cryptocoryne spiralis",
			"latin_name": "Cryptocoryne spiralis",
			"category": "crypt",
			"role": "Background rosette",
			"origin": "India",
			"light": "low", "co2": "no", "substrate": "yes", "difficulty": "easy",
			"description": "Long twisted ribbon leaves spiral upward from a single crown. Background statement plant; reads as 'spiral grass' from any angle.",
			"genome": {
				"growth_habit": "rosette",
				"internode_len": 0.05,
				"phyllotaxis": "distichous",
				"leaf_form": "ribbon", "max_height": 20, "leaf_length": 14,
				"leaf_size_mult": 0.85, "growth_rate": 0.13,
				"melt_susceptibility": 0.6,
				"juvenile_leaf_form": "lance", "adult_leaf_form": "ribbon",
				"heteroblasty_node": 3, "emersed_leaf_form": "ribbon",
				"sway_amplitude": 0.36,
				"wavy_edges": true,
				"ramp_override": [
					_c(28, 48, 22), _c(40, 76, 32), _c(60, 108, 50),
					_c(84, 138, 72), _c(108, 162, 90), _c(134, 184, 110),
				],
			},
		},

		# ─── STEM PLANTS (vertical, branching, the red ones) ────────────────
		{
			"id": "rotala_rotundifolia",
			"common_name": "Rotala rotundifolia",
			"latin_name": "Rotala rotundifolia",
			"category": "stem",
			"role": "Background stem",
			"origin": "Southeast Asia",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "easy",
			"description": "Narrow needle leaves in whorls along a branching stem. Green at low light, blushes orange-pink at the tips under high light + CO2.",
			"genome": {
				"growth_habit": "erect",
				"whorl_count": 3,
				"auxin_dominance": 0.60,
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "whorled", "whorled_leaves": true,
				"leaf_form": "lance", "max_height": 18, "leaf_length": 2,
				"leaf_size_mult": 0.46, "growth_rate": 0.20, "red_potential": 0.7,
				"co2_demand": 0.5, "sway_amplitude": 0.30,
				"iridescence": 0.12,
				"juvenile_leaf_form": "needle", "adult_leaf_form": "lance",
				"heteroblasty_node": 2, "emersed_leaf_form": "round",
				"succession_stage": 0.15, "disturbance_affinity": 0.85,
				"ramp_override": [
					_c(22, 58, 26), _c(40, 88, 42), _c(78, 124, 64),
					_c(132, 138, 78), _c(176, 130, 80), _c(208, 122, 92),
				],
			},
		},
		{
			"id": "rotala_hra",
			"common_name": "Rotala 'H'ra'",
			"latin_name": "Rotala rotundifolia 'H'ra'",
			"category": "stem",
			"role": "Background stem",
			"origin": "Vietnam",
			"light": "high", "co2": "yes", "substrate": "yes", "difficulty": "med",
			"description": "Intense orange-red whorls under strong light + CO2 + lean N. The standard 'fire' stem in aquascaping competitions.",
			"genome": {
				"growth_habit": "erect",
				"whorl_count": 3,
				"auxin_dominance": 0.70,
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "whorled", "whorled_leaves": true,
				"leaf_form": "lance", "max_height": 16, "leaf_length": 2,
				"leaf_size_mult": 0.4, "growth_rate": 0.24, "red_potential": 1.0,
				"co2_demand": 0.85, "sway_amplitude": 0.32,
				"juvenile_leaf_form": "needle", "adult_leaf_form": "lance",
				"heteroblasty_node": 2, "emersed_leaf_form": "round",
				"ramp_override": [
					_c(120, 28, 12), _c(150, 36, 14), _c(176, 42, 16),
					_c(196, 48, 16), _c(214, 56, 18), _c(228, 64, 20),
				],
			},
		},
		{
			"id": "rotala_macrandra",
			"common_name": "Rotala macrandra",
			"latin_name": "Rotala macrandra",
			"category": "stem",
			"role": "Background stem",
			"origin": "India",
			"light": "high", "co2": "yes", "substrate": "yes", "difficulty": "hard",
			"description": "The deepest blood-red in the planted hobby. Broad oval whorls. Demanding — needs strong light, dosing, CO2. Melts if conditions slip.",
			"genome": {
				"growth_habit": "erect",
				"whorl_count": 4,
				"auxin_dominance": 0.65,
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "whorled", "whorled_leaves": true,
				"leaf_form": "oval", "max_height": 16, "leaf_length": 4,
				"leaf_size_mult": 1.25, "leaf_thickness": 0.22, "growth_rate": 0.18, "wavy_edges": true, "red_potential": 1.0,
				"co2_demand": 0.95, "melt_susceptibility": 0.5,
				"sway_amplitude": 0.28,
				"juvenile_leaf_form": "oval", "adult_leaf_form": "oval",
				"heteroblasty_node": 2, "emersed_leaf_form": "spade",
				"ramp_override": [
					_c(110, 8, 16), _c(140, 10, 18), _c(168, 12, 20),
					_c(190, 14, 22), _c(210, 16, 24), _c(226, 18, 28),
				],
			},
		},
		{
			"id": "ludwigia_repens",
			"common_name": "Ludwigia repens",
			"latin_name": "Ludwigia repens",
			"category": "stem",
			"role": "Background stem",
			"origin": "North + Central America",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "easy",
			"description": "Oval leaves with copper-red undersides. Easier than Rotala; reds reliably under medium light. Topside green, flips copper on every leaf.",
			"genome": {
				"growth_habit": "erect",
				"auxin_dominance": 0.50,
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "decussate",
				"leaf_form": "oval", "max_height": 18, "leaf_length": 4,
				"leaf_size_mult": 1.0, "growth_rate": 0.20,
				"red_potential": 0.7, "co2_demand": 0.5,
				"underside_tone": _c(176, 36, 28),
				"sway_amplitude": 0.32,
				"juvenile_leaf_form": "oval", "adult_leaf_form": "oval",
				"heteroblasty_node": 2, "emersed_leaf_form": "spade",
				"ramp_override": [
					_c(48, 72, 28), _c(62, 88, 34), _c(78, 104, 40),
					_c(92, 112, 44), _c(108, 122, 48), _c(124, 132, 52),
				],
			},
		},
		{
			"id": "ludwigia_super_red",
			"common_name": "Ludwigia 'Super Red'",
			"latin_name": "Ludwigia natans 'Super Red'",
			"category": "stem",
			"role": "Background stem",
			"origin": "Cultivar",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "easy",
			"description": "Solid red leaves even at moderate light — the most beginner-friendly red plant. Small rounded leaves on slim stems.",
			"genome": {
				"growth_habit": "erect",
				"auxin_dominance": 0.50,
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "decussate",
				"leaf_form": "oval", "max_height": 16, "leaf_length": 3,
				"leaf_size_mult": 0.85, "growth_rate": 0.18,
				"red_potential": 0.9, "co2_demand": 0.4,
				"sway_amplitude": 0.30,
				"juvenile_leaf_form": "oval", "adult_leaf_form": "oval",
				"heteroblasty_node": 2, "emersed_leaf_form": "round",
				"ramp_override": [
					_c(140, 16, 18), _c(156, 18, 20), _c(168, 20, 22),
					_c(180, 22, 24), _c(190, 24, 26), _c(200, 28, 30),
				],
			},
		},
		{
			"id": "alternanthera_reineckii",
			"common_name": "Alternanthera reineckii",
			"latin_name": "Alternanthera reineckii",
			"category": "stem",
			"role": "Midground / background stem",
			"origin": "South America",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "med",
			"description": "Broad pointed leaves with magenta-pink topside, deep purple underside. The classic 'pink plant' in nature-style aquascapes.",
			"genome": {
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "decussate", "auxin_dominance": 0.55,
				"leaf_form": "spade", "max_height": 14, "leaf_length": 5,
				"leaf_size_mult": 1.05, "growth_rate": 0.16,
				# Warm spectrum × high PAR push _red_boosted_ramp (A05-d).
				"red_potential": 0.78, "co2_demand": 0.55,
				"underside_tone": _c(150, 28, 110),
				"sway_amplitude": 0.12,
				"ramp_override": [
					_c(68, 52, 30), _c(96, 50, 38), _c(124, 46, 54),
					_c(148, 42, 74), _c(168, 44, 96), _c(186, 50, 120),
				],
			},
		},
		{
			"id": "hygrophila_pinnatifida",
			"common_name": "Hygrophila pinnatifida",
			"latin_name": "Hygrophila pinnatifida",
			"category": "stem",
			"role": "Midground epiphyte / stem",
			"origin": "India",
			"light": "med", "co2": "opt", "substrate": "epi", "difficulty": "med",
			"description": "Lobed fern-like leaves with red-brown undersides. Uniquely can attach to wood as an epiphyte OR root as a stem. The lobed silhouette is the signature.",
			"genome": {
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "decussate", "auxin_dominance": 0.50,
				"leaf_form": "pinnate", "max_height": 12, "leaf_length": 6,
				"leaf_size_mult": 1.15, "leaf_thickness": 0.72, "growth_rate": 0.13,
				# Default epi; spawn may force stem for substrate zones (A05-b).
				"is_epiphyte": true, "habit_modes": ["epiphyte", "stem"],
				"red_potential": 0.7,
				"co2_demand": 0.5, "underside_tone": _c(126, 64, 36),
				"juvenile_leaf_form": "lance", "adult_leaf_form": "pinnate",
				"heteroblasty_node": 3, "emersed_leaf_form": "pinnate",
				"sway_amplitude": 0.24,
				"ramp_override": [
					_c(38, 56, 30), _c(64, 86, 40), _c(102, 116, 56),
					_c(146, 130, 80), _c(180, 144, 108), _c(206, 162, 132),
				],
			},
		},

		# ─── CARPETS (foreground, runner-spreading) ─────────────────────────
		{
			"id": "monte_carlo",
			"common_name": "Monte Carlo",
			"latin_name": "Micranthemum 'Monte Carlo'",
			"category": "carpet",
			"role": "Foreground carpet",
			"origin": "Argentina",
			"light": "high", "co2": "opt", "substrate": "yes", "difficulty": "easy",
			"description": "Tiny round leaves spreading horizontally via runners. The easiest tight carpet — needs less CO2 than HC and forms a denser mat than glosso.",
			"genome": {
				"growth_habit": "carpet",
				"leaf_form": "round", "max_height": 2, "leaf_length": 2,
				"leaf_size_mult": 0.32, "growth_rate": 0.2,
				"is_carpet": true, "co2_demand": 0.45,
				"sway_amplitude": 0.10,
				"succession_stage": 0.45, "disturbance_affinity": 0.55,
				"ramp_override": [
					_c(46, 86, 36), _c(64, 110, 48), _c(86, 138, 64),
					_c(112, 162, 82), _c(140, 184, 104), _c(168, 204, 128),
				],
			},
		},
		{
			"id": "hc_cuba",
			"common_name": "HC Cuba",
			"latin_name": "Hemianthus callitrichoides 'Cuba'",
			"category": "carpet",
			"role": "Foreground carpet",
			"origin": "Cuba",
			"light": "high", "co2": "yes", "substrate": "yes", "difficulty": "hard",
			"description": "Sub-millimeter round leaves. The finest carpet in the hobby — looks like green velvet from across the room. Demands strong CO2 and intense light.",
			"genome": {
				"growth_habit": "carpet",
				"leaf_form": "round", "max_height": 1, "leaf_length": 1,
				"leaf_size_mult": 0.2, "growth_rate": 0.15,
				"is_carpet": true, "co2_demand": 0.95,
				"sway_amplitude": 0.08,
				"ramp_override": [
					_c(52, 100, 42), _c(70, 126, 56), _c(94, 156, 74),
					_c(120, 184, 94), _c(148, 208, 116), _c(178, 226, 140),
				],
			},
		},
		{
			"id": "dwarf_hairgrass",
			"common_name": "Dwarf Hairgrass",
			"latin_name": "Eleocharis parvula",
			"category": "carpet",
			"role": "Foreground carpet",
			"origin": "Cosmopolitan",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "easy",
			"description": "Fine grass culms spreading via underground stolons (trade stock is usually E. pusilla). Reads as a manicured lawn once filled in. Easier than HC; tolerates lower light.",
			"genome": {
				"growth_habit": "carpet",
				"leaf_form": "needle", "max_height": 3, "leaf_length": 5,
				"leaf_size_mult": 0.55, "growth_rate": 0.16,
				"is_carpet": true, "co2_demand": 0.4,
				"stolon_habit": "buried",
				"sway_amplitude": 0.42,
				"ramp_override": [
					_c(50, 90, 38), _c(72, 116, 54), _c(96, 144, 72),
					_c(122, 168, 92), _c(150, 192, 116), _c(180, 216, 142),
				],
			},
		},
		{
			"id": "glossostigma",
			"common_name": "Glossostigma elatinoides",
			"latin_name": "Glossostigma elatinoides",
			"category": "carpet",
			"role": "Foreground carpet",
			"origin": "Australia / New Zealand",
			"light": "high", "co2": "yes", "substrate": "yes", "difficulty": "hard",
			"description": "Tiny paddle-shaped leaves on creeping stems. The classic Amano carpet — predates Monte Carlo as the iaquascaping foreground standard.",
			"genome": {
				"growth_habit": "carpet",
				"leaf_form": "spade", "max_height": 1, "leaf_length": 2,
				"leaf_size_mult": 0.36, "growth_rate": 0.16,
				"is_carpet": true, "co2_demand": 0.8,
				"sway_amplitude": 0.04,
				"ramp_override": [
					_c(44, 90, 40), _c(64, 116, 54), _c(88, 142, 72),
					_c(116, 168, 92), _c(144, 192, 116), _c(174, 216, 140),
				],
			},
		},
		{
			"id": "dwarf_sag",
			"common_name": "Dwarf Sagittaria",
			"latin_name": "Sagittaria subulata",
			"category": "carpet",
			"role": "Foreground / Midground",
			"origin": "Americas",
			"light": "low", "co2": "no", "substrate": "yes", "difficulty": "easy",
			"description": "Short grass-like ribbons spreading by buried stolons with tip corms — not fern-style leaf plantlets. Tolerates low light; the hardiest foreground option for beginner tanks.",
			"genome": {
				"growth_habit": "carpet",
				"leaf_form": "ribbon", "max_height": 4, "leaf_length": 4,
				"leaf_size_mult": 0.7, "growth_rate": 0.14,
				"is_carpet": true, "has_plantlets": false, "co2_demand": 0.2,
				"stolon_habit": "buried",
				"sway_amplitude": 0.22,
				"ramp_override": [
					_c(40, 80, 36), _c(60, 108, 52), _c(84, 138, 72),
					_c(112, 164, 92), _c(140, 188, 116), _c(170, 212, 140),
				],
			},
		},
		{
			"id": "marsilea",
			"common_name": "Marsilea hirsuta",
			"latin_name": "Marsilea hirsuta",
			"category": "carpet",
			"role": "Foreground carpet",
			"origin": "Australia",
			"light": "med", "co2": "no", "substrate": "yes", "difficulty": "easy",
			"description": "Submerged 1–2 lobe leaves; emersed four-leaf clover on a creeping rhizome. Lucky-clover carpet for low-light tanks. Slow but reliable.",
			"genome": {
				"growth_habit": "carpet",
				"leaf_form": "four_leaf", "max_height": 2, "leaf_length": 2,
				"leaf_size_mult": 1.05, "growth_rate": 0.10,
				"is_carpet": true, "co2_demand": 0.2,
				"sway_amplitude": 0.10,
				# I08.1/I08.2 — submerged 1–2 (light-biased); canopy → 4-clover.
				"leaflet_count": 2,
				"juvenile_leaf_form": "four_leaf",
				"juvenile_leaflet_count": 1,
				"adult_leaf_form": "four_leaf",
				"emersed_leaf_form": "four_leaf",
				"emersed_leaflet_count": 4,
				"ramp_override": [
					_c(48, 88, 36), _c(68, 114, 52), _c(92, 142, 72),
					_c(118, 168, 92), _c(146, 192, 116), _c(176, 216, 140),
				],
			},
		},
		{
			"id": "pogostemon_helferi",
			"common_name": "Pogostemon helferi 'Downoi'",
			"latin_name": "Pogostemon helferi",
			"category": "carpet",
			"role": "Foreground / Midground",
			"origin": "Thailand",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "med",
			"description": "Crinkled curly rosette — looks like a tiny downy mound. Each plant stays compact; clusters read as moss-like texture.",
			"genome": {
				"growth_habit": "carpet",
				"leaf_form": "downy", "max_height": 3, "leaf_length": 2,
				"whorled_leaves": true, "whorl_count": 4, "wavy_edges": true,
				"leaf_size_mult": 0.9, "quilted": true, "growth_rate": 0.10,
				"co2_demand": 0.55, "sway_amplitude": 0.14,
				"ramp_override": [
					_c(36, 76, 32), _c(56, 104, 50), _c(80, 132, 70),
					_c(106, 158, 92), _c(134, 184, 116), _c(164, 208, 142),
				],
			},
		},

		# ─── MOSSES (hardscape-attached, no roots) ──────────────────────────
		{
			"id": "java_moss",
			"common_name": "Java Moss",
			"latin_name": "Taxiphyllum barbieri",
			"category": "moss",
			"role": "Epiphyte / Hardscape carpet",
			"origin": "Southeast Asia",
			"light": "low", "co2": "no", "substrate": "epi", "difficulty": "easy",
			"description": "Irregular tangled fronds. The easiest moss — clips to anything, grows in everything. Foundation moss for shrimp tanks.",
			"genome": {
				"repro_mode": "spore", "repro_mode_secondary": "fragment",
				"leaf_form": "java_moss", "max_height": 4, "leaf_length": 4,
				"leaf_size_mult": 0.42, "growth_rate": 0.12,
				"is_epiphyte": true, "architecture_class": "moss", "moss_habit": "java", "sway_amplitude": 0.28,
				"succession_stage": 0.65, "disturbance_affinity": 0.35,
				"ramp_override": [
					_c(28, 56, 26), _c(46, 84, 42), _c(70, 116, 60),
					_c(96, 144, 80), _c(126, 168, 104), _c(156, 192, 128),
				],
			},
		},
		{
			"id": "christmas_moss",
			"common_name": "Christmas Moss",
			"latin_name": "Vesicularia montagnei",
			"category": "moss",
			"role": "Epiphyte / Hardscape carpet",
			"origin": "South America",
			"light": "low", "co2": "no", "substrate": "epi", "difficulty": "easy",
			"description": "Flat triangular branching pattern — actually resembles tiny pine boughs. The most visually distinct moss.",
			"genome": {
				"repro_mode": "spore", "repro_mode_secondary": "fragment",
				"leaf_form": "christmas_moss", "max_height": 4, "leaf_length": 5,
				"leaf_size_mult": 0.7, "growth_rate": 0.09,
				"is_epiphyte": true, "architecture_class": "moss", "moss_habit": "christmas", "sway_amplitude": 0.18,
				"ramp_override": [
					_c(30, 60, 30), _c(50, 88, 46), _c(74, 120, 66),
					_c(100, 150, 88), _c(130, 176, 112), _c(160, 200, 136),
				],
			},
		},
		{
			"id": "weeping_moss",
			"common_name": "Weeping Moss",
			"latin_name": "Vesicularia ferriei",
			"category": "moss",
			"role": "Epiphyte (drooping)",
			"origin": "China",
			"light": "low", "co2": "no", "substrate": "epi", "difficulty": "easy",
			"description": "Drooping downward strands like a tiny willow. Best on driftwood tops where it can cascade. Slow-growing, dramatic silhouette.",
			"genome": {
				"repro_mode": "spore", "repro_mode_secondary": "fragment",
				"leaf_form": "weeping_moss", "max_height": 6, "leaf_length": 4,
				"leaf_size_mult": 0.5, "growth_rate": 0.08,
				"is_epiphyte": true, "architecture_class": "moss", "moss_habit": "weeping", "sway_amplitude": 0.7,
				"ramp_override": [
					_c(28, 58, 28), _c(46, 84, 44), _c(68, 114, 62),
					_c(92, 142, 82), _c(120, 168, 106), _c(150, 192, 130),
				],
			},
		},
		{
			"id": "flame_moss",
			"common_name": "Flame Moss",
			"latin_name": "Taxiphyllum sp. 'Flame'",
			"category": "moss",
			"role": "Epiphyte / Upright tuft",
			"origin": "Southeast Asia",
			"light": "low", "co2": "no", "substrate": "epi", "difficulty": "easy",
			"description": "Dark emerald strands that twist upward like green flames. Ideal for driftwood ridges and stone ledges where upright texture is needed.",
			"genome": {
				"repro_mode": "spore", "repro_mode_secondary": "fragment",
				"leaf_form": "flame_moss", "max_height": 5, "leaf_length": 5,
				"leaf_size_mult": 0.62, "growth_rate": 0.09,
				"is_epiphyte": true, "architecture_class": "moss", "moss_habit": "flame", "sway_amplitude": 0.16,
				"ramp_override": [
					_c(18, 48, 24), _c(30, 72, 34), _c(46, 100, 48),
					_c(68, 128, 64), _c(94, 156, 82), _c(122, 182, 102),
				],
			},
		},

		# ─── FERNS (rhizome epiphytes) ──────────────────────────────────────
		{
			"id": "java_fern",
			"common_name": "Java Fern",
			"latin_name": "Microsorum pteropus",
			"category": "fern",
			"role": "Epiphyte / Background",
			"origin": "Southeast Asia",
			"light": "low", "co2": "no", "substrate": "epi", "difficulty": "easy",
			"description": "Broad lance fronds on a horizontal rhizome attached to wood. Slow, indestructible. Produces baby plantlets on leaf tips.",
			"genome": {
				"repro_mode": "spore", "repro_mode_secondary": "fragment",
				"leaf_form": "lobed", "max_height": 14, "leaf_length": 9,
				"leaf_size_mult": 1.2, "leaf_thickness": 0.8, "growth_rate": 0.07,
				"is_epiphyte": true, "has_plantlets": true,
				"sway_amplitude": 0.22,
				"succession_stage": 0.78, "disturbance_affinity": 0.22,
				"ramp_override": [
					_c(22, 50, 24), _c(38, 80, 38), _c(60, 112, 58),
					_c(86, 142, 80), _c(112, 168, 102), _c(142, 192, 126),
				],
			},
		},
		{
			"id": "java_fern_windelov",
			"common_name": "Java Fern 'Windelov'",
			"latin_name": "Microsorum pteropus 'Windelov'",
			"category": "fern",
			"role": "Epiphyte / Background",
			"origin": "Cultivar",
			"light": "low", "co2": "no", "substrate": "epi", "difficulty": "easy",
			"description": "Lacy fingered tips — each frond splays at the top like coral fingers. Slower than standard java fern but visually striking.",
			"genome": {
				"repro_mode": "spore", "repro_mode_secondary": "fragment",
				"leaf_form": "fingered", "max_height": 10, "leaf_length": 8,
				"leaf_size_mult": 1.05, "growth_rate": 0.06,
				"is_epiphyte": true, "has_plantlets": true,
				"sway_amplitude": 0.20,
				"ramp_override": [
					_c(24, 52, 26), _c(40, 82, 40), _c(62, 114, 60),
					_c(88, 144, 82), _c(114, 170, 104), _c(144, 194, 128),
				],
			},
		},
		{
			"id": "java_fern_trident",
			"common_name": "Java Fern 'Trident'",
			"latin_name": "Microsorum pteropus 'Trident'",
			"category": "fern",
			"role": "Epiphyte / Background",
			"origin": "Cultivar",
			"light": "low", "co2": "no", "substrate": "epi", "difficulty": "easy",
			"description": "Deeply lobed/serrated narrow fronds. The most interesting java fern silhouette — reads as 3-pronged from a distance.",
			"genome": {
				"repro_mode": "spore", "repro_mode_secondary": "fragment",
				"leaf_form": "fingered", "max_height": 12, "leaf_length": 6,
				"leaf_size_mult": 0.85, "growth_rate": 0.07,
				"is_epiphyte": true, "has_plantlets": true,
				"sway_amplitude": 0.22,
				"ramp_override": [
					_c(22, 48, 24), _c(38, 78, 38), _c(60, 110, 58),
					_c(84, 140, 80), _c(110, 166, 100), _c(140, 188, 124),
				],
			},
		},
		{
			"id": "bolbitis",
			"common_name": "Bolbitis heudelotii",
			"latin_name": "Bolbitis heudelotii",
			"category": "fern",
			"role": "Epiphyte / Midground",
			"origin": "West Africa",
			"light": "low", "co2": "opt", "substrate": "epi", "difficulty": "med",
			"description": "Finely divided dark-green fronds — looks like an underwater fern out of a primordial swamp. Slow grower, premium look.",
			"genome": {
				"repro_mode": "spore", "repro_mode_secondary": "fragment",
				"leaf_form": "pinnate", "max_height": 10, "leaf_length": 7,
				"leaf_size_mult": 1.05, "leaf_thickness": 0.18, "growth_rate": 0.06,
				"is_epiphyte": true, "sway_amplitude": 0.24,
				"ramp_override": [
					_c(10, 28, 16), _c(14, 40, 22), _c(18, 52, 28),
					_c(22, 64, 34), _c(28, 76, 40), _c(34, 88, 46),
				],
			},
		},

		# ─── ECHINODORUS (swords) ───────────────────────────────────────────
		{
			"id": "amazon_sword",
			"common_name": "Amazon Sword",
			"latin_name": "Echinodorus bleheri",
			"category": "sword",
			"role": "Background statement",
			"origin": "Brazil",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "easy",
			"description": "Broad lance leaves from a central crown — the classic 'centerpiece plant' for large tanks. Heavy root feeder; needs deep substrate.",
			"genome": {
				"leaf_form": "lance", "max_height": 22, "leaf_length": 8,
				"leaf_size_mult": 1.7, "growth_rate": 0.13,
				"has_plantlets": true,
				"juvenile_leaf_form": "oval", "adult_leaf_form": "lance",
				"heteroblasty_node": 3, "emersed_leaf_form": "spade",
				"sway_amplitude": 0.28,
				"succession_stage": 0.80, "disturbance_affinity": 0.20,
				"ramp_override": [
					_c(28, 58, 28), _c(46, 92, 44), _c(70, 124, 62),
					_c(96, 154, 82), _c(124, 178, 104), _c(154, 200, 128),
				],
			},
		},

		# ─── SPECIALTY ─────────────────────────────────────────────────────
		{
			"id": "blyxa_japonica",
			"common_name": "Blyxa japonica",
			"latin_name": "Blyxa japonica",
			"category": "specialty",
			"role": "Midground bush",
			"origin": "East Asia",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "med",
			"description": "Grass-tuft from a stem base — looks like a sea-anemone of green/red blades. Tips redden under high light. Midground bush with personality.",
			"genome": {
				"leaf_form": "starburst", "max_height": 5, "leaf_length": 5,
				"leaf_size_mult": 1.0, "growth_rate": 0.13,
				"red_potential": 0.75, "co2_demand": 0.55,
				"sway_amplitude": 0.20,
				"ramp_override": [
					_c(36, 78, 28), _c(52, 96, 36), _c(80, 110, 40),
					_c(140, 120, 48), _c(190, 110, 42), _c(210, 84, 36),
				],
			},
		},
		{
			"id": "eriocaulon_vietnam",
			"common_name": "Eriocaulon Vietnam",
			"latin_name": "Eriocaulon cinereum 'Vietnam'",
			"category": "specialty",
			"role": "Midground rosette",
			"origin": "Vietnam",
			"light": "high", "co2": "yes", "substrate": "yes", "difficulty": "hard",
			"description": "Radial starburst rosette of fine grass leaves. One of the most visually distinct planted-tank plants — looks like a green sea urchin. Demanding.",
			"genome": {
				# W1-006 / QUEUE P10 — same starburst guild as blyxa (not hairgrass needle).
				"growth_habit": "rosette",
				"leaf_form": "starburst", "max_height": 4, "leaf_length": 6,
				"leaf_size_mult": 0.7, "growth_rate": 0.08,
				"co2_demand": 0.85, "sway_amplitude": 0.16,
				"ramp_override": [
					_c(48, 92, 38), _c(70, 122, 56), _c(94, 150, 76),
					_c(122, 176, 98), _c(150, 200, 122), _c(180, 222, 148),
				],
			},
		},
		{
			"id": "vallisneria_spiralis",
			"common_name": "Vallisneria spiralis",
			"latin_name": "Vallisneria spiralis",
			"category": "specialty",
			"role": "Background curtain",
			"origin": "Cosmopolitan",
			"light": "low", "co2": "no", "substrate": "yes", "difficulty": "easy",
			"description": "Long corkscrew ribbon 'tape grass' background. Spreads via underground stolons — creates a curtain effect at the back wall in weeks.",
			"genome": {
				"growth_habit": "ribbon",
				"phyllotaxis": "distichous",
				"leaf_form": "ribbon", "max_height": 26, "leaf_length": 20,
				"leaf_size_mult": 1.15, "growth_rate": 0.20,
				"is_carpet": false, "surface_pooling": true,
				"juvenile_leaf_form": "needle", "adult_leaf_form": "ribbon",
				"heteroblasty_node": 4, "emersed_leaf_form": "ribbon",
				"blade_twist_turns": 0.95,
				"stolon_habit": "buried",
				"sway_amplitude": 0.48,
				"wavy_edges": true,
				"succession_stage": 0.30, "disturbance_affinity": 0.70,
				"ramp_override": [
					_c(30, 60, 26), _c(48, 90, 42), _c(72, 122, 64),
					_c(100, 152, 88), _c(130, 178, 112), _c(160, 200, 134),
				],
			},
		},
		{
			"id": "bacopa_caroliniana",
			"common_name": "Bacopa caroliniana",
			"latin_name": "Bacopa caroliniana",
			"category": "stem",
			"role": "Midground stem",
			"origin": "North America",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "easy",
			"description": "Thick paired oval leaves on upright stems, green aging to bronze.",
			"genome": {
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "decussate", "auxin_dominance": 0.55,
				"leaf_form": "oval", "max_height": 14, "leaf_length": 3,
				"leaf_size_mult": 0.9, "leaf_thickness": 0.8, "growth_rate": 0.14, "red_potential": 0.35,
				"ramp_override": [
					_c(40, 78, 36), _c(62, 96, 42), _c(90, 110, 48),
					_c(120, 112, 52), _c(150, 108, 56), _c(168, 100, 58),
				],
			},
		},
		{
			"id": "limnophila_sessiliflora",
			"common_name": "Limnophila sessiliflora",
			"latin_name": "Limnophila sessiliflora",
			"category": "stem",
			"role": "Background stem",
			"origin": "Asia",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "easy",
			"description": "Whorls of fine feathery leaves.",
			"genome": {
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "whorled", "whorl_count": 4, "auxin_dominance": 0.55, "whorled_leaves": true,
				"leaf_form": "feathery", "max_height": 16, "leaf_length": 4,
				"leaf_size_mult": 0.65, "growth_rate": 0.2,
				"ramp_override": [
					_c(36, 90, 40), _c(52, 120, 52), _c(70, 146, 64),
					_c(90, 168, 78), _c(112, 186, 92), _c(136, 204, 108),
				],
			},
		},
		{
			"id": "pogostemon_erectus",
			"common_name": "Pogostemon erectus",
			"latin_name": "Pogostemon erectus",
			"category": "stem",
			"role": "Midground column",
			"origin": "India",
			"light": "high", "co2": "yes", "substrate": "yes", "difficulty": "med",
			"description": "Soft bottlebrush needle whorls in bright pine-green columns.",
			"genome": {
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "whorled", "whorl_count": 4, "auxin_dominance": 0.55, "whorled_leaves": true,
				"leaf_form": "feathery", "max_height": 16, "leaf_length": 4,
				"leaf_size_mult": 0.72, "growth_rate": 0.16,
				"ramp_override": [
					_c(70, 160, 60), _c(90, 184, 72), _c(112, 204, 84),
					_c(136, 220, 100), _c(160, 230, 116), _c(184, 240, 136),
				],
			},
		},
		{
			"id": "staurogyne_repens",
			"common_name": "Staurogyne repens",
			"latin_name": "Staurogyne repens",
			"category": "stem",
			"role": "Foreground bush",
			"origin": "Brazil",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "med",
			"description": "Low bushy stems with small lance leaves.",
			"genome": {
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "decussate", "auxin_dominance": 0.45,
				"leaf_form": "lance", "max_height": 4, "leaf_length": 3,
				"leaf_size_mult": 0.55, "growth_rate": 0.12,
				"ramp_override": [
					_c(36, 72, 32), _c(52, 96, 42), _c(70, 120, 54),
					_c(90, 142, 68), _c(112, 162, 82), _c(134, 180, 98),
				],
			},
		},
		{
			"id": "hygrophila_polysperma",
			"common_name": "Hygrophila polysperma",
			"latin_name": "Hygrophila polysperma",
			"category": "stem",
			"role": "Background stem",
			"origin": "Asia",
			"light": "low", "co2": "no", "substrate": "yes", "difficulty": "easy",
			"description": "Fast pale-green stems with pink veins.",
			"genome": {
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"leaf_form": "paddle", "max_height": 18, "leaf_length": 3,
				"leaf_size_mult": 0.7, "growth_rate": 0.26, "variegation": 0.35,
				"juvenile_leaf_form": "lance", "adult_leaf_form": "paddle",
				"heteroblasty_node": 3, "emersed_leaf_form": "paddle",
				"ramp_override": [
					_c(150, 190, 130), _c(168, 204, 142), _c(180, 210, 150),
					_c(190, 196, 160), _c(200, 180, 168), _c(210, 170, 176),
				],
			},
		},
		{
			"id": "tiger_lotus",
			"common_name": "Tiger lotus",
			"latin_name": "Nymphaea lotus",
			"category": "specialty",
			"role": "Centrepiece",
			"origin": "Africa",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "med",
			"description": "Round red-and-green mottled pads on long stalks.",
			"genome": {
				"leaf_form": "round", "max_height": 12, "leaf_length": 4,
				"leaf_size_mult": 1.3, "growth_rate": 0.12,
				"variegation": 0.4, "red_potential": 0.65, "emergent_growth": true,
				"ramp_override": [
					_c(40, 90, 36), _c(90, 50, 32), _c(140, 40, 36),
					_c(70, 110, 40), _c(160, 48, 40), _c(50, 100, 38),
				],
			},
		},
		{
			"id": "aponogeton_crispus",
			"common_name": "Aponogeton crispus",
			"latin_name": "Aponogeton crispus",
			"category": "specialty",
			"role": "Background",
			"origin": "Sri Lanka",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "med",
			"description": "Long translucent leaves with tightly ruffled edges.",
			"genome": {
				"leaf_form": "ribbon", "max_height": 20, "leaf_length": 14,
				"leaf_size_mult": 0.8, "leaf_thickness": 0.16, "growth_rate": 0.14,
				"wavy_edges": true, "emergent_growth": true,
				"ramp_override": [
					_c(150, 190, 120), _c(160, 200, 130), _c(170, 208, 140),
					_c(180, 214, 150), _c(190, 220, 160), _c(200, 226, 170),
				],
			},
		},
		{
			"id": "crypt_balansae",
			"common_name": "Cryptocoryne balansae",
			"latin_name": "Cryptocoryne crispatula var. balansae",
			"category": "crypt",
			"role": "Background rosette",
			"origin": "Thailand",
			"light": "low", "co2": "no", "substrate": "yes", "difficulty": "med",
			"description": "Very long narrow hammered leaves.",
			"genome": {
				"growth_habit": "rosette",
				"internode_len": 0.05,
				"phyllotaxis": "distichous",
				"leaf_form": "ribbon", "max_height": 18, "leaf_length": 10,
				"leaf_size_mult": 0.45, "growth_rate": 0.1,
				"quilted": true, "wavy_edges": true, "melt_susceptibility": 0.6,
				"juvenile_leaf_form": "lance", "adult_leaf_form": "ribbon",
				"heteroblasty_node": 3, "emersed_leaf_form": "ribbon",
				"ramp_override": [
					_c(28, 60, 30), _c(40, 80, 38), _c(54, 100, 48),
					_c(70, 120, 58), _c(88, 140, 70), _c(108, 158, 84),
				],
			},
		},
		{
			"id": "hydrocotyle_tripartita",
			"common_name": "Hydrocotyle tripartita",
			"latin_name": "Hydrocotyle tripartita",
			"category": "carpet",
			"role": "Foreground vine",
			"origin": "Asia",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "med",
			"description": "Tiny clover leaves on creeping vines.",
			"genome": {
				"growth_habit": "carpet",
				"leaf_form": "four_leaf", "max_height": 2, "leaf_length": 2,
				"leaf_size_mult": 0.4, "growth_rate": 0.18,
				"is_carpet": true, "has_plantlets": true,
				"ramp_override": [
					_c(50, 120, 40), _c(70, 146, 52), _c(90, 168, 64),
					_c(112, 186, 78), _c(134, 202, 94), _c(156, 216, 112),
				],
			},
		},
		{
			"id": "micranthemum_umbrosum",
			"common_name": "Micranthemum umbrosum",
			"latin_name": "Micranthemum umbrosum",
			"category": "stem",
			"role": "Midground stem",
			"origin": "Americas",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "easy",
			"description": "Round pale leaves in pairs on thin stems.",
			"genome": {
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "decussate", "auxin_dominance": 0.45,
				"leaf_form": "round", "max_height": 12, "leaf_length": 2,
				"leaf_size_mult": 0.45, "growth_rate": 0.18,
				"ramp_override": [
					_c(160, 200, 140), _c(176, 214, 156), _c(188, 222, 168),
					_c(200, 228, 180), _c(210, 234, 192), _c(220, 240, 204),
				],
			},
		},
		{
			"id": "lobelia_cardinalis",
			"common_name": "Lobelia cardinalis",
			"latin_name": "Lobelia cardinalis",
			"category": "stem",
			"role": "Midground",
			"origin": "North America",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "med",
			"description": "Spoon leaves, green above and purple below.",
			"genome": {
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "decussate", "auxin_dominance": 0.50,
				"leaf_form": "spade", "max_height": 12, "leaf_length": 4,
				"leaf_size_mult": 0.9, "growth_rate": 0.14,
				"underside_tone": _c(90, 36, 120),
				"ramp_override": [
					_c(36, 90, 40), _c(48, 112, 50), _c(62, 132, 60),
					_c(78, 150, 72), _c(96, 166, 84), _c(114, 180, 98),
				],
			},
		},
		{
			"id": "ludwigia_arcuata",
			"common_name": "Ludwigia arcuata",
			"latin_name": "Ludwigia arcuata",
			"category": "stem",
			"role": "Background stem",
			"origin": "North America",
			"light": "high", "co2": "yes", "substrate": "yes", "difficulty": "med",
			"description": "Feathery needle-thin copper-orange whorls under bright light.",
			"genome": {
				"growth_habit": "erect",
				"whorl_count": 4,
				"auxin_dominance": 0.50,
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "whorled", "whorled_leaves": true,
				"leaf_form": "feathery", "max_height": 16, "leaf_length": 4,
				"leaf_size_mult": 0.65, "growth_rate": 0.16, "red_potential": 0.9,
				"emersed_leaf_form": "feathery",
				"ramp_override": [
					_c(180, 70, 24), _c(196, 80, 28), _c(210, 92, 32),
					_c(220, 104, 36), _c(230, 118, 42), _c(238, 132, 50),
				],
			},
		},
		{
			"id": "rotala_wallichii",
			"common_name": "Rotala wallichii",
			"latin_name": "Rotala wallichii",
			"category": "stem",
			"role": "Background stem",
			"origin": "Asia",
			"light": "high", "co2": "yes", "substrate": "yes", "difficulty": "hard",
			"description": "Gossamer whorled needle-fans that blush magenta-pink at the crown under bright light.",
			"genome": {
				"growth_habit": "erect",
				"whorl_count": 4,
				"auxin_dominance": 0.55,
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "whorled", "whorled_leaves": true,
				"leaf_form": "feathery", "max_height": 18, "leaf_length": 4,
				"leaf_size_mult": 0.68, "growth_rate": 0.16, "red_potential": 0.85,
				"emersed_leaf_form": "lance",
				"ramp_override": [
					_c(40, 100, 48), _c(70, 120, 60), _c(120, 110, 80),
					_c(170, 100, 110), _c(200, 110, 130), _c(220, 130, 150),
				],
			},
		},
		{
			"id": "myriophyllum",
			"common_name": "Myriophyllum",
			"latin_name": "Myriophyllum mattogrossense",
			"category": "stem",
			"role": "Background plume",
			"origin": "South America",
			"light": "high", "co2": "yes", "substrate": "yes", "difficulty": "med",
			"description": "Feathery red-brown plumes.",
			"genome": {
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "whorled", "whorl_count": 4, "auxin_dominance": 0.50, "whorled_leaves": true,
				"leaf_form": "feathery", "max_height": 16, "leaf_length": 4,
				"leaf_size_mult": 0.75, "growth_rate": 0.16, "red_potential": 0.6,
				"ramp_override": [
					_c(90, 40, 28), _c(120, 52, 34), _c(146, 64, 40),
					_c(168, 78, 48), _c(186, 92, 56), _c(200, 108, 66),
				],
			},
		},
		{
			"id": "cabomba",
			"common_name": "Cabomba",
			"latin_name": "Cabomba caroliniana",
			"category": "stem",
			"role": "Background",
			"origin": "Americas",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "med",
			"description": "Fan-shaped finely divided leaves.",
			"genome": {
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "whorled", "whorl_count": 4, "auxin_dominance": 0.50, "whorled_leaves": true,
				"leaf_form": "feathery", "max_height": 16, "leaf_length": 4,
				"leaf_size_mult": 0.72, "growth_rate": 0.16,
				"ramp_override": [
					_c(40, 110, 48), _c(56, 136, 60), _c(74, 158, 74),
					_c(94, 176, 88), _c(116, 192, 104), _c(140, 206, 122),
				],
			},
		},
		{
			"id": "hornwort",
			"common_name": "Hornwort",
			"latin_name": "Ceratophyllum demersum",
			"category": "stem",
			"role": "Free floater or anchor",
			"origin": "Cosmopolitan",
			"light": "low", "co2": "no", "substrate": "no", "difficulty": "easy",
			"description": "Feathery dark-emerald coontail whorls — fast oxygenator.",
			"genome": {
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "whorled", "whorl_count": 5, "auxin_dominance": 0.40, "whorled_leaves": true,
				"leaf_form": "feathery", "max_height": 14, "leaf_length": 4,
				"leaf_size_mult": 0.72, "growth_rate": 0.18, "emergent_growth": false,
				"ramp_override": [
					_c(16, 48, 22), _c(22, 62, 28), _c(28, 74, 34),
					_c(34, 86, 40), _c(42, 98, 46), _c(50, 110, 54),
				],
			},
		},
		{
			"id": "elodea",
			"common_name": "Elodea",
			"latin_name": "Elodea canadensis",
			"category": "stem",
			"role": "Background",
			"origin": "North America",
			"light": "low", "co2": "no", "substrate": "yes", "difficulty": "easy",
			"description": "Whorls of three short translucent leaves.",
			"genome": {
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "whorled", "whorl_count": 3, "auxin_dominance": 0.45, "whorled_leaves": true,
				"leaf_form": "needle", "max_height": 14, "leaf_length": 2,
				"leaf_size_mult": 0.4, "leaf_thickness": 0.2, "growth_rate": 0.2,
				"ramp_override": [
					_c(140, 190, 120), _c(156, 204, 136), _c(170, 214, 150),
					_c(182, 222, 164), _c(194, 228, 176), _c(206, 234, 188),
				],
			},
		},
		{
			"id": "fissidens",
			"common_name": "Fissidens",
			"latin_name": "Fissidens fontanus",
			"category": "moss",
			"role": "Epiphyte",
			"origin": "North America",
			"light": "low", "co2": "no", "substrate": "epi", "difficulty": "easy",
			"description": "A fine feather-like moss in neat tufts.",
			"genome": {
				"repro_mode": "spore", "repro_mode_secondary": "fragment",
				"leaf_form": "pinnate", "max_height": 3, "leaf_length": 4,
				"leaf_size_mult": 0.4, "growth_rate": 0.08,
				"is_epiphyte": true,
				"ramp_override": [
					_c(30, 70, 32), _c(42, 90, 42), _c(54, 108, 52),
					_c(68, 124, 64), _c(82, 140, 76), _c(98, 156, 90),
				],
			},
		},
		{
			"id": "subwassertang",
			"common_name": "Subwassertang",
			"latin_name": "Lomariopsis lineata",
			"category": "fern",
			"role": "Loose ball",
			"origin": "Cultivated",
			"light": "low", "co2": "no", "substrate": "epi", "difficulty": "easy",
			"description": "Round translucent lobes forming a loose ball.",
			"genome": {
				"repro_mode": "spore", "repro_mode_secondary": "fragment",
				"leaf_form": "lobed", "max_height": 4, "leaf_length": 4,
				"leaf_size_mult": 0.7, "leaf_thickness": 0.18, "growth_rate": 0.08,
				"is_epiphyte": true,
				"ramp_override": [
					_c(120, 170, 110), _c(136, 186, 126), _c(150, 198, 140),
					_c(164, 208, 154), _c(176, 216, 168), _c(188, 224, 180),
				],
			},
		},
		{
			"id": "nymphoides",
			"common_name": "Banana plant",
			"latin_name": "Nymphoides aquatica",
			"category": "specialty",
			"role": "Foreground",
			"origin": "North America",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "easy",
			"description": "Heart-shaped pads with a cluster of green banana roots.",
			"genome": {
				"leaf_form": "cordate", "max_height": 8, "leaf_length": 3,
				"leaf_size_mult": 1.0, "growth_rate": 0.12,
				"bulb_max_dormancy_s": 1.0,
				"ramp_override": [
					_c(40, 100, 36), _c(56, 124, 46), _c(74, 146, 58),
					_c(94, 166, 72), _c(116, 184, 88), _c(140, 200, 106),
				],
			},
		},
		{
			"id": "madagascar_lace",
			"common_name": "Madagascar Lace",
			"latin_name": "Aponogeton madagascariensis",
			"category": "specialty",
			"role": "Architectural centerpiece",
			"origin": "Madagascar",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "hard",
			"description": "Dramatic fenestrated latticework leaves arising from a bulb. One of the rarest botanical silhouettes in the aquarium hobby.",
			"genome": {
				"leaf_form": "pinnate", "max_height": 16, "leaf_length": 7,
				"leaf_size_mult": 1.25, "leaf_thickness": 0.22, "growth_rate": 0.10,
				"sway_amplitude": 0.30, "wavy_edges": true,
				"dormancy_type": "tuber",
				"ramp_override": [
					_c(16, 44, 24), _c(26, 66, 36), _c(40, 92, 50),
					_c(58, 120, 68), _c(82, 146, 86), _c(108, 170, 106),
				],
			},
		},
		{
			"id": "crypt_flamingo",
			"common_name": "Cryptocoryne 'Flamingo'",
			"latin_name": "Cryptocoryne wendtii 'Flamingo'",
			"category": "crypt",
			"role": "Midground accent rosette",
			"origin": "Cultivar",
			"light": "high", "co2": "yes", "substrate": "yes", "difficulty": "hard",
			"description": "Rare tissue-culture cultivar with ruffled dusty-pink and rose leaves. A prized focal rosette against deep emerald greens.",
			"genome": {
				"growth_habit": "rosette",
				"internode_len": 0.05,
				"phyllotaxis": "spiral",
				"leaf_form": "paddle", "max_height": 5, "leaf_length": 4,
				"leaf_size_mult": 0.85, "growth_rate": 0.08,
				"wavy_edges": true, "red_potential": 0.88, "co2_demand": 0.72,
				"sway_amplitude": 0.14,
				"ramp_override": [
					_c(96, 46, 56), _c(134, 66, 78), _c(168, 90, 104),
					_c(198, 118, 130), _c(222, 148, 158), _c(240, 178, 186),
				],
			},
		},
		{
			"id": "buce_skeleton_king",
			"common_name": "Bucephalandra 'Skeleton King'",
			"latin_name": "Bucephalandra sp. 'Achilles'",
			"category": "buce",
			"role": "Collector Epiphyte",
			"origin": "Borneo",
			"light": "med", "co2": "opt", "substrate": "epi", "difficulty": "med",
			"description": "Large quilted obsidian-emerald leaves with pronounced venation and subtle blue-violet grazing iridescence.",
			"genome": {
				"growth_habit": "epiphyte",
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"leaf_form": "spade", "max_height": 6, "leaf_length": 5,
				"leaf_size_mult": 1.05, "leaf_thickness": 0.90, "growth_rate": 0.04,
				"is_epiphyte": true, "quilted": true, "wavy_edges": true,
				"iridescence": 0.85, "sway_amplitude": 0.14,
				"ramp_override": [
					_c(14, 24, 28), _c(22, 38, 42), _c(32, 54, 56),
					_c(44, 72, 72), _c(60, 92, 90), _c(78, 114, 110),
				],
			},
		},
		{
			"id": "microsorum_narrow",
			"common_name": "Java Fern 'Narrow Leaf'",
			"latin_name": "Microsorum pteropus 'Narrow'",
			"category": "fern",
			"role": "Midground Epiphyte",
			"origin": "Southeast Asia",
			"light": "low", "co2": "no", "substrate": "epi", "difficulty": "easy",
			"description": "Slender, gracefully arching emerald fronds that form dense fountain-like tufts on driftwood.",
			"genome": {
				"repro_mode": "spore", "repro_mode_secondary": "fragment",
				"leaf_form": "lobed", "max_height": 12, "leaf_length": 8,
				"leaf_size_mult": 0.78, "growth_rate": 0.08,
				"is_epiphyte": true, "has_plantlets": true, "sway_amplitude": 0.24,
				"ramp_override": [
					_c(18, 48, 22), _c(30, 72, 34), _c(46, 100, 48),
					_c(66, 128, 64), _c(92, 156, 84), _c(122, 182, 108),
				],
			},
		},
		{
			"id": "ludwigia_rubin",
			"common_name": "Ludwigia repens 'Rubin'",
			"latin_name": "Ludwigia repens 'Rubin'",
			"category": "stem",
			"role": "Background red accent",
			"origin": "North America",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "easy",
			"description": "Rich ruby-wine stem plant whose paired leaves deepen to burgundy even under moderate light.",
			"genome": {
				"growth_habit": "erect",
				"auxin_dominance": 0.50,
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "decussate",
				"leaf_form": "oval", "max_height": 18, "leaf_length": 4,
				"leaf_size_mult": 1.0, "growth_rate": 0.16,
				"red_potential": 0.92,
				"sway_amplitude": 0.22,
				"juvenile_leaf_form": "oval", "adult_leaf_form": "oval",
				"heteroblasty_node": 2, "emersed_leaf_form": "spade",
				"ramp_override": [
					_c(68, 24, 28), _c(104, 32, 36), _c(142, 42, 46),
					_c(176, 56, 56), _c(206, 76, 72), _c(230, 104, 96),
				],
			},
		},
		{
			"id": "echinodorus_ozelot",
			"common_name": "Red Ozelot Sword",
			"latin_name": "Echinodorus 'Ozelot Red'",
			"category": "sword",
			"role": "Midground centerpiece",
			"origin": "Cultivar",
			"light": "med", "co2": "opt", "substrate": "yes", "difficulty": "easy",
			"description": "Broad arching rosette sword with deep bronze-crimson new blades and mottled olive-emerald mature leaves.",
			"genome": {
				"leaf_form": "paddle", "max_height": 16, "leaf_length": 7,
				"leaf_size_mult": 1.35, "growth_rate": 0.12,
				"wavy_edges": true, "red_potential": 0.72, "sway_amplitude": 0.22,
				"ramp_override": [
					_c(38, 52, 28), _c(64, 62, 34), _c(98, 66, 38),
					_c(138, 68, 46), _c(176, 78, 56), _c(208, 98, 72),
				],
			},
		},
		{
			"id": "hygrophila_difformis",
			"common_name": "Water Wisteria",
			"latin_name": "Hygrophila difformis",
			"category": "stem",
			"role": "Lacy emerald background",
			"origin": "Indian Subcontinent",
			"light": "low", "co2": "no", "substrate": "yes", "difficulty": "easy",
			"description": "Deeply pinnately lobed bright-green leaves — fast nutrient sponge that fills the midground and back wall effortlessly.",
			"genome": {
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"leaf_form": "lobed", "max_height": 19, "leaf_length": 5,
				"leaf_size_mult": 1.15, "growth_rate": 0.22,
				"wavy_edges": true, "sway_amplitude": 0.28,
				"ramp_override": [
					_c(26, 68, 30), _c(42, 98, 44), _c(64, 132, 58),
					_c(92, 166, 76), _c(126, 196, 98), _c(162, 222, 126),
				],
			},
		},
		{
			"id": "vallisneria_nana",
			"common_name": "Vallisneria nana",
			"latin_name": "Vallisneria nana",
			"category": "specialty",
			"role": "Slender background curtain",
			"origin": "Northern Australia",
			"light": "low", "co2": "no", "substrate": "yes", "difficulty": "easy",
			"description": "Fine dark-emerald grass ribbons narrower and flatter than spiralis — forms a graceful, airy swaying backdrop.",
			"genome": {
				"growth_habit": "ribbon",
				"phyllotaxis": "distichous",
				"leaf_form": "ribbon", "max_height": 22, "leaf_length": 16,
				"leaf_size_mult": 0.72, "growth_rate": 0.18,
				"surface_pooling": true, "sway_amplitude": 0.44,
				"blade_twist_turns": 0.22,
				"stolon_habit": "buried",
				"ramp_override": [
					_c(18, 46, 22), _c(30, 70, 34), _c(46, 98, 48),
					_c(68, 126, 66), _c(94, 154, 86), _c(122, 180, 108),
				],
			},
		},
		{
			"id": "microsorum_trident",
			"common_name": "Trident Java Fern",
			"latin_name": "Microsorum pteropus 'Trident'",
			"category": "epiphyte",
			"role": "Wood & stone fern cluster",
			"origin": "Southeast Asia",
			"light": "low", "co2": "no", "substrate": "no", "difficulty": "easy",
			"description": "Deeply three-pronged emerald fronds that arch dramatically off driftwood and lava rock.",
			"genome": {
				"repro_mode": "spore", "repro_mode_secondary": "fragment",
				"leaf_form": "fingered", "max_height": 11, "leaf_length": 6,
				"leaf_size_mult": 0.96, "growth_rate": 0.08,
				"is_epiphyte": true, "wavy_edges": true, "sway_amplitude": 0.16,
				"ramp_override": [
					_c(16, 48, 24), _c(28, 72, 36), _c(44, 102, 48),
					_c(66, 132, 64), _c(92, 162, 82), _c(122, 188, 104),
				],
			},
		},
		{
			"id": "anubias_barteri_glabra",
			"common_name": "Anubias Glabra",
			"latin_name": "Anubias barteri var. glabra",
			"category": "epiphyte",
			"role": "Sleek dark-green epiphyte",
			"origin": "West Africa",
			"light": "low", "co2": "no", "substrate": "no", "difficulty": "easy",
			"description": "Slender, glossy deep-jade lance leaves on a creeping rhizome — thrives in shaded driftwood hollows.",
			"genome": {
				"growth_habit": "epiphyte",
				"repro_mode": "rhizome", "repro_mode_secondary": "seed",
				"leaf_form": "spade", "max_height": 10, "leaf_length": 5,
				"leaf_size_mult": 0.88, "growth_rate": 0.06,
				"is_epiphyte": true, "sway_amplitude": 0.05,
				"ramp_override": [
					_c(14, 42, 26), _c(22, 62, 38), _c(34, 86, 52),
					_c(50, 112, 68), _c(72, 138, 86), _c(96, 162, 106),
				],
			},
		},
		{
			"id": "riccardia_chamedryfolia",
			"common_name": "Coral Moss (Mini Pellia)",
			"latin_name": "Riccardia chamedryfolia",
			"category": "moss",
			"role": "Velvety shrimp-tank epiphyte",
			"origin": "Southeast Asia",
			"light": "med", "co2": "opt", "substrate": "no", "difficulty": "med",
			"description": "Ultra-fine branching deep-jade cushions prized by aquascapers for carpeting driftwood knots and stone ledges.",
			"genome": {
				"repro_mode": "spore", "repro_mode_secondary": "fragment",
				"leaf_form": "christmas_moss", "max_height": 4, "leaf_length": 3,
				"leaf_size_mult": 0.78, "growth_rate": 0.06,
				"is_epiphyte": true, "is_carpet": true, "sway_amplitude": 0.04,
				"ramp_override": [
					_c(16, 52, 26), _c(28, 76, 38), _c(44, 104, 52),
					_c(66, 134, 68), _c(92, 164, 86), _c(122, 192, 108),
				],
			},
		},
		{
			"id": "pogostemon_stellatus_octopus",
			"common_name": "Octopus Plant",
			"latin_name": "Pogostemon stellatus 'Octopus'",
			"category": "stem",
			"role": "Fast, airy feathery background stem",
			"origin": "Asia / Australia cultivar",
			"light": "low", "co2": "no", "substrate": "root", "difficulty": "easy",
			"description": "Long, wavy star-whorled foliage that reaches across the upper water column and sways like sea grass in gentle filter current.",
			"genome": {
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "whorled", "whorl_count": 4, "auxin_dominance": 0.45, "whorled_leaves": true,
				"leaf_form": "feathery", "max_height": 24, "leaf_length": 7,
				"leaf_size_mult": 1.10, "growth_rate": 0.24, "reaches_surface": true,
				"sway_amplitude": 0.34,
				"ramp_override": [
					_c(24, 72, 46), _c(38, 104, 66), _c(58, 138, 86),
					_c(86, 168, 108), _c(120, 196, 134), _c(156, 222, 164),
				],
			},
		},
		{
			"id": "alternanthera_reineckii_mini",
			"common_name": "AR Mini (Scarlet Temple Mini)",
			"latin_name": "Alternanthera reineckii 'Mini'",
			"category": "stem",
			"role": "Compact crimson midground focal bush",
			"origin": "South America cultivar",
			"light": "med", "co2": "opt", "substrate": "root", "difficulty": "med",
			"description": "Compact ruby-magenta midground stem prized in Dutch and Nature aquascapes for bold red contrast against bright green carpets.",
			"genome": {
				"repro_mode": "fragment", "repro_mode_secondary": "seed",
				"phyllotaxis": "decussate", "auxin_dominance": 0.55,
				"leaf_form": "oval", "max_height": 11, "leaf_length": 5,
				"leaf_size_mult": 0.96, "growth_rate": 0.12, "red_potential": 0.92,
				"sway_amplitude": 0.14,
				"ramp_override": [
					_c(72, 18, 34), _c(104, 24, 46), _c(138, 32, 58),
					_c(172, 44, 72), _c(202, 62, 90), _c(228, 92, 114),
				],
			},
		},
		{
			"id": "anubias_nana_pinto",
			"common_name": "Anubias Nana 'Pinto'",
			"latin_name": "Anubias barteri var. nana 'Pinto'",
			"category": "epiphyte",
			"role": "Variegated ivory-emerald collector epiphyte",
			"origin": "West Africa cultivar",
			"light": "med", "co2": "no", "substrate": "epi", "difficulty": "easy",
			"description": "Slow-growing variegated miniature Anubias with marbled cream-ivory and deep jade spade leaves on a creeping rhizome.",
			"genome": {
				"growth_habit": "epiphyte",
				"repro_mode": "rhizome", "repro_mode_secondary": "seed",
				"leaf_form": "spade", "max_height": 5, "leaf_length": 4,
				"leaf_size_mult": 0.88, "growth_rate": 0.04,
				"is_epiphyte": true, "sway_amplitude": 0.05,
				"ramp_override": [
					_c(22, 64, 38), _c(40, 96, 56), _c(74, 134, 84),
					_c(126, 174, 128), _c(184, 212, 180), _c(226, 236, 218),
				],
			},
		},
	]


# Build a fast id -> entry map for O(1) lookup.
static func _mid_ramp(entry: Dictionary) -> Color:
	var genome: Dictionary = entry.get("genome", {})
	var ramp: Variant = genome.get("ramp_override", [])
	if ramp is Array and (ramp as Array).size() > 2 and (ramp as Array)[2] is Color:
		return (ramp as Array)[2]
	return Color(0.3, 0.5, 0.25)


static func complement_ids(species_id: String) -> PackedStringArray:
	var mine: Variant = by_id().get(species_id)
	var out := PackedStringArray()
	if not (mine is Dictionary):
		return out
	var hue: float = _mid_ramp(mine).h
	for entry in entries():
		var eid: String = String(entry.get("id", ""))
		if eid == "" or eid == species_id:
			continue
		var other: float = _mid_ramp(entry).h
		var gap: float = absf(other - hue)
		gap = minf(gap, 1.0 - gap)
		if gap > 0.16:
			out.append(eid)
		if out.size() >= 3:
			break
	return out


static func texture_contrast_ids(species_id: String) -> PackedStringArray:
	var mine: Variant = by_id().get(species_id)
	var out := PackedStringArray()
	if not (mine is Dictionary):
		return out
	var size_now: float = float((mine as Dictionary).get("genome", {}).get("leaf_size_mult", 1.0))
	for entry in entries():
		var eid: String = String(entry.get("id", ""))
		if eid == "" or eid == species_id:
			continue
		var other_size: float = float(entry.get("genome", {}).get("leaf_size_mult", 1.0))
		if absf(other_size - size_now) > 0.35:
			out.append(eid)
		if out.size() >= 3:
			break
	return out


static func by_id() -> Dictionary:
	var out: Dictionary = {}
	for e in entries():
		out[String(e.get("id", ""))] = e
	return out


# A05 — dual-habit species (e.g. Hygrophila pinnatifida) declare
# habit_modes including "stem" so spawn can root them on substrate.
static func allows_stem_habit(genome: Dictionary) -> bool:
	var modes: Variant = genome.get("habit_modes", null)
	if modes is Array:
		for m in modes as Array:
			if String(m) == "stem":
				return true
	return false


# VISUAL_TRUTH #299 — catalog species_id → LeafShapes / plant leaf constructor.
# Empty string means the species would fall through to column voxel growth.
static func plant_leaf_constructor(species_id: String, genome: Dictionary) -> String:
	var sid: String = species_id.to_lower()
	var form: String = String(genome.get("leaf_form", ""))
	if form == "":
		return ""
	if sid.contains("bolbitis") and form == "pinnate":
		return "bolbitis"
	if sid.contains("anubias") and form in ["oval", "spade"]:
		return "anubias_heart"
	if sid.contains("buce") and form == "oval":
		return "buce_leaf"
	if form == "round" and (sid.contains("lotus") or sid.contains("nymphaea")):
		return "lotus_pad"
	match form:
		"paddle", "ribbon", "lance", "needle", "oval", "lobed", "spade", "cordate", "pinnate", "fingered", "four_leaf", "bolbitis", "java_moss", "christmas_moss", "weeping_moss", "flame_moss", "feathery":
			return form
		"starburst":
			return "starburst"
		"downy":
			return "downy"
		"round":
			return "round_pad"
	return ""


static func plant_constructor_coverage() -> Dictionary:
	var out: Dictionary = {}
	for e in entries():
		var sid: String = String(e.get("id", ""))
		if sid == "":
			continue
		var genome: Dictionary = e.get("genome", {})
		out[sid] = plant_leaf_constructor(sid, genome)
	return out


# Convenience: return entries in a given category (anubias, buce, etc.)
static func in_category(cat: String) -> Array:
	var out: Array = []
	for e in entries():
		if String(e.get("category", "")) == cat:
			out.append(e)
	return out


# Find the closest real species to a given emergent plant genome by simple
# trait distance. Returns {"id": "...", "distance": float} where distance
# < 0.35 reads as "looks like" and < 0.18 reads as "is essentially" — the
# caller decides the threshold. Empty dict if no entries.
#
# Distance metric (each weighted): leaf_form (exact match = 0, mismatch = 1),
# max_height (1.0 = 20-voxel delta), color-ramp midpoint distance (0..1),
# is_epiphyte / is_carpet (booleans, 0.4 weight each), leaf_size_mult (0..1).
static func match_genome(genome: Dictionary) -> Dictionary:
	if genome.is_empty():
		return {}
	var best_id: String = ""
	var best_d: float = INF
	var g_form: String = String(genome.get("leaf_form", ""))
	var g_height: int = int(genome.get("max_height", 0))
	var g_epi: bool = bool(genome.get("is_epiphyte", false))
	var g_carp: bool = bool(genome.get("is_carpet", false))
	var g_lsm: float = float(genome.get("leaf_size_mult", 1.0))
	var g_ramp: Array = genome.get("ramp_override", [])
	var g_mid: Color = (g_ramp[3] as Color) if g_ramp.size() >= 4 else Color8(80, 130, 70)
	for e in entries():
		var eg: Dictionary = e.get("genome", {})
		var d: float = 0.0
		d += 0.0 if String(eg.get("leaf_form", "")) == g_form else 1.0
		d += clampf(absf(int(eg.get("max_height", 0)) - g_height) / 20.0, 0.0, 1.0) * 0.6
		d += clampf(absf(float(eg.get("leaf_size_mult", 1.0)) - g_lsm), 0.0, 1.0) * 0.4
		if bool(eg.get("is_epiphyte", false)) != g_epi:
			d += 0.4
		if bool(eg.get("is_carpet", false)) != g_carp:
			d += 0.3
		var er: Array = eg.get("ramp_override", [])
		if er.size() >= 4:
			var em: Color = er[3] as Color
			d += (Vector3(em.r, em.g, em.b) - Vector3(g_mid.r, g_mid.g, g_mid.b)).length() * 0.8
		if d < best_d:
			best_d = d
			best_id = String(e.get("id", ""))
	if best_id == "":
		return {}
	return {"id": best_id, "distance": best_d}


# Pick a random library entry, optionally constrained to a category, and
# return its genome with mild color/size jitter so 60% of "randomize"
# clicks land on a plausible plant instead of a uniform-random monster.
# This is the "real-feel random" generator the creator UI uses.
static func random_real_genome(category: String = "") -> Dictionary:
	var pool: Array = entries() if category == "" else in_category(category)
	if pool.is_empty():
		return {}
	var pick: Dictionary = pool[randi() % pool.size()]
	var genome: Dictionary = (pick.get("genome", {}) as Dictionary).duplicate(true)
	# Mild jitter on the ramp colors so the result reads as a slight
	# variant of the picked species rather than an exact clone.
	if genome.has("ramp_override"):
		var ramp: Array = (genome["ramp_override"] as Array).duplicate(true)
		for i in ramp.size():
			var c: Color = ramp[i] as Color
			var j: float = 0.06
			ramp[i] = Color(
				clampf(c.r + randf_range(-j, j), 0.0, 1.0),
				clampf(c.g + randf_range(-j, j), 0.0, 1.0),
				clampf(c.b + randf_range(-j, j), 0.0, 1.0),
			)
		genome["ramp_override"] = ramp
	if genome.has("max_height"):
		genome["max_height"] = clampi(int(genome["max_height"])
			+ randi_range(-2, 2), 2, 30)
	# Stamp the original common name as the parent lineage so discovery
	# / library readouts show provenance.
	genome["parent_lineage"] = "Wild — " + String(pick.get("common_name", ""))
	genome["species_id"] = String(pick.get("id", ""))
	genome["common_name"] = String(pick.get("common_name", ""))
	genome["latin_name"] = String(pick.get("latin_name", ""))
	# PA-D01 — stamp catalog category so enrich guild rails don't rely on
	# species_id prefixes alone (java_fern / rotala_* / …).
	genome["category"] = String(pick.get("category", ""))
	return genome
