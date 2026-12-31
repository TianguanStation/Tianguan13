/// Regression unit tests for Feedback Center #366, #370, and #371:
/// - #370: Tram subfloors (/obj/structure/transport/linear, /tram) and thermoplastic tram floor
///   tiles (/obj/structure/thermoplastic, /light) must render on FLOOR_PLANE with valid
///   TOPDOWN_LAYER layers above TRAM_RAIL_LAYER and CLEANABLE_FLOOR_OBJECT_LAYER so BYOND
///   SIDE_MAP does not occlude the lower half of mobs standing on or north of tram tiles.
/// - #366: Robotic head bodyparts (/obj/item/bodypart/head/robot and subtypes including weak,
///   weak/greyscale, android, teshari, teshari_greyscale) must retain HEAD_EYECOLOR so
///   synthetics choosing a robotic head augment / custom head style keep their chosen eye
///   color in-game instead of rendering untinted pure white eyes.
/// - #371: Pipes, fittings, meters, disposal pipes, and plumbing ducts routed underneath
///   windows (/obj/structure/window) must NOT be treated as obscured by IsObscured() so
///   Alt+Click LootPanel lists them and engineers can interact with them (paint, unwrench,
///   RPD destroy), while grilles, power cables, floor turfs, generic items, and anything under
///   closed doors/shutters remain strictly obscured.

/datum/unit_test/feedback_370_tram_floor_plane_layering

/datum/unit_test/feedback_370_tram_floor_plane_layering/Run()
	var/turf/test_turf = run_loc_floor_bottom_left
	TEST_ASSERT_NOTNULL(test_turf, "Expected valid test turf")

	TEST_ASSERT(TRAM_STRUCTURE_LAYER > TRAM_RAIL_LAYER, "TRAM_STRUCTURE_LAYER must render above TRAM_RAIL_LAYER (fb-370)")
	TEST_ASSERT(TRAM_STRUCTURE_LAYER > CLEANABLE_FLOOR_OBJECT_LAYER, "TRAM_STRUCTURE_LAYER must render above guideway cleanables (fb-370)")
	TEST_ASSERT(TRAM_FLOOR_LAYER > TRAM_STRUCTURE_LAYER, "TRAM_FLOOR_LAYER must render above TRAM_STRUCTURE_LAYER (fb-370)")
	TEST_ASSERT(TRAM_FLOOR_LAYER < TOPDOWN_WATER_LEVEL_LAYER, "TRAM_FLOOR_LAYER must stay within normal topdown layer range (fb-370)")
	TEST_ASSERT(TOPDOWN_TO_EMISSIVE_LAYER(TRAM_FLOOR_LAYER) <= FLOOR_EMISSIVE_END_LAYER, "TOPDOWN_TO_EMISSIVE_LAYER(TRAM_FLOOR_LAYER) must stay within FLOOR_EMISSIVE bounds (fb-370)")
	TEST_ASSERT(COMPARE_LAYERS(MOB_LAYER, TRAM_FLOOR_LAYER), "GAME_PLANE mobs must compare above topdown TRAM_FLOOR_LAYER (fb-370)")
	TEST_ASSERT(COMPARE_LAYERS(TRAM_FLOOR_LAYER, TRAM_STRUCTURE_LAYER), "TRAM_FLOOR_LAYER must compare above TRAM_STRUCTURE_LAYER (fb-370)")
	TEST_ASSERT(COMPARE_LAYERS(TRAM_STRUCTURE_LAYER, TRAM_RAIL_LAYER), "TRAM_STRUCTURE_LAYER must compare above TRAM_RAIL_LAYER (fb-370)")

	var/list/floor_types = list(
		/obj/structure/transport/linear = TRAM_FLOOR_LAYER,
		/obj/structure/thermoplastic = TRAM_FLOOR_LAYER,
		/obj/structure/thermoplastic/light = TRAM_FLOOR_LAYER,
	)
	for(var/floor_type in floor_types)
		var/expected_layer = floor_types[floor_type]
		var/obj/structure/floor_obj = allocate(floor_type, test_turf)
		TEST_ASSERT_EQUAL(PLANE_TO_TRUE(floor_obj.plane), FLOOR_PLANE, "[floor_type] must render on FLOOR_PLANE so SIDE_MAP does not clip mobs south-to-north (fb-370)")
		TEST_ASSERT(IS_TOPDOWN_PLANE(floor_obj.plane), "[floor_type] plane must be a topdown plane (fb-370)")
		TEST_ASSERT_EQUAL(floor_obj.layer, expected_layer, "[floor_type] should keep its expected topdown layer (fb-370)")
		TEST_ASSERT(floor_obj.layer >= TOPDOWN_LAYER && floor_obj.layer < BACKGROUND_LAYER, "[floor_type] must use a valid TOPDOWN_LAYER (fb-370)")
		check_topdown_validity(floor_obj)
		qdel(floor_obj)

	// /obj/structure/transport/linear/tram requires mapped tram nav landmarks to initialize its controller,
	// so verify its inherited FLOOR_PLANE and TRAM_STRUCTURE_LAYER prototypes directly.
	var/obj/structure/transport/linear/tram/tram_proto = /obj/structure/transport/linear/tram
	TEST_ASSERT_EQUAL(initial(tram_proto.plane), FLOOR_PLANE, "/obj/structure/transport/linear/tram must inherit FLOOR_PLANE (fb-370)")
	TEST_ASSERT_EQUAL(initial(tram_proto.layer), TRAM_STRUCTURE_LAYER, "/obj/structure/transport/linear/tram must use topdown TRAM_STRUCTURE_LAYER (fb-370)")
	TEST_ASSERT(IS_TOPDOWN_PLANE(initial(tram_proto.plane)), "/obj/structure/transport/linear/tram plane must be a topdown plane (fb-370)")
	TEST_ASSERT(initial(tram_proto.layer) >= TOPDOWN_LAYER && initial(tram_proto.layer) < BACKGROUND_LAYER, "/obj/structure/transport/linear/tram must use a valid TOPDOWN_LAYER (fb-370)")

	// Tram walls must remain on GAME_PLANE with TRAM_WALL_LAYER so vertical walls still depth-sort in SIDE_MAP.
	var/obj/structure/tram/tram_wall = allocate(/obj/structure/tram, test_turf)
	TEST_ASSERT_EQUAL(PLANE_TO_TRUE(tram_wall.plane), GAME_PLANE, "/obj/structure/tram walls must remain on GAME_PLANE (fb-370)")
	TEST_ASSERT_EQUAL(tram_wall.layer, TRAM_WALL_LAYER, "/obj/structure/tram walls must keep TRAM_WALL_LAYER (fb-370)")
	qdel(tram_wall)


