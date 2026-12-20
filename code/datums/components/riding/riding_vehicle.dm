// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
// For any /obj/vehicle's that can be ridden

#ifdef DMRUN
/datum/component/riding/vehicle
	var/tmp/dmrun_drive_fraction = 1
	var/tmp/dmrun_pixel_accum = 0
	var/tmp/dmrun_pixel_accum_time = 0
#endif

/datum/component/riding/vehicle/Initialize(mob/living/riding_mob, force = FALSE, ride_check_flags = (RIDER_NEEDS_LEGS | RIDER_NEEDS_ARMS))
	if(!isvehicle(parent))
		return COMPONENT_INCOMPATIBLE
#ifdef DMRUN
	if(!force && isliving(riding_mob))
		var/mob_scale = dmrun_mob_scale(riding_mob)
		if(HAS_TRAIT(riding_mob, TRAIT_OVERSIZED))
			mob_scale = max(mob_scale, 2.0)
		if(mob_scale > dmrun_effective_scale(parent) * 1.6)
			to_chat(riding_mob, span_warning(LANG("obj.313f0031a1f3e683", null)))
			return COMPONENT_INCOMPATIBLE
#endif
	return ..()

/datum/component/riding/vehicle/RegisterWithParent()
	. = ..()
	RegisterSignal(parent, COMSIG_RIDDEN_DRIVER_MOVE, PROC_REF(driver_move))

/datum/component/riding/vehicle/riding_can_z_move(atom/movable/movable_parent, direction, turf/start, turf/destination, z_move_flags, mob/living/rider)
	if(!(z_move_flags & ZMOVE_CAN_FLY_CHECKS))
		return COMPONENT_RIDDEN_ALLOW_Z_MOVE

	if(!keycheck(rider))
		if(z_move_flags & ZMOVE_FEEDBACK)
			to_chat(rider, span_warning(LANG("datum.5a551ecf92b32b97", list(movable_parent))))
		return COMPONENT_RIDDEN_STOP_Z_MOVE
	if(HAS_TRAIT(rider, TRAIT_INCAPACITATED))
		if(z_move_flags & ZMOVE_FEEDBACK)
			to_chat(rider, span_warning(LANG("datum.f97dbea23e0a72d1", list(movable_parent))))
		return COMPONENT_RIDDEN_STOP_Z_MOVE
	if(ride_check_flags & RIDER_NEEDS_LEGS && HAS_TRAIT(rider, TRAIT_FLOORED))
		if(z_move_flags & ZMOVE_FEEDBACK)
			to_chat(rider, span_warning(LANG("datum.32ed79457be494f1", list(movable_parent))))
		return COMPONENT_RIDDEN_STOP_Z_MOVE
	if(ride_check_flags & RIDER_NEEDS_ARMS && HAS_TRAIT(rider, TRAIT_HANDS_BLOCKED))
		if(z_move_flags & ZMOVE_FEEDBACK)
			to_chat(rider, span_warning(LANG("datum.aa430d0c8e627e2d", list(movable_parent))))
		return COMPONENT_RIDDEN_STOP_Z_MOVE
	return COMPONENT_RIDDEN_ALLOW_Z_MOVE

