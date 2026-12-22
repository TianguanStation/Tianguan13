/datum/unit_test/feedback_263_windoor_hit_offset/Run()
	var/turf/base_turf = run_loc_floor_bottom_left
	var/mob/living/carbon/human/consistent/attacker = allocate(/mob/living/carbon/human/consistent, base_turf)
	var/obj/item/crowbar/weapon = allocate(/obj/item/crowbar, attacker)
	var/obj/machinery/door/window/instant/north_door = allocate(/obj/machinery/door/window/instant, base_turf)
	north_door.setDir(NORTH)
	var/obj/machinery/door/window/instant/south_door = allocate(/obj/machinery/door/window/instant, base_turf)
	south_door.setDir(SOUTH)
	var/obj/machinery/door/window/instant/east_door = allocate(/obj/machinery/door/window/instant, base_turf)
	east_door.setDir(EAST)
	var/obj/machinery/door/window/instant/west_door = allocate(/obj/machinery/door/window/instant, base_turf)
	west_door.setDir(WEST)
	var/obj/structure/window/fulltile/full_win = allocate(/obj/structure/window/fulltile, base_turf)

	var/list/n_off = border_attack_visual_offset(north_door)
	var/list/s_off = border_attack_visual_offset(south_door)
	var/list/e_off = border_attack_visual_offset(east_door)
	var/list/w_off = border_attack_visual_offset(west_door)
	TEST_ASSERT(islist(n_off) && n_off[1] == 0 && n_off[2] == 13, "NORTH windoor border offset should be (0, 13).")
	TEST_ASSERT(islist(s_off) && s_off[1] == 0 && s_off[2] == -13, "SOUTH windoor border offset should be (0, -13).")
	TEST_ASSERT(islist(e_off) && e_off[1] == 13 && e_off[2] == 0, "EAST windoor border offset should be (13, 0).")
	TEST_ASSERT(islist(w_off) && w_off[1] == -13 && w_off[2] == 0, "WEST windoor border offset should be (-13, 0).")
	TEST_ASSERT_NULL(border_attack_visual_offset(full_win), "Fulltile windows must not apply directional border offsets.")

	// Unarmed visual impact effect must spawn on the glass border pane (pixel_z == 13), not tile center (0).
	attacker.do_item_attack_animation(north_door, ATTACK_EFFECT_PUNCH)
	var/atom/movable/flick_visual/punch_vis
	for(var/atom/movable/flick_visual/V in north_door.vis_contents)
		punch_vis = V
	TEST_ASSERT_NOTNULL(punch_vis, "Expected a flick_visual in north_door.vis_contents after punch animation.")
	TEST_ASSERT_EQUAL(punch_vis.pixel_z, 13, "Punch impact effect on NORTH windoor must be offset onto the north border pane.")

	// Weapon animation must also inherit the border pane pixel_z offset.
	weapon.animate_attack(attacker, north_door, ATTACK_ANIMATION_BLUNT)
	var/atom/movable/flick_visual/weapon_vis
	for(var/atom/movable/flick_visual/V in north_door.vis_contents)
		if(V != punch_vis)
			weapon_vis = V
	TEST_ASSERT_NOTNULL(weapon_vis, "Expected a weapon flick_visual in north_door.vis_contents.")
	TEST_ASSERT_EQUAL(weapon_vis.pixel_z, 13, "Weapon impact effect on NORTH windoor must be offset onto the north border pane.")

#ifdef DMRUN
	if(dmrun_cell_movement_enabled())
		// Standing on the same turf right against the NORTH glass pane (step_y = +8, pane at +13):
		// attack vector and lunge must point NORTH toward the glass, never backwards SOUTH toward tile center.
		dmrun_set_cell_step(attacker, 5, 8)
		var/list/px_off = dmrun_attack_border_offset(attacker, north_door)
		TEST_ASSERT(islist(px_off) && px_off[1] == 5 && px_off[2] == 13, "Pixel border offset should clamp tangent to attacker (+5) and place normal at +13.")
		var/list/lunge = attacker.dmrun_attack_anim_offset(north_door)
		TEST_ASSERT(islist(lunge) && lunge[2] > 0, "Same-turf melee lunge toward NORTH windoor from step_y=+8 must lunge NORTH.")
		var/list/vec = weapon.dmrun_attack_anim_vector(attacker, north_door)
		TEST_ASSERT(islist(vec) && (vec[1] & NORTH), "Same-turf weapon vector toward NORTH windoor from step_y=+8 must point NORTH.")

		// Standing on the north turf right outside the NORTH glass pane: vector must point SOUTH into the pane.
		var/turf/north_turf = get_step(base_turf, NORTH)
		attacker.forceMove(north_turf)
		dmrun_set_cell_step(attacker, 0, -10)
		var/list/outside_vec = weapon.dmrun_attack_anim_vector(attacker, north_door)
		TEST_ASSERT(islist(outside_vec) && (outside_vec[1] & SOUTH), "Outside-turf weapon vector toward NORTH windoor must point SOUTH into the glass pane.")
