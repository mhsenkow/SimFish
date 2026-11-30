# BEAUTY 2000 · Volume 10 — sound, touch, time, and guardrails (1801–2000)

Rules, format and guards: [README.md](README.md). Grep first; tick as already shipped if present.

## 19 · Sound, touch, moments (1801–1900)

**Verify:** `dev/audio_probe.tscn` (`-- healthy`, `-- fullbed`) for levels; feel items by hand, then under reduced motion.

### 19.1 Interface sounds

- [x] **1801 [P1 M] UI sound bank.** Add `scripts/ui_sfx.gd` (`UiSfx`): short procedural sounds built with the same synth helpers as `ambient_audio.gd` (`play_event_plink`, `play_bell_pluck`). Events: hover, press, toggle on, toggle off, open, close, error.
- [x] **1802 [P1 S] UI bus.** Add a `UI` bus to `default_bus_layout.tres` with its own volume slider in `sound_panel`.
- [x] **1803 [P2 S] Water-drop palette.** UI sounds are soft drops and wooden taps, pitched to the current music scale (`_get_current_scale`).
- [x] **1804 [P2 S] Wire buttons.** `PanelTheme.make_primary_button`, `make_secondary_button`, `make_chip_button` and `make_icon_button` connect to `UiSfx` once, centrally.
- [x] **1805 [P2 S] Sliders.** A faint tick per step, rate-limited.
- [x] **1806 [P2 S] Panels.** `transition_panel` plays open and close.
- [x] **1807 [P2 S] Toasts.** One soft chime per kind (1754).
- [x] **1808 [P3 S] Look change.** From 0100.
- [x] **1809 [P3 S] Photo shutter.** A soft shutter, with a paper slide for postcards.
- [x] **1810 [P3 S] Mute rule.** UI sounds obey master mute and a separate "interface sounds" toggle.

### 19.2 Water sounds

- [x] **1811 [P1 S] Bubble voice.** `play_bubble_sfx`: pitch by bubble size, panned by screen position (`set_event_world_pos`).
- [x] **1812 [P2 S] Flow bed.** `play_flow_sfx`: a filtered noise bed whose brightness follows surface agitation.
- [x] **1813 [P2 S] Surface plips.** Fish gulping at the surface make a tiny plip.
- [x] **1814 [P2 S] Splash.** A jump makes a two-part splash.
- [x] **1815 [P2 S] Tap on glass.** A dull glass knock with a short underwater ring.
- [x] **1816 [P2 S] Feeding.** A sprinkle sound as food lands.
- [x] **1817 [P3 S] Water change.** Pouring and trickle with rising pitch as the tank fills.
- [x] **1818 [P3 S] Rain.** Soft rain on the window when it rains.
- [x] **1819 [P3 S] Underwater filter.** In follow or macro, the mix is low-passed slightly, as if underwater.
- [x] **1820 [P3 S] Night hush.** Flow and bubble levels drop 3 dB at night.

### 19.3 Creature sounds

- [x] **1821 [P2 S] Eating.** `play_eat_sfx` varies by mouth size.
- [x] **1822 [P2 S] Startle.** `play_startle_sfx` is a quick soft whoosh, not an alarm.
- [x] **1823 [P2 S] School turn.** `play_school_stab` is a faint shimmer when a school flashes (1081).
- [x] **1824 [P2 S] Birth.** `play_birth_sfx`: a rising three-note figure.
- [x] **1825 [P2 S] Death.** `play_death_sfx`: a single low soft note; never harsh.
- [x] **1826 [P2 S] Courtship.** A quiet two-note call and answer.
- [x] **1827 [P3 S] Croaking gourami.** `sparkling_gourami` makes a tiny croak when displaying.
- [x] **1828 [P3 S] Loach clicks.** Loaches click when feeding.
- [x] **1829 [P3 S] Snail rasp.** Barely audible in macro.
- [x] **1830 [P3 S] Voices.** `play_fish_voice` stays under the music by a fixed margin.

### 19.4 Room tone

- [x] **1831 [P2 S] Room bed per environment.** Each `ENVIRONMENT_PRESETS` entry has a faint tone: desk hum, window air, cabinet hush.
- [x] **1832 [P2 S] Clock tick.** Very quiet, only when the clock is in frame.
- [x] **1833 [P2 S] Record crackle.** `_vinyl_cfg` crackle when the record player spins.
- [x] **1834 [P2 S] Street at night.** Rare distant sounds through the window.
- [x] **1835 [P3 S] Birds at dawn.** A few notes with the first light when there is a window.
- [x] **1836 [P3 S] Storm.** Low distant thunder in `storm` lighting.
- [x] **1837 [P3 S] Lamp click.** When the room lamp toggles.
- [x] **1838 [P3 S] Fixture hum.** Almost inaudible; stops when the light is off.
- [x] **1839 [P3 S] Room reverb.** `_apply_temperature_to_reverb` plus a room-size term.
- [x] **1840 [P3 S] Silence option.** A "No room tone" toggle.

