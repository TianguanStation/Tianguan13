// Modular DMRun pixel-movement hooks for living defense, timed actions, infrared, beams, items, explosions, slippery, and squashable.
#ifdef DMRUN

// ============================================================================
// code/modules/mob/living/living_defense.dm
// ============================================================================

/mob/living/proc/dmrun_grab_pull_aggressive(mob/living/user)
	if(dmrun_cell_movement_enabled() && !buckled && dmrun_can_pixel_move() && isturf(user.loc))
		var/adx = dmrun_pixel_dx(src, user)
		var/ady = dmrun_pixel_dy(src, user)
		var/adist = sqrt(adx * adx + ady * ady)
		if(adist > 18)
			var/apull = min(adist - 16, ICON_SIZE_ALL)
			dmrun_step_pixels(round(adx / adist * apull, 1), round(ady / adist * apull, 1), FALSE)

/mob/living/proc/dmrun_grab_pull_close(mob/living/user)
	if(dmrun_cell_movement_enabled() && !buckled && dmrun_can_pixel_move() && isturf(user.loc))
		var/ndx = dmrun_pixel_dx(src, user)
		var/ndy = dmrun_pixel_dy(src, user)
		var/ndist = sqrt(ndx * ndx + ndy * ndy)
		if(!density)
			if(ndist > 0)
				dmrun_step_pixels(clamp(round(ndx, 1), -64, 64), clamp(round(ndy, 1), -64, 64), FALSE)
			if(isturf(loc) && loc == user.loc)
				dmrun_set_cell_step(src, user.step_x, user.step_y)
		else if(ndist > 14)
			var/npull = min(ndist - 12, 48)
			dmrun_step_pixels(round(ndx / ndist * npull, 1), round(ndy / ndist * npull, 1), FALSE)
	else if(!buckled && !density)
		Move(user.loc)

/mob/living/proc/dmrun_ricochet_face_angle(obj/projectile/ricocheting_projectile)
	var/pixel_motion = dmrun_cell_movement_enabled()
	var/proj_px = ricocheting_projectile.pixel_x + (pixel_motion ? ricocheting_projectile.step_x : 0)
	var/proj_py = ricocheting_projectile.pixel_y + (pixel_motion ? ricocheting_projectile.step_y : 0)
	var/self_px = pixel_x + (pixel_motion ? step_x : 0)
	var/self_py = pixel_y + (pixel_motion ? step_y : 0)
	return get_angle_raw(ricocheting_projectile.x, ricocheting_projectile.y, proj_px, proj_py, x, y, self_px, self_py)

/mob/living/proc/dmrun_disarm_shove(mob/living/target, obj/item/weapon, shove_flags)
	var/pixel_shove = dmrun_cell_movement_enabled() && target.dmrun_can_pixel_move()
	var/shove_dir = dmrun_cell_movement_enabled() ? (dmrun_pixel_dir(src, target) || get_dir(loc, target.loc) || dir) : get_dir(loc, target.loc)
	var/turf/target_shove_turf = get_step(target.loc, shove_dir)
	var/turf/target_old_turf = target.loc

	if(pixel_shove)
		var/atom/pixel_blocker = null
		target.dmrun_last_pixel_blocker = null
		if(shove_flags & SHOVE_CAN_MOVE)
			var/raw_dx = dmrun_pixel_dx(src, target)
			var/raw_dy = dmrun_pixel_dy(src, target)
			var/mag = sqrt(raw_dx * raw_dx + raw_dy * raw_dy)
			var/vx = 0
			var/vy = 0
			if(mag > 0)
				vx = raw_dx / mag
				vy = raw_dy / mag
			else
				var/fx = !!(shove_dir & EAST) - !!(shove_dir & WEST)
				var/fy = !!(shove_dir & NORTH) - !!(shove_dir & SOUTH)
				var/fmag = sqrt(fx * fx + fy * fy)
				if(fmag > 0)
					vx = fx / fmag
					vy = fy / fmag
			// Two ~14px sub-steps (~28px total knockback) stopping cleanly at the first pixel AABB obstacle.
			var/dx1 = round(vx * 14, 1)
			var/dy1 = round(vy * 14, 1)
			var/dx2 = round(vx * 28, 1) - dx1
			var/dy2 = round(vy * 28, 1) - dy1
			if(dx1 || dy1)
				target.dmrun_step_pixels(dx1, dy1, update_direction = FALSE, ignore_mobswap = TRUE, suppress_bump = TRUE)
				pixel_blocker = target.dmrun_last_pixel_blocker
			if(!pixel_blocker && !QDELETED(target) && target.dmrun_can_pixel_move() && (dx2 || dy2))
				target.dmrun_step_pixels(dx2, dy2, update_direction = FALSE, ignore_mobswap = TRUE, suppress_bump = TRUE)
				pixel_blocker = target.dmrun_last_pixel_blocker
			if(QDELETED(target))
				return null
			if(pixel_blocker)
				shove_flags |= SHOVE_BLOCKED
				target_shove_turf = get_turf(pixel_blocker)
				if(dmrun_is_directional_border(pixel_blocker))
					shove_flags |= SHOVE_DIRECTIONAL_BLOCKED
				else if(target_shove_turf)
					SEND_SIGNAL(target_shove_turf, COMSIG_LIVING_DISARM_PRESHOVE, src, target, weapon)
			else
				target_shove_turf = null
				// Shoving into an open closet/locker closes it onto the target on pixel overlap (3x3 across tile seams).
				if(isturf(target.loc))
					var/list/tbox = dmrun_pixel_box(target)
					for(var/obj/structure/closet/open_closet in range(1, target.loc))
						if(open_closet.opened && dmrun_box_hits_atom(tbox, open_closet))
							target_shove_turf = open_closet.loc
							break
	else
		//Are we hitting anything? or
		if(shove_flags & SHOVE_CAN_MOVE)
			if(SEND_SIGNAL(target_shove_turf, COMSIG_LIVING_DISARM_PRESHOVE, src, target, weapon) & COMSIG_LIVING_ACT_SOLID)
				shove_flags |= SHOVE_BLOCKED
			else
				target.Move(target_shove_turf, shove_dir)
				if(get_turf(target) == target_old_turf)
					shove_flags |= SHOVE_BLOCKED

	if(!(shove_flags & SHOVE_BLOCKED))
		target.setGrabState(GRAB_PASSIVE)

	//Directional checks to make sure that we're not shoving through a windoor or something like that
	if(!pixel_shove && (shove_flags & SHOVE_BLOCKED) && (shove_dir in GLOB.cardinals))
		var/turf/target_turf = get_turf(target)
		for(var/obj/obj_content in target_turf)
			if(obj_content.flags_1 & ON_BORDER_1 && obj_content.dir == shove_dir && obj_content.density)
				shove_flags |= SHOVE_DIRECTIONAL_BLOCKED
				break
		if(target_turf != target_shove_turf && !(shove_flags & SHOVE_DIRECTIONAL_BLOCKED)) //Make sure that we don't run the exact same check twice on the same tile
			for(var/obj/obj_content in target_shove_turf)
				if(obj_content.flags_1 & ON_BORDER_1 && obj_content.dir == REVERSE_DIR(shove_dir) && obj_content.density)
					shove_flags |= SHOVE_DIRECTIONAL_BLOCKED
					break

	return list(target_shove_turf, shove_flags)


