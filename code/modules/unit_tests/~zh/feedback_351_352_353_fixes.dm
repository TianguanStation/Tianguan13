/// Regression unit tests for Feedback Center #351, #352, and #353:
/// - #352: Mecha diagonal movement must normalize facing to 4-way cardinal (EAST/WEST) so
///   diagonal movement turns once and steps smoothly without turn-freeze stalling or 6x battery
///   drain, diagonal wall-sliding must not flip mecha.dir into a repeated turn-freeze,
///   pivot_step mechs (odysseus) must turn once with zero dir churn, and strafe=TRUE must
///   preserve facing across diagonal steps.
/// - #351 & #353: GAGS items (hopcap/beret, CIN surplus, thermomachine) must keep valid non-null
///   icons, CIN surplus GAGS items must use worn_icon surplus_armor.dmi (not *_object.dmi), and
///   chameleon GAGS worn icon lookup must read typepath defaults via :: without runtimes.

/datum/unit_test/feedback_352_mecha_diagonal_movement
	var/dir_change_count = 0

/datum/unit_test/feedback_352_mecha_diagonal_movement/proc/on_mech_dir_change(atom/source, old_dir, new_dir)
	SIGNAL_HANDLER
	if(old_dir != new_dir)
		dir_change_count++

/datum/unit_test/feedback_352_mecha_diagonal_movement/Run()
	var/turf/bl = run_loc_floor_bottom_left
	var/turf/tr = run_loc_floor_top_right
	var/turf/se_corner = locate(tr.x, bl.y, bl.z)
	var/turf/nw_corner = locate(bl.x, tr.y, bl.z)
	TEST_ASSERT_NOTNULL(se_corner, "Expected valid SE corner turf in test room.")
	TEST_ASSERT_NOTNULL(nw_corner, "Expected valid NW corner turf in test room.")

	// 1. Open-space diagonal movement for Ripley Mk-I and Mk-II (NORTHWEST & SOUTHEAST)
	for(var/mech_type in list(/obj/vehicle/sealed/mecha/ripley, /obj/vehicle/sealed/mecha/ripley/mk2))
		var/obj/vehicle/sealed/mecha/mech = allocate(mech_type, se_corner)
		TEST_ASSERT_EQUAL(mech.get_movement_facing(NORTH), NORTH, "[mech_type] facing for NORTH must be NORTH.")
		TEST_ASSERT_EQUAL(mech.get_movement_facing(SOUTH), SOUTH, "[mech_type] facing for SOUTH must be SOUTH.")
		TEST_ASSERT_EQUAL(mech.get_movement_facing(EAST), EAST, "[mech_type] facing for EAST must be EAST.")
		TEST_ASSERT_EQUAL(mech.get_movement_facing(WEST), WEST, "[mech_type] facing for WEST must be WEST.")
		TEST_ASSERT_EQUAL(mech.get_movement_facing(NORTHWEST), WEST, "[mech_type] facing for NORTHWEST must be WEST.")
		TEST_ASSERT_EQUAL(mech.get_movement_facing(SOUTHWEST), WEST, "[mech_type] facing for SOUTHWEST must be WEST.")
		TEST_ASSERT_EQUAL(mech.get_movement_facing(NORTHEAST), EAST, "[mech_type] facing for NORTHEAST must be EAST.")
		TEST_ASSERT_EQUAL(mech.get_movement_facing(SOUTHEAST), EAST, "[mech_type] facing for SOUTHEAST must be EAST.")

		mech.strafe = FALSE
		mech.cell.charge = mech.cell.maxcharge
		mech.setDir(SOUTH)
#ifdef DMRUN
		var/nw_pixel_mode = dmrun_cell_movement_enabled() && mech.dmrun_can_pixel_move()
		if(nw_pixel_mode)
			dmrun_set_cell_step(mech, 0, 0)
		var/step_count = nw_pixel_mode ? 6 : 3
