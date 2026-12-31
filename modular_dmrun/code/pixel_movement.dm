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
		dmrun_sync_attachments()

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
		dmrun_sync_rider_step(src, buckled.step_x, buckled.step_y)
	else if(!isturf(loc) && (step_x || step_y))
		dmrun_set_cell_step(src, 0, 0)
		dmrun_sync_orbiters()

/mob/living/carbon/human/on_lying_down(new_lying_angle)
	. = ..()
	if(isturf(loc) && dmrun_cell_movement_enabled())
		dmrun_resolve_growth_overlap(src, FALSE, FALSE, max(6, round(dmrun_mob_scale(src) * 6, 1)))

/mob/living/carbon/human/on_standing_up()
	. = ..()
	if(isturf(loc) && dmrun_cell_movement_enabled())
		dmrun_resolve_growth_overlap(src, FALSE, FALSE, max(6, round(dmrun_mob_scale(src) * 6, 1)))

/mob/living/carbon/human/set_lying_angle(new_lying)
	. = ..()
	if(!isnull(.) && isturf(loc) && dmrun_cell_movement_enabled())
		dmrun_resolve_growth_overlap(src, FALSE, FALSE, max(6, round(dmrun_mob_scale(src) * 6, 1)))

/mob/living/carbon/human/set_stat(new_stat)
	return ..()

/proc/dmrun_cell_movement_enabled()
	return CONFIG_GET(flag/dmrun_pixel_movement) && dmrun_pixel_movement_enabled()

/atom/movable/proc/dmrun_can_pixel_move()
	return isturf(loc) && !anchored && !throwing && !currently_z_moving && bound_x >= 0 && bound_y >= 0 && bound_x + bound_width <= ICON_SIZE_X && bound_y + bound_height <= ICON_SIZE_Y

/mob/living/dmrun_can_pixel_move()
	return ..() && !remote_control && !incorporeal_move && !buckled

/// Synchronizes pixel sub-tile offsets (step_x/step_y) of all orbiters anchored to this movable.
/atom/movable/proc/dmrun_sync_orbiters()
	if(orbiters && !QDELETED(orbiters))
		orbiters.dmrun_sync_all_orbit_steps()

/// Updates a rider's sub-tile cell step and emits COMSIG_DMRUN_PIXEL_STEP when the offset actually changes.
/proc/dmrun_sync_rider_step(atom/movable/rider, target_sx, target_sy)
	if(QDELETED(rider))
		return FALSE
	var/old_sx = rider.step_x
	var/old_sy = rider.step_y
	if(!dmrun_set_cell_step(rider, target_sx, target_sy))
		return FALSE
	if(!QDELETED(rider))
		rider.dmrun_sync_orbiters()
	if(!QDELETED(rider) && isturf(rider.loc) && (rider.step_x != old_sx || rider.step_y != old_sy) && LAZYACCESS(rider._listen_lookup, COMSIG_DMRUN_PIXEL_STEP))
		SEND_SIGNAL(rider, COMSIG_DMRUN_PIXEL_STEP, old_sx, old_sy, rider.step_x, rider.step_y)
	return TRUE

/// Synchronizes pixel offsets of attached movables (buckled riders, orbiters, trailers, etc.) sharing this atom's turf.
/atom/movable/proc/dmrun_sync_attachments()
	if(length(buckled_mobs))
		var/list/riders = length(buckled_mobs) > 1 ? buckled_mobs.Copy() : buckled_mobs
		for(var/mob/rider as anything in riders)
			if(QDELETED(rider) || rider.loc != loc)
				continue
			dmrun_sync_rider_step(rider, step_x, step_y)
			if(QDELETED(src))
				return
	dmrun_sync_orbiters()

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
	Move(destination, direction, glide_size, update_direction)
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

/atom/movable/proc/dmrun_apply_cell_step(offset_x, offset_y, update_direction = TRUE, mc_ox = null, mc_oy = null, mc_rad = null, mc_over = FALSE)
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
		mc_rad = null
	if(update_direction)
		dmrun_face_step(direction)
	// Intra-tile storage reachability check with +12px hysteresis (prevents closing on small reach-edge wiggles).
	if(ismob(src))
		var/mob/M = src
		var/datum/storage/active_st = M.active_storage
		if(active_st)
			var/atom/storage_parent = active_st.parent
			var/direct_ok = FALSE
			if(storage_parent)
				if(storage_parent == M || storage_parent == M.loc || storage_parent.loc == M)
					direct_ok = TRUE
				else if(isliving(M))
					var/atom/st_cur = storage_parent.loc
					var/st_hops = 0
					while(st_cur && !isturf(st_cur) && !isarea(st_cur) && st_hops < 8)
						if(st_cur == M)
							direct_ok = TRUE
							break
						st_cur = st_cur.loc
						st_hops++
			if(!direct_ok)
				var/keep_open = istype(storage_parent) && (isturf(storage_parent) || isturf(storage_parent.loc)) \
					&& dmrun_in_pixel_reach(M, storage_parent, dmrun_reach_px(M) + 12, storage_parent, M)
				if(!keep_open && !active_st.can_be_reached_by(M))
					active_st.hide_contents(M)
	if(length(atom_storage?.is_using))
		var/atom/my_st_parent = atom_storage.parent
		for(var/mob/viewer as anything in atom_storage.can_see_contents())
			var/viewer_direct = FALSE
			if(my_st_parent)
				if(my_st_parent == viewer || my_st_parent == viewer.loc || my_st_parent.loc == viewer)
					viewer_direct = TRUE
				else if(isliving(viewer))
					var/atom/vst_cur = my_st_parent.loc
					var/vst_hops = 0
					while(vst_cur && !isturf(vst_cur) && !isarea(vst_cur) && vst_hops < 8)
						if(vst_cur == viewer)
							viewer_direct = TRUE
							break
						vst_cur = vst_cur.loc
						vst_hops++
			if(!viewer_direct && !dmrun_in_pixel_reach(viewer, src, dmrun_reach_px(viewer) + 12, src, viewer) && !atom_storage.can_be_reached_by(viewer))
				atom_storage.hide_contents(viewer)
	// Localized & cross-turf scaled floor hazard probe (exact transformed sprite pixels).
	if(!isobserver(src) && isturf(T) && loc == T)
		var/old_cx = (T.x - 1) * ICON_SIZE_X + old_step_x
		var/old_cy = (T.y - 1) * ICON_SIZE_Y + old_step_y
		dmrun_probe_hazards(old_cx, old_cy, T, mc_ox, mc_oy, mc_rad, mc_over)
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
	else
		dmrun_dispatch_generic_floor_trigger(hazard, hazard_turf, old_turf)

/// Safely invokes registered COMSIG_ATOM_ENTERED handler(s) owned by a generic floor trigger on hazard_turf
/// without broadcasting to unrelated turf listeners and with a per-pair re-entry guard.
/atom/movable/proc/dmrun_dispatch_generic_floor_trigger(atom/movable/hazard, turf/hazard_turf, turf/old_turf)
	if(QDELETED(src) || QDELETED(hazard) || !isturf(hazard_turf) || hazard.loc != hazard_turf)
		return
	if(!dmrun_is_generic_floor_trigger(hazard))
		return
	if(!dmrun_icon_cache)
		dmrun_icon_cache = list()
	var/list/guard = dmrun_icon_cache["__dmrun_hazard_guard"]
	if(!islist(guard))
		guard = list()
		dmrun_icon_cache["__dmrun_hazard_guard"] = guard
	var/gkey = "[REF(src)]|[REF(hazard)]"
	if(guard[gkey] == world.time)
		return
	var/list/queued
	var/list/am_sigs = LAZYACCESS(hazard._signal_procs, hazard_turf)
	if(am_sigs && am_sigs[COMSIG_ATOM_ENTERED] && !am_sigs[COMSIG_ATOM_EXITED])
		queued = list(hazard, am_sigs[COMSIG_ATOM_ENTERED])
	if(length(hazard._datum_components))
		var/listeners = LAZYACCESS(hazard_turf._listen_lookup, COMSIG_ATOM_ENTERED)
		if(listeners)
			if(!islist(listeners))
				if(istype(listeners, /datum/component))
					var/datum/component/C = listeners
					if(dmrun_is_generic_trigger_component(C, hazard))
						var/list/c_sigs = LAZYACCESS(C._signal_procs, hazard_turf)
						if(c_sigs && c_sigs[COMSIG_ATOM_ENTERED] && !c_sigs[COMSIG_ATOM_EXITED])
							if(!queued)
								queued = list()
							queued.Add(C, c_sigs[COMSIG_ATOM_ENTERED])
			else
				for(var/datum/L as anything in listeners)
					if(!istype(L, /datum/component))
						continue
					var/datum/component/C = L
					if(!dmrun_is_generic_trigger_component(C, hazard))
						continue
					var/list/c_sigs = LAZYACCESS(C._signal_procs, hazard_turf)
					if(c_sigs && c_sigs[COMSIG_ATOM_ENTERED] && !c_sigs[COMSIG_ATOM_EXITED])
						if(!queued)
							queued = list()
						queued.Add(C, c_sigs[COMSIG_ATOM_ENTERED])
	if(!length(queued))
		return
	if(length(guard) >= 512)
		guard.Cut()
	guard[gkey] = world.time
	for(var/i in 1 to length(queued) step 2)
		var/datum/target_datum = queued[i]
		var/target_proc = queued[i + 1]
		if(QDELETED(src) || QDELETED(hazard) || QDELETED(target_datum))
			break
		call(target_datum, target_proc)(hazard_turf, src, old_turf, null)
	guard -= gkey

/// Probes same-turf intra-tile hazards, adjacent 3x3 seam-crossing hazards, and globally tracked oversized scaled hazards.
/atom/movable/proc/dmrun_probe_hazards(old_cx, old_cy, turf/old_turf, mc_ox = null, mc_oy = null, mc_rad = null, mc_over = FALSE)
	if(isobserver(src) || QDELETED(src) || !isturf(loc))
		return
	var/turf/T = loc
	var/crossed_turf = (old_turf != T)
	var/cur_cx = (T.x - 1) * ICON_SIZE_X + step_x
	var/cur_cy = (T.y - 1) * ICON_SIZE_Y + step_y
	var/list/radius_tc = dmrun_hazard_radius_tc || dmrun_get_hazard_radius_typecache()
	var/mob/living/L_self = isliving(src) ? src : null
	var/can_use_mc_nav = (!isnull(mc_rad) && L_self)
	var/can_use_mc_hbox = (can_use_mc_nav && L_self.body_position != LYING_DOWN && !L_self.lying_angle)
	var/list/prev_hbox = null
	var/list/cur_hbox = null
	var/cur_nx1 = 0
	var/cur_ny1 = 0
	var/cur_nx2 = 0
	var/cur_ny2 = 0
	var/hbox_inset = 0
	var/mover_span
	var/src_oversized
	if(can_use_mc_hbox)
		cur_nx1 = floor(cur_cx + mc_ox - mc_rad)
		cur_ny1 = floor(cur_cy + mc_oy - mc_rad)
		cur_nx2 = ceil(cur_cx + mc_ox + mc_rad)
		cur_ny2 = ceil(cur_cy + mc_oy + mc_rad)
		var/nw = cur_nx2 - cur_nx1
		var/nh = cur_ny2 - cur_ny1
		hbox_inset = (nw >= 14 && nh >= 14) ? 1 : 0
		mover_span = max(nw - 2 * hbox_inset, nh - 2 * hbox_inset) * 0.5
		src_oversized = !!mc_over
	else
		cur_hbox = dmrun_mover_hazard_box(src, cur_cx, cur_cy)
		if(!cur_hbox)
			return
		mover_span = max(cur_hbox[3] - cur_hbox[1], cur_hbox[4] - cur_hbox[2]) * 0.5
		src_oversized = !isnull(mc_rad) ? !!mc_over : dmrun_is_oversized_transform(src)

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
	// Read-only pre-scan avoids T.contents.Copy() and box allocations when no living mob, portal, or hazard is on T.
	var/list/ignore_tc = null
	if(!crossed_turf && length(T.contents) > 1)
		var/list/same_candidates
		for(var/atom/movable/cand as anything in T.contents)
			if(cand == src)
				continue
			if(isliving(cand))
				LAZYADD(same_candidates, cand)
				continue
			var/list/cdc = cand._datum_components
			if(!radius_tc[cand.type] && !(cdc && (cdc[/datum/component/caltrop] || cdc[/datum/component/slippery])))
				continue
			LAZYADD(same_candidates, cand)
		// Discover generic floor triggers directly from T._listen_lookup[COMSIG_ATOM_ENTERED]
		// in O(|listeners|) instead of scanning every benign item in T.contents.
		var/t_listeners = LAZYACCESS(T._listen_lookup, COMSIG_ATOM_ENTERED)
		if(t_listeners)
			ignore_tc = dmrun_icon_cache?["__dmrun_hazard_ignore_tc"]
			if(!islist(ignore_tc) || dmrun_icon_cache["__dmrun_collider_ver"] != DMRUN_COLLIDER_CACHE_VER)
				ignore_tc = dmrun_get_hazard_ignore_typecache()
			if(!islist(t_listeners))
				var/datum/L_one = t_listeners
				var/atom/movable/g_cand = null
				if(istype(L_one, /datum/component))
					var/datum/component/C_one = L_one
					if(ismovable(C_one.parent))
						var/atom/movable/cp = C_one.parent
						if(cp != src && !QDELETED(cp) && cp.loc == T && !cp.density && !isliving(cp) && !radius_tc[cp.type] && !ignore_tc[cp.type] && !(cp.flags_1 & ON_BORDER_1) && cp.invisibility <= SEE_INVISIBLE_LIVING && dmrun_is_generic_trigger_component(C_one, cp))
							var/list/cs = LAZYACCESS(C_one._signal_procs, T)
							if(cs && cs[COMSIG_ATOM_ENTERED] && !cs[COMSIG_ATOM_EXITED])
								g_cand = cp
				else if(ismovable(L_one))
					var/atom/movable/am_one = L_one
					if(am_one != src && !QDELETED(am_one) && am_one.loc == T && !am_one.density && !isliving(am_one) && !radius_tc[am_one.type] && !ignore_tc[am_one.type] && !(am_one.flags_1 & ON_BORDER_1) && am_one.invisibility <= SEE_INVISIBLE_LIVING)
						var/list/asigs = LAZYACCESS(am_one._signal_procs, T)
						if(asigs && asigs[COMSIG_ATOM_ENTERED] && !asigs[COMSIG_ATOM_EXITED])
							g_cand = am_one
				if(g_cand)
					var/is_abs = FALSE
					if(isitem(g_cand))
						var/obj/item/I_chk = g_cand
						is_abs = !!(I_chk.item_flags & ABSTRACT)
					var/list/gdc = g_cand._datum_components
					if(!is_abs && !(gdc && (gdc[/datum/component/caltrop] || gdc[/datum/component/slippery])))
						LAZYOR(same_candidates, g_cand)
			else
				for(var/datum/L_cur as anything in t_listeners)
					var/atom/movable/g_cand = null
					if(istype(L_cur, /datum/component))
						var/datum/component/C_cur = L_cur
						if(ismovable(C_cur.parent))
							var/atom/movable/cp = C_cur.parent
							if(cp != src && !QDELETED(cp) && cp.loc == T && !cp.density && !isliving(cp) && !radius_tc[cp.type] && !ignore_tc[cp.type] && !(cp.flags_1 & ON_BORDER_1) && cp.invisibility <= SEE_INVISIBLE_LIVING && dmrun_is_generic_trigger_component(C_cur, cp))
								var/list/cs = LAZYACCESS(C_cur._signal_procs, T)
								if(cs && cs[COMSIG_ATOM_ENTERED] && !cs[COMSIG_ATOM_EXITED])
									g_cand = cp
					else if(ismovable(L_cur))
						var/atom/movable/am_cur = L_cur
						if(am_cur != src && !QDELETED(am_cur) && am_cur.loc == T && !am_cur.density && !isliving(am_cur) && !radius_tc[am_cur.type] && !ignore_tc[am_cur.type] && !(am_cur.flags_1 & ON_BORDER_1) && am_cur.invisibility <= SEE_INVISIBLE_LIVING)
							var/list/asigs = LAZYACCESS(am_cur._signal_procs, T)
							if(asigs && asigs[COMSIG_ATOM_ENTERED] && !asigs[COMSIG_ATOM_EXITED])
								g_cand = am_cur
					if(g_cand)
						var/is_abs = FALSE
						if(isitem(g_cand))
							var/obj/item/I_chk = g_cand
							is_abs = !!(I_chk.item_flags & ABSTRACT)
						var/list/gdc = g_cand._datum_components
						if(!is_abs && !(gdc && (gdc[/datum/component/caltrop] || gdc[/datum/component/slippery])))
							LAZYOR(same_candidates, g_cand)
		if(length(same_candidates))
			var/list/prev_box = null
			var/list/cur_box = null
			var/newly_touched_mob = FALSE
			for(var/atom/movable/hazard as anything in same_candidates)
				if(QDELETED(hazard) || hazard.loc != T)
					continue
				if(isliving(hazard))
					if(!cur_box)
						if(can_use_mc_nav)
							prev_box = list(floor(old_cx + mc_ox - mc_rad), floor(old_cy + mc_oy - mc_rad), ceil(old_cx + mc_ox + mc_rad), ceil(old_cy + mc_oy + mc_rad))
							cur_box = can_use_mc_hbox ? list(cur_nx1, cur_ny1, cur_nx2, cur_ny2) : list(floor(cur_cx + mc_ox - mc_rad), floor(cur_cy + mc_oy - mc_rad), ceil(cur_cx + mc_ox + mc_rad), ceil(cur_cy + mc_oy + mc_rad))
						else
							prev_box = dmrun_nav_box(src, old_cx, old_cy)
							cur_box = dmrun_nav_box(src, cur_cx, cur_cy)
					if(prev_box && cur_box)
						var/list/hbox = dmrun_nav_box(hazard)
						if(hbox && dmrun_boxes_overlap(cur_box, hbox) && !dmrun_boxes_overlap(prev_box, hbox))
							newly_touched_mob = TRUE
				else if(istype(hazard, /obj/effect/portal))
					if(!cur_hbox)
						cur_hbox = list(cur_nx1 + hbox_inset, cur_ny1 + hbox_inset, cur_nx2 - hbox_inset, cur_ny2 - hbox_inset)
					if(dmrun_box_hits_hazard(cur_hbox, hazard, 10))
						if(!prev_hbox)
							if(can_use_mc_hbox)
								var/pnx1 = floor(old_cx + mc_ox - mc_rad)
								var/pny1 = floor(old_cy + mc_oy - mc_rad)
								var/pnx2 = ceil(old_cx + mc_ox + mc_rad)
								var/pny2 = ceil(old_cy + mc_oy + mc_rad)
								var/pinset = ((pnx2 - pnx1) >= 14 && (pny2 - pny1) >= 14) ? 1 : 0
								prev_hbox = list(pnx1 + pinset, pny1 + pinset, pnx2 - pinset, pny2 - pinset)
							else
								prev_hbox = dmrun_mover_hazard_box(src, old_cx, old_cy)
								if(!prev_hbox)
									return
						if(!dmrun_box_hits_hazard(prev_hbox, hazard, 10))
							dmrun_trigger_cross_turf_hazard(hazard, T)
							if(QDELETED(src) || loc != T)
								return
							newly_touched_mob = TRUE
				else
					var/hazard_radius = dmrun_hazard_radius(hazard)
					if(hazard_radius > 0)
						if(!cur_hbox)
							cur_hbox = list(cur_nx1 + hbox_inset, cur_ny1 + hbox_inset, cur_nx2 - hbox_inset, cur_ny2 - hbox_inset)
						if(dmrun_box_hits_hazard(cur_hbox, hazard, hazard_radius))
							if(!prev_hbox)
								if(can_use_mc_hbox)
									var/pnx1 = floor(old_cx + mc_ox - mc_rad)
									var/pny1 = floor(old_cy + mc_oy - mc_rad)
									var/pnx2 = ceil(old_cx + mc_ox + mc_rad)
									var/pny2 = ceil(old_cy + mc_oy + mc_rad)
									var/pinset = ((pnx2 - pnx1) >= 14 && (pny2 - pny1) >= 14) ? 1 : 0
									prev_hbox = list(pnx1 + pinset, pny1 + pinset, pnx2 - pinset, pny2 - pinset)
								else
									prev_hbox = dmrun_mover_hazard_box(src, old_cx, old_cy)
									if(!prev_hbox)
										return
							if(!dmrun_box_hits_hazard(prev_hbox, hazard, hazard_radius))
								dmrun_trigger_cross_turf_hazard(hazard, T)
								if(QDELETED(src) || loc != T)
									return
			if(newly_touched_mob)
				SEND_SIGNAL(T, COMSIG_ATOM_ENTERED, src, T, null)
				if(QDELETED(src) || loc != T)
					return

	// 2. Adjacent cross-turf hazards (oversized/shifted hazards and oversized movers; 1x floor hazards never leak across turf boundaries).
	var/list/checked_refs
	var/adj_rad = 1
	var/mover_normal = (mover_span <= 16 && !src_oversized)
	if(!mover_normal)
		adj_rad = clamp(ceil(mover_span / ICON_SIZE_ALL), 1, 6)
	var/list/adj_turfs = block(
		max(1, T.x - adj_rad), max(1, T.y - adj_rad), T.z,
		min(world.maxx, T.x + adj_rad), min(world.maxy, T.y + adj_rad), T.z,
	)
	for(var/turf/AT as anything in adj_turfs)
		if(AT == T || !length(AT.contents))
			continue
		var/list/at_candidates = null
		for(var/atom/movable/cand as anything in AT.contents)
			if(cand == src)
				continue
			// Fast-path hazards only (O(1) typecache + component keys); generic triggers are discovered below via AT._listen_lookup.
			var/list/hdc = cand._datum_components
			if(!radius_tc[cand.type] && !(hdc && (hdc[/datum/component/caltrop] || hdc[/datum/component/slippery])))
				continue
			LAZYADD(at_candidates, cand)
		var/at_listeners = LAZYACCESS(AT._listen_lookup, COMSIG_ATOM_ENTERED)
		if(at_listeners)
			if(!ignore_tc)
				ignore_tc = dmrun_icon_cache?["__dmrun_hazard_ignore_tc"]
				if(!islist(ignore_tc) || dmrun_icon_cache["__dmrun_collider_ver"] != DMRUN_COLLIDER_CACHE_VER)
					ignore_tc = dmrun_get_hazard_ignore_typecache()
			if(!islist(at_listeners))
				var/datum/AL_one = at_listeners
				var/atom/movable/ag_cand = null
				if(istype(AL_one, /datum/component))
					var/datum/component/AC_one = AL_one
					if(ismovable(AC_one.parent))
						var/atom/movable/acp = AC_one.parent
						if(acp != src && !QDELETED(acp) && acp.loc == AT && !acp.density && !isliving(acp) && !radius_tc[acp.type] && !ignore_tc[acp.type] && !(acp.flags_1 & ON_BORDER_1) && acp.invisibility <= SEE_INVISIBLE_LIVING && dmrun_is_generic_trigger_component(AC_one, acp))
							var/list/acs = LAZYACCESS(AC_one._signal_procs, AT)
							if(acs && acs[COMSIG_ATOM_ENTERED] && !acs[COMSIG_ATOM_EXITED])
								ag_cand = acp
				else if(ismovable(AL_one))
					var/atom/movable/aam_one = AL_one
					if(aam_one != src && !QDELETED(aam_one) && aam_one.loc == AT && !aam_one.density && !isliving(aam_one) && !radius_tc[aam_one.type] && !ignore_tc[aam_one.type] && !(aam_one.flags_1 & ON_BORDER_1) && aam_one.invisibility <= SEE_INVISIBLE_LIVING)
						var/list/aasigs = LAZYACCESS(aam_one._signal_procs, AT)
						if(aasigs && aasigs[COMSIG_ATOM_ENTERED] && !aasigs[COMSIG_ATOM_EXITED])
							ag_cand = aam_one
				if(ag_cand)
					var/ais_abs = FALSE
					if(isitem(ag_cand))
						var/obj/item/AI_chk = ag_cand
						ais_abs = !!(AI_chk.item_flags & ABSTRACT)
					var/list/agdc = ag_cand._datum_components
					if(!ais_abs && !(agdc && (agdc[/datum/component/caltrop] || agdc[/datum/component/slippery])))
						LAZYOR(at_candidates, ag_cand)
			else
				for(var/datum/AL_cur as anything in at_listeners)
					var/atom/movable/ag_cand = null
					if(istype(AL_cur, /datum/component))
						var/datum/component/AC_cur = AL_cur
						if(ismovable(AC_cur.parent))
							var/atom/movable/acp = AC_cur.parent
							if(acp != src && !QDELETED(acp) && acp.loc == AT && !acp.density && !isliving(acp) && !radius_tc[acp.type] && !ignore_tc[acp.type] && !(acp.flags_1 & ON_BORDER_1) && acp.invisibility <= SEE_INVISIBLE_LIVING && dmrun_is_generic_trigger_component(AC_cur, acp))
								var/list/acs = LAZYACCESS(AC_cur._signal_procs, AT)
								if(acs && acs[COMSIG_ATOM_ENTERED] && !acs[COMSIG_ATOM_EXITED])
									ag_cand = acp
					else if(ismovable(AL_cur))
						var/atom/movable/aam_cur = AL_cur
						if(aam_cur != src && !QDELETED(aam_cur) && aam_cur.loc == AT && !aam_cur.density && !isliving(aam_cur) && !radius_tc[aam_cur.type] && !ignore_tc[aam_cur.type] && !(aam_cur.flags_1 & ON_BORDER_1) && aam_cur.invisibility <= SEE_INVISIBLE_LIVING)
							var/list/aasigs = LAZYACCESS(aam_cur._signal_procs, AT)
							if(aasigs && aasigs[COMSIG_ATOM_ENTERED] && !aasigs[COMSIG_ATOM_EXITED])
								ag_cand = aam_cur
					if(ag_cand)
						var/ais_abs = FALSE
						if(isitem(ag_cand))
							var/obj/item/AI_chk = ag_cand
							ais_abs = !!(AI_chk.item_flags & ABSTRACT)
						var/list/agdc = ag_cand._datum_components
						if(!ais_abs && !(agdc && (agdc[/datum/component/caltrop] || agdc[/datum/component/slippery])))
							LAZYOR(at_candidates, ag_cand)
		if(!length(at_candidates))
			continue
		for(var/atom/movable/hazard as anything in at_candidates)
			if(QDELETED(hazard) || hazard.loc != AT)
				continue
			var/hazard_radius = dmrun_hazard_radius(hazard)
			if(hazard_radius <= 0)
				continue
			var/oversized = dmrun_is_oversized_transform(hazard)
			if(oversized && !dmrun_has_native_pixel_ops() && (!dmrun_scaled_atoms || !dmrun_scaled_atoms[REF(hazard)]))
				dmrun_register_scaled_atom(hazard)
			var/hazard_extends = oversized || hazard.step_x || hazard.step_y || hazard.pixel_x || hazard.pixel_y || hazard.pixel_w || hazard.pixel_z || hazard.bound_width > ICON_SIZE_X || hazard.bound_height > ICON_SIZE_Y || istype(hazard, /obj/vehicle/sealed/car/speedwagon) || istype(hazard, /obj/energy_ball)
			if(!hazard_extends && isliving(hazard) && !ishuman(hazard))
				hazard_extends = dmrun_is_truly_oversized(hazard)
			if(!hazard_extends && mover_normal)
				if(istype(hazard, /obj/effect/mine))
					var/obj/effect/mine/mine_exit_skip = hazard
					if(mine_exit_skip.foot_on_mine && IS_WEAKREF_OF(src, mine_exit_skip.foot_on_mine))
						mine_exit_skip.on_exited(AT, src, dir)
						if(QDELETED(src) || loc != T)
							return
				continue
			if(!cur_hbox)
				cur_hbox = list(cur_nx1 + hbox_inset, cur_ny1 + hbox_inset, cur_nx2 - hbox_inset, cur_ny2 - hbox_inset)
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
				if(!dmrun_pixel_ray_clear(cur_cx, cur_cy, (AT.x - 1) * ICON_SIZE_X + hazard.step_x, (AT.y - 1) * ICON_SIZE_Y + hazard.step_y, T.z, hazard, src, LETPASSTHROW | LETPASSCLICKS))
					continue
			else if(!dmrun_turf_adj_clear(T, AT, hazard, src))
				continue
			if(!crossed_turf)
				if(!prev_hbox)
					if(can_use_mc_hbox)
						var/pnx1 = floor(old_cx + mc_ox - mc_rad)
						var/pny1 = floor(old_cy + mc_oy - mc_rad)
						var/pnx2 = ceil(old_cx + mc_ox + mc_rad)
						var/pny2 = ceil(old_cy + mc_oy + mc_rad)
						var/pinset = ((pnx2 - pnx1) >= 14 && (pny2 - pny1) >= 14) ? 1 : 0
						prev_hbox = list(pnx1 + pinset, pny1 + pinset, pnx2 - pinset, pny2 - pinset)
					else
						prev_hbox = dmrun_mover_hazard_box(src, old_cx, old_cy)
						if(!prev_hbox)
							return
				if(dmrun_box_hits_hazard(prev_hbox, hazard, hazard_radius))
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
			var/hazard_radius = oversized_atoms[hazard] || dmrun_hazard_radius(hazard)
			if(hazard_radius <= 0)
				continue
			if(!cur_hbox)
				cur_hbox = list(cur_nx1 + hbox_inset, cur_ny1 + hbox_inset, cur_nx2 - hbox_inset, cur_ny2 - hbox_inset)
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
			if(!crossed_turf)
				if(!prev_hbox)
					if(can_use_mc_hbox)
						var/pnx1 = floor(old_cx + mc_ox - mc_rad)
						var/pny1 = floor(old_cy + mc_oy - mc_rad)
						var/pnx2 = ceil(old_cx + mc_ox + mc_rad)
						var/pny2 = ceil(old_cy + mc_oy + mc_rad)
						var/pinset = ((pnx2 - pnx1) >= 14 && (pny2 - pny1) >= 14) ? 1 : 0
						prev_hbox = list(pnx1 + pinset, pny1 + pinset, pnx2 - pinset, pny2 - pinset)
					else
						prev_hbox = dmrun_mover_hazard_box(src, old_cx, old_cy)
						if(!prev_hbox)
							return
				if(dmrun_box_hits_hazard(prev_hbox, hazard, hazard_radius))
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
	return dmrun_step_pixels(delta_x, delta_y, FALSE, allow_corner_assist = TRUE)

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
	var/center_delta = (origin_coord - 1) * tile_size - cur_pos
	if(center_delta)
		dir_sign = center_delta > 0 ? 1 : -1
		return clamp(dir_sign * min(rem_mag, abs(center_delta)), -tile_size, tile_size)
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
					check_pulling(z_allowed = (z != origin.z && pulling && pulling.z == origin.z))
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