// ============================================================================
// code/datums/timed_actions.dm
// ============================================================================

/datum/timed_action
	/// Initial pixel coordinates of the user when DMRun pixel movement is active
	var/dmrun_start_user_x
	var/dmrun_start_user_y
	var/dmrun_start_user_z
	/// Initial pixel coordinates of non-user targets when DMRun pixel movement is active
	var/list/dmrun_start_target_x
	var/list/dmrun_start_target_y
	var/list/dmrun_start_target_z

/datum/timed_action/proc/dmrun_record_start_positions()
	if(!dmrun_cell_movement_enabled())
		return
	dmrun_start_user_x = dmrun_pixel_x(user)
	dmrun_start_user_y = dmrun_pixel_y(user)
	dmrun_start_user_z = get_turf(user)?.z
	for(var/atom/target as anything in targets)
		if(!target || target == user)
			continue
		LAZYSET(dmrun_start_target_x, target, dmrun_pixel_x(target))
		LAZYSET(dmrun_start_target_y, target, dmrun_pixel_y(target))
		LAZYSET(dmrun_start_target_z, target, get_turf(target)?.z)

/datum/timed_action/proc/dmrun_clear_start_positions()
	dmrun_start_target_x = null
	dmrun_start_target_y = null
	dmrun_start_target_z = null

/datum/timed_action/proc/dmrun_on_target_deleted(datum/source)
	LAZYREMOVE(dmrun_start_target_x, source)
	LAZYREMOVE(dmrun_start_target_y, source)
	LAZYREMOVE(dmrun_start_target_z, source)

/datum/timed_action/proc/dmrun_check_process_drift()
	if(!dmrun_cell_movement_enabled())
		return FALSE
	if(user && !(timed_action_flags & IGNORE_USER_LOC_CHANGE) && isturf(user.loc))
		if(isnull(user.drift_handler))
			if(!isnull(dmrun_start_user_z) && dmrun_moved_too_far(user, dmrun_start_user_x, dmrun_start_user_y, dmrun_start_user_z))
				cancel()
				return TRUE
		else if(!isnull(dmrun_start_user_z))
			for(var/atom/target as anything in targets)
				if(!target || target == user || dmrun_pixel_carrier(target) == user)
					continue
				if(!target.Adjacent(user))
					cancel()
					return TRUE
				if(!isnull(LAZYACCESS(dmrun_start_target_z, target)) && dmrun_relative_drift_too_far(user, target, dmrun_start_user_x, dmrun_start_user_y, dmrun_start_user_z, LAZYACCESS(dmrun_start_target_x, target), LAZYACCESS(dmrun_start_target_y, target), LAZYACCESS(dmrun_start_target_z, target)))
					cancel()
					return TRUE
	if(!(timed_action_flags & IGNORE_TARGET_LOC_CHANGE))
		for(var/atom/target as anything in targets)
			if(!target || target == user || !ismovable(target))
				continue
			var/atom/movable/MT = target
			if(!isturf(MT.loc) || isnull(LAZYACCESS(dmrun_start_target_z, MT)))
				continue
			if(isnull(MT.drift_handler))
				var/t_cur_x = dmrun_pixel_x(MT)
				var/t_cur_y = dmrun_pixel_y(MT)
				var/turf/t_turf = get_turf(MT)
				if(!t_turf || t_turf.z != LAZYACCESS(dmrun_start_target_z, MT) || isnull(t_cur_x) || isnull(t_cur_y))
					cancel()
					return TRUE
				var/t_dx = t_cur_x - LAZYACCESS(dmrun_start_target_x, MT)
				var/t_dy = t_cur_y - LAZYACCESS(dmrun_start_target_y, MT)
				if(t_dx * t_dx + t_dy * t_dy > 576)
					cancel()
					return TRUE
			else if(user)
				if(!MT.Adjacent(user) || dmrun_relative_drift_too_far(user, MT, dmrun_start_user_x, dmrun_start_user_y, dmrun_start_user_z, LAZYACCESS(dmrun_start_target_x, MT), LAZYACCESS(dmrun_start_target_y, MT), LAZYACCESS(dmrun_start_target_z, MT)))
					cancel()
					return TRUE
	return FALSE

/datum/timed_action/proc/dmrun_moved_too_far(atom/A, start_x, start_y, start_z)
	if(isnull(start_x) || isnull(start_y) || isnull(start_z))
		return TRUE
	var/turf/T = get_turf(A)
	if(!T || T.z != start_z)
		return TRUE
	var/cur_x = dmrun_pixel_x(A)
	var/cur_y = dmrun_pixel_y(A)
	if(isnull(cur_x) || isnull(cur_y))
		return TRUE
	var/dx = cur_x - start_x
	var/dy = cur_y - start_y
	return (dx * dx + dy * dy) > (DMRUN_DO_AFTER_MOVE_PX * DMRUN_DO_AFTER_MOVE_PX)

