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
	/// True while a Move() tile crossing was already verified by 3x3 AABB sweep.
	var/tmp/dmrun_pixel_step_verified = FALSE
	/// Last physical obstacle hit during a pixel sweep (turf or movable).
	var/tmp/atom/dmrun_last_pixel_blocker
	/// Rate-limit timestamp for repeated Bump() / mob bump signal emissions.
	var/tmp/dmrun_last_bump_time = 0
	/// Active pixel step displacement (consumed by PushAM for continuous pixel pushing).
	var/tmp/dmrun_active_step_dx = 0
	var/tmp/dmrun_active_step_dy = 0
	/// Recursion guard while PushAM advances the pusher behind a pushed movable.
	var/tmp/dmrun_pixel_push_guard = FALSE
	/// Next world.time when this client mob may scan nearby viewport turfs for oversized scaled hazards.
	var/tmp/dmrun_scaled_scan_cd = 0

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
			var/pull_max_px = isliving(pulledby) ? max(DMRUN_PULL_MAX_PX, dmrun_reach_px(pulledby)) : DMRUN_PULL_MAX_PX
			var/too_far = (z != pulledby.z) ? (!z_allowed || get_dist(src, pulledby) > 1) : (dmrun_cell_movement_enabled() ? (dmrun_pixel_dist(src, pulledby) > pull_max_px) : (get_dist(src, pulledby) > 1))
			if(too_far)
				pulledby.stop_pulling()
		return
	return ..()

/mob/living/set_buckled(atom/movable/new_buckled)
	. = ..()
	if(ismovable(buckled))
		dmrun_set_cell_step(src, buckled.step_x, buckled.step_y)
	else if(step_x || step_y)
		dmrun_set_cell_step(src, 0, 0)

/mob/living/carbon/human/on_lying_down(new_lying_angle)
	return ..()

/mob/living/carbon/human/set_stat(new_stat)
	return ..()

/proc/dmrun_cell_movement_enabled()
	return CONFIG_GET(flag/dmrun_pixel_movement) && dmrun_pixel_movement_enabled()

/atom/movable/proc/dmrun_can_pixel_move()
	return isturf(loc) && !anchored && !throwing && !currently_z_moving && bound_x >= 0 && bound_y >= 0 && bound_x + bound_width <= ICON_SIZE_X && bound_y + bound_height <= ICON_SIZE_Y

/mob/living/dmrun_can_pixel_move()
	return ..() && stat != DEAD && !remote_control && !incorporeal_move && !buckled

/// Synchronizes pixel offsets of attached movables (buckled riders, trailers, etc.) sharing this atom's turf.
/atom/movable/proc/dmrun_sync_attachments()
	if(length(buckled_mobs))
		for(var/mob/rider as anything in buckled_mobs)
			if(rider.loc == loc)
				dmrun_set_cell_step(rider, step_x, step_y)

/// The riding component copies its offset to the buckled rider. A refused
/// drive attempt must leave both poses intact. Unbuckling clears this offset.
/atom/movable/proc/dmrun_has_riding_step()
	return FALSE

/mob/dmrun_has_riding_step()
	var/atom/movable/ride = buckled
	return ismovable(ride) && isturf(loc) && loc == ride.loc && (src in ride.buckled_mobs) && step_x == ride.step_x && step_y == ride.step_y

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
	var/old_step_x = step_x
	var/old_step_y = step_y
	var/turf/T = loc
	var/delta_x = offset_x - old_step_x
	var/delta_y = offset_y - old_step_y
	var/direction = (delta_x > 0 ? EAST : delta_x < 0 ? WEST : NONE) | (delta_y > 0 ? NORTH : delta_y < 0 ? SOUTH : NONE)
	if(!direction || !dmrun_set_cell_step(src, offset_x, offset_y))
		return NONE
	dmrun_step_travel = min(ICON_SIZE_ALL, dmrun_step_travel + max(abs(delta_x), abs(delta_y)))
	dmrun_sync_attachments()
	if(LAZYACCESS(_listen_lookup, COMSIG_DMRUN_PIXEL_STEP))
		SEND_SIGNAL(src, COMSIG_DMRUN_PIXEL_STEP, old_step_x, old_step_y, step_x, step_y)
		if(QDELETED(src))
			return NONE
	if(update_direction)
		dmrun_face_step(direction)
	// Intra-tile storage reachability check (close storage UI if stepped past reach).
	if(ismob(src))
		var/mob/M = src
		if(M.active_storage && !M.active_storage.can_be_reached_by(M))
			M.active_storage.hide_contents(M)
	if(length(atom_storage?.is_using))
		atom_storage.close_distance()
	// Localized & cross-turf scaled floor hazard probe (exact transformed sprite pixels).
	if(!isobserver(src) && isturf(T) && loc == T)
		var/old_cx = (T.x - 1) * ICON_SIZE_X + old_step_x
		var/old_cy = (T.y - 1) * ICON_SIZE_Y + old_step_y
		dmrun_probe_hazards(old_cx, old_cy, T)
		if(QDELETED(src))
			return NONE
	return direction

/// Directly invokes a cross-turf floor hazard's entry handler without firing unrelated COMSIG_ATOM_ENTERED listeners on hazard.loc.
/atom/movable/proc/dmrun_trigger_cross_turf_hazard(atom/movable/hazard, turf/old_turf)
	if(QDELETED(src) || QDELETED(hazard) || !isturf(hazard.loc))
		return
	var/turf/hazard_turf = hazard.loc
	var/datum/component/slippery/slip_comp = hazard.GetComponent(/datum/component/slippery)
	if(slip_comp)
		slip_comp.Slip(hazard_turf, src, old_turf, null)
		if(QDELETED(src) || QDELETED(hazard))
			return
	var/datum/component/caltrop/caltrop_comp = hazard.GetComponent(/datum/component/caltrop)
	if(caltrop_comp)
		caltrop_comp.on_entered(hazard_turf, src, old_turf, null)
		if(QDELETED(src) || QDELETED(hazard))
			return
	if(istype(hazard, /obj/item/restraints/legcuffs/beartrap))
		var/obj/item/restraints/legcuffs/beartrap/bt = hazard
		bt.trap_stepped_on(hazard_turf, src)
	else if(istype(hazard, /obj/effect/mine))
		var/obj/effect/mine/mine_obj = hazard
		mine_obj.on_entered(hazard_turf, src, old_turf)
	else if(istype(hazard, /obj/structure/trap))
		var/obj/structure/trap/trap_obj = hazard
		trap_obj.on_entered(hazard_turf, src)
	else if(istype(hazard, /obj/structure/tripwire))
		var/obj/structure/tripwire/wire_obj = hazard
		wire_obj.on_entered(hazard_turf, src)
	else if(istype(hazard, /obj/item/assembly/mousetrap))
		var/obj/item/assembly/mousetrap/mt_obj = hazard
		mt_obj.on_entered(hazard_turf, src)
	else if(istype(hazard, /obj/item/assembly_holder))
		var/obj/item/assembly_holder/ah_obj = hazard
		for(var/obj/item/assembly/mousetrap/mt_in in ah_obj.assemblies)
			if(mt_in.armed)
				mt_in.on_entered(hazard_turf, src)
				if(QDELETED(src) || QDELETED(hazard))
					return
	else if(istype(hazard, /obj/item/pressure_plate))
		var/obj/item/pressure_plate/pp_obj = hazard
		pp_obj.on_entered(hazard_turf, src)
	else if(istype(hazard, /obj/machinery/power/supermatter_crystal))
		hazard.Bumped(src)
	else if(istype(hazard, /obj/effect/anomaly/flux))
		var/obj/effect/anomaly/flux/flux_obj = hazard
		flux_obj.on_entered(hazard_turf, src)
	else if(istype(hazard, /obj/effect/anomaly/grav))
		var/obj/effect/anomaly/grav/grav_obj = hazard
		grav_obj.on_entered(hazard_turf, src)
	else if(istype(hazard, /obj/effect/portal))
		hazard.Bumped(src)
	else if(istype(hazard, /obj/effect/decal/cleanable/fuel_pool))
		var/obj/effect/decal/cleanable/fuel_pool/fuel_obj = hazard
		fuel_obj.on_entered(hazard_turf, src)

