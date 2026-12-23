#ifdef DMRUN
/datum/unit_test/feedback_273_pve_reach_and_ai_turn/Run()
	var/turf/origin = locate(run_loc_floor_bottom_left.x + 3, run_loc_floor_bottom_left.y + 3, run_loc_floor_bottom_left.z)
	var/turf/east1 = locate(origin.x + 1, origin.y, origin.z)
	var/turf/west1 = locate(origin.x - 1, origin.y, origin.z)
	var/turf/north1 = locate(origin.x, origin.y + 1, origin.z)
	var/turf/ne1 = locate(origin.x + 1, origin.y + 1, origin.z)
	TEST_ASSERT_NOTNULL(origin, "Expected valid origin turf.")
	TEST_ASSERT_NOTNULL(east1, "Expected valid east1 turf.")
	TEST_ASSERT_NOTNULL(west1, "Expected valid west1 turf.")
	TEST_ASSERT_NOTNULL(north1, "Expected valid north1 turf.")
	TEST_ASSERT_NOTNULL(ne1, "Expected valid ne1 turf.")

	// 1. Natural wide/large Lavaland sprites must NOT inflate AI melee reach to 95-112px;
	// AI mobs use 46px (1.44 tiles) while normal humans keep 56px and resized giants scale up.
	var/mob/living/basic/mining/goliath/goliath = allocate(/mob/living/basic/mining/goliath, origin)
	var/mob/living/basic/raptor/raptor = allocate(/mob/living/basic/raptor, origin)
	var/mob/living/simple_animal/hostile/megafauna/dragon/drake = allocate(/mob/living/simple_animal/hostile/megafauna/dragon, origin)
	var/mob/living/carbon/human/consistent/miner = allocate(/mob/living/carbon/human/consistent, east1)

	TEST_ASSERT_EQUAL(dmrun_reach_px(goliath), 46, "54x32 AI goliath must use 46px reach, not inflated nat_scale reach (#273).")
	TEST_ASSERT_EQUAL(dmrun_reach_px(raptor), 46, "64x64 AI raptor must use 46px reach (#273).")
	TEST_ASSERT_EQUAL(dmrun_reach_px(drake), 46, "96x96 AI ash drake must use 46px reach (#273).")
	TEST_ASSERT_EQUAL(dmrun_reach_px(miner), DMRUN_MELEE_REACH_PX, "Normal human must retain 56px ergonomic reach.")

	miner.current_size = 2.0
	TEST_ASSERT_EQUAL(dmrun_reach_px(miner), 112, "Explicitly 2x resized human must retain extended giant reach.")
	miner.current_size = RESIZE_DEFAULT_SIZE
	qdel(raptor)
	qdel(drake)

	// 2. PvE melee spacing: at 52px, miner can hit goliath (<= 56px) while goliath cannot hit miner (> 46px).
	// At standard 1-tile diagonal (45.25px), goliath CAN still reach miner.
	goliath.forceMove(origin)
	miner.forceMove(east1)
	dmrun_set_cell_step(goliath, -10, 0)
	dmrun_set_cell_step(miner, 10, 0)
	TEST_ASSERT_EQUAL(dmrun_pixel_dist(goliath, miner), 52, "Expected exact 52px separation between goliath and miner.")
	TEST_ASSERT(!miner.IsReachableBy(goliath), "Goliath must not reach a miner 52px away (#273).")
	TEST_ASSERT(goliath.IsReachableBy(miner), "Miner must still reach a goliath 52px away with crusher.")

	dmrun_set_cell_step(goliath, 0, 0)
	miner.forceMove(ne1)
	dmrun_set_cell_step(miner, 0, 0)
	TEST_ASSERT(miner.IsReachableBy(goliath), "Goliath must reach a miner at standard 1-tile diagonal (45.25px).")

	// 3. AI turn inertia: goliath facing EAST moves smoothly EAST/NORTHEAST/SOUTHEAST with 0 turn wait,
	// but reversing WEST triggers speed-scaled turn windup and prevents 0-frame 180-degree snapping.
	goliath.forceMove(origin)
	dmrun_set_cell_step(goliath, 0, 0)
	goliath.setDir(EAST)
	TEST_ASSERT_EQUAL(dmrun_ai_turn_check(goliath, EAST, 14), 0, "Forward EAST step must have zero turn delay.")
	TEST_ASSERT_EQUAL(dmrun_ai_turn_check(goliath, NORTHEAST, 14), 0, "Same-hemisphere NORTHEAST step must have zero turn delay.")
	TEST_ASSERT_EQUAL(dmrun_ai_turn_check(goliath, SOUTHEAST, 14), 0, "Same-hemisphere SOUTHEAST step must have zero turn delay.")

	var/datum/move_loop/loop = GLOB.move_manager.move_to(goliath, west1, 0, 14, flags = NONE, subsystem = SSai_movement)
	TEST_ASSERT_NOTNULL(loop, "Expected move_to loop on goliath.")
	var/first_res = loop.dmrun_directional_move(west1, WEST)
	TEST_ASSERT_EQUAL(first_res, MOVELOOP_NOT_READY, "First 180-degree reversal tick on slow goliath must wind up instead of 0-frame snapping (#273).")
	TEST_ASSERT_EQUAL(goliath.dir, EAST, "Goliath must remain facing EAST during its 180-degree turn windup for backstab window (#273).")
	var/list/turn_map = dmrun_icon_cache?["__dmrun_ai_turn"]
	var/list/entry = turn_map?[REF(goliath)]
	TEST_ASSERT_NOTNULL(entry, "Expected active AI turn windup entry for goliath.")
	TEST_ASSERT(entry[1] - world.time >= 9, "Speed-12 goliath 180-degree turn windup should be ~1.0s (got [entry[1] - world.time] ds).")

	// Once turn windup expires (~1.2s later), goliath completes the turn and steps WEST.
	entry[1] -= 12
	entry[2] -= 12
	var/after_res = loop.dmrun_directional_move(west1, WEST)
	TEST_ASSERT_EQUAL(after_res, MOVELOOP_SUCCESS, "Goliath must complete the step once turn windup finishes.")
	TEST_ASSERT_EQUAL(goliath.dir, WEST, "Goliath must face WEST after completing its turn windup.")
	qdel(loop)

	// 4. Pixel-aware check_behind: miner standing behind an EAST-facing goliath across a north tile seam
	// must still register as behind for kinetic crusher backstab.
	goliath.forceMove(origin)
	dmrun_set_cell_step(goliath, 12, 0)
	goliath.setDir(EAST)
	miner.forceMove(north1)
	dmrun_set_cell_step(miner, -12, -10)
	TEST_ASSERT(check_behind(miner, goliath), "Miner 24px west across north tile seam behind EAST-facing goliath must count as behind (#273).")

	dmrun_set_cell_step(miner, 12, 0)
	TEST_ASSERT(!check_behind(miner, goliath), "Miner directly north alongside EAST-facing goliath (dx=0) must not count as behind.")

	miner.forceMove(east1)
	dmrun_set_cell_step(miner, 0, 0)
	TEST_ASSERT(!check_behind(miner, goliath), "Miner directly east in front of EAST-facing goliath must not count as behind.")
#endif
