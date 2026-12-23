/// Regression tests for feedback #275 (player panel custom transform list)
/// and #276 (mecha/sealed vehicle exit getting stuck when hugging a south wall or adjacent machinery).

/datum/unit_test/feedback_275_player_panel_custom_transform

/datum/unit_test/feedback_275_player_panel_custom_transform/Run()
	var/list/living_subtypes = subtypesof(/mob/living)
	TEST_ASSERT(length(living_subtypes) > 0, "subtypesof(/mob/living) must return a non-empty list of mob paths")
	TEST_ASSERT((/mob/living/carbon/human in living_subtypes), "subtypesof(/mob/living) must include /mob/living/carbon/human")
	TEST_ASSERT(!(/mob/living in living_subtypes), "subtypesof(/mob/living) must exclude base /mob/living")

	var/mob/living/carbon/human/admin_mob = allocate(/mob/living/carbon/human/consistent)
	var/datum/tgui_list_input/picker = new(admin_mob, "Pick mob type", "Transform", living_subtypes, null, 0, GLOB.always_state)
	TEST_ASSERT(!picker.invalid, "tgui_list_input built from subtypesof(/mob/living) must be valid")
	TEST_ASSERT(length(picker.items) == length(living_subtypes), "tgui_list_input must expose every /mob/living subtype")
	var/found_human = FALSE
	for(var/k in picker.items_map)
		if(picker.items_map[k] == /mob/living/carbon/human)
			found_human = TRUE
			break
	TEST_ASSERT(found_human, "tgui_list_input items_map must map back to /mob/living/carbon/human path")
	qdel(picker)

#ifdef DMRUN
/datum/unit_test/feedback_276_mecha_exit_stuck

/datum/unit_test/feedback_276_mecha_exit_stuck/proc/measure_walk(mob/living/H, dir, steps = 10)
	var/px0 = dmrun_pixel_x(H)
	var/py0 = dmrun_pixel_y(H)
	for(var/i in 1 to steps)
		H.dmrun_step_direction(dir, 4)
	return abs(dmrun_pixel_x(H) - px0) + abs(dmrun_pixel_y(H) - py0)

/datum/unit_test/feedback_276_mecha_exit_stuck/proc/reset_arena(turf/bl, list/cleanup_atoms)
	for(var/atom/A as anything in cleanup_atoms)
		if(!QDELETED(A))
			qdel(A)
	cleanup_atoms.Cut()
	for(var/dx in 1 to 3)
		for(var/dy in 1 to 3)
			var/turf/T = locate(bl.x + dx, bl.y + dy, bl.z)
			if(T && T.type != /turf/open/indestructible)
				T.ChangeTurf(/turf/open/indestructible)

