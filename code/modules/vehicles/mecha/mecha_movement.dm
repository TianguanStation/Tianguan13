/// Sets the direction of the mecha and all of its occcupents, required for FOV. Alternatively one could make a recursive contents registration and register topmost direction changes in the fov component
/obj/vehicle/sealed/mecha/setDir(newdir)
	. = ..()
	for(var/mob/living/occupant as anything in occupants)
		occupant.setDir(newdir)

///Called when the mech moves
/obj/vehicle/sealed/mecha/proc/on_move()
	SIGNAL_HANDLER

	collect_ore()
#ifdef DMRUN
	if(dmrun_cell_movement_enabled() && dmrun_can_pixel_move())
		return
#endif
	play_stepsound()

///Collects ore when we move, if there is an orebox and it is functional
/obj/vehicle/sealed/mecha/proc/collect_ore()
	if(isnull(ore_box) || !HAS_TRAIT(src, TRAIT_OREBOX_FUNCTIONAL))
		return
	for(var/obj/item/stack/ore/ore in range(1, src))
		//we can reach it and it's in front of us? grab it!
#ifdef DMRUN
		if(dmrun_cell_movement_enabled())
			if(dmrun_pixel_dist(src, ore) <= 44 && ore.Adjacent(src) && ((dmrun_pixel_dir(src, ore) & dir) || ore.loc == loc))
				ore.forceMove(ore_box)
			continue
#endif
		if(ore.Adjacent(src) && ((get_dir(src, ore) & dir) || ore.loc == loc))
			ore.forceMove(ore_box)
	for(var/obj/item/boulder/boulder in range(1, src))
		//As above, but for boulders
#ifdef DMRUN
		if(dmrun_cell_movement_enabled())
			if(dmrun_pixel_dist(src, boulder) <= 44 && boulder.Adjacent(src) && ((dmrun_pixel_dir(src, boulder) & dir) || boulder.loc == loc))
				boulder.forceMove(ore_box)
			continue
#endif
		if(boulder.Adjacent(src) && ((get_dir(src, boulder) & dir) || boulder.loc == loc))
			boulder.forceMove(ore_box)


///Plays the mech step sound effect. Split from movement procs so that other mechs (HONK) can override this one specific part.
/obj/vehicle/sealed/mecha/proc/play_stepsound()
	if(mecha_flags & QUIET_STEPS)
		return

	// if we are on the second step of the diagonal movement, don't play step sound
	if(src.moving_diagonally == SECOND_DIAG_STEP)
		return

	playsound(src, stepsound, 40, TRUE)

// Do whatever you do to mobs to these fuckers too
/obj/vehicle/sealed/mecha/Process_Spacemove(movement_dir = 0, continuous_move = FALSE)
	. = ..()
	if(.)
		return TRUE

	var/atom/movable/backup = get_spacemove_backup(movement_dir, continuous_move)
	if(backup)
		if(!istype(backup) || !movement_dir || backup.anchored || continuous_move) //get_spacemove_backup() already checks if a returned turf is solid, so we can just go
			return TRUE
		last_pushoff = world.time
		if(backup.newtonian_move(dir2angle(REVERSE_DIR(movement_dir)), instant = TRUE))
			backup.last_pushoff = world.time
			step_silent = TRUE
			if(return_drivers())
				to_chat(occupants, "[icon2html(src, occupants)][span_info("The [src] push off [backup] to propel yourself.")]")
		return TRUE

	if(active_thrusters?.thrust(movement_dir))
		step_silent = TRUE
		return TRUE
	return FALSE

///Called when the driver turns with the movement lock key
/obj/vehicle/sealed/mecha/proc/on_turn(mob/living/driver, direction)
	SIGNAL_HANDLER
	return COMSIG_IGNORE_MOVEMENT_LOCK

/obj/vehicle/sealed/mecha/relaymove(mob/living/user, direction)
	. = TRUE
	if(!canmove || !(user in return_drivers()))
		return
	if (!vehicle_move(direction))
		return
	SEND_SIGNAL(user, COMSIG_MOB_DROVE_MECH, src)

#ifdef DMRUN
/obj/vehicle/sealed/mecha
	var/tmp/dmrun_drive_fraction = 1
	/// Accumulated pixel travel toward the next 32px mecha step sound.
	var/tmp/dmrun_step_sound_accum = 0
	var/tmp/dmrun_sound_last_px = null
	var/tmp/dmrun_sound_last_py = null
	var/tmp/dmrun_sound_last_z = null
	/// Recursion guard while continuing remaining pixel stride after try_bumpsmash.
	var/tmp/dmrun_bumpsmash_guard = FALSE

