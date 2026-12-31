# Shared procedural snail-shell builder.
#
# Used by BOTH world.gd (live snails) and creature_creator.gd (preview) so the
# two never drift — previously each had its own copy of the shape match and the
# preview only knew the original four shapes. Geometry is emitted as voxel boxes
# through an add_box callback so each caller keeps its own mesh / material
# plumbing:
#     add_box.call(parent: Node3D, pos: Vector3, size: Vector3, color: Color)
#
# Shared anatomy for the tank and previews. Live snails animate the paired
# stalks from their base on the foot.
#
# Model frame: the head is +X (eye stalks, aperture lip, the foot's long axis)
# and the shell's dorsal side is +Y. snail.gd turns +X onto the crawl
# direction; the previews turn it toward their camera.
#
# class_name intentionally omitted — preloaded as a const where used.
extends RefCounted


static func _field(d: Dictionary, k: String, def: Variant) -> Variant:
	return d[k] if d.has(k) else def


# g is a genome-style dict. Recognised keys (all optional, sensible defaults):
#   shell_color, shell_accent_color, body_color (Color)
#   shell_size, spire_height, aperture_flare, shell_spines, toxin_level (float)
#   whorl_count, shell_pattern, generation (int)
#   shell_shape, operculum
# foot_parent (optional): a pivot for the foot, a sibling of `parent` in the
# same frame. It is moved to the sole and the foot box hangs above it, so a
# caller can squash the foot without the sole leaving the surface (live snail).
static func build(parent: Node3D, g: Dictionary, add_box: Callable,
		foot_parent: Node3D = null) -> void:
	var ss: float = maxf(0.2, float(_field(g, "shell_size", 1.0)))
	var shape: String = String(_field(g, "shell_shape", "turbo"))
	var spire: float = clampf(float(_field(g, "spire_height", 1.0)), 0.4, 2.0)
	var whorls: int = clampi(int(_field(g, "whorl_count", 4)), 3, 8)
	var flare: float = clampf(float(_field(g, "aperture_flare", 0.0)), 0.0, 1.0)
	var operculum: bool = bool(_field(g, "operculum", false))
	var pattern: int = int(_field(g, "shell_pattern", 0))
	var spines: float = clampf(float(_field(g, "shell_spines", 0.0)), 0.0, 1.0)
	var toxin: float = clampf(float(_field(g, "toxin_level", 0.0)), 0.0, 1.0)
	var generation: int = int(_field(g, "generation", 0))
	var form_detail: int = clampi(int(_field(g, "form_detail", 2)), 0, 2)
	var pat_scale: float = clampf(float(_field(g, "shell_pattern_scale", 0.5)), 0.0, 1.0)
	var pat_density: float = clampf(float(_field(g, "shell_pattern_density", 0.5)), 0.0, 1.0)
	var whorl_mul: int = 2 if form_detail >= 1 else 1

	var sc_v: Variant = _field(g, "shell_color", Color8(135, 44, 176))
	var shell_color: Color = sc_v if sc_v is Color else Color8(135, 44, 176)
	if toxin > 0.35:
		shell_color = shell_color.lerp(Color8(246, 220, 64), toxin * 0.35)
	# Banding colour: explicit shell_accent_color (alpha > 0.5) else a darker shade.
	var acc_v: Variant = _field(g, "shell_accent_color", null)
	var shell_dark: Color = (acc_v as Color) if (acc_v is Color and (acc_v as Color).a > 0.5) \
		else shell_color.darkened(0.22)
	var body_v: Variant = _field(g, "body_color", null)
	var body_color: Color = body_v if body_v is Color else Color8(44, 31, 21)

	# Alternate light / dark per whorl index for the classic banded look.
	var band := func(i: int) -> Color:
		return shell_color if (i % 2) == 0 else shell_dark

	match shape:
		"trochus":
			# Pointed cone: stacked whorls shrinking smoothly toward the tip.
			var n: int = whorls * 2
			for i in n:
				var t: float = float(i) / float(maxi(1, n - 1))
				var y: float = (0.02 + t * 0.42 * spire) * ss
				var s: float = (0.2 * (1.0 - t * 0.82)) * ss
				add_box.call(parent, Vector3(0, y, 0),
					Vector3(maxf(s, 0.02), maxf(s * 0.72, 0.42 * spire * ss / float(n - 1) + 0.01),
						maxf(s, 0.02)), band.call(i))
		"tower":
			# A broad shoulder above each narrow suture. Adjacent whorls
			# lean backward together and share no coplanar sides.
			var n: int = maxi(whorls, 6)
			var step: float = 0.66 * spire * ss / float(n)
			for i in n:
				var t: float = float(i) / float(n - 1)
				var width: float = lerpf(0.17, 0.045, t) * ss
				var x: float = -0.115 * t * ss
				var y: float = -0.012 * ss + step * float(i)
				add_box.call(parent, Vector3(x, y + step * 0.32, 0),
					Vector3(width, step * 0.69, width * 0.92), shell_color)
				add_box.call(parent, Vector3(x - 0.006 * ss, y + step * 0.82, 0),
					Vector3(width * 0.70, step * 0.43, width * 0.66), shell_dark)
		"assassin":
			# Bumblebee-striped predatory spindle (Clea helena) with pointed spire.
			var n: int = maxi(whorls, 5) * 2
			for i in n:
				var t: float = float(i) / float(maxi(1, n - 1))
				var y: float = (0.02 + t * 0.52 * spire) * ss
				var s: float = (0.16 * (1.0 - t * 0.78)) * ss
				var stripe: Color = Color8(232, 186, 54) if (i % 2) == 0 else Color8(42, 28, 22)
				add_box.call(parent, Vector3(0, y, 0),
					Vector3(maxf(s, 0.02), maxf(s * 0.8, 0.52 * spire * ss / float(n - 1) + 0.01),
						maxf(s, 0.02)), stripe)
		"horned":
			# Horned Nerite (Clithon corona): striped golden-olive dome + calcite crown horns.
			var n: int = maxi(whorls, 4) * 3
			for i in n:
				var t: float = float(i) / float(maxi(1, n - 1))
				var ang: float = t * TAU * 1.4
				var r: float = (0.03 + t * 0.13) * ss
				var s: float = (0.06 + t * 0.09) * ss
				add_box.call(parent, Vector3(cos(ang) * r, 0.04 * ss + sin(ang) * r * 0.45, 0.0),
					Vector3(s, s, s), band.call(i))
			for h_i in 5:
				var hang: float = lerpf(-1.3, 1.3, float(h_i) / 4.0)
				add_box.call(parent,
					Vector3(cos(hang) * 0.15 * ss, 0.14 * ss + absf(sin(hang)) * 0.05 * ss, sin(hang) * 0.06 * ss),
					Vector3(0.024 * ss, 0.09 * ss, 0.024 * ss), shell_dark)
		"ramshorn":
			# A single planispiral for previews, growth and shell wear.
			# Wind outward to the foot. A raised seam follows both faces.
			var n: int = clampi(whorls * 6, 30, 36)
			var center := Vector3(-0.042 * ss, 0.084 * ss, 0)
			# The central septum closes the gap inside the first turn.
			add_box.call(parent, center, Vector3(0.175, 0.175, 0.016) * ss, shell_dark)
			var turns: float = 1.35 + float(whorls) * 0.10
			for i in n:
				var t: float = float(i) / float(n - 1)
				var angle: float = (t - 1.0) * TAU * turns - 0.86
				var r: float = (0.018 + t * 0.155) * ss
				var size: float = (0.038 + t * 0.078) * ss
				var radial := Vector3(cos(angle), sin(angle), 0)
				add_box.call(parent, center + radial * r,
					Vector3(size, size, size * 0.62), shell_color)
				add_box.call(parent, center + radial * (r - size * 0.23),
					Vector3(size * 0.42, size * 0.42, size * 0.78 + ss * 0.01), shell_dark.darkened(0.25))
		"limpet":
			# Low conical cap: stacked flattened discs shrinking upward (smooth
			# dome), no spire.
			for i in 4:
				var t: float = float(i) / 3.0
				var s: float = (0.3 - t * 0.22) * ss
				var y: float = (0.01 + t * 0.07) * ss
				add_box.call(parent, Vector3(0, y, 0),
					Vector3(s, maxf(0.035 * ss, 0.02), s * 0.85), band.call(i))
		"conch":
			# Large globose body whorl (rounded cluster) plus a short spire.
			for off in [Vector3(0, 0, 0), Vector3(0.1, 0.03, 0.0), Vector3(-0.09, 0.03, 0.04),
					Vector3(0.0, 0.02, -0.08)]:
				add_box.call(parent, off * ss + Vector3(0, 0.07 * ss, 0),
					Vector3(0.2, 0.2, 0.22) * ss, shell_color)
			var nc: int = maxi(whorls - 1, 3)
			for i in nc:
				var t: float = float(i) / float(maxi(1, nc - 1))
				var y: float = (0.2 + t * 0.2 * spire) * ss
				var s: float = (0.12 * (1.0 - t * 0.7)) * ss
				add_box.call(parent, Vector3(0.02 * ss, y, -0.03 * ss),
					Vector3(maxf(s, 0.02), maxf(s, 0.02), maxf(s, 0.02)), band.call(i))
		"nassarius":
			# Small low ovoid that rides the substrate.
			add_box.call(parent, Vector3(0, 0.02 * ss, 0),
				Vector3(0.18, 0.11, 0.22) * ss, shell_color)
			add_box.call(parent, Vector3(0, 0.1 * ss, -0.03 * ss),
				Vector3(0.11, 0.08, 0.13) * ss, shell_dark)
			add_box.call(parent, Vector3(0, 0.15 * ss, -0.05 * ss),
				Vector3(0.05, 0.05, 0.06) * ss, shell_color)
		"apple":
			# Rounded globose shell: a 5-voxel body-whorl cluster + small apex.
			for off in [Vector3(0, 0, 0), Vector3(0.09, 0.03, 0.0), Vector3(-0.09, 0.03, 0.0),
					Vector3(0, 0.02, 0.09), Vector3(0, 0.02, -0.09)]:
				add_box.call(parent, off * ss + Vector3(0, 0.07 * ss, 0),
					Vector3(0.17, 0.17, 0.17) * ss, shell_color)
			add_box.call(parent, Vector3(0, 0.2 * ss, -0.03 * ss),
				Vector3(0.1, 0.09, 0.1) * ss, shell_dark)
		_:
			# turbo: low rounded vertical spiral, fattening toward the outer
			# whorl. More voxels than the legacy build so it reads as a curve.
			var n: int = (whorls * 5 + 4) * whorl_mul
			for i in n:
				var t: float = float(i) / float(maxi(1, n - 1))
				var ang: float = t * TAU * (0.5 * float(whorls) + 0.5)
				var r: float = (0.03 + t * 0.15) * ss
				var s: float = (0.055 + t * 0.115) * ss
				var whorl_col: Color = band.call(i)
				var box_s: float = s
				if i == n - 1:
					whorl_col = shell_color.lightened(0.4)
					box_s = s * 0.72
				add_box.call(parent, Vector3(cos(ang) * r, 0.03 * ss + sin(ang) * r * spire, 0.0),
					Vector3(box_s, box_s, box_s), whorl_col)
				if i % 5 == 0:
					add_box.call(parent, Vector3(cos(ang) * r * 0.82, 0.03 * ss + sin(ang) * r * spire, 0.0),
						Vector3(s * 0.35, 0.012 * ss, s * 0.35), shell_color.darkened(0.45))
				if i == int(n * 0.72):
					add_box.call(parent, Vector3(cos(ang) * r, 0.08 * ss + sin(ang) * r * spire, 0.0),
						Vector3(s * 0.28, s * 0.28, s * 0.28), shell_color.lightened(0.55))

	# ---- Shell colour pattern overlay (on top of the per-whorl banding) ----
	if pattern == 1:
		var band_n: int = clampi(2 + int(round(pat_density * 4.0)), 2, 6)
		for bi in band_n:
			var t: float = float(bi) / float(maxi(1, band_n - 1))
			var ang: float = t * TAU * 1.4
			var r: float = (0.04 + t * 0.12) * ss
			add_box.call(parent, Vector3(cos(ang) * r, 0.05 * ss + sin(ang) * r * 0.35, 0.0),
				Vector3(0.04 + pat_scale * 0.03, 0.02, 0.04 + pat_scale * 0.02) * ss, shell_dark)
	elif pattern == 2:
		# Spots: density adds more, scale enlarges them.
		var spot_n: int = clampi(2 + int(round(pat_density * 3.0)), 2, 5)
		var sps: float = 0.03 + pat_scale * 0.03
		for si in spot_n:
			var t2: float = float(si) / float(maxi(1, spot_n - 1))
			var ang2: float = lerpf(-1.0, 1.0, t2)
			add_box.call(parent,
				Vector3(cos(ang2) * 0.08 * ss, (0.06 + t2 * 0.08) * ss, sin(ang2) * 0.06 * ss),
				Vector3(sps, sps, sps) * ss, shell_dark)
	elif pattern == 3:
		# Zigzag: density adds segments, scale thickens them.
		var zz_n: int = clampi(4 + int(round(pat_density * 4.0)), 4, 8)
		var zzs: float = 0.025 + pat_scale * 0.02
		for i in zz_n:
			var ang: float = lerpf(-1.2, 1.2, float(i) / float(maxi(1, zz_n - 1)))
			var zz_y: float = (0.05 + (0.03 if i % 2 == 0 else -0.02)) * ss
			add_box.call(parent, Vector3(cos(ang) * 0.13 * ss, zz_y, sin(ang) * 0.13 * ss * 0.4),
				Vector3(zzs, 0.05, zzs) * ss, shell_dark)
	# Flared aperture lip (conch / apple).
	if flare > 0.05:
		var flare_col: Color = shell_color.lightened(0.06)
		var fr: float = (0.18 + flare * 0.12) * ss
		for i in 5:
			var ang: float = lerpf(-1.4, 1.4, float(i) / 4.0)
			add_box.call(parent,
				Vector3(cos(ang) * fr, 0.02 * ss, sin(ang) * fr * 0.5 + 0.06 * ss),
				Vector3(0.05, 0.06, 0.04) * ss, flare_col)
	# Defensive shell spines.
	if spines > 0.12:
		var spine_col: Color = shell_dark.lightened(0.08)
		var spine_count: int = clampi(int(round(2.0 + spines * 6.0)), 2, 8)
		for i in spine_count:
			var t: float = float(i) / float(maxi(1, spine_count - 1))
			var ang: float = lerpf(-1.2, 1.2, t)
			var r: float = (0.10 + 0.14 * spines) * ss
			var h: float = (0.03 + 0.08 * spines) * ss
			add_box.call(parent,
				Vector3(cos(ang) * r, 0.09 * ss + sin(ang) * r * 0.55, sin(ang) * r * 0.2),
				Vector3(0.03 * ss, h, 0.03 * ss), spine_col)
	# Toxic mantle frills (warning signal) + growth-ring ridges on old lineages.
	if toxin > 0.28:
		var mantle_col: Color = shell_color.lerp(Color8(246, 230, 128), clampf(toxin * 0.42, 0.0, 0.42))
		var frill_n: int = clampi(3 + int(toxin * 4.0), 3, 7)
		for i in frill_n:
			var t: float = float(i) / float(maxi(1, frill_n - 1))
			var ang: float = lerpf(-1.1, 1.1, t)
			var r2: float = (0.12 + ss * 0.10) * ss
			add_box.call(parent, Vector3(cos(ang) * r2, -0.01 * ss, sin(ang) * r2 * 0.35),
				Vector3(0.035, 0.028, 0.04) * ss, mantle_col)
	if generation >= 3:
		var ring_col: Color = shell_dark.lightened(0.18)
		var ring_count: int = clampi(1 + int(generation / 3.0), 1, 4)
		for i in ring_count:
			var frac: float = float(i + 1) / float(ring_count + 1)
			var ry: float = (0.02 + frac * 0.16) * ss
			var rs: float = (0.20 - frac * 0.04) * ss
			add_box.call(parent, Vector3(0, ry, -0.02 * ss),
				Vector3(rs, 0.016 * ss, rs), ring_col)

	# ---- Foot + operculum ----
	var foot_col: Color = body_color
	if shell_color.get_luminance() < 0.22:
		foot_col = shell_color.darkened(0.2)
	else:
		foot_col = shell_color.lightened(0.32).lerp(body_color, 0.4)
	var foot_y: float = -0.05 * ss if shape == "nassarius" else -0.12 * ss
	var foot_size: Vector3
	if shape == "nassarius":
		foot_size = Vector3(0.28, 0.04, 0.20) * ss
	elif shape == "apple" or shape == "conch":
		foot_size = Vector3(0.3, 0.07, 0.22) * ss
	else:
		foot_size = Vector3(0.24, 0.06, 0.16) * ss
	if foot_parent != null:
		foot_parent.position = Vector3(0, foot_y - foot_size.y * 0.5, 0)
		add_box.call(foot_parent, Vector3(0, foot_size.y * 0.5, 0), foot_size, foot_col)
	else:
		add_box.call(parent, Vector3(0, foot_y, 0), foot_size, foot_col)
	# Use one coordinate system for all soft tissue. In a preview there
	# is no foot pivot, so the sole itself is below the model origin.
	var head_host: Node3D = foot_parent if foot_parent != null else parent
	var sole: float = 0.0 if foot_parent != null else foot_y - foot_size.y * 0.5
	var top: float = sole + foot_size.y
	# A muscular mantle bridges the sole and the body whorl. The tapering
	# tail and protruding muzzle break up the old rectangular silhouette.
	add_box.call(head_host, Vector3(0, top + 0.042 * ss, 0),
		Vector3(foot_size.x * 0.74, 0.115 * ss, foot_size.z * 0.82), foot_col.darkened(0.16))
	add_box.call(head_host, Vector3(-foot_size.x * 0.55, sole + foot_size.y * 0.32, 0),
		Vector3(0.075 * ss, foot_size.y * 0.62, foot_size.z * 0.56), foot_col)
	var muzzle_x: float = foot_size.x * 0.50
	add_box.call(head_host, Vector3(muzzle_x, top - 0.004 * ss, 0),
		Vector3(0.108, 0.075, 0.134) * ss, foot_col.lightened(0.08))
	add_box.call(head_host, Vector3(muzzle_x + 0.048 * ss, top - 0.022 * ss, 0),
		Vector3(0.024, 0.018, 0.066) * ss, foot_col.darkened(0.38))
	var stalks := Node3D.new()
	stalks.name = "EyeStalks"
	head_host.add_child(stalks)
	stalks.position = Vector3(muzzle_x + 0.028 * ss, top + 0.020 * ss, 0)
	var reach: float = 0.155 if shape == "apple" else 0.098
	for side: float in [-1.0, 1.0]:
		# Two overlapping steps angle each tentacle up, forward and out.
		add_box.call(stalks, Vector3(0, reach * 0.25, side * 0.046) * ss,
			Vector3(0.032, reach * 0.60, 0.026) * ss, foot_col)
		add_box.call(stalks, Vector3(0.020, reach * 0.73, side * 0.060) * ss,
			Vector3(0.022, reach * 0.56, 0.018) * ss, foot_col.lightened(0.14))
		add_box.call(stalks, Vector3(0.030, reach, side * 0.063) * ss,
			Vector3.ONE * 0.032 * ss, Color8(12, 14, 18))
		add_box.call(stalks, Vector3(0.044, reach + 0.008, side * 0.073) * ss,
			Vector3.ONE * 0.012 * ss, Color8(248, 250, 252))
	add_box.call(head_host, Vector3(0, sole + 0.007 * ss, 0),
		Vector3(foot_size.x * 1.06, 0.014 * ss, foot_size.z * 1.06), foot_col.lightened(0.22))
	# Live apple snails extend their own moving siphon at the waterline.
	if shape == "assassin" or (shape == "apple" and foot_parent == null):
		add_box.call(head_host, Vector3(muzzle_x + 0.060 * ss, top + 0.016 * ss, -0.06 * ss),
			Vector3(0.11, 0.022, 0.022) * ss, foot_col.lightened(0.24))
	# Glossy nacreous highlight bead on rounded/banded shells.
	if shape in ["turbo", "apple", "horned", "assassin"]:
		add_box.call(parent,
			Vector3(0.04 * ss, 0.17 * ss, 0.05 * ss),
			Vector3(0.045 * ss, 0.032 * ss, 0.045 * ss), shell_color.lightened(0.45))
	if operculum:
		var op_pivot := Node3D.new()
		op_pivot.name = "Operculum"
		parent.add_child(op_pivot)
		# At the front, where the head withdraws: the trapdoor shows only while
		# the snail is clamped, closing the opening the head went into.
		add_box.call(op_pivot, Vector3(0.07 * ss, foot_y + 0.05 * ss, 0),
			Vector3(0.12, 0.03, 0.1) * ss, shell_color.darkened(0.5))
	if shape == "nassarius":
		for fleck in 4:
			var ang: float = float(fleck) * TAU * 0.25
			add_box.call(parent, Vector3(cos(ang) * 0.06 * ss, 0.06 * ss, sin(ang) * 0.04 * ss),
				Vector3(0.015, 0.015, 0.015) * ss, Color8(212, 170, 48))
	if generation >= 2:
		add_box.call(parent, Vector3(0.04 * ss, 0.1 * ss, 0.02 * ss),
			Vector3(0.06, 0.04, 0.05) * ss, Color8(70, 120, 48))
