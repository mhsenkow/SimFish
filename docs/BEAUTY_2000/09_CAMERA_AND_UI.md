# BEAUTY 2000 · Volume 09 — camera, photo mode, and UI (1601–1800)

Rules, format and guards: [README.md](README.md). Grep first; tick as already shipped if present.

## 17 · Camera, composition, photo mode (1601–1700)

**Verify:** `dev/visual_capture.tscn` (angles), `dev/swimming_capture.tscn` for follow, and a manual run for feel items. Feel items must also pass under reduced motion.

### 17.1 The default frame

- [x] **1601 [P1 S] Hero framing per vessel.** `_default_camera_for_tank` with `CameraController.hero_fit_radius`: each `VESSEL_PRESETS` entry fills 70–80% of the frame height with the waterline at the upper third.
- [x] **1602 [P1 S] Slight three-quarter.** The default yaw is 8–12° off front so one side pane shows and the tank has depth.
- [x] **1603 [P2 S] Eye level.** Default pitch puts the camera just above mid-water so both the surface underside and the bed are visible.
- [x] **1604 [P2 S] Stand in frame.** `stand_allowed_in_frame`: show a sliver of stand in wide windows, none in narrow ones.
- [x] **1605 [P2 S] Panel-aware centring.** `available_center_target` re-centres the tank when a side panel opens, with an eased move.
- [x] **1606 [P2 S] Portrait windows.** `_apply_portrait_camera_defaults_if_unsaved`: tall tanks fill portrait frames; long tanks frame a section and pan slowly.
- [x] **1607 [P2 S] Ultrawide.** At 21:9, widen the room view and keep the tank centred.
- [x] **1608 [P3 S] Scenario hero orbit.** `scenario_hero_orbit` gives each scenario a best angle used for its thumbnail.
- [x] **1609 [P3 S] Remember per tank.** `save_camera_state` / `_restore_camera_state` restore exactly, including FOV.
- [ ] **1610 [P3 S] Frame sheet.** Default frame for every vessel in one contact sheet.

### 17.2 How the camera moves

- [x] **1611 [P1 S] Orbit inertia.** `damp_orbit_velocity`: a released drag coasts and settles in about 0.6 s with no overshoot.
- [ ] **1612 [P1 S] Zoom easing.** `_queue_zoom` / `_drain_zoom`: zoom eases toward the target under the cursor (`_zoom_anchor_world`).
- [x] **1613 [P2 S] Soft limits.** `soften_log_zoom_at_limit` and `clamp_target`: limits feel elastic, not hard.
- [x] **1614 [P2 S] Keyboard orbit.** `keyboard_orbit_pixels` accelerates smoothly and stops with a short ease.
- [x] **1615 [P2 S] Gamepad camera.** `_process_gamepad_camera` uses a response curve with a small dead zone.
- [x] **1616 [P2 S] Reset glide.** `_reset_camera_to_default` glides back over 0.8 s.
- [x] **1617 [P2 S] Auto-orbit.** `auto_orbit_yaw` drifts slowly with a gentle ease in and out at the ends of its arc, not a constant spin.
- [x] **1618 [P3 S] Vessel speed scale.** `vessel_speed_scale` makes small tanks feel as easy to orbit as large ones.
- [x] **1619 [P3 S] Breathing camera.** Optional idle drift of ±0.3° over 12 s (off under reduced motion).
- [x] **1620 [P3 S] Reduced motion.** All camera eases shorten to cuts or 0.15 s fades.

### 17.3 Views and presets