### 19.5 Music follows the picture

- [x] **1841 [P2 S] Look sets a style bias.** Watercolor leans to soft pads and rhodes (`play_rhodes`); pixel to plinks and square leads; ink to sparse plucks; lantern to slow drones.
- [x] **1842 [P2 S] Golden hour.** The key warms and the tempo relaxes slightly at dusk.
- [x] **1843 [P2 S] Night.** Fewer notes, lower register.
- [x] **1844 [P2 S] Health.** A thriving tank has fuller harmony; a struggling tank thins out (`_compute_vitality`).
- [x] **1845 [P2 S] Cinema mode.** Music comes forward by 2 dB and effects recede.
- [x] **1846 [P3 S] Photo mode.** Music ducks and a soft pad holds.
- [x] **1847 [P3 S] Feeding motif.** A small recurring figure when feeding.
- [x] **1848 [P3 S] Species colour.** `_species_palette_cfg` already maps species to timbre; check each family is audible.
- [x] **1849 [P3 S] Visual beat.** `caustic_beat_pulse` and `_music_eye_flash` stay subtle and optional.
- [x] **1850 [P3 S] Silence is fine.** With music off, the tank's own sounds form a pleasant bed.

### 19.6 Touch

- [x] **1851 [P1 S] Tap response.** `_startle_fish_near_tap`: a ripple on the glass, a soft knock, nearby fish react, all within 80 ms.
- [x] **1852 [P1 S] Feeding gesture.** `_drop_food_at_cursor`: hold to sprinkle; food follows the cursor path.
- [x] **1853 [P2 S] Care feedback.** `_play_care_feedback`: each care action has a small visual and sound confirmation.
- [x] **1854 [P2 S] Haptics.** `_haptic` patterns: light tick for tap, soft double for feeding, none for hover.
- [x] **1855 [P2 S] Drag weight.** Dragged hardscape lags slightly and settles with a small dust puff.
- [x] **1856 [P2 S] Plant placing.** A planted stem sinks in with a tiny wobble.
- [x] **1857 [P2 S] Wipe.** Wiping glass follows the cursor with a squeak at low volume.
- [ ] **1858 [P3 S] Light dragging.** Moving the light shows the beam update live with no lag.
- [x] **1859 [P3 S] Undo feel.** Undo reverses with the same animation backwards.
- [x] **1860 [P3 S] Gamepad rumble.** Mirrors haptics.

### 19.7 Stirring the water

- [x] **1861 [P1 M] Finger in the water.** Dragging the cursor through open water calls `TankFlowField.deposit_wake` along the path (projected to the mid-depth plane), so plants bend, motes swirl and pigment follows.
- [x] **1862 [P2 S] Strength by speed.** Faster drags push harder, capped.
- [x] **1863 [P2 S] Fish reaction.** Fish move aside calmly; no panic unless the drag is fast and close.
- [x] **1864 [P2 S] Surface trail.** A drag near the surface leaves a line of ripples.
- [x] **1865 [P2 S] Pigment trail.** Under watercolor, the drag stamps a faint clear path (negative density).
- [x] **1866 [P2 S] Sound.** A soft swish scaled by speed.
- [x] **1867 [P3 S] Touch.** One-finger drag in open water stirs; on glass edges it orbits.
- [x] **1868 [P3 S] Setting.** "Stir with drag" toggle, default on with a modifier key on desktop.
- [x] **1869 [P3 S] Limits.** No stirring during aquascape tools.
- [x] **1870 [P3 S] Smoke.** `deposit_wake` from UI input stays within solver limits.

### 19.8 Moments

- [x] **1871 [P1 S] First light.** The first dawn in a new tank: slower sunrise, a held chord, one toast.
- [x] **1872 [P2 S] First birth.** Camera eases toward the fry, soft ring of motes (0884), birth motif.
- [x] **1873 [P2 S] First flower.** A short hold on the flower with a growth sparkle.
- [x] **1874 [P2 S] Balanced tank.** When the tank first reaches stable chemistry, the water clears visibly and a quiet chime plays.
- [x] **1875 [P2 S] Farewell.** A death is marked with a slow fade of the fish's colour and a chronicle entry; no pop-up.
- [x] **1876 [P2 S] Milestones.** Day 7, 30, 100, 365: a single unobtrusive toast and an album prompt.
- [x] **1877 [P3 S] Rare visitor.** Very rarely a firefly or moth drifts past the tank in the room at night.
- [x] **1878 [P3 S] Perfect moment.** When composition, light and a fish align (school in a ray at golden hour), offer a "take photo" hint once.
- [x] **1879 [P3 S] Return.** After time away, the away recap opens with a before/after pair.
- [x] **1880 [P3 S] Moments toggle.** A setting to turn camera moves for moments off.

