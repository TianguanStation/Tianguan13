/// Regression tests for visual-center orbiting, body-size radius scaling, and DMRun pixel-step sync.
/datum/unit_test/orbit_centering

/datum/unit_test/orbit_centering/Run()
	var/turf/bl = run_loc_floor_bottom_left
	var/turf/center = locate(bl.x + 2, bl.y + 2, bl.z)
	TEST_ASSERT_NOTNULL(center, "Expected valid center turf in test arena.")

	var/mob/living/carbon/human/target = allocate(/mob/living/carbon/human/consistent, center)
	var/mob/dead/observer/ghost = allocate(/mob/dead/observer, center)

	// 1. Baseline 1.0x standing human: zero extra center shift, standard 24px radius.
	ghost.ManualFollow(target)
	TEST_ASSERT_NOTNULL(ghost.orbiting, "Ghost should be orbiting baseline 1.0x human.")
	TEST_ASSERT_EQUAL(ghost.pixel_x, ghost.base_pixel_x, "Baseline 1.0x human orbit should keep pixel_x at base.")
	TEST_ASSERT_EQUAL(ghost.pixel_y, ghost.base_pixel_y, "Baseline 1.0x human orbit should keep pixel_y at base.")
	TEST_ASSERT_EQUAL(ghost.orbiting.get_orbiter_effective_radius(ghost), 24, "Baseline 1.0x 32x32 human orbit radius should be 24px.")

	// 2. Dynamic mid-orbit growth to 2.0x: visual center shifts up +16px and radius doubles to 48px.
	target.update_transform(2)
	TEST_ASSERT_EQUAL(target.current_size, 2, "Target current_size should be 2.")
	TEST_ASSERT_EQUAL(ghost.pixel_x, ghost.base_pixel_x, "2.0x standing human orbit pixel_x should stay centered.")
	TEST_ASSERT_EQUAL(ghost.pixel_y, ghost.base_pixel_y + 16, "2.0x standing human orbit pixel_y should track +16px vertical transform translation.")
	TEST_ASSERT_EQUAL(ghost.orbiting.get_orbiter_effective_radius(ghost), 48, "2.0x human orbit radius should scale to 48px.")

	// 3. Dynamic mid-orbit shrink to 0.5x: visual center shifts down -8px and radius clamps to 0.75x (18px).
	target.update_transform(0.25)
	TEST_ASSERT_EQUAL(target.current_size, 0.5, "Target current_size should be 0.5.")
	TEST_ASSERT_EQUAL(ghost.pixel_y, ghost.base_pixel_y - 8, "0.5x standing human orbit pixel_y should track -8px vertical transform translation.")
	TEST_ASSERT_EQUAL(ghost.orbiting.get_orbiter_effective_radius(ghost), 18, "0.5x human orbit radius should clamp to 0.75x (18px).")

	// 4. Grow back to 2.0x and test lying down + standing up + living pixel offsets.
	target.update_transform(4)
	TEST_ASSERT_EQUAL(ghost.pixel_y, ghost.base_pixel_y + 16, "2.0x standing human orbit pixel_y should return to +16px.")
	target.set_lying_angle(90)
	TEST_ASSERT_EQUAL(ghost.pixel_y, ghost.base_pixel_y + target.pixel_y + target.pixel_z, "Lying 2.0x human has transform.f == 0, so orbit pixel_y should align with lying body pixel offset.")
	target.set_lying_angle(0)
	TEST_ASSERT_EQUAL(ghost.pixel_y, ghost.base_pixel_y + 16, "Standing 2.0x human orbit pixel_y should return to +16px.")

	target.add_offsets("orbit_test", x_add = 5, y_add = -4, animate = FALSE)
	TEST_ASSERT_EQUAL(ghost.pixel_x, ghost.base_pixel_x + 5, "Orbit pixel_x should follow target living pixel_x offset.")
	TEST_ASSERT_EQUAL(ghost.pixel_y, ghost.base_pixel_y + 12, "Orbit pixel_y should combine target transform.f (+16) and pixel_y offset (-4).")
	target.remove_offsets("orbit_test", animate = FALSE)
	TEST_ASSERT_EQUAL(ghost.pixel_x, ghost.base_pixel_x, "Removing target offset should restore orbit pixel_x.")
	TEST_ASSERT_EQUAL(ghost.pixel_y, ghost.base_pixel_y + 16, "Removing target offset should restore orbit pixel_y to +16px.")

	// 5. Entering a container on the SAME turf switches visual_anchor to the container (aligning to its sprite center, e.g. +8px for a 32x48 closet, and 24px radius), and exiting restores 2.0x human centering.
	var/obj/structure/closet/locker = allocate(/obj/structure/closet, center)
	var/list/locker_dims = get_icon_dimensions(locker.icon)
	var/expected_locker_dy = round(locker.pixel_y + locker.pixel_z + (locker_dims["height"] - ICON_SIZE_Y) * 0.5, 1)
	target.forceMove(locker)
	TEST_ASSERT_EQUAL(ghost.orbiting.get_tracked_visual_anchor(), locker, "Orbit visual_anchor should switch to containing closet.")
	TEST_ASSERT_EQUAL(ghost.pixel_y, ghost.base_pixel_y + expected_locker_dy, "Orbit center inside closet should align to closet's visual center.")
	TEST_ASSERT_EQUAL(ghost.orbiting.get_orbiter_effective_radius(ghost), 24, "Orbit radius inside non-living closet should revert to 24px.")
	target.forceMove(center)
	TEST_ASSERT_EQUAL(ghost.orbiting.get_tracked_visual_anchor(), target, "Orbit visual_anchor should return to target after exiting closet.")
	TEST_ASSERT_EQUAL(ghost.pixel_y, ghost.base_pixel_y + 16, "Orbit center should restore +16px after exiting closet.")
	TEST_ASSERT_EQUAL(ghost.orbiting.get_orbiter_effective_radius(ghost), 48, "Orbit radius should restore 48px after exiting closet.")

	// 6. Transferring observers to a differently sized target re-centers and re-scales cleanly.
	var/mob/living/carbon/human/mini_target = allocate(/mob/living/carbon/human/consistent, locate(bl.x + 3, bl.y + 2, bl.z))
	mini_target.update_transform(0.5)
	target.transfer_observers_to(mini_target)
	TEST_ASSERT_EQUAL(ghost.loc, mini_target.loc, "Transferred ghost should move to new target's turf.")
	TEST_ASSERT_EQUAL(ghost.pixel_y, ghost.base_pixel_y - 8, "Transferred ghost should re-center to mini target (-8px).")
	TEST_ASSERT_EQUAL(ghost.orbiting.get_orbiter_effective_radius(ghost), 18, "Transferred ghost should re-scale radius to mini target (18px).")

	// 7. Ending orbit cleanly restores ghost pixel_x, pixel_y, and orbiting state.
	ghost.orbiting.end_orbit(ghost)
	TEST_ASSERT_NULL(ghost.orbiting, "Ghost should no longer be orbiting after end_orbit.")
	TEST_ASSERT_EQUAL(ghost.pixel_x, ghost.base_pixel_x, "end_orbit must restore ghost pixel_x.")
	TEST_ASSERT_EQUAL(ghost.pixel_y, ghost.base_pixel_y, "end_orbit must restore ghost pixel_y.")

	// 8. Non-living centered 96x96 energy ball (pixel_x = -32, pixel_y = -32) keeps zero extra offset for a 32x32 ghost.
	var/obj/energy_ball/tesla = allocate(/obj/energy_ball, center)
	ghost.ManualFollow(tesla)
	TEST_ASSERT_EQUAL(ghost.pixel_x, ghost.base_pixel_x, "Centered 96x96 energy ball should have 0 X center offset.")
	TEST_ASSERT_EQUAL(ghost.pixel_y, ghost.base_pixel_y, "Centered 96x96 energy ball should have 0 Y center offset.")
	ghost.orbiting.end_orbit(ghost)

