/// Regression coverage for the ballistic white trail, cover penetration, ricochet and overpenetration rules.
/datum/unit_test/tianguan_ballistics

/// Pixel length represented by a ballistic trail's current transform matrix (the tracer sprite is ICON_SIZE_ALL long at scale 1).
/datum/unit_test/tianguan_ballistics/proc/get_trail_matrix_length(obj/projectile/bullet/bullet)
	var/matrix/trail_matrix = bullet.ballistic_trail_matrix
	if(!trail_matrix)
		return 0
	return sqrt(trail_matrix.b ** 2 + trail_matrix.e ** 2) * ICON_SIZE_ALL

/datum/unit_test/tianguan_ballistics/Run()
	var/turf/start_turf = run_loc_floor_bottom_left
	var/turf/next_turf = get_step(start_turf, EAST)
	var/turf/north_turf = get_step(start_turf, NORTH)
	var/turf/northeast_turf = get_step(next_turf, NORTH)

	// Caliber data and the default single natural ricochet.
	var/obj/projectile/bullet/c9mm/trail_round = allocate(/obj/projectile/bullet/c9mm, start_turf)
	TEST_ASSERT_EQUAL(trail_round.caliber_mm, 9, "9mm rounds should carry a 9mm caliber value")
	TEST_ASSERT_EQUAL(trail_round.ricochets_max, 1, "Ordinary bullets should have one natural ricochet available")
	TEST_ASSERT(trail_round.leaves_white_trail, "Ordinary bullets should leave the white trail")

	// A fired bullet should leave the white trail while moving along its real trajectory.
	trail_round.ricochets_max = 0
	TEST_ASSERT(trail_round.aim_projectile(next_turf, start_turf), "The test bullet should be able to aim at the adjacent turf")
	trail_round.fire()
	trail_round.process_movement(ICON_SIZE_ALL)
	TEST_ASSERT_EQUAL(trail_round.loc, next_turf, "The test bullet should have crossed one turf")
	var/obj/effect/projectile/tracer/bullet/trail_effect
	for(var/turf/trail_turf in list(start_turf, next_turf))
		trail_effect = locate() in trail_turf
		if(trail_effect)
			break
	TEST_ASSERT_NOTNULL(trail_effect, "A bullet crossing a turf should leave a white trail segment behind it")
	if(trail_effect)
		TEST_ASSERT_EQUAL(trail_effect.icon_state, "ka_tracer", "The bullet trail should use the pure-white tracer sprite")
	QDEL_NULL(trail_effect)
	QDEL_NULL(trail_round)
	for(var/turf/clean_turf in list(start_turf, next_turf))
		for(var/atom/movable/leftover as anything in clean_turf)
			if(istype(leftover, /obj/effect/projectile/tracer/bullet))
				qdel(leftover)

	// The trail should follow the bullet's pixel path rather than snapping between tile centers.
	var/obj/projectile/bullet/c9mm/straight_round = allocate(/obj/projectile/bullet/c9mm, north_turf)
	straight_round.pixel_x = 0
	straight_round.pixel_y = 0
	var/straight_start_wx = (north_turf.x - 1) * ICON_SIZE_X
	var/straight_start_wy = (north_turf.y - 1) * ICON_SIZE_Y
	straight_round.update_bullet_trail(straight_start_wx, straight_start_wy, straight_start_wx + ICON_SIZE_X, straight_start_wy + ICON_SIZE_Y / 2, north_turf.z)
	var/obj/effect/projectile/tracer/bullet/straight_trail = locate() in north_turf
	TEST_ASSERT_NOTNULL(straight_trail, "The straight-path trail test should create a trail segment")
	if(straight_trail)
		TEST_ASSERT_EQUAL(straight_trail.pixel_x, ICON_SIZE_X / 2, "The trail midpoint should follow the bullet's actual pixel X position")
		TEST_ASSERT_EQUAL(straight_trail.pixel_y, ICON_SIZE_Y / 4, "The trail midpoint should follow the bullet's actual pixel Y position instead of snapping to the grid")
		TEST_ASSERT(straight_trail.alpha < 255, "The white bullet trail should have reduced, smoke-like opacity")
		var/expected_initial_length = sqrt(ICON_SIZE_X ** 2 + (ICON_SIZE_Y / 2) ** 2)
		var/actual_initial_length = get_trail_matrix_length(straight_round)
		TEST_ASSERT(abs(actual_initial_length - expected_initial_length) < 0.5, "The trail matrix should span the full initial [expected_initial_length]px segment, got [actual_initial_length]px")
		// Extending a straight leg must reuse the same trail atom and matrix instead of allocating per tick.
		straight_round.update_bullet_trail(straight_start_wx + ICON_SIZE_X, straight_start_wy + ICON_SIZE_Y / 2, straight_start_wx + ICON_SIZE_X * 2, straight_start_wy + ICON_SIZE_Y, north_turf.z)
		TEST_ASSERT_EQUAL(straight_round.ballistic_trail, straight_trail, "Extending a straight trail should reuse the existing trail atom")
		var/actual_trail_mid_x = (straight_trail.x - 1) * ICON_SIZE_X + straight_trail.pixel_x
		var/actual_trail_mid_y = (straight_trail.y - 1) * ICON_SIZE_Y + straight_trail.pixel_y
		TEST_ASSERT(abs(actual_trail_mid_x - (straight_start_wx + ICON_SIZE_X)) < 0.5 && abs(actual_trail_mid_y - (straight_start_wy + ICON_SIZE_Y / 2)) < 0.5, "The persistent trail midpoint should move as the trail extends")
		var/expected_two_tick_length = sqrt((ICON_SIZE_X * 2) ** 2 + ICON_SIZE_Y ** 2)
		var/actual_two_tick_length = get_trail_matrix_length(straight_round)
		TEST_ASSERT(abs(actual_two_tick_length - expected_two_tick_length) < 0.5, "The trail matrix should span the full two-tick [expected_two_tick_length]px trail, got [actual_two_tick_length]px")
		// From the third tick onwards the trail must keep spanning the whole leg instead of shrinking as it grows.
		var/previous_end_wx = straight_start_wx + ICON_SIZE_X * 2
		var/previous_end_wy = straight_start_wy + ICON_SIZE_Y
		for(var/tick in 3 to 5)
			var/extended_end_wx = straight_start_wx + ICON_SIZE_X * tick
			var/extended_end_wy = straight_start_wy + ICON_SIZE_Y * tick / 2
			straight_round.update_bullet_trail(previous_end_wx, previous_end_wy, extended_end_wx, extended_end_wy, north_turf.z)
			previous_end_wx = extended_end_wx
			previous_end_wy = extended_end_wy
			var/expected_tick_length = sqrt((extended_end_wx - straight_start_wx) ** 2 + (extended_end_wy - straight_start_wy) ** 2)
			var/actual_tick_length = get_trail_matrix_length(straight_round)
			TEST_ASSERT_EQUAL(straight_round.ballistic_trail, straight_trail, "Extending a straight trail to tick [tick] should reuse the existing trail atom")
			TEST_ASSERT(abs(actual_tick_length - expected_tick_length) < 0.5, "The trail matrix at tick [tick] should span the full [expected_tick_length]px trail, got [actual_tick_length]px")
		// A bounce/direction change must finish the old leg and start a new trail atom from the corner.
		var/turn_start_wx = straight_start_wx + ICON_SIZE_X * 5
		var/turn_start_wy = straight_start_wy + ICON_SIZE_Y * 5 / 2
		straight_round.update_bullet_trail(turn_start_wx, turn_start_wy, turn_start_wx + ICON_SIZE_X, turn_start_wy - ICON_SIZE_Y, north_turf.z)
		var/obj/effect/projectile/tracer/bullet/turned_trail = straight_round.ballistic_trail
		TEST_ASSERT_NOTNULL(turned_trail, "A direction change should start a new trail leg")
		TEST_ASSERT_NOTEQUAL(turned_trail, straight_trail, "A direction change must not stretch the previous trail atom around the corner")
		QDEL_NULL(turned_trail)
	QDEL_NULL(straight_trail)
	QDEL_NULL(straight_round)

	var/obj/projectile/bullet/c9mm/low_round = allocate(/obj/projectile/bullet/c9mm, start_turf)
	var/obj/projectile/bullet/p50/heavy_round = allocate(/obj/projectile/bullet/p50, start_turf)
	var/obj/projectile/bullet/c10mm/test_round = allocate(/obj/projectile/bullet/c10mm, start_turf)
	var/obj/projectile/bullet/c22ls/laser_round = allocate(/obj/projectile/bullet/c22ls, start_turf)
	var/obj/projectile/bullet/c14mm/piercing_round = allocate(/obj/projectile/bullet/c14mm, start_turf)
	test_round.ricochets_max = 0
	test_round.damage = 1000
	test_round.armour_penetration = 100
	test_round.caliber_mm = 100

	TEST_ASSERT_EQUAL(heavy_round.caliber_mm, 12.7, ".50 BMG rounds should carry a 12.7mm caliber value")
	TEST_ASSERT(!laser_round.uses_ballistic_rules, "Laser projectiles declared under the bullet type tree should opt out of ballistic rules")
	TEST_ASSERT(low_round.get_ballistic_ricochet_chance() > 0, "A 9mm round should retain a positive ricochet chance")
	TEST_ASSERT(heavy_round.get_ballistic_ricochet_chance() < low_round.get_ballistic_ricochet_chance(), \
		".50 BMG should be less likely to ricochet than a 9mm round")
	TEST_ASSERT_EQUAL(piercing_round.get_ballistic_ricochet_chance(), 0, "Fixed-piercing bullets should not gain an implicit natural ricochet")

	// Cover difficulty and chance calculations.
	var/obj/structure/window/fulltile/test_window = allocate(/obj/structure/window/fulltile, next_turf)
	var/obj/machinery/door/airlock/test_door = allocate(/obj/machinery/door/airlock, northeast_turf)
	TEST_ASSERT_EQUAL(low_round.get_ballistic_cover_difficulty(test_window), 25, "Ordinary glass should be the easiest cover")
	TEST_ASSERT_EQUAL(low_round.get_ballistic_cover_difficulty(test_door), 50, "Airlocks should be harder to penetrate than glass")
	TEST_ASSERT(low_round.get_ballistic_cover_penetration_chance(test_window) > 0, "A 9mm round should have a positive chance to pass through ordinary glass")
	TEST_ASSERT_EQUAL(low_round.get_ballistic_cover_penetration_chance(test_door), 0, "A plain 9mm round should not penetrate an airlock")
	TEST_ASSERT_EQUAL(test_round.prehit_pierce(test_window), PROJECTILE_PIERCE_HIT, "A sufficiently powerful round should penetrate glass")
	TEST_ASSERT_EQUAL(test_round.prehit_pierce(test_door), PROJECTILE_PIERCE_HIT, "A sufficiently powerful round should penetrate an airlock")

	var/turf/closed/wall/test_wall
	for(var/turf/candidate as anything in GLOB.station_turfs)
		if(istype(candidate, /turf/closed/wall) && !istype(candidate, /turf/closed/wall/r_wall))
			test_wall = candidate
			break
	TEST_ASSERT_NOTNULL(test_wall, "The station should contain a normal wall for ballistics cover checks")
	if(test_wall)
		TEST_ASSERT_EQUAL(test_round.get_ballistic_cover_difficulty(test_wall), 70, "Normal walls should be harder to penetrate than airlocks")
		TEST_ASSERT_EQUAL(low_round.get_ballistic_cover_penetration_chance(test_wall), 0, "A plain 9mm round should not penetrate a normal wall")
		TEST_ASSERT(heavy_round.get_ballistic_cover_penetration_chance(test_wall) > 0, "A .50 BMG round should have a chance to penetrate a normal wall")
		TEST_ASSERT_EQUAL(test_round.prehit_pierce(test_wall), PROJECTILE_PIERCE_HIT, "A sufficiently powerful round should penetrate a normal wall")

		// Reinforced, titanium, plastitanium and hexacrete walls must share the high cover difficulty.
		var/original_cover_wall_type = test_wall.type
		test_wall.ChangeTurf(/turf/closed/wall/r_wall)
		TEST_ASSERT_EQUAL(test_round.get_ballistic_cover_difficulty(test_wall), 100, "Reinforced walls should be the hardest normal wall class")
		test_wall.ChangeTurf(/turf/closed/wall/mineral/titanium)
		TEST_ASSERT_EQUAL(test_round.get_ballistic_cover_difficulty(test_wall), 100, "Titanium walls should not be treated as ordinary walls")
		test_wall.ChangeTurf(/turf/closed/wall/mineral/plastitanium)
		TEST_ASSERT_EQUAL(test_round.get_ballistic_cover_difficulty(test_wall), 100, "Plastitanium walls should not be treated as ordinary walls")
		test_wall.ChangeTurf(/turf/closed/wall/concrete/reinforced)
		TEST_ASSERT_EQUAL(test_round.get_ballistic_cover_difficulty(test_wall), 100, "Reinforced hexacrete walls should not be treated as ordinary walls")
		test_wall.ChangeTurf(original_cover_wall_type)

	// Poddoors, blast-rated airlocks and indestructible shutters must not be treated like ordinary airlocks.
	var/turf/poddoor_turf = get_step(northeast_turf, NORTH)
	var/turf/shutter_turf = get_step(poddoor_turf, EAST)
	var/turf/vault_turf = get_step(shutter_turf, NORTH)
	var/obj/machinery/door/poddoor/test_poddoor = allocate(/obj/machinery/door/poddoor, poddoor_turf)
	var/obj/machinery/door/poddoor/shutters/indestructible/test_shutter = allocate(/obj/machinery/door/poddoor/shutters/indestructible, shutter_turf)
	var/obj/machinery/door/airlock/vault/test_vault_door = allocate(/obj/machinery/door/airlock/vault, vault_turf)
	TEST_ASSERT_EQUAL(low_round.get_ballistic_cover_difficulty(test_poddoor), 100, "Poddoors should be far harder than ordinary airlocks")
	TEST_ASSERT_EQUAL(low_round.get_ballistic_cover_penetration_chance(test_poddoor), 0, "A 9mm round should not penetrate a poddoor")
	TEST_ASSERT(test_round.get_ballistic_cover_penetration_chance(test_poddoor) > 0, "Only overwhelming firepower should have a chance to penetrate a poddoor")
	TEST_ASSERT_EQUAL(heavy_round.get_ballistic_cover_difficulty(test_vault_door), 100, "Vault airlocks should be treated as blast-rated cover")
	TEST_ASSERT_EQUAL(heavy_round.get_ballistic_cover_penetration_chance(test_vault_door), 0, "A .50 BMG round should not penetrate a vault airlock")
	TEST_ASSERT_EQUAL(low_round.get_ballistic_cover_difficulty(test_shutter), null, "Indestructible shutters should not be penetrable cover")
	TEST_ASSERT_EQUAL(test_round.get_ballistic_cover_penetration_chance(test_shutter), 0, "Even an overwhelming round should not penetrate indestructible shutters")
	TEST_ASSERT_EQUAL(test_round.prehit_pierce(test_shutter), PROJECTILE_PIERCE_NONE, "Indestructible shutters should stop penetration rolls")
	QDEL_NULL(test_vault_door)
	QDEL_NULL(test_shutter)
	QDEL_NULL(test_poddoor)

	// Overpenetration chance scales with caliber, power and armor penetration.
	var/mob/living/carbon/human/consistent/target = allocate(/mob/living/carbon/human/consistent, north_turf)
	TEST_ASSERT(low_round.get_ballistic_overpenetration_chance(target) == 0, "A plain 9mm round should not overpenetrate a human body")
	TEST_ASSERT(heavy_round.get_ballistic_overpenetration_chance(target) > 0, "A .50 BMG round should have a chance to overpenetrate a human body")
	TEST_ASSERT_EQUAL(low_round.prehit_pierce(target), PROJECTILE_PIERCE_NONE, "A plain 9mm round should stop in the first human body it hits")
	TEST_ASSERT_EQUAL(test_round.prehit_pierce(target), PROJECTILE_PIERCE_HIT, "A sufficiently powerful round should pass through a human body")

	// Shotgun pellets, less-lethal rounds and frangible slugs must never turn into wall-piercing rounds.
	var/obj/projectile/bullet/pellet/shotgun_buckshot/buckshot_round = allocate(/obj/projectile/bullet/pellet/shotgun_buckshot, start_turf)
	var/obj/projectile/bullet/pellet/shotgun_rubbershot/rubber_shot_round = allocate(/obj/projectile/bullet/pellet/shotgun_rubbershot, start_turf)
	var/obj/projectile/bullet/shotgun_beanbag/beanbag_round = allocate(/obj/projectile/bullet/shotgun_beanbag, start_turf)
	var/obj/projectile/bullet/pellet/flechette/flechette_round = allocate(/obj/projectile/bullet/pellet/flechette, start_turf)
	var/obj/projectile/bullet/frangible_slug/frangible_round = allocate(/obj/projectile/bullet/frangible_slug, start_turf)
	var/obj/projectile/bullet/c585trappiste/incapacitator/incapacitator_round = allocate(/obj/projectile/bullet/c585trappiste/incapacitator, start_turf)
	var/obj/projectile/bullet/c27_54cesarzowa/rubber/cesarzowa_rubber_round = allocate(/obj/projectile/bullet/c27_54cesarzowa/rubber, start_turf)
	var/obj/projectile/bullet/security/rubber/security_rubber_round = allocate(/obj/projectile/bullet/security/rubber, start_turf)
	TEST_ASSERT_EQUAL(buckshot_round.caliber_mm, 8.4, "Buckshot pellets should use a shot-pellet caliber instead of the 12-gauge bore")
	TEST_ASSERT_EQUAL(flechette_round.caliber_mm, 4, "Flechette darts should use their dart caliber instead of the 12-gauge bore")
	for(var/obj/projectile/bullet/non_penetrating as anything in list(buckshot_round, rubber_shot_round, beanbag_round, flechette_round, frangible_round, incapacitator_round, cesarzowa_rubber_round, security_rubber_round))
		TEST_ASSERT(!non_penetrating.ballistic_cover_penetration && !non_penetrating.ballistic_overpenetration, "[non_penetrating.type] should not be allowed to penetrate cover or bodies")
		TEST_ASSERT_EQUAL(non_penetrating.get_ballistic_cover_penetration_chance(test_window), 0, "[non_penetrating.type] should never penetrate glass")
		TEST_ASSERT_EQUAL(non_penetrating.get_ballistic_overpenetration_chance(target), 0, "[non_penetrating.type] should never overpenetrate a human")
		TEST_ASSERT_EQUAL(non_penetrating.prehit_pierce(test_window), PROJECTILE_PIERCE_NONE, "[non_penetrating.type] should not roll cover penetration")
		TEST_ASSERT_EQUAL(non_penetrating.prehit_pierce(target), PROJECTILE_PIERCE_NONE, "[non_penetrating.type] should not roll body overpenetration")
		TEST_ASSERT_EQUAL(non_penetrating.get_ballistic_ricochet_chance(), 0, "[non_penetrating.type] should not gain an implicit natural ricochet")
	var/rubber_shot_ricochet_mod = test_window.receive_ricochet_chance_mod
	test_window.receive_ricochet_chance_mod = 2
	TEST_ASSERT(rubber_shot_round.check_ricochet(test_window), "Explicit rubber-shot ricochet behaviour should be preserved")
	test_window.receive_ricochet_chance_mod = rubber_shot_ricochet_mod
	QDEL_NULL(frangible_round)
	QDEL_NULL(flechette_round)
	QDEL_NULL(beanbag_round)
	QDEL_NULL(rubber_shot_round)
	QDEL_NULL(buckshot_round)
	QDEL_NULL(security_rubber_round)
	QDEL_NULL(cesarzowa_rubber_round)
	QDEL_NULL(incapacitator_round)

	// Pepperball and confetti rounds completely opt out of white trails, ricochet audio and penetration.
	var/obj/projectile/bullet/pepperball/pepperball_round = allocate(/obj/projectile/bullet/pepperball, start_turf)
	var/obj/projectile/bullet/honkshot/honkshot_round = allocate(/obj/projectile/bullet/honkshot, start_turf)
	for(var/obj/projectile/bullet/non_ballistic as anything in list(pepperball_round, honkshot_round))
		TEST_ASSERT(!non_ballistic.uses_ballistic_rules, "[non_ballistic.type] should opt out of ballistic rules")
		TEST_ASSERT(!non_ballistic.leaves_white_trail, "[non_ballistic.type] should not leave a white trail")
		TEST_ASSERT_EQUAL(non_ballistic.get_near_miss_sounds(), null, "[non_ballistic.type] should stay silent for near-miss cues")
		TEST_ASSERT_EQUAL(non_ballistic.get_ballistic_cover_penetration_chance(test_window), 0, "[non_ballistic.type] should not penetrate cover")
		TEST_ASSERT(!non_ballistic.check_ricochet(test_window), "[non_ballistic.type] should not bounce with metallic ricochet audio")
		non_ballistic.update_bullet_trail((start_turf.x - 1) * ICON_SIZE_X, (start_turf.y - 1) * ICON_SIZE_Y, (start_turf.x - 1) * ICON_SIZE_X + ICON_SIZE_X, (start_turf.y - 1) * ICON_SIZE_Y, start_turf.z)
		TEST_ASSERT_EQUAL(non_ballistic.ballistic_trail, null, "[non_ballistic.type] should not allocate a trail atom")
	QDEL_NULL(honkshot_round)
	QDEL_NULL(pepperball_round)

	// Explosive, EMP and incendiary special munitions must never pierce targets and retrigger their AoE.
	var/list/special_rounds = list(
		allocate(/obj/projectile/bullet/a40mm, start_turf),
		allocate(/obj/projectile/bullet/a40mm/incendiary, start_turf),
		allocate(/obj/projectile/bullet/c980grenade, start_turf),
		allocate(/obj/projectile/bullet/mm40, start_turf),
		allocate(/obj/projectile/bullet/mm20x138, start_turf),
		allocate(/obj/projectile/bullet/ciws, start_turf),
		allocate(/obj/projectile/bullet/p50/disruptor, start_turf),
		allocate(/obj/projectile/bullet/p50/incendiary, start_turf),
		allocate(/obj/projectile/bullet/shotgun_frag12, start_turf),
	)
	for(var/obj/projectile/bullet/special_round as anything in special_rounds)
		TEST_ASSERT(!special_round.uses_ballistic_rules, "[special_round.type] should opt out of ballistic penetration")
		TEST_ASSERT_EQUAL(special_round.get_ballistic_cover_penetration_chance(test_wall), 0, "[special_round.type] should not penetrate cover")
		TEST_ASSERT_EQUAL(special_round.prehit_pierce(test_wall), PROJECTILE_PIERCE_NONE, "[special_round.type] should stop on the first target")
		QDEL_NULL(special_round)
	var/obj/projectile/bullet/incendiary/c9mm/incendiary_round = allocate(/obj/projectile/bullet/incendiary/c9mm, start_turf)
	TEST_ASSERT_EQUAL(incendiary_round.get_ballistic_cover_penetration_chance(test_wall), 0, "Ordinary incendiary bullets should not pierce cover")
	TEST_ASSERT_EQUAL(incendiary_round.get_ballistic_overpenetration_chance(target), 0, "Ordinary incendiary bullets should not overpenetrate bodies")
	QDEL_NULL(incendiary_round)

	// Ballistic pierces are capped and decay after each target actually passed through.
	var/obj/projectile/bullet/c10mm/decay_round = allocate(/obj/projectile/bullet/c10mm, start_turf)
	decay_round.ricochets_max = 0
	decay_round.damage = 1000
	decay_round.armour_penetration = 100
	decay_round.caliber_mm = 100
	var/decay_initial_damage = decay_round.damage
	var/decay_initial_ap = decay_round.armour_penetration
	var/decay_initial_score = decay_round.get_ballistic_penetration_score()
	TEST_ASSERT_EQUAL(decay_round.prehit_pierce(test_door), PROJECTILE_PIERCE_HIT, "The decay test round should pierce its first target")
	decay_round.on_projectile_pierce(test_door)
	TEST_ASSERT_EQUAL(decay_round.ballistic_pierces, 1, "Passing through one target should consume one ballistic pierce")
	TEST_ASSERT(abs(decay_round.damage - decay_initial_damage * decay_round.ballistic_pierce_decay) < 0.001, "Damage should decay after the first pierce")
	TEST_ASSERT(abs(decay_round.armour_penetration - decay_initial_ap * decay_round.ballistic_pierce_decay) < 0.001, "Armor penetration should decay after the first pierce")
	TEST_ASSERT(decay_round.get_ballistic_penetration_score() < decay_initial_score, "Overall penetration score should drop after a pierce")
	TEST_ASSERT_EQUAL(decay_round.prehit_pierce(test_door), PROJECTILE_PIERCE_HIT, "The round should still be able to pierce a second target")
	decay_round.on_projectile_pierce(test_door)
	TEST_ASSERT_EQUAL(decay_round.ballistic_pierces, 2, "Passing through a second target should consume the second pierce")
	TEST_ASSERT_EQUAL(decay_round.prehit_pierce(test_door), PROJECTILE_PIERCE_NONE, "A third target should stop the round")
	QDEL_NULL(decay_round)

	// Derived ricochet chance is used only when the bullet has no explicit chance set.
	var/obj/projectile/bullet/c10mm/lucky_round = allocate(/obj/projectile/bullet/c10mm, start_turf)
	lucky_round.ricochet_chance = 0
	lucky_round.damage = 1
	lucky_round.armour_penetration = 0
	lucky_round.caliber_mm = 100
	var/original_ricochet_mod = test_window.receive_ricochet_chance_mod
	test_window.receive_ricochet_chance_mod = 2
	TEST_ASSERT(lucky_round.check_ricochet_flag(test_window), "A normal glass window should allow bullet ricochets")
	TEST_ASSERT(lucky_round.check_ricochet(test_window), "The stat-derived ricochet chance should be used when the bullet has no explicit ricochet chance")
	test_window.receive_ricochet_chance_mod = 0
	TEST_ASSERT(!lucky_round.check_ricochet(test_window), "A zero target ricochet modifier should prevent the derived ricochet")
	test_window.receive_ricochet_chance_mod = original_ricochet_mod

	// Integration: a high-power round should destroy and continue through glass.
	var/obj/projectile/bullet/c10mm/glass_penetrator = allocate(/obj/projectile/bullet/c10mm, start_turf)
	glass_penetrator.ricochets_max = 0
	glass_penetrator.damage = 1000
	glass_penetrator.armour_penetration = 100
	glass_penetrator.caliber_mm = 100
	glass_penetrator.leaves_white_trail = FALSE
	TEST_ASSERT(glass_penetrator.aim_projectile(test_window, start_turf), "The glass penetration test bullet should aim at the window")
	glass_penetrator.fire()
	// As with the human target below, DMRUN can stop at the turf border before the entry probe resolves; advance until hit.
	for(var/i in 1 to 10)
		if(QDELETED(glass_penetrator) || glass_penetrator.deletion_queued || QDELETED(test_window) || test_window.get_integrity() < test_window.max_integrity)
			break
		if(glass_penetrator.loc != start_turf && glass_penetrator.loc != next_turf)
			break
		glass_penetrator.process_movement(ICON_SIZE_ALL)
	TEST_ASSERT(QDELETED(test_window) || test_window.get_integrity() < test_window.max_integrity, "The glass penetration test should damage the window")
	TEST_ASSERT(!QDELETED(glass_penetrator) && !glass_penetrator.deletion_queued, "A bullet that penetrates glass should keep flying")
	QDEL_NULL(glass_penetrator)
	QDEL_NULL(test_window)
	// Window shards or other debris left on the target turf must not intercept the next integration shot.
	for(var/atom/movable/debris as anything in next_turf)
		if(!istype(debris, /obj/effect/landmark))
			qdel(debris)

	// Integration: a high-power round should damage a human and continue through them.
	var/mob/living/carbon/human/consistent/pierced_target = allocate(/mob/living/carbon/human/consistent, next_turf)
	var/obj/projectile/bullet/c10mm/human_penetrator = allocate(/obj/projectile/bullet/c10mm, start_turf)
	human_penetrator.ricochets_max = 0
	human_penetrator.damage = 100
	human_penetrator.armour_penetration = 100
	human_penetrator.caliber_mm = 100
	human_penetrator.leaves_white_trail = FALSE
	TEST_ASSERT(human_penetrator.aim_projectile(pierced_target, start_turf), "The overpenetration test bullet should aim at the target")
	human_penetrator.fire()
	// DMRUN can stop a single movement call as soon as it crosses into the target's turf (px = -16), before the
	// hit is resolved; keep advancing until the target is hit or the bullet has left the target's turf.
	for(var/i in 1 to 10)
		if(QDELETED(human_penetrator) || human_penetrator.deletion_queued || pierced_target.get_brute_loss() > 0)
			break
		if(human_penetrator.loc != start_turf && human_penetrator.loc != next_turf)
			break
		human_penetrator.process_movement(ICON_SIZE_ALL)
	TEST_ASSERT(pierced_target.get_brute_loss() > 0, "The overpenetration test bullet should damage the target it passes through")
	TEST_ASSERT(!QDELETED(human_penetrator) && !human_penetrator.deletion_queued, "A bullet that overpenetrates a human should keep flying")
	QDEL_NULL(human_penetrator)

	// === Near-miss sound support ===
	TEST_ASSERT_EQUAL(length(GLOB.bullet_near_miss_sounds), 4, "The four supplied bullet near-miss sounds should be registered")
	TEST_ASSERT_EQUAL(length(GLOB.energy_near_miss_sounds), 1, "The supplied energy near-miss sound should be registered")
	TEST_ASSERT_EQUAL(near_miss_segment_box_distance(0, 20, ICON_SIZE_X, 20, -7, -14, 7, 12), 8, \
		"A path 8px above a target body should report 8px of clearance")
	TEST_ASSERT_EQUAL(near_miss_segment_box_distance(-20, 0, 20, 0, -7, -14, 7, 12), 0, \
		"A path through a target body should report zero clearance")

	var/turf/near_west_turf = get_step(north_turf, NORTH)
	var/turf/near_east_turf = get_step(near_west_turf, EAST)
	var/turf/far_north_turf = get_step(get_step(get_step(get_step(near_west_turf, NORTH), NORTH), NORTH), NORTH)
	var/near_miss_start_x = (near_west_turf.x - 1) * ICON_SIZE_X
	var/near_miss_end_x = near_miss_start_x + ICON_SIZE_X
	var/near_miss_path_y = (near_west_turf.y - 1) * ICON_SIZE_Y + 20
	var/mob/living/carbon/human/consistent/near_human = allocate(/mob/living/carbon/human/consistent, near_east_turf)
	var/mob/living/carbon/human/consistent/far_human = allocate(/mob/living/carbon/human/consistent, far_north_turf)
	// Client-mob spatial grid membership normally happens on login; register the clientless test dummies explicitly.
	near_human.enable_client_mobs_in_contents()
	far_human.enable_client_mobs_in_contents()

	var/obj/projectile/bullet/c9mm/nearly_miss_round = allocate(/obj/projectile/bullet/c9mm, near_west_turf)
	nearly_miss_round.leaves_white_trail = FALSE
	nearly_miss_round.on_projectile_path_segment(
		near_miss_start_x,
		near_miss_path_y,
		near_miss_end_x,
		near_miss_path_y,
		near_west_turf.z,
	)
	TEST_ASSERT(nearly_miss_round.near_miss_heard && nearly_miss_round.near_miss_heard[WEAKREF(near_human)], \
		"A bullet passing 8px above a human should trigger its near-miss cue")
	TEST_ASSERT(!nearly_miss_round.near_miss_heard || !nearly_miss_round.near_miss_heard[WEAKREF(far_human)], \
		"A human farther from the bullet path should not receive the near-miss cue")

	// A target still ahead of the segment must not hear a cue on the frame before the hit.
	var/obj/projectile/bullet/c9mm/ahead_round = allocate(/obj/projectile/bullet/c9mm, near_west_turf)
	ahead_round.leaves_white_trail = FALSE
	var/saved_near_human_cooldown = near_human.next_near_miss_sound
	near_human.next_near_miss_sound = 0
	var/list/ahead_notified = ahead_round.handle_projectile_near_miss(
		near_miss_start_x - ICON_SIZE_X,
		near_miss_path_y,
		near_miss_start_x,
		near_miss_path_y,
		near_west_turf.z,
	)
	TEST_ASSERT_EQUAL(length(ahead_notified), 0, "A target still ahead of the projectile segment should not hear a near-miss cue before impact")
	TEST_ASSERT(!ahead_round.near_miss_heard || !ahead_round.near_miss_heard[WEAKREF(near_human)], \
		"A target ahead of the segment should wait until the projectile actually reaches or passes it")
	ahead_round.prehit_pierce(near_human)
	near_human.next_near_miss_sound = 0
	var/list/after_ahead_hit_notified = ahead_round.handle_projectile_near_miss(
		near_miss_start_x,
		near_miss_path_y,
		near_miss_end_x,
		near_miss_path_y,
		near_west_turf.z,
	)
	TEST_ASSERT_EQUAL(length(after_ahead_hit_notified), 0, "A target reached after the approach segment must never receive a near-miss cue")
	QDEL_NULL(ahead_round)
	near_human.next_near_miss_sound = saved_near_human_cooldown

	var/obj/projectile/bullet/c9mm/cooldown_round = allocate(/obj/projectile/bullet/c9mm, near_west_turf)
	cooldown_round.leaves_white_trail = FALSE
	var/list/cooldown_notified = cooldown_round.handle_projectile_near_miss(
		near_miss_start_x,
		near_miss_path_y,
		near_miss_end_x,
		near_miss_path_y,
		near_west_turf.z,
	)
	TEST_ASSERT_EQUAL(length(cooldown_notified), 0, "A second bullet arriving immediately should not stack another near-miss cue on the same listener")
	near_human.next_near_miss_sound = 0

	var/list/duplicate_notified = nearly_miss_round.handle_projectile_near_miss(
		near_miss_start_x,
		near_miss_path_y,
		near_miss_end_x,
		near_miss_path_y,
		near_west_turf.z,
	)
	TEST_ASSERT_EQUAL(length(duplicate_notified), 0, "A bullet should not repeat the near-miss cue for the same human on later segments")

	var/obj/projectile/bullet/c9mm/shooter_round = allocate(/obj/projectile/bullet/c9mm, near_west_turf)
	shooter_round.leaves_white_trail = FALSE
	shooter_round.firer = near_human
	near_human.next_near_miss_sound = 0
	var/list/shooter_notified = shooter_round.handle_projectile_near_miss(
		near_miss_start_x,
		near_miss_path_y,
		near_miss_end_x,
		near_miss_path_y,
		near_west_turf.z,
	)
	TEST_ASSERT_EQUAL(length(shooter_notified), 0, "The shooter should not hear a near-miss cue from their own bullet")

	// A teammate directly behind the shooter, within 24px of where the bullet starts, must not hear a cue as the bullet flies away.
	var/turf/behind_shooter_turf = get_step(near_east_turf, EAST)
	var/behind_start_x = (near_east_turf.x - 1) * ICON_SIZE_X + 24
	var/behind_path_y = (near_east_turf.y - 1) * ICON_SIZE_Y
	var/obj/projectile/bullet/c9mm/behind_round = allocate(/obj/projectile/bullet/c9mm, behind_shooter_turf)
	behind_round.leaves_white_trail = FALSE
	near_human.next_near_miss_sound = 0
	var/list/behind_notified = behind_round.handle_projectile_near_miss(
		behind_start_x,
		behind_path_y,
		behind_start_x + ICON_SIZE_X,
		behind_path_y,
		behind_shooter_turf.z,
	)
	TEST_ASSERT_EQUAL(length(behind_notified), 0, "A teammate behind the shooter should not hear a near-miss cue as the bullet flies away")
	TEST_ASSERT(!behind_round.near_miss_heard || !behind_round.near_miss_heard[WEAKREF(near_human)], "A target behind the projectile segment should not receive a near-miss cue")
	QDEL_NULL(behind_round)

	var/obj/projectile/bullet/c9mm/hit_round = allocate(/obj/projectile/bullet/c9mm, near_west_turf)
	hit_round.leaves_white_trail = FALSE
	hit_round.prehit_pierce(near_human)
	near_human.next_near_miss_sound = 0
	var/list/after_hit_notified = hit_round.handle_projectile_near_miss(
		near_miss_start_x,
		near_miss_path_y,
		near_miss_end_x,
		near_miss_path_y,
		near_west_turf.z,
	)
	TEST_ASSERT_EQUAL(length(after_hit_notified), 0, "A living target actually reached by the bullet should not also receive a near-miss cue")

	var/obj/projectile/bullet/c22ls/laser_near_round = allocate(/obj/projectile/bullet/c22ls, near_west_turf)
	laser_near_round.leaves_white_trail = FALSE
	near_human.next_near_miss_sound = 0
	var/list/laser_notified = laser_near_round.handle_projectile_near_miss(
		near_miss_start_x,
		near_miss_path_y,
		near_miss_end_x,
		near_miss_path_y,
		near_west_turf.z,
	)
	TEST_ASSERT_EQUAL(length(laser_notified), 1, "Energy projectiles declared under the bullet type tree should use the energy near-miss cue")
	QDEL_NULL(laser_near_round)

	var/obj/projectile/bullet/arrow/arrow_near_round = allocate(/obj/projectile/bullet/arrow, near_west_turf)
	near_human.next_near_miss_sound = 0
	var/list/arrow_notified = arrow_near_round.handle_projectile_near_miss(
		near_miss_start_x,
		near_miss_path_y,
		near_miss_end_x,
		near_miss_path_y,
		near_west_turf.z,
	)
	TEST_ASSERT_EQUAL(length(arrow_notified), 0, "Non-firearm projectiles without an energy flag should remain silent")
	QDEL_NULL(arrow_near_round)

	var/obj/projectile/beam/laser/direct_laser_round = allocate(/obj/projectile/beam/laser, near_west_turf)
	near_human.next_near_miss_sound = 0
	var/list/direct_laser_notified = direct_laser_round.handle_projectile_near_miss(
		near_miss_start_x,
		near_miss_path_y,
		near_miss_end_x,
		near_miss_path_y,
		near_west_turf.z,
	)
	TEST_ASSERT_EQUAL(length(direct_laser_notified), 1, "Laser beams should use the energy near-miss cue")
	QDEL_NULL(direct_laser_round)

	var/obj/projectile/beam/laser/hit_laser_round = allocate(/obj/projectile/beam/laser, near_west_turf)
	hit_laser_round.prehit_pierce(near_human)
	near_human.next_near_miss_sound = 0
	var/list/hit_laser_notified = hit_laser_round.handle_projectile_near_miss(
		near_miss_start_x,
		near_miss_path_y,
		near_miss_end_x,
		near_miss_path_y,
		near_west_turf.z,
	)
	TEST_ASSERT_EQUAL(length(hit_laser_notified), 0, "A human actually hit by a laser should not also receive an energy near-miss cue")
	QDEL_NULL(hit_laser_round)

	// Hitscan bullets check their recorded beam segments after tracer generation.
	var/obj/projectile/bullet/marksman/hitscan_near_round = allocate(/obj/projectile/bullet/marksman, near_west_turf)
	hitscan_near_round.leaves_white_trail = FALSE
	hitscan_near_round.tracer_type = null
	hitscan_near_round.muzzle_type = null
	hitscan_near_round.impact_type = null
	var/datum/point/hitscan_start = new /datum/point(near_west_turf.x, near_west_turf.y, near_west_turf.z, 0, 20)
	var/datum/point/hitscan_end = new /datum/point(near_west_turf.x, near_west_turf.y, near_west_turf.z, ICON_SIZE_X, 20)
	hitscan_near_round.beam_points = list()
	hitscan_near_round.beam_points[hitscan_start] = hitscan_end
	hitscan_near_round.beam_points[hitscan_end] = null
	hitscan_near_round.last_point = hitscan_end
	near_human.next_near_miss_sound = 0
	hitscan_near_round.generate_hitscan_tracers(impact_point = FALSE, impact_visual = FALSE)
	TEST_ASSERT(hitscan_near_round.near_miss_heard && hitscan_near_round.near_miss_heard[WEAKREF(near_human)], \
		"Hitscan bullets should trigger the near-miss cue from their beam segments")
	hitscan_near_round.hitscan = FALSE

	// Heavy ballistic armor (> level 6, i.e. strictly above 60 bullet protection) triggers armor ricochet audio.
	TEST_ASSERT_EQUAL(length(GLOB.ballistic_armor_ricochet_sounds), 4, "The four supplied armor ricochet sounds should be registered")
	var/obj/item/clothing/suit/armor/bulletproof/armor_test = allocate(/obj/item/clothing/suit/armor/bulletproof, near_east_turf)
	near_human.equip_to_slot_or_del(armor_test, ITEM_SLOT_OCLOTHING)
	TEST_ASSERT(!nearly_miss_round.should_play_armor_ricochet_sound(near_human), "Bullet armor at level 6 (60) should not trigger armor ricochet audio")
	armor_test.set_armor_rating(BULLET, 61)
	TEST_ASSERT(nearly_miss_round.should_play_armor_ricochet_sound(near_human), "Bullet armor above level 6 should trigger armor ricochet audio")
	TEST_ASSERT(!nearly_miss_round.should_suppress_default_impact_sounds(near_human), "Heavy body armor should keep its default impact sound")

	QDEL_NULL(hitscan_near_round)
	QDEL_NULL(hit_round)
	QDEL_NULL(shooter_round)
	QDEL_NULL(cooldown_round)
	QDEL_NULL(nearly_miss_round)
	QDEL_NULL(far_human)
	QDEL_NULL(near_human)

	// Near-miss audio requires air and a clear line of sight from the projectile path to the listener.
	var/turf/los_west_turf = locate(start_turf.x + 2, start_turf.y, start_turf.z)
	var/turf/los_mid_turf = locate(start_turf.x + 3, start_turf.y, start_turf.z)
	var/turf/los_east_turf = locate(start_turf.x + 4, start_turf.y, start_turf.z)
	TEST_ASSERT(near_miss_turf_has_atmosphere(los_mid_turf), "The test room should have atmosphere for near-miss audio checks")
	TEST_ASSERT(near_miss_can_hear(los_west_turf, los_east_turf), "An open, pressurized path should carry the near-miss cue")
	var/original_los_mid_type = los_mid_turf.type
	los_mid_turf.ChangeTurf(/turf/closed/wall)
	TEST_ASSERT(!near_miss_can_hear(los_west_turf, los_east_turf), "A solid wall between the path and the listener should block the near-miss cue")
	TEST_ASSERT(!near_miss_can_hear(los_mid_turf, los_east_turf), "An opaque wall at the sound source should block the near-miss cue")
	los_mid_turf.ChangeTurf(original_los_mid_type)
	var/original_los_west_type = los_west_turf.type
	los_west_turf.ChangeTurf(/turf/open/space)
	TEST_ASSERT(!near_miss_turf_has_atmosphere(los_west_turf), "Space should count as vacuum for near-miss audio")
	TEST_ASSERT(!near_miss_can_hear(los_west_turf, los_mid_turf), "A vacuum source should not carry a near-miss cue")
	TEST_ASSERT(!near_miss_can_hear(los_mid_turf, los_west_turf), "A listener in vacuum should not hear a near-miss cue")
	los_west_turf.ChangeTurf(original_los_west_type)

	// A real fired bullet must reach the DMRUN path hook, not just the direct helper.
	var/turf/fired_west_turf = get_step(near_east_turf, EAST)
	var/turf/fired_east_turf = get_step(fired_west_turf, EAST)
	var/mob/living/carbon/human/consistent/path_human = allocate(/mob/living/carbon/human/consistent, get_step(fired_west_turf, NORTHEAST))
	path_human.enable_client_mobs_in_contents()
	var/obj/projectile/bullet/c9mm/fired_near_round = allocate(/obj/projectile/bullet/c9mm, fired_west_turf)
	fired_near_round.leaves_white_trail = FALSE
	TEST_ASSERT(fired_near_round.aim_projectile(fired_east_turf, fired_west_turf), "The fired near-miss test bullet should aim east")
	fired_near_round.fire()
	for(var/i in 1 to 10)
		if(QDELETED(fired_near_round) || (fired_near_round.near_miss_heard && fired_near_round.near_miss_heard[WEAKREF(path_human)]))
			break
		fired_near_round.process_movement(ICON_SIZE_ALL)
	TEST_ASSERT(fired_near_round.near_miss_heard && fired_near_round.near_miss_heard[WEAKREF(path_human)], \
		"A real fired bullet passing close to a human should trigger the near-miss cue through the movement path")
	QDEL_NULL(fired_near_round)

	// Real hitscan shots also have to reach the beam-path check when the projectile is destroyed.
	path_human.next_near_miss_sound = 0
	var/obj/projectile/bullet/marksman/fired_hitscan_round = allocate(/obj/projectile/bullet/marksman, fired_west_turf)
	fired_hitscan_round.leaves_white_trail = FALSE
	fired_hitscan_round.tracer_type = null
	fired_hitscan_round.muzzle_type = null
	fired_hitscan_round.impact_type = null
	TEST_ASSERT(fired_hitscan_round.aim_projectile(fired_east_turf, fired_west_turf), "The fired hitscan test bullet should aim east")
	fired_hitscan_round.fire()
	for(var/i in 1 to 10)
		if(QDELETED(fired_hitscan_round) || !isturf(fired_hitscan_round.loc) || path_human.next_near_miss_sound > world.time)
			break
		fired_hitscan_round.process_hitscan()
	TEST_ASSERT(path_human.next_near_miss_sound > world.time, \
		"A real fired hitscan bullet passing close to a human should trigger the near-miss cue")
	QDEL_NULL(fired_hitscan_round)

	// Real energy shots use the same path hooks and the energy near-miss sound set.
	path_human.next_near_miss_sound = 0
	var/obj/projectile/beam/laser/fired_laser_round = allocate(/obj/projectile/beam/laser, fired_west_turf)
	TEST_ASSERT(fired_laser_round.aim_projectile(fired_east_turf, fired_west_turf), "The fired energy near-miss test beam should aim east")
	fired_laser_round.fire()
	for(var/i in 1 to 10)
		if(QDELETED(fired_laser_round) || (fired_laser_round.near_miss_heard && fired_laser_round.near_miss_heard[WEAKREF(path_human)]))
			break
		fired_laser_round.process_movement(ICON_SIZE_ALL)
	TEST_ASSERT(fired_laser_round.near_miss_heard && fired_laser_round.near_miss_heard[WEAKREF(path_human)], \
		"A real fired laser passing close to a human should trigger the energy near-miss cue")
	QDEL_NULL(fired_laser_round)

	// Hitscan energy projectiles check their beam segments after tracer generation.
	path_human.next_near_miss_sound = 0
	var/obj/projectile/beam/emitter/hitscan/hitscan_beam_round = allocate(/obj/projectile/beam/emitter/hitscan, fired_west_turf)
	hitscan_beam_round.tracer_type = null
	hitscan_beam_round.muzzle_type = null
	hitscan_beam_round.impact_type = null
	var/datum/point/beam_hitscan_start = new /datum/point(fired_west_turf.x, fired_west_turf.y, fired_west_turf.z, 0, 0)
	var/datum/point/beam_hitscan_end = new /datum/point(fired_west_turf.x, fired_west_turf.y, fired_west_turf.z, ICON_SIZE_X, 0)
	hitscan_beam_round.beam_points = list()
	hitscan_beam_round.beam_points[beam_hitscan_start] = beam_hitscan_end
	hitscan_beam_round.beam_points[beam_hitscan_end] = null
	hitscan_beam_round.last_point = beam_hitscan_end
	hitscan_beam_round.generate_hitscan_tracers(impact_point = FALSE, impact_visual = FALSE)
	TEST_ASSERT(hitscan_beam_round.near_miss_heard && hitscan_beam_round.near_miss_heard[WEAKREF(path_human)], \
		"Hitscan lasers should trigger the energy near-miss cue from their beam segments")
	hitscan_beam_round.hitscan = FALSE
	QDEL_NULL(hitscan_beam_round)
	QDEL_NULL(path_human)

	// Wall strength and mech checks for the armor ricochet audio.
	var/turf/wall_test_turf = fired_west_turf
	var/original_wall_test_type = wall_test_turf.type
	var/obj/projectile/bullet/c9mm/armor_ricochet_round = allocate(/obj/projectile/bullet/c9mm, near_west_turf)
	var/obj/projectile/bullet/c22ls/non_ballistic_ricochet_round = allocate(/obj/projectile/bullet/c22ls, near_west_turf)
	wall_test_turf.ChangeTurf(/turf/closed/wall/r_wall)
	TEST_ASSERT(armor_ricochet_round.should_play_armor_ricochet_sound(wall_test_turf), "Reinforced walls should trigger armor ricochet audio")
	TEST_ASSERT(armor_ricochet_round.should_suppress_default_impact_sounds(wall_test_turf), "Reinforced walls should suppress the vanilla metal impact and ricochet sounds")
	TEST_ASSERT(!non_ballistic_ricochet_round.should_play_armor_ricochet_sound(wall_test_turf), "Non-ballistic projectiles should not use armor ricochet audio")
	TEST_ASSERT(!non_ballistic_ricochet_round.should_suppress_default_impact_sounds(wall_test_turf), "Non-ballistic projectiles should keep their original wall impact sound")
	wall_test_turf.ChangeTurf(/turf/closed/wall/mineral/titanium)
	TEST_ASSERT(armor_ricochet_round.should_play_armor_ricochet_sound(wall_test_turf), "Titanium walls should trigger armor ricochet audio")
	TEST_ASSERT(armor_ricochet_round.should_suppress_default_impact_sounds(wall_test_turf), "Titanium walls should suppress the vanilla steel impact sound")
	wall_test_turf.ChangeTurf(/turf/closed/wall/mineral/plastitanium)
	TEST_ASSERT(armor_ricochet_round.should_play_armor_ricochet_sound(wall_test_turf), "Plastitanium walls should trigger armor ricochet audio")
	TEST_ASSERT(armor_ricochet_round.should_suppress_default_impact_sounds(wall_test_turf), "Plastitanium walls should suppress the vanilla steel impact sound")
	wall_test_turf.ChangeTurf(/turf/closed/wall/concrete/reinforced)
	TEST_ASSERT(armor_ricochet_round.should_play_armor_ricochet_sound(wall_test_turf), "Hexacrete walls should count as stronger walls")
	TEST_ASSERT(armor_ricochet_round.should_suppress_default_impact_sounds(wall_test_turf), "Hexacrete walls should suppress the vanilla impact sound")
	wall_test_turf.ChangeTurf(/turf/closed/wall)
	TEST_ASSERT(!armor_ricochet_round.should_play_armor_ricochet_sound(wall_test_turf), "Ordinary walls should not trigger armor ricochet audio")
	TEST_ASSERT(!armor_ricochet_round.should_suppress_default_impact_sounds(wall_test_turf), "Ordinary walls should keep their original impact sound")
	wall_test_turf.ChangeTurf(/turf/closed/wall/concrete)
	TEST_ASSERT(!armor_ricochet_round.should_play_armor_ricochet_sound(wall_test_turf), "Ordinary concrete walls should not trigger armor ricochet audio")
	TEST_ASSERT(!armor_ricochet_round.should_suppress_default_impact_sounds(wall_test_turf), "Ordinary concrete walls should keep their original impact sound")
	wall_test_turf.ChangeTurf(original_wall_test_type)

	var/obj/vehicle/sealed/mecha/ripley/ricochet_mech = allocate(/obj/vehicle/sealed/mecha/ripley, fired_east_turf)
	TEST_ASSERT(armor_ricochet_round.should_play_armor_ricochet_sound(ricochet_mech), "Mechs should trigger armor ricochet audio")
	TEST_ASSERT(armor_ricochet_round.should_suppress_default_impact_sounds(ricochet_mech), "Mechs should not layer generic metal impact over armor ricochet audio")
	QDEL_NULL(ricochet_mech)
	QDEL_NULL(non_ballistic_ricochet_round)
	QDEL_NULL(armor_ricochet_round)

