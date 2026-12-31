/// Regression unit tests for Feedback Center #358 and #359:
/// - #358: Fulltile windows (reinforced, reinforced plasma, glass, etc.) must NOT attach
///   /datum/element/simple_rotation, so Alt+Left-Click does not fail with "needs unscrewing"
///   and instead passes through to open the tile loot panel for pipes/grilles underneath,
///   while directional windows keep normal Alt-Click rotation. Also verifies tabletop food
///   processors receive their +8px pixel_z offset automatically via check_on_table().
/// - #359: Active gateways must teleport mobs walking in, crates pushed in, and items thrown
///   into the front opening (dir), must NOT teleport from side pillars / rear / inactive state,
///   must handle fragile/deleted thrown items safely without runtimes, and must clean up their
///   portal bumper in Destroy().

/datum/unit_test/feedback_358_fulltile_window_alt_click

/datum/unit_test/feedback_358_fulltile_window_alt_click/Run()
	var/turf/mob_turf = run_loc_floor_bottom_left
	var/turf/win_turf = get_step(mob_turf, EAST)
	TEST_ASSERT_NOTNULL(win_turf, "Expected adjacent test turf east of run_loc_floor_bottom_left")

	var/mob/living/carbon/human/consistent/tester = allocate(/mob/living/carbon/human/consistent, mob_turf)

	// 1. Fulltile windows (anchored & unanchored) must NOT swallow COMSIG_CLICK_ALT / COMSIG_CLICK_ALT_SECONDARY.
	var/list/fulltile_types = list(
		/obj/structure/window/fulltile,
		/obj/structure/window/fulltile/unanchored,
		/obj/structure/window/reinforced/fulltile,
		/obj/structure/window/reinforced/fulltile/unanchored,
		/obj/structure/window/reinforced/plasma/fulltile,
		/obj/structure/window/reinforced/plasma/fulltile/unanchored,
	)
	for(var/win_type in fulltile_types)
		var/obj/structure/window/full_win = allocate(win_type, win_turf)
		TEST_ASSERT(full_win.fulltile, "[win_type] should have fulltile = TRUE")
		TEST_ASSERT_NULL(LAZYACCESS(full_win._listen_lookup, COMSIG_CLICK_ALT), "[win_type] must not register COMSIG_CLICK_ALT (fb-358)")
		TEST_ASSERT_NULL(LAZYACCESS(full_win._listen_lookup, COMSIG_CLICK_ALT_SECONDARY), "[win_type] must not register COMSIG_CLICK_ALT_SECONDARY (fb-358)")
		var/alt_res = SEND_SIGNAL(full_win, COMSIG_CLICK_ALT, tester)
		TEST_ASSERT(!(alt_res & CLICK_ACTION_ANY), "[win_type] COMSIG_CLICK_ALT must not return CLICK_ACTION_ANY so Alt+Click opens the loot panel (got [alt_res]) (fb-358)")
		var/alt_sec_res = SEND_SIGNAL(full_win, COMSIG_CLICK_ALT_SECONDARY, tester)
		TEST_ASSERT(!(alt_sec_res & CLICK_ACTION_ANY), "[win_type] COMSIG_CLICK_ALT_SECONDARY must not return CLICK_ACTION_ANY (got [alt_sec_res]) (fb-358)")
		TEST_ASSERT_EQUAL(full_win.click_alt(tester), NONE, "[win_type] click_alt() should return NONE (fb-358)")
		qdel(full_win)

	// 2. Directional windows MUST still attach simple_rotation and rotate when unanchored.
	var/list/dir_types = list(
		/obj/structure/window/unanchored,
		/obj/structure/window/reinforced/unanchored,
		/obj/structure/window/reinforced/plasma/unanchored,
	)
	for(var/dir_win_type in dir_types)
		var/obj/structure/window/dir_win = allocate(dir_win_type, win_turf, SOUTH)
		TEST_ASSERT(!dir_win.fulltile, "[dir_win_type] should have fulltile = FALSE")
		TEST_ASSERT(dir_win.flags_1 & ON_BORDER_1, "[dir_win_type] should have ON_BORDER_1")
		var/dir_alt_res = SEND_SIGNAL(dir_win, COMSIG_CLICK_ALT, tester)
		TEST_ASSERT(dir_alt_res & CLICK_ACTION_SUCCESS, "[dir_win_type] COMSIG_CLICK_ALT should trigger simple_rotation (fb-358)")
		TEST_ASSERT_EQUAL(dir_win.dir, EAST, "[dir_win_type] Alt+Left-Click should rotate counterclockwise from SOUTH to EAST (fb-358)")
		var/dir_alt_sec_res = SEND_SIGNAL(dir_win, COMSIG_CLICK_ALT_SECONDARY, tester)
		TEST_ASSERT(dir_alt_sec_res & CLICK_ACTION_SUCCESS, "[dir_win_type] COMSIG_CLICK_ALT_SECONDARY should trigger simple_rotation (fb-358)")
		TEST_ASSERT_EQUAL(dir_win.dir, SOUTH, "[dir_win_type] Alt+Right-Click should rotate clockwise from EAST back to SOUTH (fb-358)")
		qdel(dir_win)

	// 3. Anchored directional window still swallows Alt+Click via simple_rotation (cannot rotate while anchored).
	var/obj/structure/window/reinforced/anchored_dir_win = allocate(/obj/structure/window/reinforced, win_turf, SOUTH)
	TEST_ASSERT(anchored_dir_win.anchored, "Anchored directional reinforced window should start anchored")
	TEST_ASSERT(SEND_SIGNAL(anchored_dir_win, COMSIG_CLICK_ALT, tester) & CLICK_ACTION_SUCCESS, "Anchored directional window should still have simple_rotation attached")
	TEST_ASSERT_EQUAL(anchored_dir_win.dir, SOUTH, "Anchored directional window must not rotate while anchored")
	qdel(anchored_dir_win)

	// 4. Charlie Station food processor (#477): /obj/machinery/processor on a table gets pixel_z = 8 automatically.
	var/obj/structure/table/tbl = allocate(/obj/structure/table, win_turf)
	var/obj/machinery/processor/proc_machine = allocate(/obj/machinery/processor, win_turf)
	TEST_ASSERT_EQUAL(proc_machine.anchored_tabletop_offset, 8, "Food processor should have anchored_tabletop_offset = 8")
	TEST_ASSERT_EQUAL(proc_machine.pixel_z, 8, "Food processor on a table should automatically set pixel_z = 8 via check_on_table()")
	TEST_ASSERT_EQUAL(proc_machine.pixel_y, 0, "Food processor default pixel_y should be 0 so it does not double-offset into north windows")
	qdel(proc_machine)
	qdel(tbl)