/datum/unit_test/feedback_276_mecha_exit_stuck/Run()
	if(!dmrun_cell_movement_enabled())
		return
	var/turf/bl = run_loc_floor_bottom_left
	var/list/cleanup = list()

	// All cases run inside the 5x5 unit test room around center (bl.x + 2, bl.y + 2),
	// keeping (bl.x + 0, bl.y + 0) and (bl.x + 4, bl.y + 4) untouched.
	var/turf/c = locate(bl.x + 2, bl.y + 2, bl.z)
	var/turf/s = locate(bl.x + 2, bl.y + 1, bl.z)
	var/turf/n = locate(bl.x + 2, bl.y + 3, bl.z)
	var/turf/w = locate(bl.x + 1, bl.y + 2, bl.z)
	var/turf/e = locate(bl.x + 3, bl.y + 2, bl.z)

	// Case 1: South wall, open north/east/west — pilot exits Clarke without clipping or getting stuck.
	s.ChangeTurf(/turf/closed/wall)
	var/obj/vehicle/sealed/mecha/clarke/M1 = allocate(/obj/vehicle/sealed/mecha/clarke, c)
	var/mob/living/carbon/human/H1 = allocate(/mob/living/carbon/human/consistent, n)
	cleanup += list(M1, H1)
	M1.mob_enter(H1, silent = TRUE)
	for(var/i in 1 to 16)
		M1.dmrun_step_direction(SOUTH, 4)
	M1.mob_exit(H1, silent = TRUE)
	var/list/p1 = dmrun_growth_probe_overlaps(H1, dmrun_pixel_x(H1), dmrun_pixel_y(H1), H1.z)
	TEST_ASSERT(!p1[1], "Case 1 (south wall): exited pilot must not overlap mecha or wall (loc=[H1.x - bl.x],[H1.y - bl.y] step=[H1.step_x],[H1.step_y])")
	TEST_ASSERT(measure_walk(H1, NORTH) >= 24, "Case 1 (south wall): exited pilot must walk freely north")
	reset_arena(bl, cleanup)

	// Case 2: Exact Blueshift Mech Bay (112, 114) layout — south wall + west recharge port.
	s.ChangeTurf(/turf/closed/wall)
	var/obj/machinery/mech_bay_recharge_port/port2 = allocate(/obj/machinery/mech_bay_recharge_port, w)
	var/obj/vehicle/sealed/mecha/clarke/M2 = allocate(/obj/vehicle/sealed/mecha/clarke, c)
	var/mob/living/carbon/human/H2 = allocate(/mob/living/carbon/human/consistent, n)
	cleanup += list(port2, M2, H2)
	M2.mob_enter(H2, silent = TRUE)
	for(var/i in 1 to 16)
		M2.dmrun_step_direction(SOUTH, 4)
	M2.mob_exit(H2, silent = TRUE)
	var/list/p2 = dmrun_growth_probe_overlaps(H2, dmrun_pixel_x(H2), dmrun_pixel_y(H2), H2.z)
	TEST_ASSERT(!p2[1], "Case 2 (Blueshift recharge port + south wall): exited pilot must not wedge into recharge port (loc=[H2.x - bl.x],[H2.y - bl.y] step=[H2.step_x],[H2.step_y])")
	TEST_ASSERT(measure_walk(H2, NORTH) >= 24, "Case 2 (Blueshift): exited pilot must walk freely north")
	reset_arena(bl, cleanup)

	// Case 3: 1-tile alcove (south, west, and east walls; open north).
	s.ChangeTurf(/turf/closed/wall)
	w.ChangeTurf(/turf/closed/wall)
	e.ChangeTurf(/turf/closed/wall)
	var/obj/vehicle/sealed/mecha/clarke/M3 = allocate(/obj/vehicle/sealed/mecha/clarke, c)
	var/mob/living/carbon/human/H3 = allocate(/mob/living/carbon/human/consistent, n)
	cleanup += list(M3, H3)
	M3.mob_enter(H3, silent = TRUE)
	for(var/i in 1 to 16)
		M3.dmrun_step_direction(SOUTH, 4)
	M3.mob_exit(H3, silent = TRUE)
	var/list/p3 = dmrun_growth_probe_overlaps(H3, dmrun_pixel_x(H3), dmrun_pixel_y(H3), H3.z)
	TEST_ASSERT(!p3[1], "Case 3 (3-wall alcove): exited pilot must land cleanly north without overlap")
	TEST_ASSERT(measure_walk(H3, NORTH) >= 24, "Case 3 (3-wall alcove): exited pilot must walk freely north")
	reset_arena(bl, cleanup)

	// Case 4: 1-tile horizontal corridor (south and north walls; open east/west).
	s.ChangeTurf(/turf/closed/wall)
	n.ChangeTurf(/turf/closed/wall)
	var/obj/vehicle/sealed/mecha/clarke/M4 = allocate(/obj/vehicle/sealed/mecha/clarke, c)
	var/mob/living/carbon/human/H4 = allocate(/mob/living/carbon/human/consistent, e)
	cleanup += list(M4, H4)
	M4.mob_enter(H4, silent = TRUE)
	for(var/i in 1 to 16)
		M4.dmrun_step_direction(SOUTH, 4)
	M4.mob_exit(H4, silent = TRUE)
	var/list/p4 = dmrun_growth_probe_overlaps(H4, dmrun_pixel_x(H4), dmrun_pixel_y(H4), H4.z)
	TEST_ASSERT(!p4[1], "Case 4 (horizontal corridor): exited pilot must nudge cleanly off south wall without overlap")
	TEST_ASSERT(measure_walk(H4, EAST) >= 24, "Case 4 (horizontal corridor): exited pilot must walk freely east")
	reset_arena(bl, cleanup)

	// Case 5: Hazard avoidance — south wall, chasm on north/west, safe floor on east.
	s.ChangeTurf(/turf/closed/wall)
	n.ChangeTurf(/turf/open/chasm)
	w.ChangeTurf(/turf/open/chasm)
	var/obj/vehicle/sealed/mecha/clarke/M5 = allocate(/obj/vehicle/sealed/mecha/clarke, c)
	var/mob/living/carbon/human/H5 = allocate(/mob/living/carbon/human/consistent, e)
	cleanup += list(M5, H5)
	M5.mob_enter(H5, silent = TRUE)
	for(var/i in 1 to 16)
		M5.dmrun_step_direction(SOUTH, 4)
	M5.mob_exit(H5, silent = TRUE)
	TEST_ASSERT(!dmrun_exit_turf_is_hazard(H5.loc), "Case 5 (hazard avoidance): exited pilot must never be auto-placed onto a chasm/lava/space tile")
	TEST_ASSERT(H5.loc == e || H5.loc == c, "Case 5 (hazard avoidance): exited pilot must land on safe east floor or stay on mecha tile")
	reset_arena(bl, cleanup)

	// Case 6: Fully surrounded 4-wall room -> fallback stays on mecha tile, then opening north lets pilot walk off.
	s.ChangeTurf(/turf/closed/wall)
	n.ChangeTurf(/turf/closed/wall)
	w.ChangeTurf(/turf/closed/wall)
	e.ChangeTurf(/turf/closed/wall)
	var/obj/vehicle/sealed/mecha/clarke/M6 = allocate(/obj/vehicle/sealed/mecha/clarke, c)
	var/mob/living/carbon/human/H6 = allocate(/mob/living/carbon/human/consistent, c)
	cleanup += list(M6, H6)
	M6.mob_enter(H6, silent = TRUE)
	for(var/i in 1 to 16)
		M6.dmrun_step_direction(SOUTH, 4)
	M6.mob_exit(H6, silent = TRUE)
	TEST_ASSERT(H6.loc == c, "Case 6 (4-wall cell): fallback must keep pilot on mecha tile")
	n.ChangeTurf(/turf/open/indestructible)
	TEST_ASSERT(measure_walk(H6, NORTH) >= 24, "Case 6 (same-turf escape): once north opens, pilot centered on mecha must walk freely north")
	reset_arena(bl, cleanup)

	// Case 7: Directional window on north edge of mecha tile must NOT be jumped through on exit.
	s.ChangeTurf(/turf/closed/wall)
	var/obj/structure/window/reinforced/W7 = allocate(/obj/structure/window/reinforced, c)
	W7.setDir(NORTH)
	var/obj/vehicle/sealed/mecha/clarke/M7 = allocate(/obj/vehicle/sealed/mecha/clarke, c)
	var/mob/living/carbon/human/H7 = allocate(/mob/living/carbon/human/consistent, e)
	cleanup += list(W7, M7, H7)
	M7.mob_enter(H7, silent = TRUE)
	for(var/i in 1 to 16)
		M7.dmrun_step_direction(SOUTH, 4)
	M7.mob_exit(H7, silent = TRUE)
	TEST_ASSERT(H7.loc != n, "Case 7 (directional window): exited pilot must not teleport across a north directional window")
	var/list/p7 = dmrun_growth_probe_overlaps(H7, dmrun_pixel_x(H7), dmrun_pixel_y(H7), H7.z)
	TEST_ASSERT(!p7[1], "Case 7 (directional window): exited pilot must land cleanly without overlap")
	reset_arena(bl, cleanup)
#endif
