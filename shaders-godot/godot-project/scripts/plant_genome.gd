# Canonical plant trait schema for walstad loom Plants v2.
# All spawn paths funnel params through enrich() / to_dict() / from_dict().
extends RefCounted
class_name PlantGenome

const DORMANCY_NONE: String = "none"
const DORMANCY_TUBER: String = "tuber"
const DORMANCY_TURION: String = "turion"

# Mirrors of Plant's PHYLLO_* constants. PlantGenome is a RefCounted schema
# holder and must not depend on the Plant node class, so the strings live in
# both places; the smoke pins them equal.
const DEFAULTS_PHYLLO_SPIRAL: String = "spiral"
const DEFAULTS_PHYLLO_DISTICHOUS: String = "distichous"
const DEFAULTS_PHYLLO_DECUSSATE: String = "decussate"
const DEFAULTS_PHYLLO_WHORLED: String = "whorled"

const REPRO_SEED: String = "seed"
const REPRO_SPORE: String = "spore"
const REPRO_PLANTLET: String = "plantlet"
const REPRO_FRAGMENT: String = "fragment"
const REPRO_BULBIL: String = "bulbil"

const DEFAULTS: Dictionary = {
	"max_height": 22,
	"growth_rate": 0.18,
	"nutrient_demand": 0.05,
	"sway_amplitude": 0.25,
	"leaf_form": "column",
	"leaf_length": 4,
	"leaf_size_mult": 1.0,
	"max_roots": 5,
	"variegation": 0.0,
	"quilted": false,
	"wavy_edges": false,
	"iridescence": 0.0,
	"underside_tone": null,
	"red_potential": 0.0,
	"co2_demand": 0.3,
	"melt_susceptibility": 0.0,
	"has_plantlets": false,
	"is_carpet": false,
	"whorled_leaves": false,
	"is_epiphyte": false,
	"emergent_growth": true,
	"surface_pooling": false,
	"monocarpic": false,
	"uses_flowering": true,
	"latin_name": "",
	"common_name": "",
	"species_id": "",
	"plant_name": "",
	"generation": 0,
	"parent_lineage": "Founders",
	"parent_keys": [],
	# Plants v2 traits
	"palatability": 0.65,
	"leaf_thickness": 0.5,
	"temp_opt": 0.55,
	"allelopathy_strength": 0.0,
	"allelopathy_family": "",
	"allelopathy_resistance": 0.0,
	"emersed_leaf_form": "",
	"dormancy_type": DORMANCY_NONE,
	"repro_mode": REPRO_SEED,
	"asymmetry_seed": 0,
	# Leaf arrangement around the stem. "" = derive from leaf_form /
	# whorled_leaves at init (see Plant._resolve_phyllotaxis).
	"phyllotaxis": "",
	"whorl_count": 3,
	"ls_angle": 35.0,
	"ls_ratio": 0.72,
	"ls_depth": 2,
	# Opt-in: zero preserves the pre-campaign fixed-internode morphology.
	"etiolation_sensitivity": 0.0,
	"auxin_dominance": 0.0,
	"vascular_transport_rate": 0.0,
	"growth_curve_establishment": 1.0,
	"growth_curve_acceleration": 0.0,
	"growth_curve_plateau": 1.0,
	"ls_axiom": "",
	"ls_rule_f": "",
	"crown_fill": 0.0,
	"juvenile_leaf_form": "",
	"adult_leaf_form": "",
	"heteroblasty_node": 0,
	"reiteration_loss_threshold": 0.0,
	"reiteration_capacity": 0,
	"root_foraging": 0.0,
	"bulb_photoperiod_min": -1.0,
	"bulb_photoperiod_max": -1.0,
	"bulb_temp_min": -1.0,
	"bulb_temp_max": -1.0,
	"bulb_max_dormancy_s": 0.0,
}