/// Probes same-turf intra-tile hazards, adjacent 3x3 seam-crossing hazards, and globally tracked oversized scaled hazards.
/atom/movable/proc/dmrun_probe_hazards(old_cx, old_cy, turf/old_turf)
	if(isobserver(src) || QDELETED(src) || !isturf(loc))
		return
	var/turf/T = loc
	var/crossed_turf = (old_turf != T)
	var/cur_cx = dmrun_pixel_x(src)
	var/cur_cy = dmrun_pixel_y(src)
	if(isnull(cur_cx) || isnull(cur_cy))
		return
	var/list/prev_hbox = dmrun_mover_hazard_box(src, old_cx, old_cy)
	var/list/cur_hbox = dmrun_mover_hazard_box(src, cur_cx, cur_cy)
	if(!prev_hbox || !cur_hbox)
		return

	// Pure-DM fallback viewport discovery for client mobs: skipped entirely when v2 native engine tracks oversized atoms in O(1).
	if(!dmrun_has_native_pixel_ops() && ismob(src))
		var/mob/M_self = src
		if(M_self.client && world.time >= dmrun_scaled_scan_cd)
			dmrun_scaled_scan_cd = world.time + 2 SECONDS
			var/list/scan_turfs = block(
				max(1, T.x - 7), max(1, T.y - 7), T.z,
				min(world.maxx, T.x + 7), min(world.maxy, T.y + 7), T.z,
			)
			for(var/turf/ST as anything in scan_turfs)
				for(var/atom/movable/cand as anything in ST.contents)
					if(cand.density || isliving(cand) || dmrun_hazard_radius(cand))
						if(dmrun_is_oversized_transform(cand))
							dmrun_register_scaled_atom(cand)

	// 1. Same-turf intra-tile probe (skip on turf crossing since Move() already fired COMSIG_ATOM_ENTERED on T).
	// Localized hazards invoke their own handler directly to avoid broadcasting COMSIG_ATOM_ENTERED onto unrelated listeners on T.
	if(!crossed_turf)
		var/list/prev_box = dmrun_nav_box(src, old_cx, old_cy)
		var/list/cur_box = dmrun_nav_box(src, cur_cx, cur_cy)
		var/newly_touched_mob = FALSE
		var/list/same_contents = T.contents.Copy()
		for(var/atom/movable/hazard as anything in same_contents)
			if(hazard == src || QDELETED(hazard) || hazard.loc != T)
				continue
			if(ishuman(hazard) || isliving(hazard))
				if(prev_box && cur_box)
					var/list/hbox = dmrun_nav_box(hazard)
					if(hbox && dmrun_boxes_overlap(cur_box, hbox) && !dmrun_boxes_overlap(prev_box, hbox))
						newly_touched_mob = TRUE
			else if(istype(hazard, /obj/effect/portal))
				if(dmrun_box_hits_hazard(cur_hbox, hazard, 10) && !dmrun_box_hits_hazard(prev_hbox, hazard, 10))
					dmrun_trigger_cross_turf_hazard(hazard, T)
					if(QDELETED(src) || loc != T)
						return
					newly_touched_mob = TRUE
			else
				var/hazard_radius = dmrun_hazard_radius(hazard)
				if(hazard_radius > 0 && dmrun_box_hits_hazard(cur_hbox, hazard, hazard_radius) && !dmrun_box_hits_hazard(prev_hbox, hazard, hazard_radius))
					dmrun_trigger_cross_turf_hazard(hazard, T)
					if(QDELETED(src) || loc != T)
						return
		if(newly_touched_mob)
			SEND_SIGNAL(T, COMSIG_ATOM_ENTERED, src, T, null)
			if(QDELETED(src) || loc != T)
				return

	// 2. Adjacent cross-turf hazards (covers tile-seam pixel offsets, <=3x scaled hazards, and oversized movers).
	var/list/checked_refs
	var/adj_rad = 1
	var/mover_span = max(cur_hbox[3] - cur_hbox[1], cur_hbox[4] - cur_hbox[2]) * 0.5
	if(mover_span > 16 || dmrun_is_oversized_transform(src))
		adj_rad = clamp(ceil(mover_span / ICON_SIZE_ALL), 1, 6)
	var/list/adj_turfs = block(
		max(1, T.x - adj_rad), max(1, T.y - adj_rad), T.z,
		min(world.maxx, T.x + adj_rad), min(world.maxy, T.y + adj_rad), T.z,
	)
	for(var/turf/AT as anything in adj_turfs)
		if(AT == T)
			continue
		for(var/atom/movable/hazard as anything in AT.contents)
			if(hazard == src)
				continue
			var/hazard_radius = dmrun_hazard_radius(hazard)
			if(hazard_radius <= 0)
				continue
			var/oversized = dmrun_is_oversized_transform(hazard)
			if(oversized && !dmrun_has_native_pixel_ops() && (!dmrun_scaled_atoms || !dmrun_scaled_atoms[REF(hazard)]))
				dmrun_register_scaled_atom(hazard)
			var/cur_hit = dmrun_box_hits_hazard(cur_hbox, hazard, hazard_radius)
			if(!cur_hit)
				if(istype(hazard, /obj/effect/mine))
					var/obj/effect/mine/mine_exit = hazard
					if(mine_exit.foot_on_mine && IS_WEAKREF_OF(src, mine_exit.foot_on_mine))
						mine_exit.on_exited(AT, src, dir)
						if(QDELETED(src) || loc != T)
							return
				continue
			if(oversized || adj_rad > 1)
				if(!dmrun_pixel_ray_clear(cur_cx, cur_cy, dmrun_pixel_x(hazard), dmrun_pixel_y(hazard), T.z, hazard, src, LETPASSTHROW | LETPASSCLICKS))
					continue
			else if(!dmrun_turf_adj_clear(T, AT, hazard, src))
				continue
			if(!crossed_turf && dmrun_box_hits_hazard(prev_hbox, hazard, hazard_radius))
				continue
			LAZYSET(checked_refs, REF(hazard), TRUE)
			dmrun_trigger_cross_turf_hazard(hazard, old_turf)
			if(QDELETED(src) || loc != T)
				return

	// 3. Globally tracked oversized transformed hazards (arbitrarily large scale spanning many tiles).
	var/list/oversized_atoms = dmrun_get_oversized_atoms(T.z, T.x - adj_rad, T.y - adj_rad, T.x + adj_rad, T.y + adj_rad, 2)
	if(length(oversized_atoms))
		for(var/atom/movable/hazard as anything in oversized_atoms)
			if(hazard == src || QDELETED(hazard) || !isturf(hazard.loc) || hazard.loc == T || hazard.z != T.z)
				continue
			var/key = REF(hazard)
			if(checked_refs && checked_refs[key])
				continue
			var/hazard_radius = dmrun_hazard_radius(hazard)
			if(hazard_radius <= 0)
				continue
			var/cur_hit = dmrun_box_hits_hazard(cur_hbox, hazard, hazard_radius)
			if(!cur_hit)
				if(istype(hazard, /obj/effect/mine))
					var/obj/effect/mine/mine_exit = hazard
					if(mine_exit.foot_on_mine && IS_WEAKREF_OF(src, mine_exit.foot_on_mine))
						mine_exit.on_exited(hazard.loc, src, dir)
						if(QDELETED(src) || loc != T)
							return
				continue
			if(!dmrun_pixel_ray_clear(cur_cx, cur_cy, dmrun_pixel_x(hazard), dmrun_pixel_y(hazard), T.z, hazard, src, LETPASSTHROW | LETPASSCLICKS))
				continue
			if(!crossed_turf && dmrun_box_hits_hazard(prev_hbox, hazard, hazard_radius))
				continue
			dmrun_trigger_cross_turf_hazard(hazard, old_turf)
			if(QDELETED(src) || loc != T)
				return