- [x] **1621 [P1 S] Preset transitions.** `apply_camera_preset` (front, side, top, three_quarter) glides along an arc instead of cutting.
- [ ] **1622 [P2 S] `low` preset.** Looking up from near the bed (0648).
- [x] **1623 [P2 S] `corner` preset.** Looking along the diagonal through a front corner.
- [x] **1624 [P2 S] `macro` preset.** At `MACRO_MIN_RADIUS` on the most interesting nearby subject.
- [x] **1625 [P2 S] `room` preset.** Pulled back to show the tank in its room.
- [x] **1626 [P2 S] View slots.** `save_camera_view_slot` a/b/c show thumbnails in `camera_views_panel`.
- [x] **1627 [P3 S] Orthographic toggle.** `apply_camera_projection` switches with a brief FOV ease so it does not pop.
- [x] **1628 [P3 S] FOV presets.** `set_camera_fov`: 24 mm, 35 mm, 50 mm, 85 mm equivalents with labels.
- [ ] **1629 [P3 S] Top-down polish.** In `top`, the rim is evenly lit and the surface reads clearly (ties to 0631).
- [x] **1630 [P3 S] Preset keys.** Number keys 1–6 select presets; shown in the views panel.

### 17.4 Following a fish

- [x] **1631 [P1 S] Lead room.** `follow_creature` frames the fish with space in front of its heading (`follow_subject_frac`).
- [ ] **1632 [P1 S] Dead zone.** `follow_deadzone_step` keeps the camera still for small movements.
- [ ] **1633 [P2 S] Radius by size.** `radius_for_subject` / `follow_radius_floor`: small fish get closer framing without clipping the glass.
- [x] **1634 [P2 S] Occlusion.** `_tick_follow_occlusion` slides around plants instead of cutting.
- [ ] **1635 [P2 S] Depth of field.** `_update_follow_dof` softens the background slightly when following.
- [x] **1636 [P2 S] Reticle.** `_update_follow_reticle` is a thin, quiet bracket that fades after 2 s.
- [x] **1637 [P2 S] Hand-off.** `cycle_follow` glides from one fish to the next.
- [x] **1638 [P3 S] Follow a school.** Following a schooling fish frames the school centroid.
- [x] **1639 [P3 S] Follow thoughts strip.** `_layout_follow_thought_strip` sits clear of the subject.
- [x] **1640 [P3 S] Lost subject.** If the fish hides, the camera waits at the entrance.

### 17.5 Cinema and idle

- [x] **1641 [P1 M] Idle tour.** After a set idle time, `toggle_cinema_mode` starts a tour: slow push-in, hold, cut to a follow shot, hold, wide shot. Shots are chosen from `scenario_hero_orbit`, favourites and recent events.
- [x] **1642 [P2 S] Letterbox.** `_set_photo_letterbox` bars ease in for cinema mode.
- [x] **1643 [P2 S] Shot length.** 8–14 s per shot with 1 s cross-fades.
- [x] **1644 [P2 S] Event cuts.** A birth, feeding or courtship pulls the tour to that subject.
- [x] **1645 [P2 S] Rack focus.** Within a shot, focus shifts once from foreground plant to fish.
- [x] **1646 [P2 S] HUD hides.** HUD fades out in cinema mode and returns on input.
- [x] **1647 [P3 S] Night tour.** Slower, closer, favouring glowing subjects.
- [ ] **1648 [P3 S] Look per shot.** Optional: the tour may switch look between shots (0098).
- [ ] **1649 [P3 S] Music sync.** Cuts land on bar lines from the music clock.
- [x] **1650 [P3 S] Screensaver setting.** Idle time and tour on/off in settings.

### 17.6 Lens

- [x] **1651 [P2 S] Macro depth of field.** In `photo_macro_mode`, shallow focus with the subject sharp.
- [x] **1652 [P2 S] Focus pick.** Click a subject in photo mode to set focus distance.
- [x] **1653 [P2 S] Aperture slider.** Blur amount as an f-stop label.
- [x] **1654 [P2 S] Tilt-shift.** A horizontal sharp band with blurred top and bottom for a miniature feel, in the look finish pass.
- [x] **1655 [P2 S] Vignette by lens.** Wider FOV has a stronger natural vignette.
- [x] **1656 [P3 S] Chromatic edge.** A 1-px fringe at frame corners in photo mode, tier 0.
- [x] **1657 [P3 S] Horizon roll.** `photo_horizon_roll_deg` with a level indicator.
- [x] **1658 [P3 S] Handheld.** `photo_handheld` uses `handheld_offset` at a subtle default.
- [x] **1659 [P3 S] Sensor noise.** `photo_sensor_noise` scales with darkness.
- [x] **1660 [P3 S] Pixel-look DOF.** In the pixel look, blur is replaced by reduced saturation and dither on the background so pixels stay crisp.