/datum/unit_test/feedback_366_synth_head_eye_color

/datum/unit_test/feedback_366_synth_head_eye_color/proc/assert_eye_overlay_color(mob/living/carbon/human/subject, expected_color, label)
	var/obj/item/bodypart/head/head = subject.get_bodypart(BODY_ZONE_HEAD)
	TEST_ASSERT_NOTNULL(head, "[label]: expected head bodypart")
	TEST_ASSERT(head.head_flags & HEAD_EYESPRITES, "[label]: [head.type] must have HEAD_EYESPRITES (fb-366)")
	TEST_ASSERT(head.head_flags & HEAD_EYECOLOR, "[label]: [head.type] must have HEAD_EYECOLOR (fb-366)")

	var/list/eye_overlays = head.get_eye_overlays(FALSE)
	TEST_ASSERT(length(eye_overlays) >= 2, "[label]: expected at least left and right eye overlays")
	var/found_colored_left = FALSE
	var/found_colored_right = FALSE
	for(var/mutable_appearance/overlay as anything in eye_overlays)
		if(PLANE_TO_TRUE(overlay.plane) == EMISSIVE_PLANE)
			continue
		if(overlay.icon_state == "eyes_l")
			TEST_ASSERT(istext(overlay.color), "[label]: left eye overlay color must be a hex string, got [overlay.color] (fb-366)")
			TEST_ASSERT_EQUAL(lowertext(overlay.color), lowertext(expected_color), "[label]: left eye overlay must use chosen color [expected_color], not untinted white (fb-366)")
			found_colored_left = TRUE
		if(overlay.icon_state == "eyes_r")
			TEST_ASSERT(istext(overlay.color), "[label]: right eye overlay color must be a hex string, got [overlay.color] (fb-366)")
			TEST_ASSERT_EQUAL(lowertext(overlay.color), lowertext(expected_color), "[label]: right eye overlay must use chosen color [expected_color], not untinted white (fb-366)")
			found_colored_right = TRUE
	TEST_ASSERT(found_colored_left && found_colored_right, "[label]: expected both eyes_l and eyes_r overlays (fb-366)")

