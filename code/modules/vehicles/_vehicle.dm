/obj/vehicle
	name = "generic vehicle"
	desc = "Yell at coderbus."
	icon = 'icons/mob/rideables/vehicles.dmi'
	icon_state = "error"
	abstract_type = /obj/vehicle
	max_integrity = 300
	armor_type = /datum/armor/obj_vehicle
	layer = VEHICLE_LAYER
	density = TRUE
	anchored = FALSE
	blocks_emissive = EMISSIVE_BLOCK_GENERIC
	pass_flags_self = PASSVEHICLE
	COOLDOWN_DECLARE(cooldown_vehicle_move)
	var/list/mob/occupants //mob = bitflags of their control level.
	///Maximum amount of passengers plus drivers
	var/max_occupants = 1
	////Maximum amount of drivers
	var/max_drivers = 1
	var/movedelay = 2
	var/lastmove = 0
	/**
	  * If the driver needs a certain item in hand (or inserted, for vehicles) to drive this. For vehicles, this must be duplicated on their riding component subtype
	  * [/datum/component/riding/var/keytype] variable because only a few specific checks are handled here with this var, and the majority of it is on the riding component
	  * Eventually the remaining checks should be moved to the component and this var removed.
	  */
	var/obj/item/key_type
	///The inserted key, needed on some vehicles to start the engine
	var/obj/item/inserted_key
	/// Whether the vehicle is currently able to move
	var/canmove = TRUE
	var/list/autogrant_actions_passenger //plain list of typepaths
	var/list/autogrant_actions_controller //assoc list "[bitflag]" = list(typepaths)
	var/list/list/datum/action/occupant_actions //assoc list mob = list(type = action datum assigned to mob)
	///This vehicle will follow us when we move (like atrailer duh)
	var/obj/vehicle/trailer
	var/are_legs_exposed = FALSE
	var/enter_sound
	var/exit_sound
#ifdef DMRUN
	/// Instantaneous vehicle travel speed in pixels per second (px/s), updated on pixel/grid moves.
	var/tmp/dmrun_speed_px = 0
	/// Last movement travel angle in BYOND degrees (0 = N, 90 = E, 180 = S, 270 = W).
	var/tmp/dmrun_move_angle = 0
	/// Previous tracked absolute pixel position and timestamp for computing speed & travel angle.
	var/tmp/dmrun_last_px = null
	var/tmp/dmrun_last_py = null
	var/tmp/dmrun_last_z = null
	var/tmp/dmrun_last_move_time = 0
#endif

/datum/armor/obj_vehicle
	melee = 30
	bullet = 30
	laser = 30
	bomb = 30
	fire = 60
	acid = 60

/obj/vehicle/Initialize(mapload)
	. = ..()
	occupants = list()
	autogrant_actions_passenger = list()
	autogrant_actions_controller = list()
	occupant_actions = list()
	generate_actions()
	ADD_TRAIT(src, TRAIT_CASTABLE_LOC, INNATE_TRAIT)

/obj/vehicle/Destroy(force)
	QDEL_NULL(trailer)
	inserted_key = null
	return ..()

/obj/vehicle/Exited(atom/movable/gone, direction)
	if(gone == inserted_key)
		inserted_key = null
	if(exit_sound)
		playsound(src, exit_sound, 70, TRUE, MEDIUM_RANGE_SOUND_EXTRARANGE)
	return ..()

/obj/vehicle/examine(mob/user)
	. = ..()
	. += generate_integrity_message()

/// Returns a readable string of the vehicle's health for examining. Overridden by subtypes who want to be more verbose with their health messages.
/obj/vehicle/proc/generate_integrity_message()
	var/examine_text = ""
	var/integrity = atom_integrity/max_integrity * 100
	switch(integrity)
		if(50 to 99)
			examine_text = "It looks slightly damaged."
		if(25 to 50)
			examine_text = "It appears heavily damaged."
		if(0 to 25)
			examine_text = span_warning("It's falling apart!")

	return examine_text

/obj/vehicle/proc/is_key(obj/item/I)
	return istype(I, key_type)