### 17.7 Photo mode controls

- [x] **1661 [P1 S] One-key photo mode.** Entering photo mode pauses the sim (optional), hides the HUD and shows a slim control strip.
- [x] **1662 [P1 S] Grade presets.** `PHOTO_MODE_GRADE` gains named grades (Natural, Vivid, Soft, Mono, Warm print).
- [x] **1663 [P2 S] Exposure.** A ±1 stop exposure control.
- [x] **1664 [P2 S] Time scrub.** Scrub `day_phase` for the shot, restoring after.
- [x] **1665 [P2 S] Frame step.** Step the sim one frame at a time to catch a pose.
- [x] **1666 [P2 S] Hide options.** Toggles for equipment, room, HUD, particles.
- [x] **1667 [P2 S] Aspect guides.** 16:9, 3:2, 1:1, 9:16 crop guides.
- [x] **1668 [P3 S] Fish pose nudge.** Nearest fish turn broadside for a moment on a key press.
- [x] **1669 [P3 S] Light nudge.** Rotate light yaw from photo mode.
- [x] **1670 [P3 S] Signature shot.** `_take_signature_shot` gets an on-screen button.

### 17.8 What a photo becomes

- [x] **1671 [P1 S] High-resolution output.** `_request_photo_readback` can render at 2× or 4× internal resolution for the shot (with `begin_screenshot_boost`), then restore.
- [x] **1672 [P2 S] Postcard frames.** `TankShare.add_caption_strip` offers three frames: plain strip, white border print, deckled paper.
- [x] **1673 [P2 S] Caption contents.** `TankShare.caption`: tank name, day count, a species or two, and the look.
- [x] **1674 [P2 S] Wallpaper sizes.** Export at desktop and phone sizes with safe areas.
- [x] **1675 [P2 S] PNG sequence.** `_toggle_timelapse` and a "record 5 s" action write numbered PNGs; `tools/motion_clip_compose.py gif` turns them into a GIF. No in-engine encoder.
- [x] **1676 [P2 S] Album.** A simple in-game album panel listing photos from `user://` with thumbnails.
- [x] **1677 [P3 S] Before/after pairs.** The album can pair a day-1 and current photo of the same view slot.
- [x] **1678 [P3 S] Polaroid.** A square frame with a hand-written-style caption in serif italic.
- [x] **1679 [P3 S] Contact sheet export.** Twelve recent photos on one sheet.
- [x] **1680 [P3 S] Filename.** `TankShare.postcard_filename` includes look id and date.

### 17.9 Openings and transitions

- [x] **1681 [P1 S] Opening shot.** `_maybe_play_opening_camera`: start close on one plant, pull back to the hero frame over 4 s while `_fade_in_from_black` runs. *Fixed 2026-11-30: the first-launch pull-back runs 6 s but the 4 s fade ended it early, leaving the camera too close and aimed at the plant; the fade now lasts as long as the pull-back.*
- [x] **1682 [P2 S] Lights-on opening.** If the tank loads at dawn, the fixture ramps on during the pull-back.
- [x] **1683 [P2 S] Menu to tank.** `tank_menu.gd` `_transition_to_main`: the chosen card grows to fill the screen, then cross-fades to the live tank.
- [x] **1684 [P2 S] Tank to menu.** The reverse: the tank shrinks to its card.
- [x] **1685 [P2 S] Tank switch.** Switching tanks from inside cross-fades through a water wipe.
- [x] **1686 [P3 S] First-ever opening.** The very first launch holds the opening shot a little longer and shows the game's name.
- [x] **1687 [P3 S] Return greeting.** After a long absence, the opening shot frames what changed most.
- [x] **1688 [P3 S] Skip.** Any input skips the opening.
- [x] **1689 [P3 S] Reduced motion.** Openings become a simple fade.
- [x] **1690 [P3 S] Loading.** While the world builds over its ~200 frames, show the tank's last thumbnail under the fade instead of black.