/// Returns TRUE if atom A is a stationary lethal/shocking bumper (Supermatter crystal, containment field,
/// or anchored unbroken grille) that must never fire accidental diagonal-graze Bump() callbacks.
/proc/dmrun_is_lethal_bump_hazard(atom/A)
	if(!A || QDELETED(A))
		return FALSE
	if(istype(A, /obj/machinery/power/supermatter_crystal) || A.GetComponent(/datum/component/supermatter_crystal))
		return TRUE
	if(istype(A, /obj/machinery/field/containment))
		return TRUE
	if(istype(A, /obj/structure/grille))
		var/obj/structure/grille/G = A
		return G.anchored && !G.broken
	return FALSE

/// Returns TRUE if sideways corner-nudging mover into turf T (from origin) would introduce an
/// unambiguous lethal hazard (active fire, unprotected lava, unprotected chasm/openspace, turf acid)
/// or, when check_floor_hazards is TRUE, step onto an actual damaging floor trap/mine.
/proc/dmrun_turf_unsafe_for_nudge(turf/T, turf/origin, atom/movable/mover, check_floor_hazards = TRUE)
	if(!T || !mover)
		return FALSE
	var/orig_mask = origin ? dmrun_turf_hazard_mask(origin, mover) : 0
	if(dmrun_turf_hazard_mask(T, mover) & ~orig_mask)
		return TRUE
	if(!isliving(mover) && !(mover.movement_type & FLYING))
		var/orig_drop = origin && (ischasm(origin) || islava(origin) || (isopenspaceturf(origin) && origin.zPassOut(DOWN))) && !(locate(/obj/structure/lattice/catwalk) in origin)
		if(!orig_drop && (ischasm(T) || islava(T) || (isopenspaceturf(T) && T.zPassOut(DOWN))) && !(locate(/obj/structure/lattice/catwalk) in T))
			return TRUE
	if(check_floor_hazards)
		for(var/atom/movable/AM as anything in T.contents)
			if(AM == mover || QDELETED(AM))
				continue
			if(istype(AM, /obj/effect/mine))
				var/obj/effect/mine/M_trap = AM
				if(M_trap.armed && !M_trap.triggered)
					return TRUE
				continue
			if(istype(AM, /obj/structure/trap) || istype(AM, /obj/structure/tripwire) || istype(AM, /obj/item/pressure_plate) || istype(AM, /obj/effect/anomaly/flux) || istype(AM, /obj/effect/anomaly/grav))
				return TRUE
			if(istype(AM, /obj/item/restraints/legcuffs/beartrap))
				var/obj/item/restraints/legcuffs/beartrap/BT_trap = AM
				if(BT_trap.armed)
					return TRUE
				continue
			if(istype(AM, /obj/item/assembly/mousetrap))
				var/obj/item/assembly/mousetrap/MT_trap = AM
				if(MT_trap.armed)
					return TRUE
				continue
			if(istype(AM, /obj/item/assembly_holder))
				var/obj/item/assembly_holder/AH_trap = AM
				for(var/obj/item/assembly/mousetrap/MT_in in AH_trap.assemblies)
					if(MT_in.armed)
						return TRUE
				continue
			if(AM._datum_components && AM._datum_components[/datum/component/caltrop])
				return TRUE
	return FALSE

/// Sweeps src along a single cardinal axis (axis_dx or axis_dy, |delta| <= 16) against the dynamically sized swept AABB neighborhood.
/atom/movable/proc/dmrun_sweep_axis(axis_dx, axis_dy, update_direction = TRUE, ignore_mobswap = FALSE, suppress_bump = FALSE, atom/prev_blocker = null, voluntary_guard = FALSE)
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
	var/blocker_overlap = -1

	// Observers and PHASING movables do not stop on physical obstacles.
	if(!isobserver(src) && !(movement_type & PHASING))
		// Multi-Z terminator stair ascent: exempt the downstairs wall/objects directly ahead of a valid
		// terminator stair so movers can reach ±16px and trigger origin.Exit() -> on_exit_stairs -> stair_ascend().
		var/sweep_dir = horizontal ? (positive ? EAST : WEST) : (positive ? NORTH : SOUTH)
		var/obj/structure/stairs/orig_term_stair = null
		var/turf/stair_exempt_turf = null
		var/obj/structure/stairs/cand_stair = locate(/obj/structure/stairs) in origin.contents
		if(cand_stair && cand_stair.isTerminator())
			var/turf/up_check = get_step_multiz(origin, UP)
			var/turf/up_target = get_step_multiz(origin, cand_stair.dir | UP)
			if(istype(up_check) && istype(up_target) && !up_target.density && dmrun_can_pass_fast(up_target, src, REVERSE_DIR(cand_stair.dir)) && can_z_move(UP, origin, up_check, z_move_flags = ZMOVE_ALLOW_BUCKLED) && !can_z_move(DOWN, up_target, z_move_flags = ZMOVE_FALL_FLAGS))
				orig_term_stair = cand_stair
				if(cand_stair.dir == sweep_dir)
					stair_exempt_turf = get_step(origin, sweep_dir)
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
		var/list/nondense_tc = dmrun_nondense_blocker_typecache || dmrun_get_nondense_blocker_typecache()
		var/list/bridge_cache
		if(dmrun_icon_cache && dmrun_icon_cache["__dmrun_bridge_tick"] == world.time && islist(dmrun_icon_cache["__dmrun_bridge_cache"]))
			bridge_cache = dmrun_icon_cache["__dmrun_bridge_cache"]
			if(length(bridge_cache) >= 512)
				bridge_cache.Cut()
		else
			if(!dmrun_icon_cache)
				dmrun_icon_cache = list()
			bridge_cache = list()
			dmrun_icon_cache["__dmrun_bridge_tick"] = world.time
			dmrun_icon_cache["__dmrun_bridge_cache"] = bridge_cache
		var/eps_axis = horizontal ? (positive ? min(1, axis_dx) : max(-1, axis_dx)) : (positive ? min(1, axis_dy) : max(-1, axis_dy))
		var/bcx = (cur_box[1] + cur_box[3]) * 0.5
		var/bcy = (cur_box[2] + cur_box[4]) * 0.5
		for(var/turf/T as anything in nearby_turfs)
			if(orig_term_stair && T != origin)
				if(T == stair_exempt_turf)
					continue
				var/turf/stair_behind = get_step(T, REVERSE_DIR(orig_term_stair.dir))
				if(stair_behind && stair_behind != origin)
					var/obj/structure/stairs/par_stair = locate(/obj/structure/stairs) in stair_behind.contents
					if(par_stair && par_stair.dir == orig_term_stair.dir && par_stair.isTerminator())
						var/turf/par_up = get_step_multiz(stair_behind, orig_term_stair.dir | UP)
						if(istype(par_up) && !par_up.density)
							continue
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
					if(full_sx1 < tx2 && full_sx2 > tx1 && full_sy1 < ty2 && full_sy2 > ty1 && !dmrun_can_pass_fast(T, src, get_dir(T, origin)))
						squeeze_engaged = TRUE
				if(hit_swept)
					if(!dmrun_can_pass_fast(T, src, get_dir(T, origin)))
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
							var/t_overlap = horizontal ? (min(cur_box[4], ty2) - max(cur_box[2], ty1)) : (min(cur_box[3], tx2) - max(cur_box[1], tx1))
							var/strictly_closer = positive ? (limit_t < best_t) : (limit_t > best_t)
							if(strictly_closer || (limit_t == best_t && (!blocker || (isturf(blocker) && t_overlap > blocker_overlap))))
								best_t = limit_t
								blocker = T
								blocker_is_border = FALSE
								blocker_overlap = t_overlap

			// 2. Check blocking movables in T.contents (including origin for same-turf objects & border slabs).
			for(var/atom/movable/M as anything in T.contents)
				if(M == src)
					continue
				if(!M.density && !(M.flags_1 & ON_BORDER_1) && !nondense_tc[M.type])
					continue
				if(buckled_mobs && (M in buckled_mobs))
					continue
				if(M_src && M == M_src.buckled)
					continue
				if(M == moving_from_pull && M.pulling == src && (!density || !M.density))
					continue
				var/list/m_boxes = dmrun_pixel_boxes(M, null, null, bridge_cache)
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
				var/can_pass_m = dmrun_can_pass_fast(M, src, check_dir)
				if(can_pass_m && !density && length(buckled_mobs))
					for(var/mob/living/rider as anything in buckled_mobs)
						if(!rider || QDELETED(rider) || !rider.density)
							continue
						if(!dmrun_can_pass_fast(M, rider, check_dir))
							if(!ignore_mobswap && isliving(M))
								var/mob/living/L_other_r = M
								if(rider.move_intent != MOVE_INTENT_WALK && !L_other_r.buckled && !L_other_r.has_buckled_mobs() && rider.can_mobswap_with(L_other_r))
									continue
							can_pass_m = FALSE
							break
				if(can_pass_m)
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
								var/inside_same_turf = !is_border && M.loc == origin && bcx >= ox1 && bcx <= ox2 && bcy >= oy1 && bcy <= oy2
								var/cur_pen_x = min(cur_box[3], ox2) - max(cur_box[1], ox1)
								var/probe_pen_x = max(0, min(cur_box[3] + eps_axis, ox2) - max(cur_box[1] + eps_axis, ox1))
								var/cur_pen_y = min(cur_box[4], oy2) - max(cur_box[2], oy1)
								if(inside_same_turf || probe_pen_x < cur_pen_x)
									allow_escape = TRUE
								else if(probe_pen_x <= cur_pen_x && (cur_pen_y < cur_pen_x || (!is_border && (M.loc == origin || (bcx - ocx) * axis_dx >= 0))))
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
								var/inside_same_turf_y = !is_border && M.loc == origin && bcx >= ox1 && bcx <= ox2 && bcy >= oy1 && bcy <= oy2
								var/cur_pen_y = min(cur_box[4], oy2) - max(cur_box[2], oy1)
								var/probe_pen_y = max(0, min(cur_box[4] + eps_axis, oy2) - max(cur_box[2] + eps_axis, oy1))
								var/cur_pen_x = min(cur_box[3], ox2) - max(cur_box[1], ox1)
								if(inside_same_turf_y || probe_pen_y < cur_pen_y)
									allow_escape = TRUE
								else if(probe_pen_y <= cur_pen_y && (cur_pen_x < cur_pen_y || (!is_border && (M.loc == origin || (bcy - ocy) * axis_dy >= 0))))
									allow_escape = TRUE
								if(!allow_escape)
									limit_t = cy
						else
							limit_t = positive ? (oy1 - y_top) : (oy2 + y_bot)
					if(allow_escape)
						continue
					limit_t = positive ? max(horizontal ? cx : cy, limit_t) : min(horizontal ? cx : cy, limit_t)
					var/cross_overlap = horizontal ? (min(cur_box[4], oy2) - max(cur_box[2], oy1)) : (min(cur_box[3], ox2) - max(cur_box[1], ox1))
					var/strictly_closer = positive ? (limit_t < best_t) : (limit_t > best_t)
					var/better_tie = FALSE
					if(limit_t == best_t)
						if(!blocker || isturf(blocker))
							better_tie = TRUE
						else if(cross_overlap > blocker_overlap + 1)
							better_tie = TRUE
						else if(abs(cross_overlap - blocker_overlap) <= 1 && (is_border || M.layer > blocker.layer) && !blocker_is_border)
							better_tie = TRUE
					if(strictly_closer || better_tie)
						best_t = limit_t
						blocker = M
						blocker_is_border = is_border
						blocker_overlap = cross_overlap

		// 3. Check oversized transformed dense/blocking movables located outside the scanned turf block.
		var/list/oversized_blockers = dmrun_get_oversized_atoms(origin.z, min_tx, min_ty, max_tx, max_ty, 1)
		if(length(oversized_blockers))
			for(var/atom/movable/OM as anything in oversized_blockers)
				if(OM == src || QDELETED(OM) || !isturf(OM.loc) || OM.z != origin.z)
					continue
				if(orig_term_stair && OM.loc == stair_exempt_turf)
					continue
				if(OM.x >= min_tx && OM.x <= max_tx && OM.y >= min_ty && OM.y <= max_ty)
					continue
				if(!OM.density && !(OM.flags_1 & ON_BORDER_1) && !nondense_tc[OM.type])
					continue
				if(buckled_mobs && (OM in buckled_mobs))
					continue
				if(M_src && OM == M_src.buckled)
					continue
				if(OM == moving_from_pull && OM.pulling == src && (!density || !OM.density))
					continue
				var/list/om_boxes = dmrun_pixel_boxes(OM, null, null, bridge_cache)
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
				var/can_pass_om = dmrun_can_pass_fast(OM, src, om_check_dir)
				if(can_pass_om && !density && length(buckled_mobs))
					for(var/mob/living/rider_om as anything in buckled_mobs)
						if(!rider_om || QDELETED(rider_om) || !rider_om.density)
							continue
						if(!dmrun_can_pass_fast(OM, rider_om, om_check_dir))
							if(!ignore_mobswap && isliving(OM))
								var/mob/living/L_other_omr = OM
								if(rider_om.move_intent != MOVE_INTENT_WALK && !L_other_omr.buckled && !L_other_omr.has_buckled_mobs() && rider_om.can_mobswap_with(L_other_omr))
									continue
							can_pass_om = FALSE
							break
				if(can_pass_om)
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
								var/om_inside_same_turf = !om_is_border && OM.loc == origin && bcx >= ox1 && bcx <= ox2 && bcy >= oy1 && bcy <= oy2
								var/cur_pen_x = min(cur_box[3], ox2) - max(cur_box[1], ox1)
								var/probe_pen_x = max(0, min(cur_box[3] + eps_axis, ox2) - max(cur_box[1] + eps_axis, ox1))
								var/cur_pen_y = min(cur_box[4], oy2) - max(cur_box[2], oy1)
								if(om_inside_same_turf || probe_pen_x < cur_pen_x)
									allow_escape = TRUE
								else if(probe_pen_x <= cur_pen_x && (cur_pen_y < cur_pen_x || (!om_is_border && (OM.loc == origin || (bcx - ocx) * axis_dx >= 0))))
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
								var/om_inside_same_turf_y = !om_is_border && OM.loc == origin && bcx >= ox1 && bcx <= ox2 && bcy >= oy1 && bcy <= oy2
								var/cur_pen_y = min(cur_box[4], oy2) - max(cur_box[2], oy1)
								var/probe_pen_y = max(0, min(cur_box[4] + eps_axis, oy2) - max(cur_box[2] + eps_axis, oy1))
								var/cur_pen_x = min(cur_box[3], ox2) - max(cur_box[1], ox1)
								if(om_inside_same_turf_y || probe_pen_y < cur_pen_y)
									allow_escape = TRUE
								else if(probe_pen_y <= cur_pen_y && (cur_pen_x < cur_pen_y || (!om_is_border && (OM.loc == origin || (bcy - ocy) * axis_dy >= 0))))
									allow_escape = TRUE
								if(!allow_escape)
									limit_t = cy
						else
							limit_t = positive ? (oy1 - y_top) : (oy2 + y_bot)
					if(allow_escape)
						continue
					limit_t = positive ? max(horizontal ? cx : cy, limit_t) : min(horizontal ? cx : cy, limit_t)
					var/om_overlap = horizontal ? (min(cur_box[4], oy2) - max(cur_box[2], oy1)) : (min(cur_box[3], ox2) - max(cur_box[1], ox1))
					var/strictly_closer = positive ? (limit_t < best_t) : (limit_t > best_t)
					var/better_tie = FALSE
					if(limit_t == best_t)
						if(!blocker || isturf(blocker))
							better_tie = TRUE
						else if(om_overlap > blocker_overlap + 1)
							better_tie = TRUE
						else if(abs(om_overlap - blocker_overlap) <= 1 && (om_is_border || OM.layer > blocker.layer) && !blocker_is_border)
							better_tie = TRUE
					if(strictly_closer || better_tie)
						best_t = limit_t
						blocker = OM
						blocker_is_border = om_is_border
						blocker_overlap = om_overlap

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
		if(!suppress_bump)
			dmrun_emit_pixel_bump(blocker, horizontal, axis_dx - moved_dx, axis_dy - moved_dy, prev_blocker, voluntary_guard)

	return moved_dir