/datum/component/riding/vehicle/driver_move(atom/movable/movable_parent, mob/living/user, direction)
	if(!COOLDOWN_FINISHED(src, vehicle_move_cooldown))
		return COMPONENT_DRIVER_BLOCK_MOVE
	var/obj/vehicle/vehicle_parent = parent

	if(!keycheck(user))
		if(COOLDOWN_FINISHED(src, message_cooldown))
			to_chat(user, span_warning(LANG("datum.5a551ecf92b32b97", list(vehicle_parent))))
			COOLDOWN_START(src, message_cooldown, 5 SECONDS)
		return COMPONENT_DRIVER_BLOCK_MOVE

	if(HAS_TRAIT(user, TRAIT_INCAPACITATED))
		if(ride_check_flags & UNBUCKLE_DISABLED_RIDER)
			vehicle_parent.unbuckle_mob(user, TRUE)
			user.visible_message(span_danger(LANG("datum.46cceb71022a59a0", list(user, vehicle_parent))),\
			span_danger(LANG("datum.8591ebcc35e239ff", list(vehicle_parent))))
			user.Stun(3 SECONDS)

		if(COOLDOWN_FINISHED(src, message_cooldown))
			to_chat(user, span_warning(LANG("datum.07e5cbc73fcf6cf5", list(vehicle_parent))))
			COOLDOWN_START(src, message_cooldown, 5 SECONDS)
		return COMPONENT_DRIVER_BLOCK_MOVE

	if(ride_check_flags & RIDER_NEEDS_LEGS && HAS_TRAIT(user, TRAIT_FLOORED))
		if(ride_check_flags & UNBUCKLE_DISABLED_RIDER)
			vehicle_parent.unbuckle_mob(user, TRUE)
			user.visible_message(span_danger(LANG("datum.46cceb71022a59a0", list(user, vehicle_parent))),\
			span_danger(LANG("datum.19a4caf2a9863c6e", list(vehicle_parent))))
			user.Stun(3 SECONDS)

		if(COOLDOWN_FINISHED(src, message_cooldown))
			to_chat(user, span_warning(LANG("datum.c930b41c3be794a4", list(vehicle_parent))))
			COOLDOWN_START(src, message_cooldown, 5 SECONDS)
		return COMPONENT_DRIVER_BLOCK_MOVE

	if(ride_check_flags & RIDER_NEEDS_ARMS && HAS_TRAIT(user, TRAIT_HANDS_BLOCKED))
		if(ride_check_flags & UNBUCKLE_DISABLED_RIDER)
			vehicle_parent.unbuckle_mob(user, TRUE)
			user.visible_message(span_danger(LANG("datum.46cceb71022a59a0", list(user, vehicle_parent))),\
			span_danger(LANG("datum.b53693b1bc52f5f4", list(vehicle_parent))))
			user.Stun(3 SECONDS)

		if(COOLDOWN_FINISHED(src, message_cooldown))
			to_chat(user, span_warning(LANG("datum.00496189e0b9876e", list(vehicle_parent))))
			COOLDOWN_START(src, message_cooldown, 5 SECONDS)
		return COMPONENT_DRIVER_BLOCK_MOVE

	//BUBBER EDIT
#ifdef DMRUN
	if(isliving(user))
		var/driver_scale = dmrun_mob_scale(user)
		if(HAS_TRAIT(user, TRAIT_OVERSIZED))
			driver_scale = max(driver_scale, 2.0)
		if(driver_scale > dmrun_effective_scale(vehicle_parent) * 1.6)
			if(ride_check_flags & UNBUCKLE_DISABLED_RIDER)
				vehicle_parent.unbuckle_mob(user, TRUE)
			if(COOLDOWN_FINISHED(src, message_cooldown))
				to_chat(user, span_warning(LANG("obj.313f0031a1f3e683", null)))
				COOLDOWN_START(src, message_cooldown, 5 SECONDS)
			return COMPONENT_DRIVER_BLOCK_MOVE
#endif
	if(HAS_TRAIT(user, TRAIT_NO_VEHICLE))
		if(ride_check_flags & UNBUCKLE_DISABLED_RIDER)
			vehicle_parent.unbuckle_mob(user, TRUE)
			user.visible_message(span_danger(LANG("datum.46cceb71022a59a0", list(user, vehicle_parent))),\
			span_danger(LANG("datum.d60688e2a27a63fe", list(vehicle_parent))))

			user.adjust_stamina_loss(35)
			playsound(src, 'sound/effects/bang.ogg', 40, TRUE)
			var/atom/throw_target = get_edge_target_turf(user, pick(GLOB.cardinals))
			user.throw_at(throw_target, 1, 1)
			user.Stun(2 SECONDS)

		if(COOLDOWN_FINISHED(src, message_cooldown))
			to_chat(user, span_warning(LANG("datum.07e5cbc73fcf6cf5", list(vehicle_parent))))
			COOLDOWN_START(src, message_cooldown, 5 SECONDS)
		return COMPONENT_DRIVER_BLOCK_MOVE

	handle_ride(user, direction)
	return ..()
	//BUBBER EDIT END

/// This handles the actual movement for vehicles once [/datum/component/riding/vehicle/proc/driver_move] has given us the green light
/datum/component/riding/vehicle/proc/handle_ride(mob/user, direction)
	var/atom/movable/movable_parent = parent

	var/turf/next = get_step(movable_parent, direction)
	var/turf/current = get_turf(movable_parent)
	if(!istype(next) || !istype(current))
		return //not happening.
#ifndef DMRUN
	if(!turf_check(next, current))
		to_chat(user, span_warning(LANG("datum.68f10628787bbd95", list(movable_parent, next))))
		return
#endif
	if(!Process_Spacemove(direction) || !isturf(movable_parent.loc))
		return