### 17.10 Checks

- [ ] **1691 [P2 S] Camera smoke.** Every preset and view slot applies without NaN (`dev/nan_transform_probe.gd`).
- [ ] **1692 [P2 S] Clip-through.** The camera never enters the glass or substrate at any preset on any vessel.
- [ ] **1693 [P2 S] Photo round-trip.** A photo saves, appears in the album, and its sidecar text matches.
- [ ] **1694 [P2 S] Photo under each look.** One photo per look.
- [ ] **1695 [P2 S] Performance.** High-resolution capture restores the previous resolution and tier.
- [ ] **1696 [P3 S] Controller.** All photo controls reachable by gamepad.
- [ ] **1697 [P3 S] Touch.** Pinch, drag and two-finger pan feel the same as mouse.
- [x] **1698 [P3 S] Localization.** New labels in `strings.csv`.
- [x] **1699 [P3 S] Docs.** Photo mode keys in the help panel.
- [ ] **1700 [P3 S] Review.** Ten photos in a gallery under `marketing/`.

## 18 · UI chrome, menus, typography (1701–1800)

**Verify:** `dev/ui_capture.tscn` and `dev/menu_layout_capture.gd` through `scripts/dev_run.sh`; `smoke_render_panel_tabs.gd` and the panel smokes.

### 18.1 Theme tokens

- [ ] **1701 [P1 S] One source of colour.** Audit panels for hardcoded `Color(...)` and replace with `PanelTheme` tokens (`BG`, `BORDER`, `TITLE_FG`, `SECTION_FG`, `LABEL_FG`, `VALUE_FG`, `DIM_FG`, `RULE_FG`, `PRIMARY_BG`).
- [x] **1702 [P1 S] Spacing scale.** Add `PanelTheme.SPACE_1..6` (4, 8, 12, 16, 24, 32) and use it for margins and separations in every panel.
- [ ] **1703 [P2 S] Radius scale.** `CORNER_CHIP` 4, `CORNER_PANEL` 10, `CORNER_MODAL` 12 used everywhere; no stray radii.
- [x] **1704 [P2 S] Elevation.** Three shadow levels (HUD, panel, modal) as `PanelTheme` style helpers.
- [ ] **1705 [P2 S] Biotope cohesion.** `sync_biotope_cohesion` / `glass_panel_tint`: panels pick up a faint tint from the tank's palette.
- [x] **1706 [P2 S] Look cohesion.** Under painterly looks, panels use a paper-toned `BG` and ink-toned text through a `PanelTheme.apply_look(id)` hook.
- [x] **1707 [P2 S] Night theme.** After dusk, UI dims 15% and warms, following `palette_night_blend`.
- [x] **1708 [P3 S] High contrast.** A high-contrast token set selected by the accessibility setting.
- [x] **1709 [P3 S] Token smoke.** A smoke asserts contrast ratio ≥ 4.5 between text and background tokens.
- [x] **1710 [P3 S] Token doc.** A table of tokens in `docs/ARCHITECTURE.md`.

### 18.2 Type

- [ ] **1711 [P1 S] Type scale.** `SIZE_CAPTION`, `SIZE_SMALL`, `SIZE_BODY`, `SIZE_ITEM`, `SIZE_SECTION`, `SIZE_TITLE`, `SIZE_DISPLAY` used consistently; no raw font sizes in panels.
- [ ] **1712 [P1 S] Roles.** Serif for names and titles, sans for controls, mono for numbers (`as_serif`, `as_sans`, `as_mono`).
- [ ] **1713 [P2 S] Tabular numbers.** Readouts that change (ppm, °C, counts) use mono so they do not jitter.
- [x] **1714 [P2 S] Line length.** Descriptions wrap at 45–70 characters.
- [x] **1715 [P2 S] Letter spacing.** Section headers in small caps with slight tracking.
- [ ] **1716 [P2 S] Italic for voices.** Fish thoughts and guardian lines in `FONT_SERIF_ITALIC`.
- [ ] **1717 [P2 S] Font scale.** `ui_font_scale` 0.85–1.5 keeps layouts intact (`fit_panel_content`).
- [x] **1718 [P3 S] Numerals and units.** A thin space between number and unit; consistent unit style.
- [x] **1719 [P3 S] Truncation.** Long names ellipsize with a tooltip.
- [ ] **1720 [P3 S] Pseudolocale.** Check every panel under `qps` for overflow.