/atom/movable/proc/dmrun_step_pull_pixels(atom/movable/puller, delta_x, delta_y, avoid_puller_turf)
	delta_x = clamp(delta_x, -ICON_SIZE_X, ICON_SIZE_X)
	delta_y = clamp(delta_y, -ICON_SIZE_Y, ICON_SIZE_Y)
	if(avoid_puller_turf && isturf(loc) && isturf(puller.loc))
		var/list/pbox = dmrun_composite_nav_box(puller)
		var/list/my_box = dmrun_composite_nav_box(src)
		if(pbox && my_box)
			var/cx = dmrun_pixel_x(src)
			var/cy = dmrun_pixel_y(src)
			var/xl = cx - my_box[1]
			var/xr = my_box[3] - cx
			var/yb = cy - my_box[2]
			var/yt = my_box[4] - cy
			if(delta_x && (cy + delta_y - yb < pbox[4] && cy + delta_y + yt > pbox[2]))
				if(delta_x > 0 && cx + xr <= pbox[1] && cx + delta_x + xr > pbox[1])
					delta_x = pbox[1] - (cx + xr)
				else if(delta_x < 0 && cx - xl >= pbox[3] && cx + delta_x - xl < pbox[3])
					delta_x = pbox[3] - (cx - xl)
			if(delta_y && (cx + delta_x - xl < pbox[3] && cx + delta_x + xr > pbox[1]))
				if(delta_y > 0 && cy + yt <= pbox[2] && cy + delta_y + yt > pbox[2])
					delta_y = pbox[2] - (cy + yt)
				else if(delta_y < 0 && cy - yb >= pbox[4] && cy + delta_y - yb < pbox[4])
					delta_y = pbox[4] - (cy - yb)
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
	var/pull_max_px = isliving(src) ? max(DMRUN_PULL_MAX_PX, dmrun_reach_px(src)) : DMRUN_PULL_MAX_PX
	var/tether_eligible = isturf(origin) && !moving_from_pull && dragged?.pulledby == src && !dragged.anchored && dragged.move_resist <= move_force && dragged.dmrun_can_pixel_move() && dragged.z == z && dmrun_in_pixel_reach(src, dragged, pull_max_px, src, dragged)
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
	var/list/p_box = dmrun_composite_nav_box(src)
	var/list/d_box = dmrun_composite_nav_box(dragged)
	var/puller_rad = p_box ? max(p_box[3] - p_box[1], p_box[4] - p_box[2]) * 0.5 : 8
	var/dragged_rad = d_box ? max(d_box[3] - d_box[1], d_box[4] - d_box[2]) * 0.5 : 8
	var/tether_dist = max(ICON_SIZE_ALL, round(puller_rad + dragged_rad + 6, 1))
	var/rx = puller_px - drag_px
	var/ry = puller_py - drag_py
	var/dist = sqrt(rx * rx + ry * ry)
	if(dist <= tether_dist)
		if(loc != origin)
			check_pulling()
		return
	if(dist > tether_dist + ICON_SIZE_ALL * 1.5)
		// Gap far exceeded normal pixel tether range; let grid pull handle it.
		if(!dragged.pulling?.moving_from_pull)
			dragged.move_from_pull(src, origin, glide_size)
		if(!QDELETED(src))
			check_pulling()
		return
	// Target position maintains a smooth edge-aware pixel-space tether along the pull vector.
	var/target_x = puller_px - rx * (tether_dist / dist)
	var/target_y = puller_py - ry * (tether_dist / dist)
	var/step_dx = clamp(round(target_x - drag_px, 1), -ICON_SIZE_X, ICON_SIZE_X)
	var/step_dy = clamp(round(target_y - drag_py, 1), -ICON_SIZE_Y, ICON_SIZE_Y)
	var/want_mag = clamp(max(max(abs(step_dx), abs(step_dy)), round(dist - tether_dist, 1)), 0, ICON_SIZE_ALL)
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
				if(fin_dist > tether_dist)
					var/fin_dx = clamp(round(puller_px - fin_rx * (tether_dist / fin_dist) - cur_px, 1), -ICON_SIZE_X, ICON_SIZE_X)
					var/fin_dy = clamp(round(puller_py - fin_ry * (tether_dist / fin_dist) - cur_py, 1), -ICON_SIZE_Y, ICON_SIZE_Y)
					if(get_dist(src, dragged) <= max(1, ceil(tether_dist / ICON_SIZE_ALL)))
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
		var/max_tile_dist = max(2, ceil(tether_dist / ICON_SIZE_ALL) + 1)
		if(drag_px_dist > pull_max_px || drag_tile_dist > max_tile_dist || (drag_tile_dist > max_tile_dist - 1 && drag_px_dist > max(DMRUN_MELEE_REACH_PX, pull_max_px - 8)))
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