#else
		var/step_count = 3
#endif
		dir_change_count = 0
		RegisterSignal(mech, COMSIG_ATOM_DIR_CHANGE, PROC_REF(on_mech_dir_change))

		// First NORTHWEST call turns once to WEST (pivot_step = FALSE)
		mech.cooldown_vehicle_move = 0
		TEST_ASSERT(mech.vehicle_move(NORTHWEST), "[mech_type] initial NORTHWEST turn should succeed (#352).")
		TEST_ASSERT_EQUAL(mech.dir, WEST, "[mech_type] NORTHWEST must face cardinal WEST (#352).")
		TEST_ASSERT_EQUAL(dir_change_count, 1, "[mech_type] NORTHWEST turn should emit exactly 1 dir change (#352).")

		var/nw_charge_after_turn = mech.cell.charge
#ifdef DMRUN
		var/nw_start_px = nw_pixel_mode ? dmrun_pixel_x(mech) : 0
		var/nw_start_py = nw_pixel_mode ? dmrun_pixel_y(mech) : 0
		var/nw_stride_est = nw_pixel_mode ? mech.dmrun_vehicle_stride(NORTHWEST, mech.movedelay) : 0
#endif
		var/nw_start_x = mech.x
		var/nw_start_y = mech.y
		for(var/step_i in 1 to step_count)
#ifdef DMRUN
			var/prev_px = nw_pixel_mode ? dmrun_pixel_x(mech) : 0
			var/prev_py = nw_pixel_mode ? dmrun_pixel_y(mech) : 0
#endif
			mech.cooldown_vehicle_move = 0
			TEST_ASSERT(mech.vehicle_move(NORTHWEST), "[mech_type] NORTHWEST step [step_i] must succeed (#352).")
			TEST_ASSERT_EQUAL(mech.dir, WEST, "[mech_type] NORTHWEST step [step_i] must keep dir=WEST (#352).")
			TEST_ASSERT_EQUAL(dir_change_count, 1, "[mech_type] NORTHWEST step [step_i] must not re-enter turn-freeze (#352).")
#ifdef DMRUN
			if(nw_pixel_mode)
				TEST_ASSERT(dmrun_pixel_x(mech) < prev_px, "[mech_type] NORTHWEST step [step_i] must advance west in pixels (#352).")
				TEST_ASSERT(dmrun_pixel_y(mech) > prev_py, "[mech_type] NORTHWEST step [step_i] must advance north in pixels (#352).")
				if(nw_stride_est > 0 && nw_stride_est < ICON_SIZE_ALL)
					TEST_ASSERT(mech.cooldown_vehicle_move < world.time + mech.movedelay, "[mech_type] NORTHWEST step [step_i] must not incur full-movedelay turn-freeze (#352).")
#endif

#ifdef DMRUN
		if(nw_pixel_mode)
			TEST_ASSERT(dmrun_pixel_x(mech) < nw_start_px && dmrun_pixel_y(mech) > nw_start_py, "[mech_type] must progress diagonally NW across steps (#352).")
			var/nw_drain = nw_charge_after_turn - mech.cell.charge
			if(mech.step_energy_drain > 0 && nw_stride_est > 0 && nw_stride_est < ICON_SIZE_ALL)
				TEST_ASSERT(nw_drain > 0, "[mech_type] NW pixel stepping must still drain proportional power (#352).")
				TEST_ASSERT(nw_drain < step_count * mech.step_energy_drain, "[mech_type] NW pixel stepping must not drain full step_energy_drain per sub-step (got [nw_drain], full=[step_count * mech.step_energy_drain]) (#352).")
		else
			TEST_ASSERT(mech.x < nw_start_x && mech.y > nw_start_y, "[mech_type] grid NORTHWEST must advance diagonally (#352).")
#else
		TEST_ASSERT(mech.x < nw_start_x && mech.y > nw_start_y, "[mech_type] grid NORTHWEST must advance diagonally (#352).")
