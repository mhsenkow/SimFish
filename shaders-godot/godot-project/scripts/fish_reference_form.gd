extends RefCounted

# Photo-observed contours, sampled into stepped voxel cross-sections.
# Z is nose -> peduncle; Y is height. No photo textures or separate runtime.
# Sources and diagnostic captures: docs/FISH_FORM_SPEC.md.
const PROFILES: Dictionary = {
	"bubble_eye_goldfish": {"top": [0.18, 0.48, 0.86, 1.02, 0.92, 0.62, 0.28, 0.16], "bottom": [0.15, 0.38, 0.78, 0.94, 0.90, 0.66, 0.30, 0.16], "width": 0.78, "eye": Vector2(-2.62, 0.43), "depth": 1.48, "length": 0.76},
	"fantail_goldfish": {"top": [0.18, 0.50, 0.90, 1.06, 0.96, 0.66, 0.30, 0.16], "bottom": [0.15, 0.40, 0.82, 0.98, 0.92, 0.68, 0.30, 0.16], "width": 0.74, "eye": Vector2(-2.58, 0.28), "depth": 1.52, "length": 0.82},
	"black_balloon_molly": {"top": [0.12, 0.30, 0.53, 0.65, 0.58, 0.39, 0.21, 0.14], "bottom": [0.12, 0.48, 0.91, 1.05, 0.96, 0.65, 0.28, 0.14], "width": 0.52, "eye": Vector2(-2.57, 0.16), "depth": 1.46, "length": 0.78},
	"gold_balloon_molly": {"top": [0.12, 0.30, 0.53, 0.65, 0.58, 0.39, 0.21, 0.14], "bottom": [0.12, 0.48, 0.91, 1.05, 0.96, 0.65, 0.28, 0.14], "width": 0.52, "eye": Vector2(-2.57, 0.16), "depth": 1.42, "length": 0.80},
	"oscar": {"top": [0.23, 0.53, 0.81, 0.96, 0.94, 0.81, 0.50, 0.25], "bottom": [0.20, 0.48, 0.75, 0.86, 0.85, 0.73, 0.48, 0.25], "width": 0.53, "eye": Vector2(-2.52, 0.31), "depth": 1.62, "length": 0.90},
	"neon_tetra": {"top": [0.10, 0.27, 0.36, 0.36, 0.31, 0.24, 0.14, 0.08], "bottom": [0.10, 0.28, 0.38, 0.37, 0.29, 0.20, 0.12, 0.08], "width": 0.23, "eye": Vector2(-2.55, 0.02), "depth": 0.76, "length": 1.18},
	"rummy_nose": {"top": [0.10, 0.25, 0.35, 0.37, 0.32, 0.24, 0.14, 0.08], "bottom": [0.09, 0.25, 0.35, 0.35, 0.28, 0.20, 0.12, 0.08], "width": 0.23, "eye": Vector2(-2.56, 0.03), "depth": 0.80, "length": 1.15},
	"clownfish": {"top": [0.20, 0.47, 0.62, 0.69, 0.64, 0.49, 0.30, 0.17], "bottom": [0.16, 0.40, 0.53, 0.56, 0.53, 0.42, 0.26, 0.17], "width": 0.39, "eye": Vector2(-2.57, 0.20), "depth": 1.22, "length": 0.94},
	"yellow_tang": {"top": [0.12, 0.37, 0.90, 1.17, 1.22, 1.03, 0.63, 0.18], "bottom": [0.10, 0.41, 0.85, 1.05, 1.09, 0.95, 0.57, 0.18], "width": 0.28, "eye": Vector2(-2.20, 0.37), "depth": 1.72, "length": 0.86},
	"angelfish": {"top": [0.10, 0.38, 0.92, 1.38, 1.48, 1.18, 0.66, 0.18], "bottom": [0.10, 0.42, 0.96, 1.38, 1.44, 1.12, 0.62, 0.18], "width": 0.22, "eye": Vector2(-2.30, 0.24), "depth": 1.75, "length": 0.85},
	"discus": {"top": [0.18, 0.62, 1.12, 1.36, 1.38, 1.20, 0.78, 0.22], "bottom": [0.16, 0.60, 1.10, 1.34, 1.36, 1.18, 0.76, 0.22], "width": 0.24, "eye": Vector2(-2.40, 0.26), "depth": 1.92, "length": 0.82},
	"betta": {"top": [0.12, 0.30, 0.44, 0.50, 0.47, 0.38, 0.25, 0.16], "bottom": [0.10, 0.32, 0.46, 0.52, 0.48, 0.38, 0.24, 0.15], "width": 0.30, "eye": Vector2(-2.55, 0.12), "depth": 1.22, "length": 0.92},
	"halfmoon_betta": {"top": [0.12, 0.30, 0.45, 0.51, 0.48, 0.39, 0.26, 0.17], "bottom": [0.10, 0.32, 0.47, 0.52, 0.49, 0.39, 0.25, 0.16], "width": 0.30, "eye": Vector2(-2.55, 0.12), "depth": 1.15, "length": 1.00},
	"crowntail_betta": {"top": [0.12, 0.30, 0.44, 0.50, 0.47, 0.38, 0.25, 0.16], "bottom": [0.10, 0.32, 0.46, 0.51, 0.48, 0.38, 0.24, 0.15], "width": 0.29, "eye": Vector2(-2.55, 0.12), "depth": 1.08, "length": 1.00},
	"pea_puffer": {"top": [0.22, 0.58, 0.82, 0.86, 0.74, 0.48, 0.24, 0.13], "bottom": [0.18, 0.52, 0.76, 0.80, 0.68, 0.42, 0.20, 0.12], "width": 0.68, "eye": Vector2(-2.42, 0.36), "depth": 1.20, "length": 1.00},
	"pufferfish": {"top": [0.24, 0.62, 0.90, 0.96, 0.82, 0.52, 0.26, 0.14], "bottom": [0.20, 0.58, 0.84, 0.90, 0.78, 0.48, 0.22, 0.13], "width": 0.76, "eye": Vector2(-2.40, 0.38), "depth": 1.55, "length": 0.65},
	"corydoras": {"top": [0.16, 0.56, 0.82, 0.78, 0.62, 0.42, 0.24, 0.14], "bottom": [0.14, 0.24, 0.26, 0.26, 0.24, 0.20, 0.15, 0.12], "width": 0.46, "eye": Vector2(-2.38, 0.30), "depth": 1.10, "length": 1.10},
	"panda_cory": {"top": [0.16, 0.56, 0.82, 0.78, 0.62, 0.42, 0.24, 0.14], "bottom": [0.14, 0.24, 0.26, 0.26, 0.24, 0.20, 0.15, 0.12], "width": 0.46, "eye": Vector2(-2.38, 0.30), "depth": 1.15, "length": 1.00},
	"clown_loach": {"top": [0.14, 0.44, 0.68, 0.76, 0.66, 0.48, 0.28, 0.16], "bottom": [0.12, 0.20, 0.24, 0.26, 0.24, 0.20, 0.16, 0.13], "width": 0.38, "eye": Vector2(-2.40, 0.22), "depth": 1.15, "length": 1.00},
	"flowerhorn": {"top": [0.34, 0.94, 1.06, 0.96, 0.90, 0.76, 0.46, 0.24], "bottom": [0.20, 0.48, 0.74, 0.84, 0.82, 0.68, 0.44, 0.22], "width": 0.54, "eye": Vector2(-2.46, 0.24), "depth": 1.55, "length": 1.00},
	"swordtail": {"top": [0.11, 0.28, 0.41, 0.44, 0.39, 0.30, 0.20, 0.13], "bottom": [0.10, 0.28, 0.44, 0.48, 0.42, 0.30, 0.19, 0.13], "width": 0.30, "eye": Vector2(-2.58, 0.09), "depth": 0.96, "length": 1.28},
	"pearl_gourami": {"top": [0.12, 0.36, 0.58, 0.72, 0.68, 0.52, 0.32, 0.16], "bottom": [0.12, 0.38, 0.64, 0.78, 0.74, 0.56, 0.34, 0.16], "width": 0.28, "eye": Vector2(-2.52, 0.16), "depth": 1.52, "length": 1.00},
	"ram": {"top": [0.16, 0.46, 0.76, 0.88, 0.80, 0.58, 0.32, 0.17], "bottom": [0.14, 0.38, 0.64, 0.74, 0.68, 0.50, 0.28, 0.16], "width": 0.34, "eye": Vector2(-2.48, 0.24), "depth": 1.44, "length": 0.94},
	"apisto": {"top": [0.14, 0.38, 0.60, 0.68, 0.62, 0.46, 0.26, 0.15], "bottom": [0.12, 0.32, 0.52, 0.58, 0.52, 0.38, 0.22, 0.14], "width": 0.30, "eye": Vector2(-2.50, 0.18), "depth": 1.26, "length": 1.02},
	"cardinal_tetra": {"top": [0.10, 0.27, 0.36, 0.36, 0.31, 0.24, 0.14, 0.08], "bottom": [0.10, 0.28, 0.38, 0.37, 0.29, 0.20, 0.12, 0.08], "width": 0.23, "eye": Vector2(-2.55, 0.02), "depth": 0.78, "length": 1.18},
	"ember_tetra": {"top": [0.11, 0.30, 0.44, 0.46, 0.38, 0.26, 0.14, 0.08], "bottom": [0.10, 0.30, 0.44, 0.44, 0.34, 0.22, 0.12, 0.08], "width": 0.24, "eye": Vector2(-2.54, 0.05), "depth": 0.88, "length": 1.04},
	"congo_tetra": {"top": [0.14, 0.40, 0.62, 0.68, 0.60, 0.42, 0.22, 0.12], "bottom": [0.12, 0.38, 0.60, 0.64, 0.54, 0.38, 0.20, 0.12], "width": 0.28, "eye": Vector2(-2.50, 0.14), "depth": 1.32, "length": 1.06},
	"harlequin_rasbora": {"top": [0.11, 0.32, 0.52, 0.58, 0.50, 0.34, 0.18, 0.10], "bottom": [0.10, 0.30, 0.50, 0.54, 0.44, 0.28, 0.15, 0.10], "width": 0.24, "eye": Vector2(-2.52, 0.08), "depth": 1.05, "length": 1.00},
	"tiger_barb": {"top": [0.14, 0.44, 0.78, 0.90, 0.80, 0.56, 0.28, 0.14], "bottom": [0.12, 0.40, 0.72, 0.82, 0.72, 0.48, 0.24, 0.14], "width": 0.34, "eye": Vector2(-2.48, 0.16), "depth": 1.48, "length": 0.92},
	"guppy": {"top": [0.10, 0.26, 0.38, 0.42, 0.38, 0.28, 0.18, 0.12], "bottom": [0.09, 0.28, 0.44, 0.48, 0.40, 0.28, 0.18, 0.12], "width": 0.26, "eye": Vector2(-2.58, 0.08), "depth": 0.88, "length": 1.06},
	"platy": {"top": [0.14, 0.38, 0.60, 0.66, 0.60, 0.44, 0.26, 0.15], "bottom": [0.12, 0.40, 0.66, 0.72, 0.64, 0.46, 0.26, 0.15], "width": 0.36, "eye": Vector2(-2.54, 0.14), "depth": 1.24, "length": 0.92},
	"sailfin_molly": {"top": [0.14, 0.38, 0.58, 0.66, 0.62, 0.48, 0.30, 0.18], "bottom": [0.12, 0.36, 0.58, 0.64, 0.58, 0.44, 0.28, 0.17], "width": 0.36, "eye": Vector2(-2.54, 0.16), "depth": 1.32, "length": 1.04},
	"dwarf_gourami": {"top": [0.14, 0.44, 0.74, 0.86, 0.82, 0.64, 0.36, 0.18], "bottom": [0.14, 0.46, 0.78, 0.90, 0.84, 0.66, 0.36, 0.18], "width": 0.30, "eye": Vector2(-2.50, 0.18), "depth": 1.56, "length": 0.90},
	"honey_gourami": {"top": [0.13, 0.40, 0.66, 0.76, 0.72, 0.56, 0.32, 0.16], "bottom": [0.13, 0.42, 0.70, 0.80, 0.74, 0.58, 0.32, 0.16], "width": 0.28, "eye": Vector2(-2.50, 0.16), "depth": 1.38, "length": 0.92},
	"bristlenose_pleco": {"top": [0.18, 0.46, 0.66, 0.68, 0.56, 0.40, 0.24, 0.14], "bottom": [0.14, 0.20, 0.22, 0.22, 0.20, 0.16, 0.13, 0.10], "width": 0.56, "eye": Vector2(-2.34, 0.28), "depth": 1.12, "length": 1.18},
	"kuhli": {"top": [0.10, 0.22, 0.26, 0.26, 0.25, 0.22, 0.18, 0.12], "bottom": [0.09, 0.16, 0.18, 0.18, 0.17, 0.16, 0.14, 0.10], "width": 0.20, "eye": Vector2(-2.58, 0.08), "depth": 0.64, "length": 1.48},
	"danio": {"top": [0.10, 0.24, 0.34, 0.36, 0.32, 0.24, 0.14, 0.08], "bottom": [0.09, 0.24, 0.34, 0.34, 0.28, 0.20, 0.12, 0.08], "width": 0.22, "eye": Vector2(-2.58, 0.04), "depth": 0.78, "length": 1.24},
	"red_tail_shark": {"top": [0.12, 0.34, 0.54, 0.62, 0.52, 0.38, 0.24, 0.14], "bottom": [0.10, 0.20, 0.24, 0.26, 0.24, 0.20, 0.15, 0.12], "width": 0.30, "eye": Vector2(-2.46, 0.16), "depth": 1.16, "length": 1.22},
	"rainbow_shark": {"top": [0.12, 0.34, 0.54, 0.62, 0.52, 0.38, 0.24, 0.14], "bottom": [0.10, 0.20, 0.24, 0.26, 0.24, 0.20, 0.15, 0.12], "width": 0.30, "eye": Vector2(-2.46, 0.16), "depth": 1.16, "length": 1.22},
	"killifish": {"top": [0.10, 0.24, 0.34, 0.38, 0.38, 0.32, 0.22, 0.14], "bottom": [0.09, 0.24, 0.36, 0.40, 0.38, 0.30, 0.20, 0.14], "width": 0.26, "eye": Vector2(-2.58, 0.10), "depth": 0.92, "length": 1.16},
	"hatchetfish": {"top": [0.12, 0.20, 0.24, 0.24, 0.22, 0.18, 0.14, 0.10], "bottom": [0.14, 0.64, 1.08, 1.16, 0.94, 0.56, 0.26, 0.12], "width": 0.18, "eye": Vector2(-2.48, 0.10), "depth": 1.54, "length": 0.90},
	"frontosa": {"top": [0.32, 0.88, 1.02, 0.98, 0.88, 0.72, 0.44, 0.22], "bottom": [0.18, 0.42, 0.64, 0.72, 0.68, 0.56, 0.36, 0.20], "width": 0.48, "eye": Vector2(-2.44, 0.26), "depth": 1.58, "length": 1.02},
	"yellow_lab": {"top": [0.14, 0.40, 0.62, 0.70, 0.64, 0.48, 0.28, 0.16], "bottom": [0.12, 0.34, 0.54, 0.60, 0.54, 0.40, 0.24, 0.15], "width": 0.34, "eye": Vector2(-2.48, 0.18), "depth": 1.30, "length": 1.04},
	"demasoni": {"top": [0.14, 0.38, 0.58, 0.66, 0.60, 0.46, 0.26, 0.15], "bottom": [0.12, 0.32, 0.50, 0.56, 0.50, 0.38, 0.22, 0.14], "width": 0.32, "eye": Vector2(-2.48, 0.18), "depth": 1.24, "length": 1.04},
	"hillstream_loach": {"top": [0.12, 0.30, 0.42, 0.44, 0.38, 0.28, 0.18, 0.11], "bottom": [0.08, 0.12, 0.14, 0.14, 0.13, 0.11, 0.09, 0.08], "width": 0.66, "eye": Vector2(-2.34, 0.22), "depth": 0.82, "length": 1.12},
	"figure_eight_puffer": {"top": [0.22, 0.60, 0.86, 0.90, 0.78, 0.50, 0.24, 0.13], "bottom": [0.18, 0.54, 0.80, 0.84, 0.72, 0.44, 0.20, 0.12], "width": 0.72, "eye": Vector2(-2.42, 0.36), "depth": 1.38, "length": 0.86},
	"severum": {"top": [0.18, 0.56, 0.98, 1.22, 1.20, 0.98, 0.58, 0.20], "bottom": [0.16, 0.52, 0.92, 1.14, 1.12, 0.92, 0.54, 0.20], "width": 0.32, "eye": Vector2(-2.42, 0.24), "depth": 1.78, "length": 0.88},
	"yoyo_loach": {"top": [0.14, 0.40, 0.62, 0.68, 0.58, 0.42, 0.24, 0.14], "bottom": [0.11, 0.20, 0.24, 0.26, 0.24, 0.20, 0.15, 0.12], "width": 0.34, "eye": Vector2(-2.42, 0.20), "depth": 1.08, "length": 1.06},
	"glassdart": {"top": [0.09, 0.22, 0.32, 0.34, 0.28, 0.20, 0.12, 0.08], "bottom": [0.09, 0.22, 0.34, 0.36, 0.30, 0.20, 0.12, 0.08], "width": 0.19, "eye": Vector2(-2.58, 0.04), "depth": 0.74, "length": 1.22},
	"mudsifter": {"top": [0.15, 0.42, 0.64, 0.66, 0.54, 0.38, 0.22, 0.13], "bottom": [0.12, 0.20, 0.22, 0.22, 0.20, 0.16, 0.13, 0.10], "width": 0.44, "eye": Vector2(-2.40, 0.24), "depth": 1.04, "length": 1.12},
	"endler": {"top": [0.09, 0.23, 0.34, 0.38, 0.34, 0.25, 0.16, 0.11], "bottom": [0.08, 0.24, 0.38, 0.42, 0.36, 0.25, 0.16, 0.11], "width": 0.24, "eye": Vector2(-2.58, 0.07), "depth": 0.82, "length": 1.08},
	"otocinclus": {"top": [0.11, 0.30, 0.44, 0.46, 0.38, 0.26, 0.16, 0.10], "bottom": [0.09, 0.14, 0.16, 0.16, 0.15, 0.13, 0.10, 0.08], "width": 0.32, "eye": Vector2(-2.44, 0.16), "depth": 0.76, "length": 1.18},
	"reef_fish": {"top": [0.16, 0.48, 0.80, 0.94, 0.90, 0.70, 0.40, 0.18], "bottom": [0.14, 0.44, 0.74, 0.86, 0.82, 0.64, 0.36, 0.18], "width": 0.30, "eye": Vector2(-2.46, 0.22), "depth": 1.48, "length": 0.92},
	"freshwater_gar": {"top": [0.07, 0.10, 0.18, 0.24, 0.25, 0.24, 0.18, 0.10], "bottom": [0.06, 0.09, 0.17, 0.22, 0.24, 0.22, 0.16, 0.09], "width": 0.20, "eye": Vector2(-1.82, 0.06), "depth": 0.62, "length": 1.62},
	"goby": {"top": [0.14, 0.36, 0.48, 0.50, 0.44, 0.34, 0.22, 0.14], "bottom": [0.12, 0.22, 0.26, 0.26, 0.24, 0.20, 0.16, 0.12], "width": 0.40, "eye": Vector2(-2.44, 0.24), "depth": 0.88, "length": 1.12},
	"marble_molly": {"top": [0.13, 0.34, 0.54, 0.60, 0.56, 0.42, 0.26, 0.16], "bottom": [0.11, 0.36, 0.58, 0.66, 0.58, 0.44, 0.26, 0.16], "width": 0.34, "eye": Vector2(-2.54, 0.14), "depth": 1.16, "length": 1.00},
	"sunset_platy": {"top": [0.14, 0.38, 0.60, 0.66, 0.60, 0.44, 0.26, 0.15], "bottom": [0.12, 0.40, 0.66, 0.72, 0.64, 0.46, 0.26, 0.15], "width": 0.36, "eye": Vector2(-2.54, 0.14), "depth": 1.24, "length": 0.92},
	"black_swordtail": {"top": [0.11, 0.28, 0.41, 0.44, 0.39, 0.30, 0.20, 0.13], "bottom": [0.10, 0.28, 0.44, 0.48, 0.42, 0.30, 0.19, 0.13], "width": 0.30, "eye": Vector2(-2.58, 0.09), "depth": 0.96, "length": 1.28},
	"mosquito_fish": {"top": [0.09, 0.22, 0.34, 0.38, 0.34, 0.26, 0.16, 0.11], "bottom": [0.09, 0.26, 0.42, 0.46, 0.40, 0.28, 0.17, 0.11], "width": 0.24, "eye": Vector2(-2.58, 0.08), "depth": 0.84, "length": 1.12},
	"krib": {"top": [0.13, 0.36, 0.58, 0.64, 0.58, 0.44, 0.26, 0.15], "bottom": [0.11, 0.32, 0.52, 0.58, 0.52, 0.38, 0.22, 0.14], "width": 0.32, "eye": Vector2(-2.50, 0.16), "depth": 1.22, "length": 1.06},
	"convict": {"top": [0.18, 0.48, 0.76, 0.88, 0.82, 0.64, 0.38, 0.20], "bottom": [0.16, 0.44, 0.68, 0.78, 0.74, 0.58, 0.34, 0.18], "width": 0.42, "eye": Vector2(-2.46, 0.24), "depth": 1.48, "length": 0.94},
	"firemouth": {"top": [0.16, 0.44, 0.72, 0.84, 0.78, 0.60, 0.34, 0.18], "bottom": [0.14, 0.42, 0.66, 0.74, 0.68, 0.52, 0.30, 0.17], "width": 0.38, "eye": Vector2(-2.46, 0.22), "depth": 1.42, "length": 0.98},
	"jewel": {"top": [0.15, 0.42, 0.66, 0.76, 0.70, 0.54, 0.32, 0.17], "bottom": [0.13, 0.36, 0.58, 0.66, 0.60, 0.46, 0.28, 0.16], "width": 0.36, "eye": Vector2(-2.48, 0.20), "depth": 1.34, "length": 1.02},
	"acei": {"top": [0.14, 0.38, 0.58, 0.66, 0.60, 0.46, 0.28, 0.16], "bottom": [0.12, 0.32, 0.50, 0.56, 0.50, 0.38, 0.24, 0.15], "width": 0.34, "eye": Vector2(-2.48, 0.18), "depth": 1.24, "length": 1.08},
	"peacock": {"top": [0.16, 0.44, 0.68, 0.76, 0.70, 0.54, 0.32, 0.17], "bottom": [0.14, 0.38, 0.58, 0.66, 0.60, 0.46, 0.28, 0.16], "width": 0.36, "eye": Vector2(-2.48, 0.20), "depth": 1.36, "length": 1.04},
	"black_neon": {"top": [0.10, 0.26, 0.36, 0.38, 0.32, 0.24, 0.14, 0.08], "bottom": [0.10, 0.28, 0.38, 0.38, 0.30, 0.20, 0.12, 0.08], "width": 0.23, "eye": Vector2(-2.55, 0.03), "depth": 0.78, "length": 1.16},
	"lemon_tetra": {"top": [0.12, 0.36, 0.58, 0.64, 0.56, 0.38, 0.20, 0.10], "bottom": [0.11, 0.34, 0.56, 0.62, 0.52, 0.34, 0.18, 0.10], "width": 0.25, "eye": Vector2(-2.50, 0.10), "depth": 1.18, "length": 0.98},
	"glowlight": {"top": [0.10, 0.26, 0.36, 0.37, 0.31, 0.24, 0.14, 0.08], "bottom": [0.10, 0.26, 0.37, 0.36, 0.29, 0.20, 0.12, 0.08], "width": 0.23, "eye": Vector2(-2.55, 0.03), "depth": 0.76, "length": 1.16},
	"penguin_tetra": {"top": [0.10, 0.28, 0.42, 0.46, 0.40, 0.28, 0.16, 0.09], "bottom": [0.10, 0.28, 0.42, 0.44, 0.36, 0.24, 0.14, 0.09], "width": 0.24, "eye": Vector2(-2.54, 0.05), "depth": 0.90, "length": 1.14},
	"chili_rasbora": {"top": [0.09, 0.22, 0.32, 0.34, 0.28, 0.20, 0.12, 0.08], "bottom": [0.08, 0.22, 0.32, 0.32, 0.26, 0.18, 0.11, 0.08], "width": 0.20, "eye": Vector2(-2.58, 0.03), "depth": 0.70, "length": 1.16},
	"galaxy_rasbora": {"top": [0.10, 0.28, 0.44, 0.48, 0.42, 0.30, 0.16, 0.09], "bottom": [0.09, 0.26, 0.42, 0.44, 0.36, 0.24, 0.14, 0.09], "width": 0.24, "eye": Vector2(-2.54, 0.06), "depth": 0.92, "length": 1.06},
	"scissortail": {"top": [0.10, 0.24, 0.36, 0.40, 0.34, 0.24, 0.14, 0.08], "bottom": [0.09, 0.24, 0.36, 0.38, 0.30, 0.20, 0.12, 0.08], "width": 0.23, "eye": Vector2(-2.58, 0.04), "depth": 0.82, "length": 1.24},
	"lambchop": {"top": [0.11, 0.30, 0.48, 0.54, 0.46, 0.32, 0.16, 0.09], "bottom": [0.10, 0.28, 0.46, 0.50, 0.40, 0.26, 0.14, 0.09], "width": 0.23, "eye": Vector2(-2.54, 0.07), "depth": 0.98, "length": 1.04},
	"pygmy_cory": {"top": [0.13, 0.40, 0.58, 0.56, 0.46, 0.32, 0.18, 0.11], "bottom": [0.11, 0.20, 0.22, 0.22, 0.20, 0.16, 0.13, 0.10], "width": 0.36, "eye": Vector2(-2.44, 0.20), "depth": 0.88, "length": 1.06},
	"julii_cory": {"top": [0.16, 0.56, 0.82, 0.78, 0.62, 0.42, 0.24, 0.14], "bottom": [0.14, 0.24, 0.26, 0.26, 0.24, 0.20, 0.15, 0.12], "width": 0.46, "eye": Vector2(-2.38, 0.30), "depth": 1.12, "length": 1.06},
	"panda_garra": {"top": [0.13, 0.34, 0.48, 0.50, 0.42, 0.32, 0.20, 0.12], "bottom": [0.10, 0.16, 0.18, 0.18, 0.17, 0.14, 0.12, 0.10], "width": 0.38, "eye": Vector2(-2.42, 0.18), "depth": 0.86, "length": 1.18},
	"sparkling_gourami": {"top": [0.11, 0.32, 0.48, 0.54, 0.50, 0.38, 0.24, 0.14], "bottom": [0.10, 0.32, 0.50, 0.56, 0.52, 0.40, 0.24, 0.14], "width": 0.24, "eye": Vector2(-2.54, 0.12), "depth": 1.06, "length": 1.02},
	"paradise_fish": {"top": [0.11, 0.30, 0.44, 0.48, 0.45, 0.36, 0.24, 0.14], "bottom": [0.10, 0.30, 0.46, 0.50, 0.46, 0.36, 0.24, 0.14], "width": 0.26, "eye": Vector2(-2.54, 0.12), "depth": 1.04, "length": 1.18},
	"bumblebee_goby": {"top": [0.18, 0.46, 0.58, 0.58, 0.48, 0.34, 0.20, 0.12], "bottom": [0.14, 0.28, 0.34, 0.34, 0.28, 0.22, 0.16, 0.11], "width": 0.44, "eye": Vector2(-2.44, 0.28), "depth": 0.96, "length": 0.94},
	"dragon_goby": {"top": [0.14, 0.28, 0.32, 0.32, 0.28, 0.24, 0.18, 0.12], "bottom": [0.12, 0.20, 0.22, 0.22, 0.20, 0.18, 0.14, 0.10], "width": 0.28, "eye": Vector2(-2.54, 0.16), "depth": 0.68, "length": 1.54},
	"reedfish": {"top": [0.10, 0.18, 0.22, 0.22, 0.22, 0.20, 0.16, 0.10], "bottom": [0.09, 0.16, 0.18, 0.18, 0.18, 0.16, 0.14, 0.09], "width": 0.20, "eye": Vector2(-2.60, 0.06), "depth": 0.56, "length": 1.64},
	"glass_cat": {"top": [0.10, 0.32, 0.50, 0.52, 0.42, 0.30, 0.18, 0.10], "bottom": [0.10, 0.34, 0.56, 0.58, 0.48, 0.34, 0.20, 0.10], "width": 0.18, "eye": Vector2(-2.52, 0.10), "depth": 1.06, "length": 1.18},
	"upside_down_cat": {"top": [0.16, 0.52, 0.78, 0.80, 0.66, 0.46, 0.26, 0.14], "bottom": [0.14, 0.28, 0.36, 0.38, 0.34, 0.26, 0.18, 0.12], "width": 0.46, "eye": Vector2(-2.40, 0.26), "depth": 1.20, "length": 1.04},
	"synodontis": {"top": [0.16, 0.50, 0.76, 0.78, 0.64, 0.44, 0.26, 0.14], "bottom": [0.13, 0.24, 0.30, 0.32, 0.28, 0.22, 0.16, 0.12], "width": 0.44, "eye": Vector2(-2.40, 0.24), "depth": 1.18, "length": 1.10},
	"ropefish": {"top": [0.10, 0.18, 0.22, 0.22, 0.22, 0.20, 0.16, 0.10], "bottom": [0.09, 0.16, 0.18, 0.18, 0.18, 0.16, 0.14, 0.09], "width": 0.20, "eye": Vector2(-2.60, 0.06), "depth": 0.56, "length": 1.64},
	"snakehead": {"top": [0.12, 0.30, 0.44, 0.48, 0.46, 0.38, 0.26, 0.16], "bottom": [0.10, 0.26, 0.38, 0.42, 0.40, 0.34, 0.24, 0.15], "width": 0.38, "eye": Vector2(-2.52, 0.14), "depth": 0.94, "length": 1.44},
	"cherry_barb": {"top": [0.11, 0.30, 0.48, 0.54, 0.48, 0.34, 0.18, 0.10], "bottom": [0.10, 0.28, 0.46, 0.50, 0.42, 0.28, 0.16, 0.10], "width": 0.26, "eye": Vector2(-2.52, 0.08), "depth": 1.02, "length": 1.08},
	"white_cloud": {"top": [0.10, 0.26, 0.40, 0.44, 0.38, 0.26, 0.15, 0.09], "bottom": [0.09, 0.24, 0.38, 0.42, 0.34, 0.24, 0.14, 0.09], "width": 0.22, "eye": Vector2(-2.56, 0.05), "depth": 0.88, "length": 1.18},
	"boesemani_rainbow": {"top": [0.12, 0.38, 0.66, 0.78, 0.72, 0.52, 0.28, 0.14], "bottom": [0.11, 0.36, 0.62, 0.72, 0.66, 0.46, 0.24, 0.13], "width": 0.28, "eye": Vector2(-2.48, 0.14), "depth": 1.32, "length": 1.06},
	"sterbai_cory": {"top": [0.16, 0.56, 0.84, 0.80, 0.64, 0.44, 0.24, 0.14], "bottom": [0.14, 0.24, 0.26, 0.26, 0.24, 0.20, 0.15, 0.12], "width": 0.46, "eye": Vector2(-2.38, 0.30), "depth": 1.14, "length": 1.04},
	"kuhli_loach": {"top": [0.10, 0.18, 0.22, 0.22, 0.22, 0.20, 0.16, 0.10], "bottom": [0.09, 0.16, 0.18, 0.18, 0.18, 0.16, 0.14, 0.09], "width": 0.20, "eye": Vector2(-2.60, 0.06), "depth": 0.56, "length": 1.62},
	"silver_dollar": {"top": [0.12, 0.44, 0.92, 1.16, 1.16, 0.94, 0.56, 0.18], "bottom": [0.12, 0.46, 0.94, 1.18, 1.16, 0.92, 0.54, 0.18], "width": 0.24, "eye": Vector2(-2.32, 0.24), "depth": 1.68, "length": 0.88},
	"marble_hatchetfish": {"top": [0.10, 0.22, 0.28, 0.28, 0.26, 0.22, 0.16, 0.10], "bottom": [0.14, 0.68, 1.12, 1.24, 1.06, 0.72, 0.38, 0.14], "width": 0.22, "eye": Vector2(-2.46, 0.08), "depth": 1.56, "length": 0.92},
	"black_ghost_knifefish": {"top": [0.12, 0.30, 0.44, 0.48, 0.44, 0.36, 0.24, 0.12], "bottom": [0.10, 0.32, 0.54, 0.60, 0.56, 0.48, 0.34, 0.14], "width": 0.22, "eye": Vector2(-2.54, 0.14), "depth": 1.02, "length": 1.52},
	"blue_hippo_tang": {"top": [0.12, 0.40, 0.86, 1.08, 1.10, 0.90, 0.54, 0.18], "bottom": [0.11, 0.40, 0.82, 1.02, 1.04, 0.86, 0.50, 0.18], "width": 0.28, "eye": Vector2(-2.26, 0.32), "depth": 1.56, "length": 0.94},
	"royal_gramma": {"top": [0.12, 0.32, 0.48, 0.54, 0.50, 0.38, 0.22, 0.12], "bottom": [0.11, 0.30, 0.46, 0.50, 0.46, 0.34, 0.20, 0.12], "width": 0.28, "eye": Vector2(-2.50, 0.10), "depth": 1.02, "length": 1.10},
	"firefish_goby": {"top": [0.10, 0.24, 0.36, 0.40, 0.36, 0.26, 0.16, 0.09], "bottom": [0.09, 0.22, 0.34, 0.38, 0.32, 0.24, 0.14, 0.09], "width": 0.24, "eye": Vector2(-2.56, 0.08), "depth": 0.82, "length": 1.24},
	"pajama_cardinal": {"top": [0.14, 0.44, 0.76, 0.86, 0.78, 0.56, 0.30, 0.14], "bottom": [0.12, 0.42, 0.70, 0.78, 0.70, 0.48, 0.26, 0.14], "width": 0.32, "eye": Vector2(-2.44, 0.18), "depth": 1.38, "length": 0.94},
	"green_chromis": {"top": [0.12, 0.38, 0.64, 0.72, 0.64, 0.44, 0.24, 0.12], "bottom": [0.11, 0.36, 0.60, 0.66, 0.58, 0.40, 0.22, 0.12], "width": 0.30, "eye": Vector2(-2.46, 0.14), "depth": 1.22, "length": 0.96},
	"mandarin_dragonet": {"top": [0.14, 0.34, 0.46, 0.48, 0.42, 0.32, 0.20, 0.12], "bottom": [0.12, 0.22, 0.26, 0.26, 0.24, 0.20, 0.15, 0.10], "width": 0.42, "eye": Vector2(-2.44, 0.22), "depth": 0.86, "length": 1.12},
	"coral_beauty": {"top": [0.14, 0.44, 0.86, 1.08, 1.08, 0.88, 0.52, 0.18], "bottom": [0.12, 0.42, 0.82, 1.02, 1.02, 0.84, 0.48, 0.18], "width": 0.28, "eye": Vector2(-2.30, 0.28), "depth": 1.58, "length": 0.92},
	"watchman_goby": {"top": [0.15, 0.36, 0.46, 0.46, 0.40, 0.30, 0.18, 0.11], "bottom": [0.12, 0.24, 0.28, 0.28, 0.24, 0.20, 0.14, 0.10], "width": 0.38, "eye": Vector2(-2.46, 0.22), "depth": 0.88, "length": 1.22},
	"peacock_gudgeon": {"top": [0.13, 0.34, 0.48, 0.52, 0.46, 0.34, 0.20, 0.12], "bottom": [0.11, 0.28, 0.40, 0.44, 0.38, 0.28, 0.16, 0.11], "width": 0.32, "eye": Vector2(-2.48, 0.14), "depth": 0.96, "length": 1.14},
}