### 19.9 Being recognised

- [x] **1881 [P2 S] Greeting.** When the window regains focus, fish that know the keeper drift toward the front glass for a few seconds.
- [x] **1882 [P2 S] Feeding anticipation.** Fish gather under the cursor when it nears the surface at feeding time.
- [x] **1883 [P2 S] Eye contact.** A followed fish's `_eye_look` turns toward the camera now and then.
- [x] **1884 [P2 S] Favourite glow.** From 1067.
- [x] **1885 [P3 S] Name tag style.** Name tags in serif italic with a thin underline in the fish's colour.
- [ ] **1886 [P3 S] Thought strip.** `_show_follow_thought_typewriter` text fades in softly with a small symbol.
- [x] **1887 [P3 S] Shy fish.** New fish hide and come out over days; visible in their colour (1052).
- [x] **1888 [P3 S] Good night.** At lights-out, fish settle and the last toast of the day is a quiet one.
- [x] **1889 [P3 S] Keeper marks.** Glass taps and feedings appear on the day timeline.
- [x] **1890 [P3 S] Bond doc.** Cross-link these to `PLAYER_BOND_IDEAS.md` items when ticking.

### 19.10 Checks

- [ ] **1891 [P2 S] Level probe.** `dev/audio_probe.tscn` per bus after the section; UI bus peaks under music.
- [ ] **1892 [P2 S] No clipping.** Master never exceeds −1 dBFS in `-- fullbed`.
- [x] **1893 [P2 S] Rate limits.** No event sound more than 8 times a second.
- [x] **1894 [P2 S] Thread safety.** New sounds follow the snapshot pattern (`_refresh_thread_cfg_snapshot`).
- [ ] **1895 [P2 S] Settings.** All new audio toggles in `sound_panel` and saved.
- [ ] **1896 [P3 S] Web export.** Sounds degrade gracefully where audio threads differ.
- [x] **1897 [P3 S] Reduced motion.** Moment camera moves become fades.
- [x] **1898 [P3 S] Photosensitivity.** No moment flashes.
- [ ] **1899 [P3 S] Localization.** New strings.
- [ ] **1900 [P3 S] Play session.** A 20-minute play session checklist noted in the commit.

## 20 · Time, seasons, weather, and guardrails (1901–2000)

**Verify:** `dev/temporal_soak.tscn` for time items; `dev/perf_workload_probe.tscn` and `scripts/run_smokes.sh` for guardrails.

### 20.1 The day

- [x] **1901 [P1 S] Four named lights.** `WorldAtmosphere.day_night_lighting`: dawn (rose, low), day (neutral, high), dusk (amber, low), night (blue) are distinct keyframes with smooth blends.
- [x] **1902 [P1 S] Long golden hour.** The dusk blend occupies at least 12% of `day_length_s`.
- [x] **1903 [P2 S] Blue hour.** A short cool period after dusk before full night.
- [x] **1904 [P2 S] Midday siesta.** Optional dimmer midday period for planted tanks.
- [x] **1905 [P2 S] Real-time option.** Day cycle follows the system clock.
- [x] **1906 [P2 S] Timeline marks.** `day_timeline.gd` shows the four periods as soft colour bands.
- [x] **1907 [P3 S] Sun angle.** Light yaw drifts east to west through the day.
- [x] **1908 [P3 S] Shadow length.** From 0757.
- [x] **1909 [P3 S] Behaviour colour.** Fish colours follow 1053.
- [ ] **1910 [P3 S] Day strip.** A 24-frame strip of one view across the day.

### 20.2 Seasons

- [x] **1911 [P2 S] Seasonal light.** `_compute_seasonal_hue`: winter light is cooler and lower; summer is warmer and higher.
- [x] **1912 [P2 S] Day length.** Light period lengthens in summer.
- [x] **1913 [P2 S] Window backdrop.** Trees in `forest_window` change through the year.
- [x] **1914 [P2 S] Water temperature look.** Slightly more haze in warm months.
- [x] **1915 [P2 S] Plant response.** From 1486–1488.
- [x] **1916 [P3 S] Season from date.** Follows the system date with a hemisphere setting.
- [x] **1917 [P3 S] Manual season.** A setting to pin a season.
- [x] **1918 [P3 S] Seasonal palette.** From 0528.
- [ ] **1919 [P3 S] Seasonal room prop.** From 0980.
- [ ] **1920 [P3 S] Season strip.** Four captures of one view.

