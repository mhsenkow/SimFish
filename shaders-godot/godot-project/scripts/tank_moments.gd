extends RefCounted

# The few times the tank marks a day. Pure checks so a headless smoke can
# decide them without building a world.

const MILESTONE_DAYS: Array[int] = [7, 30, 100, 365]


static func has_flag(flags: String, id: String) -> bool:
	return flags.split(",", false).has(id)


static func add_flag(flags: String, id: String) -> String:
	if id == "" or has_flag(flags, id):
		return flags
	if flags == "":
		return id
	return flags + "," + id


static func first_dawn(age_days: float, phase: float, flags: String) -> bool:
	return age_days >= 0.0 and age_days < 1.5 and phase < 0.16 and not has_flag(flags, "first_dawn")


static func due_milestone(day: int, flags: String) -> int:
	for d in MILESTONE_DAYS:
		if day >= d and not has_flag(flags, "day_%d" % d):
			return d
	return 0


static func album_line(day: int) -> String:
	return "Day %d. A quiet one for the album." % day


static func farewell_line(who: String) -> String:
	var name: String = who if who != "" else "A fish"
	return "%s is gone. The tank keeps the place." % name


static func visitor_due(night: float, roll: float) -> bool:
	return night > 0.55 and roll < 0.004


static func perfect_moment(dusk: float, school: int, flags: String) -> bool:
	return dusk > 0.45 and school >= 4 and not has_flag(flags, "photo_hint")


static func return_pair(before: String, now_line: String) -> String:
	if before == "" or now_line == "":
		return ""
	return "Before: %s\nNow: %s" % [before, now_line]


static func camera_for_moments(enabled: bool) -> bool:
	return enabled


static func knows_keeper(guardian: bool, favorite: bool, named: bool) -> bool:
	return guardian or favorite or named


static func at_feed_hour(now_hour: int, usual_hour: int) -> bool:
	return usual_hour >= 0 and now_hour == usual_hour
