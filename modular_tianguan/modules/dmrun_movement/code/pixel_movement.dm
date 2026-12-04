#ifdef DMRUN
/datum/config_entry/flag/dmrun_pixel_movement
	default = TRUE

/atom/movable
	/// A pixel step crossing into this turf. Only the regular Move commit may consume it.
	var/tmp/turf/dmrun_step_destination
	var/tmp/turf/dmrun_step_origin
	var/tmp/dmrun_step_x
	var/tmp/dmrun_step_y
	var/tmp/dmrun_previous_step_x
	var/tmp/dmrun_previous_step_y
	var/tmp/dmrun_partial_step_dir = NONE
	/// Distance traveled since the last tile-equivalent step effects.
	var/tmp/dmrun_step_travel = ICON_SIZE_ALL
	var/tmp/dmrun_suppress_step_effects = FALSE

/mob/living/carbon/human/on_lying_down(new_lying_angle)
	if(step_x || step_y)
		dmrun_set_cell_step(src, 0, 0)
	return ..()

/mob/living/carbon/human/set_stat(new_stat)
	. = ..()
	if(stat == DEAD && (step_x || step_y))
		dmrun_set_cell_step(src, 0, 0)

/proc/dmrun_cell_movement_enabled()
	return CONFIG_GET(flag/dmrun_pixel_movement) && dmrun_pixel_movement_enabled()

/atom/movable/proc/dmrun_can_pixel_move()
	return isturf(loc) && !anchored && !throwing && !currently_z_moving && bound_x >= 0 && bound_y >= 0 && bound_x + bound_width <= ICON_SIZE_X && bound_y + bound_height <= ICON_SIZE_Y

/mob/living/dmrun_can_pixel_move()
	return ..() && stat != DEAD && !remote_control && !incorporeal_move && !buckled && !has_buckled_mobs()

/atom/movable/proc/dmrun_face_step(direction)
	if(set_dir_on_move && dir != direction && !face_mouse)
		setDir(direction)

/mob/dead/observer/dmrun_face_step(direction)
	if(updatedir)
		setDir(direction)

/atom/movable/proc/dmrun_cross_cell(turf/destination, direction, update_direction)
	return Move(destination, direction, 0, update_direction)

/mob/dead/observer/dmrun_cross_cell(turf/destination, direction, update_direction)
	Move(destination, direction, glide_size)
	return loc == destination

/mob/dead/observer/dmrun_step_edge_clear(turf/origin, direction)
	return !!get_step(origin, direction)

/// Check the neighboring turf when the leading edge of the player's footprint reaches it.
/atom/movable/proc/dmrun_step_edge_clear(turf/origin, direction)
	var/turf/neighbor = get_step(origin, direction)
	return neighbor && origin.Exit(src, direction) && loc == origin && neighbor.Enter(src) && loc == origin

/atom/movable/proc/dmrun_apply_cell_step(offset_x, offset_y, update_direction = TRUE)
	var/delta_x = offset_x - step_x
	var/delta_y = offset_y - step_y
	var/direction = (delta_x > 0 ? EAST : delta_x < 0 ? WEST : NONE) | (delta_y > 0 ? NORTH : delta_y < 0 ? SOUTH : NONE)
	if(!direction || !dmrun_set_cell_step(src, offset_x, offset_y))
		return NONE
	dmrun_step_travel = min(ICON_SIZE_ALL, dmrun_step_travel + max(abs(delta_x), abs(delta_y)))
	if(update_direction)
		dmrun_face_step(direction)
	return direction