static func enrich(src: Dictionary) -> Dictionary:
	var out: Dictionary = DEFAULTS.duplicate(true)
	for k in src.keys():
		out[k] = src[k]
	if out.underside_tone is Array:
		out.underside_tone = SaveHelpers.array_to_color(out.underside_tone)
	if String(out.emersed_leaf_form) == "":
		out.emersed_leaf_form = String(out.leaf_form)
	# Category-based defaults when species_id hints at type
	var sid: String = String(out.species_id)
	if sid.begins_with("anubias") or sid.begins_with("buce"):
		out.palatability = minf(float(out.palatability), 0.18)
		out.leaf_thickness = maxf(float(out.leaf_thickness), 0.85)
		out.repro_mode = REPRO_PLANTLET if bool(out.has_plantlets) else REPRO_SEED
	elif sid.begins_with("fern") or sid.begins_with("moss"):
		out.repro_mode = REPRO_SPORE
		out.leaf_thickness = minf(float(out.leaf_thickness), 0.35)
	elif sid.begins_with("stem"):
		out.palatability = maxf(float(out.palatability), 0.75)
		out.repro_mode = REPRO_FRAGMENT
	elif sid.begins_with("crypt"):
		out.melt_susceptibility = maxf(float(out.melt_susceptibility), 0.55)
		out.dormancy_type = DORMANCY_TUBER
	if bool(out.is_epiphyte):
		out.palatability = minf(float(out.palatability), 0.22)
	if bool(out.is_carpet):
		out.palatability = maxf(float(out.palatability), 0.8)
	if float(out.red_potential) > 0.7:
		out.palatability = maxf(float(out.palatability), 0.7)
	if float(out.allelopathy_strength) > 0.05:
		if String(out.allelopathy_family) == "":
			var family_source: String = sid if sid != "" \
				else String(out.parent_lineage)
			out.allelopathy_family = "family:%s" % family_source
		# Legacy emitters gain the expected self/kin immunity on enrichment.
		out.allelopathy_resistance = maxf(
			float(out.allelopathy_resistance), 0.85)
	if out.asymmetry_seed == 0:
		var seed_key: String = "%s|%s|%s|%.2f" % [
			sid, String(out.parent_lineage), String(out.leaf_form), float(out.max_height)
		]
		var h: int = int(abs(seed_key.hash()))
		out.asymmetry_seed = h if h != 0 else 1
	return out


static func from_plant(p: Plant) -> Dictionary:
	return enrich({
		"max_height": p.max_height,
		"growth_rate": p.growth_rate,
		"nutrient_demand": p.nutrient_demand,
		"sway_amplitude": p.sway_amplitude,
		"leaf_form": p.leaf_form,
		"leaf_length": p.leaf_length,
		"leaf_size_mult": p.leaf_size_mult,
		"max_roots": p._max_roots,
		"variegation": p.variegation,
		"quilted": p.quilted,
		"wavy_edges": p.wavy_edges,
		"iridescence": p.iridescence,
		"underside_tone": p.underside_tone,
		"red_potential": p.red_potential,
		"co2_demand": p.co2_demand,
		"melt_susceptibility": p.melt_susceptibility,
		"has_plantlets": p.has_plantlets,
		"is_carpet": p.is_carpet,
		"whorled_leaves": p.whorled_leaves,
		"is_epiphyte": p.is_epiphyte,
		"emergent_growth": p.emergent_growth,
		"surface_pooling": p.surface_pooling,
		"monocarpic": p.monocarpic,
		"uses_flowering": p.uses_flowering,
		"latin_name": p.latin_name,
		"common_name": p.common_name,
		"species_id": p.species_id,
		"plant_name": p.plant_name,
		"generation": p.generation,
		"parent_lineage": p.parent_lineage,
		"parent_keys": p._parent_keys.duplicate(),
		"palatability": p.palatability,
		"leaf_thickness": p.leaf_thickness,
		"temp_opt": p.temp_opt,
		"allelopathy_strength": p.allelopathy_strength,
		"allelopathy_family": p.allelopathy_family,
		"allelopathy_resistance": p.allelopathy_resistance,
		"emersed_leaf_form": p.emersed_leaf_form,
		"dormancy_type": p.dormancy_type,
		"repro_mode": p.repro_mode,
		"asymmetry_seed": p.asymmetry_seed,
		"phyllotaxis": p.phyllotaxis,
		"whorl_count": p.whorl_count,
		"ls_angle": p.ls_angle,
		"ls_ratio": p.ls_ratio,
		"ls_depth": p.ls_depth,
		"etiolation_sensitivity": p.etiolation_sensitivity,
		"auxin_dominance": p.auxin_dominance,
		"vascular_transport_rate": p.vascular_transport_rate,
		"growth_curve_establishment": p.growth_curve_establishment,
		"growth_curve_acceleration": p.growth_curve_acceleration,
		"growth_curve_plateau": p.growth_curve_plateau,
		"ls_axiom": p.get("ls_axiom") if p.get("ls_axiom") != null else "",
		"ls_rule_f": p.get("ls_rule_f") if p.get("ls_rule_f") != null else "",
		"crown_fill": p.get("crown_fill") if p.get("crown_fill") != null else 0.0,
		"juvenile_leaf_form": p.juvenile_leaf_form,
		"adult_leaf_form": p.adult_leaf_form,
		"heteroblasty_node": p.heteroblasty_node,
		"reiteration_loss_threshold": p.reiteration_loss_threshold,
		"reiteration_capacity": p.reiteration_capacity,
		"root_foraging": p.root_foraging,
		"bulb_photoperiod_min": p.bulb_photoperiod_min,
		"bulb_photoperiod_max": p.bulb_photoperiod_max,
		"bulb_temp_min": p.bulb_temp_min,
		"bulb_temp_max": p.bulb_temp_max,
		"bulb_max_dormancy_s": p.bulb_max_dormancy_s,
	})