/datum/timed_action/proc/dmrun_relative_drift_too_far(atom/A, atom/B, start_ax, start_ay, start_az, start_bx, start_by, start_bz)
	if(isnull(start_ax) || isnull(start_ay) || isnull(start_az) || isnull(start_bx) || isnull(start_by) || isnull(start_bz))
		return TRUE
	var/turf/TA = get_turf(A)
	var/turf/TB = get_turf(B)
	if(!TA || !TB || TA.z != start_az || TB.z != start_bz || TA.z != TB.z)
		return TRUE
	var/cur_ax = dmrun_pixel_x(A)
	var/cur_ay = dmrun_pixel_y(A)
	var/cur_bx = dmrun_pixel_x(B)
	var/cur_by = dmrun_pixel_y(B)
	if(isnull(cur_ax) || isnull(cur_ay) || isnull(cur_bx) || isnull(cur_by))
		return TRUE
	var/rdx = (cur_bx - cur_ax) - (start_bx - start_ax)
	var/rdy = (cur_by - cur_ay) - (start_by - start_ay)
	return (rdx * rdx + rdy * rdy) > (DMRUN_DO_AFTER_MOVE_PX * DMRUN_DO_AFTER_MOVE_PX)

/datum/timed_action/proc/dmrun_handle_user_moved_static(atom/old_loc)
	if(!dmrun_cell_movement_enabled() || !isturf(old_loc) || !isturf(user.loc) || dmrun_moved_too_far(user, dmrun_start_user_x, dmrun_start_user_y, dmrun_start_user_z))
		return FALSE
	for(var/atom/target as anything in targets)
		if(target == user || dmrun_pixel_carrier(target) == user)
			continue
		if(!target.Adjacent(user))
			cancel()
			return TRUE
	return TRUE

/datum/timed_action/proc/dmrun_check_user_drift_target(atom/target)
	if(dmrun_cell_movement_enabled() && target != user && dmrun_pixel_carrier(target) != user && !isnull(LAZYACCESS(dmrun_start_target_z, target)))
		if(dmrun_relative_drift_too_far(user, target, dmrun_start_user_x, dmrun_start_user_y, dmrun_start_user_z, LAZYACCESS(dmrun_start_target_x, target), LAZYACCESS(dmrun_start_target_y, target), LAZYACCESS(dmrun_start_target_z, target)))
			cancel()
			return TRUE
	return FALSE

/datum/timed_action/proc/dmrun_allow_target_moved_static(atom/movable/source, atom/old_loc)
	if(dmrun_cell_movement_enabled() && isnull(source.drift_handler) && isturf(old_loc) && isturf(source.loc))
		var/t_start_z = LAZYACCESS(dmrun_start_target_z, source)
		var/t_cur_x = dmrun_pixel_x(source)
		var/t_cur_y = dmrun_pixel_y(source)
		if(!isnull(t_start_z) && source.loc.z == t_start_z && !isnull(t_cur_x) && !isnull(t_cur_y))
			var/t_dx = t_cur_x - LAZYACCESS(dmrun_start_target_x, source)
			var/t_dy = t_cur_y - LAZYACCESS(dmrun_start_target_y, source)
			if(t_dx * t_dx + t_dy * t_dy <= 576 && source.Adjacent(user))
				return TRUE
	return FALSE

/datum/timed_action/proc/dmrun_check_target_drift(atom/movable/source)
	if(dmrun_cell_movement_enabled() && !isnull(LAZYACCESS(dmrun_start_target_z, source)) && dmrun_relative_drift_too_far(user, source, dmrun_start_user_x, dmrun_start_user_y, dmrun_start_user_z, LAZYACCESS(dmrun_start_target_x, source), LAZYACCESS(dmrun_start_target_y, source), LAZYACCESS(dmrun_start_target_z, source)))
		cancel()


// ============================================================================
// code/modules/assembly/infrared.dm
// ============================================================================

/obj/item/assembly/infra
	/// Movers currently on beam/buffer turfs watched for intra-tile pixel crossings.
	var/tmp/list/dmrun_watched_movers

/obj/item/assembly/infra/proc/dmrun_atom_hits_beam(atom/movable/cand, turf/end_turf = null)
	if(!cand)
		return FALSE
	var/atom/start_loc = holder || src
	var/turf/start_turf = get_turf(start_loc)
	if(!isturf(start_turf))
		return FALSE
	var/turf/far_turf = end_turf || get_ranged_target_turf(start_turf, dir, max_beam_length + 1)
	if(!isturf(far_turf))
		return FALSE
	var/sx = dmrun_pixel_x(start_loc) + pixel_x
	var/sy = dmrun_pixel_y(start_loc) + pixel_y
	if(isnull(sx) || isnull(sy))
		return FALSE
	var/dir_dx = !!(dir & EAST) - !!(dir & WEST)
	var/dir_dy = !!(dir & NORTH) - !!(dir & SOUTH)
	var/ex = (far_turf.x - 1) * ICON_SIZE_X + pixel_x + dir_dx * (ICON_SIZE_X * 0.5)
	var/ey = (far_turf.y - 1) * ICON_SIZE_Y + pixel_y + dir_dy * (ICON_SIZE_Y * 0.5)
	return !!dmrun_ray_hits_atom(sx, sy, ex, ey, cand, 1)

/obj/item/assembly/infra/proc/dmrun_watch_mover(atom/movable/mover)
	if(!mover || QDELETED(mover))
		return
	if(!dmrun_watched_movers)
		dmrun_watched_movers = list()
	if(dmrun_watched_movers[mover])
		return
	dmrun_watched_movers[mover] = TRUE
	RegisterSignal(mover, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_watched_step))
	RegisterSignal(mover, COMSIG_MOVABLE_MOVED, PROC_REF(dmrun_watched_moved))
	RegisterSignal(mover, COMSIG_QDELETING, PROC_REF(dmrun_unwatch_mover))

/obj/item/assembly/infra/proc/dmrun_unwatch_mover(atom/movable/mover)
	SIGNAL_HANDLER
	if(!mover || !dmrun_watched_movers || !dmrun_watched_movers[mover])
		return
	dmrun_watched_movers -= mover
	UnregisterSignal(mover, list(COMSIG_DMRUN_PIXEL_STEP, COMSIG_MOVABLE_MOVED, COMSIG_QDELETING))

/obj/item/assembly/infra/proc/dmrun_clear_watched_movers()
	if(!length(dmrun_watched_movers))
		return
	var/list/to_clear = dmrun_watched_movers.Copy()
	dmrun_watched_movers = null
	for(var/atom/movable/mover as anything in to_clear)
		if(!QDELETED(mover))
			UnregisterSignal(mover, list(COMSIG_DMRUN_PIXEL_STEP, COMSIG_MOVABLE_MOVED, COMSIG_QDELETING))