/obj/vehicle/sealed/mecha/dmrun_sync_attachments()
	. = ..()
	if(!dmrun_cell_movement_enabled() || !isturf(loc))
		return
	collect_ore()
	var/cur_px = dmrun_pixel_x(src)
	var/cur_py = dmrun_pixel_y(src)
	var/cur_z = z
	if(!isnull(cur_px) && !isnull(cur_py))
		if(!isnull(dmrun_sound_last_px) && dmrun_sound_last_z == cur_z)
			var/dx = cur_px - dmrun_sound_last_px
			var/dy = cur_py - dmrun_sound_last_py
			var/step_dist = sqrt(dx * dx + dy * dy)
			if(step_dist > 0 && step_dist <= ICON_SIZE_ALL * 2)
				dmrun_step_sound_accum += step_dist
				while(dmrun_step_sound_accum >= ICON_SIZE_ALL)
					dmrun_step_sound_accum -= ICON_SIZE_ALL
					play_stepsound()
		dmrun_sound_last_px = cur_px
		dmrun_sound_last_py = cur_py
		dmrun_sound_last_z = cur_z

/obj/vehicle/sealed/mecha/proc/dmrun_mech_stride(direction, forcerotate)
	if((internal_damage & MECHA_INT_CONTROL_LOST) || (!allow_diagonal_movement && ISDIAGONALDIR(direction)))
		return 0
	if(dir != direction)
		if((!strafe || forcerotate) && !pivot_step)
			return 0
		if(strafe)
			for(var/mob/driver as anything in return_drivers())
				if(driver.client?.keys_held["Alt"])
					return 0
	return dmrun_vehicle_stride(direction, movedelay)
#endif

/obj/vehicle/sealed/mecha/vehicle_move(direction, forcerotate = FALSE)
	if(!COOLDOWN_FINISHED(src, cooldown_vehicle_move))
		return FALSE

#ifdef DMRUN
	var/previous_deadline = cooldown_vehicle_move
	var/drive_delay = movedelay
#endif
	COOLDOWN_START(src, cooldown_vehicle_move, movedelay)

	if(completely_disabled)
		return FALSE

	if(!direction)
		return FALSE

#ifdef DMRUN
	var/stride = dmrun_mech_stride(direction, forcerotate)
	var/drained_energy = 0
	var/previous_fraction = dmrun_drive_fraction
	dmrun_drive_fraction = stride ? stride / ICON_SIZE_ALL : 1
	var/can_drive = can_move(direction)
	if(can_drive && stride && step_energy_drain != 0)
		drained_energy = step_energy_drain * dmrun_drive_fraction
	dmrun_drive_fraction = previous_fraction
	if(!can_drive)
		return FALSE
	if(!dmrun_cell_movement_enabled())
		dmrun_clear_drive_offset()
#else
	if(!can_move(direction))
		return FALSE
#endif

	if(ismovable(loc)) //Mech is inside an object, tell it we moved
		var/atom/loc_atom = loc
		return loc_atom.relaymove(src, direction)

	if(!Process_Spacemove(direction))
		return FALSE

	var/olddir = dir

	if(internal_damage & MECHA_INT_CONTROL_LOST)
		direction = pick(GLOB.alldirs)

	//only mechs with diagonal movement may move diagonally
	if(!allow_diagonal_movement && ISDIAGONALDIR(direction))
		return TRUE

	var/keyheld = FALSE
	if(strafe)
		for(var/mob/driver as anything in return_drivers())
			if(driver.client?.keys_held["Alt"])
				keyheld = TRUE
				break

	//if we're not facing the way we're going rotate us
	// if we're not strafing or if we are forced to rotate or if we are holding down the key
	if(dir != direction && (!strafe || forcerotate || keyheld))
		setDir(direction)
		if(!(mecha_flags & QUIET_TURNS))
			playsound(src, turnsound, 40, TRUE)
		if(keyheld || !pivot_step) //If we pivot step, we don't return here so we don't just come to a stop
			return TRUE

	set_glide_size(DELAY_TO_GLIDE_SIZE(movedelay))
	//Otherwise just walk normally