/atom/movable/proc/dmrun_step_direction(direction, stride, update_direction = TRUE)
	var/turf/origin = loc
	var/old_x = step_x
	var/old_y = step_y
	var/atom/movable/dragged = pulling
	var/turf/dragged_origin
	var/dragged_x
	var/dragged_y
	if(!moving_from_pull && dragged?.pulledby == src && dragged.dmrun_can_pixel_move() && dragged.z == z && get_dir(dragged, src) == direction && get_dist(src, dragged) == 1)
		dragged_origin = dragged.loc
		dragged_x = dragged.step_x
		dragged_y = dragged.step_y
	var/delta_x = stride * (!!(direction & EAST) - !!(direction & WEST))
	var/delta_y = stride * (!!(direction & NORTH) - !!(direction & SOUTH))
	. = dmrun_step_pixels(delta_x, delta_y, update_direction)
	if(!. || !dragged_origin || !isturf(loc) || z != origin.z || dragged?.pulledby != src || pulling != dragged || !dragged.dmrun_can_pixel_move())
		return
	delta_x = (x - origin.x) * ICON_SIZE_X + step_x - old_x
	delta_y = (y - origin.y) * ICON_SIZE_Y + step_y - old_y
	dragged.moving_from_pull = src
	dragged.set_glide_size(glide_size)
	if(dragged.loc == dragged_origin)
		dragged.dmrun_step_pixels(delta_x, delta_y, FALSE)
	else if(dragged.z == dragged_origin.z)
		// The original grid pull already ran. Commit only its pixel residue.
		var/residue_x = (dragged_origin.x - dragged.x) * ICON_SIZE_X + dragged_x + delta_x
		var/residue_y = (dragged_origin.y - dragged.y) * ICON_SIZE_Y + dragged_y + delta_y
		dmrun_set_cell_step(dragged, residue_x, residue_y)
	dragged.moving_from_pull = null

/atom/movable/proc/dmrun_step_pixels(delta_x, delta_y, update_direction = TRUE)
	if(!dmrun_can_pixel_move() || (!delta_x && !delta_y))
		return NONE
	var/turf/origin = loc
	var/old_step_x = step_x
	var/old_step_y = step_y
	var/stride = max(abs(delta_x), abs(delta_y))
	var/direction = (delta_x > 0 ? EAST : delta_x < 0 ? WEST : NONE) | (delta_y > 0 ? NORTH : delta_y < 0 ? SOUTH : NONE)
	var/offset_x = old_step_x + delta_x
	var/offset_y = old_step_y + delta_y
	var/half_width = ICON_SIZE_X / 2
	var/half_height = ICON_SIZE_Y / 2
	var/edge_x = ICON_SIZE_X / 4
	var/edge_y = ICON_SIZE_Y / 4

	// A center-cell step keeps the original Move checks for the actual crossing.
	// Check a leading edge separately when it reaches a neighboring turf first.
	if((offset_x > edge_x && offset_x < half_width && offset_x > step_x) || (offset_x < -edge_x && offset_x >= -half_width && offset_x < step_x))
		if(!dmrun_step_edge_clear(origin, offset_x > 0 ? EAST : WEST))
			offset_x = offset_x > 0 ? max(old_step_x, edge_x) : min(old_step_x, -edge_x)
	if(loc != origin || QDELETED(src))
		return FALSE
	if((offset_y > edge_y && offset_y < half_height && offset_y > step_y) || (offset_y < -edge_y && offset_y >= -half_height && offset_y < step_y))
		if(!dmrun_step_edge_clear(origin, offset_y > 0 ? NORTH : SOUTH))
			offset_y = offset_y > 0 ? max(old_step_y, edge_y) : min(old_step_y, -edge_y)
	if(loc != origin || QDELETED(src))
		return FALSE

	var/crossing_dir = (offset_x >= half_width ? EAST : offset_x < -half_width ? WEST : NONE) | (offset_y >= half_height ? NORTH : offset_y < -half_height ? SOUTH : NONE)
	if(!crossing_dir)
		return dmrun_apply_cell_step(offset_x, offset_y, update_direction)

	var/turf/destination = get_step(origin, crossing_dir)
	if(!destination)
		return FALSE
	dmrun_step_destination = destination
	dmrun_step_origin = origin
	dmrun_previous_step_x = old_step_x
	dmrun_previous_step_y = old_step_y
	dmrun_partial_step_dir = NONE
	dmrun_step_x = offset_x - (destination.x - origin.x) * ICON_SIZE_X
	dmrun_step_y = offset_y - (destination.y - origin.y) * ICON_SIZE_Y
	dmrun_suppress_step_effects = dmrun_step_travel + stride < ICON_SIZE_ALL
	var/moved = dmrun_cross_cell(destination, crossing_dir, update_direction)
	var/completed_dir = dmrun_partial_step_dir && loc == get_step(origin, dmrun_partial_step_dir) ? dmrun_partial_step_dir : NONE
	if(loc == destination || completed_dir)
		dmrun_step_travel = min(ICON_SIZE_ALL, dmrun_step_travel + stride - (dmrun_suppress_step_effects ? 0 : ICON_SIZE_ALL))
	dmrun_suppress_step_effects = FALSE
	dmrun_step_destination = null
	dmrun_step_origin = null
	if(moved && loc == destination)
		if(update_direction)
			dmrun_face_step(direction)
		return direction
	if(completed_dir)
		return completed_dir
	// A blocked crossing must still allow the other axis of a diagonal to advance.
	if(loc == origin && !QDELETED(src) && ISDIAGONALDIR(direction) && !ISDIAGONALDIR(crossing_dir))
		if(EWCOMPONENT(crossing_dir))
			return dmrun_apply_cell_step(old_step_x, offset_y, update_direction)
		return dmrun_apply_cell_step(offset_x, old_step_y, update_direction)
	return NONE