#ifdef DMRUN
	dmrun_drive_fraction = 1
	var/move_delay = vehicle_move_delay
	if(NSCOMPONENT(direction) && EWCOMPONENT(direction))
		move_delay = FLOOR(move_delay * sqrt(2), world.tick_lag)
	if(dmrun_cell_movement_enabled() && movable_parent.dmrun_can_pixel_move())
		var/tile_delay = max(move_delay, world.tick_lag)
		if(world.time - dmrun_pixel_accum_time > 3 * world.tick_lag)
			dmrun_pixel_accum = 0
		dmrun_pixel_accum = clamp(dmrun_pixel_accum, 0, 1)
		var/exact_stride = ICON_SIZE_ALL * world.tick_lag / tile_delay
		dmrun_pixel_accum_time = world.time
		var/next_accum
		var/stride
		var/step_cooldown = world.tick_lag
		if(exact_stride < 1)
			stride = 1
			next_accum = 1
			step_cooldown = max(world.tick_lag, tile_delay * stride / ICON_SIZE_ALL)
		else
			next_accum = dmrun_pixel_accum + exact_stride
			stride = clamp(floor(next_accum), 1, ICON_SIZE_ALL)
		var/dir_x = !!(direction & EAST) - !!(direction & WEST)
		var/dir_y = !!(direction & NORTH) - !!(direction & SOUTH)
		var/move_dx = stride * dir_x
		var/move_dy = stride * dir_y
		var/room_x = dir_x > 0 ? max(0, (ICON_SIZE_X / 2 - 1) - movable_parent.step_x) : (dir_x < 0 ? max(0, movable_parent.step_x - (-ICON_SIZE_X / 2)) : 0)
		var/room_y = dir_y > 0 ? max(0, (ICON_SIZE_Y / 2 - 1) - movable_parent.step_y) : (dir_y < 0 ? max(0, movable_parent.step_y - (-ICON_SIZE_Y / 2)) : 0)
		var/turf/blocked_turf
		var/proj_sx = movable_parent.step_x + move_dx
		var/proj_sy = movable_parent.step_y + move_dy
		var/cross_x = proj_sx >= ICON_SIZE_X / 2 ? EAST : (proj_sx < -ICON_SIZE_X / 2 ? WEST : NONE)
		var/cross_y = proj_sy >= ICON_SIZE_Y / 2 ? NORTH : (proj_sy < -ICON_SIZE_Y / 2 ? SOUTH : NONE)
		if(cross_x)
			var/turf/tx_turf = get_step(current, cross_x)
			if(!istype(tx_turf) || !turf_check(tx_turf, current))
				blocked_turf = tx_turf
				move_dx = dir_x * min(abs(move_dx), room_x)
		if(cross_y)
			var/turf/ty_turf = get_step(current, cross_y)
			if(!istype(ty_turf) || !turf_check(ty_turf, current))
				if(!blocked_turf)
					blocked_turf = ty_turf
				move_dy = dir_y * min(abs(move_dy), room_y)
		var/final_cx = (movable_parent.step_x + move_dx >= ICON_SIZE_X / 2 ? EAST : (movable_parent.step_x + move_dx < -ICON_SIZE_X / 2 ? WEST : NONE))
		var/final_cy = (movable_parent.step_y + move_dy >= ICON_SIZE_Y / 2 ? NORTH : (movable_parent.step_y + move_dy < -ICON_SIZE_Y / 2 ? SOUTH : NONE))
		if(final_cx && final_cy)
			var/turf/tdiag = get_step(current, final_cx | final_cy)
			if(!istype(tdiag) || !turf_check(tdiag, current))
				blocked_turf = tdiag
				if(abs(move_dx) - room_x >= abs(move_dy) - room_y)
					move_dy = dir_y * min(abs(move_dy), room_y)
				else
					move_dx = dir_x * min(abs(move_dx), room_x)
		if(!move_dx && !move_dy)
			to_chat(user, span_warning(LANG("datum.68f10628787bbd95", list(movable_parent, blocked_turf || next))))
			return
		var/used_stride = max(abs(move_dx), abs(move_dy))
		movable_parent.set_glide_size(DELAY_TO_GLIDE_SIZE(move_delay))
		var/step_result = NONE
		if(move_dx && move_dy && abs(move_dx) != abs(move_dy))
			step_result = movable_parent.dmrun_step_pixels(move_dx, move_dy, TRUE)
		else
			var/step_dir = (move_dx > 0 ? EAST : move_dx < 0 ? WEST : NONE) | (move_dy > 0 ? NORTH : move_dy < 0 ? SOUTH : NONE)
			step_result = movable_parent.dmrun_step_direction(step_dir, used_stride)
		if(step_result)
			dmrun_pixel_accum = clamp(next_accum - used_stride, 0, 1)
			dmrun_drive_fraction = used_stride / ICON_SIZE_ALL
			for(var/mob/living/rider as anything in movable_parent.buckled_mobs)
				if(rider.loc == movable_parent.loc && rider.buckled == movable_parent)
					dmrun_set_cell_step(rider, movable_parent.step_x, movable_parent.step_y)
		else
			dmrun_pixel_accum = 0
		COOLDOWN_START(src, vehicle_move_cooldown, step_cooldown)
		if(QDELETED(src))
			return
		update_parent_layer_and_offsets(movable_parent.dir)
		return TRUE
	else
		if(!turf_check(next, current))
			to_chat(user, span_warning(LANG("datum.68f10628787bbd95", list(movable_parent, next))))
			return
		if(movable_parent.step_x || movable_parent.step_y)
			dmrun_set_cell_step(movable_parent, 0, 0)
		step(movable_parent, direction)