static func apply_to_plant(p: Plant, g: Dictionary) -> void:
	var e: Dictionary = enrich(g)
	p.max_height = int(e.max_height)
	p.growth_rate = float(e.growth_rate)
	p.nutrient_demand = float(e.nutrient_demand)
	p.sway_amplitude = float(e.sway_amplitude)
	p.leaf_form = String(e.leaf_form)
	p.leaf_length = int(e.leaf_length)
	p.leaf_size_mult = float(e.leaf_size_mult)
	p._max_roots = int(e.max_roots)
	p.variegation = float(e.variegation)
	p.quilted = bool(e.quilted)
	p.wavy_edges = bool(e.wavy_edges)
	p.iridescence = float(e.iridescence)
	p.underside_tone = e.underside_tone
	p.red_potential = float(e.red_potential)
	p.co2_demand = float(e.co2_demand)
	p.melt_susceptibility = float(e.melt_susceptibility)
	p.has_plantlets = bool(e.has_plantlets)
	p.is_carpet = bool(e.is_carpet)
	p.whorled_leaves = bool(e.whorled_leaves)
	p.is_epiphyte = bool(e.is_epiphyte)
	p.emergent_growth = bool(e.emergent_growth)
	p.surface_pooling = bool(e.surface_pooling)
	p.monocarpic = bool(e.monocarpic)
	p.uses_flowering = bool(e.uses_flowering)
	p.latin_name = String(e.latin_name)
	p.common_name = String(e.common_name)
	p.species_id = String(e.species_id)
	p.plant_name = String(e.plant_name)
	p.generation = int(e.generation)
	p.parent_lineage = String(e.parent_lineage)
	p._parent_keys = (e.parent_keys as Array).duplicate() if e.parent_keys is Array else []
	p.palatability = float(e.palatability)
	p.leaf_thickness = float(e.leaf_thickness)
	p.temp_opt = float(e.temp_opt)
	p.allelopathy_strength = float(e.allelopathy_strength)
	p.allelopathy_family = String(e.allelopathy_family)
	p.allelopathy_resistance = clampf(float(e.allelopathy_resistance), 0.0, 1.0)
	p.emersed_leaf_form = String(e.emersed_leaf_form)
	p.dormancy_type = String(e.dormancy_type)
	p.repro_mode = String(e.repro_mode)
	p.asymmetry_seed = int(e.asymmetry_seed)
	p.phyllotaxis = String(e.phyllotaxis)
	p.whorl_count = int(e.whorl_count)
	p.ls_angle = float(e.ls_angle)
	p.ls_ratio = float(e.ls_ratio)
	p.ls_depth = int(e.ls_depth)
	p.etiolation_sensitivity = clampf(float(e.etiolation_sensitivity), 0.0, 1.0)
	p.auxin_dominance = clampf(float(e.auxin_dominance), 0.0, 1.0)
	p.vascular_transport_rate = clampf(float(e.vascular_transport_rate), 0.0, 1.0)
	p.growth_curve_establishment = clampf(float(e.growth_curve_establishment), 0.1, 1.5)
	p.growth_curve_acceleration = clampf(float(e.growth_curve_acceleration), 0.0, 16.0)
	p.growth_curve_plateau = clampf(float(e.growth_curve_plateau), 0.1, 1.5)
	if p.get("ls_axiom") != null:
		p.set("ls_axiom", String(e.ls_axiom))
		p.set("ls_rule_f", String(e.ls_rule_f))
	if p.get("crown_fill") != null:
		p.set("crown_fill", clampf(float(e.crown_fill), 0.0, 1.0))
	p.juvenile_leaf_form = String(e.juvenile_leaf_form)
	p.adult_leaf_form = String(e.adult_leaf_form)
	p.heteroblasty_node = clampi(int(e.heteroblasty_node), 0, 64)
	p.reiteration_loss_threshold = clampf(float(e.reiteration_loss_threshold), 0.0, 0.9)
	p.reiteration_capacity = clampi(int(e.reiteration_capacity), 0, 4)
	p.root_foraging = clampf(float(e.root_foraging), 0.0, 1.0)
	p.bulb_photoperiod_min = clampf(float(e.bulb_photoperiod_min), -1.0, 1.0)
	p.bulb_photoperiod_max = clampf(float(e.bulb_photoperiod_max), -1.0, 1.0)
	p.bulb_temp_min = clampf(float(e.bulb_temp_min), -1.0, 1.0)
	p.bulb_temp_max = clampf(float(e.bulb_temp_max), -1.0, 1.0)
	p.bulb_max_dormancy_s = clampf(float(e.bulb_max_dormancy_s), 0.0, 86400.0)