/// Sweeps src along a single cardinal axis (axis_dx or axis_dy, |delta| <= 16) against the dynamically sized swept AABB neighborhood.
/atom/movable/proc/dmrun_sweep_axis(axis_dx, axis_dy, update_direction = TRUE, ignore_mobswap = FALSE, suppress_bump = FALSE, atom/prev_blocker = null)
	if((!axis_dx && !axis_dy) || !isturf(loc) || QDELETED(src))
		return NONE
	var/turf/origin = loc
	var/list/cur_box = dmrun_composite_nav_box(src)
	if(!cur_box)
		return NONE
	var/cx = dmrun_pixel_x(src)
	var/cy = dmrun_pixel_y(src)
	var/horizontal = !!axis_dx
	var/positive = horizontal ? (axis_dx > 0) : (axis_dy > 0)
	var/is_living_src = isliving(src)
	var/mob/living/L_src = is_living_src ? src : null
	var/mob/M_src = ismob(src) ? src : null

	// Giant doorway squeezing: a 2.1x-3.0x living mob crawling prone (LYING_DOWN) can narrow its
	// cross-axis margin to ~28px to squeeze slowly through a 32px open doorway (standing >30px is blocked).
	var/list/full_cur_box = null
	var/squeeze_engaged = FALSE
	if(is_living_src && L_src.body_position == LYING_DOWN && !length(buckled_mobs))
		var/cross_span = horizontal ? (cur_box[4] - cur_box[2]) : (cur_box[3] - cur_box[1])
		if(cross_span > 28 && cross_span <= (horizontal ? 42 : 68) && dmrun_mob_scale(L_src) <= 3.05)
			full_cur_box = cur_box
			if(horizontal)
				var/mid_y = clamp((cur_box[2] + cur_box[4]) * 0.5, cy - 13, cy + 13)
				cur_box = list(cur_box[1], mid_y - 14, cur_box[3], mid_y + 14)
			else
				var/mid_x = clamp((cur_box[1] + cur_box[3]) * 0.5, cx - 13, cx + 13)
				cur_box = list(mid_x - 14, cur_box[2], mid_x + 14, cur_box[4])

	var/x_left = cx - cur_box[1]
	var/x_right = cur_box[3] - cx
	var/y_bot = cy - cur_box[2]
	var/y_top = cur_box[4] - cy
	var/raw_tx = horizontal ? clamp(cx + axis_dx, -16, (world.maxx - 1) * ICON_SIZE_X + 15) : cx
	var/raw_ty = horizontal ? cy : clamp(cy + axis_dy, -16, (world.maxy - 1) * ICON_SIZE_Y + 15)
	var/best_t = horizontal ? raw_tx : raw_ty
	var/atom/blocker = null
	var/blocker_is_border = FALSE

	// Observers and PHASING movables do not stop on physical obstacles.
	if(!isobserver(src) && !(movement_type & PHASING))
		var/swept_x1 = min(cx, raw_tx) - x_left
		var/swept_y1 = min(cy, raw_ty) - y_bot
		var/swept_x2 = max(cx, raw_tx) + x_right
		var/swept_y2 = max(cy, raw_ty) + y_top
		var/full_sx1 = full_cur_box ? (min(cx, raw_tx) - (cx - full_cur_box[1])) : swept_x1
		var/full_sy1 = full_cur_box ? (min(cy, raw_ty) - (cy - full_cur_box[2])) : swept_y1
		var/full_sx2 = full_cur_box ? (max(cx, raw_tx) + (full_cur_box[3] - cx)) : swept_x2
		var/full_sy2 = full_cur_box ? (max(cy, raw_ty) + (full_cur_box[4] - cy)) : swept_y2
		var/scan_x1 = min(swept_x1, full_sx1)
		var/scan_y1 = min(swept_y1, full_sy1)
		var/scan_x2 = max(swept_x2, full_sx2)
		var/scan_y2 = max(swept_y2, full_sy2)
		var/min_tx = clamp(min(origin.x - 1, floor(scan_x1 / ICON_SIZE_X) + 1), max(1, origin.x - 10), min(world.maxx, origin.x + 10))
		var/min_ty = clamp(min(origin.y - 1, floor(scan_y1 / ICON_SIZE_Y) + 1), max(1, origin.y - 10), min(world.maxy, origin.y + 10))
		var/max_tx = clamp(max(origin.x + 1, floor((scan_x2 + ICON_SIZE_X + 16) / ICON_SIZE_X) + 1), max(1, origin.x - 10), min(world.maxx, origin.x + 10))
		var/max_ty = clamp(max(origin.y + 1, floor((scan_y2 + ICON_SIZE_Y + 16) / ICON_SIZE_Y) + 1), max(1, origin.y - 10), min(world.maxy, origin.y + 10))
		var/list/nearby_turfs = block(min_tx, min_ty, origin.z, max_tx, max_ty, origin.z)
		var/eps_axis = horizontal ? (positive ? min(1, axis_dx) : max(-1, axis_dx)) : (positive ? min(1, axis_dy) : max(-1, axis_dy))
		var/bcx = (cur_box[1] + cur_box[3]) * 0.5
		var/bcy = (cur_box[2] + cur_box[4]) * 0.5
		for(var/turf/T as anything in nearby_turfs)
			// 1. Check blocking turf itself (walls, cliffs, etc.) for non-origin turfs.
			if(T != origin)
				var/tcx = (T.x - 1) * ICON_SIZE_X
				var/tcy = (T.y - 1) * ICON_SIZE_Y
				var/tx1 = tcx - 16
				var/ty1 = tcy - 16
				var/tx2 = tcx + 16
				var/ty2 = tcy + 16
				var/hit_swept = (swept_x1 < tx2 && swept_x2 > tx1 && swept_y1 < ty2 && swept_y2 > ty1)
				if(!hit_swept && full_cur_box && !squeeze_engaged)
					if(full_sx1 < tx2 && full_sx2 > tx1 && full_sy1 < ty2 && full_sy2 > ty1 && !T.CanPass(src, get_dir(T, origin)))
						squeeze_engaged = TRUE
				if(hit_swept)
					if(!T.CanPass(src, get_dir(T, origin)))
						var/cur_overlap = cur_box[1] < tx2 && cur_box[3] > tx1 && cur_box[2] < ty2 && cur_box[4] > ty1
						var/allow_escape = FALSE
						var/limit_t
						if(horizontal)
							if(cur_overlap)
								var/cur_pen_x = min(cur_box[3], tx2) - max(cur_box[1], tx1)
								var/probe_pen_x = max(0, min(cur_box[3] + eps_axis, tx2) - max(cur_box[1] + eps_axis, tx1))
								var/cur_pen_y = min(cur_box[4], ty2) - max(cur_box[2], ty1)
								if(probe_pen_x < cur_pen_x)
									allow_escape = TRUE
								else if(probe_pen_x <= cur_pen_x && (cur_pen_y < cur_pen_x || (bcx - tcx) * axis_dx > 0))
									allow_escape = TRUE
								if(!allow_escape)
									limit_t = cx
							else
								limit_t = positive ? (tx1 - x_right) : (tx2 + x_left)
						else
							if(cur_overlap)
								var/cur_pen_y = min(cur_box[4], ty2) - max(cur_box[2], ty1)
								var/probe_pen_y = max(0, min(cur_box[4] + eps_axis, ty2) - max(cur_box[2] + eps_axis, ty1))
								var/cur_pen_x = min(cur_box[3], tx2) - max(cur_box[1], tx1)
								if(probe_pen_y < cur_pen_y)
									allow_escape = TRUE
								else if(probe_pen_y <= cur_pen_y && (cur_pen_x < cur_pen_y || (bcy - tcy) * axis_dy > 0))
									allow_escape = TRUE
								if(!allow_escape)
									limit_t = cy
							else
								limit_t = positive ? (ty1 - y_top) : (ty2 + y_bot)
						if(!allow_escape)
							limit_t = positive ? max(horizontal ? cx : cy, limit_t) : min(horizontal ? cx : cy, limit_t)
							var/strictly_closer = positive ? (limit_t < best_t) : (limit_t > best_t)
							if(strictly_closer || (limit_t == best_t && !blocker))
								best_t = limit_t
								blocker = T
								blocker_is_border = FALSE

			// 2. Check blocking movables in T.contents (including origin for same-turf objects & border slabs).
			for(var/atom/movable/M as anything in T.contents)
				if(M == src)
					continue
				if(!M.density && !(M.flags_1 & ON_BORDER_1) && !dmrun_is_nondense_blocker(M))
					continue
				if(buckled_mobs && (M in buckled_mobs))
					continue
				if(M_src && M == M_src.buckled)
					continue
				if(M == moving_from_pull && M.pulling == src && (!density || !M.density))
					continue
				var/list/m_boxes = dmrun_pixel_boxes(M)
				if(!m_boxes)
					continue
				var/any_hit = FALSE
				var/any_full_hit = FALSE
				for(var/list/obox as anything in m_boxes)
					if(swept_x1 < obox[3] && swept_x2 > obox[1] && swept_y1 < obox[4] && swept_y2 > obox[2])
						any_hit = TRUE
						break
					if(full_cur_box && !squeeze_engaged && full_sx1 < obox[3] && full_sx2 > obox[1] && full_sy1 < obox[4] && full_sy2 > obox[2])
						any_full_hit = TRUE
				if(!any_hit && !any_full_hit)
					continue
				var/is_border = dmrun_is_directional_border(M)
				var/check_dir = is_border ? M.dir : get_dir(M, src)
				if(M.CanPass(src, check_dir))
					continue
				// Help-intent smooth pass-through between living mobs (disabled during disarm knockback).
				if(!ignore_mobswap && is_living_src && isliving(M))
					var/mob/living/L_other = M
					if(L_src.move_intent != MOVE_INTENT_WALK && !L_other.buckled && !L_other.has_buckled_mobs() && L_src.can_mobswap_with(L_other))
						continue
				if(!any_hit)
					squeeze_engaged = TRUE
					continue
				for(var/list/obox as anything in m_boxes)
					if(!(swept_x1 < obox[3] && swept_x2 > obox[1] && swept_y1 < obox[4] && swept_y2 > obox[2]))
						continue
					var/ox1 = obox[1]
					var/oy1 = obox[2]
					var/ox2 = obox[3]
					var/oy2 = obox[4]
					var/ocx = (ox1 + ox2) * 0.5
					var/ocy = (oy1 + oy2) * 0.5
					var/cur_overlap = cur_box[1] < ox2 && cur_box[3] > ox1 && cur_box[2] < oy2 && cur_box[4] > oy1
					var/allow_escape = FALSE
					var/limit_t
					if(horizontal)
						if(cur_overlap)
							if(is_border && (ox2 - ox1) <= 8)
								// Only allow backing strictly away from the border's blocking side; never phase through.
								if(M.dir & EAST)
									allow_escape = (origin.x > M.x) ? (axis_dx > 0) : (axis_dx < 0)
								else if(M.dir & WEST)
									allow_escape = (origin.x < M.x) ? (axis_dx < 0) : (axis_dx > 0)
								if(!allow_escape)
									limit_t = cx
							else
								var/cur_pen_x = min(cur_box[3], ox2) - max(cur_box[1], ox1)
								var/probe_pen_x = max(0, min(cur_box[3] + eps_axis, ox2) - max(cur_box[1] + eps_axis, ox1))
								var/cur_pen_y = min(cur_box[4], oy2) - max(cur_box[2], oy1)
								if(probe_pen_x < cur_pen_x)
									allow_escape = TRUE
								else if(probe_pen_x <= cur_pen_x && (cur_pen_y < cur_pen_x || (!is_border && (bcx - ocx) * axis_dx > 0)))
									allow_escape = TRUE
								if(!allow_escape)
									limit_t = cx
						else
							limit_t = positive ? (ox1 - x_right) : (ox2 + x_left)
					else
						if(cur_overlap)
							if(is_border && (oy2 - oy1) <= 8)
								if(M.dir & NORTH)
									allow_escape = (origin.y > M.y) ? (axis_dy > 0) : (axis_dy < 0)
								else if(M.dir & SOUTH)
									allow_escape = (origin.y < M.y) ? (axis_dy < 0) : (axis_dy > 0)
								if(!allow_escape)
									limit_t = cy
							else
								var/cur_pen_y = min(cur_box[4], oy2) - max(cur_box[2], oy1)
								var/probe_pen_y = max(0, min(cur_box[4] + eps_axis, oy2) - max(cur_box[2] + eps_axis, oy1))
								var/cur_pen_x = min(cur_box[3], ox2) - max(cur_box[1], ox1)
								if(probe_pen_y < cur_pen_y)
									allow_escape = TRUE
								else if(probe_pen_y <= cur_pen_y && (cur_pen_x < cur_pen_y || (!is_border && (bcy - ocy) * axis_dy > 0)))
									allow_escape = TRUE
								if(!allow_escape)
									limit_t = cy
						else
							limit_t = positive ? (oy1 - y_top) : (oy2 + y_bot)
					if(allow_escape)
						continue
					limit_t = positive ? max(horizontal ? cx : cy, limit_t) : min(horizontal ? cx : cy, limit_t)
					var/strictly_closer = positive ? (limit_t < best_t) : (limit_t > best_t)
					var/better_tie = FALSE
					if(limit_t == best_t)
						if(!blocker || isturf(blocker))
							better_tie = TRUE
						else if((is_border || M.layer > blocker.layer) && !blocker_is_border)
							better_tie = TRUE
					if(strictly_closer || better_tie)
						best_t = limit_t
						blocker = M
						blocker_is_border = is_border

		// 3. Check oversized transformed dense/blocking movables located outside the scanned turf block.
		var/list/oversized_blockers = dmrun_get_oversized_atoms(origin.z, min_tx, min_ty, max_tx, max_ty, 1)
		if(length(oversized_blockers))
			for(var/atom/movable/OM as anything in oversized_blockers)
				if(OM == src || QDELETED(OM) || !isturf(OM.loc) || OM.z != origin.z)
					continue
				if(OM.x >= min_tx && OM.x <= max_tx && OM.y >= min_ty && OM.y <= max_ty)
					continue
				if(!OM.density && !(OM.flags_1 & ON_BORDER_1) && !dmrun_is_nondense_blocker(OM))
					continue
				if(buckled_mobs && (OM in buckled_mobs))
					continue
				if(M_src && OM == M_src.buckled)
					continue
				if(OM == moving_from_pull && OM.pulling == src && (!density || !OM.density))
					continue
				var/list/om_boxes = dmrun_pixel_boxes(OM)
				if(!om_boxes)
					continue
				var/om_hit = FALSE
				for(var/list/obox as anything in om_boxes)
					if(swept_x1 < obox[3] && swept_x2 > obox[1] && swept_y1 < obox[4] && swept_y2 > obox[2])
						om_hit = TRUE
						break
				if(!om_hit)
					continue
				var/om_is_border = dmrun_is_directional_border(OM)
				var/om_check_dir = om_is_border ? OM.dir : get_dir(OM, src)
				if(OM.CanPass(src, om_check_dir))
					continue
				if(!ignore_mobswap && is_living_src && isliving(OM))
					var/mob/living/L_other_om = OM
					if(L_src.move_intent != MOVE_INTENT_WALK && !L_other_om.buckled && !L_other_om.has_buckled_mobs() && L_src.can_mobswap_with(L_other_om))
						continue
				for(var/list/obox as anything in om_boxes)
					if(!(swept_x1 < obox[3] && swept_x2 > obox[1] && swept_y1 < obox[4] && swept_y2 > obox[2]))
						continue
					var/ox1 = obox[1]
					var/oy1 = obox[2]
					var/ox2 = obox[3]
					var/oy2 = obox[4]
					var/ocx = (ox1 + ox2) * 0.5
					var/ocy = (oy1 + oy2) * 0.5
					var/cur_overlap = cur_box[1] < ox2 && cur_box[3] > ox1 && cur_box[2] < oy2 && cur_box[4] > oy1
					var/allow_escape = FALSE
					var/limit_t
					if(horizontal)
						if(cur_overlap)
							if(om_is_border && (ox2 - ox1) <= 8)
								if(OM.dir & EAST)
									allow_escape = (origin.x > OM.x) ? (axis_dx > 0) : (axis_dx < 0)
								else if(OM.dir & WEST)
									allow_escape = (origin.x < OM.x) ? (axis_dx < 0) : (axis_dx > 0)
								if(!allow_escape)
									limit_t = cx
							else
								var/cur_pen_x = min(cur_box[3], ox2) - max(cur_box[1], ox1)
								var/probe_pen_x = max(0, min(cur_box[3] + eps_axis, ox2) - max(cur_box[1] + eps_axis, ox1))
								var/cur_pen_y = min(cur_box[4], oy2) - max(cur_box[2], oy1)
								if(probe_pen_x < cur_pen_x)
									allow_escape = TRUE
								else if(probe_pen_x <= cur_pen_x && (cur_pen_y < cur_pen_x || (!om_is_border && (bcx - ocx) * axis_dx > 0)))
									allow_escape = TRUE
								if(!allow_escape)
									limit_t = cx
						else
							limit_t = positive ? (ox1 - x_right) : (ox2 + x_left)
					else
						if(cur_overlap)
							if(om_is_border && (oy2 - oy1) <= 8)
								if(OM.dir & NORTH)
									allow_escape = (origin.y > OM.y) ? (axis_dy > 0) : (axis_dy < 0)
								else if(OM.dir & SOUTH)
									allow_escape = (origin.y < OM.y) ? (axis_dy < 0) : (axis_dy > 0)
								if(!allow_escape)
									limit_t = cy
							else
								var/cur_pen_y = min(cur_box[4], oy2) - max(cur_box[2], oy1)
								var/probe_pen_y = max(0, min(cur_box[4] + eps_axis, oy2) - max(cur_box[2] + eps_axis, oy1))
								var/cur_pen_x = min(cur_box[3], ox2) - max(cur_box[1], ox1)
								if(probe_pen_y < cur_pen_y)
									allow_escape = TRUE
								else if(probe_pen_y <= cur_pen_y && (cur_pen_x < cur_pen_y || (!om_is_border && (bcy - ocy) * axis_dy > 0)))
									allow_escape = TRUE
								if(!allow_escape)
									limit_t = cy
						else
							limit_t = positive ? (oy1 - y_top) : (oy2 + y_bot)
					if(allow_escape)
						continue
					limit_t = positive ? max(horizontal ? cx : cy, limit_t) : min(horizontal ? cx : cy, limit_t)
					var/strictly_closer = positive ? (limit_t < best_t) : (limit_t > best_t)
					var/better_tie = FALSE
					if(limit_t == best_t)
						if(!blocker || isturf(blocker))
							better_tie = TRUE
						else if((om_is_border || OM.layer > blocker.layer) && !blocker_is_border)
							better_tie = TRUE
					if(strictly_closer || better_tie)
						best_t = limit_t
						blocker = OM
						blocker_is_border = om_is_border

	// Directional safe integer rounding: floor when moving + (never cross past limit_t into east/north wall),
	// ceil when moving - (never cross past limit_t into west/south wall — in DM round(x,1) is floor()!).
	var/final_x = horizontal ? (positive ? floor(best_t) : ceil(best_t)) : cx
	var/final_y = horizontal ? cy : (positive ? floor(best_t) : ceil(best_t))
	if(squeeze_engaged)
		if(horizontal && abs(final_x - cx) > 1)
			final_x = cx + (final_x > cx ? max(1, round((final_x - cx) * 0.65, 1)) : min(-1, round((final_x - cx) * 0.65, 1)))
		else if(!horizontal && abs(final_y - cy) > 1)
			final_y = cy + (final_y > cy ? max(1, round((final_y - cy) * 0.65, 1)) : min(-1, round((final_y - cy) * 0.65, 1)))
	var/moved_dx = final_x - cx
	var/moved_dy = final_y - cy
	var/moved_dir = NONE

	if(moved_dx || moved_dy)
		var/origin_cx = (origin.x - 1) * ICON_SIZE_X
		var/origin_cy = (origin.y - 1) * ICON_SIZE_Y
		var/new_offset_x = final_x - origin_cx
		var/new_offset_y = final_y - origin_cy
		var/half_w = ICON_SIZE_X / 2
		var/half_h = ICON_SIZE_Y / 2
		var/crossing_dir = (new_offset_x >= half_w ? EAST : new_offset_x < -half_w ? WEST : NONE) | (new_offset_y >= half_h ? NORTH : new_offset_y < -half_h ? SOUTH : NONE)
		if(!crossing_dir)
			moved_dir = dmrun_apply_cell_step(new_offset_x, new_offset_y, update_direction)
		else
			var/turf/destination = get_step(origin, crossing_dir)
			if(destination)
				var/step_stride = max(abs(moved_dx), abs(moved_dy))
				dmrun_step_destination = destination
				dmrun_step_origin = origin
				dmrun_previous_step_x = step_x
				dmrun_previous_step_y = step_y
				dmrun_partial_step_dir = NONE
				dmrun_step_x = new_offset_x - (destination.x - origin.x) * ICON_SIZE_X
				dmrun_step_y = new_offset_y - (destination.y - origin.y) * ICON_SIZE_Y
				dmrun_pixel_step_verified = TRUE
				dmrun_suppress_step_effects = dmrun_step_travel + step_stride < ICON_SIZE_ALL
				var/moved = dmrun_cross_cell(destination, crossing_dir, update_direction)
				var/committed = !dmrun_step_destination && loc == destination && step_x == dmrun_step_x && step_y == dmrun_step_y
				if(loc == destination)
					dmrun_step_travel = min(ICON_SIZE_ALL, dmrun_step_travel + step_stride - (dmrun_suppress_step_effects ? 0 : ICON_SIZE_ALL))
				dmrun_suppress_step_effects = FALSE
				dmrun_pixel_step_verified = FALSE
				dmrun_step_destination = null
				dmrun_step_origin = null
				if((moved || committed) && loc == destination)
					moved_dir = crossing_dir
				else if(loc != origin)
					moved_dir = crossing_dir
				if(!QDELETED(src) && isturf(loc) && loc != origin)
					dmrun_probe_hazards(cx, cy, origin)

	if(blocker && !QDELETED(src))
		dmrun_last_pixel_blocker = blocker
		var/atom/movable/M_blocker = ismovable(blocker) ? blocker : null
		if(!suppress_bump && !(M_blocker && M_blocker == moving_from_pull && M_blocker.pulling == src))
			var/can_continuous_push = M_blocker && !M_blocker.anchored && !dmrun_pixel_push_guard && (!isliving(M_blocker) || (isliving(src) && resolve_intent_name(src) != "help"))
			if(can_continuous_push || blocker != prev_blocker || world.time >= dmrun_last_bump_time + 2)
				var/rem_dx = horizontal ? (axis_dx - moved_dx) : 0
				var/rem_dy = horizontal ? 0 : (axis_dy - moved_dy)
				var/saved_dx = dmrun_active_step_dx
				var/saved_dy = dmrun_active_step_dy
				dmrun_active_step_dx = rem_dx
				dmrun_active_step_dy = rem_dy
				Bump(blocker)
				dmrun_active_step_dx = saved_dx
				dmrun_active_step_dy = saved_dy
				if(!QDELETED(src) && world.time >= dmrun_last_bump_time + 2)
					dmrun_last_bump_time = world.time

	return moved_dir