#endif

		// Now reverse to SOUTHEAST from WEST: turns once to EAST, then steps smoothly
		dir_change_count = 0
		mech.cooldown_vehicle_move = 0
		TEST_ASSERT(mech.vehicle_move(SOUTHEAST), "[mech_type] initial SOUTHEAST turn should succeed (#352).")
		TEST_ASSERT_EQUAL(mech.dir, EAST, "[mech_type] SOUTHEAST must face cardinal EAST (#352).")
		TEST_ASSERT_EQUAL(dir_change_count, 1, "[mech_type] SOUTHEAST turn should emit exactly 1 dir change (#352).")

		var/se_charge_after_turn = mech.cell.charge
#ifdef DMRUN
		var/se_stride_est = nw_pixel_mode ? mech.dmrun_vehicle_stride(SOUTHEAST, mech.movedelay) : 0
#endif
		for(var/step_i in 1 to step_count)
#ifdef DMRUN
			var/prev_px = nw_pixel_mode ? dmrun_pixel_x(mech) : 0
			var/prev_py = nw_pixel_mode ? dmrun_pixel_y(mech) : 0
#endif
			mech.cooldown_vehicle_move = 0
			TEST_ASSERT(mech.vehicle_move(SOUTHEAST), "[mech_type] SOUTHEAST step [step_i] must succeed (#352).")
			TEST_ASSERT_EQUAL(mech.dir, EAST, "[mech_type] SOUTHEAST step [step_i] must keep dir=EAST (#352).")
			TEST_ASSERT_EQUAL(dir_change_count, 1, "[mech_type] SOUTHEAST step [step_i] must not re-enter turn-freeze (#352).")
#ifdef DMRUN
			if(nw_pixel_mode)
				TEST_ASSERT(dmrun_pixel_x(mech) > prev_px, "[mech_type] SOUTHEAST step [step_i] must advance east in pixels (#352).")
				TEST_ASSERT(dmrun_pixel_y(mech) < prev_py, "[mech_type] SOUTHEAST step [step_i] must advance south in pixels (#352).")
				if(se_stride_est > 0 && se_stride_est < ICON_SIZE_ALL)
					TEST_ASSERT(mech.cooldown_vehicle_move < world.time + mech.movedelay, "[mech_type] SOUTHEAST step [step_i] must not incur full-movedelay turn-freeze (#352).")
#endif

#ifdef DMRUN
		if(nw_pixel_mode && mech.step_energy_drain > 0 && se_stride_est > 0 && se_stride_est < ICON_SIZE_ALL)
			var/se_drain = se_charge_after_turn - mech.cell.charge
			TEST_ASSERT(se_drain > 0 && se_drain < step_count * mech.step_energy_drain, "[mech_type] SE pixel stepping must drain proportional power, not 6x full drain (got [se_drain]) (#352).")
#endif
		UnregisterSignal(mech, COMSIG_ATOM_DIR_CHANGE)
		qdel(mech)

	// 2. Diagonal wall-slide (SOUTHEAST against the test room's East wall at tr.x + 1)
