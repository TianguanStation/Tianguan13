/// Regression coverage for the faction-specific cyborg movement sounds.
/datum/unit_test/tianguan_borg_footsteps

/datum/unit_test/tianguan_borg_footsteps/Run()
	var/mob/living/silicon/robot/standard = allocate(/mob/living/silicon/robot, run_loc_floor_bottom_left)
	var/list/standard_steps = get_attached_footsteps(standard)
	TEST_ASSERT_EQUAL(length(standard_steps), 1, "A standard cyborg should have exactly one movement footstep element")
	TEST_ASSERT_EQUAL(standard_steps[1], FOOTSTEP_ROBOT_BORG, "A standard cyborg should use the borgwalk1 footstep")
	TEST_ASSERT(!standard.is_syndicate_borg(), "A standard cyborg should not use syndicate footsteps")

	// Switching an existing cyborg to a syndicate model must replace the footstep, not layer a second one.
	var/obj/item/robot_model/default_model = standard.model
	var/obj/item/robot_model/syndicate/syndicate_model = new(standard)
	standard.model = syndicate_model
	standard.update_borg_footsteps()
	var/list/syndicate_steps = get_attached_footsteps(standard)
	TEST_ASSERT_EQUAL(length(syndicate_steps), 1, "A syndicate cyborg should have exactly one movement footstep element")
	TEST_ASSERT_EQUAL(syndicate_steps[1], FOOTSTEP_ROBOT_SYNDICATE, "A syndicate cyborg should use the borgwalk3 footstep")
	TEST_ASSERT(standard.is_syndicate_borg(), "A cyborg with a syndicate model should be recognized as syndicate")

	// Restore the original model before the test allocation is cleaned up.
	standard.model = default_model
	standard.update_borg_footsteps()
	qdel(syndicate_model)

/datum/unit_test/tianguan_borg_footsteps/proc/get_attached_footsteps(mob/living/silicon/robot/cyborg)
	var/list/attached = list()
	for(var/key, value in SSdcs.elements_by_type)
		var/datum/element/footstep/step = value
		if(!istype(step) || !(cyborg in step.steps_for_living))
			continue
		attached += step.footstep_type
	return attached