/// Emits a rate-limited or continuous-push Bump() against a pixel sweep blocker while preserving active step displacement.
/atom/movable/proc/dmrun_emit_pixel_bump(atom/blocker, horizontal, rem_dx, rem_dy, atom/prev_blocker = null, voluntary_guard = FALSE)
	if(!blocker || QDELETED(src))
		return
	var/atom/movable/M_blocker = ismovable(blocker) ? blocker : null
	if(M_blocker && M_blocker == moving_from_pull && M_blocker.pulling == src)
		return
	// Never drop a pull via Bump() -> PushAM() when diagonally grazing our own pulled object.
	if(M_blocker && M_blocker == pulling && dmrun_active_step_dx && dmrun_active_step_dy)
		return
	var/mob/living/L_blocker = isliving(M_blocker) ? M_blocker : null
	var/can_continuous_push = M_blocker && !M_blocker.anchored && !dmrun_pixel_push_guard && (!L_blocker || (L_blocker.buckled && !L_blocker.buckled.anchored) || (isliving(src) && resolve_intent_name(src) != "help"))
	if(can_continuous_push || blocker != prev_blocker || world.time >= dmrun_last_bump_time + 2)
		var/saved_dx = dmrun_active_step_dx
		var/saved_dy = dmrun_active_step_dy
		if(isnull(horizontal))
			dmrun_active_step_dx = rem_dx
			dmrun_active_step_dy = rem_dy
		else
			dmrun_active_step_dx = horizontal ? rem_dx : 0
			dmrun_active_step_dy = horizontal ? 0 : rem_dy
		Bump(blocker)
		dmrun_active_step_dx = saved_dx
		dmrun_active_step_dy = saved_dy
		if(!QDELETED(src) && world.time >= dmrun_last_bump_time + 2)
			dmrun_last_bump_time = world.time

/// Computes the minimum perpendicular pixel nudge needed to smoothly clear a grazed wall/fixture corner
/// into an adjacent open doorway, corridor, or closed door ahead along a single cardinal travel axis.
/// Returns 0 when no valid doorway/corner opening exists (or when the mover is too wide / pushing a movable).
/atom/movable/proc/dmrun_corner_nudge_delta(axis_dx, axis_dy, atom/blocker, ignore_mobswap = FALSE, allow_movable = FALSE, open_only = FALSE)
	if(!blocker || QDELETED(src) || QDELETED(blocker) || !isturf(loc))
		return 0
	if((!axis_dx && !axis_dy) || (axis_dx && axis_dy))
		return 0
	if(anchored || isobserver(src) || (movement_type & PHASING))
		return 0
	if(!allow_movable && (moving_from_pull || (!isliving(src) && !istype(src, /obj/vehicle))))
		return 0
	var/blocker_is_door = FALSE
	var/unanchored_graze = FALSE
	if(!isturf(blocker))
		if(!ismovable(blocker))
			return 0
		if(istype(blocker, /obj/machinery/power/supermatter_crystal) || blocker.GetComponent(/datum/component/supermatter_crystal) || istype(blocker, /obj/machinery/field/containment))
			return 0
		if(istype(blocker, /obj/machinery/disposal/delivery_chute) && !isliving(src) && src.CanEnterDisposals())
			var/obj/machinery/disposal/delivery_chute/chute = blocker
			if(chute.dmrun_can_enter_chute(src))
				return 0
		if(istype(blocker, /obj/machinery/door) || istype(blocker, /obj/structure/mineral_door))
			// Allow corner-nudging off a closed neighboring door ONLY into an adjacent already-open lane (FB-283).
			blocker_is_door = TRUE
		else
			var/atom/movable/MB = blocker
			if(!MB.anchored && !dmrun_is_directional_border(MB))
				if(allow_movable || isliving(MB))
					return 0
				// Allow gentle corner-sliding past an unanchored object when only grazing its edge (FB-282).
				unanchored_graze = TRUE

	var/turf/origin = loc
	var/turf/b_turf = get_turf(blocker)
	if(!b_turf || b_turf.z != origin.z)
		return 0

	var/list/cur_box = dmrun_composite_nav_box(src)
	if(!cur_box)
		return 0
	var/cx = dmrun_pixel_x(src)
	var/cy = dmrun_pixel_y(src)
	if(isnull(cx) || isnull(cy))
		return 0

	var/horizontal = !!axis_dx
	var/dir_sign = horizontal ? (axis_dx > 0 ? 1 : -1) : (axis_dy > 0 ? 1 : -1)
	var/is_living_src = isliving(src)
	var/mob/living/L_src = is_living_src ? src : null
	var/mob/M_src = ismob(src) ? src : null

	// Mirror dmrun_sweep_axis prone giant doorway squeezing so crawling giants also align smoothly.
	if(is_living_src && L_src.body_position == LYING_DOWN && !length(buckled_mobs))
		var/raw_cross = horizontal ? (cur_box[4] - cur_box[2]) : (cur_box[3] - cur_box[1])
		if(raw_cross > 28 && raw_cross <= (horizontal ? 42 : 68) && dmrun_mob_scale(L_src) <= 3.05)
			if(horizontal)
				var/mid_y = clamp((cur_box[2] + cur_box[4]) * 0.5, cy - 13, cy + 13)
				cur_box = list(cur_box[1], mid_y - 14, cur_box[3], mid_y + 14)
			else
				var/mid_x = clamp((cur_box[1] + cur_box[3]) * 0.5, cx - 13, cx + 13)
				cur_box = list(mid_x - 14, cur_box[2], mid_x + 14, cur_box[4])

	var/cross_span = horizontal ? (cur_box[4] - cur_box[2]) : (cur_box[3] - cur_box[1])
	if(cross_span <= 0 || cross_span > ICON_SIZE_ALL)
		return 0

	// Compute the blocker's cross-axis span from the box(es) actually hit by the attempted forward sweep.
	var/swept_x1 = horizontal ? min(cur_box[1], cur_box[1] + axis_dx) : cur_box[1]
	var/swept_x2 = horizontal ? max(cur_box[3], cur_box[3] + axis_dx) : cur_box[3]
	var/swept_y1 = horizontal ? cur_box[2] : min(cur_box[2], cur_box[2] + axis_dy)
	var/swept_y2 = horizontal ? cur_box[4] : max(cur_box[4], cur_box[4] + axis_dy)
	var/list/b_boxes
	if(isturf(blocker))
		var/btcx = (b_turf.x - 1) * ICON_SIZE_X
		var/btcy = (b_turf.y - 1) * ICON_SIZE_Y
		b_boxes = list(list(btcx - 16, btcy - 16, btcx + 16, btcy + 16))
	else
		b_boxes = dmrun_pixel_boxes(blocker)
	if(!b_boxes)
		return 0
	var/ob_min = null
	var/ob_max = null
	for(var/list/obox as anything in b_boxes)
		if(swept_x1 < obox[3] && swept_x2 > obox[1] && swept_y1 < obox[4] && swept_y2 > obox[2])
			var/omin = horizontal ? obox[2] : obox[1]
			var/omax = horizontal ? obox[4] : obox[3]
			if(isnull(ob_min) || omin < ob_min)
				ob_min = omin
			if(isnull(ob_max) || omax > ob_max)
				ob_max = omax
	if(isnull(ob_min))
		return 0
	if(unanchored_graze)
		var/graze_overlap = min(horizontal ? cur_box[4] : cur_box[3], ob_max) - max(horizontal ? cur_box[2] : cur_box[1], ob_min)
		if(graze_overlap > 6)
			return 0

	var/ahead_coord
	if(horizontal)
		ahead_coord = (dir_sign > 0) ? ((b_turf.x > origin.x) ? b_turf.x : (origin.x + 1)) : ((b_turf.x < origin.x) ? b_turf.x : (origin.x - 1))
		if(ahead_coord < 1 || ahead_coord > world.maxx || abs(ahead_coord - origin.x) > 2)
			return 0
	else
		ahead_coord = (dir_sign > 0) ? ((b_turf.y > origin.y) ? b_turf.y : (origin.y + 1)) : ((b_turf.y < origin.y) ? b_turf.y : (origin.y - 1))
		if(ahead_coord < 1 || ahead_coord > world.maxy || abs(ahead_coord - origin.y) > 2)
			return 0

	var/travel_dir = horizontal ? (dir_sign > 0 ? EAST : WEST) : (dir_sign > 0 ? NORTH : SOUTH)
	var/reverse_dir = turn(travel_dir, 180)
	var/perp_pos_dir = horizontal ? NORTH : EAST
	var/perp_neg_dir = horizontal ? SOUTH : WEST
	var/cur_perp = horizontal ? cy : cx
	var/origin_perp = horizontal ? ((origin.y - 1) * ICON_SIZE_Y) : ((origin.x - 1) * ICON_SIZE_X)
	var/b_min = horizontal ? cur_box[2] : cur_box[1]
	var/b_max = horizontal ? cur_box[4] : cur_box[3]
	var/neg_extent = cur_perp - b_min
	var/pos_extent = b_max - cur_perp
	var/adj_min_overlap = max(3, cross_span * 0.25)
	var/best_nudge = 0
	var/best_lane_zero = FALSE

	// Never sidestep off a terminator stair when attempting to ascend it; only align onto the stair lane.
	var/stair_ascending = FALSE
	var/obj/structure/stairs/ascend_stair = locate(/obj/structure/stairs) in origin.contents
	if(ascend_stair && ascend_stair.dir == travel_dir && ascend_stair.isTerminator())
		var/turf/up_check = get_step_multiz(origin, UP)
		var/turf/up_target = get_step_multiz(origin, travel_dir | UP)
		if(istype(up_check) && istype(up_target) && !up_target.density && dmrun_can_pass_fast(up_target, src, reverse_dir) && can_z_move(UP, origin, up_check, z_move_flags = ZMOVE_ALLOW_BUCKLED) && !can_z_move(DOWN, up_target, z_move_flags = ZMOVE_FALL_FLAGS))
			stair_ascending = TRUE
		else
			return 0

	for(var/lane_off in list(0, -1, 1))
		var/goal_x = horizontal ? ahead_coord : (origin.x + lane_off)
		var/goal_y = horizontal ? (origin.y + lane_off) : ahead_coord
		if(goal_x < 1 || goal_x > world.maxx || goal_y < 1 || goal_y > world.maxy)
			continue
		var/turf/T_goal = locate(goal_x, goal_y, origin.z)
		if(!T_goal || T_goal == blocker)
			continue
		var/turf/T_from = horizontal ? locate(ahead_coord - dir_sign, goal_y, origin.z) : locate(goal_x, ahead_coord - dir_sign, origin.z)
		if(!T_from)
			continue
		var/lane_is_stair = FALSE
		if(stair_ascending)
			if(lane_off == 0)
				lane_is_stair = TRUE
			else
				var/obj/structure/stairs/par_stair = locate(/obj/structure/stairs) in T_from.contents
				if(!par_stair || par_stair.dir != travel_dir || !par_stair.isTerminator())
					continue
				lane_is_stair = TRUE
		if(!lane_is_stair && T_goal.density)
			continue
		// Avoid sideways sidestepping (lane_off != 0) into unambiguous lethal hazards (fire, lava, chasm,
		// acid, damaging floor traps/mines); never block straight-ahead doorway entry (lane_off == 0).
		if(lane_off)
			if((!lane_is_stair && dmrun_turf_unsafe_for_nudge(T_goal, origin, src, TRUE)) || (T_from != origin && dmrun_turf_unsafe_for_nudge(T_from, origin, src, TRUE)))
				continue

		var/t_center = horizontal ? ((goal_y - 1) * ICON_SIZE_Y) : ((goal_x - 1) * ICON_SIZE_X)
		var/tile_min = t_center - 16
		var/tile_max = t_center + 16
		var/overlap = min(b_max, tile_max) - max(b_min, tile_min)
		if(lane_off == 0)
			if(overlap <= 0)
				continue
		else
			var/center_in_adj_half = (lane_off > 0 && cur_perp >= origin_perp + 8) || (lane_off < 0 && cur_perp <= origin_perp - 8)
			if(overlap <= 0 || (!center_in_adj_half && overlap < adj_min_overlap))
				continue

		if(T_from != origin && (T_from.density || !dmrun_can_pass_fast(T_from, src, get_dir(T_from, origin))))
			continue
		if(!lane_is_stair && !dmrun_can_pass_fast(T_goal, src, reverse_dir))
			continue

		// Reject if a non-door directional border on T_from blocks exiting into T_goal,
		// or (when sliding sideways into T_from != origin) if a border or dense obstacle on origin/T_from blocks the slide.
		var/list/nondense_tc = dmrun_nondense_blocker_typecache || dmrun_get_nondense_blocker_typecache()
		var/exit_blocked = FALSE
		var/side_exit_dir = lane_off ? (lane_off > 0 ? perp_pos_dir : perp_neg_dir) : NONE
		var/side_enter_dir = side_exit_dir ? turn(side_exit_dir, 180) : NONE
		var/list/slide_box = null
		if(lane_off && T_from != origin)
			if(horizontal)
				slide_box = list(cur_box[1], min(cur_box[2], t_center - neg_extent), cur_box[3], max(cur_box[4], t_center + pos_extent))
			else
				slide_box = list(min(cur_box[1], t_center - neg_extent), cur_box[2], max(cur_box[3], t_center + pos_extent), cur_box[4])
			for(var/atom/movable/OM as anything in origin.contents)
				if(OM == src || !dmrun_is_directional_border(OM))
					continue
				if((OM.dir & side_exit_dir) && !dmrun_can_pass_fast(OM, src, side_exit_dir))
					exit_blocked = TRUE
					break
		if(exit_blocked)
			continue
		for(var/atom/movable/FM as anything in T_from.contents)
			if(FM == src)
				continue
			if(buckled_mobs && (FM in buckled_mobs))
				continue
			if(M_src && FM == M_src.buckled)
				continue
			if(moving_from_pull && FM == moving_from_pull && FM.pulling == src)
				continue
			var/fm_is_border = dmrun_is_directional_border(FM)
			if(fm_is_border)
				if((FM.dir & travel_dir) && !istype(FM, /obj/machinery/door) && !istype(FM, /obj/structure/mineral_door) && !dmrun_can_pass_fast(FM, src, travel_dir))
					exit_blocked = TRUE
					break
				if(side_enter_dir && T_from != origin && (FM.dir & side_enter_dir) && !dmrun_can_pass_fast(FM, src, side_enter_dir))
					exit_blocked = TRUE
					break
				continue
			if(!slide_box)
				continue
			if(!FM.density && !(FM.flags_1 & ON_BORDER_1) && !nondense_tc[FM.type])
				continue
			var/fm_can_pass = dmrun_can_pass_fast(FM, src, side_enter_dir || get_dir(FM, src))
			if(fm_can_pass && !density && length(buckled_mobs))
				for(var/mob/living/rider_fm as anything in buckled_mobs)
					if(!rider_fm || QDELETED(rider_fm) || !rider_fm.density)
						continue
					if(!dmrun_can_pass_fast(FM, rider_fm, side_enter_dir || get_dir(FM, rider_fm)))
						if(!ignore_mobswap && isliving(FM))
							var/mob/living/L_other_fmr = FM
							if(rider_fm.move_intent != MOVE_INTENT_WALK && !L_other_fmr.buckled && !L_other_fmr.has_buckled_mobs() && rider_fm.can_mobswap_with(L_other_fmr))
								continue
						fm_can_pass = FALSE
						break
			if(fm_can_pass)
				continue
			if(!ignore_mobswap && is_living_src && isliving(FM))
				var/mob/living/L_other_fm = FM
				if(L_src.move_intent != MOVE_INTENT_WALK && !L_other_fm.buckled && !L_other_fm.has_buckled_mobs() && L_src.can_mobswap_with(L_other_fm))
					continue
			if(dmrun_box_hits_atom(slide_box, FM))
				exit_blocked = TRUE
				break
		if(exit_blocked)
			continue

		// Verify T_goal is passable (or holds a closed door we can bump open) and compute its clear cross-axis opening.
		var/open_min = tile_min
		var/open_max = tile_max
		var/goal_blocked = FALSE
		if(!lane_is_stair)
			for(var/atom/movable/GM as anything in T_goal.contents)
				if(GM == src)
					continue
				if(!GM.density && !(GM.flags_1 & ON_BORDER_1) && !nondense_tc[GM.type])
					continue
				if(buckled_mobs && (GM in buckled_mobs))
					continue
				if(M_src && GM == M_src.buckled)
					continue
				if(moving_from_pull && GM == moving_from_pull && GM.pulling == src)
					continue
				var/gm_is_border = dmrun_is_directional_border(GM)
				if(gm_is_border && !dmrun_pixel_boxes(GM))
					continue
				var/gm_check_dir = gm_is_border ? GM.dir : reverse_dir
				var/gm_can_pass = dmrun_can_pass_fast(GM, src, gm_check_dir)
				if(gm_can_pass && !density && length(buckled_mobs))
					for(var/mob/living/rider_gm as anything in buckled_mobs)
						if(!rider_gm || QDELETED(rider_gm) || !rider_gm.density)
							continue
						if(!dmrun_can_pass_fast(GM, rider_gm, gm_check_dir))
							if(!ignore_mobswap && isliving(GM))
								var/mob/living/L_other_gmr = GM
								if(rider_gm.move_intent != MOVE_INTENT_WALK && !L_other_gmr.buckled && !L_other_gmr.has_buckled_mobs() && rider_gm.can_mobswap_with(L_other_gmr))
									continue
							gm_can_pass = FALSE
							break
				if(gm_can_pass)
					continue
				if(gm_is_border)
					// Side-mounted directional borders narrow the opening; entry-side non-door borders block T_goal.
					if(GM.dir & reverse_dir)
						if(!istype(GM, /obj/machinery/door) && !istype(GM, /obj/structure/mineral_door))
							goal_blocked = TRUE
							break
					if(GM.dir & perp_pos_dir)
						open_max = min(open_max, t_center + 14)
					if(GM.dir & perp_neg_dir)
						open_min = max(open_min, t_center - 14)
					continue
				if(istype(GM, /obj/machinery/door) || istype(GM, /obj/structure/mineral_door))
					// When nudging around a closed door or resolving a diagonal open-doorway snag,
					// only redirect into lanes that are already passable (not another closed door).
					if((blocker_is_door || open_only) && GM.density)
						goal_blocked = TRUE
						break
					continue
				if(!ignore_mobswap && is_living_src && isliving(GM))
					var/mob/living/L_other = GM
					if(L_src.move_intent != MOVE_INTENT_WALK && !L_other.buckled && !L_other.has_buckled_mobs() && L_src.can_mobswap_with(L_other))
						continue
				goal_blocked = TRUE
				break
		if(goal_blocked || (open_max - open_min) < cross_span)
			continue

		var/min_valid = open_min + neg_extent
		var/max_valid = open_max - pos_extent
		if(min_valid > max_valid)
			continue
		var/ideal_perp = round((min_valid + max_valid) * 0.5, 1)

		// Compute exact minimum perpendicular shift inside [min_valid, max_valid] that clears [ob_min, ob_max]
		// (adding a 1px safety margin without overshooting past ideal_perp or into the opposite wall).
		var/cand_nudge = 0
		var/clear_neg = floor(ob_min - pos_extent)
		if(clear_neg >= min_valid && clear_neg < cur_perp)
			var/t_neg = (ideal_perp <= clear_neg) ? max(ideal_perp, clear_neg - 1) : max(min_valid, clear_neg - 1)
			cand_nudge = t_neg - cur_perp
		var/clear_pos = ceil(ob_max + neg_extent)
		if(clear_pos <= max_valid && clear_pos > cur_perp)
			var/t_pos = (ideal_perp >= clear_pos) ? min(ideal_perp, clear_pos + 1) : min(max_valid, clear_pos + 1)
			var/pos_nudge = t_pos - cur_perp
			if(!cand_nudge || abs(pos_nudge) < abs(cand_nudge))
				cand_nudge = pos_nudge

		if(!cand_nudge || abs(cand_nudge) > (unanchored_graze ? 8 : 18))
			continue
		if(!best_nudge || (lane_off == 0 && !best_lane_zero) || (abs(cand_nudge) < abs(best_nudge) && (lane_off == 0 || !best_lane_zero)))
			best_nudge = cand_nudge
			best_lane_zero = (lane_off == 0)

	return best_nudge