static func duplicate_mutate(src: Dictionary, generation: int) -> Dictionary:
	# Naturalism #361 — all sexual/seed paths go through mutate().
	var out: Dictionary = mutate(src, REPRO_SEED)
	out.generation = generation
	return out


# Naturalism #361 — single mutation gate for every propagation mode.
# `mode` uses REPRO_* constants: seeds/spores mutate fully; fragments /
# plantlets / bulbils keep ~15% of that sigma (clonal conservation).
static func mutate(src: Dictionary, mode: String = REPRO_SEED) -> Dictionary:
	var out: Dictionary = enrich(src)
	var sigma: float = 1.0
	match mode:
		REPRO_FRAGMENT, REPRO_PLANTLET, REPRO_BULBIL:
			sigma = 0.15
		REPRO_SPORE:
			sigma = 0.85
		_:
			sigma = 1.0
	out.max_height = clampi(
		int(out.max_height) + int(round(_rng_signed(2.0) * sigma)), 4, 48)
	out.growth_rate = clampf(
		float(out.growth_rate) + _rng_signed(0.02) * sigma, 0.04, 0.48)
	out.sway_amplitude = clampf(
		float(out.sway_amplitude) + _rng_signed(0.04) * sigma, 0.06, 0.75)
	out.leaf_length = clampi(
		int(out.leaf_length) + int(round(_rng_signed(1.0) * sigma)), 2, 16)
	out.leaf_size_mult = clampf(
		float(out.leaf_size_mult) + _rng_signed(0.06) * sigma, 0.5, 1.8)
	out.red_potential = clampf(
		float(out.red_potential) + _rng_signed(0.04) * sigma, 0.0, 1.0)
	out.palatability = clampf(
		float(out.palatability) + _rng_signed(0.05) * sigma, 0.05, 1.0)
	out.co2_demand = clampf(
		float(out.co2_demand) + _rng_signed(0.03) * sigma, 0.05, 1.0)
	out.temp_opt = clampf(
		float(out.temp_opt) + _rng_signed(0.03) * sigma, 0.15, 0.9)
	out.allelopathy_resistance = clampf(
		float(out.allelopathy_resistance) + _rng_signed(0.025) * sigma, 0.0, 1.0)
	out.ls_angle = clampf(
		float(out.ls_angle) + _rng_signed(4.0) * sigma, 15.0, 55.0)
	out.ls_ratio = clampf(
		float(out.ls_ratio) + _rng_signed(0.04) * sigma, 0.45, 0.92)
	out.etiolation_sensitivity = clampf(
		float(out.etiolation_sensitivity) + _rng_signed(0.04) * sigma, 0.0, 1.0)
	out.auxin_dominance = clampf(
		float(out.auxin_dominance) + _rng_signed(0.04) * sigma, 0.0, 1.0)
	out.vascular_transport_rate = clampf(
		float(out.vascular_transport_rate) + _rng_signed(0.04) * sigma, 0.0, 1.0)
	out.growth_curve_establishment = clampf(
		float(out.growth_curve_establishment) + _rng_signed(0.05) * sigma, 0.1, 1.5)
	out.growth_curve_acceleration = clampf(
		float(out.growth_curve_acceleration) + _rng_signed(0.5) * sigma, 0.0, 16.0)
	out.growth_curve_plateau = clampf(
		float(out.growth_curve_plateau) + _rng_signed(0.05) * sigma, 0.1, 1.5)
	out.crown_fill = clampf(float(out.crown_fill) + _rng_signed(0.05) * sigma, 0.0, 1.0)
	# Macro-mutations only on full-strength sexual paths.
	if sigma >= 0.8 and randf() < 0.04 * sigma:
		var forms: Array[String] = ["column", "paddle", "ribbon", "lance", "needle"]
		out.leaf_form = forms[randi() % forms.size()]
		out.phyllotaxis = ""
	# Every individual gets its own asymmetry phase. Without this, offspring
	# inherited the parent's seed verbatim and a whole lineage presented the
	# same leaf face and the same node jitter — a clump of clones.
	if sigma >= 0.5 or randf() < 0.35:
		out.asymmetry_seed = randi()
	# Architecture sport: a rare heritable jump to a different leaf
	# arrangement. This is the trait that changes a lineage's silhouette
	# wholesale rather than nudging a number.
	if sigma >= 0.8 and randf() < 0.012:
		var arrangements: Array[String] = [
			DEFAULTS_PHYLLO_SPIRAL, DEFAULTS_PHYLLO_DISTICHOUS,
			DEFAULTS_PHYLLO_DECUSSATE, DEFAULTS_PHYLLO_WHORLED,
		]
		out.phyllotaxis = arrangements[randi() % arrangements.size()]
		out.whorl_count = 2 + randi() % 4
		out.plant_name = ""
	if String(out.ls_axiom) != "" and sigma >= 0.8 and randf() < 0.02:
		out.ls_angle = clampf(float(out.ls_angle) + _rng_signed(3.0), 15.0, 55.0)
	if int(out.heteroblasty_node) > 0:
		out.heteroblasty_node = clampi(
			int(out.heteroblasty_node) + int(round(_rng_signed(1.0) * sigma)), 1, 64)
	if float(out.reiteration_loss_threshold) > 0.0:
		out.reiteration_loss_threshold = clampf(
			float(out.reiteration_loss_threshold) + _rng_signed(0.03) * sigma, 0.1, 0.9)
	out.root_foraging = clampf(
		float(out.root_foraging) + _rng_signed(0.04) * sigma, 0.0, 1.0)
	if float(out.bulb_max_dormancy_s) > 0.0:
		out.bulb_max_dormancy_s = clampf(
			float(out.bulb_max_dormancy_s) + _rng_signed(300.0) * sigma, 120.0, 86400.0)
	# Variegation sport (#22)
	if sigma >= 0.8 and randf() < 0.003:
		out.variegation = randf_range(0.4, 0.82)
		out.plant_name = ""
	return out


