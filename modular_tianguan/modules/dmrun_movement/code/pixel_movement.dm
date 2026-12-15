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
	/// Present only during the synchronous Enter probe.
	var/tmp/atom/movable/dmrun_edge_blocker
	/// Slow strides may take several inputs to reach an occupied cell.
	var/tmp/datum/dmrun_edge_approach/dmrun_approach_x
	var/tmp/datum/dmrun_edge_approach/dmrun_approach_y
	/// Distance traveled since the last tile-equivalent step effects.
	var/tmp/dmrun_step_travel = ICON_SIZE_ALL
	var/tmp/dmrun_suppress_step_effects = FALSE
	/// Fractional pixel accumulator (Bresenham) for constant-tick step cadence.
	var/tmp/dmrun_pixel_accum = 0
	var/tmp/dmrun_pixel_accum_time = 0
	var/tmp/dmrun_pixel_tether_handled = FALSE

/// Movement budget at an occupied edge. Keep no strong reference to the blocker.
/datum/dmrun_edge_approach
	var/turf/origin
	var/target_ref
	var/direction
	var/at_offset
	var/credit
	var/last_attempt

/datum/dmrun_edge_approach/proc/continues(turf/current, input, offset)
	return origin == current && direction == input && at_offset == offset && world.time <= last_attempt + 2 * world.tick_lag

/atom/movable/set_anchored(anchorvalue)
	. = ..()
	if(anchored && (step_x || step_y))
		dmrun_set_cell_step(src, 0, 0)

/mob/living/set_buckled(atom/movable/new_buckled)
	. = ..()
	if(istype(buckled, /obj/vehicle/ridden))
		dmrun_set_cell_step(src, buckled.step_x, buckled.step_y)
	else if(step_x || step_y)
		dmrun_set_cell_step(src, 0, 0)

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

/// The riding component copies its offset to the buckled rider. A refused
/// drive attempt must leave both poses intact. Unbuckling clears this offset.
/atom/movable/proc/dmrun_has_riding_step()
	return FALSE

/mob/dmrun_has_riding_step()
	var/obj/vehicle/ridden/ride = buckled
	return istype(ride) && isturf(loc) && loc == ride.loc && (src in ride.buckled_mobs) && step_x == ride.step_x && step_y == ride.step_y

/atom/movable/proc/dmrun_face_step(direction)
	var/facing = direction
	if(facing & EAST)
		facing = EAST
	else if(facing & WEST)
		facing = WEST
	if(set_dir_on_move && dir != facing && !face_mouse)
		setDir(facing)

/mob/dead/observer/dmrun_face_step(direction)
	var/facing = direction
	if(facing & EAST)
		facing = EAST
	else if(facing & WEST)
		facing = WEST
	if(updatedir && dir != facing)
		setDir(facing)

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
	if(!neighbor || !origin.Exit(src, direction) || loc != origin)
		return FALSE
	dmrun_edge_blocker = null
	var/can_enter = neighbor.Enter(src, origin, TRUE)
	var/atom/movable/blocker = dmrun_edge_blocker
	dmrun_edge_blocker = null
	if(loc != origin)
		return FALSE
	return can_enter ? TRUE : blocker