### 20.3 Weather

- [x] **1921 [P2 S] Weather states.** Clear, cloudy, rain, storm, fog, snow as a small state machine in `world_room_builder.tick_window`.
- [x] **1922 [P2 S] Light follows weather.** Cloudy: softer, cooler, no rays. Clear: rays and hard caustics.
- [x] **1923 [P2 S] Transitions.** Weather changes over minutes.
- [x] **1924 [P2 S] Rain mood.** Rain lowers room light, adds window streaks and rain sound.
- [x] **1925 [P2 S] After rain.** A brief period of very clear light.
- [x] **1926 [P3 S] Passing clouds.** On clear days, occasional slow dimming and brightening.
- [x] **1927 [P3 S] Rainbow.** Rarely, after rain at a low sun angle, a faint spectrum on the wall.
- [x] **1928 [P3 S] Wind.** With an open window, the surface ruffles.
- [x] **1929 [P3 S] Weather picker.** Manual choice in settings (0970).
- [x] **1930 [P3 S] No weather.** Environments without a window ignore weather.

### 20.4 Calendar

- [x] **1931 [P3 S] Full moon nights.** Brighter moonlight and more night activity.
- [x] **1932 [P3 S] New moon nights.** Darker, with night plankton (0886).
- [x] **1933 [P3 S] Solstices.** Longest and shortest light days noted in the chronicle.
- [x] **1934 [P3 S] Spring bloom.** A week of extra flowering.
- [x] **1935 [P3 S] Autumn leaves.** Leaf litter drifts down in blackwater tanks.
- [x] **1936 [P3 S] Winter lights.** Optional warm string lights in the room.
- [x] **1937 [P3 S] Tank birthday.** From 0889.
- [x] **1938 [P3 S] Keeper's birthday.** If the player sets a date, one small surprise.
- [x] **1939 [P3 S] Holiday toggle.** All calendar decorations behind one setting.
- [x] **1940 [P3 S] No pressure.** Calendar events never expire content.

### 20.5 The tank grows old

- [x] **1941 [P2 S] Patina over months.** Hardscape ageing (1551–1560), bed age (1523) and glass marks (0926) advance together from one `tank_age_days` value.
- [x] **1942 [P2 S] Mature light.** Older tanks gain slightly warmer water and more motes.
- [x] **1943 [P2 S] Overgrowth.** Unpruned tanks become jungles that still look good.
- [x] **1944 [P2 S] Reset shine.** A big clean visibly refreshes glass and water.
- [x] **1945 [P3 S] Then and now.** The album pairs first-week and current photos.
- [x] **1946 [P3 S] Generations.** Lineage colour traits persist (1068).
- [x] **1947 [P3 S] Memorial stone.** A small pebble can be placed for a named fish.
- [x] **1948 [P3 S] Old-tank badge.** A quiet mark on the shelf card after 100 days.
- [x] **1949 [P3 S] Away growth.** After time away, growth and patina have advanced plausibly.
- [ ] **1950 [P3 S] Soak.** `dev/temporal_soak.tscn` over 60 simulated days stays stable.

### 20.6 Performance guardrails

- [ ] **1951 [P1 S] Frame budget per look.** `dev/look_cost_probe.gd` in CI-friendly form: prints one line per look; a script compares to stored numbers with a tolerance.
- [ ] **1952 [P1 S] Tier coverage.** Every item that added shader work lists its tier gates in the commit.
- [x] **1953 [P2 S] Adaptive ladder.** `_adaptive_quality_tick` order documented: finish pass, pigment field, lite look, pixel potato.
- [ ] **1954 [P2 S] Perf contract.** `smoke_perf_contract` stays under its ceiling.
- [ ] **1955 [P2 S] Memory.** `dev/memory_cost_probe.gd` after looks and palettes are loaded.
- [x] **1956 [P2 S] Shader warm-up.** `VoxelMat.warm_shader_variants` and a look warm-up avoid first-use hitches.
- [ ] **1957 [P2 S] Load time.** Tank load time unchanged within 5%.
- [x] **1958 [P3 S] Battery.** Battery saver keeps the frame rate cap and disables finish passes.
- [ ] **1959 [P3 S] Thermal.** Mobile stays on lite looks.
- [ ] **1960 [P3 S] Build size.** New assets total under 5 MB; base app under 500 MB.