#endif

/datum/unit_test/feedback_263_drift_transition/Run()
	var/turf/origin = run_loc_floor_bottom_left
	var/list/saved_types = list()
	// Build an isolated 5x5 block of open space inside the test room (without touching corner landmarks).
	for(var/dx in 1 to 5)
		for(var/dy in 1 to 5)
			var/turf/T = locate(origin.x + dx, origin.y + dy, origin.z)
			if(!T || T == run_loc_floor_bottom_left || T == run_loc_floor_top_right)
				continue
			saved_types[T] = T.type
			T.ChangeTurf(/turf/open/space)
			for(var/atom/movable/AM in T)
				if(!QDELETED(AM) && !istype(AM, /obj/effect/landmark))
					qdel(AM)

	var/turf/grav_turf = locate(origin.x + 2, origin.y + 2, origin.z)
	grav_turf.ChangeTurf(/turf/open/floor/iron)
	grav_turf.AddElement(/datum/element/forced_gravity, 1)

	var/mob/living/carbon/human/consistent/walker = allocate(/mob/living/carbon/human/consistent, grav_turf)
	walker.refresh_gravity()
	TEST_ASSERT(walker.has_gravity(), "Walker should start on a gravity turf.")

	// 1. Redundant set_glide_size() with unchanged glide_size must never stall drift_handler.
	var/turf/space_east = locate(origin.x + 3, origin.y + 2, origin.z)
	walker.forceMove(space_east)
	walker.newtonian_move(dir2angle(EAST))
	TEST_ASSERT_NOTNULL(walker.drift_handler, "newtonian_move on isolated space must create drift_handler.")
	var/initial_timer = walker.drift_handler.drifting_loop.timer
	walker.set_glide_size(walker.glide_size)
	TEST_ASSERT(!walker.drift_handler.delayed, "Redundant set_glide_size(parent.glide_size) must not mark drift_handler delayed.")
	TEST_ASSERT_EQUAL(walker.drift_handler.drifting_loop.timer, initial_timer, "Redundant set_glide_size() must not push drifting_loop.timer back.")
	QDEL_NULL(walker.drift_handler)

	// 2. TRAIT_NEGATES_GRAVITY (e.g. magboots) stepping from floor onto space must remove TRAIT_IGNORING_GRAVITY
	// BEFORE newtonian_move() so the mob immediately starts drifting instead of stalling.
	walker.forceMove(grav_turf)
	ADD_TRAIT(walker, TRAIT_NEGATES_GRAVITY, TRAIT_SOURCE_UNIT_TESTS)
	ADD_TRAIT(walker, TRAIT_IGNORING_GRAVITY, IGNORING_GRAVITY_NEGATION)
	walker.Move(space_east, EAST)
	TEST_ASSERT(!HAS_TRAIT_FROM(walker, TRAIT_IGNORING_GRAVITY, IGNORING_GRAVITY_NEGATION), "Stepping onto space must clear IGNORING_GRAVITY_NEGATION.")
	TEST_ASSERT_NOTNULL(walker.drift_handler, "Mob with TRAIT_NEGATES_GRAVITY stepping onto space must initiate drift instead of stalling.")
	REMOVE_TRAIT(walker, TRAIT_NEGATES_GRAVITY, TRAIT_SOURCE_UNIT_TESTS)
	QDEL_NULL(walker.drift_handler)

