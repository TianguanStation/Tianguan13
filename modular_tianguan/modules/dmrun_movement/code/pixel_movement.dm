#ifdef DMRUN
/datum/config_entry/flag/dmrun_pixel_movement
	default = TRUE

/mob/living/carbon/human
	/// A player step crossing into this turf. Only the regular Move commit may consume it.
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
		dmrun_set_player_step(src, 0, 0)
	return ..()

/mob/living/carbon/human/set_stat(new_stat)
	. = ..()
	if(stat == DEAD && (step_x || step_y))
		dmrun_set_player_step(src, 0, 0)

/mob/living/carbon/human/proc/dmrun_can_pixel_move()
	return isturf(loc) && body_position == STANDING_UP && (movement_type & GROUND) && gravity_state > 0 && !remote_control && !incorporeal_move && !buckled && !throwing

/// Check the neighboring turf when the leading edge of the player's footprint reaches it.
/mob/living/carbon/human/proc/dmrun_step_edge_clear(turf/origin, direction)
	var/turf/neighbor = get_step(origin, direction)
	return neighbor && origin.Exit(src, direction) && loc == origin && neighbor.Enter(src) && loc == origin

/mob/living/carbon/human/proc/dmrun_apply_cell_step(offset_x, offset_y)
	var/delta_x = offset_x - step_x
	var/delta_y = offset_y - step_y
	var/direction = (delta_x > 0 ? EAST : delta_x < 0 ? WEST : NONE) | (delta_y > 0 ? NORTH : delta_y < 0 ? SOUTH : NONE)
	if(!direction || !dmrun_set_player_step(src, offset_x, offset_y))
		return NONE
	dmrun_step_travel = min(ICON_SIZE_ALL, dmrun_step_travel + max(abs(delta_x), abs(delta_y)))
	if(set_dir_on_move && dir != direction && !face_mouse)
		setDir(direction)
	return direction

/mob/living/carbon/human/proc/dmrun_player_step(direction, stride)
	var/turf/origin = loc
	var/old_step_x = step_x
	var/old_step_y = step_y
	var/offset_x = old_step_x + stride * (!!(direction & EAST) - !!(direction & WEST))
	var/offset_y = old_step_y + stride * (!!(direction & NORTH) - !!(direction & SOUTH))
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
		return dmrun_apply_cell_step(offset_x, offset_y)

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
	var/moved = Move(destination, crossing_dir)
	var/completed_dir = dmrun_partial_step_dir && loc == get_step(origin, dmrun_partial_step_dir) ? dmrun_partial_step_dir : NONE
	if(loc == destination || completed_dir)
		dmrun_step_travel = min(ICON_SIZE_ALL, dmrun_step_travel + stride - (dmrun_suppress_step_effects ? 0 : ICON_SIZE_ALL))
	dmrun_suppress_step_effects = FALSE
	dmrun_step_destination = null
	dmrun_step_origin = null
	if(moved && loc == destination)
		if(set_dir_on_move && dir != direction && !face_mouse)
			setDir(direction)
		return direction
	if(completed_dir)
		return completed_dir
	// A blocked crossing must still allow the other axis of a diagonal to advance.
	if(loc == origin && !QDELETED(src) && ISDIAGONALDIR(direction) && !ISDIAGONALDIR(crossing_dir))
		if(EWCOMPONENT(crossing_dir))
			return dmrun_apply_cell_step(old_step_x, offset_y)
		return dmrun_apply_cell_step(offset_x, old_step_y)
	return NONE

/mob/living/carbon/human/proc/dmrun_commit_player_step(atom/newloc)
	var/turf/destination = dmrun_step_destination
	if(!destination)
		return
	if(destination == newloc)
		dmrun_step_destination = null
		dmrun_set_player_step(src, dmrun_step_x, dmrun_step_y)
		return

	// The game's diagonal Move splits the crossing into cardinal moves.
	// Keep the first axis if the second cardinal move encounters an obstacle.
	var/turf/origin = dmrun_step_origin
	if(!isturf(newloc) || newloc.z != origin.z || destination.x == origin.x || destination.y == origin.y)
		return
	if(newloc.x == destination.x && newloc.y == origin.y)
		if(dmrun_set_player_step(src, dmrun_step_x, dmrun_previous_step_y))
			dmrun_partial_step_dir = get_dir(origin, newloc)
	else if(newloc.x == origin.x && newloc.y == destination.y)
		if(dmrun_set_player_step(src, dmrun_previous_step_x, dmrun_step_y))
			dmrun_partial_step_dir = get_dir(origin, newloc)
#endif