# Naturalism #441 — normalized distance from species baseline / defaults.
# Continuous traits only; categorical mismatches add a fixed penalty.
static func drift_distance(g: Dictionary, baseline: Dictionary = {}) -> float:
	var a: Dictionary = enrich(g)
	var b: Dictionary = enrich(baseline) if not baseline.is_empty() else enrich({
		"species_id": String(a.get("species_id", "")),
		"leaf_form": String(a.get("leaf_form", "column")),
	})
	var acc: float = 0.0
	var n: float = 0.0
	var pairs: Array = [
		["max_height", 44.0],
		["growth_rate", 0.44],
		["sway_amplitude", 0.69],
		["leaf_length", 14.0],
		["leaf_size_mult", 1.3],
		["red_potential", 1.0],
		["palatability", 0.95],
		["co2_demand", 0.95],
		["temp_opt", 0.75],
		["ls_angle", 40.0],
		["ls_ratio", 0.47],
		["etiolation_sensitivity", 1.0],
		["auxin_dominance", 1.0],
		["vascular_transport_rate", 1.0],
		["growth_curve_establishment", 1.4],
		["growth_curve_acceleration", 16.0],
		["growth_curve_plateau", 1.4],
		["crown_fill", 1.0],
	]
	for p in pairs:
		var key: String = String(p[0])
		var span: float = float(p[1])
		acc += absf(float(a.get(key, 0.0)) - float(b.get(key, 0.0))) / maxf(span, 1e-4)
		n += 1.0
	if String(a.get("leaf_form", "")) != String(b.get("leaf_form", "")):
		acc += 0.35
		n += 1.0
	if String(a.get("phyllotaxis", "")) != String(b.get("phyllotaxis", "")) \
			and String(a.get("phyllotaxis", "")) != "" \
			and String(b.get("phyllotaxis", "")) != "":
		acc += 0.25
		n += 1.0
	return acc / maxf(n, 1.0)