/obj/item/assembly/infra/proc/dmrun_watched_moved(atom/movable/mover)
	SIGNAL_HANDLER
	if(!active_beam)
		dmrun_unwatch_mover(mover)
		return
	if(mover.loc == buffer_turf)
		return
	for(var/i in 2 to length(active_beam.elements))
		var/obj/effect/ebeam/elem = active_beam.elements[i]
		if(elem?.loc == mover.loc)
			return
	dmrun_unwatch_mover(mover)

/obj/item/assembly/infra/proc/dmrun_watched_step(atom/movable/mover)
	SIGNAL_HANDLER
	if(QDELETED(src) || !active_beam || !dmrun_cell_movement_enabled())
		dmrun_unwatch_mover(mover)
		return
	if(mover.loc == buffer_turf)
		if(!atom_blocks_beam(mover) || !dmrun_atom_hits_beam(mover, buffer_turf))
			dmrun_unwatch_mover(mover)
			make_beam()
		return
	var/obj/effect/ebeam/hit_elem
	for(var/i in 2 to length(active_beam.elements))
		var/obj/effect/ebeam/elem = active_beam.elements[i]
		if(elem?.loc == mover.loc)
			hit_elem = elem
			break
	if(!hit_elem)
		dmrun_unwatch_mover(mover)
		return
	if(!atom_blocks_beam(mover))
		return
	if(dmrun_atom_hits_beam(mover, mover.loc))
		dmrun_unwatch_mover(mover)
		beam_trigger(hit_elem, mover)

/obj/item/assembly/infra/proc/dmrun_emitter_pixel_step(atom/movable/source)
	SIGNAL_HANDLER
	if(on && secured)
		make_beam()

/obj/item/assembly/infra/proc/dmrun_watch_beam_turfs(list/turf/final_turfs, turf/start_turf)
	if(!dmrun_cell_movement_enabled())
		return
	for(var/turf/beam_tile as anything in final_turfs)
		if(beam_tile == start_turf)
			continue
		for(var/atom/movable/cand as anything in beam_tile)
			if(atom_blocks_beam(cand))
				dmrun_watch_mover(cand)
	if(!isnull(buffer_turf))
		for(var/atom/movable/blocker as anything in buffer_turf)
			if(atom_blocks_beam(blocker) && dmrun_atom_hits_beam(blocker, buffer_turf))
				dmrun_watch_mover(blocker)

/obj/item/assembly/infra/proc/dmrun_defer_beam_entered(obj/effect/ebeam/hit, atom/movable/entered)
	if(dmrun_cell_movement_enabled() && !dmrun_atom_hits_beam(entered, hit.loc))
		dmrun_watch_mover(entered)
		return TRUE
	return FALSE


// ============================================================================
// code/datums/beam.dm
// ============================================================================

/datum/beam
	/// World time of last pixel-step redraw to coalesce to at most once per tick.
	var/tmp/dmrun_last_draw_time = 0
	/// Last drawn world-pixel endpoints for reacting segment-vs-AABB checks.
	var/tmp/dmrun_x0 = 0
	var/tmp/dmrun_y0 = 0
	var/tmp/dmrun_x1 = 0
	var/tmp/dmrun_y1 = 0

/datum/beam/proc/dmrun_register_pixel_steps()
	if(ismovable(origin))
		RegisterSignal(origin, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_on_pixel_step), override = TRUE)
	if(ismovable(target) && target != origin)
		RegisterSignal(target, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_on_pixel_step), override = TRUE)

/datum/beam/proc/dmrun_unregister_pixel_steps()
	if(ismovable(origin))
		UnregisterSignal(origin, COMSIG_DMRUN_PIXEL_STEP)
	if(ismovable(target) && target != origin)
		UnregisterSignal(target, COMSIG_DMRUN_PIXEL_STEP)

/datum/beam/proc/dmrun_on_pixel_step(atom/movable/mover, old_step_x, old_step_y, new_step_x, new_step_y)
	SIGNAL_HANDLER
	if(QDELING(src) || !dmrun_cell_movement_enabled())
		return
	if(QDELETED(origin) || QDELETED(target) || origin.z != target.z || dmrun_pixel_dist_tiles(origin, target) >= max_distance)
		qdel(src)
		return
	if(dmrun_last_draw_time == world.time)
		return
	dmrun_last_draw_time = world.time
	if(animate && world.tick_lag > pending_animate_time)
		pending_animate_time = world.tick_lag
	Draw()

/datum/beam/proc/dmrun_should_cancel_redraw()
	var/too_far = dmrun_cell_movement_enabled() ? (dmrun_pixel_dist_tiles(origin, target) >= max_distance) : (get_dist(origin, target) >= max_distance)
	return QDELETED(origin) || QDELETED(target) || too_far || origin.z != target.z

/datum/beam/proc/dmrun_sync_draw_endpoints(origin_px, origin_py, target_px, target_py)
	if(!dmrun_cell_movement_enabled())
		return null
	var/atom/origin_carrier = dmrun_pixel_carrier(origin)
	if(ismovable(origin_carrier))
		var/atom/movable/movable_origin = origin_carrier
		origin_px += movable_origin.step_x
		origin_py += movable_origin.step_y
	var/atom/target_carrier = dmrun_pixel_carrier(target)
	if(ismovable(target_carrier))
		var/atom/movable/movable_target = target_carrier
		target_px += movable_target.step_x
		target_py += movable_target.step_y
	var/turf/dmrun_ot = get_turf(origin)
	var/turf/dmrun_tt = get_turf(target)
	dmrun_x0 = ((dmrun_ot ? dmrun_ot.x : origin.x) - 1) * ICON_SIZE_X + origin_px
	dmrun_y0 = ((dmrun_ot ? dmrun_ot.y : origin.y) - 1) * ICON_SIZE_Y + origin_py
	dmrun_x1 = ((dmrun_tt ? dmrun_tt.x : target.x) - 1) * ICON_SIZE_X + target_px
	dmrun_y1 = ((dmrun_tt ? dmrun_tt.y : target.y) - 1) * ICON_SIZE_Y + target_py
	dmrun_last_draw_time = world.time
	return list(origin_px, origin_py, target_px, target_py)

/obj/effect/ebeam/reacting
	/// Movables on our turf currently tracked for intra-tile pixel-step intersection.
	var/tmp/list/dmrun_tracked_atoms
	/// Movables currently intersecting our beam segment (so beam_entered/beam_exited fire cleanly once).
	var/tmp/list/dmrun_inside_atoms

