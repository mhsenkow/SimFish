# Stateless helpers for JSON-friendly conversion of Godot types.
#
# Vector3 and Color don't serialize to JSON natively — they'd become opaque
# strings via JSON.stringify. We convert them to plain Arrays of floats so
# the saved state.json round-trips cleanly. Everywhere a script saves a
# vector or color, route through these.

class_name SaveHelpers


# ---- Scalar coercion (avoid float()/String()/bool() constructors — shadowed in GDScript 4.6) ----

static func _num(v: Variant, fallback: float = 0.0) -> float:
	if v is float:
		return v if is_finite(v) else fallback
	if v is int:
		var n: float = v
		return n
	return fallback


static func _flag(v: Variant, fallback: bool = false) -> bool:
	if v is bool:
		return v
	if v == null:
		return fallback
	if v is int or v is float:
		return _num(v) != 0.0
	return fallback if v == false else true


static func sanitize_vec3(v: Vector3, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	return v if v.is_finite() else fallback


# ---- Color ----

static func color_to_array(c: Color) -> Array:
	return [c.r, c.g, c.b, c.a]


static func array_to_color(a, fallback: Color = Color.WHITE) -> Color:
	if a is Array and a.size() >= 3:
		var alpha: float = _num(a[3], 1.0) if a.size() >= 4 else 1.0
		return Color(_num(a[0]), _num(a[1]), _num(a[2]), alpha)
	return fallback


static func colors_to_array(cs: Array) -> Array:
	var out: Array = []
	for c in cs:
		if c is Color:
			out.append(color_to_array(c))
	return out


static func array_to_colors(a) -> Array:
	var out: Array = []
	if not (a is Array):
		return out
	for x in a:
		if x is Array and x.size() >= 3:
			out.append(array_to_color(x))
	return out


# ---- Vector3 ----

static func vec3_to_array(v: Vector3) -> Array:
	v = sanitize_vec3(v)
	return [v.x, v.y, v.z]


static func array_to_vec3(a, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	if a is Array and a.size() >= 3:
		var v := Vector3(_num(a[0]), _num(a[1]), _num(a[2]))
		if v.is_finite():
			return v
	return fallback


# ---- Vector2 ----

static func vec2_to_array(v: Vector2) -> Array:
	return [v.x, v.y]


static func array_to_vec2(a, fallback: Vector2 = Vector2.ZERO) -> Vector2:
	if a is Array and a.size() >= 2:
		return Vector2(_num(a[0]), _num(a[1]))
	return fallback


# ---- JSON round-trip ----

static func sanitize_for_json(v: Variant) -> Variant:
	if v is Script:
		return v.resource_path
	if v is Vector3:
		return vec3_to_array(v)
	if v is Color:
		return color_to_array(v)
	if v is float:
		return null if not is_finite(v) else v
	if v is Array:
		var out_a: Array = []
		for x in v:
			out_a.append(sanitize_for_json(x))
		return out_a
	if v is Dictionary:
		var out_d: Dictionary = {}
		for k in v.keys():
			out_d[k] = sanitize_for_json(v[k])
		return out_d
	return v


static func sanitize_json_text(text: String) -> String:
	# Godot JSON.stringify encodes ±INF as ±1e99999; strtod rejects that exponent.
	return text.replace("-1e99999", "null").replace("1e99999", "null")
