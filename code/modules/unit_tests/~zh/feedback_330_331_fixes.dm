/// Regression unit tests for Feedback Center fixes:
/// - #330: Wheelchair pixel_z drift in /datum/element/elevation_core + missing COMSIG_DMRUN_PIXEL_STEP on buckled vehicle riders
/// - #331: REMOVE_KEEP_TOGETHER stripping native KEEP_TOGETHER + update_atom_colour() ordering

#ifdef DMRUN
/datum/feedback_330_step_spy
	var/count = 0
	var/last_old_sx = null
	var/last_old_sy = null
	var/last_new_sx = null
	var/last_new_sy = null

/datum/feedback_330_step_spy/proc/on_pixel_step(atom/movable/source, old_sx, old_sy, new_sx, new_sy)
	SIGNAL_HANDLER
	count++
	last_old_sx = old_sx
	last_old_sy = old_sy
	last_new_sx = new_sx
	last_new_sy = new_sy
#endif

/datum/unit_test/feedback_330_wheelchair_elevation_drift
	normal_floor_required = TRUE

/datum/unit_test/feedback_330_wheelchair_elevation_drift/Run()
	var/bx = run_loc_floor_bottom_left.x + 1
	var/by = run_loc_floor_bottom_left.y + 1
	var/bz = run_loc_floor_bottom_left.z

	// Prepare a clean 4x4 iron floor bay
	for(var/dx in 0 to 3)
		for(var/dy in 0 to 3)
			var/turf/floor_turf = locate(bx + dx, by + dy, bz)
			floor_turf.ChangeTurf(/turf/open/floor/iron)

	var/turf/t_south = locate(bx + 1, by, bz)
	var/turf/t_bed = locate(bx + 1, by + 1, bz)
	var/turf/t_north = locate(bx + 1, by + 2, bz)

	var/obj/structure/bed/test_bed = allocate(/obj/structure/bed, t_bed)
	var/expected_shift = test_bed.elevation
	TEST_ASSERT(expected_shift > 0, "Expected /obj/structure/bed to have positive elevation.")
	TEST_ASSERT(HAS_TRAIT(t_bed, TRAIT_ELEVATED_TURF), "Bed turf must carry TRAIT_ELEVATED_TURF.")

	var/obj/vehicle/ridden/wheelchair/chair = allocate(/obj/vehicle/ridden/wheelchair, t_south)
	var/mob/living/carbon/human/consistent/rider = allocate(/mob/living/carbon/human/consistent, t_south)
	TEST_ASSERT(chair.buckle_mob(rider, force = TRUE), "Rider must buckle to wheelchair.")
	TEST_ASSERT_EQUAL(chair.pixel_z, 0, "Wheelchair must start at pixel_z == 0.")
	TEST_ASSERT_EQUAL(rider.pixel_z, rider.base_pixel_z, "Rider must start at base_pixel_z.")

	// 1. Normal overlap onto elevated turf: both rider and wheelchair elevate, then return cleanly to 0 on exit
	TEST_ASSERT(chair.Move(t_bed), "Wheelchair must move onto t_bed.")
	TEST_ASSERT_EQUAL(rider.loc, t_bed, "Buckled rider must follow wheelchair onto t_bed.")
	TEST_ASSERT(HAS_TRAIT(rider, TRAIT_MOB_ELEVATED), "Rider centered on bed turf must gain TRAIT_MOB_ELEVATED.")
	TEST_ASSERT_EQUAL(chair.pixel_z, expected_shift, "Wheelchair must elevate by +[expected_shift] on bed turf (#330).")
	TEST_ASSERT_EQUAL(rider.pixel_z, rider.base_pixel_z + expected_shift, "Rider must elevate by +[expected_shift] on bed turf.")

	TEST_ASSERT(chair.Move(t_north), "Wheelchair must move off t_bed to t_north.")
	TEST_ASSERT_EQUAL(rider.loc, t_north, "Buckled rider must follow wheelchair onto t_north.")
	TEST_ASSERT(!HAS_TRAIT(rider, TRAIT_MOB_ELEVATED), "Rider must lose TRAIT_MOB_ELEVATED after leaving bed turf.")
	TEST_ASSERT_EQUAL(chair.pixel_z, 0, "Wheelchair must return to pixel_z == 0 after leaving bed turf (#330).")
	TEST_ASSERT_EQUAL(rider.pixel_z, rider.base_pixel_z, "Rider must return to base_pixel_z after leaving bed turf.")

	// 2. Unbuckle / re-buckle on elevated turf keeps wheelchair and rider offsets balanced
	TEST_ASSERT(chair.Move(t_bed), "Wheelchair must move back onto t_bed.")
	TEST_ASSERT_EQUAL(chair.pixel_z, expected_shift, "Wheelchair must elevate when re-entering t_bed.")
	chair.unbuckle_mob(rider, force = TRUE)
	TEST_ASSERT_EQUAL(chair.pixel_z, 0, "Unbuckling on bed turf must lower wheelchair back to 0 (#330).")
	TEST_ASSERT_EQUAL(rider.pixel_z, rider.base_pixel_z + expected_shift, "Unbuckled rider standing on bed turf must stay elevated.")
	TEST_ASSERT(chair.buckle_mob(rider, force = TRUE), "Rider must re-buckle to wheelchair on bed turf.")
	TEST_ASSERT_EQUAL(chair.pixel_z, expected_shift, "Re-buckling on bed turf must re-elevate wheelchair (#330).")
	TEST_ASSERT(chair.Move(t_south), "Wheelchair must move back to t_south.")
	TEST_ASSERT_EQUAL(chair.pixel_z, 0, "Wheelchair must return to 0 after exiting t_bed.")

	// 3. TRAIT_IGNORE_ELEVATION: repeated enter/exit must NEVER accumulate negative pixel_z drift
	ADD_TRAIT(rider, TRAIT_IGNORE_ELEVATION, TRAIT_SOURCE_UNIT_TESTS)
	for(var/cycle in 1 to 3)
		TEST_ASSERT(chair.Move(t_bed), "Cycle [cycle]: wheelchair must move onto t_bed.")
		TEST_ASSERT_EQUAL(chair.pixel_z, 0, "Cycle [cycle]: wheelchair must not elevate while rider has TRAIT_IGNORE_ELEVATION (#330).")
		TEST_ASSERT_EQUAL(rider.pixel_z, rider.base_pixel_z, "Cycle [cycle]: rider with TRAIT_IGNORE_ELEVATION must not elevate.")
		TEST_ASSERT(chair.Move(t_south), "Cycle [cycle]: wheelchair must move back to t_south.")
		TEST_ASSERT_EQUAL(chair.pixel_z, 0, "Cycle [cycle]: exiting bed turf with TRAIT_IGNORE_ELEVATION must NOT subtract pixel_z (#330).")
		TEST_ASSERT_EQUAL(rider.pixel_z, rider.base_pixel_z, "Cycle [cycle]: rider pixel_z must stay at base_pixel_z.")

	// Removing TRAIT_IGNORE_ELEVATION while on t_bed elevates cleanly; re-adding lowers cleanly
	TEST_ASSERT(chair.Move(t_bed), "Wheelchair must move onto t_bed for trait toggle check.")
	REMOVE_TRAIT(rider, TRAIT_IGNORE_ELEVATION, TRAIT_SOURCE_UNIT_TESTS)
	TEST_ASSERT_EQUAL(chair.pixel_z, expected_shift, "Removing TRAIT_IGNORE_ELEVATION on bed turf must elevate wheelchair.")
	TEST_ASSERT_EQUAL(rider.pixel_z, rider.base_pixel_z + expected_shift, "Removing TRAIT_IGNORE_ELEVATION on bed turf must elevate rider.")
	ADD_TRAIT(rider, TRAIT_IGNORE_ELEVATION, TRAIT_SOURCE_UNIT_TESTS)
	TEST_ASSERT_EQUAL(chair.pixel_z, 0, "Adding TRAIT_IGNORE_ELEVATION on bed turf must lower wheelchair to 0.")
	TEST_ASSERT_EQUAL(rider.pixel_z, rider.base_pixel_z, "Adding TRAIT_IGNORE_ELEVATION on bed turf must lower rider to base.")
	TEST_ASSERT(chair.Move(t_south), "Wheelchair must return to t_south.")
	REMOVE_TRAIT(rider, TRAIT_IGNORE_ELEVATION, TRAIT_SOURCE_UNIT_TESTS)

	// 4. Multi-rider vehicle: elevating with 2 riders must only shift vehicle once, and only lower when last rider leaves
	chair.max_buckled_mobs = 2
	TEST_ASSERT(chair.Move(t_bed), "Wheelchair must move onto t_bed for multi-rider check.")
	TEST_ASSERT_EQUAL(chair.pixel_z, expected_shift, "Vehicle must elevate once for first rider.")
	var/mob/living/carbon/human/consistent/rider_two = allocate(/mob/living/carbon/human/consistent, t_bed)
	TEST_ASSERT(chair.buckle_mob(rider_two, force = TRUE), "Second rider must buckle to multi-seat wheelchair on t_bed.")
	TEST_ASSERT_EQUAL(chair.pixel_z, expected_shift, "Multi-rider vehicle must only elevate once by +[expected_shift] (#330).")
	chair.unbuckle_mob(rider_two, force = TRUE)
	TEST_ASSERT_EQUAL(chair.pixel_z, expected_shift, "Vehicle must stay elevated while first rider remains buckled (#330).")
	chair.unbuckle_mob(rider, force = TRUE)
	TEST_ASSERT_EQUAL(chair.pixel_z, 0, "Vehicle must return to 0 when final rider unbuckles on bed turf (#330).")
	chair.max_buckled_mobs = 1
	qdel(rider_two)
	TEST_ASSERT(chair.buckle_mob(rider, force = TRUE), "First rider must re-buckle to wheelchair.")
	TEST_ASSERT_EQUAL(chair.pixel_z, expected_shift, "Re-buckled wheelchair on t_bed must elevate back to +[expected_shift].")
	TEST_ASSERT(chair.Move(t_south), "Wheelchair must return to t_south.")
	TEST_ASSERT_EQUAL(chair.pixel_z, 0, "Wheelchair must return to 0 after leaving t_bed.")