/datum/unit_test/feedback_359_gateway_entry
	normal_floor_required = TRUE

/datum/unit_test/feedback_359_gateway_entry/proc/advance_throw(atom/movable/thrown, max_ticks = 30)
	for(var/i in 1 to max_ticks)
		if(QDELETED(thrown) || !thrown.throwing)
			return TRUE
		var/datum/thrownthing/tt = thrown.throwing
		tt.last_move = world.time - world.tick_lag
		tt.tick()
	return QDELETED(thrown) || !thrown.throwing

/datum/unit_test/feedback_359_gateway_entry/Run()
	var/turf/bl = run_loc_floor_bottom_left
	var/bz = bl.z
	var/gw_x = bl.x + 2
	var/gw_y = bl.y + 2
	var/turf/gw_turf = locate(gw_x, gw_y, bz)
	var/turf/front_turf = locate(gw_x, gw_y - 1, bz)
	var/turf/front_far_turf = locate(gw_x, gw_y - 2, bz)
	var/turf/west_front_turf = locate(gw_x - 1, gw_y - 1, bz)
	var/turf/west_far_turf = locate(gw_x - 1, gw_y - 2, bz)
	var/turf/east_front_turf = locate(gw_x + 1, gw_y - 1, bz)
	var/turf/back_turf = locate(gw_x, gw_y + 2, bz)
	var/turf/dest_turf = locate(min(world.maxx - 2, gw_x + 6), min(world.maxy - 2, gw_y + 6), bz)
	dest_turf.ChangeTurf(/turf/open/floor/iron)

	TEST_ASSERT_NOTNULL(gw_turf, "Expected valid gateway turf")
	TEST_ASSERT_NOTNULL(dest_turf, "Expected valid destination turf")
	TEST_ASSERT(get_dist(gw_turf, dest_turf) >= 4, "Destination turf should be separated from gateway turf")

	var/obj/machinery/gateway/gw = allocate(/obj/machinery/gateway, gw_turf)
	if(!gw.powered())
		gw.update_use_power(NO_POWER_USE)
	gw.setDir(SOUTH)

	var/datum/gateway_destination/point/dest = new
	dest.name = "Unit Test Destination"
	dest.target_turfs = list(dest_turf)

	gw.activate(dest)
	TEST_ASSERT(gw.transport_active, "Gateway should be transport_active after activate()")
	TEST_ASSERT_NOTNULL(gw.portal, "Active gateway should have a portal bumper")
	TEST_ASSERT(gw.portal.layer > gw.layer, "Gateway portal bumper layer ([gw.portal.layer]) must exceed gateway layer ([gw.layer]) (fb-359)")

	// 1. Walking mob entering from the front (SOUTH -> NORTH) must teleport (both pixel & tile paths).
	var/mob/living/carbon/human/consistent/walker = allocate(/mob/living/carbon/human/consistent, front_turf)