### 18.3 Panels

- [ ] **1721 [P1 S] Panel motion.** `transition_panel`: open with a 6-px slide and fade (`PANEL_FADE_IN_S`), close faster (`PANEL_FADE_OUT_S`).
- [x] **1722 [P1 S] Frosted glass.** `glass_panel.gdshader` blur and tint tuned so the tank is visible but text stays readable; fall back to solid `BG` on tier 2.
- [ ] **1723 [P2 S] Header.** `make_panel_header`: title, optional subtitle, close button, one rule.
- [ ] **1724 [P2 S] Sections.** `make_section` with consistent spacing above and below; collapsible for advanced groups.
- [x] **1725 [P2 S] Sliders.** `add_slider_row`: label left, value right in mono, filled track in `PRIMARY_BG`, larger grab on touch. *Redone 2026-11-30: the first pass drew a 16 px fill with an invisible track and a thumb the colour of the fill, so every slider read as a progress bar. `style_slider` now draws a 4 px visible track and a light thumb ringed in `PRIMARY_BG`.*
- [x] **1726 [P2 S] Dropdowns.** `add_dropdown_row` popups match panel chrome.
- [ ] **1727 [P2 S] Footer.** `make_panel_footer` with primary action right-aligned.
- [x] **1728 [P3 S] Scroll edges.** `list_edge_fade.gdshader` fades list tops and bottoms.
- [ ] **1729 [P3 S] Living preview.** `make_living_preview` used in the Look, Light and Water sections so changes preview in the panel. *Tried and reverted 2026-11-30: the tile is a generic tinted water shader, not the tank, while the real tank changes live beside the panel; it only pushed the controls down.*
- [x] **1730 [P3 S] Modal scrim.** `MODAL_SCRIM` blurs and darkens the tank behind modals.

### 18.4 HUD

- [x] **1731 [P1 S] Quiet HUD.** After 5 s without input, HUD chips fade to 35% opacity and return on movement.
- [x] **1732 [P1 S] Chips.** `_build_hud_chips`: each chip is an icon and a short value; colour only when attention is needed.
- [x] **1733 [P2 S] Tooltips.** `_chip_tooltip` shows one sentence and a hint of what to do.
- [x] **1734 [P2 S] Feed dock.** `_setup_feed_dock` / `_pulse_feed_dock`: a small pulse when fish are hungry, no nagging.
- [x] **1735 [P2 S] Day timeline.** `day_timeline.gd`: a thin arc showing sun and moon with marks for events.
- [x] **1736 [P2 S] Speed HUD.** `_setup_speed_hud`: pause, 1×, 2×, 4× as small segmented control.
- [x] **1737 [P2 S] Rail.** `style_rail_button` icons share one stroke weight and size. *2026-11-30: one face (the colour emoji marks in `UiIcons.MARKS`) and one size; the 18 px monochrome symbol glyphs from the first pass were too small to read and were reverted.*
- [x] **1738 [P3 S] Minimal mode.** A setting hides all HUD except on hover at screen edges.
- [x] **1739 [P3 S] Mobile HUD.** `mobile_hud.gd` reachable with one thumb; `min_touch_px` respected.
- [x] **1740 [P3 S] HUD in photo mode.** `_set_hud_visible_for_photo` fades, not pops.

### 18.5 The shelf