#ifdef DMRUN
	if(stride)
		if(isnull(dmrun_sound_last_px) && isturf(loc))
			dmrun_sound_last_px = dmrun_pixel_x(src)
			dmrun_sound_last_py = dmrun_pixel_y(src)
			dmrun_sound_last_z = z
		var/start_px = isturf(loc) ? dmrun_pixel_x(src) : null
		var/start_py = isturf(loc) ? dmrun_pixel_y(src) : null
		var/start_z = z
		. = !!dmrun_step_direction(direction, stride, !strafe)
		if(.)
			var/moved_px = stride
			if(!QDELETED(src) && isturf(loc) && z == start_z && !isnull(start_px) && !isnull(start_py))
				moved_px = clamp(max(abs(dmrun_pixel_x(src) - start_px), abs(dmrun_pixel_y(src) - start_py)), 1, stride)
			dmrun_continue_drive(drive_delay, moved_px, previous_deadline)
			if(drained_energy > 0 && moved_px < stride && !QDELETED(src) && cell)
				give_power(drained_energy * (stride - moved_px) / stride)
				diag_hud_set_mechcell()
		else
			dmrun_continue_drive(drive_delay, stride, previous_deadline)
			if(drained_energy > 0 && !QDELETED(src) && cell)
				give_power(drained_energy)
				diag_hud_set_mechcell()
	else
		dmrun_clear_drive_offset()
		. = try_step_multiz(direction)
#else
	. = try_step_multiz(direction)
#endif

	if(strafe && dir != olddir)
		setDir(olddir)

/// Check if anything is blocking our movement
/obj/vehicle/sealed/mecha/proc/can_move(direction)
	if(toppled)
		return FALSE

	var/obj/machinery/portable_atmospherics/canister/internal_tank = get_internal_tank()
	if(internal_tank?.connected_port)
		if(TIMER_COOLDOWN_FINISHED(src, COOLDOWN_MECHA_MESSAGE))
			to_chat(occupants, "[icon2html(src, occupants)][span_warning("Unable to move while connected to the air system port!")]")
			TIMER_COOLDOWN_START(src, COOLDOWN_MECHA_MESSAGE, 2 SECONDS)
		return FALSE

	var/list/missing_parts = list()
	if(isnull(cell))
		missing_parts += "power cell"
	if(isnull(capacitor))
		missing_parts += "capacitor"
	if(isnull(servo))
		missing_parts += "servo"

	if(length(missing_parts))
		if(TIMER_COOLDOWN_FINISHED(src, COOLDOWN_MECHA_MESSAGE))
			to_chat(occupants, "[icon2html(src, occupants)][span_warning("Missing [english_list(missing_parts)].")]")
			TIMER_COOLDOWN_START(src, COOLDOWN_MECHA_MESSAGE, 2 SECONDS)
		return FALSE

#ifdef DMRUN
	if((step_energy_drain != 0) && !use_energy(step_energy_drain * dmrun_drive_fraction))
#else
	if((step_energy_drain != 0) && !use_energy(step_energy_drain))
#endif
		if(TIMER_COOLDOWN_FINISHED(src, COOLDOWN_MECHA_MESSAGE))
			to_chat(occupants, "[icon2html(src, occupants)][span_warning("Insufficient power to move!")]")
			TIMER_COOLDOWN_START(src, COOLDOWN_MECHA_MESSAGE, 2 SECONDS)
		return FALSE
	return TRUE

/obj/vehicle/sealed/mecha/Bump(atom/obstacle)
	. = ..()
	if(.) //mech was thrown/door/whatever
		return
	try_bumpsmash(obstacle)

/obj/vehicle/sealed/mecha/proc/try_bumpsmash(atom/obstacle)
	// Whether or not we're on our mecha melee cooldown
	var/on_cooldown = TIMER_COOLDOWN_RUNNING(src, COOLDOWN_MECHA_MELEE_ATTACK)
#ifdef DMRUN
	var/rem_dx = dmrun_active_step_dx
	var/rem_dy = dmrun_active_step_dy
#endif

	if(bumpsmash && !on_cooldown)
		// Our pilot for this evening
		var/list/mob/mobster = return_drivers()
		if(obstacle.mech_melee_attack(src, mobster[1]))
			TIMER_COOLDOWN_START(src, COOLDOWN_MECHA_MELEE_ATTACK, melee_cooldown * 0.3)
		if(!obstacle || QDELETED(obstacle) || obstacle.CanPass(src, get_dir(obstacle, src) || dir)) // The else is in case the obstacle is in the same turf.
#ifdef DMRUN
			if(dmrun_cell_movement_enabled() && dmrun_can_pixel_move())
				if(!dmrun_bumpsmash_guard)
					dmrun_bumpsmash_guard = TRUE
					if(rem_dx || rem_dy)
						dmrun_step_pixels(rem_dx, rem_dy, FALSE)
					else
						dmrun_step_direction(dir, ICON_SIZE_ALL / 2, FALSE)
					dmrun_bumpsmash_guard = FALSE
			else
				step(src, dir)