#ifdef DMRUN
	if(dmrun_cell_movement_enabled())
		// 5. Intra-tile dmrun_sync_attachments() must emit COMSIG_DMRUN_PIXEL_STEP on buckled rider when step changes, and NOT double-fire when unchanged
		var/datum/feedback_330_step_spy/spy = new()
		spy.RegisterSignal(rider, COMSIG_DMRUN_PIXEL_STEP, TYPE_PROC_REF(/datum/feedback_330_step_spy, on_pixel_step))

		dmrun_set_cell_step(chair, 0, 0)
		chair.dmrun_sync_attachments()
		spy.count = 0

		TEST_ASSERT(dmrun_set_cell_step(chair, 6, 4), "Expected dmrun_set_cell_step on wheelchair to succeed.")
		chair.dmrun_sync_attachments()
		TEST_ASSERT_EQUAL(rider.step_x, 6, "Rider step_x must sync with wheelchair.")
		TEST_ASSERT_EQUAL(rider.step_y, 4, "Rider step_y must sync with wheelchair.")
		TEST_ASSERT_EQUAL(spy.count, 1, "dmrun_sync_attachments() must emit COMSIG_DMRUN_PIXEL_STEP on buckled rider (#330).")
		TEST_ASSERT_EQUAL(spy.last_old_sx, 0, "Signal must report previous rider step_x.")
		TEST_ASSERT_EQUAL(spy.last_old_sy, 0, "Signal must report previous rider step_y.")
		TEST_ASSERT_EQUAL(spy.last_new_sx, 6, "Signal must report new rider step_x.")
		TEST_ASSERT_EQUAL(spy.last_new_sy, 4, "Signal must report new rider step_y.")

		// Redundant sync with identical step_x/step_y must NOT emit a duplicate signal
		chair.dmrun_sync_attachments()
		TEST_ASSERT_EQUAL(spy.count, 1, "dmrun_sync_attachments() must not double-fire COMSIG_DMRUN_PIXEL_STEP when unchanged (#330).")

		// Intra-tile dmrun_apply_cell_step() on wheelchair must also emit COMSIG_DMRUN_PIXEL_STEP on rider
		TEST_ASSERT(chair.dmrun_apply_cell_step(10, 4), "Expected wheelchair intra-tile dmrun_apply_cell_step to succeed.")
		TEST_ASSERT_EQUAL(rider.step_x, 10, "Rider step_x must advance with wheelchair.")
		TEST_ASSERT_EQUAL(spy.count, 2, "Wheelchair dmrun_apply_cell_step() must emit COMSIG_DMRUN_PIXEL_STEP on rider (#330).")
		spy.UnregisterSignal(rider, COMSIG_DMRUN_PIXEL_STEP)
		qdel(spy)

		// 6. Real pixel-movement entry onto non-overlapping edge of elevated turf -> intra-tile step onto bed -> step off edge -> exit turf
		// Repeated cycles must never drift wheelchair.pixel_z negative!
		for(var/pass in 1 to 3)
			if(chair.loc != t_south)
				TEST_ASSERT(chair.Move(t_south), "Pass [pass]: wheelchair must return to t_south.")
			dmrun_set_cell_step(chair, 0, 14)
			chair.dmrun_sync_attachments()
			TEST_ASSERT_EQUAL(chair.pixel_z, 0, "Pass [pass]: wheelchair must start at pixel_z == 0 before crossing into t_bed.")

			// Cross north by +2px -> lands at t_bed (step_x = 0, step_y = -16)
			chair.dmrun_step_pixels(0, 2, update_direction = TRUE)
			TEST_ASSERT_EQUAL(chair.loc, t_bed, "Pass [pass]: wheelchair must cross onto t_bed.")
			TEST_ASSERT_EQUAL(rider.loc, t_bed, "Pass [pass]: rider must cross onto t_bed with wheelchair.")
			TEST_ASSERT_EQUAL(chair.step_y, -16, "Pass [pass]: wheelchair must land at south edge step_y == -16.")
			TEST_ASSERT_EQUAL(rider.step_y, -16, "Pass [pass]: rider must sync to south edge step_y == -16.")

			// Entry at south edge (0, -16) is outside the bed nav box -> must NOT elevate yet
			TEST_ASSERT(!HAS_TRAIT(rider, TRAIT_MOB_ELEVATED), "Pass [pass]: non-overlapping south edge entry must defer TRAIT_MOB_ELEVATED (#330).")
			TEST_ASSERT_EQUAL(chair.pixel_z, 0, "Pass [pass]: non-overlapping edge entry must keep wheelchair.pixel_z == 0 (#330).")

			// Pass 1: exit immediately without ever overlapping -> MUST NOT drift negative!
			if(pass == 1)
				chair.dmrun_step_pixels(0, -2, update_direction = TRUE)
				TEST_ASSERT_EQUAL(chair.loc, t_south, "Pass 1: wheelchair must exit back to t_south.")
				TEST_ASSERT_EQUAL(chair.pixel_z, 0, "Pass 1: exiting t_bed without ever overlapping must keep wheelchair.pixel_z == 0 (#330).")
				TEST_ASSERT_EQUAL(rider.pixel_z, rider.base_pixel_z, "Pass 1: rider pixel_z must remain at base.")
				continue

			// Step into bed center -> must elevate BOTH rider and wheelchair via COMSIG_DMRUN_PIXEL_STEP
			chair.dmrun_apply_cell_step(0, 0)
			TEST_ASSERT(HAS_TRAIT(rider, TRAIT_MOB_ELEVATED), "Pass [pass]: stepping wheelchair onto bed center must elevate rider (#330).")
			TEST_ASSERT_EQUAL(chair.pixel_z, expected_shift, "Pass [pass]: stepping wheelchair onto bed center must elevate wheelchair (#330).")
			TEST_ASSERT_EQUAL(rider.pixel_z, rider.base_pixel_z + expected_shift, "Pass [pass]: rider pixel_z must equal base + [expected_shift].")

			// Step back to non-overlapping south edge (de-elevates inside t_bed) then cross back to t_south (on_exited runs again)
			chair.dmrun_apply_cell_step(0, -16)
			TEST_ASSERT(!HAS_TRAIT(rider, TRAIT_MOB_ELEVATED), "Pass [pass]: stepping off bed inside t_bed must clear TRAIT_MOB_ELEVATED (#330).")
			TEST_ASSERT_EQUAL(chair.pixel_z, 0, "Pass [pass]: stepping off bed inside t_bed must lower wheelchair back to 0 (#330).")
			TEST_ASSERT_EQUAL(rider.pixel_z, rider.base_pixel_z, "Pass [pass]: stepping off bed inside t_bed must lower rider back to base.")
			chair.dmrun_step_pixels(0, -2, update_direction = TRUE)
			TEST_ASSERT_EQUAL(chair.loc, t_south, "Pass [pass]: wheelchair must step back to t_south.")
			TEST_ASSERT_EQUAL(chair.pixel_z, 0, "Pass [pass]: exiting t_bed after intra-tile de-elevation must keep wheelchair.pixel_z == 0 (#330).")
			TEST_ASSERT_EQUAL(rider.pixel_z, rider.base_pixel_z, "Pass [pass]: rider pixel_z must return to base_pixel_z.")