/obj/effect/ebeam/reacting/Destroy()
	if(length(dmrun_tracked_atoms))
		for(var/atom/movable/tracked as anything in dmrun_tracked_atoms)
			if(!QDELETED(tracked))
				UnregisterSignal(tracked, COMSIG_DMRUN_PIXEL_STEP)
		dmrun_tracked_atoms = null
	dmrun_inside_atoms = null
	return ..()

/obj/effect/ebeam/reacting/proc/dmrun_track_atom(atom/movable/mover)
	if(!ismovable(mover) || mover == src || istype(mover, /obj/effect/ebeam) || LAZYACCESS(dmrun_tracked_atoms, mover))
		return
	LAZYSET(dmrun_tracked_atoms, mover, TRUE)
	RegisterSignal(mover, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_on_atom_pixel_step))

/obj/effect/ebeam/reacting/proc/dmrun_untrack_atom(atom/movable/mover)
	if(!LAZYACCESS(dmrun_tracked_atoms, mover))
		return
	LAZYREMOVE(dmrun_tracked_atoms, mover)
	if(!QDELETED(mover))
		UnregisterSignal(mover, COMSIG_DMRUN_PIXEL_STEP)

/obj/effect/ebeam/reacting/proc/dmrun_on_atom_pixel_step(atom/movable/mover, old_step_x, old_step_y, new_step_x, new_step_y)
	SIGNAL_HANDLER
	if(isnull(owner) || QDELETED(owner) || !dmrun_cell_movement_enabled())
		return
	var/hits = !!dmrun_ray_hits_atom(owner.dmrun_x0, owner.dmrun_y0, owner.dmrun_x1, owner.dmrun_y1, mover, 4)
	var/was_inside = !!LAZYACCESS(dmrun_inside_atoms, mover)
	if(hits && !was_inside)
		LAZYSET(dmrun_inside_atoms, mover, TRUE)
		beam_entered(mover)
	else if(!hits && was_inside)
		LAZYREMOVE(dmrun_inside_atoms, mover)
		beam_exited(mover)

/obj/effect/ebeam/reacting/proc/dmrun_handle_entered(atom/movable/entered)
	if(!dmrun_cell_movement_enabled())
		return FALSE
	if(entered == src || istype(entered, /obj/effect/ebeam))
		return TRUE
	dmrun_track_atom(entered)
	if(dmrun_ray_hits_atom(owner.dmrun_x0, owner.dmrun_y0, owner.dmrun_x1, owner.dmrun_y1, entered, 4))
		LAZYSET(dmrun_inside_atoms, entered, TRUE)
		beam_entered(entered)
	return TRUE

/obj/effect/ebeam/reacting/proc/dmrun_handle_exited(atom/movable/exited)
	if(!dmrun_cell_movement_enabled())
		return FALSE
	dmrun_untrack_atom(exited)
	if(LAZYACCESS(dmrun_inside_atoms, exited))
		LAZYREMOVE(dmrun_inside_atoms, exited)
		beam_exited(exited)
	return TRUE


// ============================================================================
// code/game/objects/items.dm
// ============================================================================

/obj/item/proc/dmrun_block_oversized_pickup(mob/living/user)
	if(isliving(user) && !(item_flags & (ABSTRACT|HAND_ITEM)) && loc != user && (!loc || loc.loc != user) && !HAS_TRAIT(src, TRAIT_TELEKINESIS_CONTROLLED))
		var/datum/dna/picker_dna = user.has_dna()
		if(!(picker_dna?.check_mutation(/datum/mutation/telekinesis)))
			var/item_scale = dmrun_effective_scale(src)
			if(item_scale > 1.25 && item_scale > dmrun_mob_scale(user) * 2.0)
				to_chat(user, span_warning(LANG("manual.dmrun_item_too_large_pickup", list(src)))) // ZH EDIT CHANGE - I18N
				return TRUE
	return FALSE

/obj/item/proc/dmrun_sync_thrown_position(mob/user)
	if(dmrun_cell_movement_enabled() && !QDELETED(src) && ismob(user) && loc == user.loc && isturf(loc))
		pixel_x = base_pixel_x
		pixel_y = base_pixel_y
		dmrun_set_cell_step(src, user.step_x, user.step_y)

/obj/item/proc/dmrun_pickup_anim_target(atom/target, turf/source, image/pickup_animation, to_x, to_y)
	if(dmrun_cell_movement_enabled())
		if(src.loc == source && (step_x || step_y))
			pickup_animation.pixel_x += step_x
			pickup_animation.pixel_y += step_y
		var/dx = dmrun_pixel_dx(source, target)
		var/dy = dmrun_pixel_dy(source, target)
		if(dx || dy)
			to_x += dx
			to_y += dy
		else
			to_y += 10
			pickup_animation.pixel_x += 6 * (prob(50) ? 1 : -1)
	else
		var/direction = get_dir(source, target)
		if(direction & NORTH)
			to_y += 32
		else if(direction & SOUTH)
			to_y -= 32
		if(direction & EAST)
			to_x += 32
		else if(direction & WEST)
			to_x -= 32
		if(!direction)
			to_y += 10
			pickup_animation.pixel_x += 6 * (prob(50) ? 1 : -1) //6 to the right or left, helps break up the straight upward move
	return list(to_x, to_y)

/obj/item/proc/dmrun_drop_anim_origin(atom/moving_from, turf/current_turf, from_x, from_y)
	if(dmrun_cell_movement_enabled())
		var/dx = dmrun_pixel_dx(src, moving_from)
		var/dy = dmrun_pixel_dy(src, moving_from)
		if(dx || dy)
			from_x += dx
			from_y += dy
			if(abs(from_x - pixel_x) < 4 && abs(from_y - (pixel_y + pixel_z)) < 4)
				from_y += 10
		else
			from_y += 10
			from_x += 6 * (prob(50) ? 1 : -1)
	else
		var/direction = get_dir(moving_from, current_turf)
		if(direction & NORTH)
			from_y -= 32
		else if(direction & SOUTH)
			from_y += 32
		if(direction & EAST)
			from_x -= 32
		else if(direction & WEST)
			from_x += 32
		if(!direction)
			from_y += 10
			from_x += 6 * (prob(50) ? 1 : -1) //6 to the right or left, helps break up the straight upward move
	return list(from_x, from_y)