#else
	step(movable_parent, direction)
	var/move_delay = vehicle_move_delay
	if(NSCOMPONENT(direction) && EWCOMPONENT(direction))
		move_delay = FLOOR(move_delay * sqrt(2), world.tick_lag)
#endif
#ifdef DMRUN
	COOLDOWN_START(src, vehicle_move_cooldown, move_delay)
#else
	COOLDOWN_START(src, vehicle_move_cooldown, move_delay)
#endif

	if(QDELETED(src))
		return
	update_parent_layer_and_offsets(movable_parent.dir)
	return TRUE

/datum/component/riding/vehicle/atv
	keytype = /obj/item/key/atv
	ride_check_flags = RIDER_NEEDS_LEGS | RIDER_NEEDS_ARMS | UNBUCKLE_DISABLED_RIDER
	vehicle_move_delay = 1.5

/datum/component/riding/vehicle/atv/get_rider_offsets_and_layers(pass_index, mob/offsetter)
	return list(
		TEXT_NORTH = list(0, 4),
		TEXT_SOUTH = list(0, 4),
		TEXT_EAST =  list(0, 4),
		TEXT_WEST =  list(0, 4),
	)

/datum/component/riding/vehicle/atv/get_parent_offsets_and_layers()
	return list(
		TEXT_NORTH = list(0, 0, OBJ_LAYER),
		TEXT_SOUTH = list(0, 0, ABOVE_MOB_LAYER),
		TEXT_EAST =  list(0, 0, OBJ_LAYER),
		TEXT_WEST =  list(0, 0, OBJ_LAYER),
	)

/datum/component/riding/vehicle/bicycle
	ride_check_flags = RIDER_NEEDS_LEGS | RIDER_NEEDS_ARMS | UNBUCKLE_DISABLED_RIDER
	vehicle_move_delay = 0

/datum/component/riding/vehicle/bicycle/get_rider_offsets_and_layers(pass_index, mob/offsetter)
	return list(
		TEXT_NORTH = list(0, 4),
		TEXT_SOUTH = list(0, 4),
		TEXT_EAST =  list(0, 4),
		TEXT_WEST =  list(0, 4),
	)

/datum/component/riding/vehicle/lavaboat
	ride_check_flags = NONE // not sure
	keytype = /obj/item/oar
	/// The turfs we can move on.
	var/allowed_turfs = list(/turf/open/lava, /turf/open/water)

/datum/component/riding/vehicle/lavaboat/Initialize(mob/living/riding_mob, force, ride_check_flags, potion_boost)
	. = ..()
	allowed_turf_typecache = typecacheof(allowed_turfs)

/datum/component/riding/vehicle/lavaboat/get_parent_offsets_and_layers()
	return list(
		TEXT_NORTH = list(0, 0, ABOVE_MOB_LAYER),
		TEXT_SOUTH = list(0, 0, ABOVE_MOB_LAYER),
		TEXT_EAST =  list(0, 0, ABOVE_MOB_LAYER),
		TEXT_WEST =  list(0, 0, ABOVE_MOB_LAYER),
	)

/datum/component/riding/vehicle/lavaboat/dragonboat
	vehicle_move_delay = 1
	keytype = null

/datum/component/riding/vehicle/lavaboat/dragonboat/get_rider_offsets_and_layers(pass_index, mob/offsetter)
	return list(
		TEXT_NORTH = list(1, 2),
		TEXT_SOUTH = list(1, 2),
		TEXT_EAST =  list(1, 2),
		TEXT_WEST =  list(1, 2),
	)

