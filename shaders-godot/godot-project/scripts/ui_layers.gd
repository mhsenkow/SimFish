# Canonical UI z-index bands (VISUAL_TRUTH_500 #457).
#
# Every overlay, panel, toast, modal, and teaching surface should read from
# these constants instead of scattering literals across main.gd. The 0–500
# scale leaves room between bands so a new layer can slip in without
# renumbering neighbors (coachmark vs tutorial was the original collision).
#
# PanelTheme still carries legacy HUD-region names (Z_COLUMN, Z_COACHMARK,
# etc.) used by shipped layout code; new work should prefer UiLayers and
# migrate call sites over time.

class_name UiLayers
extends RefCounted

const WORLD_OVERLAY: int = 10
const HUD_BASE: int = 40
const SIDE_PANEL: int = 80
const POPOVER: int = 140
const TOAST: int = 200
const MODAL_SCRIM: int = 300
const MODAL: int = 320
const TOOLTIP: int = 420
const COACHMARK: int = 480
const TUTORIAL: int = 500