# Base 8-point contour archetypes for procedurally generated / custom fish
# (Adopt fish, Creature Creator) so they render through the same 20-24 station
# ReferenceForm voxel engine as catalog species.
const ARCHETYPE_PROFILES: Dictionary = {
	"fusiform": {"top": [0.11, 0.30, 0.48, 0.54, 0.48, 0.34, 0.18, 0.10], "bottom": [0.10, 0.28, 0.46, 0.52, 0.44, 0.30, 0.16, 0.10], "width": 0.28, "eye": Vector2(-2.52, 0.10), "depth": 1.0, "length": 1.0},
	"compressed": {"top": [0.14, 0.48, 0.92, 1.18, 1.16, 0.92, 0.54, 0.18], "bottom": [0.12, 0.46, 0.90, 1.16, 1.12, 0.88, 0.50, 0.18], "width": 0.24, "eye": Vector2(-2.36, 0.24), "depth": 1.55, "length": 0.90},
	"globiform": {"top": [0.20, 0.54, 0.86, 0.96, 0.84, 0.56, 0.26, 0.14], "bottom": [0.16, 0.48, 0.80, 0.90, 0.80, 0.54, 0.24, 0.14], "width": 0.68, "eye": Vector2(-2.46, 0.32), "depth": 1.40, "length": 0.82},
	"anguilliform": {"top": [0.10, 0.20, 0.24, 0.24, 0.24, 0.21, 0.16, 0.10], "bottom": [0.09, 0.16, 0.18, 0.18, 0.18, 0.16, 0.14, 0.09], "width": 0.20, "eye": Vector2(-2.60, 0.06), "depth": 0.62, "length": 1.52},
	"depressed": {"top": [0.14, 0.40, 0.58, 0.60, 0.50, 0.34, 0.20, 0.12], "bottom": [0.10, 0.16, 0.18, 0.18, 0.16, 0.14, 0.11, 0.09], "width": 0.56, "eye": Vector2(-2.38, 0.24), "depth": 0.92, "length": 1.12},
	"sagittiform": {"top": [0.08, 0.14, 0.24, 0.30, 0.30, 0.26, 0.18, 0.10], "bottom": [0.07, 0.13, 0.22, 0.28, 0.28, 0.24, 0.16, 0.09], "width": 0.22, "eye": Vector2(-2.10, 0.08), "depth": 0.70, "length": 1.48},
	"ribbon": {"top": [0.11, 0.28, 0.42, 0.46, 0.42, 0.34, 0.22, 0.12], "bottom": [0.10, 0.30, 0.52, 0.58, 0.54, 0.44, 0.30, 0.14], "width": 0.20, "eye": Vector2(-2.54, 0.12), "depth": 0.98, "length": 1.46},
}