/datum/component/riding/vehicle/janicart
	keytype = /obj/item/key/janitor

/datum/component/riding/vehicle/janicart/get_rider_offsets_and_layers(pass_index, mob/offsetter)
	return list(
		TEXT_NORTH = list( 0, 4),
		TEXT_SOUTH = list( 0, 7),
		TEXT_EAST =  list(-12, 7),
		TEXT_WEST =  list( 12, 7),
	)

/datum/component/riding/vehicle/scooter
	ride_check_flags = RIDER_NEEDS_LEGS | RIDER_NEEDS_ARMS | UNBUCKLE_DISABLED_RIDER

/datum/component/riding/vehicle/scooter/get_rider_offsets_and_layers(pass_index, mob/offsetter)
	if(iscyborg(offsetter))
		return list(
			TEXT_NORTH = list(0, 2),
			TEXT_SOUTH = list(0, 2),
			TEXT_EAST =  list(0, 2),
			TEXT_WEST =  list(2, 2),
		)
	return list(
		TEXT_NORTH = list( 2, 2),
		TEXT_SOUTH = list(-2, 2),
		TEXT_EAST =  list( 0, 2),
		TEXT_WEST =  list( 2, 2),
	)

/datum/component/riding/vehicle/scooter/skateboard
	vehicle_move_delay = 1.5
	ride_check_flags = RIDER_NEEDS_LEGS | UNBUCKLE_DISABLED_RIDER
	///If TRUE, the vehicle will be slower (but safer) to ride on walk intent.
	var/can_slow_down = TRUE

/datum/component/riding/vehicle/scooter/skateboard/get_rider_offsets_and_layers(pass_index, mob/offsetter)
	return list(
		TEXT_NORTH = list(0, 5),
		TEXT_SOUTH = list(0, 5),
		TEXT_EAST =  list(0, 5),
		TEXT_WEST =  list(2, 5),
	)

/datum/component/riding/vehicle/scooter/skateboard/get_parent_offsets_and_layers()
	return list(
		TEXT_NORTH = list(0, 0, ABOVE_MOB_LAYER),
		TEXT_SOUTH = list(0, 0, ABOVE_MOB_LAYER),
		TEXT_EAST =  list(0, 0, OBJ_LAYER),
		TEXT_WEST =  list(0, 0, OBJ_LAYER),
	)

/datum/component/riding/vehicle/scooter/skateboard/RegisterWithParent()
	. = ..()
	if(can_slow_down)
		RegisterSignal(parent, COMSIG_ATOM_EXAMINE, PROC_REF(on_examine))
	var/obj/vehicle/ridden/scooter/skateboard/board = parent
	if(istype(board))
		board.can_slow_down = can_slow_down

/datum/component/riding/vehicle/scooter/skateboard/proc/on_examine(datum/source, mob/user, list/examine_list)
	SIGNAL_HANDLER
	examine_list += span_notice(LANG("datum.b589a37f799c711c", list(EXAMINE_HINT("walk"))))

/datum/component/riding/vehicle/scooter/skateboard/vehicle_mob_buckle(datum/source, mob/living/rider, force = FALSE)
	. = ..()
	if(!can_slow_down)
		return
	RegisterSignal(rider, COMSIG_MOVE_INTENT_TOGGLED, PROC_REF(toggle_move_delay))
	if(rider.move_intent == MOVE_INTENT_WALK)
		vehicle_move_delay += 0.6

/datum/component/riding/vehicle/scooter/skateboard/handle_unbuckle(mob/living/rider)
	. = ..()
	if(!can_slow_down)
		return
	UnregisterSignal(rider, COMSIG_MOVE_INTENT_TOGGLED)
	if(rider.move_intent == MOVE_INTENT_WALK)
		vehicle_move_delay -= 0.6

/datum/component/riding/vehicle/scooter/skateboard/proc/toggle_move_delay(mob/living/rider)
	SIGNAL_HANDLER
	if(rider.move_intent == MOVE_INTENT_WALK)
		vehicle_move_delay += 0.6
	else
		vehicle_move_delay -= 0.6

/datum/component/riding/vehicle/scooter/skateboard/pro
	vehicle_move_delay = 1

///This one lets the rider ignore gravity, move in zero g and son on, but only on ground turfs or at most one z-level above them.
/datum/component/riding/vehicle/scooter/skateboard/hover
	vehicle_move_delay = 1
	override_allow_spacemove = TRUE

