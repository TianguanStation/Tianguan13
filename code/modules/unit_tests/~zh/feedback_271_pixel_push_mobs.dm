#ifdef DMRUN
/datum/unit_test/feedback_271_pixel_push_mobs/Run()
	var/turf/start = locate(run_loc_floor_bottom_left.x + 2, run_loc_floor_bottom_left.y + 4, run_loc_floor_bottom_left.z)
	var/turf/east1 = locate(start.x + 1, start.y, start.z)
	var/turf/east2 = locate(start.x + 2, start.y, start.z)
	TEST_ASSERT_NOTNULL(start, "Expected valid start turf.")
	TEST_ASSERT_NOTNULL(east1, "Expected valid east1 turf.")
	TEST_ASSERT_NOTNULL(east2, "Expected valid east2 turf.")

	var/mob/living/carbon/human/consistent/pusher = allocate(/mob/living/carbon/human/consistent, start)

	// 1. A normal human must be able to push a 64x64 raptor on the floor (natural sprite size must not block push).
	var/mob/living/basic/raptor/raptor = allocate(/mob/living/basic/raptor, east1)
	var/raptor_px_before = dmrun_pixel_x(raptor)
	pusher.combat_mode = TRUE
	pusher.dmrun_active_step_dx = 8
	pusher.dmrun_active_step_dy = 0
	var/raptor_pushed = pusher.PushAM(raptor, pusher.move_force)
	pusher.dmrun_active_step_dx = 0
	TEST_ASSERT(raptor_pushed, "Human must be able to push a 64x64 raptor in pixel mode (#271).")
	TEST_ASSERT(dmrun_pixel_x(raptor) > raptor_px_before, "Pushed raptor must advance eastward in pixel coordinates.")
	qdel(raptor)

	// 2. A normal human must be able to push a monkey buckled to an unanchored office chair in help intent,
	// moving both the office chair and the monkey together in lockstep.
	pusher.forceMove(start)
	pusher.combat_mode = FALSE
	var/obj/structure/chair/office/chair = allocate(/obj/structure/chair/office, east1)
	var/mob/living/carbon/human/species/monkey/monkey = allocate(/mob/living/carbon/human/species/monkey, east1)
	TEST_ASSERT(chair.buckle_mob(monkey, force = TRUE), "Monkey should buckle onto office chair.")
	var/chair_px_before = dmrun_pixel_x(chair)
	var/monkey_px_before = dmrun_pixel_x(monkey)
	pusher.dmrun_active_step_dx = 8
	pusher.dmrun_active_step_dy = 0
	var/chair_pushed = pusher.PushAM(monkey, pusher.move_force)
	pusher.dmrun_active_step_dx = 0
	TEST_ASSERT(chair_pushed, "Human must be able to push a monkey buckled to an unanchored office chair (#271).")
	TEST_ASSERT(dmrun_pixel_x(chair) > chair_px_before, "Office chair must advance eastward when its buckled monkey is pushed.")
	TEST_ASSERT_EQUAL(dmrun_pixel_x(monkey), dmrun_pixel_x(chair), "Buckled monkey must remain pixel-aligned with the pushed office chair.")
	TEST_ASSERT(dmrun_pixel_x(monkey) > monkey_px_before, "Buckled monkey must move eastward with the office chair.")
	chair.unbuckle_mob(monkey, force = TRUE)
	qdel(chair)

	// 3. Pushing a monkey buckled to an anchored chair must remain blocked.
	pusher.forceMove(start)
	var/obj/structure/chair/anchored_chair = allocate(/obj/structure/chair, east1)
	TEST_ASSERT(anchored_chair.anchored, "Standard chair should be anchored.")
	TEST_ASSERT(anchored_chair.buckle_mob(monkey, force = TRUE), "Monkey should buckle onto anchored chair.")
	var/anchored_px_before = dmrun_pixel_x(anchored_chair)
	pusher.dmrun_active_step_dx = 8
	pusher.dmrun_active_step_dy = 0
	var/anchored_pushed = pusher.PushAM(monkey, pusher.move_force)
	pusher.dmrun_active_step_dx = 0
	TEST_ASSERT(!anchored_pushed, "Pushing a mob buckled to an anchored chair must fail.")
	TEST_ASSERT_EQUAL(dmrun_pixel_x(anchored_chair), anchored_px_before, "Anchored chair must not move when buckled mob is pushed.")
	anchored_chair.unbuckle_mob(monkey, force = TRUE)
	qdel(anchored_chair)
	qdel(monkey)

	// 4. Truly oversized / giant-resized living mobs must still resist being pushed by a normal-sized human.
	var/mob/living/carbon/human/consistent/giant = allocate(/mob/living/carbon/human/consistent, east1)
	ADD_TRAIT(giant, TRAIT_OVERSIZED, "unit_test")
	TEST_ASSERT_NULL(pusher.dmrun_scale_push_force(giant, pusher.move_force), "TRAIT_OVERSIZED mob must still block normal human push.")
	qdel(giant)

	// 5. SolFed autolathe equipment icon must be registered under the exact icon_state name "autolathe".
	var/datum/asset/spritesheet_batched/mecha_equipment/sheet = get_asset_datum(/datum/asset/spritesheet_batched/mecha_equipment)
	if(!sheet.fully_generated)
		sheet.register()
	TEST_ASSERT("roundstartarmor" in sheet.sprites, "TianGuan13 mecha_equipment spritesheet must include roundstartarmor.")
	TEST_ASSERT("autolathe" in sheet.sprites, "TianGuan13 mecha_equipment spritesheet must include autolathe for fob_3d_printer.")
#endif
