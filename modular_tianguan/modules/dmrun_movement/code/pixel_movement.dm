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

/atom/movable/check_pulling(only_pulling = FALSE, z_allowed = FALSE)
	if(dmrun_pixel_tether_handled)
		// Defer checking src's own pull until dmrun_step_direction finishes stepping the pulled
		// atom (prevents diagonal Move()'s second cardinal step from prematurely breaking pull).
		if(!only_pulling && pulledby && moving_diagonally != FIRST_DIAG_STEP)
			var/too_far = (z != pulledby.z) ? (!z_allowed || get_dist(src, pulledby) > 1) : (dmrun_cell_movement_enabled() ? (dmrun_pixel_dist(src, pulledby) > DMRUN_PULL_MAX_PX) : (get_dist(src, pulledby) > 1))
			if(too_far)
				pulledby.stop_pulling()
		return
	return ..()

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

/atom/movable/proc/dmrun_step_pull_pixels(atom/movable/puller, delta_x, delta_y, avoid_puller_turf)
	delta_x = clamp(delta_x, -ICON_SIZE_X, ICON_SIZE_X)
	delta_y = clamp(delta_y, -ICON_SIZE_Y, ICON_SIZE_Y)
	if(avoid_puller_turf && isturf(loc) && isturf(puller.loc) && loc != puller.loc)
		var/half_w = ICON_SIZE_X / 2
		var/half_h = ICON_SIZE_Y / 2
		var/cross_x = (step_x + delta_x >= half_w) ? 1 : (step_x + delta_x < -half_w ? -1 : 0)
		var/cross_y = (step_y + delta_y >= half_h) ? 1 : (step_y + delta_y < -half_h ? -1 : 0)
		if((cross_x || cross_y) && x + cross_x == puller.x && y + cross_y == puller.y)
			if(cross_x && !cross_y)
				delta_x = (cross_x > 0 ? (half_w - 1) : -half_w) - step_x
			else if(cross_y && !cross_x)
				delta_y = (cross_y > 0 ? (half_h - 1) : -half_h) - step_y
			else if(abs(delta_x) >= abs(delta_y))
				delta_y = (cross_y > 0 ? (half_h - 1) : -half_h) - step_y
			else
				delta_x = (cross_x > 0 ? (half_w - 1) : -half_w) - step_x
	if(!delta_x && !delta_y)
		return NONE
	return dmrun_step_pixels(delta_x, delta_y, FALSE)

/atom/movable/proc/dmrun_pull_slide_delta(atom/movable/puller, turf/origin, horizontal, rem_mag, rem_axis, cur_pos)
	var/my_coord = horizontal ? x : y
	var/origin_coord = horizontal ? origin.x : origin.y
	var/puller_coord = horizontal ? puller.x : puller.y
	var/tile_size = horizontal ? ICON_SIZE_X : ICON_SIZE_Y
	var/dir_sign = 0
	var/target_dist = 0
	if(origin != puller.loc && my_coord != origin_coord)
		dir_sign = origin_coord > my_coord ? 1 : -1
		target_dist = (rem_axis * dir_sign > 0) ? abs(rem_axis) : abs((origin_coord - 1) * tile_size - cur_pos)
		return clamp(dir_sign * min(rem_mag, max(1, target_dist)), -tile_size, tile_size)
	if(my_coord != puller_coord)
		dir_sign = puller_coord > my_coord ? 1 : -1
		return clamp(dir_sign * min(rem_mag, max(1, abs(rem_axis))), -tile_size, tile_size)
	if(rem_axis)
		dir_sign = rem_axis > 0 ? 1 : -1
		return clamp(dir_sign * min(rem_mag, abs(rem_axis)), -tile_size, tile_size)
	return 0

