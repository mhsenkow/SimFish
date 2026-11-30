extends RefCounted

# How hardscape ageing moves. New wood blooms, then grazers clear it.
# Tannin leaches for the first days and then fades.


static func biofilm_target(age_days: float) -> float:
	if age_days < 4.0:
		return 0.62
	return lerpf(0.62, 0.08, clampf((age_days - 4.0) / 10.0, 0.0, 1.0))


static func tannin_leach(age_days: float) -> float:
	return 1.0 - clampf(age_days / 10.0, 0.0, 1.0)


static func patina_age_01(age_days: float) -> float:
	return clampf(age_days / 90.0, 0.0, 1.0)