- [x] **1741 [P1 S] Shelf as a room.** `tank_menu.tscn`: tanks sit on a softly lit shelf with shadows under each card (`make_page_background`).
- [x] **1742 [P1 S] Living cards.** `apply_shelf_card_chrome`: each card shows the tank's last thumbnail with a slow water shimmer (`tank_preview.gdshader`).
- [x] **1743 [P2 S] Hover.** A card lifts 2 px, brightens, and its water shimmer speeds slightly.
- [x] **1744 [P2 S] Card info.** Name in serif, age in days, three species icons, a health dot. *2026-11-30: species are named rather than two-letter codes, the dot is round and only appears once a save has measured the water, and the day stays on the existing status line instead of a second "0 d".*
- [x] **1745 [P2 S] New tank card.** An empty glass outline with a plus sign and a gentle pulse.
- [x] **1746 [P2 S] Menu fade.** `_fade_in_menu` staggers cards by 40 ms each.
- [x] **1747 [P2 S] Time of day.** The shelf's light matches the real time of day.
- [ ] **1748 [P3 S] Featured tank.** The most recently played tank is larger. *Tried and reverted 2026-11-30: the larger card made the shelf grid uneven, and any resize reset it to the normal size anyway.*
- [ ] **1749 [P3 S] Template previews.** `assets/template_previews` regenerated with final looks.
- [ ] **1750 [P3 S] Layout capture.** `dev/menu_layout_capture.gd` at four window sizes.

### 18.6 Toasts and notices

- [x] **1751 [P1 S] Toast style.** `make_toast_style`: small, rounded, frosted, one line, icon left.
- [x] **1752 [P2 S] Toast motion.** Slide up 8 px and fade in; fade out in place.
- [x] **1753 [P2 S] Stack.** `toast_stack.gd`: at most three visible; older ones compress.
- [x] **1754 [P2 S] Kinds.** Info, good news, care needed: three accent colours from tokens.
- [x] **1755 [P2 S] Story toasts.** Births, deaths and firsts use serif italic and linger longer.
- [x] **1756 [P2 S] Guardian toast.** `_present_guardian_toast` has its own soft glow and portrait mark.
- [x] **1757 [P3 S] Click-through.** Clicking a toast focuses the camera on its subject.
- [x] **1758 [P3 S] Quiet hours.** Fewer toasts in cinema mode.
- [x] **1759 [P3 S] Notifications panel.** `notifications_panel` groups by day with small thumbnails. *2026-11-30: a thumbnail shows only when a note carries a picture. No note does yet, so every row had shown the same animated stand-in tile.*
- [x] **1760 [P3 S] Smoke.** `smoke_toast.gd` still passes.

### 18.7 Library and residents

- [x] **1761 [P1 S] Species cards.** `library_panel.gd`: a live portrait, name in serif, three trait chips, one sentence.
- [x] **1762 [P2 S] Portrait lighting.** Library previews use a soft key and rim so every species looks its best.
- [x] **1763 [P2 S] Residents list.** `residents_panel`: portrait, name, age, mood dot; favourites first.
- [x] **1764 [P2 S] Lineage view.** A small family tree with portraits.
- [x] **1765 [P2 S] Creature creator.** `creature_creator`: colour pickers constrained to palette-safe ranges with a live preview.
- [ ] **1766 [P2 S] Adopt panel.** `adopt_panel`: three candidates shown swimming, not as static icons. *Tried and reverted 2026-11-30: the "swimming" tile was the generic water shader with a 2 px dot, which hid the body, accent and tail colours the player chooses between. The swatches are back; a real swimming portrait would need the Life Library's preview viewport.*
- [x] **1767 [P3 S] Plant cards.** Same card style for plants with growth form icon.
- [x] **1768 [P3 S] Search and filter.** Filter chips by colour, size and temperament.
- [ ] **1769 [P3 S] Chronicle.** `chronicle_panel` as a journal: date, small picture, one line. *Tried and reverted 2026-11-30: the strip repeated the day the chapter title already shows (three times on one page) over a stand-in picture.*
- [x] **1770 [P3 S] Mind panel.** `mind_panel` uses the same card system.