/datum/component/riding/vehicle/scooter/skateboard/hover/RegisterWithParent()
	. = ..()
	RegisterSignal(parent, COMSIG_ATOM_HAS_GRAVITY, PROC_REF(check_grav))
	RegisterSignal(parent, COMSIG_MOVABLE_SPACEMOVE, PROC_REF(check_drifting))
	hover_check()

///Makes sure that the vehicle is grav-less if capable of zero-g movement. Forced gravity will honestly screw this.
/datum/component/riding/vehicle/scooter/skateboard/hover/proc/check_grav(datum/source, turf/gravity_turf, list/gravs)
	SIGNAL_HANDLER
	if(override_allow_spacemove)
		gravs += 0

///Makes sure the vehicle isn't drifting while it can be maneuvered.
/datum/component/riding/vehicle/scooter/skateboard/hover/proc/check_drifting(datum/source, movement_dir, continuous_move)
	SIGNAL_HANDLER
	if(override_allow_spacemove)
		return COMSIG_MOVABLE_STOP_SPACEMOVE

/datum/component/riding/vehicle/scooter/skateboard/hover/vehicle_moved(atom/movable/source, oldloc, dir, forced)
	. = ..()
	hover_check(TRUE)

///Makes sure that the hoverboard can move in zero-g in (open) space but only there's a ground turf on the z-level below.
/datum/component/riding/vehicle/scooter/skateboard/hover/proc/hover_check(is_moving = FALSE)
	var/atom/movable/movable = parent
	if(!is_space_or_openspace(movable.loc))
		on_hover_enabled()
		return
	var/turf/open/our_turf = movable.loc
	var/turf/below = GET_TURF_BELOW(our_turf)

	if(!check_space_turf(our_turf))
		on_hover_fail()
		return
	//it's open space without support and the turf below is null or space without lattice, or if it'd fall several z-levels.
	if(isopenspaceturf(our_turf) && our_turf.zPassOut(DOWN) && (isnull(below) || !check_space_turf(below) || (below.zPassOut(DOWN) && below.zPassIn(DOWN))))
		on_hover_fail(our_turf, below, is_moving)
		return
	on_hover_enabled()

///Part of the hover_check proc that returns false if it's a space turf without lattice or such.
/datum/component/riding/vehicle/scooter/skateboard/hover/proc/check_space_turf(turf/turf)
	if(!isspaceturf(turf))
		return TRUE
	for(var/obj/object in turf.contents)
		if(object.obj_flags & BLOCK_Z_OUT_DOWN)
			return TRUE
	return FALSE

///Called by hover_check() when the hoverboard is on a valid turf.
/datum/component/riding/vehicle/scooter/skateboard/hover/proc/on_hover_enabled()
	override_allow_spacemove = TRUE

///Called by hover_check() when the hoverboard is on space or open space turf without a support underneath it.
/datum/component/riding/vehicle/scooter/skateboard/hover/proc/on_hover_fail(turf/open/our_turf, turf/turf_below, is_moving)
	override_allow_spacemove = FALSE
	if(turf_below)
		our_turf.zFall(parent, falling_from_move = is_moving)

/datum/component/riding/vehicle/scooter/skateboard/hover/holy
	var/is_slown_down = FALSE

/datum/component/riding/vehicle/scooter/skateboard/hover/holy/on_hover_enabled()
	if(!is_slown_down)
		return
	is_slown_down = FALSE
	vehicle_move_delay -= 1

/datum/component/riding/vehicle/scooter/skateboard/hover/holy/on_hover_fail(turf/open/our_turf, turf/turf_below, is_moving)
	if(is_slown_down)
		return
	is_slown_down = TRUE
	vehicle_move_delay += 1

/datum/component/riding/vehicle/scooter/skateboard/wheelys
	vehicle_move_delay = 1.75 // SKYRAT EDIT - ORIGINAL: 0
	can_slow_down = FALSE

/datum/component/riding/vehicle/scooter/skateboard/wheelys/rollerskates
	vehicle_move_delay = 1.5

/datum/component/riding/vehicle/scooter/skateboard/wheelys/skishoes
	vehicle_move_delay = 1

/datum/component/riding/vehicle/scooter/skateboard/wheelys/skishoes/Initialize(mob/living/riding_mob, force, ride_check_flags, potion_boost)
	. = ..()
	allowed_turf_typecache = typecacheof(list(/turf/open/misc/asteroid/snow, /turf/open/misc/snow, /turf/open/floor/holofloor/snow, /turf/open/misc/ice, /turf/open/floor/fake_snow))