#endif

	// 7. Detach (bed qdel) while elevated returns both to 0, and Detach while un-elevated (TRAIT_IGNORE_ELEVATION) does not drift negative
#ifdef DMRUN
	if(dmrun_cell_movement_enabled())
		dmrun_set_cell_step(chair, 0, 0)
		chair.dmrun_sync_attachments()
#endif
	TEST_ASSERT(chair.Move(t_bed), "Wheelchair must move onto t_bed before bed qdel.")
	TEST_ASSERT_EQUAL(chair.pixel_z, expected_shift, "Wheelchair must be elevated before bed qdel.")
	qdel(test_bed)
	TEST_ASSERT_EQUAL(chair.pixel_z, 0, "Bed qdel (elevation_core Detach) must return wheelchair.pixel_z to 0 (#330).")
	TEST_ASSERT_EQUAL(rider.pixel_z, rider.base_pixel_z, "Bed qdel must return rider.pixel_z to base_pixel_z.")

	var/obj/structure/bed/second_bed = allocate(/obj/structure/bed, t_bed)
	TEST_ASSERT_EQUAL(chair.pixel_z, second_bed.elevation, "Spawning second bed under wheelchair must elevate wheelchair.")
	ADD_TRAIT(rider, TRAIT_IGNORE_ELEVATION, TRAIT_SOURCE_UNIT_TESTS)
	TEST_ASSERT_EQUAL(chair.pixel_z, 0, "Adding TRAIT_IGNORE_ELEVATION must lower wheelchair to 0.")
	qdel(second_bed)
	TEST_ASSERT_EQUAL(chair.pixel_z, 0, "Detaching elevation_core on un-elevated wheelchair must NOT subtract pixel_z (#330).")
	REMOVE_TRAIT(rider, TRAIT_IGNORE_ELEVATION, TRAIT_SOURCE_UNIT_TESTS)

	// 8. Deleting an elevated rider or elevated vehicle cleans up elevation_core tracking without leaking or drifting pixel_z
	var/obj/structure/bed/third_bed = allocate(/obj/structure/bed, t_bed)
	TEST_ASSERT_EQUAL(chair.pixel_z, third_bed.elevation, "Third bed must re-elevate wheelchair.")
	chair.unbuckle_mob(rider, force = TRUE)
	var/mob/living/carbon/human/consistent/ephemeral_rider = allocate(/mob/living/carbon/human/consistent, t_bed)
	TEST_ASSERT(chair.buckle_mob(ephemeral_rider, force = TRUE), "Ephemeral rider must buckle to wheelchair on t_bed.")
	TEST_ASSERT_EQUAL(chair.pixel_z, third_bed.elevation, "Wheelchair must elevate for ephemeral rider.")
	qdel(ephemeral_rider)
	TEST_ASSERT_EQUAL(chair.pixel_z, 0, "Deleting an elevated rider must cleanly lower wheelchair.pixel_z back to 0 (#330).")

	TEST_ASSERT(chair.buckle_mob(rider, force = TRUE), "Rider must buckle to wheelchair before vehicle qdel check.")
	TEST_ASSERT_EQUAL(chair.pixel_z, third_bed.elevation, "Wheelchair must elevate before qdel.")
	qdel(chair)
	TEST_ASSERT_EQUAL(rider.pixel_z, rider.base_pixel_z + third_bed.elevation, "Rider remaining on bed after wheelchair qdel stays elevated.")
	qdel(third_bed)
	TEST_ASSERT_EQUAL(rider.pixel_z, rider.base_pixel_z, "Rider must return to base_pixel_z after third bed qdel.")