/// Regression coverage for the shield/block check stopping ballistic overpenetration.
/datum/unit_test/tianguan_ballistic_blocking

/datum/unit_test/tianguan_ballistic_blocking/Run()
	var/turf/shooter_turf = run_loc_floor_bottom_left
	var/turf/blocker_turf = get_step(shooter_turf, EAST)
	var/turf/bystander_turf = get_step(blocker_turf, EAST)
	var/mob/living/carbon/human/consistent/blocker = allocate(/mob/living/carbon/human/consistent, blocker_turf)
	var/mob/living/carbon/human/consistent/bystander = allocate(/mob/living/carbon/human/consistent, bystander_turf)
	var/obj/item/shield/riot/blocker_shield = allocate(/obj/item/shield/riot, blocker_turf)
	blocker_shield.block_chance = INFINITY
	blocker.put_in_active_hand(blocker_shield, forced = TRUE)
	blocker.setDir(WEST)

	var/obj/projectile/bullet/c10mm/blocked_round = allocate(/obj/projectile/bullet/c10mm, shooter_turf)
	blocked_round.ricochets_max = 0
	blocked_round.damage = 100
	blocked_round.armour_penetration = 0
	blocked_round.caliber_mm = 100
	blocked_round.leaves_white_trail = FALSE
	TEST_ASSERT(blocked_round.get_ballistic_overpenetration_chance(blocker) >= 99, "The blocked test round should otherwise have a guaranteed overpenetration roll")
	TEST_ASSERT(blocked_round.aim_projectile(blocker, shooter_turf), "The blocked test round should aim at the shield bearer")
	blocked_round.fire()
	for(var/i in 1 to 10)
		if(QDELETED(blocked_round) || blocked_round.deletion_queued || blocker.get_brute_loss() > 0)
			break
		if(blocked_round.loc != shooter_turf && blocked_round.loc != blocker_turf)
			break
		blocked_round.process_movement(ICON_SIZE_ALL * 2)
	TEST_ASSERT(blocker.get_brute_loss() > 0, "The blocked bullet should still reach and hit the shield bearer for chip damage")
	TEST_ASSERT(QDELETED(blocked_round) || blocked_round.deletion_queued, "A full shield block should stop the bullet instead of letting it pierce through")
	TEST_ASSERT_EQUAL(bystander.get_brute_loss(), 0, "A bullet stopped by a shield must not damage the teammate behind the blocker")