#ifdef DMRUN
	if(dmrun_cell_movement_enabled())
		// 3. Diagonal pixel step from gravity floor into open space must start drifting on the next tick
		// (no ~1s pause) and preserve the true 45-degree NORTHEAST heading rather than axis-splitting.
		walker.forceMove(grav_turf)
		dmrun_set_cell_step(walker, 14, 14)
		var/list/step_res = walker.dmrun_client_pixel_step(NORTHEAST, FLOOR(1.5 * sqrt(2), world.tick_lag), 1.5)
		TEST_ASSERT_NOTNULL(step_res, "Diagonal pixel step from gravity into space should succeed.")
		TEST_ASSERT_NOTNULL(walker.drift_handler, "Pixel transition into open space must immediately create drift_handler.")
		TEST_ASSERT(walker.drift_handler.drifting_loop.timer <= world.time + world.tick_lag, "Pixel drift must fire on the next tick without stalling.")
		TEST_ASSERT(!walker.drift_handler.delayed, "Pixel drift transition must not be marked delayed.")
		TEST_ASSERT(abs(walker.drift_handler.drifting_loop.angle - 45) <= 5, "Diagonal NORTHEAST transition must drift near 45 degrees (got [walker.drift_handler.drifting_loop.angle]).")
		QDEL_NULL(walker.drift_handler)

		// 4. Intra-tile exit past 56px wall handhold reach must immediately start drifting in the moved direction.
		var/turf/wall_turf = locate(origin.x + 1, origin.y + 2, origin.z)
		wall_turf.ChangeTurf(/turf/closed/wall)
		var/turf/far_space = locate(origin.x + 3, origin.y + 2, origin.z)
		walker.forceMove(far_space)
		dmrun_set_cell_step(walker, -12, 0) // 52px from wall center -> within 56px handhold reach
		TEST_ASSERT(walker.Process_Spacemove(EAST), "Walker at 52px from wall should still have a handhold.")
		var/list/intra_res = walker.dmrun_client_pixel_step(EAST, 1.0, 1.0) // steps intra-tile +16px -> 68px from wall (> 56px)
		TEST_ASSERT_NOTNULL(intra_res, "Intra-tile step leaving wall reach should succeed.")
		TEST_ASSERT_EQUAL(walker.loc, far_space, "Test step should stay intra-tile on far_space.")
		TEST_ASSERT_NOTNULL(walker.drift_handler, "Leaving wall handhold reach intra-tile must immediately initiate drift_handler.")
		TEST_ASSERT_EQUAL(round(walker.drift_handler.drifting_loop.angle, 1), 90, "Intra-tile EAST exit must drift EAST (90 degrees).")
		TEST_ASSERT(walker.drift_handler.drifting_loop.timer <= world.time + world.tick_lag, "Intra-tile drift must fire on the next tick without stalling.")
		QDEL_NULL(walker.drift_handler)

		// 5. Doorway corner-nudge crossing into zero-G must drift in the intended forward direction (NORTH = 0),
		// never 90 degrees sideways in the perpendicular nudge direction.
		wall_turf.ChangeTurf(/turf/open/space)
		var/turf/corner_wall = locate(origin.x + 3, origin.y + 3, origin.z)
		corner_wall.ChangeTurf(/turf/closed/wall)
		walker.forceMove(grav_turf)
		dmrun_set_cell_step(walker, 10, 14) // grazing corner_wall on the east while heading NORTH into open space
		var/list/nudge_res = walker.dmrun_client_pixel_step(NORTH, 1.0, 1.0)
		TEST_ASSERT_NOTNULL(nudge_res, "Corner-nudged NORTH step into space should succeed.")
		if(walker.drift_handler)
			TEST_ASSERT(abs(closer_angle_difference(walker.drift_handler.drifting_loop.angle, 0)) <= 5, "Corner-nudged NORTH transition into zero-G must drift NORTH, not sideways (got [walker.drift_handler.drifting_loop.angle]).")
			QDEL_NULL(walker.drift_handler)
#endif

	grav_turf.RemoveElement(/datum/element/forced_gravity, 1)
	for(var/turf/T in saved_types)
		T.ChangeTurf(saved_types[T])

#ifdef DMRUN
/datum/unit_test/feedback_263_diagonal_speed/Run()
	if(!dmrun_cell_movement_enabled())
		return
	var/turf/origin = run_loc_floor_bottom_left
	var/mob/living/carbon/human/consistent/card_mob = allocate(/mob/living/carbon/human/consistent, origin)
	var/mob/living/carbon/human/consistent/diag_mob = allocate(/mob/living/carbon/human/consistent, origin)

	for(var/slowdown in list(1.0, 1.3, 1.5, 1.7, 2.0))
		card_mob.forceMove(origin)
		diag_mob.forceMove(origin)
		dmrun_set_cell_step(card_mob, 0, 0)
		dmrun_set_cell_step(diag_mob, 0, 0)
		card_mob.dmrun_pixel_accum = 0
		diag_mob.dmrun_pixel_accum = 0
		var/card_start_x = dmrun_pixel_x(card_mob)
		var/card_start_y = dmrun_pixel_y(card_mob)
		var/diag_start_x = dmrun_pixel_x(diag_mob)
		var/diag_start_y = dmrun_pixel_y(diag_mob)
		var/floored_diag = FLOOR(slowdown * sqrt(2), world.tick_lag)

		for(var/tick in 1 to 7)
			card_mob.dmrun_client_pixel_step(EAST, slowdown, slowdown)
			diag_mob.dmrun_client_pixel_step(NORTHEAST, floored_diag, slowdown)

		var/card_dx = dmrun_pixel_x(card_mob) - card_start_x
		var/card_dy = dmrun_pixel_y(card_mob) - card_start_y
		var/diag_dx = dmrun_pixel_x(diag_mob) - diag_start_x
		var/diag_dy = dmrun_pixel_y(diag_mob) - diag_start_y
		var/card_dist = sqrt(card_dx * card_dx + card_dy * card_dy)
		var/diag_dist = sqrt(diag_dx * diag_dx + diag_dy * diag_dy)
		TEST_ASSERT(card_dist > 0 && diag_dist > 0, "Both cardinal and diagonal movement must make progress at slowdown=[slowdown].")
		TEST_ASSERT(abs(diag_dist - card_dist) <= 2.5, "Diagonal speed must equal cardinal speed at slowdown=[slowdown] (card=[card_dist]px vs diag=[diag_dist]px).")
#endif