/obj/vehicle/proc/return_occupants()
	return occupants

/obj/vehicle/proc/occupant_amount()
	return LAZYLEN(occupants)

/obj/vehicle/proc/return_amount_of_controllers_with_flag(flag)
	. = 0
	for(var/i in occupants)
		if(occupants[i] & flag)
			.++

/obj/vehicle/proc/return_controllers_with_flag(flag)
	RETURN_TYPE(/list/mob)
	. = list()
	for(var/i in occupants)
		if(occupants[i] & flag)
			. += i

/obj/vehicle/proc/return_drivers()
	return return_controllers_with_flag(VEHICLE_CONTROL_DRIVE)

/obj/vehicle/proc/driver_amount()
	return return_amount_of_controllers_with_flag(VEHICLE_CONTROL_DRIVE)

/obj/vehicle/proc/is_driver(mob/M)
	return is_occupant(M) && occupants[M] & VEHICLE_CONTROL_DRIVE

/obj/vehicle/proc/is_occupant(mob/M)
	return !isnull(LAZYACCESS(occupants, M))

/obj/vehicle/proc/add_occupant(mob/M, control_flags, forced)
	if(!istype(M) || is_occupant(M))
		return FALSE
	if(enter_sound && !forced)
		playsound(src, enter_sound, 70, TRUE, MEDIUM_RANGE_SOUND_EXTRARANGE)
	LAZYSET(occupants, M, NONE)
	add_control_flags(M, control_flags)
	after_add_occupant(M)
	grant_passenger_actions(M)
	return TRUE

/obj/vehicle/proc/after_add_occupant(mob/M)
	auto_assign_occupant_flags(M)

/obj/vehicle/proc/auto_assign_occupant_flags(mob/M) //override for each type that needs it. Default is assign driver if drivers is not at max.
	if(driver_amount() < max_drivers)
		add_control_flags(M, VEHICLE_CONTROL_DRIVE)

/obj/vehicle/proc/remove_occupant(mob/M)
	SHOULD_CALL_PARENT(TRUE)
	if(!istype(M))
		return FALSE
	remove_control_flags(M, ALL)
	remove_passenger_actions(M)
	LAZYREMOVE(occupants, M)
//	LAZYREMOVE(contents, M)
	cleanup_actions_for_mob(M)
	after_remove_occupant(M)
	return TRUE

/obj/vehicle/proc/after_remove_occupant(mob/M)

/obj/vehicle/relaymove(mob/living/user, direction)
	if(!canmove)
		return FALSE
	if(is_driver(user))
		return relaydrive(user, direction)
	return FALSE

/obj/vehicle/proc/after_move(direction)
	return

/obj/vehicle/proc/add_control_flags(mob/controller, flags)
	if(!is_occupant(controller) || !flags)
		return FALSE
	occupants[controller] |= flags
	for(var/i in GLOB.bitflags)
		if(flags & i)
			grant_controller_actions_by_flag(controller, i)
	return TRUE

/obj/vehicle/proc/remove_control_flags(mob/controller, flags)
	if(!is_occupant(controller) || !flags)
		return FALSE
	occupants[controller] &= ~flags
	for(var/i in GLOB.bitflags)
		if(flags & i)
			remove_controller_actions_by_flag(controller, i)
	return TRUE

/// To add a trailer to the vehicle in a manner that allows safe qdels
/obj/vehicle/proc/add_trailer(obj/vehicle/added_vehicle)
	trailer = added_vehicle
	RegisterSignal(trailer, COMSIG_QDELETING, PROC_REF(remove_trailer))

/// To remove a trailer from the vehicle in a manner that allows safe qdels
/obj/vehicle/proc/remove_trailer()
	SIGNAL_HANDLER
	UnregisterSignal(trailer, COMSIG_QDELETING)
	trailer = null

/obj/vehicle/Move(newloc, dir)
	// It is unfortunate, but this is the way to make it not mess up
	var/atom/old_loc = loc
	// When we do this, it will set the loc to the new loc
	. = ..()
	if(trailer && .)