static func blend(a: Dictionary, b: Dictionary, generation: int) -> Dictionary:
	var ea: Dictionary = enrich(a)
	var eb: Dictionary = enrich(b)
	var out: Dictionary = ea.duplicate(true)
	out.generation = generation
	out.species_id = ""
	out.plant_name = ""
	out.max_height = int(lerpf(float(ea.max_height), float(eb.max_height), 0.5))
	out.growth_rate = lerpf(float(ea.growth_rate), float(eb.growth_rate), 0.5)
	out.leaf_length = int(lerpf(float(ea.leaf_length), float(eb.leaf_length), 0.5))
	out.red_potential = lerpf(float(ea.red_potential), float(eb.red_potential), 0.5)
	out.co2_demand = lerpf(float(ea.co2_demand), float(eb.co2_demand), 0.5)
	out.palatability = lerpf(float(ea.palatability), float(eb.palatability), 0.5)
	out.leaf_thickness = lerpf(float(ea.leaf_thickness), float(eb.leaf_thickness), 0.5)
	out.etiolation_sensitivity = lerpf(
		float(ea.etiolation_sensitivity), float(eb.etiolation_sensitivity), 0.5)
	out.auxin_dominance = lerpf(float(ea.auxin_dominance), float(eb.auxin_dominance), 0.5)
	out.vascular_transport_rate = lerpf(
		float(ea.vascular_transport_rate), float(eb.vascular_transport_rate), 0.5)
	out.growth_curve_establishment = lerpf(
		float(ea.growth_curve_establishment), float(eb.growth_curve_establishment), 0.5)
	out.growth_curve_acceleration = lerpf(
		float(ea.growth_curve_acceleration), float(eb.growth_curve_acceleration), 0.5)
	out.growth_curve_plateau = lerpf(
		float(ea.growth_curve_plateau), float(eb.growth_curve_plateau), 0.5)
	out.crown_fill = lerpf(float(ea.crown_fill), float(eb.crown_fill), 0.5)
	out.allelopathy_strength = lerpf(float(ea.allelopathy_strength), float(eb.allelopathy_strength), 0.5)
	out.allelopathy_resistance = lerpf(
		float(ea.allelopathy_resistance), float(eb.allelopathy_resistance), 0.5)
	out.allelopathy_family = String(ea.allelopathy_family) \
		if randf() < 0.5 else String(eb.allelopathy_family)
	out.asymmetry_seed = randi()
	if randf() < 0.5:
		out.leaf_form = String(ea.leaf_form)
		out.phyllotaxis = String(ea.phyllotaxis)
		out.whorl_count = int(ea.whorl_count)
	else:
		out.leaf_form = String(eb.leaf_form)
		out.phyllotaxis = String(eb.phyllotaxis)
		out.whorl_count = int(eb.whorl_count)
	out.ls_axiom = String(ea.ls_axiom) if randf() < 0.5 else String(eb.ls_axiom)
	out.ls_rule_f = String(ea.ls_rule_f) if randf() < 0.5 else String(eb.ls_rule_f)
	out.juvenile_leaf_form = String(ea.juvenile_leaf_form) \
		if randf() < 0.5 else String(eb.juvenile_leaf_form)
	out.adult_leaf_form = String(ea.adult_leaf_form) \
		if randf() < 0.5 else String(eb.adult_leaf_form)
	out.heteroblasty_node = int(round(lerpf(
		float(ea.heteroblasty_node), float(eb.heteroblasty_node), 0.5)))
	out.reiteration_loss_threshold = lerpf(
		float(ea.reiteration_loss_threshold), float(eb.reiteration_loss_threshold), 0.5)
	out.reiteration_capacity = mini(int(ea.reiteration_capacity), int(eb.reiteration_capacity))
	out.root_foraging = lerpf(float(ea.root_foraging), float(eb.root_foraging), 0.5)
	for key in ["bulb_photoperiod_min", "bulb_photoperiod_max", "bulb_temp_min",
			"bulb_temp_max", "bulb_max_dormancy_s"]:
		out[key] = lerpf(float(ea[key]), float(eb[key]), 0.5)
	if randf() < 0.5:
		out.ramp_override = ea.get("ramp_override", [])
	else:
		out.ramp_override = eb.get("ramp_override", [])
	return out