/obj/item/proc/dmrun_attack_anim_vector(atom/movable/attacker, atom/attacked_atom)
	var/list/border_off = dmrun_attack_border_offset(attacker, attacked_atom)
	if(!dmrun_cell_movement_enabled())
		var/tile_dir = get_dir(attacker, attacked_atom)
		if(!tile_dir && border_off)
			tile_dir = attacked_atom.dir
		return list(tile_dir, null)
	var/pdx = dmrun_pixel_dx(attacker, attacked_atom)
	var/pdy = dmrun_pixel_dy(attacker, attacked_atom)
	if(isnum(pdx) && isnum(pdy))
		if(border_off)
			pdx += border_off[1]
			pdy += border_off[2]
		if(pdx || pdy)
			var/adx = abs(pdx)
			var/ady = abs(pdy)
			var/direction
			if(adx > ady * 2.414)
				direction = pdx > 0 ? EAST : WEST
			else if(ady > adx * 2.414)
				direction = pdy > 0 ? NORTH : SOUTH
			else
				direction = (pdx > 0 ? EAST : WEST) | (pdy > 0 ? NORTH : SOUTH)
			return list(direction, delta_to_angle(pdx, pdy))
	var/fallback_dir = get_dir(attacker, attacked_atom)
	if(!fallback_dir && border_off)
		fallback_dir = attacked_atom.dir
	return list(fallback_dir, null)


// ============================================================================
// code/controllers/subsystem/explosions.dm
// ============================================================================

/datum/controller/subsystem/explosions
	/// Temporary exact pixel origin passed synchronously from explode() into propagate_blastwave().
	var/tmp/dmrun_pending_origin_px
	var/tmp/dmrun_pending_origin_py

/datum/controller/subsystem/explosions/proc/dmrun_capture_origin(atom/origin)
	if(dmrun_cell_movement_enabled())
		dmrun_pending_origin_px = dmrun_pixel_x(origin)
		dmrun_pending_origin_py = dmrun_pixel_y(origin)
	else
		dmrun_pending_origin_px = null
		dmrun_pending_origin_py = null

/datum/controller/subsystem/explosions/proc/dmrun_consume_origin(atom/epicenter)
	var/origin_px = dmrun_pending_origin_px
	var/origin_py = dmrun_pending_origin_py
	dmrun_pending_origin_px = null
	dmrun_pending_origin_py = null
	if(dmrun_cell_movement_enabled() && (!isnum(origin_px) || !isnum(origin_py)))
		origin_px = dmrun_pixel_x(epicenter)
		origin_py = dmrun_pixel_y(epicenter)
	return list(origin_px, origin_py)

/datum/controller/subsystem/explosions/proc/dmrun_flash_out_of_range(mob/living/L, flash_range, list/dmrun_origin)
	if(!dmrun_cell_movement_enabled() || !length(dmrun_origin))
		return FALSE
	var/origin_px = dmrun_origin[1]
	var/origin_py = dmrun_origin[2]
	if(!isnum(origin_px) || !isnum(origin_py))
		return FALSE
	if(dmrun_is_oversized_transform(L))
		var/list/lbox = dmrun_visual_box(L)
		if(lbox)
			var/fdx = (origin_px < lbox[1]) ? (lbox[1] - origin_px) : ((origin_px > lbox[3]) ? (origin_px - lbox[3]) : 0)
			var/fdy = (origin_py < lbox[2]) ? (lbox[2] - origin_py) : ((origin_py > lbox[4]) ? (origin_py - lbox[4]) : 0)
			if(sqrt(fdx * fdx + fdy * fdy) > (flash_range + 0.5) * ICON_SIZE_ALL)
				return TRUE
	else
		var/lx = dmrun_pixel_x(L)
		var/ly = dmrun_pixel_y(L)
		if(isnum(lx) && isnum(ly) && sqrt((lx - origin_px) ** 2 + (ly - origin_py) ** 2) > (flash_range + 0.5) * ICON_SIZE_ALL)
			return TRUE
	return FALSE

/datum/controller/subsystem/explosions/proc/dmrun_set_throw_origin(list/throwingturf, list/dmrun_origin)
	if(!length(dmrun_origin) || !isnum(dmrun_origin[1]) || !isnum(dmrun_origin[2]))
		return
	if(length(throwingturf) >= 6)
		throwingturf[5] = dmrun_origin[1]
		throwingturf[6] = dmrun_origin[2]
	else
		throwingturf += dmrun_origin[1]
		throwingturf += dmrun_origin[2]

/datum/controller/subsystem/explosions/proc/dmrun_blast_oversized_atoms(x0, y0, z0, devastation_range, heavy_impact_range, light_impact_range, explosion_direction, explosion_arc, list/dmrun_origin, list/dmrun_turf_severity)
	var/blast_rad = max(devastation_range, heavy_impact_range, light_impact_range)
	var/ov_rad = ceil(blast_rad) + 1
	var/list/atom/movable/oversized_targets = (blast_rad > 0) ? dmrun_get_oversized_atoms(z0, x0 - ov_rad, y0 - ov_rad, x0 + ov_rad, y0 + ov_rad, 0) : null
	if(!length(oversized_targets))
		return
	var/origin_px = length(dmrun_origin) ? dmrun_origin[1] : null
	var/origin_py = length(dmrun_origin) ? dmrun_origin[2] : null
	var/blast_px = isnum(origin_px) ? origin_px : (x0 - 1) * ICON_SIZE_X
	var/blast_py = isnum(origin_py) ? origin_py : (y0 - 1) * ICON_SIZE_Y
	for(var/atom/movable/oversized_atom as anything in oversized_targets)
		if(QDELETED(oversized_atom) || !isturf(oversized_atom.loc) || oversized_atom.z != z0 || dmrun_turf_severity[oversized_atom.loc])
			continue
		var/list/vbox = dmrun_visual_box(oversized_atom)
		if(!vbox)
			continue
		var/near_x = clamp(blast_px, vbox[1], vbox[3])
		var/near_y = clamp(blast_py, vbox[2], vbox[4])
		var/edge_dx = near_x - blast_px
		var/edge_dy = near_y - blast_py
		var/edge_dist = sqrt(edge_dx * edge_dx + edge_dy * edge_dy) / ICON_SIZE_ALL
		if(explosion_arc < 360 && (edge_dx || edge_dy))
			if(abs(closer_angle_difference(explosion_direction, delta_to_angle(edge_dx, edge_dy))) > explosion_arc * 0.5)
				continue
		var/edge_severity = EXPLODE_NONE
		if(edge_dist < devastation_range)
			edge_severity = EXPLODE_DEVASTATE
		else if(edge_dist < heavy_impact_range)
			edge_severity = EXPLODE_HEAVY
		else if(edge_dist < light_impact_range)
			edge_severity = EXPLODE_LIGHT
		switch(edge_severity)
			if(EXPLODE_DEVASTATE)
				SSexplosions.high_mov_atom += oversized_atom
			if(EXPLODE_HEAVY)
				SSexplosions.med_mov_atom += oversized_atom
			if(EXPLODE_LIGHT)
				SSexplosions.low_mov_atom += oversized_atom