/datum/unit_test/feedback_366_synth_head_eye_color/Run()
	// 1. Verify robotic head prototypes retain HEAD_EYECOLOR.
	var/list/head_types = list(
		/obj/item/bodypart/head/robot,
		/obj/item/bodypart/head/robot/weak,
		/obj/item/bodypart/head/robot/weak/greyscale,
		/obj/item/bodypart/head/robot/android,
		/obj/item/bodypart/head/robot/teshari,
		/obj/item/bodypart/head/robot/teshari_greyscale,
		/obj/item/bodypart/head/synth,
	)
	for(var/obj/item/bodypart/head/head_path as anything in head_types)
		TEST_ASSERT(initial(head_path.head_flags) & HEAD_EYECOLOR, "[head_path] must include HEAD_EYECOLOR in head_flags (fb-366)")
		TEST_ASSERT(initial(head_path.head_flags) & HEAD_EYESPRITES, "[head_path] must include HEAD_EYESPRITES in head_flags (fb-366)")

	var/target_eye_color = "#2266ff"

	// 2. Reproduce exact #366 report: Synthetic + blue eyes + Cyborg head augment with Junktech style
	// in both character preview (visuals_only = TRUE) and live spawn (visuals_only = FALSE).
	var/datum/preferences/prefs = new(new /datum/client_interface)
	prefs.write_preference(GLOB.preference_entries[/datum/preference/choiced/species], SPECIES_SYNTH)
	prefs.write_preference(GLOB.preference_entries[/datum/preference/color/eye_color], target_eye_color)
	prefs.augments[AUGMENT_SLOT_HEAD] = /obj/item/bodypart/head/robot/weak
	prefs.augment_limb_styles[AUGMENT_SLOT_HEAD] = "Junktech"

	var/mob/living/carbon/human/consistent/preview_synth = allocate(/mob/living/carbon/human/consistent)
	prefs.safe_transfer_prefs_to(preview_synth, icon_updates = TRUE, visuals_only = TRUE)
	assert_eye_overlay_color(preview_synth, target_eye_color, "Synthetic preview (Cyborg head + Junktech)")

	var/mob/living/carbon/human/consistent/live_synth = allocate(/mob/living/carbon/human/consistent)
	prefs.safe_transfer_prefs_to(live_synth, icon_updates = TRUE, visuals_only = FALSE)
	TEST_ASSERT(istype(live_synth.get_bodypart(BODY_ZONE_HEAD), /obj/item/bodypart/head/robot/weak), "Live spawn should install /obj/item/bodypart/head/robot/weak")
	assert_eye_overlay_color(live_synth, target_eye_color, "Synthetic live spawn (Cyborg head + Junktech)")

	// 3. Also verify Cyborg head (Greyscale) augment on live spawn.
	prefs.augments[AUGMENT_SLOT_HEAD] = /obj/item/bodypart/head/robot/weak/greyscale
	var/mob/living/carbon/human/consistent/grey_synth = allocate(/mob/living/carbon/human/consistent)
	prefs.safe_transfer_prefs_to(grey_synth, icon_updates = TRUE, visuals_only = FALSE)
	TEST_ASSERT(istype(grey_synth.get_bodypart(BODY_ZONE_HEAD), /obj/item/bodypart/head/robot/weak/greyscale), "Live spawn should install /obj/item/bodypart/head/robot/weak/greyscale")
	assert_eye_overlay_color(grey_synth, target_eye_color, "Synthetic live spawn (Cyborg head Greyscale)")

	// 4. Verify Synthetic without head augment using MUTANT_SYNTH_HEAD custom style.
	prefs.augments -= AUGMENT_SLOT_HEAD
	prefs.augment_limb_styles -= AUGMENT_SLOT_HEAD
	prefs.write_preference(GLOB.preference_entries[/datum/preference/choiced/mutant_choice/synth_head], "Bishop Cyberkinetics")
	var/mob/living/carbon/human/consistent/custom_head_synth = allocate(/mob/living/carbon/human/consistent)
	prefs.safe_transfer_prefs_to(custom_head_synth, icon_updates = TRUE, visuals_only = FALSE)
	assert_eye_overlay_color(custom_head_synth, target_eye_color, "Synthetic live spawn (MUTANT_SYNTH_HEAD Bishop Cyberkinetics)")


/datum/unit_test/feedback_371_window_under_pipe_interaction