/// The visible footprint stops at the quarter-tile edge on dense contact.
/// Slower actors may need several inputs before their center would cross.
/// Only the same blocker, direction and consecutive attempts earn that travel.
/atom/movable/proc/dmrun_contact_offset(turf/origin, direction, axis_direction, old_offset, offset, half)
	var/edge = half / 2
	var/positive = axis_direction == EAST || axis_direction == NORTH
	var/boundary = positive ? edge : -edge
	var/horizontal = axis_direction == EAST || axis_direction == WEST
	var/datum/dmrun_edge_approach/previous = horizontal ? dmrun_approach_x : dmrun_approach_y
	if(horizontal)
		dmrun_approach_x = null
	else
		dmrun_approach_y = null
	var/contact = dmrun_step_edge_clear(origin, axis_direction)
	if(contact == TRUE)
		return offset
	var/limited = positive ? max(old_offset, boundary) : min(old_offset, boundary)
	if(!ismovable(contact))
		return limited
	var/delta = offset - old_offset
	// When a single regular step from the edge can cross, the next normal
	// Move already handles the contact, without keeping any extra state.
	if(positive ? limited + delta >= half : limited + delta < -half)
		return limited
	var/target_ref = REF(contact)
	if(previous?.target_ref == target_ref && previous.continues(origin, direction, old_offset))
		offset += previous.credit
	if(positive ? offset >= half : offset < -half)
		return positive ? min(offset, max(half, old_offset + delta)) : max(offset, min(-half - 1, old_offset + delta))
	var/datum/dmrun_edge_approach/pending = previous ? previous : new
	pending.origin = origin
	pending.target_ref = target_ref
	pending.direction = direction
	pending.at_offset = limited
	pending.credit = offset - limited
	pending.last_attempt = world.time
	if(horizontal)
		dmrun_approach_x = pending
	else
		dmrun_approach_y = pending
	return limited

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
	var/atom/movable/dragged = pulling
	var/tether_eligible = !moving_from_pull && dragged?.pulledby == src && !dragged.anchored && dragged.move_resist <= move_force && dragged.dmrun_can_pixel_move() && dragged.z == z && dragged.Adjacent(src, src, dragged)
	var/delta_x = stride * (!!(direction & EAST) - !!(direction & WEST))
	var/delta_y = stride * (!!(direction & NORTH) - !!(direction & SOUTH))
	if(tether_eligible)
		dmrun_pixel_tether_handled = TRUE
	. = dmrun_step_pixels(delta_x, delta_y, update_direction)
	dmrun_pixel_tether_handled = FALSE
	if(!. || !tether_eligible || !isturf(loc) || z != origin.z || dragged?.pulledby != src || pulling != dragged || !dragged.dmrun_can_pixel_move())
		return
	var/puller_px = (x - 1) * ICON_SIZE_X + step_x
	var/puller_py = (y - 1) * ICON_SIZE_Y + step_y
	var/drag_px = (dragged.x - 1) * ICON_SIZE_X + dragged.step_x
	var/drag_py = (dragged.y - 1) * ICON_SIZE_Y + dragged.step_y
	var/rx = puller_px - drag_px
	var/ry = puller_py - drag_py
	var/dist = sqrt(rx * rx + ry * ry)
	if(dist <= ICON_SIZE_ALL)
		return
	if(dist > ICON_SIZE_ALL * 1.75)
		// Gap exceeded normal pixel tether range (teleport/portal/edge jump); let grid pull handle it.
		dragged.move_from_pull(src, origin, glide_size)
		return
	// Target position maintains a smooth 1-tile (32px) pixel-space tether along the pull vector.
	var/target_x = puller_px - rx * (ICON_SIZE_ALL / dist)
	var/target_y = puller_py - ry * (ICON_SIZE_ALL / dist)
	var/step_dx = round(target_x - drag_px)
	var/step_dy = round(target_y - drag_py)
	if(!step_dx && !step_dy)
		return
	dragged.moving_from_pull = src
	dragged.set_glide_size(glide_size)
	if(!dragged.dmrun_step_pixels(step_dx, step_dy, FALSE) && step_dx && step_dy)
		// Around 90-degree corners one axis may brush a doorframe; slide along the unobstructed axis.
		if(abs(step_dy) >= abs(step_dx))
			if(!dragged.dmrun_step_pixels(0, step_dy, FALSE))
				dragged.dmrun_step_pixels(step_dx, 0, FALSE)
		else
			if(!dragged.dmrun_step_pixels(step_dx, 0, FALSE))
				dragged.dmrun_step_pixels(0, step_dy, FALSE)
	dragged.moving_from_pull = null
	check_pulling()