static func profile_for_fish(f: Variant) -> Dictionary:
	var key: String = String(f.species)
	if PROFILES.has(key):
		return PROFILES[key]
	var tmpl: String = String(f.get("form_template")) if f.get("form_template") != null else ""
	var base: Dictionary
	if tmpl != "" and PROFILES.has(tmpl):
		base = PROFILES[tmpl]
	else:
		var shape: String = String(f.body_shape) if f.get("body_shape") != null else "fusiform"
		base = ARCHETYPE_PROFILES.get(shape, ARCHETYPE_PROFILES["fusiform"])
	var top: Array = (base.top as Array).duplicate()
	var bottom: Array = (base.bottom as Array).duplicate()
	var hump: float = clampf(float(f.nuchal_hump), 0.0, 1.0) if f.get("nuchal_hump") != null else 0.0
	if hump > 0.01:
		top[1] = float(top[1]) + hump * 0.42
		top[2] = float(top[2]) + hump * 0.30
		top[3] = float(top[3]) + hump * 0.12
	var ventral: float = clampf(float(f.ventral_profile), 0.7, 1.4) if f.get("ventral_profile") != null else 1.0
	if not is_equal_approx(ventral, 1.0):
		for idx in range(2, 6):
			bottom[idx] = float(bottom[idx]) * lerpf(1.0, ventral, 0.65)
	var snout: float = clampf(float(f.snout_length_factor), 0.5, 2.5) if f.get("snout_length_factor") != null else 1.0
	if snout > 1.05:
		var squeeze: float = clampf(1.0 - (snout - 1.0) * 0.25, 0.55, 1.0)
		top[0] = float(top[0]) * squeeze
		top[1] = float(top[1]) * lerpf(1.0, squeeze, 0.6)
		bottom[0] = float(bottom[0]) * squeeze
		bottom[1] = float(bottom[1]) * lerpf(1.0, squeeze, 0.6)
	return {
		"top": top,
		"bottom": bottom,
		"width": float(base.width),
		"eye": base.eye,
		"depth": float(base.depth),
		"length": float(base.length),
	}


static func _sample(values: Array, t: float) -> float:
	var index: float = clampf(t, 0.0, 1.0) * float(values.size() - 1)
	var lo: int = int(index)
	return lerpf(float(values[lo]), float(values[mini(lo + 1, values.size() - 1)]), index - float(lo))


static func _pivot(parent: Node3D, label: String, at: Vector3 = Vector3.ZERO) -> Node3D:
	var p := Node3D.new()
	p.name = label
	p.position = at
	parent.add_child(p)
	return p


static func _cell(f: Variant, parent: Node3D, pos: Vector3, size: Vector3, color: Color, role: String = "identity") -> void:
	# Identity markings retain their own color at distance, including the
	# tetra's third color. They must not collapse to a two-color generic coat.
	f._lod_paint_role = role
	f._add_voxel_to(parent, pos, size, VoxelMat.make(color.srgb_to_linear()))
	f._voxel_builder.handles.back().set_meta("linear_pigment", true)


# A follow-through chain for _step_soft_chains: barbels and feelers that trail a
# turn and settle when the fish stops. Each link is {"at", "cells"}: its offset
# from the link before, and [pos, size, color] cells local to it. Unbent, it
# draws exactly what the same cells would on `parent`.
static func _chain(f: Variant, parent: Node3D, label: String, tissue: String, falloff: float, links: Array) -> void:
	var pivots: Array[Node3D] = []
	var from: Node3D = parent
	for link: Dictionary in links:
		from = _pivot(from, "%s%d" % [label, pivots.size()], link["at"])
		pivots.append(from)
		for c: Array in link["cells"]:
			_cell(f, from, c[0], c[1], c[2])
	f._soft_chains.append({"pivots": pivots, "chain": MotionChain.new(pivots.size(), tissue, falloff), "axis": 0})