#ifdef DMRUN
	if(dmrun_cell_movement_enabled())
		var/obj/vehicle/sealed/mecha/ripley/mk2/slider = allocate(/obj/vehicle/sealed/mecha/ripley/mk2, tr)
		slider.strafe = FALSE
		slider.cell.charge = slider.cell.maxcharge
		slider.setDir(EAST)
		dmrun_set_cell_step(slider, 0, 0)
		dir_change_count = 0
		RegisterSignal(slider, COMSIG_ATOM_DIR_CHANGE, PROC_REF(on_mech_dir_change))

		var/slide_start_py = dmrun_pixel_y(slider)
		var/slide_stride_est = slider.dmrun_vehicle_stride(SOUTHEAST, slider.movedelay)
		for(var/step_i in 1 to 10)
			var/prev_py = dmrun_pixel_y(slider)
			slider.cooldown_vehicle_move = 0
			TEST_ASSERT(slider.vehicle_move(SOUTHEAST), "Wall-slide SOUTHEAST step [step_i] must succeed (#352).")
			TEST_ASSERT_EQUAL(slider.dir, EAST, "Wall-slide SOUTHEAST step [step_i] must keep dir=EAST instead of flipping to SOUTH (#352).")
			TEST_ASSERT_EQUAL(dir_change_count, 0, "Wall-slide SOUTHEAST step [step_i] must emit 0 dir changes (#352).")
			TEST_ASSERT(dmrun_pixel_y(slider) < prev_py, "Wall-slide SOUTHEAST step [step_i] must continuously slide South (#352).")
			TEST_ASSERT_EQUAL(slider.x, tr.x, "Wall-slide SOUTHEAST must remain bounded by East wall (#352).")
			if(slide_stride_est > 0 && slide_stride_est < ICON_SIZE_ALL)
				TEST_ASSERT(slider.cooldown_vehicle_move < world.time + slider.movedelay, "Wall-slide SOUTHEAST step [step_i] must not trigger full-movedelay turn-freeze (#352).")

		TEST_ASSERT(slide_start_py - dmrun_pixel_y(slider) >= ICON_SIZE_Y, "Wall-slide SOUTHEAST must travel at least one full tile South along the East wall (#352).")
		UnregisterSignal(slider, COMSIG_ATOM_DIR_CHANGE)
		qdel(slider)
#endif

	// 3. Odysseus (pivot_step = TRUE) turns once and moves immediately with zero repeated dir-change churn
	var/obj/vehicle/sealed/mecha/odysseus/ody = allocate(/obj/vehicle/sealed/mecha/odysseus, se_corner)
	TEST_ASSERT(ody.pivot_step, "Odysseus must have pivot_step = TRUE.")
	ody.strafe = FALSE
	ody.cell.charge = ody.cell.maxcharge
	ody.setDir(SOUTH)
#ifdef DMRUN
	var/ody_pixel_mode = dmrun_cell_movement_enabled() && ody.dmrun_can_pixel_move()
	if(ody_pixel_mode)
		dmrun_set_cell_step(ody, 0, 0)
	var/ody_steps = ody_pixel_mode ? 6 : 3
#else
	var/ody_steps = 3
#endif
	dir_change_count = 0
	RegisterSignal(ody, COMSIG_ATOM_DIR_CHANGE, PROC_REF(on_mech_dir_change))

	for(var/step_i in 1 to ody_steps)
#ifdef DMRUN
		var/prev_px = ody_pixel_mode ? dmrun_pixel_x(ody) : 0
		var/prev_py = ody_pixel_mode ? dmrun_pixel_y(ody) : 0
#endif
		ody.cooldown_vehicle_move = 0
		TEST_ASSERT(ody.vehicle_move(NORTHWEST), "Odysseus NORTHWEST step [step_i] must succeed (#352).")
		TEST_ASSERT_EQUAL(ody.dir, WEST, "Odysseus NORTHWEST step [step_i] must face cardinal WEST (#352).")
		TEST_ASSERT_EQUAL(dir_change_count, 1, "Odysseus NORTHWEST step [step_i] must turn exactly once with zero dir churn (#352).")
#ifdef DMRUN
		if(ody_pixel_mode)
			TEST_ASSERT(dmrun_pixel_x(ody) < prev_px && dmrun_pixel_y(ody) > prev_py, "Odysseus pivot_step NORTHWEST step [step_i] must advance diagonally (#352).")
#endif
	UnregisterSignal(ody, COMSIG_ATOM_DIR_CHANGE)
	qdel(ody)

	// 4. strafe = TRUE preserves dir during diagonal movement
	var/obj/vehicle/sealed/mecha/ripley/strafer = allocate(/obj/vehicle/sealed/mecha/ripley, nw_corner)
	strafer.strafe = TRUE
	strafer.cell.charge = strafer.cell.maxcharge
	strafer.setDir(NORTH)