#else
			step(src,dir)
#endif

	if(QDELETED(obstacle) || QDELETED(src))
		return
	if(isobj(obstacle))
		var/obj/obj_obstacle = obstacle
		if(!obj_obstacle.anchored && obj_obstacle.move_resist <= move_force)
#ifdef DMRUN
			if(dmrun_cell_movement_enabled() && obj_obstacle.dmrun_can_pixel_move())
				var/svx = rem_dx
				var/svy = rem_dy
				if(!svx && !svy)
					svx = dmrun_pixel_dx(src, obj_obstacle)
					svy = dmrun_pixel_dy(src, obj_obstacle)
				if(!svx && !svy)
					svx = !!(dir & EAST) - !!(dir & WEST)
					svy = !!(dir & NORTH) - !!(dir & SOUTH)
				var/slen = sqrt(svx * svx + svy * svy)
				var/push_mag = max(ICON_SIZE_ALL / 2, abs(rem_dx), abs(rem_dy))
				var/push_dx = slen > 0 ? round(svx / slen * push_mag, 1) : 0
				var/push_dy = slen > 0 ? round(svy / slen * push_mag, 1) : 0
				obj_obstacle.set_glide_size(glide_size)
				if(obj_obstacle.dmrun_step_pixels(push_dx, push_dy, FALSE) && !dmrun_bumpsmash_guard && (rem_dx || rem_dy) && dmrun_can_pixel_move())
					dmrun_bumpsmash_guard = TRUE
					dmrun_step_pixels(rem_dx, rem_dy, FALSE)
					dmrun_bumpsmash_guard = FALSE
			else
				step(obstacle, dir)
#else
			step(obstacle, dir)
#endif
	else if(ismob(obstacle))
		var/mob/mob_obstacle = obstacle
		if(mob_obstacle.move_resist <= move_force)
#ifdef DMRUN
			if(dmrun_cell_movement_enabled() && mob_obstacle.dmrun_can_pixel_move())
				var/svx = rem_dx
				var/svy = rem_dy
				if(!svx && !svy)
					svx = dmrun_pixel_dx(src, mob_obstacle)
					svy = dmrun_pixel_dy(src, mob_obstacle)
				if(!svx && !svy)
					svx = !!(dir & EAST) - !!(dir & WEST)
					svy = !!(dir & NORTH) - !!(dir & SOUTH)
				var/slen = sqrt(svx * svx + svy * svy)
				var/push_mag = max(ICON_SIZE_ALL / 2, abs(rem_dx), abs(rem_dy))
				var/push_dx = slen > 0 ? round(svx / slen * push_mag, 1) : 0
				var/push_dy = slen > 0 ? round(svy / slen * push_mag, 1) : 0
				mob_obstacle.set_glide_size(glide_size)
				if(mob_obstacle.dmrun_step_pixels(push_dx, push_dy, FALSE) && !dmrun_bumpsmash_guard && (rem_dx || rem_dy) && dmrun_can_pixel_move())
					dmrun_bumpsmash_guard = TRUE
					dmrun_step_pixels(rem_dx, rem_dy, FALSE)
					dmrun_bumpsmash_guard = FALSE
			else
				step(obstacle, dir)
#else
			step(obstacle, dir)
#endif

//Following procs are camera static update related and are basically ripped off of code\modules\mob\living\silicon\silicon_movement.dm

//We only call a camera static update if we have successfully moved and have a camera installed
/obj/vehicle/sealed/mecha/Moved(atom/old_loc, movement_dir, forced, list/old_locs, momentum_change = TRUE)
	. = ..()
	if(!chassis_camera?.can_use())
		return
	// Delay's a bit faster then standard cameras to "avoid running out of the camera's fov" whatever that means
	// An EMPd mecha with a lowered view_range on its camera can still sometimes run out into static before updating, however.
	SScameras.camera_moved(chassis_camera, get_turf(old_loc), get_turf(chassis_camera), 0.5 SECONDS)

/obj/vehicle/sealed/mecha/proc/right_self(fallen_angle)
	if(!toppled)
		return
	toppled = FALSE
	var/matrix/to_turn = turn(transform, 360 - fallen_angle)
	animate(src, transform = to_turn, 0.5 SECONDS)
	playsound(src, 'sound/vehicles/mecha/nominal.ogg', 50)