/// Clears any cached sub-pixel residual for AM (stored inside dmrun_icon_cache for hot-reload safety).
/proc/dmrun_clear_subpx_residual(atom/movable/AM)
	if(!AM)
		return
	var/list/subpx_map = dmrun_icon_cache?["__dmrun_subpx"]
	if(islist(subpx_map))
		subpx_map -= REF(AM)

/// Computes BYOND cardinal ghost_mask (NORTH|SOUTH|EAST|WEST) for an AABB [x1,y1,x2,y2] on turf T.
/// Sets direction bit d iff [x1,y1,x2,y2] sits flush on T's edge d AND the neighbor turf in direction d
/// holds a static/structural blocking obstacle flush against the shared seam covering the entire perpendicular span of [x1,y1,x2,y2].
/// Strictly side-effect-free: never calls CanPass/CanAllowThrough on neighbor turfs or dynamic movables.
/proc/dmrun_ghost_mask_for_box(turf/T, x1, y1, x2, y2, is_border, border_dir, atom/movable/mover, list/nondense_tc, list/pass_cache, obj/structure/stairs/orig_term_stair = null, turf/stair_exempt_turf = null, list/bridge_cache = null)
	if(!T || !mover)
		return 0
	var/tcx = (T.x - 1) * ICON_SIZE_X
	var/tcy = (T.y - 1) * ICON_SIZE_Y
	var/mask = 0
	var/turf/mover_loc = mover.loc
	var/mover_pass = mover.pass_flags
	var/mover_flying = !!(mover.movement_type & FLYING)
	var/list/dyn_tc = dmrun_dynamic_canpass_tc || dmrun_get_dynamic_canpass_typecache()
	var/list/ghost_static_tc = dmrun_get_ghost_static_typecache()
	for(var/d in list(NORTH, SOUTH, EAST, WEST))
		if(is_border && ((border_dir & d) || (border_dir & REVERSE_DIR(d))))
			continue
		if(d == EAST)
			if(x2 < tcx + 16)
				continue
		else if(d == WEST)
			if(x1 > tcx - 16)
				continue
		else if(d == NORTH)
			if(y2 < tcy + 16)
				continue
		else
			if(y1 > tcy - 16)
				continue
		var/turf/N = get_step(T, d)
		if(!N)
			continue
		if(orig_term_stair)
			if(N == stair_exempt_turf)
				continue
			var/turf/nb_behind = get_step(N, REVERSE_DIR(orig_term_stair.dir))
			if(nb_behind && nb_behind != mover_loc)
				var/obj/structure/stairs/par_st = locate(/obj/structure/stairs) in nb_behind.contents
				if(par_st && par_st.dir == orig_term_stair.dir && par_st.isTerminator())
					var/turf/par_up = get_step_multiz(nb_behind, orig_term_stair.dir | UP)
					if(istype(par_up) && !par_up.density)
						continue
		// 1. Solid static neighbor turf covers full [-16, +16] along the shared seam (side-effect-free).
		if(N != mover_loc && N.density && !dyn_tc[N.type] && !LAZYACCESS(N._listen_lookup, COMSIG_ATOM_TRIED_PASS) && !(mover_pass & N.pass_flags_self))
			mask |= d
			continue
		// 2. Check tile-aligned static/structural dense movables on N that flush-cover [x1,y1,x2,y2]'s perpendicular span.
		if(!length(N.contents))
			continue
		var/ncx = (N.x - 1) * ICON_SIZE_X
		var/ncy = (N.y - 1) * ICON_SIZE_Y
		for(var/atom/movable/NM as anything in N.contents)
			if(NM == mover || !NM.density || NM.step_x || NM.step_y)
				continue
			if(mover_pass & NM.pass_flags_self)
				continue
			var/nm_is_dyn = !!dyn_tc[NM.type]
			if(nm_is_dyn && !ghost_static_tc[NM.type])
				continue
			var/nm_is_border = dmrun_is_directional_border(NM)
			if(nm_is_border && !is_border)
				continue
			if(nm_is_border && !(NM.dir & border_dir))
				continue
			var/nm_arch = nm_is_border ? DMRUN_COLLIDER_BORDER : dmrun_collider_archetype(NM)
			if(!nm_is_border && nm_arch != DMRUN_COLLIDER_FULL_TILE && !(NM.anchored && nm_arch == DMRUN_COLLIDER_BASE_FOOTPRINT))
				continue
			if(nm_is_dyn)
				if(istype(NM, /obj/structure/table))
					var/obj/structure/table/NM_tab = NM
					if((mover_pass & PASSTABLE) || mover_flying || NM_tab.dmrun_table_scale_allows_through(mover))
						continue
				else if(istype(NM, /obj/structure/rack) || istype(NM, /obj/structure/railing))
					if((mover_pass & PASSTABLE) || mover_flying)
						continue
				else if(istype(NM, /obj/structure/window))
					if(mover_pass & PASSGLASS)
						continue
				else if(istype(NM, /obj/structure/grille))
					if(mover_pass & PASSGRILLE)
						continue
			if(!nm_is_border && nm_arch == DMRUN_COLLIDER_FULL_TILE)
				mask |= d
				break
			var/list/nboxes = dmrun_pixel_boxes(NM, null, null, bridge_cache, nm_is_border)
			if(!nboxes)
				continue
			var/covered = FALSE
			for(var/list/nb as anything in nboxes)
				if(d == EAST)
					if(nb[1] <= ncx - 16 && nb[2] <= y1 && nb[4] >= y2)
						covered = TRUE
						break
				else if(d == WEST)
					if(nb[3] >= ncx + 16 && nb[2] <= y1 && nb[4] >= y2)
						covered = TRUE
						break
				else if(d == NORTH)
					if(nb[2] <= ncy - 16 && nb[1] <= x1 && nb[3] >= x2)
						covered = TRUE
						break
				else
					if(nb[4] >= ncy + 16 && nb[1] <= x1 && nb[3] >= x2)
						covered = TRUE
						break
			if(covered)
				mask |= d
				break
	return mask

/// Returns TRUE if circle (ccx, ccy, rad) penetrates any non-initially-overlapping obstacle in obs_list.
/proc/dmrun_circle_hits_obs_list(ccx, ccy, rad, list/obs_list)
	if(!length(obs_list))
		return FALSE
	var/chk_r = max(0.001, rad - 0.001)
	for(var/list/obs as anything in obs_list)
		if(obs[10])
			continue
		if(obs[2])
			var/cdx = ccx - obs[3]
			var/cdy = ccy - obs[4]
			var/rsum = chk_r + obs[5]
			if(cdx * cdx + cdy * cdy < rsum * rsum)
				return TRUE
		else
			if(dmrun_circle_overlaps_aabb(ccx, ccy, chk_r, obs[3], obs[4], obs[5], obs[6]))
				return TRUE
	return FALSE