/// Regression coverage for the 1.5x projectile speed rule and the remaining firearm fire sound handling.
/datum/unit_test/tianguan_ballistics_speed_and_sounds

/datum/unit_test/tianguan_ballistics_speed_and_sounds/Run()
	var/original_pistol_sound = 'sound/items/weapons/gun/pistol/shot.ogg'
	var/original_revolver_sound = 'sound/items/weapons/gun/revolver/shot_alt.ogg'
	var/original_l6_sound = 'sound/items/weapons/gun/l6/shot.ogg'
	var/original_sniper_sound = 'sound/items/weapons/gun/sniper/shot.ogg'
	var/c20r_sound = 'sound/items/weapons/gun/smg/c-20r.mp3'
	var/hellfire_sound = 'sound/items/weapons/leviathan_fire.mp3'

	// Global projectile speed stays upstream; firearm-fired physical bullets alone receive the 1.5x gun speed boost.
	TEST_ASSERT_EQUAL(SSprojectiles.pixels_per_decisecond, ICON_SIZE_ALL, "Global projectile speed should remain at the upstream value")
	TEST_ASSERT_EQUAL(SSprojectiles.max_pixels_per_tick, ICON_SIZE_ALL * 5, "The existing projectile per-tick safety cap should remain unchanged")

	var/obj/item/gun/ballistic/automatic/pistol/pistol = allocate(/obj/item/gun/ballistic/automatic/pistol)
	TEST_ASSERT_EQUAL(pistol.get_unsuppressed_fire_sound(), original_pistol_sound, "An unsuppressed ballistic pistol should keep its original handgun report")
	TEST_ASSERT_EQUAL(pistol.fire_sound, original_pistol_sound, "The pistol should keep its original fire_sound")
	TEST_ASSERT_NOTEQUAL(pistol.suppressed_sound, original_pistol_sound, "Suppressed pistols should keep their dedicated suppressed sound")
	TEST_ASSERT_EQUAL(pistol.bullet_speed_multiplier, 1.5, "Ballistic firearms should carry the 1.5x bullet speed multiplier")

	// Only gun-fired physical bullets are sped up. Direct/boss bullets and non-bullet projectiles stay at their base speed.
	var/mob/living/carbon/human/consistent/speed_shooter = allocate(/mob/living/carbon/human/consistent)
	var/obj/item/ammo_casing/c9mm/gun_casing = allocate(/obj/item/ammo_casing/c9mm)
	var/gun_base_speed = gun_casing.loaded_projectile.speed
	TEST_ASSERT(gun_casing.loaded_projectile.armor_flag == BULLET, "The firearm speed test casing should load a physical bullet")
	var/gun_integrity_mult = 0.5 + pistol.get_integrity_percentage() * 0.5
	if(gun_integrity_mult >= 0.95)
		gun_integrity_mult = 1
	gun_casing.ready_proj(run_loc_floor_bottom_left, speed_shooter, FALSE, "", pistol)
	TEST_ASSERT(abs(gun_casing.loaded_projectile.speed - gun_base_speed * 1.5 * pistol.projectile_speed_multiplier * gun_integrity_mult) < 0.001, "A physical bullet fired from a ballistic gun should travel 1.5x faster")
	var/obj/item/ammo_casing/c9mm/loose_casing = allocate(/obj/item/ammo_casing/c9mm)
	var/loose_base_speed = loose_casing.loaded_projectile.speed
	loose_casing.ready_proj(run_loc_floor_bottom_left, speed_shooter, FALSE, "", null)
	TEST_ASSERT_EQUAL(loose_casing.loaded_projectile.speed, loose_base_speed, "A projectile not fired from a gun should keep its normal speed")
	var/obj/projectile/bullet/c9mm/direct_bullet = allocate(/obj/projectile/bullet/c9mm)
	TEST_ASSERT_EQUAL(direct_bullet.speed, gun_base_speed, "A direct/boss-style bullet should not inherit the firearm speed boost")
	var/obj/item/ammo_casing/energy/energy_casing = allocate(/obj/item/ammo_casing/energy)
	var/energy_base_speed = energy_casing.loaded_projectile.speed
	energy_casing.ready_proj(run_loc_floor_bottom_left, speed_shooter, FALSE, "", pistol)
	TEST_ASSERT_EQUAL(energy_casing.loaded_projectile.speed, energy_base_speed, "Beams and other non-bullet projectiles should not receive the firearm bullet speed boost")

	var/obj/item/gun/ballistic/automatic/pistol/deagle/deagle = allocate(/obj/item/gun/ballistic/automatic/pistol/deagle)
	TEST_ASSERT_EQUAL(deagle.get_unsuppressed_fire_sound(), deagle.fire_sound, "Pistol subtypes that override fire_sound should keep their own report")

	var/obj/item/gun/ballistic/revolver/revolver = allocate(/obj/item/gun/ballistic/revolver)
	TEST_ASSERT_EQUAL(revolver.get_unsuppressed_fire_sound(), original_revolver_sound, "An unsuppressed ballistic revolver should keep its original report")
	TEST_ASSERT_EQUAL(revolver.fire_sound, original_revolver_sound, "The revolver should keep its original fire_sound")
	TEST_ASSERT_NOTEQUAL(revolver.suppressed_sound, original_revolver_sound, "Suppressed revolvers should keep their dedicated suppressed sound")

	var/obj/item/gun/ballistic/automatic/gyropistol/gyropistol = allocate(/obj/item/gun/ballistic/automatic/gyropistol)
	TEST_ASSERT_EQUAL(gyropistol.get_unsuppressed_fire_sound(), gyropistol.fire_sound, "The gyrojet pistol should keep its original launch sound")

	var/obj/item/gun/ballistic/rifle/boltaction/pipegun/pistol/pipe_pistol = allocate(/obj/item/gun/ballistic/rifle/boltaction/pipegun/pistol)
	TEST_ASSERT_EQUAL(pipe_pistol.get_unsuppressed_fire_sound(), pipe_pistol.fire_sound, "The pipe pistol should keep its original fire_sound")

	var/obj/item/gun/ballistic/automatic/pistol/toy/toy_pistol = allocate(/obj/item/gun/ballistic/automatic/pistol/toy)
	TEST_ASSERT_EQUAL(toy_pistol.get_unsuppressed_fire_sound(), 'sound/items/syringeproj.ogg', "The toy pistol should keep its original sound")

	var/obj/item/gun/ballistic/automatic/pistol/riot/riot_toy_pistol = allocate(/obj/item/gun/ballistic/automatic/pistol/riot)
	TEST_ASSERT_EQUAL(riot_toy_pistol.get_unsuppressed_fire_sound(), 'sound/items/weapons/gun/pistol/shot.ogg', "The foam riot pistol should keep its original sound")

	var/obj/item/gun/ballistic/automatic/pistol/ntusp/hardlight_pistol = allocate(/obj/item/gun/ballistic/automatic/pistol/ntusp)
	TEST_ASSERT_EQUAL(hardlight_pistol.get_unsuppressed_fire_sound(), hardlight_pistol.fire_sound, "The hardlight pistol should keep its original sound")

	var/obj/item/gun/ballistic/automatic/pistol/pepperball/pepperball_gun = allocate(/obj/item/gun/ballistic/automatic/pistol/pepperball)
	TEST_ASSERT_EQUAL(pepperball_gun.get_unsuppressed_fire_sound(), 'sound/effects/pop_expl.ogg', "The pepperball gun should keep its original sound")

	var/obj/item/gun/ballistic/revolver/golden/golden_revolver = allocate(/obj/item/gun/ballistic/revolver/golden)
	TEST_ASSERT_EQUAL(golden_revolver.get_unsuppressed_fire_sound(), 'sound/items/weapons/resonator_blast.ogg', "The golden revolver should keep its original sound")

	var/obj/item/gun/ballistic/revolver/shotgun_revolver/shotgun_revolver = allocate(/obj/item/gun/ballistic/revolver/shotgun_revolver)
	TEST_ASSERT_EQUAL(shotgun_revolver.get_unsuppressed_fire_sound(), 'modular_skyrat/modules/sec_haul/sound/revolver_fire.ogg', "The shotgun revolver should keep its original sound")

	var/obj/item/gun/ballistic/revolver/c38/detective/detective_revolver = allocate(/obj/item/gun/ballistic/revolver/c38/detective)
	TEST_ASSERT_EQUAL(detective_revolver.get_unsuppressed_fire_sound(), detective_revolver.initial_fire_sound, "The detective revolver should start with its .38 report")
	detective_revolver.fire_sound = detective_revolver.alternative_fire_sound
	TEST_ASSERT_EQUAL(detective_revolver.get_unsuppressed_fire_sound(), detective_revolver.alternative_fire_sound, "Switching the detective revolver to .357 should also switch its fire sound")

	var/obj/item/gun/ballistic/revolver/grenadelauncher/grenade_launcher = allocate(/obj/item/gun/ballistic/revolver/grenadelauncher)
	TEST_ASSERT_EQUAL(grenade_launcher.get_unsuppressed_fire_sound(), 'sound/items/weapons/gun/general/grenade_launch.ogg', "The grenade launcher should keep its original sound")

	var/obj/item/gun/ballistic/revolver/peashooter/peashooter = allocate(/obj/item/gun/ballistic/revolver/peashooter)
	TEST_ASSERT_EQUAL(peashooter.get_unsuppressed_fire_sound(), 'sound/items/weapons/peashoot.ogg', "The peashooter should keep its original sound")

	var/obj/item/gun/ballistic/automatic/pistol/plasma_thrower/plasma_pistol = allocate(/obj/item/gun/ballistic/automatic/pistol/plasma_thrower)
	TEST_ASSERT_EQUAL(plasma_pistol.get_unsuppressed_fire_sound(), 'modular_zubbers/sound/weapons/incinerate.ogg', "The plasma pistol should keep its original sound")

	var/obj/item/gun/ballistic/automatic/l6_saw/l6_saw = allocate(/obj/item/gun/ballistic/automatic/l6_saw)
	TEST_ASSERT_EQUAL(l6_saw.fire_sound, original_l6_sound, "The L6 SAW should keep its original L6 report")
	TEST_ASSERT_EQUAL(l6_saw.get_unsuppressed_fire_sound(), original_l6_sound, "The L6 SAW should play its original fire_sound")

	var/obj/item/gun/ballistic/rifle/sniper_rifle/sniper_rifle = allocate(/obj/item/gun/ballistic/rifle/sniper_rifle)
	TEST_ASSERT_EQUAL(sniper_rifle.get_unsuppressed_fire_sound(), original_sniper_sound, "The anti-materiel sniper rifle should keep its original sniper report")
	TEST_ASSERT_EQUAL(sniper_rifle.fire_sound, original_sniper_sound, "The sniper rifle should keep its original fire_sound")
	TEST_ASSERT_NOTEQUAL(sniper_rifle.suppressed_sound, original_sniper_sound, "Suppressed sniper rifles should keep their dedicated suppressed sound")

	var/obj/item/gun/ballistic/rifle/sniper_rifle/syndicate/syndicate_sniper = allocate(/obj/item/gun/ballistic/rifle/sniper_rifle/syndicate)
	TEST_ASSERT_EQUAL(syndicate_sniper.get_unsuppressed_fire_sound(), syndicate_sniper.fire_sound, "Syndicate sniper rifle variants should keep their own report")

	var/obj/item/gun/ballistic/automatic/sniper_rifle/auto_sniper = allocate(/obj/item/gun/ballistic/automatic/sniper_rifle)
	TEST_ASSERT_EQUAL(auto_sniper.get_unsuppressed_fire_sound(), auto_sniper.fire_sound, "The automatic sniper rifle should keep its own report")

	var/obj/item/gun/ballistic/automatic/sniper_rifle/modular/syndicate/modular_sniper = allocate(/obj/item/gun/ballistic/automatic/sniper_rifle/modular/syndicate)
	TEST_ASSERT_EQUAL(modular_sniper.get_unsuppressed_fire_sound(), modular_sniper.fire_sound, "Sniper rifle subtypes with custom fire sounds should keep them")
	TEST_ASSERT_EQUAL(modular_sniper.fire_sound, 'modular_skyrat/modules/aesthetics/guns/sound/sniperrifle.ogg', "The modular sniper rifle should keep its custom fire_sound data")

	var/obj/item/gun/ballistic/automatic/lahti/lahti = allocate(/obj/item/gun/ballistic/automatic/lahti)
	TEST_ASSERT_EQUAL(lahti.get_unsuppressed_fire_sound(), lahti.fire_sound, "The Lahti anti-tank rifle should keep its own report")

	var/obj/item/gun/ballistic/automatic/wylom/wylom = allocate(/obj/item/gun/ballistic/automatic/wylom)
	TEST_ASSERT_EQUAL(wylom.get_unsuppressed_fire_sound(), wylom.fire_sound, "The Wyłom anti-materiel rifle should keep its own report")

	var/obj/item/gun/ballistic/rifle/lionhunter/lionhunter = allocate(/obj/item/gun/ballistic/rifle/lionhunter)
	TEST_ASSERT_EQUAL(lionhunter.get_unsuppressed_fire_sound(), lionhunter.fire_sound, "The Lionhunter rifle should keep its own report")

	var/obj/item/gun/ballistic/rifle/lionhunter/clockwork/brass_rifle = allocate(/obj/item/gun/ballistic/rifle/lionhunter/clockwork)
	TEST_ASSERT_EQUAL(brass_rifle.get_unsuppressed_fire_sound(), brass_rifle.fire_sound, "The clockwork brass rifle should keep its own report")

	var/obj/item/gun/ballistic/rifle/pulse_sniper/pulse_sniper = allocate(/obj/item/gun/ballistic/rifle/pulse_sniper)
	TEST_ASSERT_EQUAL(pulse_sniper.get_unsuppressed_fire_sound(), 'modular_tianguan/modules/faction_heliostatic/assets/modules/modular_weapons/sounds/pulse_shoot.ogg', "The pulse sniper should keep its original energy sound")

	var/obj/item/gun/ballistic/rifle/boltaction/pipegun/pipegun = allocate(/obj/item/gun/ballistic/rifle/boltaction/pipegun)
	TEST_ASSERT_EQUAL(pipegun.get_unsuppressed_fire_sound(), 'sound/items/weapons/gun/sniper/shot.ogg', "The pipegun should keep its original sound")

	var/obj/item/gun/ballistic/automatic/c20r/c20r = allocate(/obj/item/gun/ballistic/automatic/c20r)
	TEST_ASSERT(c20r.is_c20r_smg(), "The C-20r SMG should be treated as a C-20r")
	TEST_ASSERT_EQUAL(c20r.get_unsuppressed_fire_sound(), c20r_sound, "The C-20r SMG should use the supplied C-20r sound")
	TEST_ASSERT_EQUAL(c20r.fire_sound, 'sound/items/weapons/gun/smg/shot.ogg', "The C-20r override should not overwrite the base fire_sound")
	TEST_ASSERT_NOTEQUAL(c20r.suppressed_sound, c20r_sound, "Suppressed C-20r SMGs should keep their dedicated suppressed sound")

	var/obj/item/gun/ballistic/automatic/c20r/unrestricted/unrestricted_c20r = allocate(/obj/item/gun/ballistic/automatic/c20r/unrestricted)
	TEST_ASSERT_EQUAL(unrestricted_c20r.get_unsuppressed_fire_sound(), c20r_sound, "C-20r SMG variants should use the supplied C-20r sound")

	var/obj/item/gun/ballistic/automatic/c20r/toy/toy_c20r = allocate(/obj/item/gun/ballistic/automatic/c20r/toy)
	TEST_ASSERT(!toy_c20r.is_c20r_smg(), "The toy C-20r should not use the real C-20r sound")
	TEST_ASSERT_EQUAL(toy_c20r.get_unsuppressed_fire_sound(), 'sound/items/weapons/gun/smg/shot.ogg', "The toy C-20r should keep its original sound")

	var/obj/item/gun/ballistic/automatic/proto/saber_smg = allocate(/obj/item/gun/ballistic/automatic/proto)
	TEST_ASSERT(!saber_smg.is_c20r_smg(), "Other SMGs should not be treated as C-20r SMGs")
	TEST_ASSERT_EQUAL(saber_smg.get_unsuppressed_fire_sound(), 'sound/items/weapons/gun/smg/shot.ogg', "Other SMGs should keep their original sound")

	var/obj/item/gun/energy/laser/hellgun/hellfire = allocate(/obj/item/gun/energy/laser/hellgun)
	TEST_ASSERT_EQUAL(hellfire.fire_sound, hellfire_sound, "The Type 4 hellfire laser gun should use the supplied hellfire sound")

	var/obj/item/gun/energy/laser/captain/antique_laser = allocate(/obj/item/gun/energy/laser/captain)
	TEST_ASSERT_NOTEQUAL(antique_laser.fire_sound, hellfire_sound, "Other guns firing hellfire ammunition should keep their own fire sound")
	TEST_ASSERT_EQUAL(antique_laser.fire_sound, antique_laser.ammo_type[antique_laser.select].fire_sound, "The antique laser gun should keep its casing-defined fire sound")