/datum/component/riding/vehicle/secway
	keytype = /obj/item/key/security
	vehicle_move_delay = 1.75
	ride_check_flags = RIDER_NEEDS_LEGS | RIDER_NEEDS_ARMS | UNBUCKLE_DISABLED_RIDER

/datum/component/riding/vehicle/secway/get_rider_offsets_and_layers(pass_index, mob/offsetter)
	return list(
		TEXT_NORTH = list(0, 4),
		TEXT_SOUTH = list(0, 4),
		TEXT_EAST =  list(0, 4),
		TEXT_WEST =  list(0, 4),
	)

/datum/component/riding/vehicle/secway/driver_move(mob/living/user, direction)
	var/obj/vehicle/ridden/secway/the_secway = parent

	if(keycheck(user) && the_secway.eddie_murphy)
		if(COOLDOWN_FINISHED(src, message_cooldown))
			the_secway.visible_message(span_warning(LANG("datum.82503669978b27c4", list(the_secway))))
			playsound(get_turf(the_secway), 'sound/effects/stall.ogg', 70)
			COOLDOWN_START(src, message_cooldown, 0.75 SECONDS)
		return COMPONENT_DRIVER_BLOCK_MOVE
	return ..()

/datum/component/riding/vehicle/speedbike
	vehicle_move_delay = 0
	override_allow_spacemove = TRUE
	ride_check_flags = RIDER_NEEDS_LEGS | RIDER_NEEDS_ARMS | UNBUCKLE_DISABLED_RIDER

/datum/component/riding/vehicle/speedbike/get_rider_offsets_and_layers(pass_index, mob/offsetter)
	return list(
		TEXT_NORTH = list( 0, -8),
		TEXT_SOUTH = list( 0,  4),
		TEXT_EAST =  list(-10, 5),
		TEXT_WEST =  list( 10, 5),
	)

/datum/component/riding/vehicle/speedbike/get_parent_offsets_and_layers()
	return list(
		TEXT_NORTH = list(-16, -16),
		TEXT_SOUTH = list(-16, -16),
		TEXT_EAST =  list(-18,   0),
		TEXT_WEST =  list(-18,   0),
	)

/datum/component/riding/vehicle/speedwagon
	vehicle_move_delay = 0

/datum/component/riding/vehicle/speedwagon/get_rider_offsets_and_layers(pass_index, mob/offsetter)
	switch(pass_index)
		if(1)
			return list(
				TEXT_NORTH = list(-10, -4),
				TEXT_SOUTH = list( 16, -4),
				TEXT_EAST =  list( -4, 30),
				TEXT_WEST =  list(  4, -3),
			)
		if(2)
			return list(
				TEXT_NORTH = list( 19, -5),
				TEXT_SOUTH = list(-13,  3),
				TEXT_EAST =  list( -4, -3),
				TEXT_WEST =  list(  4, 28),
			)
		if(3)
			return list(
				TEXT_NORTH = list(-10, -18),
				TEXT_SOUTH = list( 16,  25),
				TEXT_EAST =  list(-22,  30),
				TEXT_WEST =  list( 22,  -3,),
			)
		if(4)
			return list(
				TEXT_NORTH = list( 19, -18),
				TEXT_SOUTH = list(-13,  25),
				TEXT_EAST =  list(-22,   3),
				TEXT_WEST =  list( 22,  28),
			)

/datum/component/riding/vehicle/speedwagon/get_parent_offsets_and_layers()
	. = ..()
	return list(
		TEXT_NORTH = list(-48, -48, BELOW_MOB_LAYER),
		TEXT_SOUTH = list(-48, -48, BELOW_MOB_LAYER),
		TEXT_EAST =  list(-48, -48, BELOW_MOB_LAYER),
		TEXT_WEST =  list(-48, -48, BELOW_MOB_LAYER),
	)

/datum/component/riding/vehicle/wheelchair
	vehicle_move_delay = 0
	ride_check_flags = RIDER_NEEDS_ARMS

/datum/component/riding/vehicle/wheelchair/get_parent_offsets_and_layers()
	return list(
		TEXT_NORTH = list(0, 0),
		TEXT_SOUTH = list(0, 0),
		TEXT_EAST =  list(0, 0),
		TEXT_WEST =  list(0, 0),
	)

/datum/component/riding/vehicle/wheelchair/hand
	/// Magic number used in calculating the speed of the wheelchair
	var/delay_multiplier = 6.7

/datum/component/riding/vehicle/wheelchair/hand/driver_move(obj/vehicle/vehicle_parent, mob/living/user, direction)
	vehicle_move_delay = round(CONFIG_GET(number/movedelay/run_delay) * delay_multiplier) / clamp(user.usable_hands, 1, 2)
	return ..()