/// Executes one <=12px substep of the SS14-modeled 2D circle move-and-slide solver and commits to BYOND step_x/step_y.
/// Returns list(moved_dx, moved_dy, primary_blocker, primary_nx, primary_ny, primary_dot, primary_hit_kind, hit_corner) or null if aborted.
/atom/movable/proc/dmrun_circle_substep(sub_dx, sub_dy, in_ux, in_uy, start_z, ignore_mobswap, list/nondense_tc, mc_ox = null, mc_oy = null, mc_rad = null, mc_over = FALSE)
	if((!sub_dx && !sub_dy) || QDELETED(src) || !isturf(loc) || z != start_z)
		return null
	var/turf/origin = loc
	var/cur_ix = (origin.x - 1) * ICON_SIZE_X + step_x
	var/cur_iy = (origin.y - 1) * ICON_SIZE_Y + step_y
	var/ox
	var/oy
	var/base_rad
	var/is_over
	if(!isnull(mc_rad))
		ox = mc_ox
		oy = mc_oy
		base_rad = mc_rad
		is_over = mc_over
	else
		var/list/mc = dmrun_mob_circle(src, cur_ix, cur_iy)
		if(!mc)
			return null
		ox = mc[1] - cur_ix
		oy = mc[2] - cur_iy
		base_rad = mc[3]
		is_over = (length(mc) >= 4) ? mc[4] : FALSE
	var/is_living_src = isliving(src)
	var/mob/living/L_src = is_living_src ? src : null
	var/mob/M_src = ismob(src) ? src : null

	// Prone giant doorway squeezing: narrow radius to 14px (28px diameter) and damp speed by 0.65x if full radius hits.
	var/eff_rad = base_rad
	var/squeeze_candidate = FALSE
	if(is_living_src && L_src.body_position == LYING_DOWN && !length(buckled_mobs) && base_rad > 14 && base_rad <= 34 && dmrun_mob_scale(L_src) <= 3.05)
		eff_rad = 14
		squeeze_candidate = TRUE

	// Restore sub-pixel residual only when integer position and z match the last saved step (never across forceMove/teleport).
	var/rx = 0
	var/ry = 0
	var/self_ref = REF(src)
	var/list/subpx_map = dmrun_icon_cache?["__dmrun_subpx"]
	if(islist(subpx_map))
		var/list/prev_res = subpx_map[self_ref]
		if(islist(prev_res) && prev_res[3] == cur_ix && prev_res[4] == cur_iy && prev_res[5] == start_z)
			rx = prev_res[1]
			ry = prev_res[2]

	var/fx = cur_ix + rx
	var/fy = cur_iy + ry
	var/max_wx = (world.maxx - 1) * ICON_SIZE_X + 15
	var/max_wy = (world.maxy - 1) * ICON_SIZE_Y + 15

	// Multi-Z terminator stair ascent exemption (matches dmrun_sweep_axis).
	var/obj/structure/stairs/orig_term_stair = null
	var/turf/stair_exempt_turf = null
	if(length(origin.contents) > 1)
		var/turf/up_check = GET_TURF_ABOVE(origin)
		if(up_check)
			var/obj/structure/stairs/cand_stair = locate(/obj/structure/stairs) in origin.contents
			if(cand_stair && cand_stair.isTerminator())
				var/turf/up_target = get_step_multiz(origin, cand_stair.dir | UP)
				if(istype(up_target) && !up_target.density && dmrun_can_pass_fast(up_target, src, REVERSE_DIR(cand_stair.dir)) && can_z_move(UP, origin, up_check, z_move_flags = ZMOVE_ALLOW_BUCKLED) && !can_z_move(DOWN, up_target, z_move_flags = ZMOVE_FALL_FLAGS))
					orig_term_stair = cand_stair
					var/sdir = cand_stair.dir
					if(((sdir & EAST) && sub_dx > 0) || ((sdir & WEST) && sub_dx < 0) || ((sdir & NORTH) && sub_dy > 0) || ((sdir & SOUTH) && sub_dy < 0))
						stair_exempt_turf = get_step(origin, sdir)

	// Collect candidate blocking obstacles once across the swept circle AABB (memoizing dmrun_can_pass_fast and turf bridge scans;
	// ghost_mask is computed lazily only for obstacles intersecting a tight per-iteration swept AABB).
	var/move_mag = ceil(sqrt(sub_dx * sub_dx + sub_dy * sub_dy)) + 2
	var/scan_rad = base_rad + move_mag
	var/scan_x1 = (sub_dx > 0 && !sub_dy) ? (fx + ox - base_rad - 2) : (fx + ox - scan_rad)
	var/scan_y1 = (sub_dy > 0 && !sub_dx) ? (fy + oy - base_rad - 2) : (fy + oy - scan_rad)
	var/scan_x2 = (sub_dx < 0 && !sub_dy) ? (fx + ox + base_rad + 2) : (fx + ox + scan_rad)
	var/scan_y2 = (sub_dy < 0 && !sub_dx) ? (fy + oy + base_rad + 2) : (fy + oy + scan_rad)
	var/min_tx = clamp(min(origin.x - 1, floor((scan_x1 + 16) / ICON_SIZE_X) + 1), max(1, origin.x - 10), min(world.maxx, origin.x + 10))
	var/min_ty = clamp(min(origin.y - 1, floor((scan_y1 + 16) / ICON_SIZE_Y) + 1), max(1, origin.y - 10), min(world.maxy, origin.y + 10))
	var/max_tx = clamp(max(origin.x + 1, floor((scan_x2 + 16) / ICON_SIZE_X) + 1), max(1, origin.x - 10), min(world.maxx, origin.x + 10))
	var/max_ty = clamp(max(origin.y + 1, floor((scan_y2 + 16) / ICON_SIZE_Y) + 1), max(1, origin.y - 10), min(world.maxy, origin.y + 10))
	var/list/nearby_turfs = block(min_tx, min_ty, origin.z, max_tx, max_ty, origin.z)
	var/list/pass_cache = list()
	var/list/bridge_cache
	if(dmrun_icon_cache && dmrun_icon_cache["__dmrun_bridge_tick"] == world.time && islist(dmrun_icon_cache["__dmrun_bridge_cache"]))
		bridge_cache = dmrun_icon_cache["__dmrun_bridge_cache"]
		if(length(bridge_cache) >= 512)
			bridge_cache.Cut()
	else
		if(!dmrun_icon_cache)
			dmrun_icon_cache = list()
		bridge_cache = list()
		dmrun_icon_cache["__dmrun_bridge_tick"] = world.time
		dmrun_icon_cache["__dmrun_bridge_cache"] = bridge_cache
	var/list/obs_list = list()
	var/init_ccx = cur_ix + ox
	var/init_ccy = cur_iy + oy
	var/init_chk_r = max(0.001, eff_rad - 0.001)
	var/has_init_aabb_ov = FALSE

	for(var/turf/T as anything in nearby_turfs)
		if(orig_term_stair && T != origin)
			if(T == stair_exempt_turf)
				continue
			var/turf/stair_behind = get_step(T, REVERSE_DIR(orig_term_stair.dir))
			if(stair_behind && stair_behind != origin)
				var/obj/structure/stairs/par_stair = locate(/obj/structure/stairs) in stair_behind.contents
				if(par_stair && par_stair.dir == orig_term_stair.dir && par_stair.isTerminator())
					var/turf/par_up = get_step_multiz(stair_behind, orig_term_stair.dir | UP)
					if(istype(par_up) && !par_up.density)
						continue

		var/tx1 = (T.x - 1) * ICON_SIZE_X - 16
		var/ty1 = (T.y - 1) * ICON_SIZE_Y - 16
		var/tx2 = tx1 + ICON_SIZE_X
		var/ty2 = ty1 + ICON_SIZE_Y
		var/turf_in_scan = (scan_x1 < tx2 && scan_x2 > tx1 && scan_y1 < ty2 && scan_y2 > ty1)

		// 1. Blocking non-origin turfs with lazy ghost-vertex suppression.
		if(T != origin && turf_in_scan)
			var/t_pass = pass_cache[T]
			if(isnull(t_pass))
				t_pass = dmrun_can_pass_fast(T, src, get_dir(T, origin))
				pass_cache[T] = t_pass
			if(!t_pass)
				var/t_init_ov = dmrun_circle_overlaps_aabb(init_ccx, init_ccy, init_chk_r, tx1, ty1, tx2, ty2)
				if(t_init_ov)
					has_init_aabb_ov = TRUE
				obs_list[++obs_list.len] = list(T, FALSE, tx1, ty1, tx2, ty2, -1, FALSE, 0, t_init_ov, T)

		// 2. Blocking movables in T.contents (circular mobs/mechs + AABB/border obstacles).
		for(var/atom/movable/M as anything in T.contents)
			if(M == src)
				continue
			if(!M.density && !(M.flags_1 & ON_BORDER_1) && !nondense_tc[M.type])
				continue
			if(buckled_mobs && (M in buckled_mobs))
				continue
			if(M_src && M == M_src.buckled)
				continue
			if(M == moving_from_pull && M.pulling == src && (!density || !M.density))
				continue
			// Broadphase tile-bounds cull: stationary 1x1 movables strictly inside an out-of-scan turf
			// cannot reach the swept circle AABB (oversized-transform atoms on those turfs are caught in section 3).
			if(!turf_in_scan && !M.step_x && !M.step_y && M.bound_width <= ICON_SIZE_X && M.bound_height <= ICON_SIZE_Y && !istype(M, /obj/vehicle/sealed/car/speedwagon) && !istype(M, /obj/energy_ball))
				continue
			var/is_border = dmrun_is_directional_border(M)
			var/list/other_circle = (!is_border && (isliving(M) || istype(M, /obj/vehicle/sealed/mecha))) ? dmrun_mob_circle(M, (T.x - 1) * ICON_SIZE_X + M.step_x, (T.y - 1) * ICON_SIZE_Y + M.step_y) : null
			var/list/m_boxes = null
			if(other_circle)
				var/orad = other_circle[3]
				if(scan_x1 >= other_circle[1] + orad || scan_x2 <= other_circle[1] - orad || scan_y1 >= other_circle[2] + orad || scan_y2 <= other_circle[2] - orad)
					continue
			else
				m_boxes = is_border ? dmrun_pixel_boxes(M, (T.x - 1) * ICON_SIZE_X + M.step_x, (T.y - 1) * ICON_SIZE_Y + M.step_y, bridge_cache, TRUE) : dmrun_pixel_boxes(M, null, null, bridge_cache, FALSE)
				if(!m_boxes)
					continue
				var/any_in_scan = FALSE
				for(var/list/obox as anything in m_boxes)
					if(scan_x1 < obox[3] && scan_x2 > obox[1] && scan_y1 < obox[4] && scan_y2 > obox[2])
						any_in_scan = TRUE
						break
				if(!any_in_scan)
					continue
			var/check_dir = is_border ? M.dir : get_dir(M, src)
			var/can_pass_m = pass_cache[M]
			if(isnull(can_pass_m))
				can_pass_m = dmrun_can_pass_fast(M, src, check_dir)
				pass_cache[M] = can_pass_m
			if(can_pass_m && !density && length(buckled_mobs))
				for(var/mob/living/rider as anything in buckled_mobs)
					if(!rider || QDELETED(rider) || !rider.density)
						continue
					if(!dmrun_can_pass_fast(M, rider, check_dir))
						if(!ignore_mobswap && isliving(M))
							var/mob/living/L_other_r = M
							if(rider.move_intent != MOVE_INTENT_WALK && !L_other_r.buckled && !L_other_r.has_buckled_mobs() && rider.can_mobswap_with(L_other_r))
								continue
						can_pass_m = FALSE
						break
			if(can_pass_m)
				continue
			if(!ignore_mobswap && is_living_src && isliving(M))
				var/mob/living/L_other = M
				if(L_src.move_intent != MOVE_INTENT_WALK && !L_other.buckled && !L_other.has_buckled_mobs() && L_src.can_mobswap_with(L_other))
					continue
			if(other_circle)
				var/ocdx = init_ccx - other_circle[1]
				var/ocdy = init_ccy - other_circle[2]
				var/orsum = init_chk_r + other_circle[3]
				var/c_init_ov = (ocdx * ocdx + ocdy * ocdy < orsum * orsum)
				obs_list[++obs_list.len] = list(M, TRUE, other_circle[1], other_circle[2], other_circle[3], 0, 0, FALSE, 0, c_init_ov, null)
			else
				var/m_aligned = (!M.step_x && !M.step_y)
				for(var/list/obox as anything in m_boxes)
					if(!(scan_x1 < obox[3] && scan_x2 > obox[1] && scan_y1 < obox[4] && scan_y2 > obox[2]))
						continue
					var/b_init_ov = dmrun_circle_overlaps_aabb(init_ccx, init_ccy, init_chk_r, obox[1], obox[2], obox[3], obox[4])
					if(b_init_ov)
						has_init_aabb_ov = TRUE
					obs_list[++obs_list.len] = list(M, FALSE, obox[1], obox[2], obox[3], obox[4], m_aligned ? -1 : 0, is_border, M.dir, b_init_ov, m_aligned ? T : null)

	// 3. Oversized transformed blockers outside the scanned turf block (or culled on out-of-scan turfs in section 2).
	var/list/oversized_blockers = dmrun_get_oversized_atoms(origin.z, min_tx, min_ty, max_tx, max_ty, 1)
	if(length(oversized_blockers))
		for(var/atom/movable/OM as anything in oversized_blockers)
			if(OM == src || QDELETED(OM) || !isturf(OM.loc) || OM.z != origin.z)
				continue
			if(orig_term_stair && OM.loc == stair_exempt_turf)
				continue
			if(OM.x >= min_tx && OM.x <= max_tx && OM.y >= min_ty && OM.y <= max_ty)
				var/om_tx1 = (OM.x - 1) * ICON_SIZE_X - 16
				var/om_ty1 = (OM.y - 1) * ICON_SIZE_Y - 16
				if((scan_x1 < om_tx1 + ICON_SIZE_X && scan_x2 > om_tx1 && scan_y1 < om_ty1 + ICON_SIZE_Y && scan_y2 > om_ty1) || OM.step_x || OM.step_y || OM.bound_width > ICON_SIZE_X || OM.bound_height > ICON_SIZE_Y || istype(OM, /obj/vehicle/sealed/car/speedwagon) || istype(OM, /obj/energy_ball))
					continue
			if(!OM.density && !(OM.flags_1 & ON_BORDER_1) && !nondense_tc[OM.type])
				continue
			if(buckled_mobs && (OM in buckled_mobs))
				continue
			if(M_src && OM == M_src.buckled)
				continue
			if(OM == moving_from_pull && OM.pulling == src && (!density || !OM.density))
				continue
			var/om_is_border = dmrun_is_directional_border(OM)
			var/list/om_circle = (!om_is_border && (isliving(OM) || istype(OM, /obj/vehicle/sealed/mecha))) ? dmrun_mob_circle(OM) : null
			var/list/om_boxes = null
			if(om_circle)
				var/omr = om_circle[3]
				if(scan_x1 >= om_circle[1] + omr || scan_x2 <= om_circle[1] - omr || scan_y1 >= om_circle[2] + omr || scan_y2 <= om_circle[2] - omr)
					continue
			else
				om_boxes = dmrun_pixel_boxes(OM, null, null, bridge_cache, om_is_border)
				if(!om_boxes)
					continue
				var/om_in_scan = FALSE
				for(var/list/obox as anything in om_boxes)
					if(scan_x1 < obox[3] && scan_x2 > obox[1] && scan_y1 < obox[4] && scan_y2 > obox[2])
						om_in_scan = TRUE
						break
				if(!om_in_scan)
					continue
			var/om_check_dir = om_is_border ? OM.dir : get_dir(OM, src)
			var/can_pass_om = pass_cache[OM]
			if(isnull(can_pass_om))
				can_pass_om = dmrun_can_pass_fast(OM, src, om_check_dir)
				pass_cache[OM] = can_pass_om
			if(can_pass_om && !density && length(buckled_mobs))
				for(var/mob/living/rider_om as anything in buckled_mobs)
					if(!rider_om || QDELETED(rider_om) || !rider_om.density)
						continue
					if(!dmrun_can_pass_fast(OM, rider_om, om_check_dir))
						if(!ignore_mobswap && isliving(OM))
							var/mob/living/L_other_omr = OM
							if(rider_om.move_intent != MOVE_INTENT_WALK && !L_other_omr.buckled && !L_other_omr.has_buckled_mobs() && rider_om.can_mobswap_with(L_other_omr))
								continue
						can_pass_om = FALSE
						break
			if(can_pass_om)
				continue
			if(!ignore_mobswap && is_living_src && isliving(OM))
				var/mob/living/L_other_om = OM
				if(L_src.move_intent != MOVE_INTENT_WALK && !L_other_om.buckled && !L_other_om.has_buckled_mobs() && L_src.can_mobswap_with(L_other_om))
					continue
			if(om_circle)
				var/omdx = init_ccx - om_circle[1]
				var/omdy = init_ccy - om_circle[2]
				var/omrsum = init_chk_r + om_circle[3]
				var/om_c_ov = (omdx * omdx + omdy * omdy < omrsum * omrsum)
				obs_list[++obs_list.len] = list(OM, TRUE, om_circle[1], om_circle[2], om_circle[3], 0, 0, FALSE, 0, om_c_ov, null)
			else
				for(var/list/obox as anything in om_boxes)
					if(!(scan_x1 < obox[3] && scan_x2 > obox[1] && scan_y1 < obox[4] && scan_y2 > obox[2]))
						continue
					var/om_b_ov = dmrun_circle_overlaps_aabb(init_ccx, init_ccy, init_chk_r, obox[1], obox[2], obox[3], obox[4])
					if(om_b_ov)
						has_init_aabb_ov = TRUE
					obs_list[++obs_list.len] = list(OM, FALSE, obox[1], obox[2], obox[3], obox[4], 0, om_is_border, OM.dir, om_b_ov, null)

	var/rem_dx = sub_dx
	var/rem_dy = sub_dy

	// Prone giant squeeze damper: apply 0.65x speed when full base_rad would collide while eff_rad (14px) squeezes through.
	if(squeeze_candidate && length(obs_list) && max(abs(rem_dx), abs(rem_dy)) > 1)
		var/sq_ccx = fx + ox
		var/sq_ccy = fy + oy
		var/sq_pad = base_rad + 2
		var/sq_x1 = min(sq_ccx, sq_ccx + rem_dx) - sq_pad
		var/sq_y1 = min(sq_ccy, sq_ccy + rem_dy) - sq_pad
		var/sq_x2 = max(sq_ccx, sq_ccx + rem_dx) + sq_pad
		var/sq_y2 = max(sq_ccy, sq_ccy + rem_dy) + sq_pad
		for(var/list/sq_obs as anything in obs_list)
			if(sq_obs[2])
				var/sq_r = sq_obs[5]
				if(sq_x1 >= sq_obs[3] + sq_r || sq_x2 <= sq_obs[3] - sq_r || sq_y1 >= sq_obs[4] + sq_r || sq_y2 <= sq_obs[4] - sq_r)
					continue
			else
				if(sq_x1 >= sq_obs[5] || sq_x2 <= sq_obs[3] || sq_y1 >= sq_obs[6] || sq_y2 <= sq_obs[4])
					continue
				if(sq_obs[7] < 0)
					sq_obs[7] = sq_obs[11] ? dmrun_ghost_mask_for_box(sq_obs[11], sq_obs[3], sq_obs[4], sq_obs[5], sq_obs[6], sq_obs[8], sq_obs[9], src, nondense_tc, pass_cache, orig_term_stair, stair_exempt_turf, bridge_cache) : 0
			var/list/sq_hit = sq_obs[2] ? dmrun_sweep_circle_circle(sq_ccx, sq_ccy, rem_dx, rem_dy, base_rad, sq_obs[3], sq_obs[4], sq_obs[5]) : dmrun_sweep_circle_aabb(sq_ccx, sq_ccy, rem_dx, rem_dy, base_rad, sq_obs[3], sq_obs[4], sq_obs[5], sq_obs[6], sq_obs[7])
			if(sq_hit && sq_hit[1] < 1 && -(rem_dx * sq_hit[2] + rem_dy * sq_hit[3]) > 0.0001)
				rem_dx *= 0.65
				rem_dy *= 0.65
				break

	// 2D Move-and-Slide Loop (up to 3 tangent-projection iterations).
	var/atom/primary_blocker = null
	var/primary_nx = 0
	var/primary_ny = 0
	var/primary_dot = -1
	var/primary_hit_kind = 0
	var/primary_is_door = FALSE
	var/primary_is_border = FALSE
	var/last_hit_nx = 0
	var/last_hit_ny = 0
	var/out_nx = 0
	var/out_ny = 0
	var/hit_corner = FALSE

	if(!length(obs_list))
		fx += rem_dx
		fy += rem_dy
	else
		for(var/slide_iter in 1 to 3)
			var/rem_len = sqrt(rem_dx * rem_dx + rem_dy * rem_dy)
			if(rem_len < 0.01)
				break
			var/cur_ccx = fx + ox
			var/cur_ccy = fy + oy
			var/sw_pad = eff_rad + 2
			var/sw_x1 = min(cur_ccx, cur_ccx + rem_dx) - sw_pad
			var/sw_y1 = min(cur_ccy, cur_ccy + rem_dy) - sw_pad
			var/sw_x2 = max(cur_ccx, cur_ccx + rem_dx) + sw_pad
			var/sw_y2 = max(cur_ccy, cur_ccy + rem_dy) + sw_pad
			var/best_toi = 1
			var/best_nx = 0
			var/best_ny = 0
			var/best_opp = -1
			var/best_hit_kind = 0
			var/best_is_border = FALSE
			var/atom/best_atom = null

			for(var/list/obs as anything in obs_list)
				if(obs[2])
					var/orad_sw = obs[5]
					if(sw_x1 >= obs[3] + orad_sw || sw_x2 <= obs[3] - orad_sw || sw_y1 >= obs[4] + orad_sw || sw_y2 <= obs[4] - orad_sw)
						continue
				else
					if(sw_x1 >= obs[5] || sw_x2 <= obs[3] || sw_y1 >= obs[6] || sw_y2 <= obs[4])
						continue
					if(obs[7] < 0)
						obs[7] = obs[11] ? dmrun_ghost_mask_for_box(obs[11], obs[3], obs[4], obs[5], obs[6], obs[8], obs[9], src, nondense_tc, pass_cache, orig_term_stair, stair_exempt_turf, bridge_cache) : 0
				var/atom/obs_atom = obs[1]
				var/list/hit = obs[2] ? dmrun_sweep_circle_circle(cur_ccx, cur_ccy, rem_dx, rem_dy, eff_rad, obs[3], obs[4], obs[5]) : dmrun_sweep_circle_aabb(cur_ccx, cur_ccy, rem_dx, rem_dy, eff_rad, obs[3], obs[4], obs[5], obs[6], obs[7])
				if(!hit)
					// Thin directional border safety net: if initially overlapping past the 1px slab midpoint,
					// dmrun_sweep_circle_aabb's escape normal can point through the border; block crossing anyway.
					if(obs[8] && obs[10] && ((obs[5] - obs[3]) <= 8 || (obs[6] - obs[4]) <= 8))
						var/bnx = 0
						var/bny = 0
						if((obs[5] - obs[3]) <= 8)
							if(obs[9] & EAST)
								bnx = (origin.x > obs_atom.x) ? 1 : -1
							else if(obs[9] & WEST)
								bnx = (origin.x < obs_atom.x) ? -1 : 1
						else
							if(obs[9] & NORTH)
								bny = (origin.y > obs_atom.y) ? 1 : -1
							else if(obs[9] & SOUTH)
								bny = (origin.y < obs_atom.y) ? -1 : 1
						if(-(rem_dx * bnx + rem_dy * bny) > 0.0001)
							hit = list(0, bnx, bny, 2)
					if(!hit)
						continue
				var/toi = hit[1]
				if(toi >= 1)
					continue
				var/nx = hit[2]
				var/ny = hit[3]
				var/hkind = hit[4]
				if(hkind == 1 && (abs(nx) <= 0.01 || abs(ny) <= 0.01))
					// Ghost-vertex corner projected onto a cardinal wall face normal behaves as a flat face hit.
					hkind = 0
				if(hkind == 2)
					if(obs[8] && ((obs[5] - obs[3]) <= 8 || (obs[6] - obs[4]) <= 8))
						// Enforce thin directional border blocking side so initial overlap can back out but never phase through.
						if((obs[5] - obs[3]) <= 8)
							if(obs[9] & EAST)
								nx = (origin.x > obs_atom.x) ? 1 : -1
								ny = 0
							else if(obs[9] & WEST)
								nx = (origin.x < obs_atom.x) ? -1 : 1
								ny = 0
						else
							if(obs[9] & NORTH)
								nx = 0
								ny = (origin.y > obs_atom.y) ? 1 : -1
							else if(obs[9] & SOUTH)
								nx = 0
								ny = (origin.y < obs_atom.y) ? -1 : 1
					else if(!obs[8] && !isturf(obs_atom) && obs_atom.loc == origin)
						if(!obs[2] && cur_ccx >= obs[3] && cur_ccx <= obs[5] && cur_ccy >= obs[4] && cur_ccy <= obs[6])
							continue
						if(obs[2])
							var/edx_c = cur_ccx - obs[3]
							var/edy_c = cur_ccy - obs[4]
							if(edx_c * edx_c + edy_c * edy_c <= obs[5] * obs[5])
								continue
				var/opp = -(rem_dx * nx + rem_dy * ny)
				if(opp <= 0.0001)
					continue
				var/obs_is_border = !!obs[8]
				var/is_better = FALSE
				if(!best_atom || toi < best_toi - 0.0001)
					is_better = TRUE
				else if(abs(toi - best_toi) <= 0.0001)
					if(opp > best_opp + 0.001)
						is_better = TRUE
					else if(abs(opp - best_opp) <= 0.001)
						if((hkind == 0 && best_hit_kind != 0) || (isturf(best_atom) && !isturf(obs_atom)))
							is_better = TRUE
						else if(hkind == best_hit_kind && !isturf(obs_atom) && !isturf(best_atom))
							if((obs_is_border && !best_is_border) || (obs_is_border == best_is_border && obs_atom.layer > best_atom.layer))
								is_better = TRUE
				if(is_better)
					best_toi = toi
					best_nx = nx
					best_ny = ny
					best_opp = opp
					best_hit_kind = hkind
					best_is_border = obs_is_border
					best_atom = obs_atom

			if(!best_atom)
				fx += rem_dx
				fy += rem_dy
				break

			var/skin_t = min(best_toi, 0.02 / max(0.001, rem_len))
			var/adv_t = max(0, best_toi - skin_t)
			fx += rem_dx * adv_t
			fy += rem_dy * adv_t
			last_hit_nx = best_nx
			last_hit_ny = best_ny
			out_nx += best_nx
			out_ny += best_ny
			if(best_hit_kind == 1 && abs(best_nx) > 0.01 && abs(best_ny) > 0.01)
				hit_corner = TRUE

			var/hit_dot = -(in_ux * best_nx + in_uy * best_ny)
			var/hit_is_door = istype(best_atom, /obj/machinery/door) || istype(best_atom, /obj/structure/mineral_door)
			var/replace_primary = FALSE
			if(!primary_blocker)
				replace_primary = TRUE
			else if(hit_is_door && !primary_is_door && hit_dot >= 0.35 && !dmrun_is_lethal_bump_hazard(primary_blocker))
				replace_primary = TRUE
			else if(hit_dot > primary_dot + 0.05 && !(primary_is_door && primary_dot >= 0.35 && isturf(best_atom)))
				replace_primary = TRUE
			else if(isturf(primary_blocker) && !isturf(best_atom) && hit_dot >= primary_dot - 0.05)
				replace_primary = TRUE
			else if(!isturf(primary_blocker) && !isturf(best_atom) && best_atom.loc == primary_blocker.loc && abs(hit_dot - primary_dot) <= 0.05 && ((best_is_border && !primary_is_border) || (best_is_border == primary_is_border && best_atom.layer > primary_blocker.layer)))
				replace_primary = TRUE
			if(replace_primary)
				primary_blocker = best_atom
				primary_nx = best_nx
				primary_ny = best_ny
				primary_dot = hit_dot
				primary_hit_kind = best_hit_kind
				primary_is_door = hit_is_door
				primary_is_border = best_is_border

			rem_dx *= (1 - best_toi)
			rem_dy *= (1 - best_toi)
			var/vn = rem_dx * best_nx + rem_dy * best_ny
			if(vn < 0)
				rem_dx -= vn * best_nx
				rem_dy -= vn * best_ny
			if(rem_dx * in_ux + rem_dy * in_uy <= 0.01 || (rem_dx * rem_dx + rem_dy * rem_dy) < 0.04)
				break

	fx = clamp(fx, -16, max_wx)
	fy = clamp(fy, -16, max_wy)

	// Outward-safe integer snap: prefer nearest integer; if rounding causes micro-penetration, pick closest non-penetrating neighbor biased along outward normal.
	var/ix = clamp(floor(fx + 0.5), -16, max_wx)
	var/iy = clamp(floor(fy + 0.5), -16, max_wy)
	if(length(obs_list) && dmrun_circle_hits_obs_list(ix + ox, iy + oy, eff_rad, obs_list))
		var/x_lo = clamp(floor(fx), -16, max_wx)
		var/x_hi = clamp(ceil(fx), -16, max_wx)
		var/y_lo = clamp(floor(fy), -16, max_wy)
		var/y_hi = clamp(ceil(fy), -16, max_wy)
		var/snx = (out_nx > 0.01) ? 1 : ((out_nx < -0.01) ? -1 : 0)
		var/sny = (out_ny > 0.01) ? 1 : ((out_ny < -0.01) ? -1 : 0)
		var/list/cand_pts = list(
			list(snx > 0 ? x_hi : (snx < 0 ? x_lo : ix), sny > 0 ? y_hi : (sny < 0 ? y_lo : iy)),
			list(x_lo, y_lo),
			list(x_hi, y_lo),
			list(x_lo, y_hi),
			list(x_hi, y_hi),
		)
		if(snx)
			cand_pts[++cand_pts.len] = list(clamp(ix + snx, -16, max_wx), iy)
		if(sny)
			cand_pts[++cand_pts.len] = list(ix, clamp(iy + sny, -16, max_wy))
		if(snx && sny)
			cand_pts[++cand_pts.len] = list(clamp(ix + snx, -16, max_wx), clamp(iy + sny, -16, max_wy))
		var/best_snap_x = cur_ix
		var/best_snap_y = cur_iy
		var/best_snap_d2 = INFINITY
		for(var/list/pt as anything in cand_pts)
			var/px = pt[1]
			var/py = pt[2]
			var/ddx = px - fx
			var/ddy = py - fy
			var/d2 = ddx * ddx + ddy * ddy
			if(d2 >= best_snap_d2)
				continue
			if(!dmrun_circle_hits_obs_list(px + ox, py + oy, eff_rad, obs_list))
				best_snap_d2 = d2
				best_snap_x = px
				best_snap_y = py
		// Straight-corridor seam deadlock guard: when slightly embedded in a straight wall/border at step start
		// and sliding parallel across a ghosted tile seam onto the next collinear wall tile, either eject cleanly
		// perpendicular out of the wall (<=6px) or accept the collinear slide if squeezed from both sides.
		if(best_snap_d2 >= INFINITY && has_init_aabb_ov && (ix != cur_ix || iy != cur_iy))
			var/all_collinear = TRUE
			var/dep_ix = ix
			var/dep_iy = iy
			var/need_dep = FALSE
			var/cand_ccx = ix + ox
			var/cand_ccy = iy + oy
			for(var/list/cobs as anything in obs_list)
				if(cobs[10])
					continue
				if(cobs[2])
					var/cdx_c = cand_ccx - cobs[3]
					var/cdy_c = cand_ccy - cobs[4]
					var/rsum_c = init_chk_r + cobs[5]
					if(cdx_c * cdx_c + cdy_c * cdy_c < rsum_c * rsum_c)
						all_collinear = FALSE
						break
					continue
				if(!dmrun_circle_overlaps_aabb(cand_ccx, cand_ccy, init_chk_r, cobs[3], cobs[4], cobs[5], cobs[6]))
					continue
				if(cobs[7] < 0)
					cobs[7] = cobs[11] ? dmrun_ghost_mask_for_box(cobs[11], cobs[3], cobs[4], cobs[5], cobs[6], cobs[8], cobs[9], src, nondense_tc, pass_cache, orig_term_stair, stair_exempt_turf, bridge_cache) : 0
				var/cmask = cobs[7]
				var/is_collinear_seam = FALSE
				if(cmask)
					for(var/list/iobs as anything in obs_list)
						if(!iobs[10] || iobs[2])
							continue
						if(((cmask & WEST) && iobs[5] == cobs[3] && ix > cur_ix) || ((cmask & EAST) && iobs[3] == cobs[5] && ix < cur_ix))
							if(iobs[4] == cobs[4] && init_ccy < cobs[4] && cand_ccy <= init_ccy)
								is_collinear_seam = TRUE
								var/clear_y_n = clamp(floor(cobs[4] - eff_rad - oy), -16, max_wy)
								if(clear_y_n < dep_iy && (dep_iy - clear_y_n) <= 6)
									dep_iy = clear_y_n
									need_dep = TRUE
								break
							if(iobs[6] == cobs[6] && init_ccy > cobs[6] && cand_ccy >= init_ccy)
								is_collinear_seam = TRUE
								var/clear_y_s = clamp(ceil(cobs[6] + eff_rad - oy), -16, max_wy)
								if(clear_y_s > dep_iy && (clear_y_s - dep_iy) <= 6)
									dep_iy = clear_y_s
									need_dep = TRUE
								break
						if(((cmask & SOUTH) && iobs[6] == cobs[4] && iy > cur_iy) || ((cmask & NORTH) && iobs[4] == cobs[6] && iy < cur_iy))
							if(iobs[3] == cobs[3] && init_ccx < cobs[3] && cand_ccx <= init_ccx)
								is_collinear_seam = TRUE
								var/clear_x_e = clamp(floor(cobs[3] - eff_rad - ox), -16, max_wx)
								if(clear_x_e < dep_ix && (dep_ix - clear_x_e) <= 6)
									dep_ix = clear_x_e
									need_dep = TRUE
								break
							if(iobs[5] == cobs[5] && init_ccx > cobs[5] && cand_ccx >= init_ccx)
								is_collinear_seam = TRUE
								var/clear_x_w = clamp(ceil(cobs[5] + eff_rad - ox), -16, max_wx)
								if(clear_x_w > dep_ix && (clear_x_w - dep_ix) <= 6)
									dep_ix = clear_x_w
									need_dep = TRUE
								break
				if(!is_collinear_seam)
					all_collinear = FALSE
					break
			if(all_collinear)
				var/dep_clear = FALSE
				if(need_dep)
					dep_clear = TRUE
					var/dep_ccx = dep_ix + ox
					var/dep_ccy = dep_iy + oy
					for(var/list/dobs as anything in obs_list)
						if(dobs[2])
							var/ddx_d = dep_ccx - dobs[3]
							var/ddy_d = dep_ccy - dobs[4]
							var/rsum_d = init_chk_r + dobs[5]
							if(ddx_d * ddx_d + ddy_d * ddy_d < rsum_d * rsum_d)
								dep_clear = FALSE
								break
						else if(dmrun_circle_overlaps_aabb(dep_ccx, dep_ccy, init_chk_r, dobs[3], dobs[4], dobs[5], dobs[6]))
							dep_clear = FALSE
							break
				if(dep_clear)
					best_snap_x = dep_ix
					best_snap_y = dep_iy
				else
					best_snap_x = ix
					best_snap_y = iy
		ix = best_snap_x
		iy = best_snap_y

	// Commit integer displacement to BYOND step_x/step_y & Move() tile crossings.
	var/origin_cx = (origin.x - 1) * ICON_SIZE_X
	var/origin_cy = (origin.y - 1) * ICON_SIZE_Y
	var/new_offset_x = ix - origin_cx
	var/new_offset_y = iy - origin_cy
	if(ix != cur_ix || iy != cur_iy)
		var/half_w = ICON_SIZE_X / 2
		var/half_h = ICON_SIZE_Y / 2
		var/crossing_dir = (new_offset_x >= half_w ? EAST : new_offset_x < -half_w ? WEST : NONE) | (new_offset_y >= half_h ? NORTH : new_offset_y < -half_h ? SOUTH : NONE)
		if(!crossing_dir)
			dmrun_apply_cell_step(new_offset_x, new_offset_y, FALSE, ox, oy, base_rad, is_over)
		else if(!ISDIAGONALDIR(crossing_dir))
			var/turf/destination = get_step(origin, crossing_dir)
			if(destination)
				var/step_stride = max(abs(ix - cur_ix), abs(iy - cur_iy))
				dmrun_step_destination = destination
				dmrun_step_origin = origin
				dmrun_previous_step_x = step_x
				dmrun_previous_step_y = step_y
				dmrun_partial_step_dir = NONE
				dmrun_step_x = new_offset_x - (destination.x - origin.x) * ICON_SIZE_X
				dmrun_step_y = new_offset_y - (destination.y - origin.y) * ICON_SIZE_Y
				dmrun_pixel_step_verified = TRUE
				dmrun_suppress_step_effects = dmrun_step_travel + step_stride < ICON_SIZE_ALL
				dmrun_cross_cell(destination, crossing_dir, FALSE)
				if(loc == destination)
					dmrun_step_travel = min(ICON_SIZE_ALL, dmrun_step_travel + step_stride - (dmrun_suppress_step_effects ? 0 : ICON_SIZE_ALL))
				dmrun_suppress_step_effects = FALSE
				dmrun_pixel_step_verified = FALSE
				dmrun_step_destination = null
				dmrun_step_origin = null
				if(!QDELETED(src) && isturf(loc) && loc != origin)
					dmrun_probe_hazards(cur_ix, cur_iy, origin)
		else
			// Diagonal crossing: decompose into 2 verified cardinal hops through the clear flank so Move() never
			// probes a solid wall/SM flank or fails due to unverified intermediate turf Enter().
			var/x_dir = crossing_dir & (EAST | WEST)
			var/y_dir = crossing_dir & (NORTH | SOUTH)
			var/turf/T_x = get_step(origin, x_dir)
			var/turf/T_y = get_step(origin, y_dir)
			var/turf/destination = get_step(origin, crossing_dir)
			var/x_bound = (x_dir == EAST) ? (origin_cx + half_w) : (origin_cx - half_w)
			var/y_bound = (y_dir == NORTH) ? (origin_cy + half_h) : (origin_cy - half_h)
			var/tx_cross = (ix != cur_ix) ? clamp((x_bound - cur_ix) / (ix - cur_ix), 0, 1) : 1
			var/ty_cross = (iy != cur_iy) ? clamp((y_bound - cur_iy) / (iy - cur_iy), 0, 1) : 1
			var/mid_y_tx = clamp(floor(cur_iy + (iy - cur_iy) * tx_cross + 0.5), origin_cy - half_h, origin_cy + half_h - 1)
			var/mid_x_ty = clamp(floor(cur_ix + (ix - cur_ix) * ty_cross + 0.5), origin_cx - half_w, origin_cx + half_w - 1)
			var/tx_clear = FALSE
			if(T_x)
				if(orig_term_stair && T_x == stair_exempt_turf)
					tx_clear = TRUE
				else if(!T_x.density && dmrun_can_pass_fast(T_x, src, REVERSE_DIR(x_dir)) && !dmrun_circle_hits_obs_list(ix + ox, mid_y_tx + oy, eff_rad, obs_list))
					tx_clear = TRUE
			var/ty_clear = FALSE
			if(T_y)
				if(orig_term_stair && T_y == stair_exempt_turf)
					ty_clear = TRUE
				else if(!T_y.density && dmrun_can_pass_fast(T_y, src, REVERSE_DIR(y_dir)) && !dmrun_circle_hits_obs_list(mid_x_ty + ox, iy + oy, eff_rad, obs_list))
					ty_clear = TRUE
			var/turf/hop1_turf = null
			var/hop1_dir = NONE
			var/hop2_dir = NONE
			var/hop1_wx = 0
			var/hop1_wy = 0
			if(tx_clear && ty_clear)
				var/prefer_tx = (tx_cross <= ty_cross)
				if(abs(tx_cross - ty_cross) < 0.05)
					var/tx_haz = dmrun_turf_hazard_mask(T_x, src)
					var/ty_haz = dmrun_turf_hazard_mask(T_y, src)
					if(tx_haz && !ty_haz)
						prefer_tx = FALSE
					else if(!tx_haz && ty_haz)
						prefer_tx = TRUE
				if(prefer_tx)
					hop1_turf = T_x
					hop1_dir = x_dir
					hop2_dir = y_dir
					hop1_wx = ix
					hop1_wy = mid_y_tx
				else
					hop1_turf = T_y
					hop1_dir = y_dir
					hop2_dir = x_dir
					hop1_wx = mid_x_ty
					hop1_wy = iy
			else if(tx_clear)
				hop1_turf = T_x
				hop1_dir = x_dir
				hop2_dir = y_dir
				hop1_wx = ix
				hop1_wy = mid_y_tx
			else if(ty_clear)
				hop1_turf = T_y
				hop1_dir = y_dir
				hop2_dir = x_dir
				hop1_wx = mid_x_ty
				hop1_wy = iy
			if(hop1_turf && destination)
				dmrun_step_destination = hop1_turf
				dmrun_step_origin = origin
				dmrun_previous_step_x = step_x
				dmrun_previous_step_y = step_y
				dmrun_partial_step_dir = NONE
				dmrun_step_x = hop1_wx - (hop1_turf.x - 1) * ICON_SIZE_X
				dmrun_step_y = hop1_wy - (hop1_turf.y - 1) * ICON_SIZE_Y
				dmrun_pixel_step_verified = TRUE
				dmrun_suppress_step_effects = TRUE
				dmrun_cross_cell(hop1_turf, hop1_dir, FALSE)
				dmrun_suppress_step_effects = FALSE
				dmrun_pixel_step_verified = FALSE
				dmrun_step_destination = null
				dmrun_step_origin = null
				if(!QDELETED(src) && isturf(loc) && loc != origin)
					dmrun_probe_hazards(cur_ix, cur_iy, origin)
				if(!QDELETED(src) && loc == hop1_turf)
					var/hop1_ix = dmrun_pixel_x(src)
					var/hop1_iy = dmrun_pixel_y(src)
					var/diag_stride = max(abs(ix - cur_ix), abs(iy - cur_iy))
					dmrun_step_destination = destination
					dmrun_step_origin = hop1_turf
					dmrun_previous_step_x = step_x
					dmrun_previous_step_y = step_y
					dmrun_partial_step_dir = NONE
					dmrun_step_x = ix - (destination.x - 1) * ICON_SIZE_X
					dmrun_step_y = iy - (destination.y - 1) * ICON_SIZE_Y
					dmrun_pixel_step_verified = TRUE
					dmrun_suppress_step_effects = dmrun_step_travel + diag_stride < ICON_SIZE_ALL
					dmrun_cross_cell(destination, hop2_dir, FALSE)
					if(loc == destination)
						dmrun_step_travel = min(ICON_SIZE_ALL, dmrun_step_travel + diag_stride - (dmrun_suppress_step_effects ? 0 : ICON_SIZE_ALL))
					dmrun_suppress_step_effects = FALSE
					dmrun_pixel_step_verified = FALSE
					dmrun_step_destination = null
					dmrun_step_origin = null
					if(!QDELETED(src) && isturf(loc) && loc != hop1_turf)
						dmrun_probe_hazards(hop1_ix, hop1_iy, hop1_turf)
			else
				var/clamped_ox = clamp(new_offset_x, -half_w, half_w - 1)
				var/clamped_oy = clamp(new_offset_y, -half_h, half_h - 1)
				if((clamped_ox != step_x || clamped_oy != step_y) && !dmrun_circle_hits_obs_list(origin_cx + clamped_ox + ox, origin_cy + clamped_oy + oy, eff_rad, obs_list))
					dmrun_apply_cell_step(clamped_ox, clamped_oy, FALSE, ox, oy, base_rad, is_over)

	if(QDELETED(src) || !isturf(loc) || z != start_z)
		dmrun_clear_subpx_residual(src)
		return list(0, 0, primary_blocker, primary_nx, primary_ny, primary_dot, primary_hit_kind, hit_corner)

	var/actual_ix = dmrun_pixel_x(src)
	var/actual_iy = dmrun_pixel_y(src)
	var/moved_dx = actual_ix - cur_ix
	var/moved_dy = actual_iy - cur_iy

	// Persist clamped sub-pixel residual only when moving smoothly; clear when stopped/blocked or rejected.
	if((moved_dx || moved_dy) && actual_ix == ix && actual_iy == iy)
		var/new_rx = clamp(fx - ix, -0.49, 0.49)
		var/new_ry = clamp(fy - iy, -0.49, 0.49)
		if(abs(last_hit_nx) > 0.99)
			new_rx = 0
		if(abs(last_hit_ny) > 0.99)
			new_ry = 0
		if(abs(new_rx) < 0.005)
			new_rx = 0
		if(abs(new_ry) < 0.005)
			new_ry = 0
		if(new_rx || new_ry)
			if(!dmrun_icon_cache)
				dmrun_icon_cache = list()
			subpx_map = dmrun_icon_cache["__dmrun_subpx"]
			if(!islist(subpx_map))
				subpx_map = list()
				dmrun_icon_cache["__dmrun_subpx"] = subpx_map
			else if(length(subpx_map) >= 512)
				subpx_map.Cut()
			subpx_map[self_ref] = list(new_rx, new_ry, ix, iy, start_z)
		else
			dmrun_clear_subpx_residual(src)
	else
		dmrun_clear_subpx_residual(src)

	return list(moved_dx, moved_dy, primary_blocker, primary_nx, primary_ny, primary_dot, primary_hit_kind, hit_corner)