/atom/movable/proc/dmrun_step_pixels(delta_x, delta_y, update_direction = TRUE, ignore_mobswap = FALSE, suppress_bump = FALSE)
	if(!dmrun_can_pixel_move() || (!delta_x && !delta_y))
		return NONE
	var/turf/start_loc = loc
	var/start_z = start_loc.z
	var/start_px = dmrun_pixel_x(src)
	var/start_py = dmrun_pixel_y(src)
	var/direction = (delta_x > 0 ? EAST : delta_x < 0 ? WEST : NONE) | (delta_y > 0 ? NORTH : delta_y < 0 ? SOUTH : NONE)
	var/atom/prev_blocker = dmrun_last_pixel_blocker
	dmrun_last_pixel_blocker = null
	dmrun_approach_x = null
	dmrun_approach_y = null
	if(update_direction)
		dmrun_face_step(direction)
	var/saved_active_dx = dmrun_active_step_dx
	var/saved_active_dy = dmrun_active_step_dy
	dmrun_active_step_dx = delta_x
	dmrun_active_step_dy = delta_y

	var/max_comp = max(abs(delta_x), abs(delta_y))
	var/steps = max(1, ceil(max_comp / (ICON_SIZE_ALL / 2)))
	var/done_x = 0
	var/done_y = 0
	for(var/i in 1 to steps)
		var/target_dx = round(delta_x * i / steps, 1)
		var/target_dy = round(delta_y * i / steps, 1)
		var/sub_dx = target_dx - done_x
		var/sub_dy = target_dy - done_y
		done_x = target_dx
		done_y = target_dy
		if(sub_dx)
			dmrun_sweep_axis(sub_dx, 0, FALSE, ignore_mobswap, suppress_bump, prev_blocker)
			if(QDELETED(src) || !isturf(loc) || z != start_z)
				break
		if(sub_dy)
			dmrun_sweep_axis(0, sub_dy, FALSE, ignore_mobswap, suppress_bump, prev_blocker)
			if(QDELETED(src) || !isturf(loc) || z != start_z)
				break
		if(suppress_bump && dmrun_last_pixel_blocker)
			break

	dmrun_active_step_dx = saved_active_dx
	dmrun_active_step_dy = saved_active_dy

	if(QDELETED(src))
		return NONE
	if(!isturf(loc) || z != start_z)
		return direction
	var/total_dx = dmrun_pixel_x(src) - start_px
	var/total_dy = dmrun_pixel_y(src) - start_py
	var/moved_dir = (total_dx > 0 ? EAST : total_dx < 0 ? WEST : NONE) | (total_dy > 0 ? NORTH : total_dy < 0 ? SOUTH : NONE)
	if(update_direction && moved_dir && moved_dir != direction)
		dmrun_face_step(moved_dir)
	return moved_dir