#ifdef DMRUN
		if(dmrun_cell_movement_enabled() && dmrun_pixel_step_verified && trailer.dmrun_can_pixel_move() && trailer.z == z && dmrun_pixel_dist(src, trailer) <= ICON_SIZE_ALL * 2.5)
			return
#endif
		var/dir_to_move = get_dir(trailer.loc, old_loc)
		trailer.glide_size = glide_size //SKYRAT EDIT: Carts
		step(trailer, dir_to_move)

#ifdef DMRUN
/obj/vehicle/Moved(atom/old_loc, movement_dir, forced, list/old_locs, momentum_change = TRUE)
	. = ..()
	if(dmrun_cell_movement_enabled())
		dmrun_update_motion()

/// Returns current vehicle speed in px/s, decaying to 0 if the vehicle has not moved recently.
/obj/vehicle/proc/dmrun_get_speed_px()
	if(!dmrun_last_move_time || world.time - dmrun_last_move_time > 4)
		dmrun_speed_px = 0
	return dmrun_speed_px

/// Updates instantaneous vehicle speed (px/s) and travel angle from pixel displacement.
/obj/vehicle/proc/dmrun_update_motion()
	if(!isturf(loc))
		dmrun_speed_px = 0
		dmrun_last_px = null
		dmrun_last_py = null
		dmrun_last_z = null
		return
	var/cur_px = dmrun_pixel_x(src)
	var/cur_py = dmrun_pixel_y(src)
	var/cur_z = z
	if(isnull(cur_px) || isnull(cur_py))
		return
	if(!isnull(dmrun_last_px) && dmrun_last_z == cur_z)
		var/dx = cur_px - dmrun_last_px
		var/dy = cur_py - dmrun_last_py
		if(dx || dy)
			var/dist = sqrt(dx * dx + dy * dy)
			if(dist <= ICON_SIZE_ALL * 3)
				var/dt = world.time - dmrun_last_move_time
				if(!dmrun_last_move_time || dt > 5)
					dmrun_speed_px = min(dist * 10 / max(dt, 2.5), dist * 4)
				else
					var/inst_speed = dist * 10 / max(dt, world.tick_lag)
					dmrun_speed_px = dmrun_speed_px > 0 ? (dmrun_speed_px * 0.4 + inst_speed * 0.6) : inst_speed
				dmrun_move_angle = delta_to_angle(dx, dy)
				dmrun_last_move_time = world.time
	dmrun_last_px = cur_px
	dmrun_last_py = cur_py
	dmrun_last_z = cur_z