#ifdef DMRUN
	if(dmrun_cell_movement_enabled())
		dmrun_set_cell_step(walker, 0, 0)
		for(var/i in 1 to 8)
			if(walker.loc == dest_turf)
				break
			walker.dmrun_step_pixels(0, 8)
		TEST_ASSERT_EQUAL(walker.loc, dest_turf, "Walking mob approaching active gateway front under DMRun pixel movement must teleport (fb-359)")
#endif
	// Also test direct tile Move() -> /turf/Enter path.
	walker.forceMove(front_turf)
	walker.Move(gw_turf, NORTH)
	TEST_ASSERT_EQUAL(walker.loc, dest_turf, "Mob stepping into active gateway via tile Move() must teleport (fb-359)")
	qdel(walker)

	// 2. Pushed crate pushed from the front (SOUTH -> NORTH) must teleport without catapulting the pusher.
	var/obj/structure/closet/crate/crate = allocate(/obj/structure/closet/crate, front_turf)
	var/mob/living/carbon/human/consistent/pusher = allocate(/mob/living/carbon/human/consistent, front_far_turf)
#ifdef DMRUN
	if(dmrun_cell_movement_enabled())
		dmrun_set_cell_step(crate, 0, 0)
		dmrun_set_cell_step(pusher, 0, 0)
		for(var/i in 1 to 14)
			if(crate.loc == dest_turf)
				break
			pusher.dmrun_step_pixels(0, 8)
		TEST_ASSERT_EQUAL(crate.loc, dest_turf, "Crate pushed into active gateway front under DMRun pixel movement must teleport (fb-359)")
		TEST_ASSERT_NOTEQUAL(pusher.loc, dest_turf, "Pusher pushing a crate into a same-Z gateway must not catapult to the destination turf")
#endif
	crate.forceMove(front_turf)
	crate.Move(gw_turf, NORTH)
	TEST_ASSERT_EQUAL(crate.loc, dest_turf, "Crate moved into active gateway via tile Move() must teleport (fb-359)")
	qdel(pusher)
	qdel(crate)

	// 3. Thrown item thrown from the front (at gateway atom and at gateway turf) must teleport.
	var/obj/item/crowbar/thrown_bar = allocate(/obj/item/crowbar, front_far_turf)
	thrown_bar.throw_at(gw, 5, 2)
	TEST_ASSERT(advance_throw(thrown_bar), "Crowbar thrown at active gateway must finish throw within max ticks")
	TEST_ASSERT_EQUAL(thrown_bar.loc, dest_turf, "Item thrown at active gateway from the front must teleport (fb-359)")
	qdel(thrown_bar)

	var/obj/item/crowbar/thrown_bar_turf = allocate(/obj/item/crowbar, front_far_turf)
	thrown_bar_turf.throw_at(gw_turf, 5, 2)
	TEST_ASSERT(advance_throw(thrown_bar_turf), "Crowbar thrown at active gateway turf must finish throw within max ticks")
	TEST_ASSERT_EQUAL(thrown_bar_turf.loc, dest_turf, "Item thrown at active gateway center turf from the front must teleport (fb-359)")
	qdel(thrown_bar_turf)

	var/obj/item/crowbar/thrown_bar_close = allocate(/obj/item/crowbar, front_turf)
	thrown_bar_close.throw_at(gw, 4, 2)
	TEST_ASSERT(advance_throw(thrown_bar_close), "Crowbar thrown from directly in front of active gateway must finish throw within max ticks")
	TEST_ASSERT_EQUAL(thrown_bar_close.loc, dest_turf, "Item thrown from immediately in front of active gateway must teleport (fb-359)")
	qdel(thrown_bar_close)

	var/mob/living/carbon/human/consistent/thrown_mob = allocate(/mob/living/carbon/human/consistent, front_far_turf)
	thrown_mob.throw_at(gw, 5, 2)
	TEST_ASSERT(advance_throw(thrown_mob), "Mob thrown at active gateway must finish throw within max ticks")
	TEST_ASSERT_EQUAL(thrown_mob.loc, dest_turf, "Mob thrown at active gateway from the front must teleport (fb-359)")
	qdel(thrown_mob)

	// 4. Fragile/qdeleted item bumping gateway or portal must not runtime.
	var/obj/item/reagent_containers/cup/glass/drinkingglass/fragile_glass = allocate(/obj/item/reagent_containers/cup/glass/drinkingglass, front_far_turf)
	fragile_glass.throw_at(gw, 5, 2)
	TEST_ASSERT(advance_throw(fragile_glass), "Fragile drinking glass thrown at active gateway must terminate cleanly without runtime")
	if(!QDELETED(fragile_glass))
		qdel(fragile_glass)
	var/obj/item/crowbar/deleted_item = new(front_turf)
	qdel(deleted_item)
	gw.Bumped(deleted_item)
	gw.portal.Bumped(deleted_item)

	// 5. Side pillars (west/east) and rear approach must NOT teleport.
	var/mob/living/carbon/human/consistent/side_mob = allocate(/mob/living/carbon/human/consistent, west_front_turf)
