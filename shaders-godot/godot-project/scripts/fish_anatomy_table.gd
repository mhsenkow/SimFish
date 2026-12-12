extends RefCounted
class_name FishAnatomyTable

# VISUAL_TRUTH #020 / #248 — per-family silhouette bands (FISH_FORM_SPEC.md).
# Eye height h is pupil centre on the head side view: 0 = ventral lip, 1 = dorsal.

const FAMILIES: Dictionary = {
	"characin": {"eye_h": Vector2(0.50, 0.58), "snout_fwd": 0.0},
	"cyprinid": {"eye_h": Vector2(0.50, 0.56), "snout_fwd": 0.0},
	"livebearer": {"eye_h": Vector2(0.52, 0.60), "snout_fwd": 0.02},
	"killifish": {"eye_h": Vector2(0.58, 0.66), "snout_fwd": 0.04},
	"anabantoid": {"eye_h": Vector2(0.54, 0.62), "snout_fwd": 0.03},
	"angel_disc": {"eye_h": Vector2(0.50, 0.58), "snout_fwd": 0.06},
	"cichlid": {"eye_h": Vector2(0.48, 0.56), "snout_fwd": 0.08},
	"loach": {"eye_h": Vector2(0.44, 0.52), "snout_fwd": -0.02},
	"cory": {"eye_h": Vector2(0.46, 0.54), "snout_fwd": -0.04},
	"suckermouth": {"eye_h": Vector2(0.42, 0.50), "snout_fwd": -0.02},
	"hillstream": {"eye_h": Vector2(0.44, 0.52), "snout_fwd": 0.0},
	"globiform": {"eye_h": Vector2(0.60, 0.68), "snout_fwd": 0.10},
	"goby": {"eye_h": Vector2(0.54, 0.62), "snout_fwd": 0.02},
	"predator_longjaw": {"eye_h": Vector2(0.50, 0.58), "snout_fwd": 0.14},
	"ribbon_cat": {"eye_h": Vector2(0.50, 0.56), "snout_fwd": 0.05},
	"shark_cyprinid": {"eye_h": Vector2(0.48, 0.55), "snout_fwd": 0.04},
	"reef_damsel": {"eye_h": Vector2(0.50, 0.58), "snout_fwd": 0.04},
	"reef_tang": {"eye_h": Vector2(0.52, 0.60), "snout_fwd": 0.06},
	"default": {"eye_h": Vector2(0.50, 0.58), "snout_fwd": 0.0},
}


static func eye_line(family: String, snout_length_factor: float, _head_proportion: float,
		v: float, hp: float) -> Dictionary:
	var fam_key: String = family if FAMILIES.has(family) else "default"
	var band: Dictionary = FAMILIES[fam_key]
	var eye_h: float = (float(band["eye_h"].x) + float(band["eye_h"].y)) * 0.5
	var head_h: float = v * 0.9 * hp
	var eye_y: float = (eye_h - 0.5) * head_h
	var snout_fwd: float = float(band["snout_fwd"])
	var snout_push: float = maxf(0.0, snout_length_factor - 1.0) * v * 0.24 * hp
	var eye_z: float = -2.38 * v - (snout_fwd + snout_push)
	var eye_x: float = v * 0.475 * hp
	return {"eye_x": eye_x, "eye_y": eye_y, "eye_z": eye_z}