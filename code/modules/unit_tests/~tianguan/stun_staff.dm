/// Regression coverage for the stun staff projectile-blocking and self-hit changes.
/datum/unit_test/tianguan_stun_staff

/datum/unit_test/tianguan_stun_staff/Run()
	var/mob/living/carbon/human/consistent/attacker = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	var/mob/living/carbon/human/consistent/target = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	ADD_TRAIT(attacker, TRAIT_PERFECT_ATTACKER, TRAIT_SOURCE_UNIT_TESTS)

	var/obj/item/melee/baton/security/staff/loaded/staff = allocate(/obj/item/melee/baton/security/staff/loaded)
	TEST_ASSERT_EQUAL(staff.self_hit_chance, 1, "The stun staff should have a 1% chance to strike its wielder")
	TEST_ASSERT(!staff.can_block_projectiles, "The standard stun staff must not allow projectile blocking")

	// Even at maximum block chance, projectiles must pass straight through the standard stun staff.
	staff.block_chance = 100
	TEST_ASSERT(!staff.hit_reaction(attacker, null, "the attack", staff.block_chance, 0, PROJECTILE_ATTACK), \
		"The stun staff must not block projectiles")
	TEST_ASSERT(staff.hit_reaction(attacker, null, "the attack", staff.block_chance, 0, MELEE_ATTACK), \
		"The stun staff should still be able to block melee attacks")

	// Magna-staff (/staff/prime) must preserve its projectile blocking and 0% self-hit chance.
	var/obj/item/melee/baton/security/staff/prime/loaded/prime_staff = allocate(/obj/item/melee/baton/security/staff/prime/loaded)
	TEST_ASSERT_EQUAL(prime_staff.self_hit_chance, 0, "The Magna-staff must not have the stun staff fumble chance")
	TEST_ASSERT(prime_staff.can_block_projectiles, "The Magna-staff must retain projectile blocking")
	TEST_ASSERT(prime_staff.hit_reaction(attacker, null, "the attack", 125, 0, PROJECTILE_ATTACK), \
		"The Magna-staff must still be able to block projectiles")

	attacker.put_in_active_hand(staff)
	staff.self_hit_chance = 100

	// Turned-off stun staff must never magically drain stamina via fumble (neither on help click nor on floor click).
	TEST_ASSERT(!staff.active, "Stun staff should start turned off")
	attacker.set_combat_mode(FALSE)
	click_wrapper(attacker, target)
	TEST_ASSERT_EQUAL(attacker.get_stamina_loss(), 0, "Inactive help-mode click must not fumble")
	attacker.set_combat_mode(TRUE)
	click_wrapper(attacker, run_loc_floor_bottom_left)
	TEST_ASSERT_EQUAL(attacker.get_stamina_loss(), 0, "Clicking a non-living turf must not fumble")

	// Activate stun staff: clicking non-living turf still must not fumble, while attacking a living target must.
	staff.turn_on(attacker)
	TEST_ASSERT(staff.active, "Stun staff should be active after turn_on()")
	click_wrapper(attacker, run_loc_floor_bottom_left)
	TEST_ASSERT_EQUAL(attacker.get_stamina_loss(), 0, "Active click on a non-living turf must not fumble")

	var/charge_before = staff.cell.charge
	click_wrapper(attacker, target)

	TEST_ASSERT_EQUAL(target.get_stamina_loss(), 0, "A fumbled stun staff attack must not damage its intended target")
	TEST_ASSERT_EQUAL(target.get_brute_loss(), 0, "A fumbled stun staff attack must not deal brute damage to its intended target")
	TEST_ASSERT_EQUAL(attacker.get_stamina_loss(), attacker.max_stamina, "A stun staff fumble should completely drain its wielder's stamina")
	TEST_ASSERT(attacker.has_status_effect(/datum/status_effect/incapacitating/stamcrit), \
		"A stun staff fumble should leave its wielder in stamina crit")
	TEST_ASSERT(staff.cell.charge < charge_before, "An active stun staff fumble should consume cell charge")