/atom/movable/proc/dmrun_commit_cell_step(atom/newloc)
	var/turf/destination = dmrun_step_destination
	if(!destination)
		return
	if(destination == newloc)
		dmrun_step_destination = null
		dmrun_set_cell_step(src, dmrun_step_x, dmrun_step_y)
		return

	// The game's diagonal Move splits the crossing into cardinal moves.
	// Keep the first axis if the second cardinal move encounters an obstacle.
	var/turf/origin = dmrun_step_origin
	if(!isturf(newloc) || newloc.z != origin.z || destination.x == origin.x || destination.y == origin.y)
		return
	if(newloc.x == destination.x && newloc.y == origin.y)
		if(dmrun_set_cell_step(src, dmrun_step_x, dmrun_previous_step_y))
			dmrun_partial_step_dir = get_dir(origin, newloc)
	else if(newloc.x == origin.x && newloc.y == destination.y)
		if(dmrun_set_cell_step(src, dmrun_previous_step_x, dmrun_step_y))
			dmrun_partial_step_dir = get_dir(origin, newloc)
// Sealed occupants keep their original container and perspective. The eye
// observes the vehicle's authoritative step without moving occupant bodies.
/obj/vehicle/sealed/proc/dmrun_vehicle_stride(direction, delay)
	if(!direction || (direction & (UP|DOWN)) || trailer || delay < 2 * world.tick_lag || !dmrun_cell_movement_enabled() || !dmrun_can_pixel_move() || !has_gravity())
		return 0
	return clamp(ceil(ICON_SIZE_ALL * world.tick_lag / delay), ICON_SIZE_ALL / 4, ICON_SIZE_ALL / 2)

/obj/vehicle/sealed/mecha/phazon/dmrun_vehicle_stride(direction, delay)
	if(phasing)
		return 0
	return ..()

// Carry the unused fraction of a recent tick into the next drive attempt.
/obj/vehicle/sealed/proc/dmrun_continue_drive(delay, stride, previous_deadline)
	var/start = previous_deadline + world.tick_lag > world.time ? previous_deadline : world.time
	cooldown_vehicle_move = start + max(world.tick_lag, delay * stride / ICON_SIZE_ALL)

/obj/vehicle/sealed/proc/dmrun_clear_drive_offset()
	if(step_x || step_y)
		dmrun_set_cell_step(src, 0, 0)
#endif
