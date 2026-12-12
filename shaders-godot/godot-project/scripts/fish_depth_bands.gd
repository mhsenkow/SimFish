# Per-species water-column band: where in the column a species lives
# (0 = substrate top, 1 = surface) and how wide that band is.
#
# WATER-COLUMN CONTRACT (Holistic #081). One definition everywhere:
#   frac 0.0 = substrate top (World.SUBSTRATE_DEPTH / sim.substrate_top_y)
#   frac 1.0 = water surface (World.WATER_HEIGHT)
# Soft swim margins and dome ceilings are locomotion / footprint concerns;
# they must not redefine what a stored preferred_y_frac means. Use
# y_from_frac / frac_from_y for every placement, home, and probe reading.
#
# WHY THIS EXISTS. world._apply_founding_cohort_spread used to overwrite every
# founding fish's preferred_y_frac with an even 10%..86% ladder across the
# cohort, whatever the species, and the library's legacy preferred_y values put
# guppies, rasboras and glassdarts at 0.40-0.48 of the column anyway. Watched
# (dev/fish_behaviour_probe), guppy depth p10/p50/p90 was 0.23/0.39/0.87 and
# glassdart 0.24/0.47/0.83: every species filled the whole column and the tank
# read as one mixed cloud. Real planted tanks stratify - livebearers work the
# top third and the surface film, rasboras and embers the upper middle,
# rummy-noses the lower middle.
#
# DATA-DRIVEN. A genome can carry its own "depth_frac" (band centre) and
# "depth_band" (half-width, as a fraction of the column); BANDS below is the
# fallback keyed by species id, so species defined elsewhere (FISHLOOK's
# endler / rummy_nose / ember_tetra) stratify without editing their entries.
# An explicit per-fish "preferred_y_frac" (a save, a sphere-tank roll, an
# inherited fry value) still wins over both - this only decides where a
# species' founders are placed and how tightly they hold their layer.
extends RefCounted

const DEFAULT_HALF: float = 0.14

# species -> Vector2(centre_frac, half_width_frac)
# Centres are the intended living depth on the shared 0..1 column (no probe
# compensation offset). Saves that already store preferred_y_frac keep it.
# Complete 100-species ecological stratification (Holistic Pass III).
const BANDS: Dictionary = {
	# ── Surface & canopy (0.78–0.90) ─────────────────────────────────────────
	"marble_hatchetfish": Vector2(0.90, 0.06),
	"killifish": Vector2(0.86, 0.09),
	"endler": Vector2(0.84, 0.11),
	"danio": Vector2(0.82, 0.11),
	"white_cloud": Vector2(0.80, 0.11),
	"guppy": Vector2(0.80, 0.13),
	"mosquito_fish": Vector2(0.84, 0.10),
	"betta": Vector2(0.80, 0.13),
	"halfmoon_betta": Vector2(0.80, 0.13),
	"crowntail_betta": Vector2(0.80, 0.13),
	"freshwater_gar": Vector2(0.84, 0.09),
	"platy": Vector2(0.76, 0.13),
	"sunset_platy": Vector2(0.76, 0.13),
	"black_balloon_molly": Vector2(0.76, 0.13),
	"gold_balloon_molly": Vector2(0.76, 0.13),
	"marble_molly": Vector2(0.76, 0.13),
	"sailfin_molly": Vector2(0.78, 0.12),
	"swordtail": Vector2(0.76, 0.13),
	"black_swordtail": Vector2(0.76, 0.13),

	# ── Upper-mid & open-water schoolers (0.52–0.74) ─────────────────────────
	"green_chromis": Vector2(0.72, 0.12),
	"paradise_fish": Vector2(0.72, 0.12),
	"dwarf_gourami": Vector2(0.70, 0.13),
	"honey_gourami": Vector2(0.70, 0.13),
	"pearl_gourami": Vector2(0.68, 0.13),
	"sparkling_gourami": Vector2(0.68, 0.13),
	"boesemani_rainbow": Vector2(0.66, 0.13),
	"galaxy_rasbora": Vector2(0.64, 0.12),
	"chili_rasbora": Vector2(0.64, 0.12),
	"harlequin_rasbora": Vector2(0.60, 0.12),
	"lambchop": Vector2(0.60, 0.12),
	"scissortail": Vector2(0.64, 0.12),
	"neon_tetra": Vector2(0.58, 0.12),
	"cardinal_tetra": Vector2(0.56, 0.12),
	"black_neon": Vector2(0.58, 0.12),
	"glowlight": Vector2(0.56, 0.12),
	"penguin_tetra": Vector2(0.62, 0.12),
	"lemon_tetra": Vector2(0.56, 0.12),
	"congo_tetra": Vector2(0.60, 0.13),
	"ember_tetra": Vector2(0.52, 0.11),
	"firefish_goby": Vector2(0.56, 0.12),
	"angelfish": Vector2(0.58, 0.14),
	"discus": Vector2(0.54, 0.13),
	"severum": Vector2(0.50, 0.14),
	"cherry_barb": Vector2(0.54, 0.13),
	"tiger_barb": Vector2(0.56, 0.13),
	"silver_dollar": Vector2(0.54, 0.14),
	"fantail_goldfish": Vector2(0.58, 0.14),
	"bubble_eye_goldfish": Vector2(0.52, 0.13),

	# ── Lower-mid, reef & structure cruisers (0.34–0.50) ─────────────────────
	"glassdart": Vector2(0.44, 0.12),
	"rummy_nose": Vector2(0.36, 0.11),
	"glass_cat": Vector2(0.48, 0.11),
	"blue_hippo_tang": Vector2(0.48, 0.14),
	"yellow_tang": Vector2(0.46, 0.14),
	"coral_beauty": Vector2(0.42, 0.13),
	"clownfish": Vector2(0.42, 0.13),
	"reef_fish": Vector2(0.46, 0.13),
	"royal_gramma": Vector2(0.38, 0.12),
	"pajama_cardinal": Vector2(0.42, 0.11),
	"pufferfish": Vector2(0.46, 0.13),
	"pea_puffer": Vector2(0.44, 0.13),
	"figure_eight_puffer": Vector2(0.46, 0.13),
	"yellow_lab": Vector2(0.38, 0.13),
	"demasoni": Vector2(0.36, 0.12),
	"acei": Vector2(0.46, 0.13),
	"peacock": Vector2(0.42, 0.13),
	"frontosa": Vector2(0.36, 0.13),
	"oscar": Vector2(0.48, 0.14),
	"flowerhorn": Vector2(0.48, 0.14),
	"snakehead": Vector2(0.44, 0.14),
	"convict": Vector2(0.34, 0.12),
	"firemouth": Vector2(0.36, 0.12),
	"jewel": Vector2(0.36, 0.12),
	"ram": Vector2(0.34, 0.11),
	"krib": Vector2(0.32, 0.11),
	"apisto": Vector2(0.32, 0.11),
	"peacock_gudgeon": Vector2(0.36, 0.11),

	# ── Benthic & substrate dwellers (0.10–0.24) ─────────────────────────────
	"red_tail_shark": Vector2(0.24, 0.11),
	"clown_loach": Vector2(0.20, 0.10),
	"yoyo_loach": Vector2(0.20, 0.10),
	"otocinclus": Vector2(0.22, 0.12),
	"mudsifter": Vector2(0.18, 0.09),
	"corydoras": Vector2(0.14, 0.08),
	"panda_cory": Vector2(0.14, 0.08),
	"julii_cory": Vector2(0.14, 0.08),
	"pygmy_cory": Vector2(0.22, 0.11),
	"sterbai_cory": Vector2(0.14, 0.08),
	"bristlenose_pleco": Vector2(0.14, 0.09),
	"hillstream_loach": Vector2(0.12, 0.08),
	"panda_garra": Vector2(0.16, 0.09),
	"kuhli_loach": Vector2(0.10, 0.07),
	"synodontis": Vector2(0.18, 0.10),
	"upside_down_cat": Vector2(0.24, 0.12),
	"goby": Vector2(0.14, 0.08),
	"bumblebee_goby": Vector2(0.14, 0.08),
	"dragon_goby": Vector2(0.10, 0.07),
	"watchman_goby": Vector2(0.12, 0.08),
	"mandarin_dragonet": Vector2(0.16, 0.09),
	"black_ghost_knifefish": Vector2(0.24, 0.11),
	"ropefish": Vector2(0.16, 0.09),
	"reedfish": Vector2(0.16, 0.09),
}