/atom/movable/proc/dmrun_step_direction(direction, stride, update_direction = TRUE)
	var/turf/origin = loc
	var/atom/movable/dragged = pulling
	var/tether_eligible = isturf(origin) && !moving_from_pull && dragged?.pulledby == src && !dragged.anchored && dragged.move_resist <= move_force && dragged.dmrun_can_pixel_move() && dragged.z == z && dmrun_in_pixel_reach(src, dragged, DMRUN_PULL_MAX_PX, src, dragged)
	var/delta_x = stride * (!!(direction & EAST) - !!(direction & WEST))
	var/delta_y = stride * (!!(direction & NORTH) - !!(direction & SOUTH))
	if(tether_eligible)
		dmrun_pixel_tether_handled = TRUE
	. = dmrun_step_pixels(delta_x, delta_y, update_direction)
	dmrun_pixel_tether_handled = FALSE
	if(!tether_eligible || QDELETED(src))
		return
	if(!. && loc == origin)
		if(pulling == dragged)
			check_pulling()
		return
	// If Move() crossed a tile while dmrun_pixel_tether_handled suppressed stock pulling,
	// fall back to stock grid pulling whenever pixel tether preconditions no longer hold
	// (e.g. z-level stairs, teleport/portal jump, or dragged becoming non-pixel-movable).
	var/can_pixel_tether = isturf(loc) && z == origin.z && get_dist(origin, loc) <= 1 && !QDELETED(dragged) && dragged.pulledby == src && pulling == dragged && isturf(dragged.loc) && dragged.z == z && dragged.dmrun_can_pixel_move()
	if(!can_pixel_tether)
		if(loc != origin && pulling && pulling == dragged && pulling != moving_from_pull)
			if(pulling.anchored)
				stop_pulling()
			else
				if(!pulling.pulling?.moving_from_pull)
					var/turf/target_turf = origin
					if(pulling.z != z)
						target_turf = get_step(pulling, get_dir(pulling, origin))
					var/pull_dir = get_dir(pulling, src)
					if(target_turf && (target_turf != origin || ISDIAGONALDIR(pull_dir) || get_dist(src, pulling) > 1))
						pulling.move_from_pull(src, target_turf, glide_size)
				if(pulledby)
					if(pulledby.currently_z_moving)
						check_pulling(z_allowed = TRUE)
				else
					check_pulling()
		else if(pulling)
			check_pulling()
		return
	var/puller_px = (x - 1) * ICON_SIZE_X + step_x
	var/puller_py = (y - 1) * ICON_SIZE_Y + step_y
	var/turf/drag_origin = dragged.loc
	var/drag_px = (dragged.x - 1) * ICON_SIZE_X + dragged.step_x
	var/drag_py = (dragged.y - 1) * ICON_SIZE_Y + dragged.step_y
	var/rx = puller_px - drag_px
	var/ry = puller_py - drag_py
	var/dist = sqrt(rx * rx + ry * ry)
	if(dist <= ICON_SIZE_ALL)
		if(loc != origin)
			check_pulling()
		return
	if(dist > ICON_SIZE_ALL * 2.5)
		// Gap far exceeded normal pixel tether range; let grid pull handle it.
		if(!dragged.pulling?.moving_from_pull)
			dragged.move_from_pull(src, origin, glide_size)
		if(!QDELETED(src))
			check_pulling()
		return
	// Target position maintains a smooth 1-tile (32px) pixel-space tether along the pull vector.
	var/target_x = puller_px - rx * (ICON_SIZE_ALL / dist)
	var/target_y = puller_py - ry * (ICON_SIZE_ALL / dist)
	var/step_dx = clamp(round(target_x - drag_px, 1), -ICON_SIZE_X, ICON_SIZE_X)
	var/step_dy = clamp(round(target_y - drag_py, 1), -ICON_SIZE_Y, ICON_SIZE_Y)
	var/want_mag = clamp(max(max(abs(step_dx), abs(step_dy)), round(dist - ICON_SIZE_ALL, 1)), 0, ICON_SIZE_ALL)
	var/avoid_puller_turf = density && dragged.density
	if(step_dx || step_dy)
		dragged.moving_from_pull = src
		dragged.set_glide_size(glide_size)
		dragged.dmrun_step_pull_pixels(src, step_dx, step_dy, avoid_puller_turf)
		// Measure actual pixel progress instead of trusting the truthy return value, which can
		// still report movement when one axis is clamped by a corner wall or dense puller.
		if(!QDELETED(src) && !QDELETED(dragged) && isturf(loc) && isturf(dragged.loc) && dragged.z == z && dragged.pulledby == src && pulling == dragged && dragged.dmrun_can_pixel_move())
			puller_px = (x - 1) * ICON_SIZE_X + step_x
			puller_py = (y - 1) * ICON_SIZE_Y + step_y
			var/cur_px = (dragged.x - 1) * ICON_SIZE_X + dragged.step_x
			var/cur_py = (dragged.y - 1) * ICON_SIZE_Y + dragged.step_y
			var/actual_dx = cur_px - drag_px
			var/actual_dy = cur_py - drag_py
			var/blocked_x = step_dx && abs(actual_dx) < abs(step_dx)
			var/blocked_y = step_dy && abs(actual_dy) < abs(step_dy)
			var/rem_mag = want_mag - max(abs(actual_dx), abs(actual_dy))
			if((blocked_x || blocked_y) && rem_mag > 0)
				var/rem_rx = puller_px - cur_px
				var/rem_ry = puller_py - cur_py
				if(blocked_y && !blocked_x)
					var/slide_dx = dragged.dmrun_pull_slide_delta(src, origin, TRUE, rem_mag, rem_rx, cur_px)
					if(slide_dx)
						dragged.dmrun_step_pull_pixels(src, slide_dx, 0, avoid_puller_turf)
				else if(blocked_x && !blocked_y)
					var/slide_dy = dragged.dmrun_pull_slide_delta(src, origin, FALSE, rem_mag, rem_ry, cur_py)
					if(slide_dy)
						dragged.dmrun_step_pull_pixels(src, 0, slide_dy, avoid_puller_turf)
				else
					var/prefer_x = (origin != loc && (dragged.x != origin.x) != (dragged.y != origin.y)) ? (dragged.x != origin.x) : (abs(rem_rx) >= abs(rem_ry))
					if(prefer_x)
						var/slide_dx = dragged.dmrun_pull_slide_delta(src, origin, TRUE, rem_mag, rem_rx, cur_px)
						if(slide_dx)
							dragged.dmrun_step_pull_pixels(src, slide_dx, 0, avoid_puller_turf)
						if(!QDELETED(src) && !QDELETED(dragged) && isturf(dragged.loc) && dragged.z == z && dragged.pulledby == src && pulling == dragged && dragged.dmrun_can_pixel_move())
							var/after_px = (dragged.x - 1) * ICON_SIZE_X + dragged.step_x
							var/after_py = (dragged.y - 1) * ICON_SIZE_Y + dragged.step_y
							if(after_px == cur_px && after_py == cur_py)
								var/slide_dy = dragged.dmrun_pull_slide_delta(src, origin, FALSE, rem_mag, rem_ry, cur_py)
								if(slide_dy)
									dragged.dmrun_step_pull_pixels(src, 0, slide_dy, avoid_puller_turf)
					else
						var/slide_dy = dragged.dmrun_pull_slide_delta(src, origin, FALSE, rem_mag, rem_ry, cur_py)
						if(slide_dy)
							dragged.dmrun_step_pull_pixels(src, 0, slide_dy, avoid_puller_turf)
						if(!QDELETED(src) && !QDELETED(dragged) && isturf(dragged.loc) && dragged.z == z && dragged.pulledby == src && pulling == dragged && dragged.dmrun_can_pixel_move())
							var/after_px = (dragged.x - 1) * ICON_SIZE_X + dragged.step_x
							var/after_py = (dragged.y - 1) * ICON_SIZE_Y + dragged.step_y
							if(after_px == cur_px && after_py == cur_py)
								var/slide_dx = dragged.dmrun_pull_slide_delta(src, origin, TRUE, rem_mag, rem_rx, cur_px)
								if(slide_dx)
									dragged.dmrun_step_pull_pixels(src, slide_dx, 0, avoid_puller_turf)
			// If sliding around a corner moved dragged onto a new turf, smoothly spend the remaining
			// travel along the newly opened axis before falling back to tile movement.
			if(!QDELETED(src) && !QDELETED(dragged) && isturf(loc) && isturf(dragged.loc) && dragged.loc != drag_origin && dragged.z == z && dragged.pulledby == src && pulling == dragged && dragged.dmrun_can_pixel_move())
				puller_px = (x - 1) * ICON_SIZE_X + step_x
				puller_py = (y - 1) * ICON_SIZE_Y + step_y
				cur_px = (dragged.x - 1) * ICON_SIZE_X + dragged.step_x
				cur_py = (dragged.y - 1) * ICON_SIZE_Y + dragged.step_y
				var/fin_rx = puller_px - cur_px
				var/fin_ry = puller_py - cur_py
				var/fin_dist = sqrt(fin_rx * fin_rx + fin_ry * fin_ry)
				if(fin_dist > ICON_SIZE_ALL)
					var/fin_dx = clamp(round(puller_px - fin_rx * (ICON_SIZE_ALL / fin_dist) - cur_px, 1), -ICON_SIZE_X, ICON_SIZE_X)
					var/fin_dy = clamp(round(puller_py - fin_ry * (ICON_SIZE_ALL / fin_dist) - cur_py, 1), -ICON_SIZE_Y, ICON_SIZE_Y)
					if(get_dist(src, dragged) <= 1)
						var/left_mag = want_mag - max(abs(cur_px - drag_px), abs(cur_py - drag_py))
						if(left_mag > 0)
							fin_dx = clamp(fin_dx, -left_mag, left_mag)
							fin_dy = clamp(fin_dy, -left_mag, left_mag)
						else
							fin_dx = 0
							fin_dy = 0
					if(fin_dx || fin_dy)
						dragged.dmrun_step_pull_pixels(src, fin_dx, fin_dy, avoid_puller_turf)
		if(!QDELETED(dragged))
			dragged.moving_from_pull = null
	// Breadcrumb safety net: if pixel steps left dragged stretched past melee/pull reach (e.g. tight
	// corner or obstacle edge), step dragged toward the vacated breadcrumb turf before check_pulling().
	if(!QDELETED(src) && !QDELETED(dragged) && isturf(loc) && isturf(dragged.loc) && dragged.z == z && dragged.pulledby == src && pulling == dragged && !dragged.anchored && dragged.move_resist <= move_force && !dragged.pulling?.moving_from_pull)
		var/drag_tile_dist = get_dist(src, dragged)
		var/drag_px_dist = dmrun_pixel_dist(src, dragged)
		if(drag_px_dist > DMRUN_PULL_MAX_PX || drag_tile_dist > 2 || (drag_tile_dist > 1 && drag_px_dist > DMRUN_MELEE_REACH_PX))
			var/turf/fallback_turf
			if(origin != loc && dragged.loc != origin && get_dist(src, origin) <= 1)
				fallback_turf = origin
			else
				var/turf/toward_turf = get_step(dragged, get_dir(dragged, src))
				if(toward_turf && toward_turf != dragged.loc && !(avoid_puller_turf && toward_turf == loc))
					fallback_turf = toward_turf
			if(fallback_turf)
				if(get_dist(dragged, fallback_turf) > 1)
					fallback_turf = get_step(dragged, get_dir(dragged, fallback_turf))
				if(fallback_turf && fallback_turf != dragged.loc && !(avoid_puller_turf && fallback_turf == loc))
					dragged.move_from_pull(src, fallback_turf, glide_size)
	if(!QDELETED(src))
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
