/// Regression coverage for the UAR Marine modsuit's heavy deployed-boot footsteps.
/datum/unit_test/tianguan_uar_marine_footsteps

/datum/unit_test/tianguan_uar_marine_footsteps/Run()
	var/obj/item/mod/control/pre_equipped/uar_marine/marine = allocate(/obj/item/mod/control/pre_equipped/uar_marine, run_loc_floor_bottom_left)
	var/obj/item/clothing/shoes/mod/marine_boots = get_boots(marine)
	TEST_ASSERT_NOTNULL(marine_boots, "The UAR Marine modsuit should have a boots part")

	var/datum/component/shoe_footstep/marine_step = marine_boots.GetComponent(/datum/component/shoe_footstep)
	TEST_ASSERT_NOTNULL(marine_step, "Deployed UAR Marine boots should have a footstep component")
	TEST_ASSERT_EQUAL(length(marine_step.sounds), 1, "UAR Marine boots should use one footstep sound")
	TEST_ASSERT_EQUAL(marine_step.sounds[1], 'modular_tianguan/modules/uar_marine_modsuit/sound/largethud.wav', "UAR Marine boots should use the largethud sound")
	TEST_ASSERT_EQUAL(marine_step.volume, 50, "UAR Marine boot volume should match the other MOD boots")

	marine.update_speed()
	marine_step = marine_boots.GetComponent(/datum/component/shoe_footstep)
	TEST_ASSERT_EQUAL(length(marine_step.sounds), 1, "Refreshing speed should replace the footstep component without stacking sounds")
	TEST_ASSERT_EQUAL(marine_step.sounds[1], 'modular_tianguan/modules/uar_marine_modsuit/sound/largethud.wav', "Speed refreshes should not restore the generic rigstep sound on UAR Marine boots")

	var/obj/item/mod/control/pre_equipped/standard/standard = allocate(/obj/item/mod/control/pre_equipped/standard, run_loc_floor_bottom_left)
	var/obj/item/clothing/shoes/mod/standard_boots = get_boots(standard)
	TEST_ASSERT_NOTNULL(standard_boots, "The standard modsuit should have a boots part")
	var/datum/component/shoe_footstep/standard_step = standard_boots.GetComponent(/datum/component/shoe_footstep)
	TEST_ASSERT_NOTNULL(standard_step, "Standard MOD boots should still use the generic footstep component")
	TEST_ASSERT_NOTEQUAL(standard_step.sounds[1], 'modular_tianguan/modules/uar_marine_modsuit/sound/largethud.wav', "The UAR Marine sound should not leak onto other modsuit themes")

/datum/unit_test/tianguan_uar_marine_footsteps/proc/get_boots(obj/item/mod/control/mod)
	for(var/obj/item/part as anything in mod.get_parts())
		if(istype(part, /obj/item/clothing/shoes/mod))
			return part
	return null