/obj/vehicle/dmrun_sync_attachments()
	. = ..()
	if(!dmrun_cell_movement_enabled())
		return
	var/prev_px = (!isnull(dmrun_last_px) && dmrun_last_z == z) ? dmrun_last_px : null
	var/prev_py = (!isnull(dmrun_last_py) && dmrun_last_z == z) ? dmrun_last_py : null
	var/turf/origin_turf = dmrun_step_origin
	dmrun_update_motion()
	if(!trailer || QDELETED(trailer) || trailer == src || !isturf(loc) || !isturf(trailer.loc) || trailer.z != z)
		return
	var/my_px = dmrun_pixel_x(src)
	var/my_py = dmrun_pixel_y(src)
	var/tr_px = dmrun_pixel_x(trailer)
	var/tr_py = dmrun_pixel_y(trailer)
	if(isnull(my_px) || isnull(my_py) || isnull(tr_px) || isnull(tr_py))
		return
	var/rx = my_px - tr_px
	var/ry = my_py - tr_py
	var/dist = sqrt(rx * rx + ry * ry)
	if(dist <= ICON_SIZE_ALL)
		return
	var/turf/crumb_turf = origin_turf
	if(!crumb_turf && !isnull(prev_px) && !isnull(prev_py))
		crumb_turf = locate(clamp(floor((prev_px + 16) / ICON_SIZE_X) + 1, 1, world.maxx), clamp(floor((prev_py + 16) / ICON_SIZE_Y) + 1, 1, world.maxy), z)
	if(dist > ICON_SIZE_ALL * 3)
		var/turf/recovery_target = (crumb_turf && crumb_turf != trailer.loc && get_dist(src, crumb_turf) <= 2) ? crumb_turf : loc
		var/rec_dir = get_dir(trailer.loc, recovery_target)
		if(rec_dir)
			trailer.set_glide_size(glide_size)
			step(trailer, rec_dir)
		if(QDELETED(src) || !trailer)
			return
		if(QDELETED(trailer) || trailer.z != z || dmrun_pixel_dist(src, trailer) > ICON_SIZE_ALL * 3)
			remove_trailer()
		return
	var/aim_x = my_px
	var/aim_y = my_py
	var/want_move = min(dist - ICON_SIZE_ALL, ICON_SIZE_ALL)
	var/direct_clear = dmrun_pixel_ray_clear(tr_px, tr_py, my_px, my_py, z, src, trailer, trailer.pass_flags)
	if(!direct_clear || (abs(rx) > 4 && abs(ry) > 4 && crumb_turf && crumb_turf != loc && crumb_turf != trailer.loc))
		if(!isnull(prev_px) && !isnull(prev_py) && (prev_px != tr_px || prev_py != tr_py) && dmrun_pixel_ray_clear(tr_px, tr_py, prev_px, prev_py, z, null, trailer, trailer.pass_flags))
			aim_x = prev_px
			aim_y = prev_py
		else if(crumb_turf && crumb_turf != trailer.loc && !crumb_turf.density)
			aim_x = (crumb_turf.x - 1) * ICON_SIZE_X
			aim_y = (crumb_turf.y - 1) * ICON_SIZE_Y
		else if(loc.x != trailer.x && loc.y != trailer.y)
			var/turf/c1 = locate(loc.x, trailer.y, z)
			var/turf/c2 = locate(trailer.x, loc.y, z)
			if(c1 && !c1.density && c1 != trailer.loc)
				aim_x = (c1.x - 1) * ICON_SIZE_X
				aim_y = (c1.y - 1) * ICON_SIZE_Y
			else if(c2 && !c2.density && c2 != trailer.loc)
				aim_x = (c2.x - 1) * ICON_SIZE_X
				aim_y = (c2.y - 1) * ICON_SIZE_Y
	var/ax = aim_x - tr_px
	var/ay = aim_y - tr_py
	var/adist = sqrt(ax * ax + ay * ay)
	var/step_dx = 0
	var/step_dy = 0
	if(adist > 0.01)
		var/move_len = min(want_move, adist)
		step_dx = clamp(round(ax * (move_len / adist), 1), -ICON_SIZE_X, ICON_SIZE_X)
		step_dy = clamp(round(ay * (move_len / adist), 1), -ICON_SIZE_Y, ICON_SIZE_Y)
	if((step_dx || step_dy) && trailer.dmrun_can_pixel_move())
		trailer.set_glide_size(glide_size)
		var/old_tr_px = tr_px
		var/old_tr_py = tr_py
		trailer.dmrun_step_pixels(step_dx, step_dy, TRUE, FALSE, FALSE, TRUE)
		if(!QDELETED(trailer) && isturf(trailer.loc) && dmrun_pixel_x(trailer) == old_tr_px && dmrun_pixel_y(trailer) == old_tr_py && dist > ICON_SIZE_ALL * 1.5)
			if(abs(step_dx) >= abs(step_dy))
				if(step_dx)
					trailer.dmrun_step_pixels(step_dx, 0, TRUE, FALSE, FALSE, TRUE)
				if(!QDELETED(trailer) && step_dy)
					trailer.dmrun_step_pixels(0, step_dy, TRUE, FALSE, FALSE, TRUE)
			else
				if(step_dy)
					trailer.dmrun_step_pixels(0, step_dy, TRUE, FALSE, FALSE, TRUE)
				if(!QDELETED(trailer) && step_dx)
					trailer.dmrun_step_pixels(step_dx, 0, TRUE, FALSE, FALSE, TRUE)
#endif