static func stratum_label(centre: float) -> String:
	if centre >= 0.75:
		return "Surface"
	if centre >= 0.52:
		return "Upper-mid"
	if centre >= 0.28:
		return "Midwater"
	return "Benthic"


# Absolute Y for a column fraction. floor_y = substrate top, surface_y = meniscus.
static func y_from_frac(frac: float, floor_y: float, surface_y: float) -> float:
	return lerpf(floor_y, surface_y, clampf(frac, 0.0, 1.0))


# Column fraction for an absolute Y. Matches y_from_frac as its inverse.
static func frac_from_y(y: float, floor_y: float, surface_y: float) -> float:
	return clampf((y - floor_y) / maxf(surface_y - floor_y, 0.5), 0.0, 1.0)


# Band for a genome; x < 0 means "no species band - use the legacy
# preferred_y". y is always a usable half-width.
static func band_for(genome: Dictionary) -> Vector2:
	var raw_sp: String = String(genome.get("species", ""))
	var canon_sp: String = SpeciesCatalog.canonical_key(raw_sp)
	var b: Vector2 = BANDS.get(canon_sp, Vector2(-1.0, DEFAULT_HALF))
	if genome.has("depth_frac"):
		b.x = clampf(float(genome["depth_frac"]), 0.05, 0.95)
	if genome.has("depth_band"):
		b.y = clampf(float(genome["depth_band"]), 0.03, 0.45)
	return b


static func has_band(genome: Dictionary) -> bool:
	return band_for(genome).x >= 0.0


# Centre of the band, falling back to the legacy absolute preferred_y mapped
# through the reference column the species library was calibrated against.
static func centre_frac(genome: Dictionary, ref_substrate_y: float, ref_column: float) -> float:
	var b: Vector2 = band_for(genome)
	if b.x >= 0.0:
		return b.x
	var legacy: float = float(genome.get("preferred_y", 3.5))
	return clampf((legacy - ref_substrate_y) / maxf(ref_column, 0.5), 0.05, 0.95)


# Where founder i of count sits: a ladder across the species band (not the
# whole column), with a little jitter so the ladder does not read as rungs.
static func cohort_frac(genome: Dictionary, i: int, count: int, jitter: float,
		ref_substrate_y: float, ref_column: float) -> float:
	var half: float = band_for(genome).y
	var t: float = float(i) / float(maxi(count - 1, 1)) * 2.0 - 1.0
	return clampf(centre_frac(genome, ref_substrate_y, ref_column)
		+ t * half * 0.85 + jitter * half * 0.35, 0.06, 0.94)


# Vertical territory radius (world units) for a banded species: the fish may
# wander roughly its band's half-width before the home pull firms up.
static func home_y_radius(genome: Dictionary, column: float) -> float:
	return clampf(band_for(genome).y * column * 0.72, 0.25, 2.5)