/datum/controller/subsystem/explosions/proc/dmrun_throw_explosion_atom(atom/movable/movable, turf/center, list/details, atom_throw_range, base_throw_speed)
	var/movable_scale = isliving(movable) ? dmrun_mob_scale(movable) : dmrun_effective_scale(movable)
	if(movable_scale > 1)
		atom_throw_range = round(atom_throw_range / max(1, movable_scale), 1)
		if(atom_throw_range < 1)
			return
	var/origin_px = length(details) >= 6 ? details[5] : null
	var/origin_py = length(details) >= 6 ? details[6] : null
	if(dmrun_cell_movement_enabled() && isnum(origin_px) && isnum(origin_py))
		var/mx = dmrun_pixel_x(movable)
		var/my = dmrun_pixel_y(movable)
		var/vx = isnum(mx) ? (mx - origin_px) : 0
		var/vy = isnum(my) ? (my - origin_py) : 0
		if(!vx && !vy)
			var/rand_ang = rand(0, 359)
			vx = sin(rand_ang)
			vy = cos(rand_ang)
		var/throw_spd = movable_scale > 1 ? max(1, round(base_throw_speed / max(1, sqrt(movable_scale)), 1)) : base_throw_speed
		dmrun_throw_along_vector(movable, vx, vy, atom_throw_range, throw_spd)
		return
	var/turf/throw_at = get_ranged_target_turf_direct(movable, center, atom_throw_range, 180)
	movable.throw_at(throw_at, atom_throw_range, base_throw_speed, quickstart = FALSE)


// ============================================================================
// code/datums/components/slippery.dm
// ============================================================================

/datum/component/slippery
	/// Weakrefs of living movers currently standing on the edge of a SLIPPERY_TURF awaiting >=40% coverage.
	var/tmp/list/dmrun_edge_watchers

/datum/component/slippery/proc/dmrun_defer_turf_slip(turf/turf, atom/movable/arrived)
	if(dmrun_cell_movement_enabled() && arrived.dmrun_can_pixel_move() && !dmrun_turf_coverage_ok(turf, arrived))
		dmrun_watch_edge_mover(arrived)
		return TRUE
	return FALSE

/datum/component/slippery/proc/dmrun_block_item_slip(datum/source, atom/movable/arrived)
	if(!isturf(source) || !dmrun_cell_movement_enabled() || !ismovable(parent))
		return FALSE
	if(arrived.dmrun_can_pixel_move() && !dmrun_pixel_hazard_touching(arrived, parent, 10))
		return TRUE
	// Proportional item slip resistance: a giant >= 3x larger than a loose slippery floor item
	// (e.g. 4x giant vs 1x banana peel) steps right over it, whereas a scaled peel still slips them.
	if(isitem(parent) && !holder && dmrun_mob_scale(arrived) >= dmrun_effective_scale(parent) * 3)
		return TRUE
	return FALSE

/// Returns TRUE if mover's foot footprint covers >= 40% of min(foot_area, turf_area) or its foot center lies strictly inside the wet turf.
/datum/component/slippery/proc/dmrun_turf_coverage_ok(turf/T, atom/movable/arrived)
	if(!T || !arrived)
		return TRUE
	var/ax = dmrun_pixel_x(arrived)
	var/ay = dmrun_pixel_y(arrived)
	if(isnull(ax) || isnull(ay))
		return TRUE
	var/tx1 = (T.x - 1) * ICON_SIZE_X - 16
	var/ty1 = (T.y - 1) * ICON_SIZE_Y - 16
	var/tx2 = tx1 + ICON_SIZE_X
	var/ty2 = ty1 + ICON_SIZE_Y
	var/list/fbox = dmrun_foot_box(arrived)
	if(fbox)
		var/fw = max(1, fbox[3] - fbox[1])
		var/fh = max(1, fbox[4] - fbox[2])
		var/ix1 = max(fbox[1], tx1)
		var/iy1 = max(fbox[2], ty1)
		var/ix2 = min(fbox[3], tx2)
		var/iy2 = min(fbox[4], ty2)
		var/inter_area = (ix2 > ix1 && iy2 > iy1) ? ((ix2 - ix1) * (iy2 - iy1)) : 0
		var/ref_area = min(fw * fh, ICON_SIZE_X * ICON_SIZE_Y)
		if(inter_area >= 0.4 * ref_area)
			return TRUE
		var/fcx = (fbox[1] + fbox[3]) * 0.5
		var/fcy = (fbox[2] + fbox[4]) * 0.5
		return (fcx > tx1 + 2 && fcx < tx2 - 2 && fcy > ty1 + 2 && fcy < ty2 - 2)
	return (ax > tx1 + 2 && ax < tx2 - 2 && ay > ty1 + 2 && ay < ty2 - 2)

/datum/component/slippery/proc/dmrun_watch_edge_mover(atom/movable/arrived)
	if(!arrived || QDELETED(arrived))
		return
	var/key = REF(arrived)
	if(LAZYACCESS(dmrun_edge_watchers, key))
		return
	LAZYSET(dmrun_edge_watchers, key, WEAKREF(arrived))
	RegisterSignal(arrived, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_on_edge_pixel_step), override = TRUE)
	RegisterSignal(arrived, COMSIG_MOVABLE_MOVED, PROC_REF(dmrun_on_edge_moved), override = TRUE)
	RegisterSignal(arrived, COMSIG_QDELETING, PROC_REF(dmrun_on_edge_qdel), override = TRUE)