/// Regression coverage for the new ballistic metal impact cues, special-material exclusions and 20% volume boost.
/datum/unit_test/tianguan_ballistic_metal_impact

/datum/unit_test/tianguan_ballistic_metal_impact/Run()
	var/turf/projectile_turf = run_loc_floor_bottom_left
	var/turf/test_turf = get_step(projectile_turf, NORTH)
	var/original_turf_type = test_turf.type

	TEST_ASSERT_EQUAL(length(GLOB.ballistic_metal_impact_sounds), 5, "The five existing ricochet sounds should be reused for metal impacts")
	var/datum/sound_effect/ricochet_sfx = GLOB.sfx_datum_by_key[SFX_RICOCHET]
	TEST_ASSERT_NOTNULL(ricochet_sfx, "The existing SFX_RICOCHET sound key should be registered")
	if(ricochet_sfx)
		for(var/metal_sound as anything in GLOB.ballistic_metal_impact_sounds)
			TEST_ASSERT(metal_sound in ricochet_sfx.file_paths, "Metal impact sound [metal_sound] should reuse one of the existing SFX_RICOCHET files")

	var/obj/projectile/bullet/c9mm/metal_round = allocate(/obj/projectile/bullet/c9mm, projectile_turf)
	var/obj/projectile/bullet/c22ls/non_ballistic_round = allocate(/obj/projectile/bullet/c22ls, projectile_turf)

	// Doors and reinforced tables are ordinary metal structures and should use the new metal impact cue.
	var/obj/machinery/door/airlock/metal_door = allocate(/obj/machinery/door/airlock, test_turf)
	TEST_ASSERT_EQUAL(metal_door.impact_sound, SFX_BULLET_IMPACT_METAL, "A standard airlock should use the default metal impact category")
	TEST_ASSERT(metal_round.uses_ballistic_metal_impact_sound(metal_door), "Ballistic bullets should use the new metal impact cue on metal doors")
	var/metal_door_sound = metal_round.get_impact_sound(metal_door)
	TEST_ASSERT(metal_door_sound in GLOB.ballistic_metal_impact_sounds, "Metal doors should resolve to one of the new metal impact sounds")
	TEST_ASSERT_EQUAL(round(metal_round.get_impact_sound_volume(metal_door)), round(min(metal_round.vol_by_damage() * 1.2, 100)), "New metal impact sounds on doors should be 20% louder")
	QDEL_NULL(metal_door)

	var/obj/structure/table/reinforced/metal_table = allocate(/obj/structure/table/reinforced, test_turf)
	TEST_ASSERT_EQUAL(metal_table.impact_sound, SFX_BULLET_IMPACT_METAL, "A reinforced table should use the default metal impact category")
	TEST_ASSERT(metal_round.uses_ballistic_metal_impact_sound(metal_table), "Ballistic bullets should use the new metal impact cue on reinforced tables")
	var/metal_table_sound = metal_round.get_impact_sound(metal_table)
	TEST_ASSERT(metal_table_sound in GLOB.ballistic_metal_impact_sounds, "Reinforced tables should resolve to one of the new metal impact sounds")
	TEST_ASSERT_EQUAL(round(metal_round.get_impact_sound_volume(metal_table)), round(min(metal_round.vol_by_damage() * 1.2, 100)), "New metal impact sounds on reinforced tables should be 20% louder")
	QDEL_NULL(metal_table)

	var/obj/structure/table/glass/glass_table = allocate(/obj/structure/table/glass, test_turf)
	TEST_ASSERT_EQUAL(glass_table.impact_sound, SFX_BULLET_IMPACT_GLASS, "A glass table should keep its glass impact category")
	TEST_ASSERT(!metal_round.uses_ballistic_metal_impact_sound(glass_table), "Glass tables should not use the new metal impact cue")
	TEST_ASSERT_EQUAL(metal_round.get_impact_sound(glass_table), SFX_BULLET_IMPACT_GLASS, "Glass tables should keep their glass impact sound")
	TEST_ASSERT_EQUAL(round(metal_round.get_impact_sound_volume(glass_table)), round(metal_round.vol_by_damage()), "Special-material impact volumes should not be boosted")
	QDEL_NULL(glass_table)

	// Ordinary metal walls use the new cue; wood keeps its material sound and legacy wall hitsound.
	test_turf.ChangeTurf(/turf/closed/wall)
	TEST_ASSERT(metal_round.uses_ballistic_metal_impact_sound(test_turf), "Ordinary metal walls should use the new metal impact cue")
	var/metal_wall_sound = metal_round.get_impact_sound(test_turf)
	TEST_ASSERT(metal_wall_sound in GLOB.ballistic_metal_impact_sounds, "Ordinary metal walls should resolve to one of the new metal impact sounds")
	TEST_ASSERT_EQUAL(round(metal_round.get_impact_sound_volume(test_turf)), round(min(metal_round.vol_by_damage() * 1.2, 100)), "New metal impact sounds on walls should be 20% louder")
	TEST_ASSERT(metal_round.should_suppress_default_wall_hitsound(test_turf), "Ordinary metal walls should skip the legacy ricochet layer when using the new metal cue")
	TEST_ASSERT(!metal_round.should_suppress_default_impact_sounds(test_turf), "Ordinary metal walls should still play their new metal impact cue")
	TEST_ASSERT(!non_ballistic_round.uses_ballistic_metal_impact_sound(test_turf), "Non-ballistic bullets should not use the new metal impact cue")
	TEST_ASSERT_EQUAL(non_ballistic_round.get_impact_sound(test_turf), SFX_BULLET_IMPACT_METAL, "Non-ballistic bullets should keep the legacy metal impact sound")
	TEST_ASSERT(!non_ballistic_round.should_suppress_default_wall_hitsound(test_turf), "Non-ballistic bullets should keep the legacy wall hitsound")
	TEST_ASSERT_EQUAL(round(non_ballistic_round.get_impact_sound_volume(test_turf)), round(non_ballistic_round.vol_by_damage()), "Non-ballistic impact volumes should not be boosted")

	test_turf.ChangeTurf(/turf/closed/wall/mineral/wood)
	TEST_ASSERT_EQUAL(test_turf.impact_sound, SFX_BULLET_IMPACT_WOOD, "Wooden walls should keep their wood impact category")
	TEST_ASSERT(!metal_round.uses_ballistic_metal_impact_sound(test_turf), "Wooden walls should not use the new metal impact cue")
	TEST_ASSERT_EQUAL(metal_round.get_impact_sound(test_turf), SFX_BULLET_IMPACT_WOOD, "Wooden walls should keep their wood impact sound")
	TEST_ASSERT(!metal_round.should_suppress_default_wall_hitsound(test_turf), "Wooden walls should keep their legacy wall hitsound")
	TEST_ASSERT_EQUAL(round(metal_round.get_impact_sound_volume(test_turf)), round(metal_round.vol_by_damage()), "Wooden wall impact volume should not be boosted")

	test_turf.ChangeTurf(/turf/closed/wall/r_wall)
	TEST_ASSERT(metal_round.should_suppress_default_impact_sounds(test_turf), "Reinforced walls should still suppress all legacy impact layers for the armor ricochet cue")
	test_turf.ChangeTurf(original_turf_type)

	QDEL_NULL(non_ballistic_round)
	QDEL_NULL(metal_round)