/datum/unit_test/feedback_331_keep_together_atom_color

/datum/unit_test/feedback_331_keep_together_atom_color/Run()
	// 1. Human with native KEEP_TOGETHER
	var/mob/living/carbon/human/consistent/human = allocate(/mob/living/carbon/human/consistent)
	TEST_ASSERT(human.appearance_flags & KEEP_TOGETHER, "Humans must start with native KEEP_TOGETHER.")
	TEST_ASSERT(!HAS_TRAIT(human, TRAIT_KEEP_TOGETHER), "Humans must not start with TRAIT_KEEP_TOGETHER.")

	// Removing an un-added source must NOT strip native KEEP_TOGETHER
	REMOVE_KEEP_TOGETHER(human, "unused_source")
	TEST_ASSERT(human.appearance_flags & KEEP_TOGETHER, "REMOVE_KEEP_TOGETHER with an unused source must preserve native KEEP_TOGETHER (#331).")
	TEST_ASSERT(!HAS_TRAIT(human, TRAIT_KEEP_TOGETHER), "Unused REMOVE_KEEP_TOGETHER must leave TRAIT_KEEP_TOGETHER unset.")

	// Direct update_atom_colour() with no colors must preserve native KEEP_TOGETHER
	human.update_atom_colour()
	TEST_ASSERT(human.appearance_flags & KEEP_TOGETHER, "update_atom_colour() with no colors must preserve native KEEP_TOGETHER (#331).")

	// Repeated add_atom_colour / remove_atom_colour cycles (matching electrocution_animation) must preserve native KEEP_TOGETHER
	for(var/cycle in 1 to 3)
		human.add_atom_colour(COLOR_BLACK, TEMPORARY_COLOUR_PRIORITY)
		TEST_ASSERT(human.appearance_flags & KEEP_TOGETHER, "Cycle [cycle]: human must keep KEEP_TOGETHER while colored (#331).")
		TEST_ASSERT(HAS_TRAIT_FROM(human, TRAIT_KEEP_TOGETHER, ATOM_COLOR_TRAIT), "Cycle [cycle]: ATOM_COLOR_TRAIT must be active while colored.")
		TEST_ASSERT(HAS_TRAIT_FROM(human, TRAIT_KEEP_TOGETHER, KEEP_TOGETHER_ORIGINAL), "Cycle [cycle]: KEEP_TOGETHER_ORIGINAL must be preserved while colored (#331).")

		// Overlapping priority color + removal of one priority must keep KEEP_TOGETHER intact
		human.add_atom_colour(COLOR_BLUE, FIXED_COLOUR_PRIORITY)
		human.remove_atom_colour(FIXED_COLOUR_PRIORITY, COLOR_BLUE)
		TEST_ASSERT(human.appearance_flags & KEEP_TOGETHER, "Cycle [cycle]: removing secondary color must keep KEEP_TOGETHER (#331).")
		TEST_ASSERT(HAS_TRAIT_FROM(human, TRAIT_KEEP_TOGETHER, KEEP_TOGETHER_ORIGINAL), "Cycle [cycle]: KEEP_TOGETHER_ORIGINAL must remain tracked while primary color active.")

		human.remove_atom_colour(TEMPORARY_COLOUR_PRIORITY, COLOR_BLACK)
		TEST_ASSERT(human.appearance_flags & KEEP_TOGETHER, "Cycle [cycle]: removing last atom color must preserve human native KEEP_TOGETHER (#331).")
		TEST_ASSERT(!HAS_TRAIT(human, TRAIT_KEEP_TOGETHER), "Cycle [cycle]: TRAIT_KEEP_TOGETHER must be cleanly cleared after color removal (#331).")

	// Color filter variant must also preserve native KEEP_TOGETHER
	var/list/filter_color = color_matrix_filter(list(1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1), FILTER_COLOR_RGB)
	human.add_atom_colour(filter_color, TEMPORARY_COLOUR_PRIORITY)
	TEST_ASSERT(human.appearance_flags & KEEP_TOGETHER, "Human must keep KEEP_TOGETHER with color filter (#331).")
	human.remove_atom_colour(TEMPORARY_COLOUR_PRIORITY, filter_color["color"])
	TEST_ASSERT(human.appearance_flags & KEEP_TOGETHER, "Removing color filter must preserve human native KEEP_TOGETHER (#331).")
	TEST_ASSERT(!HAS_TRAIT(human, TRAIT_KEEP_TOGETHER), "TRAIT_KEEP_TOGETHER must be cleared after removing color filter.")

	// 2. Atom WITHOUT native KEEP_TOGETHER
	var/obj/item/crowbar/item = allocate(/obj/item/crowbar)
	TEST_ASSERT(!(item.appearance_flags & KEEP_TOGETHER), "Expected /obj/item/crowbar to lack native KEEP_TOGETHER.")

	REMOVE_KEEP_TOGETHER(item, "unused_source")
	TEST_ASSERT(!(item.appearance_flags & KEEP_TOGETHER), "Unused REMOVE_KEEP_TOGETHER on non-KEEP_TOGETHER atom must stay unset.")

	item.add_atom_colour(COLOR_BLACK, TEMPORARY_COLOUR_PRIORITY)
	TEST_ASSERT(item.appearance_flags & KEEP_TOGETHER, "Non-native atom must gain KEEP_TOGETHER while colored.")
	TEST_ASSERT(HAS_TRAIT_FROM(item, TRAIT_KEEP_TOGETHER, ATOM_COLOR_TRAIT), "Non-native atom must track ATOM_COLOR_TRAIT while colored.")
	TEST_ASSERT(!HAS_TRAIT_FROM(item, TRAIT_KEEP_TOGETHER, KEEP_TOGETHER_ORIGINAL), "Non-native atom must NOT record KEEP_TOGETHER_ORIGINAL.")

	// Removing an unrelated source while ATOM_COLOR_TRAIT is active must not strip KEEP_TOGETHER
	REMOVE_KEEP_TOGETHER(item, "unused_source")
	TEST_ASSERT(item.appearance_flags & KEEP_TOGETHER, "Unused REMOVE_KEEP_TOGETHER must not strip active ATOM_COLOR_TRAIT KEEP_TOGETHER (#331).")

	item.remove_atom_colour(TEMPORARY_COLOUR_PRIORITY, COLOR_BLACK)
	TEST_ASSERT(!(item.appearance_flags & KEEP_TOGETHER), "Non-native atom must cleanly lose KEEP_TOGETHER when color is removed (#331).")
	TEST_ASSERT(!HAS_TRAIT(item, TRAIT_KEEP_TOGETHER), "Non-native atom must have no lingering TRAIT_KEEP_TOGETHER after color removal.")