#ifdef DMRUN
	var/strafe_pixel_mode = dmrun_cell_movement_enabled() && strafer.dmrun_can_pixel_move()
	if(strafe_pixel_mode)
		dmrun_set_cell_step(strafer, 0, 0)
	var/strafe_px0 = strafe_pixel_mode ? dmrun_pixel_x(strafer) : 0
	var/strafe_py0 = strafe_pixel_mode ? dmrun_pixel_y(strafer) : 0
	var/strafe_steps = strafe_pixel_mode ? 6 : 3
#else
	var/strafe_steps = 3
#endif
	var/strafe_x0 = strafer.x
	var/strafe_y0 = strafer.y
	dir_change_count = 0
	RegisterSignal(strafer, COMSIG_ATOM_DIR_CHANGE, PROC_REF(on_mech_dir_change))

	for(var/step_i in 1 to strafe_steps)
		strafer.cooldown_vehicle_move = 0
		TEST_ASSERT(strafer.vehicle_move(SOUTHEAST), "Strafing SOUTHEAST step [step_i] must succeed (#352).")
		TEST_ASSERT_EQUAL(strafer.dir, NORTH, "Strafing SOUTHEAST step [step_i] must preserve dir=NORTH (#352).")
		TEST_ASSERT_EQUAL(dir_change_count, 0, "Strafing SOUTHEAST must not change dir (#352).")

#ifdef DMRUN
	if(strafe_pixel_mode)
		TEST_ASSERT(dmrun_pixel_x(strafer) > strafe_px0 && dmrun_pixel_y(strafer) < strafe_py0, "Strafing SOUTHEAST must actually move diagonally SE (#352).")
	else
		TEST_ASSERT(strafer.x > strafe_x0 && strafer.y < strafe_y0, "Grid strafing SOUTHEAST must move diagonally SE (#352).")
#else
	TEST_ASSERT(strafer.x > strafe_x0 && strafer.y < strafe_y0, "Grid strafing SOUTHEAST must move diagonally SE (#352).")
#endif

	for(var/step_i in 1 to strafe_steps)
		strafer.cooldown_vehicle_move = 0
		TEST_ASSERT(strafer.vehicle_move(NORTHWEST), "Strafing NORTHWEST step [step_i] must succeed (#352).")
		TEST_ASSERT_EQUAL(strafer.dir, NORTH, "Strafing NORTHWEST step [step_i] must preserve dir=NORTH (#352).")
		TEST_ASSERT_EQUAL(dir_change_count, 0, "Strafing NORTHWEST must not change dir (#352).")

	UnregisterSignal(strafer, COMSIG_ATOM_DIR_CHANGE)
	qdel(strafer)


/datum/unit_test/feedback_351_353_gags_and_surplus