### 20.7 Accessibility

- [x] **1961 [P1 S] Reduced motion audit.** List every new animated effect and confirm each checks `AccessibilityRuntime.reduced_motion_enabled()` or `motion_scale()`. Checked in plant place, the title card, toast motion, panel open, coachmarks, sound cues, adopt swim, and the credits roll.
- [x] **1962 [P1 S] Photosensitivity audit.** No effect changes mean frame luma by more than a set amount within 100 ms without player action. The shutter flash is the player's own action and peaks at 42% white. Moment rings honour `avoid_flashes`.
- [x] **1963 [P2 S] Colour-blind remaps under each look.** From 0046 and 0493.
- [ ] **1964 [P2 S] Contrast.** From 1709.
- [ ] **1965 [P2 S] Font scale.** From 1717.
- [x] **1966 [P2 S] Sound alternatives.** Every sound cue with meaning has a visual twin.
- [x] **1967 [P2 S] Hold alternatives.** Hold gestures have a toggle alternative.
- [x] **1968 [P3 S] Calm mode.** One switch: reduced motion, no moments camera, fewer toasts.
- [x] **1969 [P3 S] Readable looks.** A note in each look's description if it lowers legibility.
- [x] **1970 [P3 S] Accessibility page.** Settings grouped on one page.

### 20.8 Capture and regression

- [ ] **1971 [P1 S] Golden set.** A fixed set of 12 captures (scenario × time × look) stored as metrics lines; `scripts/visual_baseline_matrix.sh` compares new runs against them.
- [x] **1972 [P2 S] Metric additions.** `frame_metrics.gd` gains edge density and mean saturation per region so looks can be compared numerically.
- [ ] **1973 [P2 S] Diff heatmaps.** `tools/look_diff.py` output attached to any commit that changes a baseline.
- [ ] **1974 [P2 S] Clip set.** Three short clips (feeding, school turn, dusk) per look.
- [ ] **1975 [P2 S] Portrait set.** Fish, invert and plant sheets regenerated in one command.
- [x] **1976 [P2 S] Smokes for looks in CI.** `scripts/run_smokes.sh --include look` in the CI shard list.
- [x] **1977 [P3 S] Shader check in CI.** `dev/shader_check.gd` runs beside `compile_check.gd`.
- [ ] **1978 [P3 S] Warning gate.** `check_warnings.sh` stays green.
- [ ] **1979 [P3 S] Baseline hygiene.** `scripts/smoke_baseline.txt` remains empty.
- [ ] **1980 [P3 S] Output hygiene.** New capture paths are git-ignored.

### 20.9 Docs and store

- [ ] **1981 [P2 S] Tick as you go.** Each shipped item ticked here in the same commit.
- [x] **1982 [P2 S] Index entry.** `docs/INDEX.md` lists this backlog with done counts.
- [ ] **1983 [P2 S] GOALS mirror.** Shipped foundations summarized in `docs/GOALS.md`.
- [ ] **1984 [P2 S] Architecture.** Looks, pigment field and palettes documented.
- [ ] **1985 [P2 S] Style guide.** One rule block per shipped look.
- [ ] **1986 [P3 S] Store screenshots.** `steam/store/generate_assets.py` inputs refreshed with two looks.
- [ ] **1987 [P3 S] Trailer shots.** A shot list using the idle tour and look transitions.
- [ ] **1988 [P3 S] Landing page.** `docs/` landing shows the look contact sheet.
- [ ] **1989 [P3 S] Changelog.** Entries per release.
- [ ] **1990 [P3 S] Wiki.** Roster sheets for fish and plants.

### 20.10 Sign-off

- [ ] **1991 [P1 S] Pixel look unchanged at defaults.** Golden set for `pixel` matches the pre-backlog baseline within tolerance.
- [ ] **1992 [P1 S] Watercolor ready.** Six scenarios × day and night × three presets reviewed by eye and accepted.
- [ ] **1993 [P2 S] Every look has a lite path or a clear message.**
- [ ] **1994 [P2 S] Every setting saves, loads and resets.**
- [ ] **1995 [P2 S] Full smoke suite green.**
- [ ] **1996 [P2 S] Zero warnings.**
- [ ] **1997 [P2 S] Performance numbers recorded.**
- [ ] **1998 [P3 S] Accessibility audit recorded.**
- [ ] **1999 [P3 S] A fresh-install play-through from title card to first photo.**
- [ ] **2000 [P3 S] Tag the release.**