/atom/movable/proc/dmrun_commit_cell_step(atom/newloc)
	var/turf/destination = dmrun_step_destination
	if(!destination)
		// Keep buckled riders synchronized with their buckled movable across tile crossings.
		if(ismob(src))
			var/mob/mover = src
			var/atom/movable/ride = mover.buckled
			if(ismovable(ride) && isturf(newloc) && newloc == ride.loc)
				dmrun_set_cell_step(src, ride.step_x, ride.step_y)
				dmrun_sync_attachments()
				return
		// Non-pixel native movement (forceMove, conveyors, lockers, throwing, etc.)
		// clears leftover sub-tile offsets so tile logic and visuals stay aligned.
		if((step_x || step_y) && !dmrun_has_riding_step())
			dmrun_set_cell_step(src, 0, 0)
		dmrun_sync_attachments()
		return
	if(destination == newloc)
		dmrun_step_destination = null
		dmrun_set_cell_step(src, dmrun_step_x, dmrun_step_y)
		dmrun_sync_attachments()
		return

	// The game's diagonal Move splits the crossing into cardinal moves.
	// Keep the first axis if the second cardinal move encounters an obstacle.
	var/turf/origin = dmrun_step_origin
	if(!isturf(newloc) || newloc.z != origin.z || destination.x == origin.x || destination.y == origin.y)
		return
	if(newloc.x == destination.x && newloc.y == origin.y)
		if(dmrun_set_cell_step(src, dmrun_step_x, dmrun_previous_step_y))
			dmrun_partial_step_dir = get_dir(origin, newloc)
			dmrun_sync_attachments()
	else if(newloc.x == origin.x && newloc.y == destination.y)
		if(dmrun_set_cell_step(src, dmrun_previous_step_x, dmrun_step_y))
			dmrun_partial_step_dir = get_dir(origin, newloc)
			dmrun_sync_attachments()
// Sealed occupants keep their original container and perspective. The eye
// observes the vehicle's authoritative step without moving occupant bodies.
/obj/vehicle/sealed/proc/dmrun_vehicle_stride(direction, delay)
	if(!direction || (direction & (UP|DOWN)) || trailer || !dmrun_cell_movement_enabled() || !dmrun_can_pixel_move())
		return 0
	return clamp(ceil(ICON_SIZE_ALL * world.tick_lag / max(delay, 0.2)), ICON_SIZE_ALL / 4, ICON_SIZE_ALL)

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