/datum/component/slippery/proc/dmrun_unwatch_edge_mover(atom/movable/arrived)
	if(!arrived)
		return
	LAZYREMOVE(dmrun_edge_watchers, REF(arrived))
	UnregisterSignal(arrived, list(COMSIG_DMRUN_PIXEL_STEP, COMSIG_MOVABLE_MOVED, COMSIG_QDELETING))

/datum/component/slippery/proc/dmrun_clear_edge_watchers()
	if(!length(dmrun_edge_watchers))
		return
	for(var/key in dmrun_edge_watchers)
		var/datum/weakref/wr = dmrun_edge_watchers[key]
		var/atom/movable/AM = wr?.resolve()
		if(AM)
			UnregisterSignal(AM, list(COMSIG_DMRUN_PIXEL_STEP, COMSIG_MOVABLE_MOVED, COMSIG_QDELETING))
	dmrun_edge_watchers = null

/datum/component/slippery/proc/dmrun_on_edge_pixel_step(atom/movable/arrived, old_sx, old_sy, new_sx, new_sy)
	SIGNAL_HANDLER
	var/turf/T = get_turf(parent)
	if(QDELETED(src) || !T || arrived.loc != T)
		dmrun_unwatch_edge_mover(arrived)
		return
	if(dmrun_turf_coverage_ok(T, arrived))
		dmrun_unwatch_edge_mover(arrived)
		Slip(T, arrived, T, null)

/datum/component/slippery/proc/dmrun_on_edge_moved(atom/movable/arrived, atom/old_loc)
	SIGNAL_HANDLER
	var/turf/T = get_turf(parent)
	if(QDELETED(src) || !T || arrived.loc != T)
		dmrun_unwatch_edge_mover(arrived)

/datum/component/slippery/proc/dmrun_on_edge_qdel(atom/movable/arrived)
	SIGNAL_HANDLER
	dmrun_unwatch_edge_mover(arrived)


// ============================================================================
// code/datums/components/squashable.dm
// ============================================================================

/datum/component/squashable
	/// Weakrefs of movables on parent's turf being watched for intra-tile foot contact.
	var/tmp/list/dmrun_watched_movers
	/// Weakrefs of movables currently overlapping parent's body box (prevents step spam).
	var/tmp/list/dmrun_squashed_movers

/datum/component/squashable/proc/dmrun_block_squash_entered(atom/source_atom, atom/movable/crossing_movable)
	if(!dmrun_cell_movement_enabled() || source_atom == parent)
		return FALSE
	var/list/crusher_box = isliving(crossing_movable) ? dmrun_foot_box(crossing_movable) : dmrun_pixel_box(crossing_movable)
	var/list/victim_box = dmrun_body_box(parent)
	dmrun_watch_mover(crossing_movable)
	if(!dmrun_boxes_overlap(crusher_box, victim_box))
		return TRUE
	var/mover_key = REF(crossing_movable)
	if(LAZYACCESS(dmrun_squashed_movers, mover_key))
		return TRUE
	LAZYSET(dmrun_squashed_movers, mover_key, WEAKREF(crossing_movable))
	return FALSE

/datum/component/squashable/proc/dmrun_watch_mover(atom/movable/mover)
	if(!mover || QDELETED(mover) || mover == parent)
		return
	var/key = REF(mover)
	if(LAZYACCESS(dmrun_watched_movers, key))
		return
	LAZYSET(dmrun_watched_movers, key, WEAKREF(mover))
	RegisterSignal(mover, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_on_mover_pixel_step))
	RegisterSignal(mover, COMSIG_MOVABLE_MOVED, PROC_REF(dmrun_on_mover_moved))
	RegisterSignal(mover, COMSIG_QDELETING, PROC_REF(dmrun_on_mover_qdeleting))

/datum/component/squashable/proc/dmrun_unwatch_mover(atom/movable/mover)
	if(!mover)
		return
	var/key = REF(mover)
	LAZYREMOVE(dmrun_watched_movers, key)
	LAZYREMOVE(dmrun_squashed_movers, key)
	UnregisterSignal(mover, list(COMSIG_DMRUN_PIXEL_STEP, COMSIG_MOVABLE_MOVED, COMSIG_QDELETING))

/datum/component/squashable/proc/dmrun_clear_watched_movers()
	if(length(dmrun_watched_movers))
		for(var/key in dmrun_watched_movers)
			var/datum/weakref/wr = dmrun_watched_movers[key]
			var/atom/movable/mover = wr?.resolve()
			if(mover)
				UnregisterSignal(mover, list(COMSIG_DMRUN_PIXEL_STEP, COMSIG_MOVABLE_MOVED, COMSIG_QDELETING))
	dmrun_watched_movers = null
	dmrun_squashed_movers = null

/datum/component/squashable/proc/dmrun_on_parent_moved(datum/source, atom/old_loc, movement_dir, forced)
	SIGNAL_HANDLER
	dmrun_clear_watched_movers()

/datum/component/squashable/proc/dmrun_on_mover_moved(atom/movable/mover, atom/old_loc, movement_dir, forced)
	SIGNAL_HANDLER
	var/atom/movable/parent_movable = parent
	if(QDELETED(parent_movable) || !isturf(parent_movable.loc) || mover.loc != parent_movable.loc)
		dmrun_unwatch_mover(mover)

/datum/component/squashable/proc/dmrun_on_mover_qdeleting(atom/movable/mover)
	SIGNAL_HANDLER
	dmrun_unwatch_mover(mover)

/datum/component/squashable/proc/dmrun_on_mover_pixel_step(atom/movable/mover, old_step_x, old_step_y, new_step_x, new_step_y)
	SIGNAL_HANDLER
	var/atom/movable/parent_movable = parent
	if(!dmrun_cell_movement_enabled() || QDELETED(parent_movable) || !isturf(parent_movable.loc) || mover.loc != parent_movable.loc)
		dmrun_unwatch_mover(mover)
		return
	var/list/crusher_box = isliving(mover) ? dmrun_foot_box(mover) : dmrun_pixel_box(mover)
	var/list/victim_box = dmrun_body_box(parent_movable)
	var/key = REF(mover)
	if(!dmrun_boxes_overlap(crusher_box, victim_box))
		LAZYREMOVE(dmrun_squashed_movers, key)
		return
	if(!LAZYACCESS(dmrun_squashed_movers, key))
		on_entered(parent_movable.loc, mover)

#endif