/atom/movable/proc/dmrun_step_pixels(delta_x, delta_y, update_direction = TRUE)
	if(!dmrun_can_pixel_move() || (!delta_x && !delta_y))
		return NONE
	var/turf/origin = loc
	var/old_step_x = step_x
	var/old_step_y = step_y
	var/stride = max(abs(delta_x), abs(delta_y))
	var/direction = (delta_x > 0 ? EAST : delta_x < 0 ? WEST : NONE) | (delta_y > 0 ? NORTH : delta_y < 0 ? SOUTH : NONE)
	if(dmrun_approach_x && !dmrun_approach_x.continues(origin, direction, old_step_x))
		dmrun_approach_x = null
	if(dmrun_approach_y && !dmrun_approach_y.continues(origin, direction, old_step_y))
		dmrun_approach_y = null
	var/offset_x = old_step_x + delta_x
	var/offset_y = old_step_y + delta_y
	var/half_width = ICON_SIZE_X / 2
	var/half_height = ICON_SIZE_Y / 2
	var/edge_x = ICON_SIZE_X / 4
	var/edge_y = ICON_SIZE_Y / 4

	// A center-cell step keeps the original Move checks for the actual crossing.
	// Check a leading edge separately when it reaches a neighboring turf first.
	if((offset_x > edge_x && offset_x < half_width && offset_x > step_x) || (offset_x < -edge_x && offset_x >= -half_width && offset_x < step_x))
		offset_x = dmrun_contact_offset(origin, direction, offset_x > 0 ? EAST : WEST, old_step_x, offset_x, half_width)
	if(loc != origin || QDELETED(src))
		return FALSE
	if((offset_y > edge_y && offset_y < half_height && offset_y > step_y) || (offset_y < -edge_y && offset_y >= -half_height && offset_y < step_y))
		offset_y = dmrun_contact_offset(origin, direction, offset_y > 0 ? NORTH : SOUTH, old_step_y, offset_y, half_height)
	if(loc != origin || QDELETED(src))
		return FALSE

	var/crossing_dir = (offset_x >= half_width ? EAST : offset_x < -half_width ? WEST : NONE) | (offset_y >= half_height ? NORTH : offset_y < -half_height ? SOUTH : NONE)
	if(!crossing_dir)
		var/moved_axis = dmrun_apply_cell_step(offset_x, offset_y, update_direction)
		if(moved_axis)
			return moved_axis
		// Spending a slow stride against a movable contact uses the same
		// input cooldown. It emits no tile step, drag or movement signal.
		if((dmrun_approach_x && dmrun_approach_x.last_attempt == world.time) || (dmrun_approach_y && dmrun_approach_y.last_attempt == world.time))
			return direction
		return NONE

	dmrun_approach_x = null
	dmrun_approach_y = null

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
	// A friendly bump can finish our requested crossing with a nested Move,
	// even when turf/Enter refuses the outer Move after handling the bump.
	var/committed = !dmrun_step_destination && loc == destination && step_x == dmrun_step_x && step_y == dmrun_step_y
	var/completed_dir = dmrun_partial_step_dir && loc == get_step(origin, dmrun_partial_step_dir) ? dmrun_partial_step_dir : NONE
	if(loc == destination || completed_dir)
		dmrun_step_travel = min(ICON_SIZE_ALL, dmrun_step_travel + stride - (dmrun_suppress_step_effects ? 0 : ICON_SIZE_ALL))
	dmrun_suppress_step_effects = FALSE
	dmrun_step_destination = null
	dmrun_step_origin = null
	if((moved || committed) && loc == destination)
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
		// Keep buckled riders synchronized with their ridden vehicle across tile crossings.
		if(ismob(src))
			var/mob/mover = src
			var/obj/vehicle/ridden/ride = mover.buckled
			if(istype(ride) && isturf(newloc) && newloc == ride.loc)
				dmrun_set_cell_step(src, ride.step_x, ride.step_y)
				return
		// Non-pixel native movement (forceMove, conveyors, lockers, throwing, etc.)
		// clears leftover sub-tile offsets so tile logic and visuals stay aligned.
		if((step_x || step_y) && !dmrun_has_riding_step())
			dmrun_set_cell_step(src, 0, 0)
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