/// SS14-modeled 2D circle move-and-slide driver for living mobs and single-tile mechs.
/// Substeps to <=12px per axis, applies cardinal doorway corner assist on flat-face hits,
/// and gates Bump() by incidence angle (head-on >=0.70, doors >=0.35, lethal flat-face graze >=0.72).
/// Returns TRUE when the mover slid or nudged around a corner.
/atom/movable/proc/dmrun_move_and_slide_circle(delta_x, delta_y, update_direction = TRUE, ignore_mobswap = FALSE, suppress_bump = FALSE, atom/prev_blocker = null, allow_corner_assist = null, mc_ox = null, mc_oy = null, mc_rad = null, mc_over = FALSE)
	if(!isturf(loc) || QDELETED(src) || (!delta_x && !delta_y))
		return FALSE
	var/turf/start_loc = loc
	var/start_z = start_loc.z
	var/in_len = sqrt(delta_x * delta_x + delta_y * delta_y)
	if(in_len <= 0)
		return FALSE
	var/in_ux = delta_x / in_len
	var/in_uy = delta_y / in_len
	var/cardinal = (delta_x != 0) != (delta_y != 0)
	var/is_living_src = isliving(src)
	var/list/nondense_tc = dmrun_nondense_blocker_typecache || dmrun_get_nondense_blocker_typecache()

	var/allow_corner_nudge
	if(isnull(allow_corner_assist))
		allow_corner_nudge = update_direction && !suppress_bump && !ignore_mobswap && !moving_from_pull && (is_living_src || istype(src, /obj/vehicle))
	else
		allow_corner_nudge = allow_corner_assist && !suppress_bump && !anchored && !isobserver(src) && !(movement_type & PHASING)
	var/allow_movable_corner = (allow_corner_assist == TRUE)
	var/voluntary_sm_guard = (is_living_src && !dmrun_is_ai_mob(src) && update_direction && !suppress_bump && !ignore_mobswap && !moving_from_pull && !inertia_moving && !throwing && !(movement_type & PHASING))
	var/corner_slid = FALSE

	var/max_comp = max(abs(delta_x), abs(delta_y))
	var/steps = max(1, ceil(max_comp / 12))
	var/done_x = 0
	var/done_y = 0
	for(var/step_i in 1 to steps)
		if(QDELETED(src) || !isturf(loc) || z != start_z)
			break
		var/target_dx = round(delta_x * step_i / steps, 1)
		var/target_dy = round(delta_y * step_i / steps, 1)
		var/sub_dx = target_dx - done_x
		var/sub_dy = target_dy - done_y
		done_x = target_dx
		done_y = target_dy
		if(!sub_dx && !sub_dy)
			continue

		var/list/res = dmrun_circle_substep(sub_dx, sub_dy, in_ux, in_uy, start_z, ignore_mobswap, nondense_tc, mc_ox, mc_oy, mc_rad, mc_over)
		if(!res || QDELETED(src) || !isturf(loc) || z != start_z)
			break
		var/moved_dx = res[1]
		var/moved_dy = res[2]
		if(moved_dx || moved_dy)
			mc_rad = null
		var/atom/primary_blocker = res[3]
		var/primary_nx = res[4]
		var/primary_ny = res[5]
		var/primary_dot = res[6]
		var/primary_hit_kind = res[7]
		var/hit_corner = res[8]
		if(hit_corner && (moved_dx || moved_dy))
			corner_slid = TRUE

		var/retry_suppress = FALSE
		// Cardinal flat-face doorway/corner assist: when pressing straight cardinally into the outer lip
		// of a wall/fence/grille/doorframe next to an open lane, nudge sideways into the lane (respecting hazard safety).
		if(primary_blocker && allow_corner_nudge && cardinal && primary_hit_kind == 0 && ((sub_dx && !moved_dy) || (sub_dy && !moved_dx)))
			var/rem_fwd_x = sub_dx ? (sub_dx - moved_dx) : 0
			var/rem_fwd_y = sub_dy ? (sub_dy - moved_dy) : 0
			if(rem_fwd_x || rem_fwd_y)
				var/nudge = dmrun_corner_nudge_delta(rem_fwd_x, rem_fwd_y, primary_blocker, ignore_mobswap, allow_movable_corner)
				if(nudge)
					var/nudge_budget = clamp(ceil(max(abs(sub_dx), abs(sub_dy)) * 1.25), 4, 12)
					var/nudge_step = clamp(nudge, -nudge_budget, nudge_budget)
					var/nudge_dx = sub_dx ? 0 : nudge_step
					var/nudge_dy = sub_dx ? nudge_step : 0
					var/nudge_ux = nudge_dx ? (nudge_dx > 0 ? 1 : -1) : 0
					var/nudge_uy = nudge_dy ? (nudge_dy > 0 ? 1 : -1) : 0
					var/list/nres = dmrun_circle_substep(nudge_dx, nudge_dy, nudge_ux, nudge_uy, start_z, ignore_mobswap, nondense_tc, mc_ox, mc_oy, mc_rad, mc_over)
					if(!nres || QDELETED(src) || !isturf(loc) || z != start_z)
						break
					var/perp_moved = sub_dx ? nres[2] : nres[1]
					if(perp_moved)
						mc_rad = null
						corner_slid = TRUE
						moved_dx += nres[1]
						moved_dy += nres[2]
						retry_suppress = (abs(perp_moved) < abs(nudge) && abs(perp_moved) >= abs(nudge_step))
						var/list/rres = dmrun_circle_substep(rem_fwd_x, rem_fwd_y, in_ux, in_uy, start_z, ignore_mobswap, nondense_tc)
						if(!rres || QDELETED(src) || !isturf(loc) || z != start_z)
							break
						moved_dx += rres[1]
						moved_dy += rres[2]
						primary_blocker = rres[3]
						primary_nx = rres[4]
						primary_ny = rres[5]
						primary_dot = rres[6]
						primary_hit_kind = rres[7]

		if(primary_blocker && !QDELETED(src))
			dmrun_last_pixel_blocker = primary_blocker
			if(!suppress_bump && !retry_suppress)
				var/moved_mag = sqrt(moved_dx * moved_dx + moved_dy * moved_dy)
				var/is_door_blk = istype(primary_blocker, /obj/machinery/door) || istype(primary_blocker, /obj/structure/mineral_door)
				var/is_corner_slide = (!is_door_blk && primary_hit_kind == 1 && moved_mag > 0 && abs(primary_nx) > 0.01 && abs(primary_ny) > 0.01)
				var/dot_thresh = is_door_blk ? 0.35 : ((voluntary_sm_guard && dmrun_is_lethal_bump_hazard(primary_blocker)) ? (is_corner_slide ? 0.95 : 0.72) : (is_corner_slide ? 0.90 : 0.70))
				if(!moved_mag || primary_dot >= dot_thresh)
					mc_rad = null
					var/bump_rem_x = sub_dx - moved_dx
					var/bump_rem_y = sub_dy - moved_dy
					dmrun_emit_pixel_bump(primary_blocker, cardinal ? (!!sub_dx) : null, bump_rem_x, bump_rem_y, prev_blocker, voluntary_sm_guard)
					if(QDELETED(src) || !isturf(loc) || z != start_z)
						break
		if(suppress_bump && dmrun_last_pixel_blocker)
			break

	return corner_slid

