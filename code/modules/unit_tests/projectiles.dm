///Tests all projectiles that none of them are phasing.
/datum/unit_test/projectile_movetypes

/datum/unit_test/projectile_movetypes/Run()
	for(var/obj/projectile/projectile as anything in typesof(/obj/projectile))
		if(initial(projectile.movement_type) & PHASING)
			TEST_FAIL("[projectile] has default movement type PHASING. Piercing projectiles should be done using the projectile piercing system, not movement_types!")

///Shoots a victim with a gun to ensure the gun properly loads and the victim take the correct amount of damage.
/datum/unit_test/gun_go_bang

/datum/unit_test/gun_go_bang/Run()
	// test is for a ballistic gun that starts loaded + chambered
	var/obj/item/gun/ballistic/test_gun = allocate(/obj/item/gun/ballistic/automatic/pistol)
	var/mob/living/carbon/human/victim = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/gunner = allocate(/mob/living/carbon/human/consistent)
	ADD_TRAIT(victim, TRAIT_PIERCEIMMUNE, INNATE_TRAIT) // So the human isn't randomly affected by shrapnel
	test_gun.can_misfire = FALSE //just in case

	var/obj/item/ammo_casing/loaded_casing = test_gun.chambered
	TEST_ASSERT(loaded_casing, "Gun started without round chambered, should be loaded")
	var/obj/projectile/loaded_bullet = loaded_casing.loaded_projectile
	TEST_ASSERT(loaded_bullet, "Ammo casing has no loaded bullet")

	gunner.put_in_hands(test_gun, forced=TRUE)
	//SKYRAT EDIT ADDITION BEGIN
	if(test_gun.GetComponent(/datum/component/gun_safety))
		qdel(test_gun.GetComponent(/datum/component/gun_safety))
	loaded_bullet.wound_bonus = CANT_WOUND //Baseline wounding makes things weird
	//SKYRAT EDIT ADDITION END
	gunner.set_combat_mode(FALSE) // just to make sure we know we're not trying to pistol-whip them
	var/expected_damage = loaded_bullet.damage
	loaded_bullet.def_zone = BODY_ZONE_CHEST
	var/did_we_shoot = test_gun.melee_attack_chain(gunner, victim)
	TEST_ASSERT(did_we_shoot, "Gun does not appeared to have successfully fired.")
	TEST_ASSERT_EQUAL(victim.get_brute_loss(), expected_damage, "Victim took incorrect amount of damage, expected [expected_damage], got [victim.get_brute_loss()].")

	var/obj/item/bodypart/expected_part = victim.get_bodypart(BODY_ZONE_CHEST)
	TEST_ASSERT_EQUAL(expected_part.brute_dam, expected_damage, "Intended bodypart took incorrect amount of damage, either it hit another bodypart or armor was incorrectly applied. Expected [expected_damage], got [expected_part.brute_dam].")

#ifdef DMRUN
/datum/unit_test/dmrun_projectile_step_origin/Run()
	var/turf/source_turf = run_loc_floor_bottom_left
	var/turf/target_turf = get_step(source_turf, EAST)
	var/obj/source = allocate(/obj, source_turf)
	var/obj/target = allocate(/obj, target_turf)
	source.step_x = 16
	source.step_y = -16
	target.step_x = -8
	target.step_y = 8

	var/obj/projectile/projectile = allocate(/obj/projectile, source_turf)
	var/list/modifiers = list(ICON_X = "16", ICON_Y = "16")
	TEST_ASSERT(projectile.aim_projectile(target, source, modifiers), "Could not start the pixel-offset projectile")
	TEST_ASSERT_EQUAL(projectile.loc, source_turf, "Half-tile offsets should retain the muzzle's turf")
	TEST_ASSERT_EQUAL(projectile.pixel_x, 16, "Projectile must start at the muzzle's world pixel X")
	TEST_ASSERT_EQUAL(projectile.pixel_y, -16, "Projectile must start at the muzzle's world pixel Y")
	TEST_ASSERT_EQUAL(projectile.angle, ATAN2(24, 8), "Trajectory must account for both the muzzle and the clicked sprite's step offsets")
#endif
