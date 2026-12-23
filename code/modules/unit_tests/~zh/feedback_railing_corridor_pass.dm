#ifdef DMRUN
/datum/unit_test/feedback_railing_corridor_pass/Run()
	var/turf/entry = locate(run_loc_floor_bottom_left.x + 1, run_loc_floor_bottom_left.y + 2, run_loc_floor_bottom_left.z)
	var/turf/cor1 = locate(entry.x + 1, entry.y, entry.z)
	var/turf/cor2 = locate(entry.x + 2, entry.y, entry.z)
	var/turf/north1 = locate(cor1.x, cor1.y + 1, cor1.z)
	var/turf/north2 = locate(cor2.x, cor2.y + 1, cor2.z)
	TEST_ASSERT_NOTNULL(entry, "Expected valid entry turf.")
	TEST_ASSERT_NOTNULL(cor1, "Expected valid cor1 turf.")
	TEST_ASSERT_NOTNULL(cor2, "Expected valid cor2 turf.")
	TEST_ASSERT_NOTNULL(north1, "Expected valid north1 turf.")
	TEST_ASSERT_NOTNULL(north2, "Expected valid north2 turf.")

	// Build a 1-tile horizontal corridor with SOUTH railing on entry/cor1/cor2 and NORTH railing starting on cor1/cor2.
	var/obj/structure/railing/r_ent_s = allocate(/obj/structure/railing, entry)
	r_ent_s.setDir(SOUTH)
	var/obj/structure/railing/r_c1_s = allocate(/obj/structure/railing, cor1)
	r_c1_s.setDir(SOUTH)
	var/obj/structure/railing/r_c1_n = allocate(/obj/structure/railing, cor1)
	r_c1_n.setDir(NORTH)
	var/obj/structure/railing/corner/end/r_c1_end = allocate(/obj/structure/railing/corner/end, cor1)
	r_c1_end.setDir(NORTH)
	var/obj/structure/railing/r_c2_s = allocate(/obj/structure/railing, cor2)
	r_c2_s.setDir(SOUTH)
	var/obj/structure/railing/r_c2_n = allocate(/obj/structure/railing, cor2)
	r_c2_n.setDir(NORTH)

	// 1. Standard 1.0x standing human walks smoothly EAST through dual NORTH+SOUTH railings without proning.
	var/mob/living/carbon/human/consistent/walker = allocate(/mob/living/carbon/human/consistent, entry)
	walker.body_position = STANDING_UP
	for(var/i in 1 to 18)
		walker.dmrun_step_pixels(4, 0, TRUE)
	TEST_ASSERT_EQUAL(walker.loc, cor2, "1.0x standing human must walk cleanly through a 1-tile dual NORTH+SOUTH railing corridor without proning.")

	// 2. Slightly off-center standing human (step_y = +6) entering under the upper railing start must corner-nudge cleanly into the corridor.
	walker.forceMove(entry)
	dmrun_set_cell_step(walker, 0, 6)
	for(var/i in 1 to 18)
		walker.dmrun_step_pixels(4, 0, TRUE)
	TEST_ASSERT_EQUAL(walker.loc, cor2, "Off-center standing human must smoothly nudge under the upper railing start and traverse the corridor.")

	// 3. Taller normal-creation human (1.35x via update_transform) must also pass standing through dual NORTH+SOUTH railings.
	walker.forceMove(entry)
	dmrun_set_cell_step(walker, 0, 0)
	walker.update_transform(1.35)
	for(var/i in 1 to 18)
		walker.dmrun_step_pixels(4, 0, TRUE)
	TEST_ASSERT_EQUAL(walker.loc, cor2, "1.35x tall standing human must walk through a 1-tile dual NORTH+SOUTH railing corridor without proning.")

	// 4. Railings must still block crossing NORTH/SOUTH through the border itself.
	walker.forceMove(cor1)
	dmrun_set_cell_step(walker, 0, 1)
	for(var/i in 1 to 6)
		walker.dmrun_step_pixels(0, 8, TRUE)
	TEST_ASSERT_EQUAL(walker.loc, cor1, "NORTH railing must still block crossing northward.")
	for(var/i in 1 to 6)
		walker.dmrun_step_pixels(0, -8, TRUE)
	TEST_ASSERT_EQUAL(walker.loc, cor1, "SOUTH railing must still block crossing southward.")

	// 5. Upper railing placed on (cor1.x, cor1.y + 1) facing SOUTH (adjacent-tile railing above) + SOUTH railing on cor1.
	qdel(r_c1_n)
	qdel(r_c2_n)
	qdel(r_c1_end)
	var/obj/structure/railing/r_n1_s = allocate(/obj/structure/railing, north1)
	r_n1_s.setDir(SOUTH)
	var/obj/structure/railing/r_n2_s = allocate(/obj/structure/railing, north2)
	r_n2_s.setDir(SOUTH)
	walker.forceMove(entry)
	dmrun_set_cell_step(walker, 0, 4)
	for(var/i in 1 to 18)
		walker.dmrun_step_pixels(4, 0, TRUE)
	TEST_ASSERT_EQUAL(walker.loc, cor2, "1.35x tall standing human must walk cleanly under an adjacent-tile SOUTH railing.")

	// Clean up horizontal corridor before reusing room space for vertical corridor.
	qdel(r_ent_s)
	qdel(r_c1_s)
	qdel(r_c2_s)
	qdel(r_n1_s)
	qdel(r_n2_s)

	// 6. Vertical 1-tile dual EAST+WEST railing corridor must allow 1.35x tall standing human to pass cleanly while blocking EAST/WEST crossing.
	var/turf/v_entry = locate(run_loc_floor_bottom_left.x + 2, run_loc_floor_bottom_left.y + 1, run_loc_floor_bottom_left.z)
	var/turf/v_cor1 = locate(v_entry.x, v_entry.y + 1, v_entry.z)
	var/turf/v_cor2 = locate(v_entry.x, v_entry.y + 2, v_entry.z)
	var/obj/structure/railing/r_v1_e = allocate(/obj/structure/railing, v_cor1)
	r_v1_e.setDir(EAST)
	var/obj/structure/railing/r_v1_w = allocate(/obj/structure/railing, v_cor1)
	r_v1_w.setDir(WEST)
	var/obj/structure/railing/r_v2_e = allocate(/obj/structure/railing, v_cor2)
	r_v2_e.setDir(EAST)
	var/obj/structure/railing/r_v2_w = allocate(/obj/structure/railing, v_cor2)
	r_v2_w.setDir(WEST)

	walker.forceMove(v_entry)
	dmrun_set_cell_step(walker, 4, 0)
	for(var/i in 1 to 18)
		walker.dmrun_step_pixels(0, 4, TRUE)
	TEST_ASSERT_EQUAL(walker.loc, v_cor2, "1.35x tall standing human must walk cleanly through a 1-tile dual EAST+WEST railing corridor.")

	walker.forceMove(v_cor1)
	dmrun_set_cell_step(walker, 0, 0)
	for(var/i in 1 to 6)
		walker.dmrun_step_pixels(8, 0, TRUE)
	TEST_ASSERT_EQUAL(walker.loc, v_cor1, "EAST railing must still block crossing eastward.")
	for(var/i in 1 to 6)
		walker.dmrun_step_pixels(-8, 0, TRUE)
	TEST_ASSERT_EQUAL(walker.loc, v_cor1, "WEST railing must still block crossing westward.")
#endif