/datum/unit_test/feedback_351_353_gags_and_surplus/Run()
	var/turf/spawn_turf = run_loc_floor_bottom_left

	// 1. All 4 GAGS CIN surplus items must define the worn spritesheet (surplus_armor.dmi), not *_object.dmi
	var/list/surplus_types = list(
		/obj/item/clothing/head/helmet/cin_surplus_helmet,
		/obj/item/clothing/under/syndicate/rus_army/cin_surplus,
		/obj/item/storage/belt/military/cin_surplus,
		/obj/item/storage/backpack/industrial/cin_surplus,
	)
	for(var/obj/item/surplus_type as anything in surplus_types)
		TEST_ASSERT_EQUAL(
			initial(surplus_type.worn_icon),
			'modular_skyrat/modules/novaya_ert/icons/surplus_armor/surplus_armor.dmi',
			"[surplus_type] static fallback worn_icon must point to surplus_armor.dmi, not surplus_armor_object.dmi (#353)."
		)
		var/obj/item/surplus_item = allocate(surplus_type, spawn_turf)
		TEST_ASSERT_NOTNULL(surplus_item.icon, "[surplus_type] must have a valid non-null icon after GAGS init (#351/#353).")
		TEST_ASSERT_NOTNULL(surplus_item.worn_icon, "[surplus_type] must have a valid non-null worn_icon after GAGS init (#351/#353).")
		qdel(surplus_item)

	// 2. GAGS headwear (hopcap, beret) & machinery (thermomachine) must initialize cleanly with valid icons
	var/obj/item/clothing/head/hats/hopcap/hopcap = allocate(/obj/item/clothing/head/hats/hopcap, spawn_turf)
	TEST_ASSERT_NOTNULL(hopcap.icon, "hopcap must have a valid non-null icon (#351).")
	qdel(hopcap)

	var/obj/item/clothing/head/beret/beret = allocate(/obj/item/clothing/head/beret, spawn_turf)
	TEST_ASSERT_NOTNULL(beret.icon, "GAGS beret must have a valid non-null icon (#351).")
	TEST_ASSERT_NOTNULL(beret.worn_icon, "GAGS beret must have a valid non-null worn_icon (#351).")
	qdel(beret)

	var/obj/machinery/atmospherics/components/unary/thermomachine/freezer/thermo = allocate(/obj/machinery/atmospherics/components/unary/thermomachine/freezer, spawn_turf)
	TEST_ASSERT_NOTNULL(thermo.icon, "GAGS thermomachine/freezer must have a valid non-null icon (#351).")
	qdel(thermo)

	// 3. Chameleon update_look must resolve picked_item::greyscale_config_worn without runtimes
	var/obj/item/clothing/head/chameleon/cham_hat = allocate(/obj/item/clothing/head/chameleon, spawn_turf)
	var/datum/action/item_action/chameleon/change/hat/cham_action = locate() in cham_hat.actions
	TEST_ASSERT_NOTNULL(cham_action, "Chameleon hat must initialize with its change action.")
	cham_action.update_look(/obj/item/clothing/head/beret)
	TEST_ASSERT_NOTNULL(cham_hat.icon, "Chameleon hat disguised as GAGS beret must keep a valid icon (#353).")
	TEST_ASSERT_NOTNULL(cham_hat.worn_icon, "Chameleon hat disguised as GAGS beret must generate a valid worn_icon (#353).")
	cham_action.update_look(/obj/item/clothing/head/helmet/cin_surplus_helmet)
	TEST_ASSERT_NOTNULL(cham_hat.icon, "Chameleon hat disguised as CIN surplus helmet must keep a valid icon (#353).")
	TEST_ASSERT_NOTNULL(cham_hat.worn_icon, "Chameleon hat disguised as CIN surplus helmet must generate a valid worn_icon (#353).")
	qdel(cham_hat)

	// 4. Verify pure-DM greyscale config.Generate() fallback produces valid non-null icons
	var/datum/greyscale_config/thermo_cfg = SSgreyscale.configurations["[/datum/greyscale_config/thermomachine]"]
	TEST_ASSERT_NOTNULL(thermo_cfg, "Thermomachine greyscale config must be loaded in SSgreyscale.")
	TEST_ASSERT_NOTNULL(thermo_cfg.Generate("#4b97c9"), "DM GAGS fallback Generate() must return a valid icon for thermomachine (#351).")

	var/datum/greyscale_config/helmet_cfg = SSgreyscale.configurations["[/datum/greyscale_config/cin_surplus_helmet]"]
	TEST_ASSERT_NOTNULL(helmet_cfg, "CIN surplus helmet greyscale config must be loaded in SSgreyscale.")
	TEST_ASSERT_NOTNULL(helmet_cfg.Generate("#bbbbc9"), "DM GAGS fallback Generate() must return a valid icon for cin_surplus_helmet (#351/#353).")