static func outcross(a: Dictionary, b: Dictionary, generation: int) -> Dictionary:
	var blended: Dictionary = blend(a, b, generation)
	var parents: Array = []
	for source in [a, b]:
		var lineage: String = String(source.get(
			"plant_name", source.get("parent_lineage", "Founders")))
		if lineage != "" and not parents.has(lineage):
			parents.append(lineage)
	var keys: Array = []
	for source in [a, b]:
		var source_keys: Variant = source.get("parent_keys", [])
		if source_keys is Array:
			for key in source_keys:
				if key != "" and not keys.has(key) and keys.size() < 4:
					keys.append(key)
	blended.parent_lineage = " × ".join(parents) if not parents.is_empty() else "Founders"
	blended.parent_keys = keys
	var offspring: Dictionary = mutate(blended, REPRO_SEED)
	offspring.generation = generation
	offspring.parent_lineage = blended.parent_lineage
	offspring.parent_keys = keys
	return offspring


static func apply_grazing_selection(offspring: Dictionary,
		lifetime_pressure: float) -> Dictionary:
	var out: Dictionary = offspring.duplicate(true)
	var pressure: float = clampf(lifetime_pressure, 0.0, 1.0)
	if pressure <= 0.0:
		return out
	# Selection is applied once, after mutation/blend. The bounded defense
	# advantage carries an explicit inherited growth and nutrient cost.
	var defense_shift: float = pressure * 0.10
	out.palatability = clampf(
		float(out.get("palatability", DEFAULTS.palatability))
			- pressure * 0.12, 0.05, 1.0)
	out.leaf_thickness = clampf(
		float(out.get("leaf_thickness", DEFAULTS.leaf_thickness))
			+ defense_shift, 0.05, 1.0)
	out.growth_rate = clampf(
		float(out.get("growth_rate", DEFAULTS.growth_rate))
			- pressure * 0.04, 0.04, 0.48)
	out.nutrient_demand = clampf(
		float(out.get("nutrient_demand", DEFAULTS.nutrient_demand))
			+ pressure * 0.025, 0.01, 1.0)
	return out


static func _rng_range(lo: int, hi: int) -> int:
	return lo + randi() % maxi(1, hi - lo + 1)


static func _rng_signed(amp: float) -> float:
	return randf_range(-amp, amp)