/datum/component/riding/vehicle/wheelchair/motorized

/datum/component/riding/vehicle/wheelchair/motorized/driver_move(obj/vehicle/vehicle_parent, mob/living/user, direction)
	var/obj/vehicle/ridden/wheelchair/motorized/our_chair = parent
	var/speed = our_chair.speed
	var/delay_multiplier = our_chair.delay_multiplier
	vehicle_move_delay = round(CONFIG_GET(number/movedelay/run_delay) * delay_multiplier) / speed
	return ..()

/datum/component/riding/vehicle/wheelchair/motorized/handle_ride(mob/user, direction)
	. = ..()
	var/obj/vehicle/ridden/wheelchair/motorized/our_chair = parent
	if(istype(our_chair) && our_chair.power_cell)
#ifdef DMRUN
		our_chair.power_cell.use(our_chair.energy_usage / max(our_chair.power_efficiency, 1) * 0.05 * dmrun_drive_fraction)
#else
		our_chair.power_cell.use(our_chair.energy_usage / max(our_chair.power_efficiency, 1) * 0.05)
#endif

/datum/component/riding/vehicle/golfcart
	ride_check_flags = RIDER_NEEDS_ARMS | UNBUCKLE_DISABLED_RIDER
	vehicle_move_delay = 1.5
	keytype = /obj/item/key/golfcart

/datum/component/riding/vehicle/golfcart/restore_parent_layer_and_offsets()
	// just don't restore anything.
	// restoring layers fucks stuff to do with the rear part
	return

/datum/component/riding/vehicle/golfcart/driver_move(atom/movable/movable_parent, mob/living/user, direction)
	if (!istype(parent, /obj/vehicle/ridden/golfcart))
		return ..()
	var/obj/vehicle/ridden/golfcart/cart = parent
	if (!cart.cell && !cart.is_hotrod())
		return COMPONENT_DRIVER_BLOCK_MOVE
	if (cart.cell)
		if (cart.cell.charge <= 0)
			return COMPONENT_DRIVER_BLOCK_MOVE
#ifdef DMRUN
	var/reversing = FALSE
	if(dmrun_cell_movement_enabled() && cart.child && isturf(cart.child.loc) && isturf(cart.loc))
		var/ddx = !!(direction & EAST) - !!(direction & WEST)
		var/ddy = !!(direction & NORTH) - !!(direction & SOUTH)
		reversing = (ddx * dmrun_pixel_dx(cart, cart.child) + ddy * dmrun_pixel_dy(cart, cart.child)) > 0
	else
		reversing = (get_turf(cart.child) == get_step(cart, direction))
	if(reversing)
#else
	if (get_turf(cart.child) == get_step(cart, direction))
#endif
		cart.set_movedelay_effect(2)
	else
		cart.set_movedelay_effect(1)
	vehicle_move_delay = cart.movedelay
	return ..()

/datum/component/riding/vehicle/golfcart/handle_ride(mob/user, direction)
	. = ..()
	if (!. || !istype(parent, /obj/vehicle/ridden/golfcart))
		return
	var/obj/vehicle/ridden/golfcart/cart = parent
	if (cart.cell)
#ifdef DMRUN
		var/charge_to_use = min(cart.charge_per_move * dmrun_drive_fraction, cart.cell.charge)
#else
		var/charge_to_use = min(cart.charge_per_move, cart.cell.charge)
#endif
		cart.cell.use(charge_to_use)

/datum/component/riding/vehicle/golfcart/update_parent_layer_and_offsets(dir, animate)
	. = ..()
	if (istype(parent, /obj))
		var/obj/objectified = parent
		objectified.update_appearance(UPDATE_ICON)

/datum/component/riding/vehicle/golfcart/get_rider_offsets_and_layers(pass_index, mob/offsetter)
	return list(
		TEXT_NORTH = list(0, -16),
		TEXT_SOUTH = list(0, 10),
		TEXT_EAST =  list(-8, 2),
		TEXT_WEST =  list(8, 2),
	)

/datum/component/riding/vehicle/golfcart/get_parent_offsets_and_layers()
	return list(
		TEXT_NORTH = list(0, 0, ABOVE_MOB_LAYER),
		TEXT_SOUTH = list(0, 0, ABOVE_MOB_LAYER),
		TEXT_EAST =  list(0, 0, VEHICLE_LAYER),
		TEXT_WEST =  list(0, 0, VEHICLE_LAYER),
	)