#ifdef DMRUN
	// 9. DMRun pixel movement sync: intra-tile steps, turf crossings, container steps, and end_orbit reset.
	if(dmrun_cell_movement_enabled())
		var/mob/living/carbon/human/walker = allocate(/mob/living/carbon/human/consistent, center)
		dmrun_set_cell_step(walker, 0, 0)
		ghost.ManualFollow(walker)
		TEST_ASSERT_EQUAL(ghost.step_x, 0, "Initial ghost step_x should match walker.")
		TEST_ASSERT_EQUAL(ghost.step_y, 0, "Initial ghost step_y should match walker.")

		walker.dmrun_step_direction(EAST, 10)
		TEST_ASSERT_EQUAL(ghost.loc, walker.loc, "Ghost should stay on walker turf after intra-tile step.")
		TEST_ASSERT_EQUAL(ghost.step_x, walker.step_x, "Ghost step_x must sync with walker intra-tile step_x.")
		TEST_ASSERT_EQUAL(ghost.step_y, walker.step_y, "Ghost step_y must sync with walker intra-tile step_y.")
		TEST_ASSERT(walker.step_x > 0, "Walker should have positive step_x after stepping EAST 10px.")

		// Cross into the eastern turf with non-zero step_x.
		walker.dmrun_step_direction(EAST, 12)
		TEST_ASSERT_EQUAL(ghost.loc, walker.loc, "Ghost should follow walker across turf boundary.")
		TEST_ASSERT_EQUAL(ghost.step_x, walker.step_x, "Ghost step_x must stay synced across turf boundary.")
		TEST_ASSERT_EQUAL(ghost.step_y, walker.step_y, "Ghost step_y must stay synced across turf boundary.")

		// Entering a container and stepping the container keeps ghost synced to container's step_x/step_y.
		var/obj/structure/closet/mobile_locker = allocate(/obj/structure/closet, walker.loc)
		dmrun_set_cell_step(mobile_locker, 0, 0)
		walker.forceMove(mobile_locker)
		mobile_locker.dmrun_step_direction(NORTH, 9)
		TEST_ASSERT_EQUAL(ghost.loc, mobile_locker.loc, "Ghost should follow moving container turf.")
		TEST_ASSERT_EQUAL(ghost.step_x, mobile_locker.step_x, "Ghost step_x must sync with moving container.")
		TEST_ASSERT_EQUAL(ghost.step_y, mobile_locker.step_y, "Ghost step_y must sync with moving container.")

		// Ending orbit resets ghost step_x/step_y cleanly back to 0.
		ghost.orbiting.end_orbit(ghost)
		TEST_ASSERT_EQUAL(ghost.step_x, 0, "end_orbit must reset ghost step_x to 0.")
		TEST_ASSERT_EQUAL(ghost.step_y, 0, "end_orbit must reset ghost step_y to 0.")
#endif
