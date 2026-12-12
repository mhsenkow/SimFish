# PA-D01 — library + enrich repro_mode honesty by guild.
# Anubias → rhizome; ferns/moss → spore; stems → fragment.
extends SceneTree

const RealSpeciesLibrary = preload("res://scripts/real_species_library.gd")


func _init() -> void:
	var t := TestSupport.Suite.new("smoke_repro_mode_honesty")

	# Enrich from species_id alone (no library pin) — guild detectors.
	var anubias: Dictionary = PlantGenome.enrich({"species_id": "anubias_nana"})
	t.equals(String(anubias.repro_mode), PlantGenome.REPRO_RHIZOME,
		"anubias_nana enrich → rhizome")
	t.equals(String(anubias.repro_mode_secondary), PlantGenome.REPRO_SEED,
		"anubias secondary seed")

	var buce: Dictionary = PlantGenome.enrich({"species_id": "buce_kedagang"})
	t.equals(String(buce.repro_mode), PlantGenome.REPRO_FRAGMENT,
		"buce enrich → fragment")

	var fern: Dictionary = PlantGenome.enrich({"species_id": "java_fern"})
	t.equals(String(fern.repro_mode), PlantGenome.REPRO_SPORE,
		"java_fern enrich → spore (not fern* prefix)")
	t.check(not bool(fern.uses_flowering), "java_fern never flowers")

	var bolbitis: Dictionary = PlantGenome.enrich({"species_id": "bolbitis"})
	t.equals(String(bolbitis.repro_mode), PlantGenome.REPRO_SPORE,
		"bolbitis enrich → spore")

	var microsorum: Dictionary = PlantGenome.enrich({"species_id": "microsorum_narrow"})
	t.equals(String(microsorum.repro_mode), PlantGenome.REPRO_SPORE,
		"microsorum enrich → spore")

	var stem: Dictionary = PlantGenome.enrich({"species_id": "rotala_rotundifolia"})
	t.equals(String(stem.repro_mode), PlantGenome.REPRO_FRAGMENT,
		"rotala enrich → fragment (not stem* prefix)")
	t.equals(String(stem.repro_mode_secondary), PlantGenome.REPRO_SEED,
		"stem secondary seed")

	var moss: Dictionary = PlantGenome.enrich({"species_id": "java_moss"})
	t.equals(String(moss.repro_mode), PlantGenome.REPRO_SPORE,
		"java_moss enrich → spore")

	# Library pins survive enrich (pinned value kept).
	var pin_keep: Dictionary = PlantGenome.enrich({
		"species_id": "anubias_barteri",
		"repro_mode": PlantGenome.REPRO_RHIZOME,
	})
	t.equals(String(pin_keep.repro_mode), PlantGenome.REPRO_RHIZOME,
		"library pin rhizome survives enrich")

	# Explicit fragment pin on Anubias is honored (alias / ritual path).
	var frag_pin: Dictionary = PlantGenome.enrich({
		"species_id": "anubias_nana",
		"repro_mode": PlantGenome.REPRO_FRAGMENT,
	})
	t.equals(String(frag_pin.repro_mode), PlantGenome.REPRO_FRAGMENT,
		"explicit fragment pin not overwritten")

	# Catalog: every anubias / fern / stem entry carries the honest primary.
	var by_cat: Dictionary = {
		"anubias": PlantGenome.REPRO_RHIZOME,
		"fern": PlantGenome.REPRO_SPORE,
		"stem": PlantGenome.REPRO_FRAGMENT,
		"buce": PlantGenome.REPRO_FRAGMENT,
		"moss": PlantGenome.REPRO_SPORE,
	}
	var checked: int = 0
	for entry_v in RealSpeciesLibrary.entries():
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v
		var cat: String = String(entry.get("category", ""))
		var eid: String = String(entry.get("id", ""))
		var want: String = String(by_cat.get(cat, ""))
		if eid.begins_with("anubias"):
			want = PlantGenome.REPRO_RHIZOME
		elif eid.begins_with("microsorum") or eid == "subwassertang":
			want = PlantGenome.REPRO_SPORE
		if want == "":
			continue
		var genome: Dictionary = entry.get("genome", {}) as Dictionary
		t.equals(String(genome.get("repro_mode", "")), want,
			"library %s (%s) pins %s" % [eid, cat, want])
		var enriched: Dictionary = PlantGenome.enrich({
			"species_id": eid,
			"category": cat,
			"repro_mode": genome.get("repro_mode", ""),
			"repro_mode_secondary": genome.get("repro_mode_secondary", ""),
			"is_epiphyte": genome.get("is_epiphyte", false),
			"is_carpet": genome.get("is_carpet", false),
			"has_plantlets": genome.get("has_plantlets", false),
			"leaf_form": genome.get("leaf_form", "column"),
		})
		t.equals(String(enriched.repro_mode), want,
			"enrich library %s → %s" % [eid, want])
		checked += 1
	t.check(checked >= 30, "checked ≥30 catalog guild entries (got %d)" % checked)

	# Rhizome mutate uses clonal sigma (same band as fragment).
	var base: Dictionary = PlantGenome.enrich({"species_id": "anubias_nana", "max_height": 8})
	var kid: Dictionary = PlantGenome.mutate(base, PlantGenome.REPRO_RHIZOME)
	t.check(kid.has("repro_mode"), "rhizome mutate returns genome")

	quit(t.finish())