### 18.8 Icons and cursor

- [ ] **1771 [P1 S] One icon set.** All rail, chip and panel icons drawn on the same grid with the same stroke; pixel-art icons for the pixel look and line icons otherwise. *Tried and reverted 2026-11-30: swapping the marks for system symbol glyphs (mono face in the pixel look) made them tiny and inconsistent across platforms. A real set needs drawn icon art; until then the colour emoji marks stay.*
- [x] **1772 [P2 S] Cursor.** A custom cursor: small ring by default, pinch for feeding, hand for drag, eye for inspect. *Redone 2026-11-30 with system shapes: the drawn 16 px ring replaced the arrow over panels and buttons too. Now the arrow at rest, a grab hand while dragging the view, a pointing hand over a creature.*
- [x] **1773 [P2 S] Hover on creatures.** Hovering a fish shows a faint outline and name tag after 0.4 s.
- [x] **1774 [P2 S] Hover on plants.** Same with the plant name.
- [x] **1775 [P2 S] Tool cursors.** Aquascape tools show a brush footprint on the substrate.
- [x] **1776 [P3 S] Icon states.** Active, hover, disabled states from tokens.
- [ ] **1777 [P3 S] App icon.** Refresh from the final look if needed.
- [ ] **1778 [P3 S] Species icons.** From 1197.
- [x] **1779 [P3 S] Status glyphs.** Hunger, breeding, sleep, illness as tiny glyphs over a fish on hover.
- [x] **1780 [P3 S] Cursor hide.** The cursor hides after 3 s idle in cinema mode.

### 18.9 First run and empty states

- [x] **1781 [P1 M] Title card.** A title moment before the shelf: the name over slow water, 2 s, skippable. There is no splash scene today. *2026-11-30: once per launch. Returning from a tank reloads the shelf scene and had replayed the card every time.*
- [x] **1782 [P2 S] Walkthrough style.** `walkthrough.gd` steps use the toast style with a soft pointer, one sentence each.
- [x] **1783 [P2 S] Coachmarks.** `Z_COACHMARK` hints fade in near the control they describe and are dismissible forever.
- [x] **1784 [P2 S] Empty tank.** An empty tank shows a gentle prompt in the substrate area, not a blank screen.
- [x] **1785 [P2 S] Empty library.** A friendly line and a button.
- [x] **1786 [P2 S] Loading hint.** During world build, one calm line of text over the thumbnail (1690).
- [x] **1787 [P3 S] First fish.** The first stocking has its own brief camera move and toast.
- [x] **1788 [P3 S] Help panel.** Keys and gestures on one page with icons.
- [x] **1789 [P3 S] What's new.** A small card after an update listing three changes.
- [x] **1790 [P3 S] Credits.** A scrolling credits page over the tank.

### 18.10 Checks

- [ ] **1791 [P1 S] UI capture set.** `dev/ui_capture.tscn` captures every panel at 1152×648 and 1920×1080.
- [ ] **1792 [P2 S] Over each look.** Panels legible over each look's brightest and darkest frame.
- [x] **1793 [P2 S] Couch focus.** `apply_couch_focus_tree`: every panel navigable by gamepad with visible focus.
- [x] **1794 [P2 S] Touch sizes.** `touch_size` ≥ `MIN_TOUCH_INCHES` on all buttons.
- [x] **1795 [P2 S] Reduced motion.** Panel and toast motion shorten to fades.
- [x] **1796 [P2 S] Screen reader labels.** Buttons have accessible names where the engine supports it.
- [x] **1797 [P3 S] Z-order.** `z_for_region` audit: no panel under a toast.
- [x] **1798 [P3 S] Narrow windows.** `MOBILE_NARROW_W` layouts checked.
- [x] **1799 [P3 S] Localization.** New strings extracted with `dev/i18n_extract.gd`.
- [ ] **1800 [P3 S] Review.** A UI contact sheet under `output/`.