/datum/unit_test/feedback_371_window_under_pipe_interaction/Run()
	var/turf/mob_turf = run_loc_floor_bottom_left
	var/turf/win_turf = get_step(mob_turf, EAST)
	TEST_ASSERT_NOTNULL(win_turf, "Expected adjacent turf east of run_loc_floor_bottom_left")

	// Plating exposes underfloor pipes cleanly, matching the glass-over-plating corridor in #371.
	win_turf = win_turf.ChangeTurf(/turf/open/floor/plating)
	var/mob/living/carbon/human/consistent/engineer = allocate(/mob/living/carbon/human/consistent, mob_turf)
	var/datum/client_interface/mock_client = allocate(/datum/client_interface)
	mock_client.mob = engineer
	var/datum/lootpanel/panel = allocate(/datum/lootpanel, mock_client)

	var/obj/structure/window/reinforced/fulltile/rwindow = allocate(/obj/structure/window/reinforced/fulltile, win_turf)
	var/obj/structure/grille/grille = allocate(/obj/structure/grille, win_turf)
	var/obj/structure/cable/cable = allocate(/obj/structure/cable, win_turf)
	var/obj/item/crowbar/hidden_bar = allocate(/obj/item/crowbar, win_turf)
	var/obj/machinery/atmospherics/pipe/smart/gas_pipe = allocate(/obj/machinery/atmospherics/pipe/smart, win_turf)
	gas_pipe.air_temporary = new()
	var/obj/machinery/atmospherics/pipe/layer_manifold/manifold = allocate(/obj/machinery/atmospherics/pipe/layer_manifold, win_turf)
	var/obj/structure/disposalpipe/segment/disposal = allocate(/obj/structure/disposalpipe/segment, win_turf)
	var/obj/machinery/duct/duct = allocate(/obj/machinery/duct, win_turf)

	// 1. Utility pipes/ducts underneath fulltile windows must NOT be obscured,
	// while grilles, power cables, dropped items, and the floor turf MUST stay obscured.
	TEST_ASSERT(!rwindow.IsObscured(), "Fulltile reinforced window itself must not be obscured")
	TEST_ASSERT(!gas_pipe.IsObscured(), "Smart gas pipe under fulltile reinforced window must not be obscured (fb-371)")
	TEST_ASSERT(!manifold.IsObscured(), "Layer manifold under fulltile reinforced window must not be obscured (fb-371)")
	TEST_ASSERT(!disposal.IsObscured(), "Disposal pipe under fulltile reinforced window must not be obscured (fb-371)")
	TEST_ASSERT(!duct.IsObscured(), "Plumbing duct under fulltile reinforced window must not be obscured (fb-371)")

	TEST_ASSERT(grille.IsObscured(), "Grille under intact fulltile reinforced window MUST stay obscured (fb-371)")
	TEST_ASSERT(cable.IsObscured(), "Power cable under intact fulltile reinforced window MUST stay obscured (fb-371)")
	TEST_ASSERT(hidden_bar.IsObscured(), "Arbitrary dropped item under intact fulltile reinforced window MUST stay obscured (fb-371)")
	TEST_ASSERT(win_turf.IsObscured(), "Turf under intact fulltile reinforced window MUST stay obscured (fb-371)")

	// 2. Closed blastdoor/shutter on the same turf must still obscure pipes underneath.
	var/obj/machinery/door/poddoor/shutters/shutter = allocate(/obj/machinery/door/poddoor/shutters, win_turf)
	TEST_ASSERT(shutter.density && (shutter.flags_1 & PREVENT_CLICK_UNDER_1), "Precondition: closed shutter blocks clicks under it")
	TEST_ASSERT(gas_pipe.IsObscured(), "Closed shutter must still obscure pipes underneath (fb-371)")
	qdel(shutter)
	TEST_ASSERT(!gas_pipe.IsObscured(), "Gas pipe should become unobstructed again once shutter is gone (fb-371)")

	// 3. LootPanel opened on the fulltile window turf must list the window and pipes,
	// and must exclude grille, cable, crowbar, and turf.
	panel.open(win_turf)
	var/list/listed_items = list()
	var/datum/search_object/gas_pipe_entry
	for(var/datum/search_object/entry as anything in panel.contents)
		listed_items += entry.item
		if(entry.item == gas_pipe)
			gas_pipe_entry = entry

	TEST_ASSERT(rwindow in listed_items, "LootPanel must include the fulltile reinforced window (fb-371)")
	TEST_ASSERT(gas_pipe in listed_items, "LootPanel must include smart gas pipe under fulltile reinforced window (fb-371)")
	TEST_ASSERT(manifold in listed_items, "LootPanel must include layer manifold under fulltile reinforced window (fb-371)")
	TEST_ASSERT(disposal in listed_items, "LootPanel must include disposal pipe under fulltile reinforced window (fb-371)")
	TEST_ASSERT(duct in listed_items, "LootPanel must include plumbing duct under fulltile reinforced window (fb-371)")
	TEST_ASSERT(!(grille in listed_items), "LootPanel must NOT expose grille under intact fulltile reinforced window (fb-371)")
	TEST_ASSERT(!(cable in listed_items), "LootPanel must NOT expose power cable under intact fulltile reinforced window (fb-371)")
	TEST_ASSERT(!(hidden_bar in listed_items), "LootPanel must NOT expose arbitrary item under intact fulltile reinforced window (fb-371)")
	TEST_ASSERT(!(win_turf in listed_items), "LootPanel must NOT expose turf under intact fulltile reinforced window (fb-371)")
	TEST_ASSERT_NOTNULL(gas_pipe_entry, "Expected LootPanel search_object entry for gas pipe")

	// 4. Adjacent engineer must be able to reach and interact with the pipe via LootPanel grab():
	// paint -> unwrench into /obj/item/pipe -> verify /obj/item/pipe is also un-obscured -> RPD destroy.
	TEST_ASSERT(gas_pipe.IsReachableBy(engineer), "Adjacent engineer must be able to reach gas pipe under fulltile reinforced window (fb-371)")

	var/obj/item/pipe_painter/painter = allocate(/obj/item/pipe_painter, mob_turf)
	painter.paint_color = "green"
	TEST_ASSERT(engineer.put_in_active_hand(painter, forced = TRUE), "Precondition: engineer holds pipe painter")
	engineer.next_click = 0
	engineer.next_move = 0
	TEST_ASSERT(panel.grab(engineer, list("ref" = REF(gas_pipe_entry))), "LootPanel grab() on gas pipe with pipe painter should succeed (fb-371)")
	TEST_ASSERT_EQUAL(gas_pipe.pipe_color, GLOB.pipe_paint_colors["green"], "Gas pipe under fulltile reinforced window should be painted green via LootPanel (fb-371)")
	qdel(painter)

	var/obj/item/wrench/wrench = allocate(/obj/item/wrench, mob_turf)
	TEST_ASSERT(engineer.put_in_active_hand(wrench, forced = TRUE), "Precondition: engineer holds wrench")
	engineer.next_click = 0
	engineer.next_move = 0
	TEST_ASSERT(panel.grab(engineer, list("ref" = REF(gas_pipe_entry))), "LootPanel grab() on empty gas pipe with wrench should succeed (fb-371)")
	TEST_ASSERT(QDELETED(gas_pipe), "Empty gas pipe under fulltile reinforced window should unwrench cleanly via LootPanel (fb-371)")
	qdel(wrench)

	var/obj/item/pipe/unwrenched_pipe = locate(/obj/item/pipe) in win_turf
	TEST_ASSERT_NOTNULL(unwrenched_pipe, "Unwrenching gas pipe under fulltile reinforced window should leave an /obj/item/pipe fitting (fb-371)")
	TEST_ASSERT(!unwrenched_pipe.IsObscured(), "Unwrenched /obj/item/pipe under fulltile reinforced window must not be obscured (fb-371)")
	TEST_ASSERT(unwrenched_pipe.IsReachableBy(engineer), "Adjacent engineer must be able to reach unwrenched /obj/item/pipe under fulltile reinforced window (fb-371)")

	var/obj/item/pipe_dispenser/rpd = allocate(/obj/item/pipe_dispenser, mob_turf)
	rpd.mode = (1<<2) // DESTROY_MODE
	TEST_ASSERT(engineer.put_in_active_hand(rpd, forced = TRUE), "Precondition: engineer holds RPD")
	engineer.next_click = 0
	engineer.next_move = 0
	engineer.ClickOn(unwrenched_pipe, "")
	TEST_ASSERT(QDELETED(unwrenched_pipe), "RPD in DESTROY_MODE must destroy /obj/item/pipe under fulltile reinforced window (fb-371)")
	qdel(rpd)

	// 5. On an intact iron floor (UNDERFLOOR_HIDDEN), pipes remain invisible without T-ray.
	var/turf/hidden_turf = get_step(win_turf, NORTH)
	hidden_turf = hidden_turf.ChangeTurf(/turf/open/floor/iron)
	allocate(/obj/structure/window/reinforced/fulltile, hidden_turf)
	var/obj/machinery/atmospherics/pipe/smart/hidden_pipe = allocate(/obj/machinery/atmospherics/pipe/smart, hidden_turf)
	hidden_turf.levelupdate()
	TEST_ASSERT(hidden_pipe.invisibility > engineer.see_invisible, "Pipe under intact iron floor + fulltile window must stay invisible without T-ray (fb-371)")
	panel.open(hidden_turf)
	var/hidden_listed = FALSE
	for(var/datum/search_object/entry as anything in panel.contents)
		if(entry.item == hidden_pipe)
			hidden_listed = TRUE
	TEST_ASSERT(!hidden_listed, "LootPanel must NOT list invisible pipe under intact iron floor without T-ray (fb-371)")

	mock_client.mob = null