/// Internal helper: verifies every turf along segment (x0, y0) -> (x1, y1) is passable for AM so growth depenetration never pushes across walls.
/proc/dmrun_growth_path_clear(atom/movable/AM, x0, y0, x1, y1, z)
	var/turf/start_turf = locate(clamp(floor((x0 + 16) / ICON_SIZE_X) + 1, 1, world.maxx), clamp(floor((y0 + 16) / ICON_SIZE_Y) + 1, 1, world.maxy), z)
	if(!start_turf)
		return FALSE
	var/dx = x1 - x0
	var/dy = y1 - y0
	var/steps = max(1, ceil(max(abs(dx), abs(dy)) / 16))
	var/turf/prev_turf = start_turf
	for(var/i in 1 to steps)
		var/px = x0 + dx * (i / steps)
		var/py = y0 + dy * (i / steps)
		var/tx = clamp(floor((px + 16) / ICON_SIZE_X) + 1, 1, world.maxx)
		var/ty = clamp(floor((py + 16) / ICON_SIZE_Y) + 1, 1, world.maxy)
		var/turf/T = locate(tx, ty, z)
		if(!T)
			return FALSE
		if(T != prev_turf)
			if(T.density || !T.CanPass(AM, get_dir(T, prev_turf)))
				return FALSE
			// Reject crossing thin directional borders between prev_turf and T.
			for(var/atom/movable/BM as anything in prev_turf.contents)
				if(BM != AM && dmrun_is_directional_border(BM) && !BM.CanPass(AM, BM.dir))
					var/list/b_boxes = dmrun_pixel_boxes(BM)
					if(b_boxes)
						for(var/list/bbox as anything in b_boxes)
							if(dmrun_ray_aabb_hit_normal(x0, y0, x1, y1, bbox[1], bbox[2], bbox[3], bbox[4]))
								return FALSE
			for(var/atom/movable/BM as anything in T.contents)
				if(BM != AM && dmrun_is_directional_border(BM) && !BM.CanPass(AM, BM.dir))
					var/list/b_boxes = dmrun_pixel_boxes(BM)
					if(b_boxes)
						for(var/list/bbox as anything in b_boxes)
							if(dmrun_ray_aabb_hit_normal(x0, y0, x1, y1, bbox[1], bbox[2], bbox[3], bbox[4]))
								return FALSE
			prev_turf = T
	return TRUE

/// Internal helper: probes overlaps of AM's composite nav box at (cand_cx, cand_cy, z) and computes minimum separation vector.
/// Returns list(has_overlap, push_dx, push_dy, half_w, half_h).
/proc/dmrun_growth_probe_overlaps(atom/movable/AM, cand_cx, cand_cy, z, list/fragile_out = null)
	var/list/box = dmrun_composite_nav_box(AM, cand_cx, cand_cy)
	if(!box)
		return list(FALSE, 0, 0, 8, 8)
	var/cur_tx = clamp(floor((cand_cx + 16) / ICON_SIZE_X) + 1, 1, world.maxx)
	var/cur_ty = clamp(floor((cand_cy + 16) / ICON_SIZE_Y) + 1, 1, world.maxy)
	var/turf/cur_turf = locate(cur_tx, cur_ty, z)
	if(!cur_turf)
		return list(FALSE, 0, 0, 8, 8)
	var/min_tx = clamp(min(cur_tx - 1, floor(box[1] / ICON_SIZE_X) + 1), max(1, cur_tx - 10), min(world.maxx, cur_tx + 10))
	var/min_ty = clamp(min(cur_ty - 1, floor(box[2] / ICON_SIZE_Y) + 1), max(1, cur_ty - 10), min(world.maxy, cur_ty + 10))
	var/max_tx = clamp(max(cur_tx + 1, floor((box[3] + ICON_SIZE_X + 16) / ICON_SIZE_X) + 1), max(1, cur_tx - 10), min(world.maxx, cur_tx + 10))
	var/max_ty = clamp(max(cur_ty + 1, floor((box[4] + ICON_SIZE_Y + 16) / ICON_SIZE_Y) + 1), max(1, cur_ty - 10), min(world.maxy, cur_ty + 10))
	var/list/scan_turfs = block(min_tx, min_ty, z, max_tx, max_ty, z)
	var/is_living_am = isliving(AM)
	var/mob/living/L_am = is_living_am ? AM : null
	var/mob/M_am = ismob(AM) ? AM : null
	var/has_overlap = FALSE
	var/push_pos_x = 0
	var/push_neg_x = 0
	var/push_pos_y = 0
	var/push_neg_y = 0

	for(var/turf/T as anything in scan_turfs)
		if(T != cur_turf)
			var/tx1 = (T.x - 1) * ICON_SIZE_X - 16
			var/ty1 = (T.y - 1) * ICON_SIZE_Y - 16
			var/tx2 = tx1 + ICON_SIZE_X
			var/ty2 = ty1 + ICON_SIZE_Y
			if(box[1] < tx2 && box[3] > tx1 && box[2] < ty2 && box[4] > ty1)
				if(!T.CanPass(AM, get_dir(T, cur_turf)))
					has_overlap = TRUE
					var/d_left = box[3] - tx1
					var/d_right = tx2 - box[1]
					var/d_down = box[4] - ty1
					var/d_up = ty2 - box[2]
					var/m = min(d_left, d_right, d_down, d_up)
					if(m == d_left)
						push_neg_x = max(push_neg_x, d_left)
					else if(m == d_right)
						push_pos_x = max(push_pos_x, d_right)
					else if(m == d_down)
						push_neg_y = max(push_neg_y, d_down)
					else
						push_pos_y = max(push_pos_y, d_up)
		for(var/atom/movable/M as anything in T.contents)
			if(M == AM || QDELETED(M))
				continue
			if(!M.density && !(M.flags_1 & ON_BORDER_1) && !dmrun_is_nondense_blocker(M))
				continue
			if(AM.buckled_mobs && (M in AM.buckled_mobs))
				continue
			if(M_am && M == M_am.buckled)
				continue
			if(is_living_am && isliving(M))
				var/mob/living/L_other = M
				if(L_am.move_intent != MOVE_INTENT_WALK && !L_other.buckled && !L_other.has_buckled_mobs() && L_am.can_mobswap_with(L_other))
					continue
			var/list/m_boxes = dmrun_pixel_boxes(M)
			if(!m_boxes)
				continue
			var/any_ov = FALSE
			for(var/list/obox as anything in m_boxes)
				if(box[1] < obox[3] && box[3] > obox[1] && box[2] < obox[4] && box[4] > obox[2])
					any_ov = TRUE
					break
			if(!any_ov)
				continue
			var/is_border = dmrun_is_directional_border(M)
			var/check_dir = is_border ? M.dir : get_dir(M, AM)
			if(M.CanPass(AM, check_dir))
				continue
			for(var/list/obox as anything in m_boxes)
				if(!(box[1] < obox[3] && box[3] > obox[1] && box[2] < obox[4] && box[4] > obox[2]))
					continue
				has_overlap = TRUE
				if(fragile_out && (istype(M, /obj/structure/window) || istype(M, /obj/structure/grille) || istype(M, /obj/structure/table/wood)))
					fragile_out |= M
				var/d_left = box[3] - obox[1]
				var/d_right = obox[3] - box[1]
				var/d_down = box[4] - obox[2]
				var/d_up = obox[4] - box[2]
				var/m = min(d_left, d_right, d_down, d_up)
				if(m == d_left)
					push_neg_x = max(push_neg_x, d_left)
				else if(m == d_right)
					push_pos_x = max(push_pos_x, d_right)
				else if(m == d_down)
					push_neg_y = max(push_neg_y, d_down)
				else
					push_pos_y = max(push_pos_y, d_up)

	var/list/oversized = dmrun_get_oversized_atoms(z, min_tx, min_ty, max_tx, max_ty, 1)
	if(length(oversized))
		for(var/atom/movable/OM as anything in oversized)
			if(OM == AM || QDELETED(OM) || !isturf(OM.loc) || OM.z != z)
				continue
			if(OM.x >= min_tx && OM.x <= max_tx && OM.y >= min_ty && OM.y <= max_ty)
				continue
			if(!OM.density && !(OM.flags_1 & ON_BORDER_1) && !dmrun_is_nondense_blocker(OM))
				continue
			if(AM.buckled_mobs && (OM in AM.buckled_mobs))
				continue
			if(M_am && OM == M_am.buckled)
				continue
			if(is_living_am && isliving(OM))
				var/mob/living/L_other_om = OM
				if(L_am.move_intent != MOVE_INTENT_WALK && !L_other_om.buckled && !L_other_om.has_buckled_mobs() && L_am.can_mobswap_with(L_other_om))
					continue
			var/list/om_boxes = dmrun_pixel_boxes(OM)
			if(!om_boxes)
				continue
			var/om_ov = FALSE
			for(var/list/obox as anything in om_boxes)
				if(box[1] < obox[3] && box[3] > obox[1] && box[2] < obox[4] && box[4] > obox[2])
					om_ov = TRUE
					break
			if(!om_ov)
				continue
			var/om_is_border = dmrun_is_directional_border(OM)
			var/om_check_dir = om_is_border ? OM.dir : get_dir(OM, AM)
			if(OM.CanPass(AM, om_check_dir))
				continue
			for(var/list/obox as anything in om_boxes)
				if(!(box[1] < obox[3] && box[3] > obox[1] && box[2] < obox[4] && box[4] > obox[2]))
					continue
				has_overlap = TRUE
				if(fragile_out && (istype(OM, /obj/structure/window) || istype(OM, /obj/structure/grille) || istype(OM, /obj/structure/table/wood)))
					fragile_out |= OM
				var/d_left = box[3] - obox[1]
				var/d_right = obox[3] - box[1]
				var/d_down = box[4] - obox[2]
				var/d_up = obox[4] - box[2]
				var/m = min(d_left, d_right, d_down, d_up)
				if(m == d_left)
					push_neg_x = max(push_neg_x, d_left)
				else if(m == d_right)
					push_pos_x = max(push_pos_x, d_right)
				else if(m == d_down)
					push_neg_y = max(push_neg_y, d_down)
				else
					push_pos_y = max(push_pos_y, d_up)

	return list(has_overlap, push_pos_x - push_neg_x, push_pos_y - push_neg_y, (box[3] - box[1]) * 0.5, (box[4] - box[2]) * 0.5)