/atom/movable/proc/dmrun_step_pixels(delta_x, delta_y, update_direction = TRUE, ignore_mobswap = FALSE, suppress_bump = FALSE, allow_corner_assist = null)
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

	var/corner_nudged = FALSE
	var/list/init_mc = (!isobserver(src) && !(movement_type & PHASING)) ? dmrun_mob_circle(src, start_px, start_py) : null
	if(init_mc)
		corner_nudged = dmrun_move_and_slide_circle(delta_x, delta_y, update_direction, ignore_mobswap, suppress_bump, prev_blocker, allow_corner_assist, init_mc[1] - start_px, init_mc[2] - start_py, init_mc[3], (length(init_mc) >= 4) ? init_mc[4] : FALSE)
	else
		var/allow_corner_nudge
		if(isnull(allow_corner_assist))
			allow_corner_nudge = update_direction && !suppress_bump && !ignore_mobswap && !moving_from_pull && (isliving(src) || istype(src, /obj/vehicle))
		else
			allow_corner_nudge = allow_corner_assist && !suppress_bump && !anchored && !isobserver(src) && !(movement_type & PHASING)
		var/allow_movable_corner = (allow_corner_assist == TRUE)
		var/voluntary_sm_guard = (isliving(src) && !dmrun_is_ai_mob(src) && update_direction && !suppress_bump && !ignore_mobswap && !moving_from_pull && !inertia_moving && !throwing && !(movement_type & PHASING))
		var/cardinal = (delta_x != 0) != (delta_y != 0)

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

			if(allow_corner_nudge && cardinal)
				var/pre_x = dmrun_pixel_x(src)
				var/pre_y = dmrun_pixel_y(src)
				dmrun_last_pixel_blocker = null
				if(sub_dx)
					dmrun_sweep_axis(sub_dx, 0, FALSE, ignore_mobswap, TRUE, prev_blocker, voluntary_sm_guard)
				else
					dmrun_sweep_axis(0, sub_dy, FALSE, ignore_mobswap, TRUE, prev_blocker, voluntary_sm_guard)
				if(QDELETED(src) || !isturf(loc) || z != start_z)
					break
				var/atom/hit_blocker = dmrun_last_pixel_blocker
				if(hit_blocker)
					var/rem_dx = sub_dx ? (sub_dx - (dmrun_pixel_x(src) - pre_x)) : 0
					var/rem_dy = sub_dy ? (sub_dy - (dmrun_pixel_y(src) - pre_y)) : 0
					var/nudge = (rem_dx || rem_dy) ? dmrun_corner_nudge_delta(rem_dx, rem_dy, hit_blocker, ignore_mobswap, allow_movable_corner) : 0
					if(nudge)
						var/nudge_budget = clamp(ceil(max(abs(sub_dx), abs(sub_dy)) * 1.25), 4, ICON_SIZE_ALL / 2)
						var/nudge_step = clamp(nudge, -nudge_budget, nudge_budget)
						var/perp_before = sub_dx ? dmrun_pixel_y(src) : dmrun_pixel_x(src)
						dmrun_last_pixel_blocker = null
						if(sub_dx)
							dmrun_sweep_axis(0, nudge_step, FALSE, ignore_mobswap, TRUE, prev_blocker, FALSE)
						else
							dmrun_sweep_axis(nudge_step, 0, FALSE, ignore_mobswap, TRUE, prev_blocker, FALSE)
						if(QDELETED(src) || !isturf(loc) || z != start_z)
							break
						var/perp_moved = (sub_dx ? dmrun_pixel_y(src) : dmrun_pixel_x(src)) - perp_before
						if(perp_moved)
							corner_nudged = TRUE
							// Suppress intermediate corner-wall Bump() while still mid-slide around a wide corner.
							var/retry_suppress = (abs(perp_moved) < abs(nudge) && abs(perp_moved) >= abs(nudge_step))
							dmrun_last_pixel_blocker = null
							if(sub_dx)
								dmrun_sweep_axis(rem_dx, 0, FALSE, ignore_mobswap, retry_suppress, prev_blocker, voluntary_sm_guard)
							else
								dmrun_sweep_axis(0, rem_dy, FALSE, ignore_mobswap, retry_suppress, prev_blocker, voluntary_sm_guard)
							if(QDELETED(src) || !isturf(loc) || z != start_z)
								break
						else
							dmrun_last_pixel_blocker = hit_blocker
							dmrun_emit_pixel_bump(hit_blocker, !!sub_dx, rem_dx, rem_dy, prev_blocker, voluntary_sm_guard)
							if(QDELETED(src) || !isturf(loc) || z != start_z)
								break
					else
						dmrun_emit_pixel_bump(hit_blocker, !!sub_dx, rem_dx, rem_dy, prev_blocker, voluntary_sm_guard)
						if(QDELETED(src) || !isturf(loc) || z != start_z)
							break
				continue

			if(allow_corner_nudge && sub_dx && sub_dy)
				var/pre_x = dmrun_pixel_x(src)
				var/pre_y = dmrun_pixel_y(src)
				dmrun_last_pixel_blocker = null
				dmrun_sweep_axis(sub_dx, 0, FALSE, ignore_mobswap, TRUE, prev_blocker, voluntary_sm_guard)
				if(QDELETED(src) || !isturf(loc) || z != start_z)
					break
				var/atom/x_blocker = dmrun_last_pixel_blocker
				var/post_x = dmrun_pixel_x(src)
				var/rem_dx = sub_dx - (post_x - pre_x)

				var/x_moved = (post_x != pre_x)
				dmrun_last_pixel_blocker = null
				dmrun_sweep_axis(0, sub_dy, FALSE, ignore_mobswap, TRUE, prev_blocker, voluntary_sm_guard)
				if(QDELETED(src) || !isturf(loc) || z != start_z)
					break
				var/atom/y_blocker = dmrun_last_pixel_blocker
				var/post_y = dmrun_pixel_y(src)
				var/rem_dy = sub_dy - (post_y - pre_y)
				var/y_moved = (post_y != pre_y)

				// When both axes dead-stop simultaneously (e.g. sliding diagonally along wall-side tables/closets
				// hits doorframe on X and furniture on Y), nudge smoothly into the adjacent open doorway.
				if(!x_moved && !y_moved)
					var/diag_nudged = FALSE
					var/x_nudge_y = (x_blocker && rem_dx) ? dmrun_corner_nudge_delta(rem_dx, 0, x_blocker, ignore_mobswap, allow_movable_corner, TRUE) : 0
					var/y_nudge_x = (y_blocker && rem_dy) ? dmrun_corner_nudge_delta(0, rem_dy, y_blocker, ignore_mobswap, allow_movable_corner, TRUE) : 0
					if(abs(x_nudge_y) > 10)
						x_nudge_y = 0
					if(abs(y_nudge_x) > 10)
						y_nudge_x = 0
					if(x_nudge_y && (!y_nudge_x || abs(x_nudge_y) <= abs(y_nudge_x)))
						var/ny_before = dmrun_pixel_y(src)
						dmrun_last_pixel_blocker = null
						dmrun_sweep_axis(0, x_nudge_y, FALSE, ignore_mobswap, TRUE, prev_blocker, FALSE)
						if(QDELETED(src) || !isturf(loc) || z != start_z)
							break
						if(dmrun_pixel_y(src) != ny_before)
							corner_nudged = TRUE
							diag_nudged = TRUE
							var/nx_before = dmrun_pixel_x(src)
							dmrun_last_pixel_blocker = null
							dmrun_sweep_axis(rem_dx, 0, FALSE, ignore_mobswap, TRUE, prev_blocker, voluntary_sm_guard)
							if(QDELETED(src) || !isturf(loc) || z != start_z)
								break
							if(dmrun_last_pixel_blocker && !(voluntary_sm_guard && dmrun_is_lethal_bump_hazard(dmrun_last_pixel_blocker)))
								dmrun_emit_pixel_bump(dmrun_last_pixel_blocker, TRUE, rem_dx - (dmrun_pixel_x(src) - nx_before), 0, prev_blocker, voluntary_sm_guard)
								if(QDELETED(src) || !isturf(loc) || z != start_z)
									break
					else if(y_nudge_x)
						var/nx_before2 = dmrun_pixel_x(src)
						dmrun_last_pixel_blocker = null
						dmrun_sweep_axis(y_nudge_x, 0, FALSE, ignore_mobswap, TRUE, prev_blocker, FALSE)
						if(QDELETED(src) || !isturf(loc) || z != start_z)
							break
						if(dmrun_pixel_x(src) != nx_before2)
							corner_nudged = TRUE
							diag_nudged = TRUE
							var/ny_before2 = dmrun_pixel_y(src)
							dmrun_last_pixel_blocker = null
							dmrun_sweep_axis(0, rem_dy, FALSE, ignore_mobswap, TRUE, prev_blocker, voluntary_sm_guard)
							if(QDELETED(src) || !isturf(loc) || z != start_z)
								break
							if(dmrun_last_pixel_blocker && !(voluntary_sm_guard && dmrun_is_lethal_bump_hazard(dmrun_last_pixel_blocker)))
								dmrun_emit_pixel_bump(dmrun_last_pixel_blocker, FALSE, 0, rem_dy - (dmrun_pixel_y(src) - ny_before2), prev_blocker, voluntary_sm_guard)
								if(QDELETED(src) || !isturf(loc) || z != start_z)
									break
					if(!diag_nudged)
						if(y_blocker && !QDELETED(y_blocker) && rem_dy)
							dmrun_last_pixel_blocker = y_blocker
							dmrun_emit_pixel_bump(y_blocker, FALSE, 0, rem_dy, prev_blocker, voluntary_sm_guard)
							if(QDELETED(src) || !isturf(loc) || z != start_z)
								break
						if(x_blocker && !QDELETED(x_blocker) && rem_dx)
							dmrun_last_pixel_blocker = x_blocker
							dmrun_emit_pixel_bump(x_blocker, TRUE, rem_dx, 0, prev_blocker, voluntary_sm_guard)
							if(QDELETED(src) || !isturf(loc) || z != start_z)
								break
					continue

				// If X was blocked before Y moved, retry X at the new Y (and catch doorways Y's stride skipped over).
				var/y_bump_resolved = FALSE
				var/defer_x_bump = FALSE
				if(x_blocker && rem_dx)
					if(y_moved)
						var/retry_x_before = dmrun_pixel_x(src)
						dmrun_last_pixel_blocker = null
						dmrun_sweep_axis(rem_dx, 0, FALSE, ignore_mobswap, TRUE, prev_blocker, voluntary_sm_guard)
						if(QDELETED(src) || !isturf(loc) || z != start_z)
							break
						var/atom/x_blocker2 = dmrun_last_pixel_blocker
						var/rem_dx2 = rem_dx - (dmrun_pixel_x(src) - retry_x_before)
						if(x_blocker2 && rem_dx2)
							var/overshoot_y = dmrun_corner_nudge_delta(rem_dx2, 0, x_blocker2, ignore_mobswap, allow_movable_corner)
							var/do_overshoot_y = overshoot_y && overshoot_y * (post_y - pre_y) < 0 && abs(overshoot_y) < abs(post_y - pre_y)
							if(!do_overshoot_y && y_blocker && rem_dy)
								var/trap_nudge_y = dmrun_corner_nudge_delta(rem_dx2, 0, x_blocker2, ignore_mobswap, allow_movable_corner, TRUE)
								if(trap_nudge_y && abs(trap_nudge_y) <= 10)
									overshoot_y = trap_nudge_y
									do_overshoot_y = TRUE
							if(do_overshoot_y)
								dmrun_last_pixel_blocker = null
								dmrun_sweep_axis(0, overshoot_y, FALSE, ignore_mobswap, TRUE, prev_blocker, FALSE)
								if(QDELETED(src) || !isturf(loc) || z != start_z)
									break
								var/ox_before = dmrun_pixel_x(src)
								dmrun_last_pixel_blocker = null
								dmrun_sweep_axis(rem_dx2, 0, FALSE, ignore_mobswap, TRUE, prev_blocker, voluntary_sm_guard)
								if(QDELETED(src) || !isturf(loc) || z != start_z)
									break
								if(dmrun_last_pixel_blocker && !(voluntary_sm_guard && dmrun_is_lethal_bump_hazard(dmrun_last_pixel_blocker)))
									dmrun_emit_pixel_bump(dmrun_last_pixel_blocker, TRUE, rem_dx2 - (dmrun_pixel_x(src) - ox_before), 0, prev_blocker, voluntary_sm_guard)
									if(QDELETED(src) || !isturf(loc) || z != start_z)
										break
								corner_nudged = TRUE
								y_bump_resolved = TRUE
							else
								var/skip_diag_x_graze = (voluntary_sm_guard && dmrun_is_lethal_bump_hazard(x_blocker2))
								if(!skip_diag_x_graze && ismovable(x_blocker2) && !istype(x_blocker2, /obj/machinery/door) && !istype(x_blocker2, /obj/structure/mineral_door))
									var/atom/movable/XM_blk = x_blocker2
									if(!XM_blk.anchored && !isliving(XM_blk) && !dmrun_is_directional_border(XM_blk))
										var/list/xb_self = dmrun_composite_nav_box(src)
										var/list/xb_obj = dmrun_pixel_box(XM_blk)
										if(xb_self && xb_obj && (min(xb_self[4], xb_obj[4]) - max(xb_self[2], xb_obj[2])) <= 6)
											skip_diag_x_graze = TRUE
								if(!skip_diag_x_graze)
									dmrun_emit_pixel_bump(x_blocker2, TRUE, rem_dx2, 0, prev_blocker, voluntary_sm_guard)
									if(QDELETED(src) || !isturf(loc) || z != start_z)
										break
					else if(x_moved && y_blocker && !QDELETED(y_blocker) && rem_dy)
						defer_x_bump = TRUE
					else if(!(voluntary_sm_guard && dmrun_is_lethal_bump_hazard(x_blocker)))
						dmrun_last_pixel_blocker = x_blocker
						dmrun_emit_pixel_bump(x_blocker, TRUE, rem_dx, 0, prev_blocker, voluntary_sm_guard)
						if(QDELETED(src) || !isturf(loc) || z != start_z)
							break

				if(!x_moved && !y_bump_resolved && y_blocker && !QDELETED(y_blocker) && rem_dy)
					dmrun_last_pixel_blocker = y_blocker
					if(!(voluntary_sm_guard && dmrun_is_lethal_bump_hazard(y_blocker)))
						dmrun_emit_pixel_bump(y_blocker, FALSE, 0, rem_dy, prev_blocker, voluntary_sm_guard)
						if(QDELETED(src) || !isturf(loc) || z != start_z)
							break

				// If X moved and then Y was blocked, catch any North/South doorway X's stride skipped over.
				var/x_bump_resolved = FALSE
				if(x_moved && y_blocker && !QDELETED(y_blocker) && rem_dy)
					if(dmrun_pixel_x(src) != post_x || dmrun_pixel_y(src) != post_y)
						var/ry_before = dmrun_pixel_y(src)
						dmrun_last_pixel_blocker = null
						dmrun_sweep_axis(0, rem_dy, FALSE, ignore_mobswap, TRUE, prev_blocker, voluntary_sm_guard)
						if(QDELETED(src) || !isturf(loc) || z != start_z)
							break
						if(dmrun_last_pixel_blocker && !(voluntary_sm_guard && dmrun_is_lethal_bump_hazard(dmrun_last_pixel_blocker)))
							dmrun_emit_pixel_bump(dmrun_last_pixel_blocker, FALSE, 0, rem_dy - (dmrun_pixel_y(src) - ry_before), prev_blocker, voluntary_sm_guard)
							if(QDELETED(src) || !isturf(loc) || z != start_z)
								break
					else
						var/overshoot_x = dmrun_corner_nudge_delta(0, rem_dy, y_blocker, ignore_mobswap, allow_movable_corner)
						var/do_overshoot_x = overshoot_x && overshoot_x * (post_x - pre_x) < 0 && abs(overshoot_x) < abs(post_x - pre_x)
						if(!do_overshoot_x && x_blocker && rem_dx)
							var/trap_nudge_x = dmrun_corner_nudge_delta(0, rem_dy, y_blocker, ignore_mobswap, allow_movable_corner, TRUE)
							if(trap_nudge_x && abs(trap_nudge_x) <= 10)
								overshoot_x = trap_nudge_x
								do_overshoot_x = TRUE
						if(do_overshoot_x)
							dmrun_last_pixel_blocker = null
							dmrun_sweep_axis(overshoot_x, 0, FALSE, ignore_mobswap, TRUE, prev_blocker, FALSE)
							if(QDELETED(src) || !isturf(loc) || z != start_z)
								break
							var/oy_before = dmrun_pixel_y(src)
							dmrun_last_pixel_blocker = null
							dmrun_sweep_axis(0, rem_dy, FALSE, ignore_mobswap, TRUE, prev_blocker, voluntary_sm_guard)
							if(QDELETED(src) || !isturf(loc) || z != start_z)
								break
							if(dmrun_last_pixel_blocker && !(voluntary_sm_guard && dmrun_is_lethal_bump_hazard(dmrun_last_pixel_blocker)))
								dmrun_emit_pixel_bump(dmrun_last_pixel_blocker, FALSE, 0, rem_dy - (dmrun_pixel_y(src) - oy_before), prev_blocker, voluntary_sm_guard)
								if(QDELETED(src) || !isturf(loc) || z != start_z)
									break
							corner_nudged = TRUE
							x_bump_resolved = TRUE
						else
							dmrun_last_pixel_blocker = y_blocker
							var/skip_diag_y_graze = (voluntary_sm_guard && dmrun_is_lethal_bump_hazard(y_blocker))
							if(!skip_diag_y_graze && ismovable(y_blocker) && !istype(y_blocker, /obj/machinery/door) && !istype(y_blocker, /obj/structure/mineral_door))
								var/atom/movable/YM_blk = y_blocker
								if(!YM_blk.anchored && !isliving(YM_blk) && !dmrun_is_directional_border(YM_blk))
									var/list/yb_self = dmrun_composite_nav_box(src)
									var/list/yb_obj = dmrun_pixel_box(YM_blk)
									if(yb_self && yb_obj && (min(yb_self[3], yb_obj[3]) - max(yb_self[1], yb_obj[1])) <= 6)
										skip_diag_y_graze = TRUE
							if(!skip_diag_y_graze)
								dmrun_emit_pixel_bump(y_blocker, FALSE, 0, rem_dy, prev_blocker, voluntary_sm_guard)
								if(QDELETED(src) || !isturf(loc) || z != start_z)
									break
				if(defer_x_bump && !x_bump_resolved && x_blocker && !QDELETED(x_blocker) && !(voluntary_sm_guard && dmrun_is_lethal_bump_hazard(x_blocker)))
					dmrun_last_pixel_blocker = x_blocker
					dmrun_emit_pixel_bump(x_blocker, TRUE, rem_dx, 0, prev_blocker, voluntary_sm_guard)
					if(QDELETED(src) || !isturf(loc) || z != start_z)
						break
				continue

			if(sub_dx)
				dmrun_sweep_axis(sub_dx, 0, FALSE, ignore_mobswap, suppress_bump, prev_blocker, voluntary_sm_guard)
				if(QDELETED(src) || !isturf(loc) || z != start_z)
					break
			if(sub_dy)
				dmrun_sweep_axis(0, sub_dy, FALSE, ignore_mobswap, suppress_bump, prev_blocker, voluntary_sm_guard)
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
	if(update_direction && moved_dir && moved_dir != direction && !corner_nudged)
		dmrun_face_step(moved_dir)
	// Trigger zero-G drift once per pixel step using the true movement vector (not an axis-split
	// cardinal or perpendicular doorway corner nudge) and also catch intra-tile exits from handhold reach.
	if(!isobserver(src) && !inertia_moving && !throwing && !anchored && !moving_diagonally && (total_dx || total_dy) && (!drift_handler || !drift_handler.drifting_loop || loc != start_loc))
		var/forward_progress = (delta_x && total_dx * delta_x > 0) || (delta_y && total_dy * delta_y > 0)
		var/drift_angle = (corner_nudged && forward_progress) ? delta_to_angle(delta_x, delta_y) : delta_to_angle(total_dx, total_dy)
		newtonian_move(drift_angle)
	return moved_dir

/atom/movable/proc/dmrun_commit_cell_step(atom/newloc)
	var/turf/destination = dmrun_step_destination
	if(!destination)
		dmrun_clear_subpx_residual(src)
		// Keep buckled riders synchronized with their buckled movable across tile crossings.
		if(ismob(src))
			var/mob/mover = src
			var/atom/movable/ride = mover.buckled
			if(ismovable(ride) && isturf(newloc) && newloc == ride.loc)
				dmrun_set_cell_step(src, ride.step_x, ride.step_y)
				dmrun_sync_attachments()
				return
		// Keep active orbiters aligned with their visual anchor's sub-tile step across tile crossings.
		if(orbiting && !QDELETED(orbiting) && isturf(newloc) && newloc == get_turf(orbiting.parent))
			orbiting.dmrun_sync_orbit_step(src)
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
	var/eff_delay = ISDIAGONALDIR(direction) ? (max(delay, 0.2) * sqrt(2)) : max(delay, 0.2)
	return clamp(ceil(ICON_SIZE_ALL * world.tick_lag / eff_delay), 4, ICON_SIZE_ALL)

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

/// Internal helper: verifies every turf along segment (x0, y0) -> (x1, y1) is passable for AM so growth depenetration never pushes across walls or directional borders.
/proc/dmrun_growth_path_clear(atom/movable/AM, x0, y0, x1, y1, z)
	var/turf/start_turf = locate(clamp(floor((x0 + 16) / ICON_SIZE_X) + 1, 1, world.maxx), clamp(floor((y0 + 16) / ICON_SIZE_Y) + 1, 1, world.maxy), z)
	if(!start_turf)
		return FALSE
	var/dx = x1 - x0
	var/dy = y1 - y0
	// Reject moving into or across any blocking directional border on start_turf itself (allow moving away out of overlap).
	for(var/atom/movable/BM0 as anything in start_turf.contents)
		if(BM0 == AM || !dmrun_is_directional_border(BM0) || dmrun_can_pass_fast(BM0, AM, BM0.dir))
			continue
		var/toward_border = (((BM0.dir & NORTH) && dy > 0) || ((BM0.dir & SOUTH) && dy < 0) || ((BM0.dir & EAST) && dx > 0) || ((BM0.dir & WEST) && dx < 0))
		if(!toward_border)
			continue
		var/list/b0_boxes = dmrun_pixel_boxes(BM0)
		if(b0_boxes)
			for(var/list/b0box as anything in b0_boxes)
				if(dmrun_ray_aabb_hit_normal(x0, y0, x1, y1, b0box[1], b0box[2], b0box[3], b0box[4]))
					return FALSE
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
			if(T.density || !dmrun_can_pass_fast(T, AM, get_dir(T, prev_turf)))
				return FALSE
			// Reject crossing thin directional borders between prev_turf and T.
			for(var/atom/movable/BM as anything in prev_turf.contents)
				if(BM != AM && dmrun_is_directional_border(BM) && !dmrun_can_pass_fast(BM, AM, BM.dir))
					var/list/b_boxes = dmrun_pixel_boxes(BM)
					if(b_boxes)
						for(var/list/bbox as anything in b_boxes)
							if(dmrun_ray_aabb_hit_normal(x0, y0, x1, y1, bbox[1], bbox[2], bbox[3], bbox[4]))
								return FALSE
			for(var/atom/movable/BM as anything in T.contents)
				if(BM != AM && dmrun_is_directional_border(BM) && !dmrun_can_pass_fast(BM, AM, BM.dir))
					var/list/b_boxes = dmrun_pixel_boxes(BM)
					if(b_boxes)
						for(var/list/bbox as anything in b_boxes)
							if(dmrun_ray_aabb_hit_normal(x0, y0, x1, y1, bbox[1], bbox[2], bbox[3], bbox[4]))
								return FALSE
			prev_turf = T
	return TRUE