#ifdef DMRUN
	if(dmrun_cell_movement_enabled())
		dmrun_set_cell_step(side_mob, 0, 0)
		for(var/i in 1 to 6)
			side_mob.dmrun_step_pixels(0, 8)
		TEST_ASSERT_NOTEQUAL(side_mob.loc, dest_turf, "Walking into west gateway pillar must NOT teleport (fb-359)")

		side_mob.forceMove(east_front_turf)
		dmrun_set_cell_step(side_mob, 0, 0)
		for(var/i in 1 to 6)
			side_mob.dmrun_step_pixels(0, 8)
		TEST_ASSERT_NOTEQUAL(side_mob.loc, dest_turf, "Walking into east gateway pillar must NOT teleport (fb-359)")

		side_mob.forceMove(back_turf)
		dmrun_set_cell_step(side_mob, 0, 0)
		for(var/i in 1 to 6)
			side_mob.dmrun_step_pixels(0, -8)
		TEST_ASSERT_NOTEQUAL(side_mob.loc, dest_turf, "Walking into rear of gateway must NOT teleport (fb-359)")
#endif
	side_mob.forceMove(west_front_turf)
	gw.Bumped(side_mob)
	TEST_ASSERT_NOTEQUAL(side_mob.loc, dest_turf, "Direct Bumped from west pillar turf must NOT teleport")
	side_mob.forceMove(east_front_turf)
	gw.Bumped(side_mob)
	TEST_ASSERT_NOTEQUAL(side_mob.loc, dest_turf, "Direct Bumped from east pillar turf must NOT teleport")
	side_mob.forceMove(back_turf)
	gw.Bumped(side_mob)
	TEST_ASSERT_NOTEQUAL(side_mob.loc, dest_turf, "Direct Bumped from rear turf must NOT teleport")
	qdel(side_mob)

	var/obj/item/crowbar/side_thrown = allocate(/obj/item/crowbar, west_far_turf)
	side_thrown.throw_at(locate(gw_x - 1, gw_y, bz), 5, 2)
	TEST_ASSERT(advance_throw(side_thrown), "Throw at west side pillar must terminate")
	TEST_ASSERT_NOTEQUAL(side_thrown.loc, dest_turf, "Item thrown at west side pillar must NOT teleport (fb-359)")
	qdel(side_thrown)

	// 6. Inactive gateway must NOT teleport walking mobs, pushed crates, or thrown items.
	gw.deactivate()
	TEST_ASSERT(!gw.transport_active, "Deactivated gateway should have transport_active = FALSE")
	TEST_ASSERT_NULL(gw.portal, "Deactivated gateway should clear portal bumper")

	var/mob/living/carbon/human/consistent/idle_mob = allocate(/mob/living/carbon/human/consistent, front_turf)
#ifdef DMRUN
	if(dmrun_cell_movement_enabled())
		dmrun_set_cell_step(idle_mob, 0, 0)
		for(var/i in 1 to 6)
			idle_mob.dmrun_step_pixels(0, 8)
#endif
	idle_mob.Move(gw_turf, NORTH)
	TEST_ASSERT_NOTEQUAL(idle_mob.loc, dest_turf, "Inactive gateway must NOT teleport walking mob")
	qdel(idle_mob)

	var/obj/item/crowbar/idle_bar = allocate(/obj/item/crowbar, front_far_turf)
	idle_bar.throw_at(gw, 5, 2)
	TEST_ASSERT(advance_throw(idle_bar), "Throw at inactive gateway must terminate")
	TEST_ASSERT_NOTEQUAL(idle_bar.loc, dest_turf, "Inactive gateway must NOT teleport thrown item")
	qdel(idle_bar)

	// 7. Destroying an active gateway must also qdel its portal bumper (no orphan bumper left behind).
	gw.activate(dest)
	var/obj/effect/gateway_portal_bumper/old_portal = gw.portal
	TEST_ASSERT_NOTNULL(old_portal, "Re-activated gateway should recreate portal bumper")
	qdel(gw)
	TEST_ASSERT(QDELETED(old_portal), "Destroying an active gateway must clean up its portal bumper (fb-359)")
	qdel(dest)