static func _coat(f: Variant, key: String, t: float, y: float, top: float, bottom: float, rows: int = 4) -> Color:
	var c: Color = f.base_color
	match key:
		"neon_tetra":
			c = f.base_color.darkened(0.30) if y > 0.08 else f.base_color.lightened(0.18)
			if y >= -0.055 and y <= 0.16 and t < 0.89:
				c = f.marking_color if f._marking_color_set else Color8(22, 170, 244)
			elif y < -0.055 and t > 0.46:
				c = f.accent_color
		"cardinal_tetra":
			c = f.base_color.darkened(0.28) if y > 0.08 else f.accent_color
			if y >= -0.04 and y <= 0.16 and t < 0.92:
				c = f.marking_color if f._marking_color_set else Color8(18, 176, 250)
		"harlequin_rasbora":
			c = f.base_color.lightened(0.12) if y < 0.0 else f.base_color
			if t > 0.46 and t < 0.90 and absf(y) < (1.0 - (t - 0.46) * 2.0) * 0.42:
				c = Color8(24, 24, 34)
		"tiger_barb":
			c = f.base_color.lightened(0.10) if y < 0.0 else f.base_color
			if t < 0.13 and y < 0.10:
				c = Color8(226, 62, 42)
			elif (t > 0.16 and t < 0.24) or (t > 0.40 and t < 0.49) or (t > 0.66 and t < 0.75) or (t > 0.86 and t < 0.93):
				c = Color8(22, 24, 28)
		"kuhli":
			c = f.base_color
			var band: int = int(floor(t * 11.0))
			if band % 2 == 0 and y > -0.04:
				c = f.accent_color.darkened(0.25)
		"ram":
			c = f.base_color.lightened(0.10) if y < 0.0 else f.base_color
			if t > 0.38 and t < 0.49 and absf(y) < 0.24:
				c = Color8(24, 26, 36)
			elif y > 0.12 and int(floor(t * 14.0)) % 3 == 0:
				c = Color8(72, 198, 242)
		"rummy_nose":
			c = f.base_color.lightened(0.10) if y < 0.0 else f.base_color.darkened(0.14)
			if t < 0.24:
				c = Color8(216, 36, 32)
			elif t > 0.90 and absf(y) < 0.08:
				c = Color8(18, 22, 26)
		"clownfish":
			var mid: float = 0.52 + maxf(0.0, y) * 0.09
			var d: float = minf(absf(t - 0.21), minf(absf(t - mid), absf(t - 0.88)))
			if d < 0.045:
				c = f.accent_color
			elif d < 0.069:
				c = Color8(14, 17, 18)
		"oscar":
			# Connected irregular orange vermiculations, not sparse square spots.
			var wave: float = sin(t * 31.0 + sin(y * 6.0) * 1.7) + cos(y * 13.0 + t * 11.0) * 0.40
			c = f.base_color
			if t > 0.22 and t < 0.84 and absf(wave) < 0.34:
				c = f.accent_color
			if t < 0.25:
				c = f.base_color.lightened(0.065)
		"black_balloon_molly":
			c = f.base_color
			if y > top * 0.62:
				c = f.base_color.lightened(0.055)
		"gold_balloon_molly":
			c = f.base_color
			if y < -bottom * 0.45:
				c = f.accent_color.lightened(0.10)
		"yellow_tang":
			c = f.base_color
			if t > 0.89 and absf(y) < 0.06:
				c = Color8(240, 240, 201)
		"angelfish":
			c = f.base_color.lightened(0.06)
			# Classic vertical zebra bars: eye bar, mid-body bar, posterior bar, peduncle bar.
			var bar_d: float = minf(absf(t - 0.18), minf(absf(t - 0.46), minf(absf(t - 0.72), absf(t - 0.92))))
			if bar_d < 0.048:
				c = f.accent_color.darkened(0.28)
			elif y > top * 0.55 and t > 0.24 and t < 0.68:
				c = c.lerp(Color8(198, 176, 112), 0.35)
		"discus":
			c = f.base_color
			# Horizontal undulating turquoise striations over warm body + faint stress bars.
			var stripe: float = sin(y * 12.5 + sin(t * 14.0) * 0.9)
			if stripe > 0.35 and t > 0.14 and t < 0.90:
				c = f.accent_color
			var stress: float = absf(sin(t * PI * 7.0))
			if stress < 0.16 and t > 0.18 and t < 0.88:
				c = c.darkened(0.22)
		"betta", "halfmoon_betta", "crowntail_betta":
			c = f.base_color
			if t > 0.42:
				c = c.lerp(f.accent_color, clampf((t - 0.42) * 0.7, 0.0, 0.45))
			if y > top * 0.55:
				c = c.darkened(0.14)
		"pea_puffer", "pufferfish":
			c = f.base_color
			if y < -bottom * 0.25:
				c = Color8(232, 228, 198)
			else:
				var spot: float = sin(t * 28.0 + y * 5.0) * cos(y * 11.0 - t * 9.0)
				if spot > 0.42 and t > 0.16 and t < 0.88:
					c = f.accent_color.darkened(0.45)
		"panda_cory":
			c = f.base_color.lightened(0.08)
			# Iconic panda black eye mask + caudal peduncle saddle.
			if absf(t - 0.18) < 0.075 and y > -bottom * 0.35:
				c = Color8(18, 20, 24)
			elif t > 0.80:
				c = Color8(18, 20, 24)
		"corydoras":
			c = f.base_color
			if y > 0.05 and t > 0.22 and t < 0.80:
				c = f.accent_color.lerp(Color8(138, 162, 118), 0.35)
			elif y < -bottom * 0.30:
				c = f.base_color.lightened(0.24)
		"clown_loach":
			c = f.base_color
			# Three bold black saddle wedges tapering toward the belly.
			var b1: bool = absf(t - 0.18) < 0.068
			var b2: bool = absf(t - 0.52) < (0.095 if y > 0.0 else 0.065)
			var b3: bool = absf(t - 0.85) < 0.080
			if b1 or b2 or b3:
				c = Color8(16, 18, 20)
		"flowerhorn":
			# Crimson-red forebody + nuchal kok, pearlescent spangles & dark flower line aft.
			if t < 0.44:
				c = f.base_color.lerp(Color8(214, 52, 46), 0.55)
			else:
				c = f.base_color.lerp(f.accent_color, 0.38)
				var pearl: float = sin(t * 36.0 + y * 14.0) * cos(t * 19.0 - y * 17.0)
				if pearl > 0.55:
					c = Color8(146, 214, 232)
			if t > 0.36 and t < 0.86 and absf(y) < 0.16 and sin(t * 30.0) > 0.25:
				c = Color8(18, 20, 24)
		"swordtail":
			c = f.base_color
			if absf(y) < 0.10 and t > 0.18 and t < 0.90:
				c = f.accent_color.lightened(0.14)
		"pearl_gourami":
			c = f.base_color
			# Warm orange throat/breast, dark lateral line, pearl mosaic spangles.
			if t < 0.42 and y < -bottom * 0.18:
				c = Color8(224, 108, 42)
			elif absf(y - 0.02) < 0.085 and t > 0.14:
				c = Color8(26, 28, 30)
			else:
				var lace: float = sin(t * 40.0 + y * 16.0) * cos(t * 23.0 - y * 20.0)
				if lace > 0.45 and t > 0.18:
					c = Color8(226, 234, 236)
		"convict":
			c = f.base_color
			if sin(t * 32.0) > 0.28 and t > 0.12 and t < 0.92:
				c = Color8(20, 22, 26)
		"firemouth":
			c = f.base_color
			if t < 0.44 and y < -bottom * 0.10:
				c = Color8(228, 54, 34)
			elif absf(t - 0.34) < 0.055 and absf(y) < 0.16:
				c = Color8(18, 20, 24)
		"bumblebee_goby":
			c = Color8(242, 186, 36)
			if absf(t - 0.16) < 0.09 or absf(t - 0.50) < 0.11 or absf(t - 0.84) < 0.09:
				c = Color8(18, 18, 20)
		"black_neon":
			c = f.base_color.darkened(0.18) if y > 0.08 else f.base_color.lightened(0.20)
			if y >= 0.02 and y <= 0.12 and t < 0.92:
				c = Color8(220, 242, 232)
			elif y >= -0.10 and y < 0.02 and t < 0.94:
				c = Color8(18, 20, 24)
		"glowlight":
			c = f.base_color
			if absf(y - 0.01) < 0.085 and t > 0.08 and t < 0.94:
				c = Color8(255, 114, 24)
		"penguin_tetra":
			c = f.base_color
			if absf(y + maxf(0.0, (t - 0.72) * 0.9)) < 0.085 and t > 0.18:
				c = Color8(18, 20, 24)
		"galaxy_rasbora":
			c = f.base_color
			var sp: float = sin(t * 48.0 + y * 22.0) * cos(t * 29.0 - y * 24.0)
			if sp > 0.45 and t > 0.18:
				c = Color8(236, 224, 168)
		"lambchop":
			c = f.base_color
			if t > 0.42 and t < 0.92 and absf(y) < (1.0 - t) * 0.62:
				c = Color8(22, 20, 26)
		"otocinclus":
			c = Color8(216, 214, 198) if y < -0.02 else f.base_color
			if absf(y) < 0.075 and t > 0.10:
				c = Color8(28, 30, 32)
		"krib":
			c = f.base_color
			if t > 0.25 and t < 0.68 and y < -bottom * 0.15:
				c = Color8(214, 48, 92)
			elif absf(y) < 0.08 and t > 0.14:
				c = Color8(28, 24, 30)
		"paradise_fish":
			c = Color8(52, 148, 212) if sin(t * 38.0) > 0.0 else Color8(222, 68, 46)
			if t < 0.18:
				c = Color8(68, 128, 168)
		"panda_garra":
			c = f.base_color
			if absf(t - 0.22) < 0.07 or absf(t - 0.56) < 0.08 or absf(t - 0.86) < 0.07:
				c = Color8(20, 20, 22)
		"glass_cat":
			c = Color8(196, 228, 238) if t > 0.24 else Color8(224, 212, 196)
			if absf(y) < 0.04 and t > 0.24:
				c = Color8(232, 244, 248)
		"julii_cory":
			c = f.base_color
			if sin(t * 46.0) * cos(y * 30.0) > 0.42 and y > -bottom * 0.35:
				c = Color8(26, 28, 32)
		"cardinal_tetra":
			c = Color8(226, 36, 48) if y < 0.08 else Color8(26, 186, 250)
			if y > top * 0.56:
				c = Color8(48, 86, 126)
		"cherry_barb":
			c = Color8(212, 42, 46)
			if absf(y) < 0.09 and t > 0.12:
				c = Color8(56, 22, 26)
			elif y < -bottom * 0.52:
				c = Color8(236, 146, 132)
		"white_cloud":
			c = Color8(184, 190, 174)
			if absf(y) < 0.09 and t > 0.14:
				c = Color8(234, 206, 98)
			elif t > 0.84:
				c = Color8(218, 56, 48)
		"boesemani_rainbow":
			c = Color8(68, 138, 208) if t < 0.52 else Color8(246, 126, 32)
			if absf(t - 0.52) < 0.08 and sin(y * 20.0) > 0.0:
				c = Color8(22, 34, 54)
		"sterbai_cory":
			c = Color8(66, 56, 52)
			if sin(t * 44.0) * cos(y * 28.0) > 0.35:
				c = Color8(232, 226, 214)
			elif y < -bottom * 0.45 and t > 0.22 and t < 0.52:
				c = Color8(242, 134, 38)
		"kuhli_loach":
			c = Color8(232, 144, 68)
			if sin(t * 36.0) > 0.15 and y > -bottom * 0.35:
				c = Color8(32, 24, 22)
		"silver_dollar":
			c = Color8(212, 220, 228)
			if y > top * 0.62:
				c = Color8(146, 162, 178)
			elif y < -bottom * 0.62 and t > 0.28 and t < 0.72:
				c = Color8(236, 186, 162)
		"marble_hatchetfish":
			c = Color8(214, 210, 196)
			if sin(t * 28.0 + y * 14.0) > 0.32:
				c = Color8(58, 46, 36)
		"black_ghost_knifefish":
			c = Color8(18, 20, 24)
			if absf(t - 0.80) < 0.045 or absf(t - 0.92) < 0.035:
				c = Color8(240, 242, 246)
		"blue_hippo_tang":
			c = Color8(26, 96, 232)
			if t > 0.84:
				c = Color8(248, 216, 34)
			elif t > 0.18 and t < 0.76 and y > -bottom * 0.05 and (y > top * 0.42 or absf(t - 0.48) > 0.16):
				c = Color8(16, 18, 24)
		"royal_gramma":
			c = Color8(184, 34, 174) if t < 0.54 else Color8(248, 208, 34)
			if t < 0.22 and absf(y - 0.10) < 0.07:
				c = Color8(22, 16, 28)
		"firefish_goby":
			c = Color8(246, 242, 234) if t < 0.52 else Color8(236, 68, 34)
			if t > 0.82:
				c = Color8(186, 32, 24)
		"pajama_cardinal":
			c = Color8(198, 218, 108) if t < 0.36 else Color8(204, 212, 218)
			if absf(t - 0.42) < 0.09:
				c = Color8(18, 20, 24)
			elif t > 0.52 and sin(t * 42.0) * cos(y * 26.0) > 0.38:
				c = Color8(232, 96, 36)
		"green_chromis":
			c = Color8(88, 212, 194)
			if y < -bottom * 0.48:
				c = Color8(194, 242, 236)
		"mandarin_dragonet":
			c = Color8(42, 174, 132)
			if sin(t * 32.0 + y * 16.0) > 0.42:
				c = Color8(246, 118, 28)
			elif cos(t * 28.0 - y * 14.0) > 0.48:
				c = Color8(36, 114, 236)
		"coral_beauty":
			c = Color8(44, 38, 152)
			if t > 0.22 and t < 0.72 and absf(y) < top * 0.56:
				c = Color8(244, 116, 34) if sin(t * 44.0) > -0.2 else Color8(34, 28, 118)
		"watchman_goby":
			c = Color8(246, 212, 54)
			if sin(t * 48.0) * cos(y * 30.0) > 0.48:
				c = Color8(146, 214, 248)
		"red_tail_shark":
			c = Color8(18, 20, 24)
			if t > 0.88:
				c = Color8(232, 42, 34)
		"peacock_gudgeon":
			c = Color8(116, 182, 228)
			if sin(t * 36.0) > 0.18:
				c = Color8(226, 62, 58)
			elif y < -bottom * 0.45:
				c = Color8(246, 208, 68)
		_:
			# Every species without a hand-written coat above. This used to skip
			# catalogue species, which left 46 of them painted one flat colour.
			c = _genome_coat(f, key, t, y, top, bottom, rows)
	if key not in ["neon_tetra", "rummy_nose", "clownfish", "black_balloon_molly", "clown_loach", "panda_cory"]:
		if y > top * 0.70:
			c = c.darkened(0.13)
		elif y < -bottom * 0.72:
			c = c.darkened(0.08)
	return c