/// Depenetrates AM out of overlapping walls/obstacles after in-place scaling or rotation.
/// Iteratively pushes AM into valid free space (never across solid walls). Optionally crushes blocking fragile
/// obstacles (windows, grilles, wooden tables) if allow_crush is TRUE, or returns FALSE if still embedded when revert_on_fail is TRUE.
/proc/dmrun_resolve_growth_overlap(atom/movable/AM, allow_crush = FALSE, revert_on_fail = FALSE)
	if(!AM || QDELETED(AM) || !isturf(AM.loc) || !dmrun_cell_movement_enabled())
		return TRUE
	if(isobserver(AM) || (AM.movement_type & PHASING) || AM.anchored || AM.throwing || AM.currently_z_moving)
		return TRUE
	if(AM.bound_x < 0 || AM.bound_y < 0 || AM.bound_x + AM.bound_width > ICON_SIZE_X || AM.bound_y + AM.bound_height > ICON_SIZE_Y)
		return TRUE
	if(isliving(AM))
		var/mob/living/L_am = AM
		if(L_am.incorporeal_move || L_am.buckled)
			return TRUE
	else if(ismob(AM))
		var/mob/M_am = AM
		if(M_am.buckled)
			return TRUE
	var/start_cx = dmrun_pixel_x(AM)
	var/start_cy = dmrun_pixel_y(AM)
	var/start_z = AM.z
	if(isnull(start_cx) || isnull(start_cy) || !start_z)
		return TRUE
	var/cand_cx = start_cx
	var/cand_cy = start_cy
	var/max_x_px = (world.maxx - 1) * ICON_SIZE_X + 15
	var/max_y_px = (world.maxy - 1) * ICON_SIZE_Y + 15

	for(var/iter in 1 to 6)
		var/list/probe = dmrun_growth_probe_overlaps(AM, cand_cx, cand_cy, start_z)
		if(!probe[1])
			break
		var/pdx = probe[2] > 0 ? ceil(probe[2]) : (probe[2] < 0 ? -ceil(-probe[2]) : 0)
		var/pdy = probe[3] > 0 ? ceil(probe[3]) : (probe[3] < 0 ? -ceil(-probe[3]) : 0)
		if(!pdx && !pdy)
			break
		var/max_step = max(16, round((probe[4] + probe[5]) * 0.5, 1))
		var/max_total = clamp(round(probe[4] + probe[5] + 16, 1), 16, 192)
		var/next_cx = clamp(cand_cx + clamp(pdx, -max_step, max_step), max(-16, start_cx - max_total), min(max_x_px, start_cx + max_total))
		var/next_cy = clamp(cand_cy + clamp(pdy, -max_step, max_step), max(-16, start_cy - max_total), min(max_y_px, start_cy + max_total))
		if(next_cx == cand_cx && next_cy == cand_cy)
			break
		if(dmrun_growth_path_clear(AM, cand_cx, cand_cy, next_cx, next_cy, start_z))
			cand_cx = next_cx
			cand_cy = next_cy
		else if(next_cx != cand_cx && dmrun_growth_path_clear(AM, cand_cx, cand_cy, next_cx, cand_cy, start_z))
			cand_cx = next_cx
		else if(next_cy != cand_cy && dmrun_growth_path_clear(AM, cand_cx, cand_cy, cand_cx, next_cy, start_z))
			cand_cy = next_cy
		else
			break

	var/list/fragile_list = allow_crush ? list() : null
	var/list/final_probe = dmrun_growth_probe_overlaps(AM, cand_cx, cand_cy, start_z, fragile_list)
	var/still_embedded = final_probe[1]

	if(still_embedded && allow_crush && length(fragile_list))
		for(var/obj/O as anything in fragile_list)
			if(!QDELETED(O) && O.uses_integrity && O.get_integrity() > 0 && !(O.resistance_flags & INDESTRUCTIBLE))
				O.take_damage(max(O.max_integrity, O.get_integrity()), BRUTE, "", TRUE)
		if(QDELETED(AM) || !isturf(AM.loc) || AM.z != start_z)
			return TRUE
		for(var/iter2 in 1 to 2)
			var/list/probe2 = dmrun_growth_probe_overlaps(AM, cand_cx, cand_cy, start_z)
			if(!probe2[1])
				break
			var/pdx2 = probe2[2] > 0 ? ceil(probe2[2]) : (probe2[2] < 0 ? -ceil(-probe2[2]) : 0)
			var/pdy2 = probe2[3] > 0 ? ceil(probe2[3]) : (probe2[3] < 0 ? -ceil(-probe2[3]) : 0)
			if(!pdx2 && !pdy2)
				break
			var/max_step2 = max(16, round((probe2[4] + probe2[5]) * 0.5, 1))
			var/max_total2 = clamp(round(probe2[4] + probe2[5] + 16, 1), 16, 192)
			var/next_cx2 = clamp(cand_cx + clamp(pdx2, -max_step2, max_step2), max(-16, start_cx - max_total2), min(max_x_px, start_cx + max_total2))
			var/next_cy2 = clamp(cand_cy + clamp(pdy2, -max_step2, max_step2), max(-16, start_cy - max_total2), min(max_y_px, start_cy + max_total2))
			if(next_cx2 == cand_cx && next_cy2 == cand_cy)
				break
			if(dmrun_growth_path_clear(AM, cand_cx, cand_cy, next_cx2, next_cy2, start_z))
				cand_cx = next_cx2
				cand_cy = next_cy2
			else if(next_cx2 != cand_cx && dmrun_growth_path_clear(AM, cand_cx, cand_cy, next_cx2, cand_cy, start_z))
				cand_cx = next_cx2
			else if(next_cy2 != cand_cy && dmrun_growth_path_clear(AM, cand_cx, cand_cy, cand_cx, next_cy2, start_z))
				cand_cy = next_cy2
			else
				break
		final_probe = dmrun_growth_probe_overlaps(AM, cand_cx, cand_cy, start_z)
		still_embedded = final_probe[1]

	if(still_embedded && revert_on_fail)
		return FALSE

	if((cand_cx != start_cx || cand_cy != start_cy) && !QDELETED(AM) && isturf(AM.loc) && AM.z == start_z)
		var/ntx = clamp(floor((cand_cx + 16) / ICON_SIZE_X) + 1, 1, world.maxx)
		var/nty = clamp(floor((cand_cy + 16) / ICON_SIZE_Y) + 1, 1, world.maxy)
		var/turf/dest_turf = locate(ntx, nty, start_z)
		if(dest_turf && !dest_turf.density && dest_turf.CanPass(AM, get_dir(dest_turf, AM.loc)))
			var/nsx = clamp(round(cand_cx - (ntx - 1) * ICON_SIZE_X, 1), -16, 15)
			var/nsy = clamp(round(cand_cy - (nty - 1) * ICON_SIZE_Y, 1), -16, 15)
			if(dest_turf != AM.loc)
				AM.forceMove(dest_turf)
			if(!QDELETED(AM) && AM.loc == dest_turf)
				dmrun_set_cell_step(AM, nsx, nsy)
				AM.dmrun_sync_attachments()

	return TRUE
#endif
