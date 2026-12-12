class_name ControllerMenu
extends RefCounted

# Pad "Options" menu destination contract.
#
# Valve build review (BuildID #24083947, failure 3) rejected the store's
# **Full Controller Support** category because a pad could not reach every
# function without keyboard/mouse. The menu order lives here — rather than
# inline in main._open_gamepad_menu() — so that
# `smoke_controller_coverage.gd` can assert the contract headlessly and CI
# catches a regression before the next resubmission does.
#
# main.gd owns the Callables; this owns the labels, rail-aligned groups, and
# their order (VISUAL_TRUTH #459).

# Destinations Valve's checklist walks. Removing any of these from the pad
# menu re-breaks Full Controller Support, so the smoke treats it as fatal.
#
#   - Open tank → play → Options → Quit          ("Settings", "Quit game")
#   - Tank list → New tank → enter tank on pad   ("Tank list")
#   - Settings / Adopt / Help open+close with ○  ("Settings", "Adopt fish", "Help")
const REQUIRED_DESTINATIONS: Array[String] = [
	"Settings",
	"Adopt fish",
	"Help",
	"Tank list",
	"Quit game",
]

# Label used for the aquascape toggle, which flips with mode.
const AQUASCAPE_ENTER := "Aquascape"
const AQUASCAPE_EXIT := "Exit Aquascape"

const GROUP_CREATE := "Create"
const GROUP_WORLD := "World"
const GROUP_APPEARANCE := "Appearance"
const GROUP_SYSTEM := "System"
const GROUP_ALERTS := "Alerts"

const GROUP_ORDER: Array[String] = [
	GROUP_CREATE,
	GROUP_WORLD,
	GROUP_APPEARANCE,
	GROUP_SYSTEM,
	GROUP_ALERTS,
]

const _CREATE: Array[String] = [
	"Adopt fish",
	"Library",
	"Creature Creator",
]

const _WORLD: Array[String] = [
	"Choose tank",
	"Residents",
	"Mind",
	"Chronicle",
	"Milestones",
	"Camera views",
	"Photo mode",
	"Showreel",
]

const _APPEARANCE: Array[String] = [
	"Light",
	"Sound",
	"Rendering",
]

const _SYSTEM: Array[String] = [
	"Settings",
	"Copy tank code",
	"Help",
	"Pause / Resume",
	"Tank list",
	"Quit game",
]

const _ALERTS: Array[String] = [
	"Notifications",
]

const _CLOSE_MENU := "Close menu"


# Rail-aligned sections for the pad menu. Each entry: {header, labels}.
static func destination_groups(aquascape_active: bool) -> Array[Dictionary]:
	var world: Array[String] = _WORLD.duplicate()
	if not aquascape_active:
		world.append(AQUASCAPE_ENTER)
	var by_header: Dictionary = {
		GROUP_CREATE: _CREATE.duplicate(),
		GROUP_WORLD: world,
		GROUP_APPEARANCE: _APPEARANCE.duplicate(),
		GROUP_SYSTEM: _SYSTEM.duplicate(),
		GROUP_ALERTS: _ALERTS.duplicate(),
	}
	var out: Array[Dictionary] = []
	for header in GROUP_ORDER:
		out.append({"header": header, "labels": by_header[header]})
	return out


# Flat pad-menu labels. When aquascape is active its toggle is hoisted to
# the top — it is the easiest couch escape after ○ / △.
static func destination_labels(aquascape_active: bool) -> PackedStringArray:
	var out := PackedStringArray()
	var aqua: String = AQUASCAPE_EXIT if aquascape_active else AQUASCAPE_ENTER
	if aquascape_active:
		out.append(aqua)
	for group in destination_groups(aquascape_active):
		for label in group["labels"]:
			out.append(String(label))
	out.append(_CLOSE_MENU)
	return out


# Labels present in neither ordering — i.e. a destination that would be
# unreachable on a pad. Empty means the contract holds.
static func missing_required(labels: PackedStringArray) -> PackedStringArray:
	var missing := PackedStringArray()
	for want in REQUIRED_DESTINATIONS:
		if not labels.has(want):
			missing.append(want)
	return missing