# Colour the genome asks for on the tail, or `fallback` when it names none.
# An unset tail_color is black, which must never reach the coat.
static func _tail_tint(f: Variant, fallback: Color) -> Color:
	return f.tail_color if bool(f.get("_tail_color_set")) else fallback


# Pattern pigment that can be seen against the body: the accent, else the
# marking colour, else the accent pushed away from the body's own value.
static func _pattern_ink(f: Variant) -> Color:
	var base: Color = f.base_color
	var acc: Color = f.accent_color
	if _pigment_gap(base, acc) >= 0.25:
		return acc
	if bool(f.get("_marking_color_set")) and _pigment_gap(base, f.marking_color) >= 0.25:
		return f.marking_color
	return acc.lightened(0.55) if base.get_luminance() < 0.25 else acc.darkened(0.55)


static func _pigment_gap(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


# True on a horizontal line at `center`. Always covers at least one voxel row:
# small fish are three or four rows tall and a fixed width falls between them.
static func _on_line(ny: float, center: float, half: float, rows: int) -> bool:
	return absf(ny - center) < maxf(half, 1.0 / float(maxi(1, rows)))


# Hand-placed coats for species whose field marks a generic motif cannot draw.
# Pigments come from the genome where it names them, so bred morphs still show.
static func _genome_coat(f: Variant, key: String, t: float, y: float, top: float, bottom: float, rows: int) -> Color:
	var base: Color = f.base_color
	var acc: Color = f.accent_color
	var mark: Color = f.marking_color if bool(f.get("_marking_color_set")) else acc
	var ny: float = (y + bottom) / maxf(0.001, top + bottom) * 2.0 - 1.0
	var row: int = int(floor((ny + 1.0) * 0.5 * float(rows)))
	var col: int = int(t * 24.0)
	var c: Color = base
	match key:
		"guppy":
			# Plain forebody; the tail colour floods forward over the rear half.
			if ny < -0.35:
				c = base.lightened(0.20)
			if t > 0.44:
				c = c.lerp(_tail_tint(f, acc), clampf((t - 0.40) * 2.0, 0.0, 0.92))
			if int(f.sex) == 0:
				if absf(t - 0.36) < 0.045 and ny > -0.30:
					c = Color8(22, 24, 30)
				elif absf(t - 0.62) < 0.05 and ny < 0.20:
					c = mark
		"endler":
			# Metallic flank block, black comma, orange rear.
			if int(f.sex) == 0:
				if t > 0.24 and t < 0.44 and ny > -0.40:
					c = acc
				elif t >= 0.44 and t < 0.54 and ny < 0.55:
					c = Color8(22, 24, 28)
				elif t >= 0.54:
					c = Color8(238, 112, 34) if ny < 0.15 else acc
			elif ny < -0.35:
				c = base.lightened(0.18)
		"dwarf_gourami":
			# Slanted turquoise bars over red, clear of the face.
			if t > 0.18 and sin(t * TAU * 6.0 + ny * 1.1) > 0.0:
				c = mark
			elif t < 0.24 and ny < -0.25:
				c = mark
		"honey_gourami":
			if int(f.sex) == 0:
				if t < 0.60 and ny < -0.30:
					c = Color8(34, 34, 58)
			elif t > 0.14 and _on_line(ny, 0.05, 0.12, rows):
				c = base.darkened(0.42)
		"congo_tetra":
			if _on_line(ny, 0.05, 0.24, rows):
				c = acc
			elif ny < 0.0:
				c = base.lerp(Color8(92, 208, 184), 0.60)
		"ember_tetra":
			c = acc.lightened(0.12) if ny < -0.35 else base
		"fantail_goldfish", "bubble_eye_goldfish":
			if ny < -0.42:
				c = acc.lightened(0.30)
			elif ny > 0.60:
				c = base.darkened(0.12)
		"danio":
			# Zebra danio: whole rows alternate, nose to tail.
			if t > 0.12 and row % 2 == 1:
				c = mark
		"killifish":
			if t > 0.10 and (col + (row % 2) * 2) % 4 == 0:
				c = mark
			elif t < 0.22 and ny < -0.20:
				c = _tail_tint(f, acc)
		"apisto":
			if t < 0.26 and ny < -0.05:
				c = Color8(74, 142, 214)
			elif t > 0.20 and _on_line(ny, 0.05, 0.14, rows):
				c = acc
			elif ny < -0.40:
				c = base.lightened(0.24)
		"jewel":
			# Opercle, flank and peduncle spots over turquoise spangles.
			if (absf(t - 0.28) < 0.045 or absf(t - 0.56) < 0.055 or t > 0.93) and absf(ny - 0.05) < 0.30:
				c = Color8(20, 20, 26)
			elif t > 0.10 and row % 2 == 0 and (col + row) % 4 == 0:
				c = acc
		"peacock":
			# Metallic blue mask over the breeding flank.
			if t < 0.30:
				c = Color8(54, 104, 222)
			elif sin(t * TAU * 4.5) > 0.55 and ny > -0.45:
				c = base.lerp(acc, 0.55)
		"yellow_lab", "acei":
			if ny < -0.40:
				c = base.lightened(0.28)
		"figure_eight_puffer":
			# Yellow loops on the dark back, cream belly.
			if ny < -0.30:
				c = Color8(236, 230, 200)
			else:
				var loop: float = minf(
					absf(Vector2((t - 0.36) * 6.4, (ny - 0.36) * 1.5).length() - 0.72),
					absf(Vector2((t - 0.64) * 6.4, (ny - 0.36) * 1.5).length() - 0.72))
				if loop < 0.20:
					c = acc
		"sunset_platy":
			c = base.lerp(mark, smoothstep(0.32, 0.86, t))
		"marble_molly":
			if sin(t * 20.0 + ny * 4.5) * cos(t * 13.0 - ny * 5.0) > 0.26:
				c = Color8(186, 194, 200)
		"glassdart":
			# Neon stripe over a red flank, darker back.
			if t < 0.92 and _on_line(ny, 0.12, 0.20, rows):
				c = mark
			elif ny > 0.0:
				c = base.darkened(0.45)
		"lemon_tetra":
			if ny > 0.45:
				c = base.darkened(0.16)
			elif _on_line(ny, 0.05, 0.12, rows) and t > 0.24:
				c = base.lightened(0.45)
		"scissortail":
			if t > 0.40 and _on_line(ny, 0.05, 0.10, rows):
				c = acc.lightened(0.20)
			elif ny > 0.40:
				c = base.darkened(0.24)
		"yoyo_loach":
			# Bars joined along the midline read as the Y-O-Y-O script.
			if t > 0.12 and (sin(t * TAU * 4.0) > 0.35 or (sin(t * TAU * 2.0) > 0.0 and _on_line(ny, 0.05, 0.16, rows))):
				c = acc
		"upside_down_cat":
			# Belly darker than the back: it swims inverted.
			c = _parametric_coat(f, t, y, top, bottom, rows)
			c = c.darkened(0.38) if ny < -0.20 else c.lightened(0.10)
		_:
			return _parametric_coat(f, t, y, top, bottom, rows)
	return c


static func _parametric_coat(f: Variant, t: float, y: float, top: float, bottom: float, rows: int = 4) -> Color:
	var c: Color = f.base_color
	var acc: Color = _pattern_ink(f)
	var mark: Color = f.marking_color if f.get("marking_color") != null and (f.marking_color as Color).a > 0.01 else acc.darkened(0.35)
	var ny: float = (y + bottom) / maxf(0.001, top + bottom) * 2.0 - 1.0
	var row: int = int(floor((ny + 1.0) * 0.5 * float(rows)))
	var col: int = int(t * 24.0)
	var pat: int = int(f.pattern_type) if f.get("pattern_type") != null else 0
	var edged: bool = bool(f.bar_edged) if f.get("bar_edged") != null else false
	match pat:
		1:  # Lateral stripe
			if _on_line(ny, 0.05, 0.24, rows):
				c = acc
		2:  # Spots
			if row % 2 == 0 and (col + row) % 4 < (2 if rows > 6 else 1):
				c = acc
		3:  # Vertical bars
			var wave: float = sin(t * 28.0)
			if t < 0.12:
				pass  # A bar here swallows the snout and eye.
			elif wave > 0.35:
				c = acc
			elif edged and wave > 0.18:
				c = mark
		4:  # Two-tone band
			if t > 0.50:
				c = acc
		5:  # Rear wedge
			if t > 0.48 and absf(ny) < (t - 0.44) * 1.7:
				c = acc
		6:  # Reticulated (net)
			# Diamond mesh on the voxel grid; the old sine test missed most cells.
			if posmod(col + row, 4) == 0 or posmod(col - row, 4) == 0:
				c = acc
		7:  # Marbled
			if sin(t * 20.0 + ny * 4.5) * cos(t * 13.0 - ny * 5.0) > 0.24:
				c = acc
		8:  # Head mask
			if t < 0.30:
				c = acc
		9:  # Ocellated rows
			var cell: float = sin(t * 32.0) * cos(ny * 9.0)
			if cell > 0.66:
				c = mark
			elif cell > 0.42:
				c = acc
		10: # Lateral line
			if _on_line(ny, 0.05, 0.13, rows):
				c = acc
		11: # Rosette (leopard)
			var ros: float = sin(t * 28.0 + ny * 3.0) * cos(ny * 9.0 - t * 6.0)
			if ros > 0.62:
				c = mark
			elif ros > 0.38:
				c = acc
		12: # Chevron
			if sin(t * 26.0 - absf(ny) * 3.4) > 0.35:
				c = acc
		13: # Countershaded
			if ny > 0.22:
				c = c.darkened(0.22)
			elif ny < -0.22:
				c = c.lightened(0.24)
		14: # Constellation: every fish has its own scatter.
			var sky: float = float(f._pattern_hash() % 6283) * 0.001
			if sin(t * 58.0 + ny * 17.0 + sky) * cos(t * 43.0 - ny * 13.0 + sky * 2.0) > 0.72:
				c = acc.lightened(0.25)
	if t > 0.86:
		c = c.lerp(_tail_tint(f, c), (t - 0.86) / 0.14 * 0.65)
	return c


# Continuous fin membrane made of narrow stepped strips, with a darker rim.
# Points use (z,y), local to the animated fin pivot, in voxel units.
static func _fin(f: Variant, pivot: Node3D, points: Array, v: float, color: Color, rim: Color, x: float = 0.0, strip_step: float = 0.22) -> void:
	var poly := PackedVector2Array()
	var low: float = INF
	var high: float = -INF
	for point: Vector2 in points:
		poly.append(point)
		low = minf(low, point.x)
		high = maxf(high, point.x)
	var n: int = maxi(1, ceili((high - low) / strip_step))
	var step_z: float = (high - low) / float(n)
	var before: Array[Vector2] = []
	for i in n:
		var z: float = low + (float(i) + 0.5) * step_z
		var spans: Array[Vector2] = []
		var crossings: Array[float] = []
		for j in poly.size():
			var a: Vector2 = poly[j]
			var b: Vector2 = poly[(j + 1) % poly.size()]
			if (a.x <= z and b.x > z) or (b.x <= z and a.x > z):
				crossings.append(lerpf(a.y, b.y, (z - a.x) / (b.x - a.x)))
		crossings.sort()
		for j in range(0, crossings.size() - 1, 2):
			var span: Vector2 = _reach_back(Vector2(crossings[j], crossings[j + 1]), before)
			spans.append(span)
			var bottom: float = span.x
			var top: float = span.y
			var shade: Color = color.darkened(0.12) if i % 3 == 0 else color
			_cell(f, pivot, Vector3(x, (top + bottom) * v * 0.5, z * v), Vector3(v * 0.07, (top - bottom) * v, (step_z + 0.015) * v), shade)
			for edge: float in [bottom, top]:
				_cell(f, pivot, Vector3(x, edge * v, z * v), Vector3(v * 0.08, v * 0.055, (step_z + 0.015) * v), rim)
		before = spans


# A swept lobe can climb a whole strip height between one strip and the next,
# which left its tip hanging in open water. Stretch the strip to meet the one
# before it. Spans are (bottom, top).
static func _reach_back(span: Vector2, before: Array[Vector2]) -> Vector2:
	var best: Vector2 = span
	var gap: float = INF
	for b: Vector2 in before:
		var d: float = maxf(span.x - b.y, b.x - span.y)
		if d <= 0.0:
			return span
		if d < gap:
			gap = d
			best = Vector2(minf(span.x, b.y), maxf(span.y, b.x))
	return best


static func _scale_fin_pts(points: Array, z_scale: float, y_scale: float) -> Array:
	if is_equal_approx(z_scale, 1.0) and is_equal_approx(y_scale, 1.0):
		return points
	var out: Array = []
	for pt: Vector2 in points:
		out.append(Vector2(pt.x * z_scale, pt.y * y_scale))
	return out


static func _iris_color(key: String) -> Color:
	match key:
		"discus", "rummy_nose", "ram":
			return Color8(212, 46, 36)
		"neon_tetra", "cardinal_tetra":
			return Color8(88, 198, 232)
		"pea_puffer", "pufferfish":
			return Color8(194, 186, 86)
		"pajama_cardinal", "firefish_goby":
			return Color8(238, 108, 38)
		"royal_gramma", "coral_beauty", "blue_hippo_tang":
			return Color8(238, 198, 56)
		"angelfish", "black_balloon_molly", "clown_loach", "tiger_barb":
			return Color8(204, 168, 56)
		_:
			return Color8(146, 132, 55)


static func build(f: Variant, v: float) -> bool:
	var key: String = String(f.species)
	var is_catalog: bool = PROFILES.has(key)
	var p: Dictionary = profile_for_fish(f)
	f._bank_pivot = _pivot(f, "BankPivot")
	f._head_pivot = _pivot(f._bank_pivot, "Head")
	f._body_mid_pivot = _pivot(f._bank_pivot, "BodyMid", Vector3(0, 0, -1.5 * v))
	f._tail_pivot = _pivot(f._bank_pivot, "TailPivot", Vector3(0, 0, 1.5 * v))
	f._tail_rest_z = 1.5 * v
	f._mid_rest_z = -1.5 * v
	f._head_rest_pos = Vector3.ZERO
	f._dorsal_pivot = _pivot(f._body_mid_pivot, "DorsalPivot")
	f._anal_pivot = _pivot(f._body_mid_pivot, "AnalPivot")
	f._pec_left_pivot = _pivot(f._head_pivot, "PecLeft", Vector3(-float(p.width) * v, -0.2 * v, -1.45 * v))
	f._pec_right_pivot = _pivot(f._head_pivot, "PecRight", Vector3(float(p.width) * v, -0.2 * v, -1.45 * v))
	f._pelvic_left_pivot = _pivot(f._body_mid_pivot, "PelvicL", Vector3(-float(p.width) * 0.45 * v, -_sample(p.bottom, 0.36) * 0.85 * v, 0.15 * v))
	f._pelvic_right_pivot = _pivot(f._body_mid_pivot, "PelvicR", Vector3(float(p.width) * 0.45 * v, -_sample(p.bottom, 0.36) * 0.85 * v, 0.15 * v))
	f._jaw_pivot = _pivot(f._head_pivot, "Jaw", Vector3(0, -0.10 * v, -3.05 * v))
	f._taper_v = 0.0

	# 20-24 longitudinal stations with bounded vertical slices so every species
	# stays crisp and comfortably inside the 520-voxel geometry budget.
	var is_male: bool = int(f.sex) == 0
	var tall_disc: bool = key in ["angelfish", "discus", "yellow_tang", "flowerhorn", "severum"]
	var stations: int = 20 if tall_disc else 24
	var row_step_target: float = 0.25 if tall_disc else 0.20
	var station_dz: float = (4.57 / float(stations)) + 0.015
	var head_cutoff: int = stations >> 2
	# Gill covers hinge at the back of the head and flare on the breath clock.
	var gill_hinge := Vector3(float(p.width) * 0.88, -0.04, lerpf(-3.05, 1.52, float(head_cutoff) / float(stations)))
	f._operculum_left = _pivot(f._head_pivot, "OperculumL", gill_hinge * Vector3(-v, v, v))
	f._operculum_right = _pivot(f._head_pivot, "OperculumR", gill_hinge * v)
	for i in stations:
		var t: float = (float(i) + 0.5) / float(stations)
		var z: float = lerpf(-3.05, 1.52, t)
		var top: float = _sample(p.top, t)
		var bottom: float = _sample(p.bottom, t)
		# Sexual dimorphism & expressive caricature proportions: bold male forehead
		# crest on big cichlids, fuller belly on female livebearers & cute puffers.
		if is_male and key == "flowerhorn" and t < 0.38:
			top *= 1.18
		elif is_male and key in ["oscar", "frontosa"] and t < 0.36:
			top *= 1.09
		if key in ["pea_puffer", "pufferfish", "fantail_goldfish", "bubble_eye_goldfish"] and t > 0.16 and t < 0.72:
			bottom *= 1.08
		elif (not is_male) and key in ["guppy", "platy", "swordtail", "sailfin_molly", "black_balloon_molly", "gold_balloon_molly"] and t > 0.28 and t < 0.72:
			bottom *= 1.10
		var rows: int = mini(10, maxi(1, ceili((top + bottom) / row_step_target)))
		var step_y: float = (top + bottom) / float(rows)
		for row in rows:
			var y: float = -bottom + (float(row) + 0.5) * step_y
			var ny: float = (y + bottom) / (top + bottom) * 2.0 - 1.0
			var width: float = float(p.width) * sqrt(maxf(0.08, 1.0 - ny * ny)) * (0.32 + 0.68 * pow(sin(PI * t), 0.6))
			var parent: Node3D = f._head_pivot if i < head_cutoff else f._body_mid_pivot
			var local_z: float = z if i < head_cutoff else z + 1.5
			var skin: Color = _coat(f, key, t, y, top, bottom, rows)
			_cell(f, parent, Vector3(0, y * v, local_z * v), Vector3(width * 2.0 * v, (step_y + 0.015) * v, station_dz * v), skin)
			# The cover wears the coat under it, so it only shows when it opens.
			if (i == head_cutoff or i == head_cutoff + 1) and absf(y - gill_hinge.y) < 0.30:
				for cover: Node3D in [f._operculum_left, f._operculum_right]:
					var side: float = signf(cover.position.x)
					_cell(f, cover, Vector3(side * (width - 0.02 - gill_hinge.x), y - gill_hinge.y, z - gill_hinge.z) * v,
						Vector3(v * 0.055, (step_y + 0.015) * v, station_dz * v), skin)

	var fin: Color = f.base_color.darkened(0.08)
	var rim: Color = fin.darkened(0.30)
	if not is_catalog:
		fin = f.accent_color.lerp(f.base_color, 0.35)
		rim = fin.darkened(0.28)
	# False when the species has no fin colours of its own below.
	var fin_styled: bool = true
	match key:
		"oscar", "black_balloon_molly":
			fin = Color8(25, 31, 29)
			rim = Color8(49, 57, 49)
		"neon_tetra", "rummy_nose":
			fin = Color(0.30, 0.38, 0.43, 0.42)
			rim = Color(0.43, 0.49, 0.53, 0.55)
		"clownfish":
			rim = Color8(12, 17, 20)
		"yellow_tang":
			fin = Color8(228, 236, 22)
			rim = Color8(193, 199, 24)
		"angelfish":
			fin = f.base_color.darkened(0.14)
			rim = f.accent_color.darkened(0.32)
		"discus":
			fin = f.accent_color.darkened(0.08)
			rim = Color8(212, 62, 46)
		"betta", "halfmoon_betta", "crowntail_betta":
			fin = f.accent_color
			rim = f.base_color.darkened(0.22)
		"panda_cory":
			fin = Color8(20, 22, 26)
			rim = Color8(12, 14, 16)
		"clown_loach":
			fin = Color8(236, 78, 28)
			rim = Color8(184, 48, 18)
		"flowerhorn":
			fin = f.accent_color.lerp(Color8(196, 62, 58), 0.45)
			rim = Color8(136, 208, 226)
		"swordtail":
			fin = f.base_color.lightened(0.08)
			rim = Color8(18, 20, 22)
		"pearl_gourami":
			fin = f.base_color.lightened(0.10)
			rim = Color8(220, 128, 56)
		"blue_hippo_tang":
			fin = Color8(26, 92, 224)
			rim = Color8(16, 18, 24)
		"firefish_goby":
			fin = Color8(242, 92, 42)
			rim = Color8(250, 212, 74)
		"pajama_cardinal":
			fin = Color(0.84, 0.88, 0.68, 0.72)
			rim = Color8(48, 52, 44)
		"mandarin_dragonet":
			fin = Color8(36, 124, 236)
			rim = Color8(246, 124, 32)
		"royal_gramma":
			fin = Color8(244, 204, 38)
			rim = Color8(176, 36, 166)
		"coral_beauty":
			fin = Color8(46, 38, 152)
			rim = Color8(120, 168, 244)
		"boesemani_rainbow":
			fin = Color8(244, 132, 36)
			rim = Color8(248, 212, 94)
		"tiger_barb":
			fin = Color8(206, 58, 40)
			rim = Color8(24, 24, 28)
		"acei", "honey_gourami":
			fin = f.accent_color
			rim = fin.darkened(0.30)
		"yellow_lab", "lemon_tetra":
			fin = f.base_color.lightened(0.10)
			rim = f.accent_color
		"fantail_goldfish", "bubble_eye_goldfish":
			fin = f.accent_color
			rim = f.accent_color.lightened(0.35)
		"dwarf_gourami":
			fin = f.base_color.darkened(0.10)
			rim = f.marking_color
		"jewel":
			fin = f.base_color.lightened(0.05)
			rim = f.accent_color
		"peacock":
			fin = Color8(54, 104, 222)
			rim = f.base_color
		"congo_tetra":
			# Neutral greys land on the palette's greens; a cool one stays silver.
			fin = Color8(150, 178, 206)
			rim = Color8(232, 238, 246)
		"synodontis":
			fin = f.base_color.lightened(0.20)
			rim = f.accent_color
		"killifish":
			fin = _tail_tint(f, f.accent_color)
			rim = f.marking_color
		"sailfin_molly":
			fin = f.base_color.darkened(0.14)
			rim = f.accent_color
		"marble_molly":
			fin = Color8(30, 32, 38)
			rim = Color8(150, 158, 166)
		_:
			fin_styled = false
			if is_catalog and bool(f.get("_tail_color_set")):
				# Dorsal and anal share some of the tail's pigment.
				fin = f.base_color.lerp(f.tail_color, 0.45)
				rim = fin.darkened(0.30)

	var fin_scale: float = clampf(float(f.fin_length_factor), 0.78, 1.28)
	if is_male and key in ["guppy", "ram", "apisto", "sailfin_molly", "betta", "halfmoon_betta", "crowntail_betta"]:
		fin_scale = minf(1.36, fin_scale * 1.12)
	var fin_step: float = 0.28 if tall_disc or key.contains("betta") else 0.22

	# Dorsal/anal outlines attach directly along the contour.
	var dorsal: Array = []
	var anal: Array = []
	match key:
		"oscar":
			dorsal = [Vector2(-0.8, 0.68), Vector2(-0.2, 1.03), Vector2(1.6, 1.28), Vector2(2.3, 1.05), Vector2(2.8, 0.25), Vector2(1.5, 0.62)]
			anal = [Vector2(0.7, -0.70), Vector2(1.5, -1.17), Vector2(2.25, -1.04), Vector2(2.8, -0.22)]
		"yellow_tang":
			dorsal = [Vector2(-0.75, 0.65), Vector2(0.0, 1.28), Vector2(1.1, 1.75), Vector2(1.9, 1.65), Vector2(2.7, 0.22), Vector2(1.6, 0.80)]
			anal = [Vector2(-0.2, -0.75), Vector2(0.6, -1.40), Vector2(1.65, -1.50), Vector2(2.7, -0.20), Vector2(1.5, -0.65)]
		"angelfish":
			dorsal = [Vector2(-0.2, 0.90), Vector2(0.7, 2.35), Vector2(1.65, 2.95), Vector2(2.15, 2.35), Vector2(2.4, 0.60), Vector2(1.4, 0.95)]
			anal = [Vector2(-0.1, -0.90), Vector2(0.8, -2.25), Vector2(1.75, -2.85), Vector2(2.25, -2.15), Vector2(2.45, -0.55), Vector2(1.4, -0.90)]
		"discus":
			dorsal = [Vector2(-0.7, 0.78), Vector2(0.1, 1.56), Vector2(1.2, 1.76), Vector2(2.2, 1.54), Vector2(2.75, 0.35), Vector2(1.5, 0.95)]
			anal = [Vector2(-0.3, -0.82), Vector2(0.5, -1.58), Vector2(1.5, -1.72), Vector2(2.3, -1.46), Vector2(2.75, -0.32), Vector2(1.5, -0.92)]
		"betta", "halfmoon_betta", "crowntail_betta":
			dorsal = [Vector2(-0.1, 0.42), Vector2(0.45, 1.38), Vector2(1.55, 1.52), Vector2(2.25, 1.15), Vector2(2.45, 0.28)]
			anal = [Vector2(-0.15, -0.44), Vector2(0.35, -1.25), Vector2(1.75, -1.45), Vector2(2.65, -1.05), Vector2(2.75, -0.20)]
		"fantail_goldfish":
			dorsal = [Vector2(-0.25, 0.85), Vector2(0.25, 1.62), Vector2(1.35, 1.48), Vector2(1.85, 0.62)]
			anal = [Vector2(1.2, -0.68), Vector2(1.65, -1.16), Vector2(2.3, -0.22)]
		"clownfish":
			dorsal = [Vector2(-0.65, 0.48), Vector2(-0.25, 0.96), Vector2(0.6, 0.96), Vector2(1.3, 1.10), Vector2(2.0, 0.86), Vector2(2.65, 0.20)]
			anal = [Vector2(1.0, -0.42), Vector2(1.3, -0.92), Vector2(2.0, -0.80), Vector2(2.6, -0.18)]
		"black_balloon_molly", "gold_balloon_molly", "marble_molly":
			dorsal = [Vector2(-0.2, 0.55), Vector2(0.2, 1.16), Vector2(1.2, 1.00), Vector2(1.5, 0.38)]
			anal = [Vector2(1.1, -0.7), Vector2(1.6, -1.03), Vector2(1.9, -0.35)]
		"sailfin_molly":
			# Tall sail — genome dorsal_height_factor ~1.85; do not fall through to anal-only.
			dorsal = [Vector2(-0.25, 0.52), Vector2(0.05, 1.55), Vector2(0.85, 2.15), Vector2(1.65, 1.85), Vector2(2.05, 0.42)]
			anal = [Vector2(1.05, -0.62), Vector2(1.55, -1.05), Vector2(2.05, -0.28)]
		"neon_tetra", "rummy_nose":
			dorsal = [Vector2(-0.05, 0.32), Vector2(0.3, 0.95), Vector2(1.1, 0.77), Vector2(0.8, 0.28)]
			anal = [Vector2(0.8, -0.29), Vector2(1.2, -0.82), Vector2(2.25, -0.18)]
		"pea_puffer", "pufferfish", "figure_eight_puffer":
			dorsal = [Vector2(1.15, 0.50), Vector2(1.55, 0.94), Vector2(2.05, 0.62), Vector2(1.95, 0.26)]
			anal = [Vector2(1.25, -0.44), Vector2(1.65, -0.84), Vector2(2.10, -0.52), Vector2(2.00, -0.20)]
		"corydoras", "panda_cory", "julii_cory", "sterbai_cory", "pygmy_cory":
			dorsal = [Vector2(-0.45, 0.68), Vector2(-0.10, 1.48), Vector2(0.75, 1.24), Vector2(0.95, 0.55)]
			anal = [Vector2(1.45, -0.20), Vector2(1.85, -0.64), Vector2(2.30, -0.16)]
		"clown_loach", "mudsifter", "yoyo_loach", "kuhli_loach":
			dorsal = [Vector2(0.05, 0.66), Vector2(0.45, 1.38), Vector2(1.20, 1.14), Vector2(1.35, 0.52)]
			anal = [Vector2(1.35, -0.22), Vector2(1.75, -0.74), Vector2(2.35, -0.16)]
		"bristlenose_pleco", "otocinclus":
			dorsal = [Vector2(-0.35, 0.55), Vector2(0.05, 1.35), Vector2(1.45, 1.42), Vector2(2.35, 0.95), Vector2(2.55, 0.28)]
			anal = [Vector2(1.25, -0.28), Vector2(1.85, -0.72), Vector2(2.45, -0.18)]
		"hillstream_loach", "panda_garra":
			dorsal = [Vector2(-0.35, 0.38), Vector2(0.05, 0.72), Vector2(1.05, 0.68), Vector2(1.55, 0.32)]
			anal = [Vector2(1.15, -0.22), Vector2(1.65, -0.48), Vector2(2.25, -0.14)]
		"dwarf_gourami", "honey_gourami", "sparkling_gourami":
			dorsal = [Vector2(0.05, 0.62), Vector2(0.60, 1.32), Vector2(1.70, 1.18), Vector2(2.10, 0.42)]
			anal = [Vector2(-0.35, -0.62), Vector2(0.35, -1.16), Vector2(1.90, -1.18), Vector2(2.65, -0.22)]
		"ram", "apisto", "peacock", "firemouth", "jewel", "krib", "convict", "yellow_lab", "demasoni", "acei", "severum", "frontosa":
			dorsal = [Vector2(-0.35, 0.72), Vector2(0.15, 1.28), Vector2(1.55, 1.42), Vector2(2.45, 1.05), Vector2(2.65, 0.28)]
			anal = [Vector2(0.55, -0.62), Vector2(1.35, -1.12), Vector2(2.35, -0.88), Vector2(2.60, -0.22)]
		"flowerhorn":
			dorsal = [Vector2(-0.5, 0.84), Vector2(0.3, 1.24), Vector2(1.9, 1.48), Vector2(2.95, 1.15), Vector2(2.75, 0.28), Vector2(1.5, 0.68)]
			anal = [Vector2(0.6, -0.68), Vector2(1.7, -1.28), Vector2(2.85, -1.06), Vector2(2.75, -0.22)]
		"swordtail":
			dorsal = [Vector2(-0.15, 0.38), Vector2(0.20, 1.05), Vector2(1.30, 0.96), Vector2(1.45, 0.32)]
			anal = [Vector2(0.95, -0.36), Vector2(1.45, -0.78), Vector2(1.85, -0.24)]
		"pearl_gourami":
			dorsal = [Vector2(0.05, 0.62), Vector2(0.60, 1.32), Vector2(1.70, 1.18), Vector2(2.10, 0.42)]
			anal = [Vector2(-0.35, -0.62), Vector2(0.35, -1.16), Vector2(1.90, -1.18), Vector2(2.65, -0.22)]
		"freshwater_gar":
			dorsal = [Vector2(1.60, 0.20), Vector2(2.05, 0.56), Vector2(2.55, 0.38), Vector2(2.60, 0.14)]
			anal = [Vector2(1.65, -0.18), Vector2(2.10, -0.52), Vector2(2.55, -0.34), Vector2(2.60, -0.12)]
		"glass_cat":
			dorsal = [Vector2(-0.55, 0.48), Vector2(-0.40, 0.92), Vector2(-0.20, 0.50)]
			anal = [Vector2(-0.45, -0.52), Vector2(0.40, -0.84), Vector2(1.90, -0.62), Vector2(2.70, -0.16)]
		"paradise_fish":
			dorsal = [Vector2(0.05, 0.44), Vector2(0.85, 0.96), Vector2(2.35, 0.94), Vector2(2.75, 0.22)]
			anal = [Vector2(0.20, -0.44), Vector2(1.05, -0.92), Vector2(2.45, -0.90), Vector2(2.78, -0.20)]
		"ropefish", "reedfish":
			dorsal = [Vector2(-0.60, 0.20), Vector2(0.40, 0.44), Vector2(1.80, 0.42), Vector2(2.70, 0.16)]
			anal = [Vector2(1.40, -0.16), Vector2(2.10, -0.38), Vector2(2.70, -0.12)]
		"upside_down_cat", "synodontis":
			dorsal = [Vector2(-0.55, 0.72), Vector2(-0.15, 1.56), Vector2(0.65, 1.28), Vector2(0.90, 0.58)]
			anal = [Vector2(1.30, -0.26), Vector2(1.75, -0.78), Vector2(2.35, -0.18)]
		"bumblebee_goby", "goby", "dragon_goby", "watchman_goby":
			dorsal = [Vector2(-0.55, 0.44), Vector2(-0.15, 0.92), Vector2(0.55, 0.56), Vector2(1.25, 0.88), Vector2(2.10, 0.68), Vector2(2.40, 0.24)]
			anal = [Vector2(0.95, -0.26), Vector2(1.55, -0.68), Vector2(2.25, -0.20)]
		"firefish_goby":
			dorsal = [Vector2(-0.50, 0.38), Vector2(-0.20, 1.95), Vector2(0.35, 1.55), Vector2(0.75, 0.65), Vector2(1.80, 0.82), Vector2(2.40, 0.22)]
			anal = [Vector2(0.85, -0.34), Vector2(1.60, -0.82), Vector2(2.45, -0.18)]
		"black_ghost_knifefish":
			dorsal = []
			anal = [Vector2(-0.85, -0.38), Vector2(0.20, -1.02), Vector2(1.60, -0.96), Vector2(2.65, -0.22)]
		"blue_hippo_tang", "coral_beauty":
			dorsal = [Vector2(-0.65, 0.65), Vector2(0.15, 1.28), Vector2(1.45, 1.48), Vector2(2.45, 1.12), Vector2(2.70, 0.24)]
			anal = [Vector2(-0.10, -0.68), Vector2(0.85, -1.28), Vector2(2.10, -1.24), Vector2(2.68, -0.22)]
		"pajama_cardinal":
			dorsal = [Vector2(-0.45, 0.62), Vector2(0.05, 1.55), Vector2(0.60, 0.72), Vector2(1.20, 1.58), Vector2(2.05, 1.24), Vector2(2.35, 0.30)]
			anal = [Vector2(0.85, -0.58), Vector2(1.55, -1.32), Vector2(2.30, -0.24)]
		"mandarin_dragonet":
			dorsal = [Vector2(-0.55, 0.42), Vector2(-0.05, 1.58), Vector2(0.75, 1.24), Vector2(1.65, 1.12), Vector2(2.30, 0.24)]
			anal = [Vector2(0.90, -0.24), Vector2(1.60, -0.68), Vector2(2.30, -0.18)]
		_:
			# W1-001 / QUEUE S1 — catalog keys without an explicit polygon used to
			# ship anal-only (empty dorsal). Build the same genome-driven sail as
			# non-catalog unless dorsal_absent.
			var d_len: float = clampf(float(f.dorsal_length_factor), 0.5, 2.2) if f.get("dorsal_length_factor") != null else 1.0
			var veil: float = clampf(float(f.finnage), 1.0, 2.0) if f.get("finnage") != null else 1.0
			var d_h_mult: float = clampf(float(f.dorsal_height_factor), 0.45, 2.0) if f.get("dorsal_height_factor") != null else 1.0
			var d_h: float = (0.55 + 0.35 * fin_scale) * lerpf(1.0, veil, 0.45) * d_h_mult
			var top_mid: float = _sample(p.top, 0.46)
			var top_rear: float = _sample(p.top, 0.72)
			var d_z0: float = lerpf(-0.15, -0.55, clampf((d_len - 0.8) / 1.4, 0.0, 1.0))
			var d_z1: float = lerpf(1.25, 2.35, clampf((d_len - 0.5) / 1.7, 0.0, 1.0))
			if not bool(f.dorsal_absent):
				dorsal = [
					Vector2(d_z0, top_mid * 0.85),
					Vector2(lerpf(d_z0, d_z1, 0.30), top_mid + d_h),
					Vector2(lerpf(d_z0, d_z1, 0.82), top_rear + d_h * 0.78),
					Vector2(d_z1, top_rear * 0.72),
				]
			var bot_mid: float = _sample(p.bottom, 0.62)
			var bot_rear: float = _sample(p.bottom, 0.80)
			var a_h: float = (0.45 + 0.30 * fin_scale) * lerpf(1.0, veil, 0.40)
			anal = [
				Vector2(0.85, -bot_mid * 0.82),
				Vector2(1.45, -(bot_mid + a_h)),
				Vector2(2.15, -(bot_rear + a_h * 0.65)),
				Vector2(2.40, -bot_rear * 0.65),
			]

	if not f.dorsal_absent and not dorsal.is_empty():
		_fin(f, f._dorsal_pivot, dorsal, v, fin, rim, 0.0, fin_step)
	var anal_color: Color = f.base_color.darkened(0.08) if key == "panda_cory" else fin
	_fin(f, f._anal_pivot, anal, v, anal_color, rim, 0.0, fin_step)

	var tail: Array = [Vector2(0, 0.15), Vector2(0.65, 0.78), Vector2(1.25, 0.85), Vector2(1.48, 0.43), Vector2(1.48, -0.43), Vector2(1.25, -0.85), Vector2(0.65, -0.78), Vector2(0, -0.15)]
	match key:
		"neon_tetra", "rummy_nose":
			tail = [Vector2(0, 0.08), Vector2(1.25, 0.70), Vector2(0.78, 0), Vector2(1.25, -0.70), Vector2(0, -0.08)]
		"yellow_tang":
			tail = [Vector2(0, 0.15), Vector2(1.05, 0.70), Vector2(0.85, 0), Vector2(1.05, -0.70), Vector2(0, -0.15)]
		"angelfish":
			tail = [Vector2(0, 0.16), Vector2(1.55, 1.25), Vector2(1.05, 0.25), Vector2(0.95, 0.0), Vector2(1.05, -0.25), Vector2(1.55, -1.25), Vector2(0, -0.16)]
		"discus":
			tail = [Vector2(0, 0.20), Vector2(0.75, 0.78), Vector2(1.15, 0.56), Vector2(1.15, -0.56), Vector2(0.75, -0.78), Vector2(0, -0.20)]
		"betta":
			tail = [Vector2(0, 0.16), Vector2(0.85, 1.15), Vector2(1.75, 1.05), Vector2(2.05, 0.35), Vector2(2.05, -0.45), Vector2(1.70, -1.10), Vector2(0.80, -1.15), Vector2(0, -0.16)]
		"halfmoon_betta":
			tail = [Vector2(0, 0.16), Vector2(0.45, 1.55), Vector2(1.35, 1.55), Vector2(1.95, 0.85), Vector2(2.05, 0.0), Vector2(1.95, -0.85), Vector2(1.35, -1.55), Vector2(0.45, -1.55), Vector2(0, -0.16)]
		"crowntail_betta":
			tail = [Vector2(0, 0.16), Vector2(1.45, 1.30), Vector2(0.95, 0.70), Vector2(1.85, 0.60), Vector2(1.15, 0.18), Vector2(1.95, 0.0), Vector2(1.15, -0.18), Vector2(1.85, -0.60), Vector2(0.95, -0.70), Vector2(1.45, -1.30), Vector2(0, -0.16)]
		"pea_puffer", "pufferfish":
			tail = [Vector2(0, 0.11), Vector2(0.82, 0.42), Vector2(0.92, 0.0), Vector2(0.82, -0.42), Vector2(0, -0.11)]
		"corydoras", "panda_cory":
			tail = [Vector2(0, 0.13), Vector2(1.25, 0.74), Vector2(0.72, 0.0), Vector2(1.25, -0.74), Vector2(0, -0.13)]
		"clown_loach":
			tail = [Vector2(0, 0.15), Vector2(1.65, 0.92), Vector2(0.82, 0.0), Vector2(1.65, -0.92), Vector2(0, -0.15)]
		"swordtail":
			tail = [Vector2(0, 0.14), Vector2(1.05, 0.62), Vector2(1.20, 0.0), Vector2(1.05, -0.48), Vector2(0, -0.14)]
		"pearl_gourami":
			tail = [Vector2(0, 0.15), Vector2(1.15, 0.78), Vector2(1.35, 0.25), Vector2(1.15, 0.0), Vector2(1.35, -0.25), Vector2(1.15, -0.78), Vector2(0, -0.15)]
		"scissortail", "glass_cat", "upside_down_cat", "synodontis":
			tail = [Vector2(0, 0.10), Vector2(1.55, 0.88), Vector2(0.75, 0.0), Vector2(1.55, -0.88), Vector2(0, -0.10)]
		"paradise_fish":
			tail = [Vector2(0, 0.15), Vector2(1.85, 1.15), Vector2(1.05, 0.24), Vector2(0.85, 0.0), Vector2(1.05, -0.24), Vector2(1.85, -1.15), Vector2(0, -0.15)]
		"freshwater_gar", "ropefish", "reedfish", "snakehead":
			tail = [Vector2(0, 0.12), Vector2(0.75, 0.44), Vector2(1.10, 0.22), Vector2(1.10, -0.22), Vector2(0.75, -0.44), Vector2(0, -0.12)]
		_:
			# Honor genome tail_shape for catalog + procedural (was catalog-fan only).
			var ts: int = int(f.tail_shape) if f.get("tail_shape") != null else 0
			match ts:
				0:  # Forked
					tail = [Vector2(0, 0.12), Vector2(1.35, 0.80), Vector2(0.75, 0.0), Vector2(1.35, -0.80), Vector2(0, -0.12)]
				1:  # Fan
					tail = [Vector2(0, 0.15), Vector2(0.70, 0.92), Vector2(1.45, 0.88), Vector2(1.65, 0.35), Vector2(1.65, -0.35), Vector2(1.45, -0.88), Vector2(0.70, -0.92), Vector2(0, -0.15)]
				2:  # Lyre
					tail = [Vector2(0, 0.14), Vector2(1.65, 1.05), Vector2(0.95, 0.28), Vector2(0.85, 0.0), Vector2(0.95, -0.28), Vector2(1.65, -1.05), Vector2(0, -0.14)]
				3:  # Square
					tail = [Vector2(0, 0.15), Vector2(1.20, 0.68), Vector2(1.25, -0.68), Vector2(0, -0.15)]
				4:  # Lunate (crescent)
					tail = [Vector2(0, 0.12), Vector2(1.55, 1.10), Vector2(1.00, 0.45), Vector2(0.70, 0.0), Vector2(1.00, -0.45), Vector2(1.55, -1.10), Vector2(0, -0.12)]
				5:  # Lanceolate (point)
					tail = [Vector2(0, 0.14), Vector2(0.75, 0.56), Vector2(1.55, 0.0), Vector2(0.75, -0.56), Vector2(0, -0.14)]

	var tail_color: Color = Color8(248, 218, 36) if key == "blue_hippo_tang" else (Color8(234, 42, 34) if key == "red_tail_shark" else (fin if fin_styled and is_catalog else _tail_tint(f, fin)))
	var tail_rim: Color = Color8(16, 18, 24) if key == "blue_hippo_tang" else (Color8(176, 24, 22) if key == "red_tail_shark" else (rim if fin_styled and is_catalog else _tail_tint(f, fin).darkened(0.28)))
	var veil_tail: float = lerpf(1.0, clampf(float(f.finnage), 1.0, 2.0), 0.40) if (not is_catalog and f.get("finnage") != null) else 1.0
	var tail_scaled: Array = _scale_fin_pts(tail, lerpf(1.0, fin_scale, 0.5) * veil_tail, lerpf(1.0, fin_scale, 0.35) * veil_tail)
	if f.double_tail:
		var dt_pts: Array = _scale_fin_pts([Vector2(0, 0.15), Vector2(1.75, 1.10), Vector2(1.35, 0), Vector2(1.75, -1.10), Vector2(0, -0.15)], lerpf(1.0, fin_scale, 0.5), 1.0)
		for side: float in [-1.0, 1.0]:
			_fin(f, f._tail_pivot, dt_pts, v, tail_color, tail_rim, side * 0.25 * v, fin_step)
	else:
		_fin(f, f._tail_pivot, tail_scaled, v, tail_color, tail_rim, 0.0, fin_step)

	# Signature dorsal accents: royal gramma false eyespot + firefish flame tip.
	if key == "royal_gramma":
		_cell(f, f._dorsal_pivot, Vector3(0.0, 0.72 * v, -0.25 * v), Vector3(v * 0.10, 0.26 * v, 0.28 * v), Color8(14, 14, 18))
	elif key == "firefish_goby":
		_cell(f, f._dorsal_pivot, Vector3(0.0, 1.88 * v, -0.18 * v), Vector3(v * 0.09, 0.24 * v, 0.24 * v), Color8(252, 118, 34))

	# Yellow lab: the black band along the dorsal is the species' field mark.
	if key == "yellow_lab":
		for s in 6:
			var band_z: float = 0.25 + float(s) * 0.36
			_cell(f, f._dorsal_pivot, Vector3(0.0, (1.16 + band_z * 0.05) * v, band_z * v), Vector3(v * 0.09, 0.15 * v, 0.38 * v), f.accent_color)

	# Swordtail: elongated black-edged lower caudal sword extension (males only — #32).
	if key == "swordtail" and is_male:
		for s in 5:
			var sz: float = 0.95 + float(s) * 0.42
			var sy: float = -0.42 - float(s) * 0.06
			var sw_h: float = maxf(0.06, 0.17 - float(s) * 0.022)
			_cell(f, f._tail_pivot, Vector3(0.0, sy * v, sz * v), Vector3(v * 0.07, sw_h * v, 0.44 * v), f.accent_color)
			_cell(f, f._tail_pivot, Vector3(0.0, (sy - sw_h * 0.55) * v, sz * v), Vector3(v * 0.08, 0.045 * v, 0.44 * v), Color8(16, 18, 20))

	# Rummy-nose: iconic bold black-and-white horizontal tail bars.
	if key == "rummy_nose":
		for band_y: float in [0.38, 0.0, -0.38]:
			_cell(f, f._tail_pivot, Vector3(0.0, band_y * v, 0.78 * v), Vector3(v * 0.09, 0.11 * v, 0.72 * v), Color8(16, 18, 22))
		for white_y: float in [0.19, -0.19]:
			_cell(f, f._tail_pivot, Vector3(0.0, white_y * v, 0.68 * v), Vector3(v * 0.08, 0.10 * v, 0.56 * v), Color8(236, 240, 242))

	# Scissortail: a dark blotch near the tip of each lobe, on white.
	if key == "scissortail":
		for lobe: float in [-1.0, 1.0]:
			_cell(f, f._tail_pivot, Vector3(0.0, lobe * 0.58 * v, 1.12 * v), Vector3(v * 0.09, 0.20 * v, 0.26 * v), Color8(20, 22, 26))

	# Pectoral fins (bright tangerine signature on Sterba's cory).
	var pec_col: Color = Color8(244, 134, 34) if key == "sterbai_cory" else fin
	var pec_rim: Color = Color8(196, 86, 22) if key == "sterbai_cory" else rim
	for pec: Node3D in [f._pec_left_pivot, f._pec_right_pivot]:
		_fin(f, pec, [Vector2(0, 0), Vector2(0.60, -0.16), Vector2(0.48, -0.60), Vector2(0.1, -0.25)], v, pec_col, pec_rim, 0.0, 0.28)

	# Pelvic fins / long ventral feelers (populates _pelvic_left/right_pivot).
	if key in ["angelfish", "pearl_gourami", "dwarf_gourami", "honey_gourami", "betta", "halfmoon_betta", "crowntail_betta"] or (not is_catalog and bool(f.ventral_feelers)):
		var thread_len: float = 1.95 if key == "angelfish" else (1.55 if key in ["pearl_gourami", "dwarf_gourami", "honey_gourami"] else 1.25)
		var seg_at := Vector3(0.0, -0.65, 0.72) * thread_len * 0.25 * v
		var seg_size := Vector3(v * 0.06, v * 0.09, v * 0.34)
		for pel: Node3D in [f._pelvic_left_pivot, f._pelvic_right_pivot]:
			_chain(f, pel, "Feeler", "veil", 0.65, [
				{"at": Vector3.ZERO, "cells": [[seg_at * 0.5, seg_size, fin], [seg_at * 1.5, seg_size, fin]]},
				{"at": seg_at * 2.0, "cells": [[seg_at * 0.5, seg_size, fin], [seg_at * 1.5, seg_size, rim]]},
			])
	elif key in ["fantail_goldfish", "bubble_eye_goldfish", "oscar", "flowerhorn", "discus", "clown_loach", "corydoras", "panda_cory", "ram", "apisto", "bristlenose_pleco"]:
		for pel: Node3D in [f._pelvic_left_pivot, f._pelvic_right_pivot]:
			_cell(f, pel, Vector3(0.0, -0.22 * v, 0.24 * v), Vector3(v * 0.07, v * 0.32, v * 0.44), fin)
			_cell(f, pel, Vector3(0.0, -0.38 * v, 0.32 * v), Vector3(v * 0.08, v * 0.06, v * 0.36), rim)

	# Sensory barbels for bottom-dwelling catfish & loaches.
	if key in ["corydoras", "panda_cory", "sterbai_cory", "clown_loach", "kuhli_loach", "bristlenose_pleco", "kuhli"] or bool(f.has_barbels):
		var barb_col: Color = f.base_color.darkened(0.25)
		for side: float in [-1.0, 1.0]:
			for pair in 3:
				var spread: float = (0.14 + float(pair) * 0.11) * side
				var drop: float = -0.18 - float(pair) * 0.07
				var fwd: float = -3.14 - float(pair) * 0.05
				if pair < 2:
					_cell(f, f._head_pivot, Vector3(spread * v, drop * v, fwd * v), Vector3(v * 0.05, v * 0.05, v * 0.34), barb_col)
					continue
				# The outermost, longest pair hangs loose from its root at the lip.
				var half := Vector3(v * 0.05, v * 0.05, v * 0.17)
				_chain(f, f._head_pivot, "Barbel", "fin", 0.7, [
					{"at": Vector3(spread, drop, fwd + 0.17) * v, "cells": [[Vector3(0, 0, -0.085 * v), half, barb_col]]},
					{"at": Vector3(0, 0, -0.17 * v), "cells": [[Vector3(0, 0, -0.085 * v), half, barb_col]]},
				])

	var eye: Vector2 = p.eye
	var eye_x: float = float(p.width) * 0.92 * v
	var cute_eyes: bool = key in ["neon_tetra", "cardinal_tetra", "rummy_nose", "pea_puffer", "pufferfish", "clownfish", "watchman_goby", "firefish_goby", "corydoras", "panda_cory", "sterbai_cory", "pajama_cardinal"]
	var eye_r: float = (0.138 if cute_eyes else 0.118) * v * f.eye_size_factor
	var iris: Color = _iris_color(key)
	f._eye_left_pivot = _pivot(f._head_pivot, "EyeLeft", Vector3(-eye_x, eye.y * v, eye.x * v))
	f._eye_right_pivot = _pivot(f._head_pivot, "EyeRight", Vector3(eye_x, eye.y * v, eye.x * v))
	for ep: Node3D in [f._eye_left_pivot, f._eye_right_pivot]:
		_cell(f, ep, Vector3.ZERO, Vector3(v * 0.095, eye_r * 2.65, eye_r * 2.65), iris, "eye")
		_cell(f, ep, Vector3(signf(ep.position.x) * v * 0.042, 0, 0), Vector3(v * 0.065, eye_r * 1.85, eye_r * 1.85), Color8(6, 10, 14), "eye")
		_cell(f, ep, Vector3(signf(ep.position.x) * v * 0.078, eye_r * 0.44, -eye_r * 0.28), Vector3(v * 0.036, eye_r * 0.52, eye_r * 0.52), Color8(248, 250, 245), "eye")
		if cute_eyes:
			_cell(f, ep, Vector3(signf(ep.position.x) * v * 0.072, -eye_r * 0.36, eye_r * 0.26), Vector3(v * 0.030, eye_r * 0.26, eye_r * 0.26), Color8(216, 236, 250), "eye")

	f._motion_gaze = MotionGaze.new(hash(f.id) if f.id != "" else hash(f.get_instance_id()))

	# Expressive animated mouth/lips on _jaw_pivot + subtle gill-plate operculum arc.
	if key in ["pea_puffer", "pufferfish", "flowerhorn", "oscar", "clownfish", "blue_hippo_tang", "yellow_tang", "watchman_goby", "royal_gramma", "boesemani_rainbow", "pajama_cardinal", "ram", "apisto"]:
		var lip_col: Color = f.base_color.lightened(0.24) if key in ["pea_puffer", "pufferfish", "watchman_goby"] else f.base_color.darkened(0.28)
		var lip_w: float = float(p.width) * (0.48 if key in ["pea_puffer", "pufferfish"] else 0.42) * v
		_cell(f, f._jaw_pivot, Vector3(0.0, 0.02 * v, -0.06 * v), Vector3(lip_w * 2.0, v * 0.14, v * 0.16), lip_col)
		_cell(f, f._jaw_pivot, Vector3(0.0, -0.05 * v, -0.08 * v), Vector3(lip_w * 1.6, v * 0.06, v * 0.12), Color8(18, 20, 24))
	if key in ["blue_hippo_tang", "yellow_tang", "royal_gramma", "boesemani_rainbow", "coral_beauty", "discus", "angelfish", "flowerhorn", "oscar", "betta", "halfmoon_betta", "crowntail_betta", "pearl_gourami", "clownfish", "pajama_cardinal"]:
		var gill_col: Color = f.base_color.darkened(0.32)
		var gill_x: float = float(p.width) * 0.90 * v
		for cover: Node3D in [f._operculum_left, f._operculum_right]:
			_cell(f, cover, Vector3(signf(cover.position.x) * gill_x, -0.04 * v, -1.78 * v) - cover.position, Vector3(v * 0.055, v * 0.52, v * 0.075), gill_col)

	if f.eye_sac_size > 0.0:
		for side: float in [-1.0, 1.0]:
			var sac_pivot: Node3D = _pivot(f._head_pivot, "EyeSacLeft" if side < 0 else "EyeSacRight", Vector3(side * 0.66 * v, -0.36 * v, -2.70 * v))
			var radius: float = 0.52 * f.eye_sac_size * v
			for band in 7:
				var y: float = (float(band) - 3.0) / 3.5
				var chord: float = sqrt(1.0 - y * y) * radius * 2.0
				_cell(f, sac_pivot, Vector3(0, y * radius, 0), Vector3(chord, radius * 0.30, chord), f.base_color.lightened(0.38).darkened(0.06 * absf(y)))

	# Tail ocellus is an anatomical landmark, rather than a random body dot.
	if key == "oscar" or (not is_catalog and bool(f.eye_spot)):
		for side: float in [-1.0, 1.0]:
			_cell(f, f._tail_pivot, Vector3(side * v * 0.07, v * 0.28, v * 0.38), Vector3(v * 0.04, v * 0.33, v * 0.33), Color8(224, 83, 26))
			_cell(f, f._tail_pivot, Vector3(side * v * 0.10, v * 0.28, v * 0.38), Vector3(v * 0.04, v * 0.18, v * 0.18), Color8(12, 18, 20))

	_cell(f, f._jaw_pivot, Vector3.ZERO, Vector3(v * 0.22, v * 0.04, v * 0.08), f.base_color.darkened(0.55))
	f._built_eye = eye_r * 2.0
	f._built_body_h = v * (_sample(p.top, 0.4) + _sample(p.bottom, 0.4))
	f._body_proportions = Vector3(f.body_width_factor, f.body_depth_factor / float(p.depth), f.body_elongation / float(p.length))
	f._bank_pivot.scale = f._body_proportions * f._display_scale * f._affect_scale
	f._lod_paint_role = "body"
	return true