/// Internal helper: probes overlaps of AM's composite nav box at (cand_cx, cand_cy, z) and computes minimum separation vector.
/// Returns list(has_overlap, push_dx, push_dy, half_w, half_h).
/proc/dmrun_growth_probe_overlaps(atom/movable/AM, cand_cx, cand_cy, z, list/fragile_out = null, turf/orig_turf = null)
	var/list/box = dmrun_composite_nav_box(AM, cand_cx, cand_cy)
	if(!box)
		return list(FALSE, 0, 0, 8, 8)
	var/cur_tx = clamp(floor((cand_cx + 16) / ICON_SIZE_X) + 1, 1, world.maxx)
	var/cur_ty = clamp(floor((cand_cy + 16) / ICON_SIZE_Y) + 1, 1, world.maxy)
	var/turf/cur_turf = locate(cur_tx, cur_ty, z)
	if(!cur_turf)
		return list(FALSE, 0, 0, 8, 8)
	if(!orig_turf)
		orig_turf = isturf(AM.loc) ? AM.loc : cur_turf
	var/min_tx = clamp(min(cur_tx - 1, floor(box[1] / ICON_SIZE_X) + 1), max(1, cur_tx - 10), min(world.maxx, cur_tx + 10))
	var/min_ty = clamp(min(cur_ty - 1, floor(box[2] / ICON_SIZE_Y) + 1), max(1, cur_ty - 10), min(world.maxy, cur_ty + 10))
	var/max_tx = clamp(max(cur_tx + 1, floor((box[3] + ICON_SIZE_X + 16) / ICON_SIZE_X) + 1), max(1, cur_tx - 10), min(world.maxx, cur_tx + 10))
	var/max_ty = clamp(max(cur_ty + 1, floor((box[4] + ICON_SIZE_Y + 16) / ICON_SIZE_Y) + 1), max(1, cur_ty - 10), min(world.maxy, cur_ty + 10))
	var/list/scan_turfs = block(min_tx, min_ty, z, max_tx, max_ty, z)
	var/list/nondense_tc = dmrun_nondense_blocker_typecache || dmrun_get_nondense_blocker_typecache()
	var/is_living_am = isliving(AM)
	var/mob/living/L_am = is_living_am ? AM : null
	var/mob/M_am = ismob(AM) ? AM : null
	var/list/am_circle = dmrun_mob_circle(AM, cand_cx, cand_cy)
	var/ccx = am_circle ? am_circle[1] : 0
	var/ccy = am_circle ? am_circle[2] : 0
	var/crad = am_circle ? am_circle[3] : 0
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
			var/t_ov = am_circle ? dmrun_circle_overlaps_aabb(ccx, ccy, crad, tx1, ty1, tx2, ty2) : (box[1] < tx2 && box[3] > tx1 && box[2] < ty2 && box[4] > ty1)
			if(t_ov)
				if(!dmrun_can_pass_fast(T, AM, get_dir(T, cur_turf)))
					has_overlap = TRUE
					if(am_circle)
						var/tclx = clamp(ccx, tx1, tx2)
						var/tcly = clamp(ccy, ty1, ty2)
						var/tddx = ccx - tclx
						var/tddy = ccy - tcly
						var/td2 = tddx * tddx + tddy * tddy
						if(td2 > 0.0001)
							var/tdist = sqrt(td2)
							var/tpen = crad - tdist
							if(tpen > 0)
								var/tpx = (tddx / tdist) * tpen
								var/tpy = (tddy / tdist) * tpen
								if(tpx > 0)
									push_pos_x = max(push_pos_x, tpx)
								else if(tpx < 0)
									push_neg_x = max(push_neg_x, -tpx)
								if(tpy > 0)
									push_pos_y = max(push_pos_y, tpy)
								else if(tpy < 0)
									push_neg_y = max(push_neg_y, -tpy)
						else
							var/td_left = (ccx + crad) - tx1
							var/td_right = tx2 - (ccx - crad)
							var/td_down = (ccy + crad) - ty1
							var/td_up = ty2 - (ccy - crad)
							var/tm = min(td_left, td_right, td_down, td_up)
							if(tm == td_left)
								push_neg_x = max(push_neg_x, td_left)
							else if(tm == td_right)
								push_pos_x = max(push_pos_x, td_right)
							else if(tm == td_down)
								push_neg_y = max(push_neg_y, td_down)
							else
								push_pos_y = max(push_pos_y, td_up)
					else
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
			if(!M.density && !(M.flags_1 & ON_BORDER_1) && !nondense_tc[M.type])
				continue
			if(AM.buckled_mobs && (M in AM.buckled_mobs))
				continue
			if(M_am && M == M_am.buckled)
				continue
			if(is_living_am && isliving(M))
				var/mob/living/L_other = M
				if(L_am.move_intent != MOVE_INTENT_WALK && !L_other.buckled && !L_other.has_buckled_mobs() && L_am.can_mobswap_with(L_other))
					continue
			var/is_border = dmrun_is_directional_border(M)
			var/list/other_circle = (am_circle && !is_border && (isliving(M) || istype(M, /obj/vehicle/sealed/mecha))) ? dmrun_mob_circle(M, (T.x - 1) * ICON_SIZE_X + M.step_x, (T.y - 1) * ICON_SIZE_Y + M.step_y) : null
			var/list/m_boxes = null
			var/any_ov = FALSE
			if(other_circle)
				var/mcdx = ccx - other_circle[1]
				var/mcdy = ccy - other_circle[2]
				var/mrsum = crad + other_circle[3]
				if(mcdx * mcdx + mcdy * mcdy < mrsum * mrsum)
					any_ov = TRUE
			else
				m_boxes = dmrun_pixel_boxes(M)
				if(!m_boxes)
					continue
				for(var/list/obox as anything in m_boxes)
					if(am_circle ? dmrun_circle_overlaps_aabb(ccx, ccy, crad, obox[1], obox[2], obox[3], obox[4]) : (box[1] < obox[3] && box[3] > obox[1] && box[2] < obox[4] && box[4] > obox[2]))
						any_ov = TRUE
						break
			if(!any_ov)
				continue
			var/check_dir = is_border ? M.dir : get_dir(M, AM)
			var/am_can_pass_m = dmrun_can_pass_fast(M, AM, check_dir)
			if(am_can_pass_m && !AM.density && length(AM.buckled_mobs))
				for(var/mob/living/rider_am as anything in AM.buckled_mobs)
					if(!rider_am || QDELETED(rider_am) || !rider_am.density)
						continue
					if(!dmrun_can_pass_fast(M, rider_am, check_dir))
						if(isliving(M))
							var/mob/living/L_other_amr = M
							if(rider_am.move_intent != MOVE_INTENT_WALK && !L_other_amr.buckled && !L_other_amr.has_buckled_mobs() && rider_am.can_mobswap_with(L_other_amr))
								continue
						am_can_pass_m = FALSE
						break
			if(am_can_pass_m)
				continue
			if(other_circle)
				has_overlap = TRUE
				var/ocdx = ccx - other_circle[1]
				var/ocdy = ccy - other_circle[2]
				var/od2 = ocdx * ocdx + ocdy * ocdy
				var/orsum = crad + other_circle[3]
				if(od2 > 0.0001)
					var/odist = sqrt(od2)
					var/open = orsum - odist
					if(open > 0)
						var/opx = (ocdx / odist) * open
						var/opy = (ocdy / odist) * open
						if(opx > 0)
							push_pos_x = max(push_pos_x, opx)
						else if(opx < 0)
							push_neg_x = max(push_neg_x, -opx)
						if(opy > 0)
							push_pos_y = max(push_pos_y, opy)
						else if(opy < 0)
							push_neg_y = max(push_neg_y, -opy)
				continue
			for(var/list/obox as anything in m_boxes)
				if(!(am_circle ? dmrun_circle_overlaps_aabb(ccx, ccy, crad, obox[1], obox[2], obox[3], obox[4]) : (box[1] < obox[3] && box[3] > obox[1] && box[2] < obox[4] && box[4] > obox[2])))
					continue
				has_overlap = TRUE
				if(fragile_out && (istype(M, /obj/structure/window) || istype(M, /obj/structure/grille) || istype(M, /obj/structure/table/wood)))
					fragile_out |= M
				// Side-locked directional border separation: always push strictly away from the border onto AM's original side, never across a windoor/railing/window.
				if(is_border && (obox[4] - obox[2]) <= 8 && (obox[3] - obox[1]) > 8 && (am_circle ? (ccx >= obox[1] && ccx <= obox[3]) : (box[1] < obox[3] && box[3] > obox[1])))
					var/b_push_n = (M.dir & NORTH) ? (orig_turf.y > M.y) : ((M.dir & SOUTH) ? (orig_turf.y >= M.y) : (am_circle ? (ccy >= (obox[2] + obox[4]) * 0.5) : ((box[2] + box[4]) >= (obox[2] + obox[4]))))
					if(b_push_n)
						push_pos_y = max(push_pos_y, max(0, am_circle ? (obox[4] - (ccy - crad)) : (obox[4] - box[2])))
					else
						push_neg_y = max(push_neg_y, max(0, am_circle ? ((ccy + crad) - obox[2]) : (box[4] - obox[2])))
					continue
				if(is_border && (obox[3] - obox[1]) <= 8 && (obox[4] - obox[2]) > 8 && (am_circle ? (ccy >= obox[2] && ccy <= obox[4]) : (box[2] < obox[4] && box[4] > obox[2])))
					var/b_push_e = (M.dir & EAST) ? (orig_turf.x > M.x) : ((M.dir & WEST) ? (orig_turf.x >= M.x) : (am_circle ? (ccx >= (obox[1] + obox[3]) * 0.5) : ((box[1] + box[3]) >= (obox[1] + obox[3]))))
					if(b_push_e)
						push_pos_x = max(push_pos_x, max(0, am_circle ? (obox[3] - (ccx - crad)) : (obox[3] - box[1])))
					else
						push_neg_x = max(push_neg_x, max(0, am_circle ? ((ccx + crad) - obox[1]) : (box[3] - obox[1])))
					continue
				if(am_circle)
					var/mclx = clamp(ccx, obox[1], obox[3])
					var/mcly = clamp(ccy, obox[2], obox[4])
					var/mddx = ccx - mclx
					var/mddy = ccy - mcly
					var/md2 = mddx * mddx + mddy * mddy
					if(md2 > 0.0001)
						var/mdist = sqrt(md2)
						var/mpen = crad - mdist
						if(mpen > 0)
							var/mpx = (mddx / mdist) * mpen
							var/mpy = (mddy / mdist) * mpen
							if(mpx > 0)
								push_pos_x = max(push_pos_x, mpx)
							else if(mpx < 0)
								push_neg_x = max(push_neg_x, -mpx)
							if(mpy > 0)
								push_pos_y = max(push_pos_y, mpy)
							else if(mpy < 0)
								push_neg_y = max(push_neg_y, -mpy)
					else
						var/md_left = (ccx + crad) - obox[1]
						var/md_right = obox[3] - (ccx - crad)
						var/md_down = (ccy + crad) - obox[2]
						var/md_up = obox[4] - (ccy - crad)
						var/mm = min(md_left, md_right, md_down, md_up)
						if(mm == md_left)
							push_neg_x = max(push_neg_x, md_left)
						else if(mm == md_right)
							push_pos_x = max(push_pos_x, md_right)
						else if(mm == md_down)
							push_neg_y = max(push_neg_y, md_down)
						else
							push_pos_y = max(push_pos_y, md_up)
				else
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
			if(!OM.density && !(OM.flags_1 & ON_BORDER_1) && !nondense_tc[OM.type])
				continue
			if(AM.buckled_mobs && (OM in AM.buckled_mobs))
				continue
			if(M_am && OM == M_am.buckled)
				continue
			if(is_living_am && isliving(OM))
				var/mob/living/L_other_om = OM
				if(L_am.move_intent != MOVE_INTENT_WALK && !L_other_om.buckled && !L_other_om.has_buckled_mobs() && L_am.can_mobswap_with(L_other_om))
					continue
			var/om_is_border = dmrun_is_directional_border(OM)
			var/list/om_circle = (am_circle && !om_is_border && (isliving(OM) || istype(OM, /obj/vehicle/sealed/mecha))) ? dmrun_mob_circle(OM) : null
			var/list/om_boxes = null
			var/om_ov = FALSE
			if(om_circle)
				var/omcdx = ccx - om_circle[1]
				var/omcdy = ccy - om_circle[2]
				var/omrsum = crad + om_circle[3]
				if(omcdx * omcdx + omcdy * omcdy < omrsum * omrsum)
					om_ov = TRUE
			else
				om_boxes = dmrun_pixel_boxes(OM)
				if(!om_boxes)
					continue
				for(var/list/obox as anything in om_boxes)
					if(am_circle ? dmrun_circle_overlaps_aabb(ccx, ccy, crad, obox[1], obox[2], obox[3], obox[4]) : (box[1] < obox[3] && box[3] > obox[1] && box[2] < obox[4] && box[4] > obox[2]))
						om_ov = TRUE
						break
			if(!om_ov)
				continue
			var/om_check_dir = om_is_border ? OM.dir : get_dir(OM, AM)
			var/am_can_pass_om = dmrun_can_pass_fast(OM, AM, om_check_dir)
			if(am_can_pass_om && !AM.density && length(AM.buckled_mobs))
				for(var/mob/living/rider_amo as anything in AM.buckled_mobs)
					if(!rider_amo || QDELETED(rider_amo) || !rider_amo.density)
						continue
					if(!dmrun_can_pass_fast(OM, rider_amo, om_check_dir))
						if(isliving(OM))
							var/mob/living/L_other_amor = OM
							if(rider_amo.move_intent != MOVE_INTENT_WALK && !L_other_amor.buckled && !L_other_amor.has_buckled_mobs() && rider_amo.can_mobswap_with(L_other_amor))
								continue
						am_can_pass_om = FALSE
						break
			if(am_can_pass_om)
				continue
			if(om_circle)
				has_overlap = TRUE
				var/omdx = ccx - om_circle[1]
				var/omdy = ccy - om_circle[2]
				var/omd2 = omdx * omdx + omdy * omdy
				var/omrs = crad + om_circle[3]
				if(omd2 > 0.0001)
					var/omdist = sqrt(omd2)
					var/ompen = omrs - omdist
					if(ompen > 0)
						var/ompx = (omdx / omdist) * ompen
						var/ompy = (omdy / omdist) * ompen
						if(ompx > 0)
							push_pos_x = max(push_pos_x, ompx)
						else if(ompx < 0)
							push_neg_x = max(push_neg_x, -ompx)
						if(ompy > 0)
							push_pos_y = max(push_pos_y, ompy)
						else if(ompy < 0)
							push_neg_y = max(push_neg_y, -ompy)
				continue
			for(var/list/obox as anything in om_boxes)
				if(!(am_circle ? dmrun_circle_overlaps_aabb(ccx, ccy, crad, obox[1], obox[2], obox[3], obox[4]) : (box[1] < obox[3] && box[3] > obox[1] && box[2] < obox[4] && box[4] > obox[2])))
					continue
				has_overlap = TRUE
				if(fragile_out && (istype(OM, /obj/structure/window) || istype(OM, /obj/structure/grille) || istype(OM, /obj/structure/table/wood)))
					fragile_out |= OM
				if(om_is_border && (obox[4] - obox[2]) <= 8 && (obox[3] - obox[1]) > 8 && (am_circle ? (ccx >= obox[1] && ccx <= obox[3]) : (box[1] < obox[3] && box[3] > obox[1])))
					var/omb_push_n = (OM.dir & NORTH) ? (orig_turf.y > OM.y) : ((OM.dir & SOUTH) ? (orig_turf.y >= OM.y) : (am_circle ? (ccy >= (obox[2] + obox[4]) * 0.5) : ((box[2] + box[4]) >= (obox[2] + obox[4]))))
					if(omb_push_n)
						push_pos_y = max(push_pos_y, max(0, am_circle ? (obox[4] - (ccy - crad)) : (obox[4] - box[2])))
					else
						push_neg_y = max(push_neg_y, max(0, am_circle ? ((ccy + crad) - obox[2]) : (box[4] - obox[2])))
					continue
				if(om_is_border && (obox[3] - obox[1]) <= 8 && (obox[4] - obox[2]) > 8 && (am_circle ? (ccy >= obox[2] && ccy <= obox[4]) : (box[2] < obox[4] && box[4] > obox[2])))
					var/omb_push_e = (OM.dir & EAST) ? (orig_turf.x > OM.x) : ((OM.dir & WEST) ? (orig_turf.x >= OM.x) : (am_circle ? (ccx >= (obox[1] + obox[3]) * 0.5) : ((box[1] + box[3]) >= (obox[1] + obox[3]))))
					if(omb_push_e)
						push_pos_x = max(push_pos_x, max(0, am_circle ? (obox[3] - (ccx - crad)) : (obox[3] - box[1])))
					else
						push_neg_x = max(push_neg_x, max(0, am_circle ? ((ccx + crad) - obox[1]) : (box[3] - obox[1])))
					continue
				if(am_circle)
					var/omclx = clamp(ccx, obox[1], obox[3])
					var/omcly = clamp(ccy, obox[2], obox[4])
					var/omddx = ccx - omclx
					var/omddy = ccy - omcly
					var/omd2_b = omddx * omddx + omddy * omddy
					if(omd2_b > 0.0001)
						var/omdist_b = sqrt(omd2_b)
						var/ompen_b = crad - omdist_b
						if(ompen_b > 0)
							var/ompx_b = (omddx / omdist_b) * ompen_b
							var/ompy_b = (omddy / omdist_b) * ompen_b
							if(ompx_b > 0)
								push_pos_x = max(push_pos_x, ompx_b)
							else if(ompx_b < 0)
								push_neg_x = max(push_neg_x, -ompx_b)
							if(ompy_b > 0)
								push_pos_y = max(push_pos_y, ompy_b)
							else if(ompy_b < 0)
								push_neg_y = max(push_neg_y, -ompy_b)
					else
						var/omd_left = (ccx + crad) - obox[1]
						var/omd_right = obox[3] - (ccx - crad)
						var/omd_down = (ccy + crad) - obox[2]
						var/omd_up = obox[4] - (ccy - crad)
						var/omm = min(omd_left, omd_right, omd_down, omd_up)
						if(omm == omd_left)
							push_neg_x = max(push_neg_x, omd_left)
						else if(omm == omd_right)
							push_pos_x = max(push_pos_x, omd_right)
						else if(omm == omd_down)
							push_neg_y = max(push_neg_y, omd_down)
						else
							push_pos_y = max(push_pos_y, omd_up)
				else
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

/// Depenetrates AM out of overlapping walls/obstacles after in-place scaling, rotation, or posture change.
/// Iteratively pushes AM into valid free space (never across solid walls or directional borders). Optionally crushes blocking fragile
/// obstacles (windows, grilles, wooden tables) if allow_crush is TRUE, or returns FALSE if still embedded when revert_on_fail is TRUE.
/proc/dmrun_resolve_growth_overlap(atom/movable/AM, allow_crush = FALSE, revert_on_fail = FALSE, max_total_override = 0)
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
	var/turf/start_turf = AM.loc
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
		var/list/probe = dmrun_growth_probe_overlaps(AM, cand_cx, cand_cy, start_z, null, start_turf)
		if(!probe[1])
			break
		var/pdx = probe[2] > 0 ? ceil(probe[2]) : (probe[2] < 0 ? -ceil(-probe[2]) : 0)
		var/pdy = probe[3] > 0 ? ceil(probe[3]) : (probe[3] < 0 ? -ceil(-probe[3]) : 0)
		if(!pdx && !pdy)
			break
		var/max_step = max(16, round((probe[4] + probe[5]) * 0.5, 1))
		var/max_total = max_total_override > 0 ? max_total_override : clamp(round(probe[4] + probe[5] + 16, 1), 16, 192)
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
	var/list/final_probe = dmrun_growth_probe_overlaps(AM, cand_cx, cand_cy, start_z, fragile_list, start_turf)
	var/still_embedded = final_probe[1]

	if(still_embedded && allow_crush && length(fragile_list))
		for(var/obj/O as anything in fragile_list)
			if(!QDELETED(O) && O.uses_integrity && O.get_integrity() > 0 && !(O.resistance_flags & INDESTRUCTIBLE))
				O.take_damage(max(O.max_integrity, O.get_integrity()), BRUTE, "", TRUE)
		if(QDELETED(AM) || !isturf(AM.loc) || AM.z != start_z)
			return TRUE
		for(var/iter2 in 1 to 2)
			var/list/probe2 = dmrun_growth_probe_overlaps(AM, cand_cx, cand_cy, start_z, null, start_turf)
			if(!probe2[1])
				break
			var/pdx2 = probe2[2] > 0 ? ceil(probe2[2]) : (probe2[2] < 0 ? -ceil(-probe2[2]) : 0)
			var/pdy2 = probe2[3] > 0 ? ceil(probe2[3]) : (probe2[3] < 0 ? -ceil(-probe2[3]) : 0)
			if(!pdx2 && !pdy2)
				break
			var/max_step2 = max(16, round((probe2[4] + probe2[5]) * 0.5, 1))
			var/max_total2 = max_total_override > 0 ? max_total_override : clamp(round(probe2[4] + probe2[5] + 16, 1), 16, 192)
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
		final_probe = dmrun_growth_probe_overlaps(AM, cand_cx, cand_cy, start_z, null, start_turf)
		still_embedded = final_probe[1]

	if(still_embedded && revert_on_fail)
		return FALSE

	if((cand_cx != start_cx || cand_cy != start_cy) && !QDELETED(AM) && isturf(AM.loc) && AM.z == start_z)
		var/ntx = clamp(floor((cand_cx + 16) / ICON_SIZE_X) + 1, 1, world.maxx)
		var/nty = clamp(floor((cand_cy + 16) / ICON_SIZE_Y) + 1, 1, world.maxy)
		var/turf/dest_turf = locate(ntx, nty, start_z)
		if(dest_turf && !dest_turf.density && dmrun_can_pass_fast(dest_turf, AM, get_dir(dest_turf, AM.loc)))
			var/nsx = clamp(round(cand_cx - (ntx - 1) * ICON_SIZE_X, 1), -16, 15)
			var/nsy = clamp(round(cand_cy - (nty - 1) * ICON_SIZE_Y, 1), -16, 15)
			if(dest_turf != AM.loc)
				var/atom/movable/saved_puller = AM.pulledby
				var/saved_tether = AM.dmrun_pixel_tether_handled
				if(saved_puller && isturf(saved_puller.loc) && saved_puller.z == start_z)
					AM.dmrun_pixel_tether_handled = TRUE
				AM.forceMove(dest_turf)
				if(!QDELETED(AM))
					AM.dmrun_pixel_tether_handled = saved_tether
			if(!QDELETED(AM) && AM.loc == dest_turf)
				dmrun_set_cell_step(AM, nsx, nsy)
				dmrun_clear_subpx_residual(AM)
				AM.dmrun_sync_attachments()
			if(!QDELETED(AM) && (AM.pulledby || AM.pulling))
				AM.check_pulling()

	return TRUE

#if defined(UNIT_TESTS) || defined(SPACEMAN_DMM)
/datum/unit_test/dmrun_observer_diagonal_dir/Run()
	if(!dmrun_cell_movement_enabled())
		return
	var/turf/bl = run_loc_floor_bottom_left
	var/turf/center = locate(bl.x + 2, bl.y + 2, bl.z)
	TEST_ASSERT_NOTNULL(center, "Expected valid center turf in test arena.")

	var/mob/dead/observer/ghost = allocate(/mob/dead/observer, center)
	ghost.forceMove(center)
	dmrun_set_cell_step(ghost, 0, 0)
	TEST_ASSERT(ghost.updatedir, "Default ghost form must have updatedir enabled.")

	var/list/diag_cases = list(
		list(NORTH | EAST, EAST, "NE"),
		list(NORTH | WEST, WEST, "NW"),
		list(SOUTH | EAST, EAST, "SE"),
		list(SOUTH | WEST, WEST, "SW"),
	)
	for(var/list/case_data as anything in diag_cases)
		var/move_dir = case_data[1]
		var/expected_dir = case_data[2]
		var/label = case_data[3]
		ghost.forceMove(center)
		dmrun_set_cell_step(ghost, 0, 0)
		ghost.setDir(SOUTH)
		var/crossed_y = FALSE
		var/start_y = ghost.y
		for(var/step_i in 1 to 6)
			var/stride = (step_i == 1) ? 11 : 23
			ghost.dmrun_step_direction(move_dir, stride)
			if(ghost.y != start_y)
				crossed_y = TRUE
			TEST_ASSERT_EQUAL(ghost.dir, expected_dir, "Observer moving [label] must keep dir=[expected_dir] on step [step_i] (got [ghost.dir]).")
		TEST_ASSERT(crossed_y, "Test must cross a Y turf boundary for [label].")

	ghost.forceMove(center)
	dmrun_set_cell_step(ghost, 0, 0)
	ghost.setDir(EAST)
	ghost.dmrun_step_direction(NORTH, ICON_SIZE_ALL, update_direction = FALSE)
	TEST_ASSERT_EQUAL(ghost.y, center.y + 1, "Observer should have crossed north turf.")
	TEST_ASSERT_EQUAL(ghost.dir, EAST, "Observer dmrun_step_direction with update_direction=FALSE must preserve dir across turf crossings.")

	ghost.forceMove(center)
	ghost.setDir(EAST)
	ghost.Move(get_step(center, NORTH), NORTH)
	TEST_ASSERT_EQUAL(ghost.dir, NORTH, "Direct observer.Move with default update_dir=TRUE must still update dir.")

	ghost.updatedir = FALSE
	ghost.setDir(SOUTH)
	ghost.dmrun_step_direction(EAST, ICON_SIZE_ALL)
	TEST_ASSERT_EQUAL(ghost.dir, SOUTH, "Observer with updatedir=FALSE must keep dir unchanged on pixel movement.")
#endif
#endif
