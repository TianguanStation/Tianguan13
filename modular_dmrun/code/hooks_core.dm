// Core DMRUN pixel-movement / pixel-collision hook implementations.
// Extracted from the 6 heaviest core `#ifdef DMRUN` files in `code/` so those
// files contain only thin `// DMRUN HOOK` call sites.
#ifdef DMRUN

/// Returns TRUE if candidate beats the current best ray/segment hit, applying same-turf
/// directional-border and layer tie-breaking (matching turf/Enter and dmrun_circle_substep).
/proc/dmrun_ray_hit_is_better(cand_t, atom/cand, cand_is_border, cand_is_direct, best_t, atom/best, best_is_border)
	if(!best || cand_t < best_t)
		return TRUE
	if(cand_t > best_t)
		return FALSE
	if(!isturf(best) && cand.loc == best.loc)
		if(cand_is_border != best_is_border)
			return cand_is_border
		if(cand.layer != best.layer)
			return cand.layer > best.layer
	return !!cand_is_direct

/// Ray-vs-AABB hit against a directional border atom, expanding each slab by `pad` along its normal axis only
/// so border faces stay flush with co-located full-tile barriers without extending tangential doorway ends.
/proc/dmrun_ray_hits_border_normal_pad(x0, y0, x1, y1, atom/target, pad = 0)
	if(!target)
		return null
	var/list/target_boxes = dmrun_pixel_boxes(target)
	if(!target_boxes)
		return null
	var/list/best_hit
	for(var/list/tbox as anything in target_boxes)
		var/px = ((tbox[3] - tbox[1]) <= 8) ? pad : 0
		var/py = ((tbox[4] - tbox[2]) <= 8) ? pad : 0
		var/list/bhit = dmrun_ray_aabb_hit_normal(x0, y0, x1, y1, tbox[1] - px, tbox[2] - py, tbox[3] + px, tbox[4] + py)
		if(bhit && (!best_hit || bhit[1] < best_hit[1]))
			best_hit = bhit
	return best_hit

// ============================================================================
// 1. Projectiles (`code/modules/projectiles/projectile.dm`)
// ============================================================================

/// Applies exact ray-AABB impact coordinates when a pixel ray hit occurred.
/obj/projectile/proc/dmrun_apply_ray_impact_coords(turf/target_turf)
	if(!dmrun_has_ray_hit || !target_turf)
		return FALSE
	impact_x = dmrun_ray_hit_x - (target_turf.x - 1) * ICON_SIZE_X
	impact_y = dmrun_ray_hit_y - (target_turf.y - 1) * ICON_SIZE_Y
	return TRUE

/// Computes angular difference for ricochet auto-aim, returning null if out of pixel range.
/obj/projectile/proc/dmrun_ricochet_angle_diff(mob/living/potential_target)
	if(dmrun_cell_movement_enabled())
		if(dmrun_pixel_dist_tiles(src, potential_target) > ricochet_auto_aim_range)
			return null
		return abs(closer_angle_difference(angle, dmrun_pixel_angle(src, potential_target)))
	return abs(closer_angle_difference(angle, get_angle(loc, potential_target.loc)))

/// Rolls the impacted body zone using pixel distance and ray-hit height bias on humans.
/obj/projectile/proc/dmrun_roll_impact_zone(atom/target, effective_accuracy)
	var/impact_dist = dmrun_cell_movement_enabled() ? dmrun_pixel_dist_tiles(target || last_impact_turf, starting) : get_dist(last_impact_turf, starting)
	var/biased_zone = def_zone
	if(dmrun_cell_movement_enabled() && dmrun_has_ray_hit && ishuman(target) && (!biased_zone || biased_zone == BODY_ZONE_CHEST))
		var/tx = dmrun_pixel_x(target)
		var/ty = dmrun_pixel_y(target)
		if(isnum(tx) && isnum(ty))
			var/ux = dmrun_ray_hit_x - (tx + target.pixel_x + target.pixel_w)
			var/uy = dmrun_ray_hit_y - (ty + target.pixel_y + target.pixel_z)
			var/lx = ux
			var/ly = uy
			var/matrix/HM = target.transform
			if(dmrun_transform_is_non_identity(HM))
				var/det = HM.a * HM.e - HM.b * HM.d
				if(abs(det) >= 0.0001)
					var/inv_det = 1 / det
					var/rx = ux - HM.c
					var/ry = uy - HM.f
					lx = (HM.e * rx - HM.b * ry) * inv_det
					ly = (HM.a * ry - HM.d * rx) * inv_det
			if(ly > 7)
				biased_zone = BODY_ZONE_HEAD
			else if(ly < -5)
				biased_zone = lx < 0 ? BODY_ZONE_R_LEG : BODY_ZONE_L_LEG
	return ran_zone(biased_zone, clamp(accurate_range - (effective_accuracy * impact_dist), 5, 100))

/// Filters tile-entry projectile hits against the projectile's pixel position.
/obj/projectile/proc/dmrun_check_entered_hit(atom/movable/entered_atom)
	if(dmrun_cell_movement_enabled() && isturf(loc) && ismovable(entered_atom))
		var/proj_wx = (x - 1) * ICON_SIZE_X + pixel_x
		var/proj_wy = (y - 1) * ICON_SIZE_Y + pixel_y
		if(!dmrun_ray_hits_atom(proj_wx, proj_wy, proj_wx, proj_wy, entered_atom, 4))
			return FALSE
	return TRUE

/// Defers non-border movable bumps during pixel-ray turf transitions so ray-AABB resolves order.
/obj/projectile/proc/dmrun_bypass_pass_through(atom/blocker, blocker_opinion)
	if(dmrun_pixel_step_bypass && ismovable(blocker) && !dmrun_is_directional_border(blocker))
		if(!blocker_opinion && !impacted[blocker.weak_reference])
			LAZYSET(dmrun_blocked_movables, WEAKREF(blocker), TRUE)
		return TRUE
	return FALSE

/// Tests the projectile's world-pixel ray segment (x0, y0) -> (x1, y1) against movables in scan_turf
/// (and shifted/protruding movables in orthogonal neighbor turfs when the ray passes within 10px of a tile edge),
/// hitting candidates strictly in front-to-back order by smallest ray parameter t.
/obj/projectile/proc/dmrun_check_ray_hits(x0, y0, x1, y1, turf/scan_turf, check_neighbors = TRUE)
	if(!istype(scan_turf) || QDELETED(src) || deletion_queued)
		return FALSE
	var/proj_pad = 2
	var/matrix/proj_mat = transform
	if(proj_mat && istype(proj_mat))
		var/psx = sqrt(proj_mat.a * proj_mat.a + proj_mat.d * proj_mat.d)
		var/psy = sqrt(proj_mat.b * proj_mat.b + proj_mat.e * proj_mat.e)
		var/pscale = max(psx, psy)
		if(pscale > 1.05)
			proj_pad = clamp(round(2 * pscale, 1), 2, 24)
	var/min_rx = min(x0, x1) - proj_pad
	var/max_rx = max(x0, x1) + proj_pad
	var/min_ry = min(y0, y1) - proj_pad
	var/max_ry = max(y0, y1) + proj_pad
	var/list/turf/scan_turfs = list(scan_turf)
	if(check_neighbors)
		var/scan_cx = (scan_turf.x - 1) * ICON_SIZE_X
		var/scan_cy = (scan_turf.y - 1) * ICON_SIZE_Y
		var/edge_x = ICON_SIZE_X / 2 - 10
		var/edge_y = ICON_SIZE_Y / 2 - 10
		var/near_e = (max_rx >= scan_cx + edge_x)
		var/near_w = (min_rx <= scan_cx - edge_x)
		var/near_n = (max_ry >= scan_cy + edge_y)
		var/near_s = (min_ry <= scan_cy - edge_y)
		if(near_e)
			var/turf/east_t = get_step(scan_turf, EAST)
			if(east_t && !east_t.density)
				scan_turfs += east_t
		if(near_w)
			var/turf/west_t = get_step(scan_turf, WEST)
			if(west_t && !west_t.density)
				scan_turfs += west_t
		if(near_n)
			var/turf/north_t = get_step(scan_turf, NORTH)
			if(north_t && !north_t.density)
				scan_turfs += north_t
		if(near_s)
			var/turf/south_t = get_step(scan_turf, SOUTH)
			if(south_t && !south_t.density)
				scan_turfs += south_t
		if(near_n && near_e)
			var/turf/ne_t = get_step(scan_turf, NORTHEAST)
			if(ne_t && !ne_t.density)
				scan_turfs += ne_t
		if(near_n && near_w)
			var/turf/nw_t = get_step(scan_turf, NORTHWEST)
			if(nw_t && !nw_t.density)
				scan_turfs += nw_t
		if(near_s && near_e)
			var/turf/se_t = get_step(scan_turf, SOUTHEAST)
			if(se_t && !se_t.density)
				scan_turfs += se_t
		if(near_s && near_w)
			var/turf/sw_t = get_step(scan_turf, SOUTHWEST)
			if(sw_t && !sw_t.density)
				scan_turfs += sw_t

	var/ov_min_tx = min(scan_turf.x, clamp(floor((min_rx + 16) / ICON_SIZE_X) + 1, 1, world.maxx))
	var/ov_min_ty = min(scan_turf.y, clamp(floor((min_ry + 16) / ICON_SIZE_Y) + 1, 1, world.maxy))
	var/ov_max_tx = max(scan_turf.x, clamp(floor((max_rx + 16) / ICON_SIZE_X) + 1, 1, world.maxx))
	var/ov_max_ty = max(scan_turf.y, clamp(floor((max_ry + 16) / ICON_SIZE_Y) + 1, 1, world.maxy))
	var/list/atom/movable/oversized_atoms = dmrun_get_oversized_atoms(scan_turf.z, ov_min_tx, ov_min_ty, ov_max_tx, ov_max_ty, 0)
	var/seg_dx = x1 - x0
	var/seg_dy = y1 - y0
	var/dir_dx = seg_dx
	var/dir_dy = seg_dy
	if(!dir_dx && !dir_dy && movement_vector)
		dir_dx = movement_vector.pixel_x
		dir_dy = movement_vector.pixel_y
	var/ray_approach_dir = (dir_dx || dir_dy) ? ((abs(dir_dx) >= abs(dir_dy)) ? (dir_dx > 0 ? WEST : EAST) : (dir_dy > 0 ? SOUTH : NORTH)) : REVERSE_DIR(dir)
	var/hit_anything = FALSE
	var/safety = 0
	var/list/blocked_map = dmrun_blocked_movables
	var/list/fulltile_tc = dmrun_get_fulltile_typecache()
	var/list/nondense_tc = dmrun_nondense_blocker_typecache || dmrun_get_nondense_blocker_typecache()
	while(!QDELETED(src) && !deletion_queued && safety++ < 16)
		var/atom/best_target = null
		var/best_t = INFINITY
		var/best_hx = x1
		var/best_hy = y1
		var/best_nx = 0
		var/best_ny = 0
		var/best_is_border = FALSE
		var/has_impacted = length(impacted)
		for(var/turf/T as anything in scan_turfs)
			var/is_neighbor = (T != scan_turf)
			for(var/atom/movable/M as anything in T)
				if(M == src || QDELETED(M))
					continue
				var/is_direct = (M == original)
				var/was_blocked = blocked_map && blocked_map[M.weak_reference]
				var/is_nondense_blocker = nondense_tc[M.type]
				if(!M.density && !ismob(M) && !is_direct && !was_blocked && !is_nondense_blocker)
					continue
				if(has_impacted && impacted[M.weak_reference])
					continue
				var/is_border = !ismob(M) && dmrun_is_directional_border(M)
				var/list/hit
				if(is_border)
					if(!M.density && !is_direct)
						continue
					var/border_blocked = !M.CanPass(src, M.dir)
					if(!border_blocked && !is_direct)
						continue
					if(!can_hit_target(M, is_direct, TRUE, border_blocked))
						continue
					hit = dmrun_ray_hits_atom_normal(x0, y0, x1, y1, M, 0, FALSE)
					if(!hit)
						continue
					if(is_neighbor && (hit[1] <= 0 || (seg_dx * hit[4] + seg_dy * hit[5] >= 0)))
						continue
					if(!is_neighbor && hit[1] == 0 && (seg_dx * hit[4] + seg_dy * hit[5] > 0))
						continue
				else
					var/is_oversized = M.transform && dmrun_is_oversized_transform(M)
					var/is_fulltile = !ismob(M) && (M.density || is_nondense_blocker) && fulltile_tc[M.type]
					var/is_aligned_neighbor = is_neighbor && !is_oversized && !M.step_x && !M.step_y && !M.pixel_x && !M.pixel_y && !M.pixel_w && !M.pixel_z && M.bound_width <= ICON_SIZE_X && M.bound_height <= ICON_SIZE_Y
					if(is_aligned_neighbor && !was_blocked && !is_fulltile)
						continue
					was_blocked = !!was_blocked
					var/raw_bdir = get_dir(M, scan_turf)
					var/ray_border_dir = (raw_bdir && !ISDIAGONALDIR(raw_bdir)) ? raw_bdir : ray_approach_dir
					if(!ismob(M) && !is_direct && !was_blocked)
						if((movement_type & PHASING) || (!is_neighbor && !is_oversized && scan_turf != starting && blocked_map) || (!M.density && !is_nondense_blocker))
							continue
						if((LAZYACCESS(M._listen_lookup, COMSIG_ATOM_TRIED_PASS) && (SEND_SIGNAL(M, COMSIG_ATOM_TRIED_PASS, src, ray_border_dir) & COMSIG_COMPONENT_PERMIT_PASSAGE)) || M.CanAllowThrough(src, ray_border_dir))
							continue
						was_blocked = TRUE
					if(!can_hit_target(M, is_direct, TRUE, was_blocked))
						continue
					var/hit_pad = (is_aligned_neighbor || is_fulltile) ? 0 : proj_pad
					hit = dmrun_ray_hits_atom_normal(x0, y0, x1, y1, M, hit_pad, TRUE)
					if(!hit)
						continue
					if(is_aligned_neighbor)
						// Only hit tile-aligned neighbor barriers when the ray genuinely enters their solid box
						// (skip parallel grazes, receding edges, and zero-area open-doorway corner touches).
						var/probe_step = max(abs(dir_dx), abs(dir_dy))
						if(!probe_step)
							continue
						var/probe_eps = 0.01 / probe_step
						var/probe_x = hit[2] + dir_dx * probe_eps
						var/probe_y = hit[3] + dir_dy * probe_eps
						var/list/m_box = is_fulltile ? dmrun_nav_box(M) : dmrun_visual_box(M)
						if(!m_box || probe_x <= m_box[1] || probe_x >= m_box[3] || probe_y <= m_box[2] || probe_y >= m_box[4])
							continue
				if(dmrun_ray_hit_is_better(hit[1], M, is_border, is_direct, best_t, best_target, best_is_border))
					best_t = hit[1]
					best_target = M
					best_hx = hit[2]
					best_hy = hit[3]
					best_nx = hit[4]
					best_ny = hit[5]
					best_is_border = is_border

		if(length(oversized_atoms))
			for(var/atom/movable/M as anything in oversized_atoms)
				if(M == src || QDELETED(M) || !isturf(M.loc) || M.z != scan_turf.z)
					continue
				var/is_direct = (M == original)
				var/was_blocked = blocked_map && blocked_map[M.weak_reference]
				var/is_nondense_blocker = nondense_tc[M.type]
				if(!M.density && !ismob(M) && !is_direct && !was_blocked && !is_nondense_blocker)
					continue
				if((has_impacted && impacted[M.weak_reference]) || (M.loc in scan_turfs))
					continue
				if(!ismob(M) && dmrun_is_directional_border(M))
					continue
				was_blocked = !!was_blocked
				var/ov_raw_bdir = get_dir(M, scan_turf)
				var/ov_border_dir = (ov_raw_bdir && !ISDIAGONALDIR(ov_raw_bdir)) ? ov_raw_bdir : ray_approach_dir
				if(!ismob(M) && !is_direct && !was_blocked)
					if((movement_type & PHASING) || (!M.density && !is_nondense_blocker) || (LAZYACCESS(M._listen_lookup, COMSIG_ATOM_TRIED_PASS) && (SEND_SIGNAL(M, COMSIG_ATOM_TRIED_PASS, src, ov_border_dir) & COMSIG_COMPONENT_PERMIT_PASSAGE)) || M.CanAllowThrough(src, ov_border_dir))
						continue
					was_blocked = TRUE
				if(!can_hit_target(M, is_direct, TRUE, was_blocked))
					continue
				var/list/hit = dmrun_ray_hits_atom_normal(x0, y0, x1, y1, M, proj_pad, TRUE)
				if(!hit)
					continue
				if(dmrun_ray_hit_is_better(hit[1], M, FALSE, is_direct, best_t, best_target, best_is_border))
					best_t = hit[1]
					best_target = M
					best_hx = hit[2]
					best_hy = hit[3]
					best_nx = hit[4]
					best_ny = hit[5]
					best_is_border = FALSE

		if(!best_target)
			if(can_hit_turfs && scan_turf == original && can_hit_target(scan_turf, TRUE, FALSE))
				best_target = scan_turf
				best_t = 0.5
				best_hx = (x0 + x1) * 0.5
				best_hy = (y0 + y1) * 0.5
				best_nx = 0
				best_ny = 0
			else
				break

		hit_anything = TRUE
		var/pre_angle = angle
		var/atom/pre_loc = loc
		if(hitscan)
			pixel_x = clamp(best_hx - (scan_turf.x - 1) * ICON_SIZE_X, -ICON_SIZE_X / 2 + 0.5, ICON_SIZE_X / 2 - 0.5)
			pixel_y = clamp(best_hy - (scan_turf.y - 1) * ICON_SIZE_Y, -ICON_SIZE_Y / 2 + 0.5, ICON_SIZE_Y / 2 - 0.5)
		dmrun_ray_active = TRUE
		dmrun_ray_x0 = x0
		dmrun_ray_y0 = y0
		dmrun_ray_x1 = x1
		dmrun_ray_y1 = y1
		dmrun_ray_hit_x = best_hx
		dmrun_ray_hit_y = best_hy
		dmrun_ray_hit_nx = best_nx
		dmrun_ray_hit_ny = best_ny
		dmrun_has_ray_hit = TRUE
		impact(best_target)
		dmrun_ray_active = FALSE
		if(QDELETED(src))
			return TRUE
		if(temporary_unstoppable_movement)
			temporary_unstoppable_movement = FALSE
			movement_type &= ~PHASING
		if(deletion_queued)
			return TRUE
		if(angle != pre_angle || loc != pre_loc)
			return TRUE

	dmrun_has_ray_hit = FALSE
	dmrun_ray_hit_nx = 0
	dmrun_ray_hit_ny = 0
	return hit_anything

/// Continuous pixel-ray projectile movement loop used when cell movement is enabled.
/obj/projectile/proc/dmrun_process_movement(pixels_to_move, hitscan = FALSE, tile_limit = FALSE)
	if (!isturf(loc) || !movement_vector)
		return 0
	if (pixels_to_move <= 0)
		return 0
	// Purge any projectile whose pixel offsets ran away due to an unnormalized border loop.
	if (abs(pixel_x) > ICON_SIZE_X * 4 || abs(pixel_y) > ICON_SIZE_Y * 4)
		qdel(src)
		return 0
	var/total_move_distance = pixels_to_move
	var/movements_done = 0
	var/loop_iterations = 0
	var/zero_progress_steps = 0
	last_projectile_move = world.time

	pixel_x = clamp(pixel_x, -ICON_SIZE_X / 2, ICON_SIZE_X / 2)
	pixel_y = clamp(pixel_y, -ICON_SIZE_Y / 2, ICON_SIZE_Y / 2)

	var/turf/start_turf = loc
	var/tick_start_wx = (start_turf.x - 1) * ICON_SIZE_X + pixel_x
	var/tick_start_wy = (start_turf.y - 1) * ICON_SIZE_Y + pixel_y
	var/tick_start_z = start_turf.z
	// World-pixel waypoints recorded on mid-tick direction changes (ricochet / homing turn).
	// Each entry is list(wx, wy, seg_dist).
	var/list/visual_waypoints
	var/seg_accum_dist = 0
	var/did_visual_move = FALSE
	var/delete_anim_final = FALSE

	while (pixels_to_move > 0 && isturf(loc) && !QDELETED(src) && !deletion_queued)
		if (++loop_iterations > 64)
			overrun = 0
			break

		// Keep pixel_x/pixel_y strictly within [-half, +half] before computing border distances.
		// Modding pixel_x_actual/pixel_y_actual alone (without normalizing pixel_x/pixel_y) causes
		// any 1-ULP overshoot above +16 while moving south/west to wrap distance_to_move to 0 and
		// grow pixel_x/pixel_y by +32 every iteration indefinitely, starving SSprojectiles.
		pixel_x = clamp(pixel_x, -ICON_SIZE_X / 2, ICON_SIZE_X / 2)
		pixel_y = clamp(pixel_y, -ICON_SIZE_Y / 2, ICON_SIZE_Y / 2)
		var/pixel_x_actual = pixel_x + ICON_SIZE_X / 2
		var/pixel_y_actual = pixel_y + ICON_SIZE_Y / 2

		var/distance_to_border = INFINITY
		var/x_to_border = INFINITY
		var/y_to_border = INFINITY
		if (movement_vector.pixel_x)
			var/x_border_dist = -pixel_x_actual
			if (movement_vector.pixel_x > 0)
				x_border_dist = ICON_SIZE_X - pixel_x_actual
			x_to_border = x_border_dist / movement_vector.pixel_x
			distance_to_border = x_to_border

		if (movement_vector.pixel_y)
			var/y_border_dist = -pixel_y_actual
			if (movement_vector.pixel_y > 0)
				y_border_dist = ICON_SIZE_Y - pixel_y_actual
			y_to_border = y_border_dist / movement_vector.pixel_y
			distance_to_border = min(distance_to_border, y_to_border)

		if (distance_to_border == INFINITY)
			stack_trace("WARNING: Projectile had an empty movement vector and tried to process")
			qdel(src)
			return movements_done

		var/distance_to_move = max(0, min(distance_to_border, pixels_to_move))
		if (homing && distance_to_move > SSprojectiles.pixels_per_decisecond)
			distance_to_move = SSprojectiles.pixels_per_decisecond

		if (distance_to_move <= 0.001)
			if (++zero_progress_steps > 4)
				overrun = 0
				break
		else
			zero_progress_steps = 0

		var/x_shift = distance_to_move >= x_to_border ? sign(movement_vector.pixel_x) : 0
		var/y_shift = distance_to_move >= y_to_border ? sign(movement_vector.pixel_y) : 0
		var/moving_turfs = x_shift || y_shift
		entry_x = clamp(pixel_x + movement_vector.pixel_x * distance_to_move - x_shift * ICON_SIZE_X, -ICON_SIZE_X / 2, ICON_SIZE_X / 2)
		entry_y = clamp(pixel_y + movement_vector.pixel_y * distance_to_move - y_shift * ICON_SIZE_Y, -ICON_SIZE_Y / 2, ICON_SIZE_Y / 2)
		var/delete_distance = 0

		var/turf/cur_turf = loc
		var/pre_angle = angle
		var/prev_wx = (cur_turf.x - 1) * ICON_SIZE_X + pixel_x
		var/prev_wy = (cur_turf.y - 1) * ICON_SIZE_Y + pixel_y
		var/next_wx = prev_wx + movement_vector.pixel_x * distance_to_move
		var/next_wy = prev_wy + movement_vector.pixel_y * distance_to_move
		dmrun_check_ray_hits(prev_wx, prev_wy, next_wx, next_wy, cur_turf, TRUE)
		if(QDELETED(src))
			return movements_done
		if(deletion_queued)
			moving_turfs = FALSE
			if(!hitscan)
				delete_distance = sqrt((dmrun_ray_hit_x - prev_wx) ** 2 + (dmrun_ray_hit_y - prev_wy) ** 2)
		else if(loc != cur_turf)
			// Mid-tick teleport (e.g. portal): rebase visual start to post-teleport turf so we never streak across the map.
			var/tele_cost = max(1, distance_to_move)
			pixels_to_move -= tele_cost
			pixels_moved_last_tile += tele_cost
			if (pixels_moved_last_tile >= ICON_SIZE_ALL)
				reduce_range()
				if (QDELETED(src))
					return movements_done
				if (deletion_queued && !hitscan)
					delete_anim_final = TRUE
					break
			if(!hitscan && isturf(loc))
				var/turf/tele_turf = loc
				pixel_x = clamp(pixel_x, -ICON_SIZE_X / 2, ICON_SIZE_X / 2)
				pixel_y = clamp(pixel_y, -ICON_SIZE_Y / 2, ICON_SIZE_Y / 2)
				tick_start_wx = (tele_turf.x - 1) * ICON_SIZE_X + pixel_x
				tick_start_wy = (tele_turf.y - 1) * ICON_SIZE_Y + pixel_y
				tick_start_z = tele_turf.z
				visual_waypoints = null
				seg_accum_dist = 0
				did_visual_move = FALSE
			movements_done += 1
			if (TICK_CHECK)
				overrun += max(0, pixels_to_move)
				break
			continue
		else if(angle != pre_angle)
			// Ricocheted inside cur_turf; advance position to the ricochet point (nudged 0.5px outward along normal) and continue along the new angle.
			var/traveled = sqrt((dmrun_ray_hit_x - prev_wx) ** 2 + (dmrun_ray_hit_y - prev_wy) ** 2)
			var/rico_x = clamp(dmrun_ray_hit_x + dmrun_ray_hit_nx * 0.5 - (cur_turf.x - 1) * ICON_SIZE_X, -ICON_SIZE_X / 2 + 0.5, ICON_SIZE_X / 2 - 0.5)
			var/rico_y = clamp(dmrun_ray_hit_y + dmrun_ray_hit_ny * 0.5 - (cur_turf.y - 1) * ICON_SIZE_Y, -ICON_SIZE_Y / 2 + 0.5, ICON_SIZE_Y / 2 - 0.5)
			pixel_x = rico_x
			pixel_y = rico_y
			if(!hitscan)
				seg_accum_dist += traveled
				LAZYADD(visual_waypoints, list(list((cur_turf.x - 1) * ICON_SIZE_X + rico_x, (cur_turf.y - 1) * ICON_SIZE_Y + rico_y, seg_accum_dist)))
				seg_accum_dist = 0
				did_visual_move = TRUE
			pixels_to_move -= max(1, traveled)
			pixels_moved_last_tile += traveled
			if(pixels_moved_last_tile >= ICON_SIZE_ALL)
				reduce_range()
				if(QDELETED(src))
					return movements_done
				if(deletion_queued && !hitscan)
					delete_anim_final = TRUE
			movements_done += 1
			continue

		if (!deletion_queued && moving_turfs)
			var/turf/new_turf = locate(x + x_shift, y + y_shift, z)
			if (!istype(new_turf))
				qdel(src)
				return movements_done

			var/pre_step_x = x
			var/pre_step_y = y
			var/turf/open_flank = null
			var/turf/blocked_corner_flank = null
			dmrun_blocked_movables = null
			if(x_shift && y_shift)
				var/turf/flank_x = locate(x + x_shift, y, z)
				var/turf/flank_y = locate(x, y + y_shift, z)
				var/x_dir = x_shift > 0 ? EAST : WEST
				var/y_dir = y_shift > 0 ? NORTH : SOUTH
				var/x_enter_dir = REVERSE_DIR(x_dir)
				var/y_enter_dir = REVERSE_DIR(y_dir)
				var/fx_blocked = !istype(flank_x)
				var/fy_blocked = !istype(flank_y)
				if(!(movement_type & PHASING))
					var/list/fulltile_tc = dmrun_get_fulltile_typecache()
					var/list/nondense_tc = dmrun_nondense_blocker_typecache || dmrun_get_nondense_blocker_typecache()
					if(!fx_blocked)
						if(flank_x.density && !flank_x.CanPass(src, x_enter_dir))
							fx_blocked = TRUE
						else
							for(var/atom/movable/FM as anything in flank_x)
								if(FM == src || QDELETED(FM) || impacted[FM.weak_reference])
									continue
								if(dmrun_is_directional_border(FM))
									if(FM.density && (!FM.CanPass(src, x_enter_dir) || !FM.CanPass(src, y_dir)))
										fx_blocked = TRUE
										break
									continue
								if(!ismob(FM) && ((FM.density && fulltile_tc[FM.type]) || nondense_tc[FM.type]))
									if(!FM.CanPass(src, x_enter_dir))
										fx_blocked = TRUE
										break
					if(!fy_blocked)
						if(flank_y.density && !flank_y.CanPass(src, y_enter_dir))
							fy_blocked = TRUE
						else
							for(var/atom/movable/FM as anything in flank_y)
								if(FM == src || QDELETED(FM) || impacted[FM.weak_reference])
									continue
								if(dmrun_is_directional_border(FM))
									if(FM.density && (!FM.CanPass(src, y_enter_dir) || !FM.CanPass(src, x_dir)))
										fy_blocked = TRUE
										break
									continue
								if(!ismob(FM) && ((FM.density && fulltile_tc[FM.type]) || nondense_tc[FM.type]))
									if(!FM.CanPass(src, y_enter_dir))
										fy_blocked = TRUE
										break
				if(fx_blocked && fy_blocked)
					// Sealed corner (0px gap between walls/airlocks/windows/forcefields):
					// never bypass diagonally; collide directly with the head-on flank without bypass.
					var/prefer_x = abs(movement_vector.pixel_x) > abs(movement_vector.pixel_y)
					if(prefer_x && !istype(flank_x))
						prefer_x = FALSE
					else if(!prefer_x && !istype(flank_y))
						prefer_x = TRUE
					blocked_corner_flank = prefer_x ? flank_x : flank_y
					if(istype(blocked_corner_flank))
						var/saved_px = pixel_x
						var/saved_py = pixel_y
						if(hitscan)
							pixel_x = clamp(next_wx - (cur_turf.x - 1) * ICON_SIZE_X, -ICON_SIZE_X / 2 + 0.5, ICON_SIZE_X / 2 - 0.5)
							pixel_y = clamp(next_wy - (cur_turf.y - 1) * ICON_SIZE_Y, -ICON_SIZE_Y / 2 + 0.5, ICON_SIZE_Y / 2 - 0.5)
						dmrun_ray_x0 = prev_wx
						dmrun_ray_y0 = prev_wy
						dmrun_ray_x1 = next_wx
						dmrun_ray_y1 = next_wy
						dmrun_ray_hit_x = next_wx
						dmrun_ray_hit_y = next_wy
						dmrun_ray_hit_nx = prefer_x ? -x_shift : 0
						dmrun_ray_hit_ny = prefer_x ? 0 : -y_shift
						dmrun_has_ray_hit = TRUE
						dmrun_ray_active = TRUE
						step_towards(src, blocked_corner_flank)
						if(!QDELETED(src))
							dmrun_ray_active = FALSE
							if(hitscan && !deletion_queued && (loc == cur_turf || loc == blocked_corner_flank))
								pixel_x = saved_px
								pixel_y = saved_py
							if(!deletion_queued && angle == pre_angle)
								dmrun_has_ray_hit = FALSE
								dmrun_ray_hit_nx = 0
								dmrun_ray_hit_ny = 0
					else
						qdel(src)
						return movements_done
				else if(fx_blocked != fy_blocked)
					dmrun_pixel_step_bypass = TRUE
					open_flank = fx_blocked ? flank_y : flank_x
					step_towards(src, open_flank)
					if(!QDELETED(src) && !deletion_queued && loc == open_flank)
						dmrun_pixel_step_bypass = FALSE
						dmrun_check_ray_hits(prev_wx, prev_wy, next_wx + movement_vector.pixel_x * 0.5, next_wy + movement_vector.pixel_y * 0.5, open_flank, FALSE)
						if(QDELETED(src))
							return movements_done
						if(!deletion_queued && loc == open_flank && angle == pre_angle)
							dmrun_blocked_movables = null
							dmrun_pixel_step_bypass = TRUE
							step_towards(src, new_turf)
				else
					dmrun_pixel_step_bypass = TRUE
					step_towards(src, new_turf)
			else
				dmrun_pixel_step_bypass = TRUE
				step_towards(src, new_turf)
			if(!QDELETED(src))
				dmrun_pixel_step_bypass = FALSE
			SEND_SIGNAL(src, COMSIG_PROJECTILE_MOVE_PROCESS_STEP)
			if (QDELETED(src))
				return movements_done
			if (loc != new_turf)
				var/turf/stepped_flank = (open_flank && loc == open_flank) ? open_flank : ((blocked_corner_flank && loc == blocked_corner_flank) ? blocked_corner_flank : null)
				if(stepped_flank)
					x_shift = loc.x - pre_step_x
					y_shift = loc.y - pre_step_y
					if(!deletion_queued && angle != pre_angle && dmrun_has_ray_hit)
						var/flank_traveled = sqrt((dmrun_ray_hit_x - prev_wx) ** 2 + (dmrun_ray_hit_y - prev_wy) ** 2)
						var/rico_fx = clamp(dmrun_ray_hit_x + dmrun_ray_hit_nx * 0.5 - (stepped_flank.x - 1) * ICON_SIZE_X, -ICON_SIZE_X / 2 + 0.5, ICON_SIZE_X / 2 - 0.5)
						var/rico_fy = clamp(dmrun_ray_hit_y + dmrun_ray_hit_ny * 0.5 - (stepped_flank.y - 1) * ICON_SIZE_Y, -ICON_SIZE_Y / 2 + 0.5, ICON_SIZE_Y / 2 - 0.5)
						pixel_x = rico_fx
						pixel_y = rico_fy
						dmrun_has_ray_hit = FALSE
						dmrun_ray_hit_nx = 0
						dmrun_ray_hit_ny = 0
						if(!hitscan)
							seg_accum_dist += flank_traveled
							LAZYADD(visual_waypoints, list(list((stepped_flank.x - 1) * ICON_SIZE_X + rico_fx, (stepped_flank.y - 1) * ICON_SIZE_Y + rico_fy, seg_accum_dist)))
							seg_accum_dist = 0
							did_visual_move = TRUE
						pixels_to_move -= max(1, flank_traveled)
						pixels_moved_last_tile += flank_traveled
						if(pixels_moved_last_tile >= ICON_SIZE_ALL)
							reduce_range()
							if(QDELETED(src))
								return movements_done
							if(deletion_queued && !hitscan)
								delete_anim_final = TRUE
						movements_done += 1
						continue
					if(!deletion_queued && (entry_x || entry_y))
						entry_x = clamp(pixel_x + movement_vector.pixel_x * distance_to_move - x_shift * ICON_SIZE_X, -ICON_SIZE_X / 2 + 0.5, ICON_SIZE_X / 2 - 0.5)
						entry_y = clamp(pixel_y + movement_vector.pixel_y * distance_to_move - y_shift * ICON_SIZE_Y, -ICON_SIZE_Y / 2 + 0.5, ICON_SIZE_Y / 2 - 0.5)
				else if(!deletion_queued && loc != cur_turf)
					// Teleported to an unrelated turf during step_towards/Crossed (e.g. space z-transit or portal).
					var/step_tele_cost = max(1, distance_to_move)
					pixels_to_move -= step_tele_cost
					pixels_moved_last_tile += step_tele_cost
					if (pixels_moved_last_tile >= ICON_SIZE_ALL)
						reduce_range()
						if (QDELETED(src))
							return movements_done
						if (deletion_queued && !hitscan)
							delete_anim_final = TRUE
							break
					if(!hitscan && isturf(loc))
						var/turf/step_tele_turf = loc
						pixel_x = clamp(pixel_x, -ICON_SIZE_X / 2, ICON_SIZE_X / 2)
						pixel_y = clamp(pixel_y, -ICON_SIZE_Y / 2, ICON_SIZE_Y / 2)
						tick_start_wx = (step_tele_turf.x - 1) * ICON_SIZE_X + pixel_x
						tick_start_wy = (step_tele_turf.y - 1) * ICON_SIZE_Y + pixel_y
						tick_start_z = step_tele_turf.z
						visual_waypoints = null
						seg_accum_dist = 0
						did_visual_move = FALSE
					movements_done += 1
					if (TICK_CHECK)
						overrun += max(0, pixels_to_move)
						break
					continue
				else
					moving_turfs = FALSE
					entry_x = clamp(pixel_x + movement_vector.pixel_x * distance_to_move, -ICON_SIZE_X / 2, ICON_SIZE_X / 2)
					entry_y = clamp(pixel_y + movement_vector.pixel_y * distance_to_move, -ICON_SIZE_Y / 2, ICON_SIZE_Y / 2)
			else if(!deletion_queued && (pixels_to_move <= distance_to_move || tile_limit))
				// Entering new_turf at the end of this tick's budget: probe entry border for immediate full-tile blockers.
				dmrun_check_ray_hits(next_wx, next_wy, next_wx + movement_vector.pixel_x * 0.5, next_wy + movement_vector.pixel_y * 0.5, new_turf, FALSE)
				if(QDELETED(src))
					return movements_done
			if (deletion_queued && !hitscan)
				delete_distance = dmrun_has_ray_hit ? sqrt((dmrun_ray_hit_x - prev_wx) ** 2 + (dmrun_ray_hit_y - prev_wy) ** 2) : (distance_to_move + sqrt((impact_x - entry_x) ** 2 + (impact_y - entry_y) ** 2))
			dmrun_has_ray_hit = FALSE
			dmrun_ray_hit_nx = 0
			dmrun_ray_hit_ny = 0

		movements_done += 1
		pixels_moved_last_tile += distance_to_move
		if (!deletion_queued && pixels_moved_last_tile >= ICON_SIZE_ALL)
			reduce_range()
			if (QDELETED(src))
				return movements_done
			if (deletion_queued)
				delete_distance = distance_to_move - (ICON_SIZE_ALL - pixels_moved_last_tile)

		if (deletion_queued)
			if (hitscan)
				return movements_done

			if (moving_turfs)
				pixel_x -= x_shift * ICON_SIZE_X
				pixel_y -= y_shift * ICON_SIZE_Y

			var/delete_x = pixel_x + movement_vector.pixel_x * delete_distance
			var/delete_y = pixel_y + movement_vector.pixel_y * delete_distance
			if (delete_distance > pixels_to_move)
				ticks_to_deletion += 1
			pixel_x = delete_x
			pixel_y = delete_y
			seg_accum_dist += max(0, delete_distance)
			did_visual_move = TRUE
			delete_anim_final = TRUE
			break

		pixels_to_move -= distance_to_move
		if (!moving_turfs && angle != pre_angle && loc == cur_turf)
			// Ricocheted off a dense neighbor turf during step_towards; place at the cur_turf border and record a corner waypoint.
			var/wall_x = clamp(next_wx - (cur_turf.x - 1) * ICON_SIZE_X, -ICON_SIZE_X / 2 + 0.5, ICON_SIZE_X / 2 - 0.5)
			var/wall_y = clamp(next_wy - (cur_turf.y - 1) * ICON_SIZE_Y, -ICON_SIZE_Y / 2 + 0.5, ICON_SIZE_Y / 2 - 0.5)
			pixel_x = wall_x
			pixel_y = wall_y
			if(!hitscan)
				seg_accum_dist += distance_to_move
				LAZYADD(visual_waypoints, list(list((cur_turf.x - 1) * ICON_SIZE_X + wall_x, (cur_turf.y - 1) * ICON_SIZE_Y + wall_y, seg_accum_dist)))
				seg_accum_dist = 0
				did_visual_move = TRUE
		else
			pixel_x = entry_x
			pixel_y = entry_y
			if(!hitscan)
				seg_accum_dist += distance_to_move
				did_visual_move = TRUE

		if (homing)
			var/pre_homing_angle = angle
			process_homing()
			if(!hitscan && !QDELETED(src) && isturf(loc) && angle != pre_homing_angle && seg_accum_dist > 0)
				LAZYADD(visual_waypoints, list(list((x - 1) * ICON_SIZE_X + pixel_x, (y - 1) * ICON_SIZE_Y + pixel_y, seg_accum_dist)))
				seg_accum_dist = 0

		if (paused)
			break

		if (TICK_CHECK)
			overrun += pixels_to_move
			break

		if (tile_limit && moving_turfs)
			break

	// Emit a single coordinate-consistent animation relative to the projectile's FINAL turf `loc`,
	// eliminating mid-tick turf-origin jumps when a projectile crosses 2+ turfs in one tick.
	if (!hitscan && did_visual_move && !QDELETED(src) && isturf(loc))
		var/turf/final_turf = loc
		if (final_turf.z == tick_start_z)
			var/final_turf_wx = (final_turf.x - 1) * ICON_SIZE_X
			var/final_turf_wy = (final_turf.y - 1) * ICON_SIZE_Y
			var/final_px = pixel_x
			var/final_py = pixel_y
			var/time_scale = total_move_distance > 0 ? (world.tick_lag / total_move_distance) : 0

			pixel_x = tick_start_wx - final_turf_wx
			pixel_y = tick_start_wy - final_turf_wy

			var/has_started_chain = FALSE
			var/path_wx = tick_start_wx
			var/path_wy = tick_start_wy
			if (LAZYLEN(visual_waypoints))
				for (var/list/wp as anything in visual_waypoints)
					var/wp_px = wp[1] - final_turf_wx
					var/wp_py = wp[2] - final_turf_wy
					var/wp_time = wp[3] * time_scale
					if (!has_started_chain)
						if (!move_animate(wp_px, wp_py, wp_time, deleting = FALSE))
							animate(src, pixel_x = wp_px, pixel_y = wp_py, time = wp_time, flags = ANIMATION_PARALLEL | ANIMATION_CONTINUE)
							has_started_chain = TRUE
						else
							pixel_x = wp_px
							pixel_y = wp_py
					else
						animate(pixel_x = wp_px, pixel_y = wp_py, time = wp_time)
					if (path_wx != wp[1] || path_wy != wp[2])
						on_projectile_path_segment(path_wx, path_wy, wp[1], wp[2], final_turf.z)
					path_wx = wp[1]
					path_wy = wp[2]

			var/final_time = seg_accum_dist * time_scale
			var/need_final_segment = !has_started_chain || seg_accum_dist > 0 || pixel_x != final_px || pixel_y != final_py
			if (need_final_segment)
				if (!has_started_chain)
					if (!move_animate(final_px, final_py, final_time, deleting = delete_anim_final))
						animate(src, pixel_x = final_px, pixel_y = final_py, time = final_time, flags = ANIMATION_PARALLEL | ANIMATION_CONTINUE)
						if (delete_anim_final)
							animate(alpha = 0, time = 0, flags = ANIMATION_CONTINUE)
					else
						pixel_x = final_px
						pixel_y = final_py
				else
					animate(pixel_x = final_px, pixel_y = final_py, time = final_time)
					if (delete_anim_final)
						animate(alpha = 0, time = 0, flags = ANIMATION_CONTINUE)
			else if (delete_anim_final)
				animate(alpha = 0, time = 0, flags = ANIMATION_CONTINUE)

			if (pixel_x != final_px || pixel_y != final_py)
				pixel_x = final_px
				pixel_y = final_py

			var/final_world_x = final_turf_wx + final_px
			var/final_world_y = final_turf_wy + final_py
			if (path_wx != final_world_x || path_wy != final_world_y)
				on_projectile_path_segment(path_wx, path_wy, final_world_x, final_world_y, final_turf.z)

	return movements_done

/// Computes pixel-carrier offset, oversized shooter vertical lift, and wall-safe turf offset trimming for aim_projectile.
/// Returns list(adjusted_source_loc, applied_lift_y).
/obj/projectile/proc/dmrun_prepare_aim_origin(atom/source, turf/source_loc)
	var/turf/orig_source_loc = source_loc
	var/atom/source_carrier = dmrun_pixel_carrier(source)
	if(ismovable(source_carrier))
		var/atom/movable/movable_source = source_carrier
		pixel_x += movable_source.step_x
		pixel_y += movable_source.step_y
	var/base_pixel_y_before_lift = pixel_y
	var/lift_y = 0
	var/mob/living/shooter_living = isliving(firer) ? firer : (isliving(source) ? source : null)
	if(shooter_living && shooter_living.body_position != LYING_DOWN)
		var/shooter_scale = dmrun_mob_scale(shooter_living)
		if(shooter_scale > 1.15)
			lift_y = round(clamp((shooter_scale - 1) * 16, 0, 96), 1)
			pixel_y += lift_y

	var/tile_dx = floor((pixel_x + ICON_SIZE_X * 0.5) / ICON_SIZE_X)
	if(tile_dx)
		var/step_dir_x = tile_dx > 0 ? EAST : WEST
		var/stepped_x = 0
		for(var/i in 1 to abs(tile_dx))
			var/turf/new_loc = get_step(source_loc, step_dir_x)
			if(!istype(new_loc))
				break
			var/blocked_x = new_loc.density
			if(!blocked_x)
				for(var/obj/blocker_obj in new_loc)
					if(blocker_obj != source && blocker_obj != firer && blocker_obj.density && !(blocker_obj.pass_flags_self & pass_flags))
						blocked_x = TRUE
						break
			if(blocked_x)
				break
			source_loc = new_loc
			stepped_x += tile_dx > 0 ? 1 : -1
		pixel_x -= stepped_x * ICON_SIZE_X
		if(stepped_x != tile_dx)
			pixel_x = clamp(pixel_x, -(ICON_SIZE_X * 0.5 - 1), ICON_SIZE_X * 0.5 - 1)

	var/tile_dy = floor((pixel_y + ICON_SIZE_Y * 0.5) / ICON_SIZE_Y)
	if(tile_dy)
		var/step_dir_y = tile_dy > 0 ? NORTH : SOUTH
		var/stepped_y = 0
		for(var/i in 1 to abs(tile_dy))
			var/turf/new_loc = get_step(source_loc, step_dir_y)
			if(!istype(new_loc))
				break
			var/blocked_y = new_loc.density
			if(!blocked_y)
				for(var/obj/blocker_obj in new_loc)
					if(blocker_obj != source && blocker_obj != firer && blocker_obj.density && !(blocker_obj.pass_flags_self & pass_flags))
						blocked_y = TRUE
						break
			if(blocked_y)
				break
			source_loc = new_loc
			stepped_y += tile_dy > 0 ? 1 : -1
		pixel_y -= stepped_y * ICON_SIZE_Y
		if(stepped_y != tile_dy)
			pixel_y = clamp(pixel_y, -(ICON_SIZE_Y * 0.5 - 1), ICON_SIZE_Y * 0.5 - 1)
	var/applied_lift_y = ((source_loc.y - orig_source_loc.y) * ICON_SIZE_Y + pixel_y) - base_pixel_y_before_lift
	return list(source_loc, applied_lift_y)

/// Aims the projectile directly at target's visual center when pixel movement is enabled.
/obj/projectile/proc/dmrun_aim_at_target(atom/target, turf/source_loc, deviation)
	if(!dmrun_cell_movement_enabled())
		return FALSE
	var/src_wx = (source_loc.x - 1) * ICON_SIZE_X + pixel_x
	var/src_wy = (source_loc.y - 1) * ICON_SIZE_Y + pixel_y
	var/list/tbox = dmrun_visual_box(target)
	if(tbox)
		var/tcx = (tbox[1] + tbox[3]) * 0.5
		var/tcy = (tbox[2] + tbox[4]) * 0.5
		if(tcx != src_wx || tcy != src_wy)
			set_angle(delta_to_angle(tcx - src_wx, tcy - src_wy) + deviation)
			return TRUE
	set_angle(dmrun_pixel_angle(src, target) + deviation)
	return TRUE

/// Adjusts projectile target delta (dx, dy) for visual icon dimensions, transforms, shooter lift, and carrier step offsets.
/proc/dmrun_adjust_projectile_target_delta(atom/source, atom/target, turf/source_loc, turf/target_loc, list/modifiers, p_x, p_y, source_lift_y, dx, dy)
	if(dmrun_cell_movement_enabled())
		var/hw = ICON_SIZE_X * 0.5
		var/hh = ICON_SIZE_Y * 0.5
		if(target.icon && !isturf(target))
			var/icon/target_icon = dmrun_get_cached_icon(target.icon)
			if(target_icon)
				var/tiw = target_icon.Width()
				var/tih = target_icon.Height()
				if(tiw > 0 && tih > 0)
					hw = tiw * 0.5
					hh = tih * 0.5
		var/local_x = !isnull(LAZYACCESS(modifiers, ICON_X)) ? (p_x - hw) : 0
		var/local_y = !isnull(LAZYACCESS(modifiers, ICON_Y)) ? (p_y - hh) : 0
		var/matrix/target_mat = target.transform
		if(dmrun_transform_is_non_identity(target_mat))
			var/tx = target_mat.a * local_x + target_mat.b * local_y + target_mat.c
			var/ty = target_mat.d * local_x + target_mat.e * local_y + target_mat.f
			local_x = tx
			local_y = ty
		var/click_dx = (hw - ICON_SIZE_X * 0.5) + local_x
		var/click_dy = (hh - ICON_SIZE_Y * 0.5) + local_y
		dx = ((target_loc.x - source_loc.x) * ICON_SIZE_X) + (target.pixel_x + target.pixel_w - (source.pixel_x - source.base_pixel_x)) + click_dx
		dy = ((target_loc.y - source_loc.y) * ICON_SIZE_Y) + (target.pixel_y + target.pixel_z - (source.pixel_y - source.base_pixel_y)) + click_dy - source_lift_y
	else if(source_lift_y)
		dy -= source_lift_y
	var/atom/source_carrier = dmrun_pixel_carrier(source)
	if(ismovable(source_carrier))
		var/atom/movable/movable_source = source_carrier
		dx -= movable_source.step_x
		dy -= movable_source.step_y
	var/atom/target_carrier = dmrun_pixel_carrier(target)
	if(ismovable(target_carrier))
		var/atom/movable/movable_target = target_carrier
		dx += movable_target.step_x
		dy += movable_target.step_y
	return list(dx, dy)

/// Adjusts screen-space firing origin (ox, oy) for client eye/user pixel offsets and shooter vertical lift.
/proc/dmrun_adjust_projectile_screen_origin(mob/user, ox, oy, source_lift_y)
	if(dmrun_cell_movement_enabled())
		var/atom/eye_atom = user.client.eye
		var/turf/eye_turf = get_turf(eye_atom)
		var/turf/user_turf = get_turf(user)
		if(eye_turf && user_turf && eye_turf.z == user_turf.z)
			ox += dmrun_pixel_dx(eye_atom, user)
			oy += dmrun_pixel_dy(eye_atom, user)
		else if(ismovable(user))
			ox += user.step_x
			oy += user.step_y
	oy += source_lift_y
	return list(ox, oy)

/// Computes projectile reflection angle, orienting along held shield facing when reflecting off a shielded carbon.
/obj/projectile/proc/dmrun_reflect_angle(atom/hit_atom)
	var/has_shield_normal = FALSE
	if(dmrun_cell_movement_enabled() && iscarbon(hit_atom))
		var/mob/living/carbon/hit_carbon = hit_atom
		for(var/obj/item/shield/held_shield in hit_carbon.held_items)
			if(istype(held_shield, /obj/item/shield/energy))
				if(HAS_TRAIT(held_shield, TRAIT_TRANSFORM_ACTIVE))
					has_shield_normal = TRUE
					break
			else if(held_shield.IsReflect(def_zone))
				has_shield_normal = TRUE
				break
	if(has_shield_normal)
		return SIMPLIFY_DEGREES(dir2angle(hit_atom.dir) + rand(-15, 15))
	return angle + rand(120, 240)

// ============================================================================
// 2. Throwing (`code/controllers/subsystem/throwing.dm`)
// ============================================================================

/// Scales throw force by thrown atom size and initializes continuous pixel-space throwing coordinates.
/datum/thrownthing/proc/dmrun_init_throw(atom/target)
	if(ismovable(thrownthing))
		var/thrown_scale = isliving(thrownthing) ? dmrun_mob_scale(thrownthing) : dmrun_effective_scale(thrownthing)
		if(thrown_scale > 1.25 || thrown_scale < 0.75)
			force = round(force * clamp(thrown_scale, 0.5, 2.5), 1)
	if(dmrun_cell_movement_enabled() && ismovable(thrownthing) && thrownthing.dmrun_can_pixel_move())
		var/start_px = dmrun_pixel_x(thrownthing)
		var/start_py = dmrun_pixel_y(thrownthing)
		var/list/tbox = target ? dmrun_visual_box(target) : null
		var/targ_px = tbox ? (tbox[1] + tbox[3]) * 0.5 : dmrun_pixel_x(target)
		var/targ_py = tbox ? (tbox[2] + tbox[4]) * 0.5 : dmrun_pixel_y(target)
		if(isnum(start_px) && isnum(start_py) && isnum(targ_px) && isnum(targ_py) && starting_turf && target_turf && starting_turf.z == target_turf.z)
			var/vec_dx = targ_px - start_px
			var/vec_dy = targ_py - start_py
			var/vec_len = sqrt(vec_dx * vec_dx + vec_dy * vec_dy)
			if(vec_len > 0)
				dmrun_px = start_px
				dmrun_py = start_py
				dmrun_target_px = targ_px
				dmrun_target_py = targ_py
				dmrun_target_dist = vec_len
				dmrun_vx = vec_dx / vec_len
				dmrun_vy = vec_dy / vec_len
				dmrun_px_travelled = 0
				dmrun_pixel_active = TRUE

/// Checks if AM can still perform continuous pixel throwing (ignoring AM.throwing itself).
/datum/thrownthing/proc/dmrun_can_pixel_throw(atom/movable/AM)
	if(!isturf(AM.loc) || AM.anchored || AM.currently_z_moving)
		return FALSE
	if(AM.bound_x < 0 || AM.bound_y < 0 || AM.bound_x + AM.bound_width > ICON_SIZE_X || AM.bound_y + AM.bound_height > ICON_SIZE_Y)
		return FALSE
	if(isliving(AM))
		var/mob/living/L = AM
		if(L.remote_control || L.incorporeal_move || L.buckled || L.has_buckled_mobs())
			return FALSE
	return TRUE

/// Scans the segment (x0, y0) -> (x1, y1) for the earliest pixel-AABB obstacle hit. Returns list(obstacle, t, hx, hy) or null.
/datum/thrownthing/proc/dmrun_find_segment_hit(atom/movable/AM, x0, y0, x1, y1, atom/movable/actual_target, atom/thrower)
	var/turf/T0 = AM.loc
	if(!istype(T0))
		return null
	var/thrown_half = 2
	var/list/am_vbox = dmrun_visual_box(AM)
	if(am_vbox)
		var/am_span = max((am_vbox[3] - am_vbox[1]) * 0.5, (am_vbox[4] - am_vbox[2]) * 0.5)
		var/am_scale = isliving(AM) ? dmrun_mob_scale(AM) : dmrun_effective_scale(AM)
		if(am_scale > 1.25 || am_span > 18)
			thrown_half = clamp(round(am_span, 1), 2, 128)
	var/list/turf/scan_turfs = list(T0)
	var/t1x = clamp(floor((x1 + ICON_SIZE_X / 2) / ICON_SIZE_X) + 1, 1, world.maxx)
	var/t1y = clamp(floor((y1 + ICON_SIZE_Y / 2) / ICON_SIZE_Y) + 1, 1, world.maxy)
	var/turf/T1 = locate(t1x, t1y, T0.z)
	if(T1 && T1 != T0 && (!T1.density || thrown_half > 16))
		scan_turfs += T1

	if(thrown_half > 16)
		var/extra_rad = clamp(ceil((thrown_half + 10) / ICON_SIZE_ALL), 1, 5)
		var/min_sx = clamp(floor((min(x0, x1) - thrown_half + ICON_SIZE_X / 2) / ICON_SIZE_X) + 1, max(1, T0.x - extra_rad), world.maxx)
		var/max_sx = clamp(floor((max(x0, x1) + thrown_half + ICON_SIZE_X / 2) / ICON_SIZE_X) + 1, 1, min(world.maxx, T0.x + extra_rad))
		var/min_sy = clamp(floor((min(y0, y1) - thrown_half + ICON_SIZE_Y / 2) / ICON_SIZE_Y) + 1, max(1, T0.y - extra_rad), world.maxy)
		var/max_sy = clamp(floor((max(y0, y1) + thrown_half + ICON_SIZE_Y / 2) / ICON_SIZE_Y) + 1, 1, min(world.maxy, T0.y + extra_rad))
		for(var/turf/BT as anything in block(min_sx, min_sy, T0.z, max_sx, max_sy, T0.z))
			if(!(BT in scan_turfs))
				scan_turfs += BT
	else
		var/t0_cx = (T0.x - 1) * ICON_SIZE_X
		var/t0_cy = (T0.y - 1) * ICON_SIZE_Y
		var/edge_x = ICON_SIZE_X / 2 - 10
		var/edge_y = ICON_SIZE_Y / 2 - 10
		var/near_e = (max(x0, x1) >= t0_cx + edge_x)
		var/near_w = (min(x0, x1) <= t0_cx - edge_x)
		var/near_n = (max(y0, y1) >= t0_cy + edge_y)
		var/near_s = (min(y0, y1) <= t0_cy - edge_y)
		if(near_e)
			var/turf/east_t = get_step(T0, EAST)
			if(east_t && !east_t.density && !(east_t in scan_turfs))
				scan_turfs += east_t
		if(near_w)
			var/turf/west_t = get_step(T0, WEST)
			if(west_t && !west_t.density && !(west_t in scan_turfs))
				scan_turfs += west_t
		if(near_n)
			var/turf/north_t = get_step(T0, NORTH)
			if(north_t && !north_t.density && !(north_t in scan_turfs))
				scan_turfs += north_t
		if(near_s)
			var/turf/south_t = get_step(T0, SOUTH)
			if(south_t && !south_t.density && !(south_t in scan_turfs))
				scan_turfs += south_t
		if(near_n && near_e)
			var/turf/ne_t = get_step(T0, NORTHEAST)
			if(ne_t && !ne_t.density && !(ne_t in scan_turfs))
				scan_turfs += ne_t
		if(near_n && near_w)
			var/turf/nw_t = get_step(T0, NORTHWEST)
			if(nw_t && !nw_t.density && !(nw_t in scan_turfs))
				scan_turfs += nw_t
		if(near_s && near_e)
			var/turf/se_t = get_step(T0, SOUTHEAST)
			if(se_t && !se_t.density && !(se_t in scan_turfs))
				scan_turfs += se_t
		if(near_s && near_w)
			var/turf/sw_t = get_step(T0, SOUTHWEST)
			if(sw_t && !sw_t.density && !(sw_t in scan_turfs))
				scan_turfs += sw_t

	var/atom/best_obstacle = null
	var/best_t = INFINITY
	var/best_hx = x1
	var/best_hy = y1
	var/best_nx = 0
	var/best_ny = 0
	var/best_is_border = FALSE
	var/pad = max((x0 == x1 && y0 == y1) ? 3 : 2, thrown_half)
	var/best_pad = pad
	var/thrower_grace = max(16, thrown_half + 12)
	var/seg_dx = x1 - x0
	var/seg_dy = y1 - y0
	var/has_vel = (dmrun_vx || dmrun_vy)
	var/inc_angle = has_vel ? delta_to_angle(-dmrun_vx, -dmrun_vy) : null
	var/list/fulltile_tc = dmrun_get_fulltile_typecache()
	var/list/nondense_tc = dmrun_nondense_blocker_typecache || dmrun_get_nondense_blocker_typecache()
	for(var/turf/T as anything in scan_turfs)
		if(T.density && T != T0 && thrown_half > 16)
			if(!T.CanPass(AM, get_dir(T, T0) || REVERSE_DIR(init_dir)))
				var/list/wall_hit = dmrun_ray_hits_atom_normal(x0, y0, x1, y1, T, max(0, thrown_half - 2), FALSE)
				if(wall_hit && (wall_hit[1] > 0 || (seg_dx * wall_hit[4] + seg_dy * wall_hit[5] < 0)))
					if(wall_hit[1] < best_t)
						best_t = wall_hit[1]
						best_obstacle = T
						best_hx = wall_hit[2]
						best_hy = wall_hit[3]
						best_nx = wall_hit[4]
						best_ny = wall_hit[5]
						best_pad = max(0, thrown_half - 2)
						best_is_border = FALSE
			continue
		var/is_extra = (T != T0 && T != T1)
		for(var/atom/movable/obstacle as anything in T)
			if(obstacle == AM || QDELETED(obstacle))
				continue
			var/is_nondense_blocker = nondense_tc[obstacle.type]
			if(!obstacle.density && !is_nondense_blocker && obstacle != actual_target)
				continue
			if(obstacle == thrower && (!ismob(AM) || dmrun_px_travelled < thrower_grace))
				continue
			if(ismob(obstacle) && (AM.pass_flags & PASSMOB) && (obstacle != actual_target))
				continue
			var/is_border = !ismob(obstacle) && dmrun_is_directional_border(obstacle)
			if((obstacle.pass_flags_self & LETPASSTHROW) && (!is_border || obstacle.CanPass(AM, obstacle.dir)))
				continue
			if((obstacle in AM.buckled_mobs) || (AM in obstacle.buckled_mobs))
				continue
			var/list/hit
			var/hit_pad = pad
			if(is_border)
				if(obstacle != actual_target)
					if(!obstacle.density)
						continue
					if(obstacle.CanPass(AM, obstacle.dir))
						continue
				if(thrown_half > 16)
					hit_pad = thrown_half
					hit = dmrun_ray_hits_atom_normal(x0, y0, x1, y1, obstacle, hit_pad, FALSE)
				else
					hit_pad = pad
					hit = dmrun_ray_hits_border_normal_pad(x0, y0, x1, y1, obstacle, hit_pad)
				if(!hit)
					continue
				var/border_dot = (seg_dx || seg_dy) ? (seg_dx * hit[4] + seg_dy * hit[5]) : (has_vel ? (dmrun_vx * hit[4] + dmrun_vy * hit[5]) : -1)
				if(is_extra && border_dot >= 0)
					continue
				if(!is_extra && hit[1] == 0 && border_dot >= 0)
					continue
			else
				var/is_oversized = obstacle.transform && dmrun_is_oversized_transform(obstacle)
				var/is_fulltile = obstacle.density && fulltile_tc[obstacle.type]
				if(is_extra && thrown_half <= 16 && !is_oversized && !is_fulltile && !obstacle.step_x && !obstacle.step_y && !obstacle.pixel_x && !obstacle.pixel_y && !obstacle.pixel_w && !obstacle.pixel_z && obstacle.bound_width <= ICON_SIZE_X && obstacle.bound_height <= ICON_SIZE_Y)
					continue
				if(obstacle != actual_target)
					if(!obstacle.density && !is_nondense_blocker)
						continue
					if(obstacle.CanPass(AM, get_dir(obstacle, AM) || REVERSE_DIR(init_dir)))
						continue
				var/obs_pad = pad
				if(iscarbon(obstacle) && isnum(inc_angle))
					var/mob/living/carbon/catch_carbon = obstacle
					if(catch_carbon.throw_mode && abs(closer_angle_difference(dir2angle(catch_carbon.dir), inc_angle)) <= 75)
						obs_pad += 6
				hit_pad = obs_pad
				hit = dmrun_ray_hits_atom_normal(x0, y0, x1, y1, obstacle, obs_pad, !is_fulltile)
				if(!hit)
					continue
				if(is_fulltile && hit[1] == 0 && obstacle != actual_target)
					var/ft_dot = (seg_dx || seg_dy) ? (seg_dx * hit[4] + seg_dy * hit[5]) : (has_vel ? (dmrun_vx * hit[4] + dmrun_vy * hit[5]) : -1)
					if(ft_dot >= 0)
						continue
			if(dmrun_ray_hit_is_better(hit[1], obstacle, is_border, obstacle == actual_target, best_t, best_obstacle, best_is_border))
				best_t = hit[1]
				best_obstacle = obstacle
				best_hx = hit[2]
				best_hy = hit[3]
				best_nx = hit[4]
				best_ny = hit[5]
				best_pad = hit_pad
				best_is_border = is_border

	var/ov_pad = pad + 6
	var/ov_min_tx = min(T0.x, t1x, clamp(floor((min(x0, x1) - ov_pad + ICON_SIZE_X / 2) / ICON_SIZE_X) + 1, 1, world.maxx))
	var/ov_min_ty = min(T0.y, t1y, clamp(floor((min(y0, y1) - ov_pad + ICON_SIZE_Y / 2) / ICON_SIZE_Y) + 1, 1, world.maxy))
	var/ov_max_tx = max(T0.x, t1x, clamp(floor((max(x0, x1) + ov_pad + ICON_SIZE_X / 2) / ICON_SIZE_X) + 1, 1, world.maxx))
	var/ov_max_ty = max(T0.y, t1y, clamp(floor((max(y0, y1) + ov_pad + ICON_SIZE_Y / 2) / ICON_SIZE_Y) + 1, 1, world.maxy))
	var/list/atom/movable/oversized_atoms = dmrun_get_oversized_atoms(T0.z, ov_min_tx, ov_min_ty, ov_max_tx, ov_max_ty, 0)
	if(length(oversized_atoms))
		for(var/atom/movable/obstacle as anything in oversized_atoms)
			if(obstacle == AM || QDELETED(obstacle) || !isturf(obstacle.loc) || obstacle.z != T0.z || (obstacle.loc in scan_turfs))
				continue
			var/is_nondense_blocker = nondense_tc[obstacle.type]
			if(!obstacle.density && !is_nondense_blocker && obstacle != actual_target)
				continue
			if(obstacle == thrower && (!ismob(AM) || dmrun_px_travelled < thrower_grace))
				continue
			if(ismob(obstacle) && (AM.pass_flags & PASSMOB) && (obstacle != actual_target))
				continue
			if(obstacle.pass_flags_self & LETPASSTHROW)
				continue
			if(dmrun_is_directional_border(obstacle))
				continue
			if((obstacle in AM.buckled_mobs) || (AM in obstacle.buckled_mobs))
				continue
			if(obstacle != actual_target)
				if(!obstacle.density && !is_nondense_blocker)
					continue
				if(obstacle.CanPass(AM, get_dir(obstacle, AM) || REVERSE_DIR(init_dir)))
					continue
			var/obs_pad = pad
			if(iscarbon(obstacle) && isnum(inc_angle))
				var/mob/living/carbon/catch_carbon = obstacle
				if(catch_carbon.throw_mode && abs(closer_angle_difference(dir2angle(catch_carbon.dir), inc_angle)) <= 75)
					obs_pad += 6
			var/list/hit = dmrun_ray_hits_atom_normal(x0, y0, x1, y1, obstacle, obs_pad, TRUE)
			if(!hit)
				continue
			if(dmrun_ray_hit_is_better(hit[1], obstacle, FALSE, obstacle == actual_target, best_t, best_obstacle, best_is_border))
				best_t = hit[1]
				best_obstacle = obstacle
				best_hx = hit[2]
				best_hy = hit[3]
				best_nx = hit[4]
				best_ny = hit[5]
				best_pad = obs_pad
				best_is_border = FALSE

	if(best_obstacle)
		return list(best_obstacle, best_t, best_hx, best_hy, best_nx, best_ny, best_pad)
	return null

/// Applies a single <=15px sub-step for a thrown atom, keeping AM.throwing set across tile crossings.
/datum/thrownthing/proc/dmrun_pixel_step(atom/movable/AM, step_dx, step_dy, glide)
	if(!step_dx && !step_dy)
		return TRUE
	var/turf/origin = AM.loc
	if(!istype(origin))
		return FALSE
	var/new_sx = AM.step_x + step_dx
	var/new_sy = AM.step_y + step_dy
	var/half_w = ICON_SIZE_X / 2
	var/half_h = ICON_SIZE_Y / 2
	var/crossing_dir = (new_sx >= half_w ? EAST : new_sx < -half_w ? WEST : NONE) | (new_sy >= half_h ? NORTH : new_sy < -half_h ? SOUTH : NONE)
	var/move_dir = init_dir || ((step_dx > 0 ? EAST : step_dx < 0 ? WEST : NONE) | (step_dy > 0 ? NORTH : step_dy < 0 ? SOUTH : NONE))
	if(!crossing_dir)
		AM.set_glide_size(glide)
		if(AM.set_dir_on_move && move_dir && AM.dir != move_dir)
			AM.setDir(move_dir)
		var/old_sx = AM.step_x
		var/old_sy = AM.step_y
		dmrun_set_cell_step(AM, new_sx, new_sy)
		if(!QDELETED(AM))
			SEND_SIGNAL(AM, COMSIG_DMRUN_PIXEL_STEP, old_sx, old_sy, AM.step_x, AM.step_y)
		return !QDELETED(AM) && !QDELETED(src) && AM.throwing == src

	var/turf/destination = get_step(origin, crossing_dir)
	if(!destination)
		finalize()
		return FALSE
	var/final_sx = new_sx - (destination.x - origin.x) * ICON_SIZE_X
	var/final_sy = new_sy - (destination.y - origin.y) * ICON_SIZE_Y
	if((crossing_dir & (EAST|WEST)) && (crossing_dir & (NORTH|SOUTH)))
		var/x_dir = crossing_dir & (EAST|WEST)
		var/y_dir = crossing_dir & (NORTH|SOUTH)
		var/turf/flank_x = get_step(origin, x_dir)
		var/turf/flank_y = get_step(origin, y_dir)
		var/fx_blocked = !flank_x || flank_x.density
		var/fy_blocked = !flank_y || flank_y.density
		if(fx_blocked != fy_blocked)
			var/first_dir = fx_blocked ? y_dir : x_dir
			var/second_dir = fx_blocked ? x_dir : y_dir
			var/turf/open_flank = fx_blocked ? flank_y : flank_x
			var/flank_sx = (first_dir & (EAST|WEST)) ? (new_sx - (open_flank.x - origin.x) * ICON_SIZE_X) : clamp(new_sx, -half_w, half_w - 1)
			var/flank_sy = (first_dir & (NORTH|SOUTH)) ? (new_sy - (open_flank.y - origin.y) * ICON_SIZE_Y) : clamp(new_sy, -half_h, half_h - 1)
			AM.dmrun_step_destination = open_flank
			AM.dmrun_step_origin = origin
			AM.dmrun_previous_step_x = AM.step_x
			AM.dmrun_previous_step_y = AM.step_y
			AM.dmrun_partial_step_dir = NONE
			AM.dmrun_step_x = flank_sx
			AM.dmrun_step_y = flank_sy
			AM.dmrun_pixel_step_verified = TRUE
			var/moved_flank = AM.Move(open_flank, first_dir, glide)
			if(!QDELETED(AM))
				AM.dmrun_pixel_step_verified = FALSE
				AM.dmrun_step_destination = null
				AM.dmrun_step_origin = null
			if(!moved_flank)
				if(!QDELETED(AM) && !QDELETED(src) && AM.throwing == src)
					finalize()
				return FALSE
			if(QDELETED(AM) || QDELETED(src) || AM.throwing != src)
				return FALSE
			if(AM.loc != open_flank)
				var/resync_px = dmrun_pixel_x(AM)
				var/resync_py = dmrun_pixel_y(AM)
				if(isnum(resync_px) && isnum(resync_py))
					dmrun_px = resync_px
					dmrun_py = resync_py
				return TRUE
			origin = open_flank
			crossing_dir = second_dir
	AM.dmrun_step_destination = destination
	AM.dmrun_step_origin = origin
	AM.dmrun_previous_step_x = AM.step_x
	AM.dmrun_previous_step_y = AM.step_y
	AM.dmrun_partial_step_dir = NONE
	AM.dmrun_step_x = final_sx
	AM.dmrun_step_y = final_sy
	AM.dmrun_pixel_step_verified = TRUE
	var/moved = AM.Move(destination, crossing_dir, glide)
	if(!QDELETED(AM))
		AM.dmrun_pixel_step_verified = FALSE
		AM.dmrun_step_destination = null
		AM.dmrun_step_origin = null
	if(!moved)
		if(!QDELETED(AM) && !QDELETED(src) && AM.throwing == src)
			finalize()
		return FALSE
	if(QDELETED(AM) || QDELETED(src) || AM.throwing != src)
		return FALSE
	if(AM.loc != destination)
		var/resync_px = dmrun_pixel_x(AM)
		var/resync_py = dmrun_pixel_y(AM)
		if(isnum(resync_px) && isnum(resync_py))
			dmrun_px = resync_px
			dmrun_py = resync_py
	return TRUE

/// Resolves a pixel-throw hit using vanilla BYOND Bump()/Bumped() semantics for blocking obstacles,
/// and direct finalize() for non-blocking targets (e.g. lying mobs or floor items aimed at directly).
/datum/thrownthing/proc/dmrun_resolve_hit(atom/movable/AM, atom/hit_obs)
	if(QDELETED(AM) || QDELETED(hit_obs))
		finalize(TRUE, hit_obs)
		return
	var/is_blocking = FALSE
	if(hit_obs.density || dmrun_is_nondense_blocker(hit_obs))
		var/check_dir = dmrun_is_directional_border(hit_obs) ? hit_obs.dir : (get_dir(hit_obs, AM) || REVERSE_DIR(init_dir))
		if(!hit_obs.CanPass(AM, check_dir))
			is_blocking = TRUE
	if(!is_blocking)
		finalize(TRUE, hit_obs)
		return
	var/saved_dx = AM.dmrun_active_step_dx
	var/saved_dy = AM.dmrun_active_step_dy
	var/bump_dx = round(dmrun_vx * 8, 1)
	var/bump_dy = round(dmrun_vy * 8, 1)
	if(!bump_dx && !bump_dy)
		var/raw_dx = dmrun_pixel_dx(AM, hit_obs)
		var/raw_dy = dmrun_pixel_dy(AM, hit_obs)
		bump_dx = isnum(raw_dx) && raw_dx ? sign(raw_dx) * 8 : 0
		bump_dy = isnum(raw_dy) && raw_dy ? sign(raw_dy) * 8 : 0
	AM.dmrun_active_step_dx = bump_dx
	AM.dmrun_active_step_dy = bump_dy
	AM.Bump(hit_obs)
	if(!QDELETED(AM))
		AM.dmrun_active_step_dx = saved_dx
		AM.dmrun_active_step_dy = saved_dy
	if(!QDELETED(AM) && !QDELETED(src) && AM.throwing == src)
		finalize(TRUE, hit_obs)

/// Smooth continuous pixel-space tick for thrown atoms.
/datum/thrownthing/proc/dmrun_pixel_tick(atom/movable/AM, atom/movable/actual_target, atom/thrower, max_throwing_dist = 1280, max_ticks_to_make_up = 3)
	// Sync continuous coordinates if something externally teleported/moved AM between ticks.
	var/actual_px = dmrun_pixel_x(AM)
	var/actual_py = dmrun_pixel_y(AM)
	if(!isnum(actual_px) || !isnum(actual_py))
		finalize()
		return
	if(abs(actual_px - dmrun_px) > ICON_SIZE_X || abs(actual_py - dmrun_py) > ICON_SIZE_Y)
		dmrun_px = actual_px
		dmrun_py = actual_py

	// Catch sneaky obstacles that walked into AM's pixel footprint between ticks.
	if(dmrun_px_travelled > 0)
		var/list/idle_hit = dmrun_find_segment_hit(AM, dmrun_px, dmrun_py, dmrun_px, dmrun_py, actual_target, thrower)
		if(idle_hit)
			dmrun_resolve_hit(AM, idle_hit[1])
			return

	if(last_move && world.time <= last_move)
		return
	var/dt = last_move ? clamp(world.time - last_move, world.tick_lag, max_ticks_to_make_up * world.tick_lag) : world.tick_lag
	last_move = world.time
	var/px_to_move = dt * speed * ICON_SIZE_ALL
	var/glide = DELAY_TO_GLIDE_SIZE(1 / speed)

	var/max_px = maxrange * ICON_SIZE_ALL
	var/has_grav = AM.has_gravity(AM.loc)
	var/stop_px = min(max_px, dmrun_target_dist)
	if(has_grav)
		if(dmrun_px_travelled >= stop_px)
			if(actual_target && !(actual_target.pass_flags_self & LETPASSTHROW) && dmrun_ray_hits_atom(dmrun_px, dmrun_py, dmrun_px, dmrun_py, actual_target, 4))
				dmrun_resolve_hit(AM, actual_target)
				return
			finalize()
			return
		px_to_move = min(px_to_move, stop_px - dmrun_px_travelled)

	if(px_to_move <= 0)
		return

	var/remaining = px_to_move
	var/substep_guard = 0
	while(remaining > 0 && substep_guard < 64 && !QDELETED(AM) && !QDELETED(src) && AM.throwing == src && isturf(AM.loc))
		substep_guard++
		var/step_len = min(remaining, 8)
		var/seg_x0 = dmrun_px
		var/seg_y0 = dmrun_py
		var/turf/cur_turf = AM.loc
		var/tcx = (cur_turf.x - 1) * ICON_SIZE_X
		var/tcy = (cur_turf.y - 1) * ICON_SIZE_Y
		var/dist_x = INFINITY
		if(dmrun_vx > 0)
			dist_x = (tcx + ICON_SIZE_X * 0.5 - 0.5 - seg_x0) / dmrun_vx
		else if(dmrun_vx < 0)
			dist_x = (tcx - ICON_SIZE_X * 0.5 - 0.5 - seg_x0) / dmrun_vx
		var/dist_y = INFINITY
		if(dmrun_vy > 0)
			dist_y = (tcy + ICON_SIZE_Y * 0.5 - 0.5 - seg_y0) / dmrun_vy
		else if(dmrun_vy < 0)
			dist_y = (tcy - ICON_SIZE_Y * 0.5 - 0.5 - seg_y0) / dmrun_vy
		var/seam_dist = min(dist_x, dist_y)
		if(seam_dist < step_len)
			var/other_dist = max(dist_x, dist_y)
			if(seam_dist < 0)
				seam_dist = 0
			var/push = 0.05
			if(other_dist > seam_dist + 0.01 && other_dist < INFINITY)
				push = min(0.05, (other_dist - seam_dist) * 0.5)
			step_len = min(step_len, max(seam_dist + push, min(remaining, 0.05)))
		var/seg_x1 = seg_x0 + dmrun_vx * step_len
		var/seg_y1 = seg_y0 + dmrun_vy * step_len

		var/list/seg_hit = dmrun_find_segment_hit(AM, seg_x0, seg_y0, seg_x1, seg_y1, actual_target, thrower)
		if(seg_hit)
			var/atom/hit_obs = seg_hit[1]
			var/hit_t = seg_hit[2]
			var/hit_hx = seg_hit[3]
			var/hit_hy = seg_hit[4]
			var/hit_nx = seg_hit[5]
			var/hit_ny = seg_hit[6]
			var/hit_pad = seg_hit[7]
			if(hit_obs.density && (hit_nx || hit_ny))
				var/list/fulltile_tc = dmrun_get_fulltile_typecache()
				if(fulltile_tc[hit_obs.type])
					var/backoff = max(0, dmrun_base_half(AM) - hit_pad)
					hit_hx += hit_nx * backoff
					hit_hy += hit_ny * backoff
			var/cur_ix = dmrun_pixel_x(AM)
			var/cur_iy = dmrun_pixel_y(AM)
			if(isnum(cur_ix) && isnum(cur_iy))
				var/to_hit_dx = clamp(round(hit_hx, 1) - cur_ix, -15, 15)
				var/to_hit_dy = clamp(round(hit_hy, 1) - cur_iy, -15, 15)
				if((to_hit_dx || to_hit_dy) && abs(AM.step_x + to_hit_dx) < ICON_SIZE_X / 2 && abs(AM.step_y + to_hit_dy) < ICON_SIZE_Y / 2)
					dmrun_set_cell_step(AM, AM.step_x + to_hit_dx, AM.step_y + to_hit_dy)
			dmrun_px_travelled += step_len * hit_t
			dist_travelled = round(dmrun_px_travelled / ICON_SIZE_ALL)
			dmrun_resolve_hit(AM, hit_obs)
			return

		var/cur_ix = dmrun_pixel_x(AM)
		var/cur_iy = dmrun_pixel_y(AM)
		if(!isnum(cur_ix) || !isnum(cur_iy))
			finalize()
			return
		var/step_dx = clamp(round(seg_x1, 1) - cur_ix, -15, 15)
		var/step_dy = clamp(round(seg_y1, 1) - cur_iy, -15, 15)
		dmrun_px = seg_x1
		dmrun_py = seg_y1
		dmrun_px_travelled += step_len
		dist_travelled = round(dmrun_px_travelled / ICON_SIZE_ALL)
		remaining -= step_len

		if(!dmrun_pixel_step(AM, step_dx, step_dy, glide))
			return

		if(dmrun_px_travelled > max_throwing_dist * ICON_SIZE_ALL)
			finalize()
			return

		has_grav = AM.has_gravity(AM.loc)
		if(has_grav && dmrun_px_travelled >= stop_px)
			if(actual_target && !(actual_target.pass_flags_self & LETPASSTHROW) && dmrun_ray_hits_atom(dmrun_px, dmrun_py, dmrun_px, dmrun_py, actual_target, 4))
				dmrun_resolve_hit(AM, actual_target)
				return
			finalize()
			return

/// Runs a pixel-space throw tick if active, otherwise cleanly resets pixel state and falls back to tile throwing.
/datum/thrownthing/proc/dmrun_try_pixel_tick(atom/movable/AM, atom/movable/actual_target, atom/thrower, max_throwing_dist = 1280, max_ticks_to_make_up = 3)
	if(!dmrun_pixel_active)
		return FALSE
	if(dmrun_cell_movement_enabled() && dmrun_can_pixel_throw(AM))
		dmrun_pixel_tick(AM, actual_target, thrower, max_throwing_dist, max_ticks_to_make_up)
		return TRUE
	dmrun_pixel_active = FALSE
	if(AM.step_x || AM.step_y)
		dmrun_set_cell_step(AM, 0, 0)
	return FALSE

/// Finalizes a zero-distance same-tile throw directly against actual_target when tile-fallback throwing starts on the target's turf.
/datum/thrownthing/proc/dmrun_try_same_tile_hit(atom/movable/AM, atom/movable/actual_target, atom/thrower)
	if(dmrun_cell_movement_enabled() && !dist_travelled && AM.loc == target_turf && ismovable(actual_target) && actual_target != AM && actual_target != thrower && actual_target.loc == AM.loc && !(actual_target.pass_flags_self & LETPASSTHROW))
		finalize(TRUE, actual_target)
		return TRUE
	return FALSE

/// Returns the effective scale of the thrown atom for throw drift and oversized impact bonuses.
/datum/thrownthing/proc/dmrun_get_thrown_scale()
	return isliving(thrownthing) ? dmrun_mob_scale(thrownthing) : dmrun_effective_scale(thrownthing)

/// Applies oversized thrown-atom bonus brute damage and pixel knockback on living targets.
/datum/thrownthing/proc/dmrun_apply_scale_impact(atom/target, thrown_scale)
	var/impact_scale_mult = clamp(thrown_scale, 0.5, 2.5)
	if(!gentle && impact_scale_mult > 1.25 && isliving(target) && thrownthing.loc != target && !blocked)
		var/mob/living/hit_living = target
		if(!QDELETED(hit_living))
			var/base_throw_dmg = 10
			if(isitem(thrownthing))
				var/obj/item/impact_item = thrownthing
				base_throw_dmg = max(4, impact_item.throwforce)
			var/bonus_dmg = clamp(round(base_throw_dmg * (impact_scale_mult - 1) * 0.5, 1), 0, 25)
			if(bonus_dmg > 0)
				hit_living.apply_damage(bonus_dmg, BRUTE)
			if(!QDELETED(hit_living) && !hit_living.anchored && dmrun_mob_scale(hit_living) < thrown_scale * 1.2)
				if(dmrun_cell_movement_enabled() && hit_living.dmrun_can_pixel_move() && dmrun_pixel_active && (dmrun_vx || dmrun_vy))
					var/kb_px = clamp(round((impact_scale_mult - 1) * 18, 1), 4, 28)
					hit_living.dmrun_step_pixels(round(dmrun_vx * kb_px, 1), round(dmrun_vy * kb_px, 1), FALSE)

// ============================================================================
// 3. Movement Loops (`code/controllers/subsystem/movement/movement_types.dm`)
// ============================================================================

/// Enforces speed-proportional turn inertia for non-player AI mobs in pixel movement loops so slow beasts
/// (e.g. speed-12 goliaths) cannot 0-frame pivot 180 degrees on every 0.15s pixel substep.
/// Returns 0 when ready to step immediately, or the next poll interval (> 0) while winding up the turn.
/proc/dmrun_ai_turn_check(atom/movable/moving, desired_dir, eff_delay)
	if(!desired_dir || !dmrun_is_ai_mob(moving))
		return 0
	var/desired_facing = desired_dir
	if(desired_facing & EAST)
		desired_facing = EAST
	else if(desired_facing & WEST)
		desired_facing = WEST
	var/cur_facing = moving.dir
	if(cur_facing & EAST)
		cur_facing = EAST
	else if(cur_facing & WEST)
		cur_facing = WEST
	if(!dmrun_icon_cache)
		dmrun_icon_cache = list()
	var/list/turn_map = dmrun_icon_cache["__dmrun_ai_turn"]
	if(!islist(turn_map))
		turn_map = list()
		dmrun_icon_cache["__dmrun_ai_turn"] = turn_map
	var/tkey = REF(moving)
	if(!cur_facing || cur_facing == desired_facing)
		turn_map -= tkey
		return 0
	var/is_reverse = (desired_facing == REVERSE_DIR(cur_facing))
	var/turn_dur = is_reverse ? clamp(eff_delay * 0.75, 0.25 SECONDS, 1.1 SECONDS) : clamp(eff_delay * 0.40, 0.15 SECONDS, 0.55 SECONDS)
	var/list/entry = turn_map[tkey]
	if(!islist(entry) || (world.time - entry[2]) > 2.5 SECONDS)
		if(length(turn_map) >= 1024)
			turn_map.Cut()
		turn_map[tkey] = list(world.time + turn_dur, world.time)
		return max(world.tick_lag, min(turn_dur, 0.15 SECONDS))
	var/target_ready = entry[2] + turn_dur
	if(target_ready > entry[1])
		entry[1] = target_ready
	if(world.time < entry[1])
		return max(world.tick_lag, min(entry[1] - world.time, 0.15 SECONDS))
	turn_map -= tkey
	return 0

/datum/move_loop/proc/dmrun_directional_move(turf/destination, direction)
	// Homing/throwing/forced loops choose their own path and do not call this.
	if(!moving || !destination || !direction || (direction & (UP|DOWN)) || priority > MOVEMENT_DEFAULT_PRIORITY || (flags & MOVEMENT_LOOP_OUTSIDE_CONTROL) || istype(moving, /obj/effect) || istype(moving, /obj/projectile) || !dmrun_cell_movement_enabled() || !moving.dmrun_can_pixel_move())
		return null
	var/atom/origin = moving.loc
	var/mob/moving_mob = ismob(moving) ? moving : null
	var/eff_delay = (ISDIAGONALDIR(direction) && !istype(src, /datum/move_loop/smooth_move)) ? (max(delay, 0.2) * sqrt(2)) : max(delay, 0.2)
	if(!(flags & MOVEMENT_LOOP_NO_DIR_UPDATE))
		var/turn_wait = dmrun_ai_turn_check(moving, direction, eff_delay)
		if(turn_wait > 0)
			dmrun_interval = turn_wait
			dmrun_partial = TRUE
			return MOVELOOP_NOT_READY
	var/base_dt = (moving_mob && moving_mob.client) ? world.tick_lag : max(world.tick_lag * 3, min(eff_delay, 0.15 SECONDS))
	var/exact_stride = ICON_SIZE_ALL * base_dt / eff_delay
	var/stride
	var/next_accum = 0
	var/step_dt = base_dt
	if(exact_stride >= 2)
		next_accum = dmrun_pixel_accum + exact_stride
		stride = clamp(round(next_accum, 1), 2, ICON_SIZE_ALL)
	else
		stride = 2
		step_dt = max(base_dt, eff_delay * stride / ICON_SIZE_ALL)
	if(!(flags & MOVEMENT_LOOP_IGNORE_GLIDE) || moving.glide_size <= 0)
		moving.set_glide_size(DELAY_TO_GLIDE_SIZE(eff_delay))
	if(!moving.dmrun_step_direction(direction, stride, !(flags & MOVEMENT_LOOP_NO_DIR_UPDATE)))
		return MOVELOOP_FAILURE
	dmrun_pixel_accum = exact_stride >= 2 ? clamp(next_accum - stride, -1, 1) : 0
	dmrun_interval = step_dt
	dmrun_partial = moving?.loc == origin
	return MOVELOOP_SUCCESS

/// Closes the final sub-tile gap into melee reach even for fast loops whose full stride would skip the quarter-tile contact edge.
/datum/move_loop/proc/dmrun_close_subtile(direction)
	if(!moving || !direction || (direction & (UP|DOWN)) || priority > MOVEMENT_DEFAULT_PRIORITY || (flags & MOVEMENT_LOOP_OUTSIDE_CONTROL) || istype(moving, /obj/effect) || istype(moving, /obj/projectile) || !dmrun_cell_movement_enabled() || !moving.dmrun_can_pixel_move())
		return null
	if(delay >= 3 * world.tick_lag)
		var/turf/dest = get_step(moving, direction) || moving.loc
		return dmrun_directional_move(dest, direction)
	var/atom/origin = moving.loc
	if(!(flags & MOVEMENT_LOOP_IGNORE_GLIDE) || moving.glide_size <= 0)
		moving.set_glide_size(DELAY_TO_GLIDE_SIZE(delay))
	if(!moving.dmrun_step_direction(direction, ICON_SIZE_ALL / 4, !(flags & MOVEMENT_LOOP_NO_DIR_UPDATE)))
		return MOVELOOP_FAILURE
	dmrun_interval = max(world.tick_lag, delay / 4)
	dmrun_partial = moving?.loc == origin
	return MOVELOOP_SUCCESS

/// Attempts sub-tile closing when a JPS move loop has no remaining tile path.
/datum/move_loop/has_target/jps/proc/dmrun_try_close_no_path()
	if(dmrun_cell_movement_enabled() && moving && target && !QDELETED(target) && !isarea(target))
		var/needs_close = FALSE
		if(minimum_distance <= 0)
			if(get_dist(moving, target) == 0 && dmrun_pixel_dist(moving, target) > 8)
				needs_close = TRUE
		else if(minimum_distance == 1)
			if(get_dist(moving, target) <= 1 && !moving.Adjacent(target) && dmrun_pixel_dist(moving, target) > dmrun_reach_px(moving))
				needs_close = TRUE
		else if(get_dist(moving, target) <= minimum_distance && dmrun_pixel_dist_tiles(moving, target) > minimum_distance)
			needs_close = TRUE
		if(needs_close)
			var/pdir = dmrun_pixel_dir(moving, target)
			if(pdir)
				var/close_result = dmrun_close_subtile(pdir)
				if(close_result == MOVELOOP_SUCCESS || close_result == MOVELOOP_NOT_READY)
					return close_result
				if(QDELETED(src) || QDELETED(moving))
					return MOVELOOP_FAILURE
	return null

/// Executes one JPS movement step with 1-step pixel string-pulling, pixel stepping, and operating-door backoff.
/datum/move_loop/has_target/jps/proc/dmrun_jps_move()
	var/turf/next_step = movement_path[1]
	var/atom/old_loc = moving.loc
	var/prev_dist = (moving && next_step) ? dmrun_pixel_dist(moving, next_step) : INFINITY
	// 1-step pixel string-pulling: when line-of-sight is clear to path[2], steer smoothly toward path[2]
	// instead of zig-zagging rigidly through path[1]'s tile center.
	if(diagonal_handling != DIAGONAL_REMOVE_ALL && length(movement_path) >= 2 && moving && !(flags & MOVEMENT_LOOP_OUTSIDE_CONTROL) && priority <= MOVEMENT_DEFAULT_PRIORITY && !istype(moving, /obj/effect) && !istype(moving, /obj/projectile) && moving.dmrun_can_pixel_move())
		var/turf/cur_start_turf = get_turf(moving)
		var/turf/second_step = movement_path[2]
		if(cur_start_turf && second_step && !second_step.density && second_step != cur_start_turf && second_step.z == cur_start_turf.z && get_dist(cur_start_turf, second_step) <= 2)
			var/list/check_turfs = list(second_step)
			if(next_step && next_step != cur_start_turf && !(next_step in check_turfs))
				check_turfs += next_step
			var/turf/corner_a = locate(cur_start_turf.x, second_step.y, cur_start_turf.z)
			if(corner_a && corner_a != cur_start_turf && !(corner_a in check_turfs))
				check_turfs += corner_a
			var/turf/corner_b = locate(second_step.x, cur_start_turf.y, cur_start_turf.z)
			if(corner_b && corner_b != cur_start_turf && !(corner_b in check_turfs))
				check_turfs += corner_b
			if(cur_start_turf.x != second_step.x && cur_start_turf.y != second_step.y && get_dist(cur_start_turf, second_step) == 2)
				var/turf/mid_diag = locate(cur_start_turf.x + sign(second_step.x - cur_start_turf.x), cur_start_turf.y + sign(second_step.y - cur_start_turf.y), cur_start_turf.z)
				if(mid_diag && mid_diag != cur_start_turf && !(mid_diag in check_turfs))
					check_turfs += mid_diag
			var/corners_clear = TRUE
			for(var/turf/check_t as anything in check_turfs)
				if(check_t.density || check_t == avoid || (simulated_only && SSpathfinder.space_type_cache[check_t.type]) || !check_t.can_cross_safely(moving) || !check_t.CanPass(moving, get_dir(check_t, cur_start_turf)))
					corners_clear = FALSE
					break
				for(var/atom/movable/obs as anything in check_t.contents)
					if(obs == moving || QDELETED(obs))
						continue
					if(!obs.density && !(obs.flags_1 & ON_BORDER_1) && !dmrun_is_nondense_blocker(obs))
						continue
					if(moving.buckled_mobs && (obs in moving.buckled_mobs))
						continue
					var/obs_border = dmrun_is_directional_border(obs)
					var/obs_dir = obs_border ? obs.dir : get_dir(obs, moving)
					if(!obs.CanPass(moving, obs_dir))
						corners_clear = FALSE
						break
				if(!corners_clear)
					break
			if(corners_clear)
				var/mx = dmrun_pixel_x(moving)
				var/my = dmrun_pixel_y(moving)
				var/sx = dmrun_pixel_x(second_step)
				var/sy = dmrun_pixel_y(second_step)
				if(!isnull(mx) && !isnull(my) && !isnull(sx) && !isnull(sy))
					var/vx = sx - mx
					var/vy = sy - my
					var/vlen = sqrt(vx * vx + vy * vy)
					if(vlen > 1)
						var/pflags = moving.pass_flags
						var/list/mbox = dmrun_composite_nav_box(moving)
						var/hx = mbox ? max(1, (mbox[3] - mbox[1]) * 0.5 - 0.5) : max(1, dmrun_base_half(moving) - 0.5)
						var/hy = mbox ? max(1, (mbox[4] - mbox[2]) * 0.5 - 0.5) : max(1, dmrun_base_half(moving) - 0.5)
						var/bcx = mbox ? (mbox[1] + mbox[3]) * 0.5 : mx
						var/bcy = mbox ? (mbox[2] + mbox[4]) * 0.5 : my
						var/off_x = (-vy / vlen) * hx
						var/off_y = (vx / vlen) * hy
						var/shift_bx = bcx - mx
						var/shift_by = bcy - my
						var/rays_clear = dmrun_pixel_ray_clear(mx, my, sx, sy, moving.z, second_step, moving, pflags) \
							&& dmrun_pixel_ray_clear(bcx + off_x, bcy + off_y, sx + shift_bx + off_x, sy + shift_by + off_y, moving.z, second_step, moving, pflags) \
							&& dmrun_pixel_ray_clear(bcx - off_x, bcy - off_y, sx + shift_bx - off_x, sy + shift_by - off_y, moving.z, second_step, moving, pflags)
						if(rays_clear)
							var/mob/jps_mob = ismob(moving) ? moving : null
							var/eff_jps_delay = max(delay, 0.2)
							var/jps_base_dt = (jps_mob && jps_mob.client) ? world.tick_lag : max(world.tick_lag * 3, min(eff_jps_delay, 0.15 SECONDS))
							var/exact_stride = ICON_SIZE_ALL * jps_base_dt / eff_jps_delay
							var/next_accum = exact_stride >= 2 ? (dmrun_pixel_accum + exact_stride) : 0
							var/stride = exact_stride >= 2 ? clamp(round(next_accum, 1), 2, ICON_SIZE_ALL) : 2
							var/step_dt = exact_stride >= 2 ? jps_base_dt : max(jps_base_dt, eff_jps_delay * stride / ICON_SIZE_ALL)
							var/step_dx = round(vx / vlen * stride, 1)
							var/step_dy = round(vy / vlen * stride, 1)
							if(!step_dx && !step_dy)
								if(abs(vx) >= abs(vy))
									step_dx = sign(vx)
								else
									step_dy = sign(vy)
							if(!(flags & MOVEMENT_LOOP_NO_DIR_UPDATE))
								var/jps_dir = (step_dx > 0 ? EAST : (step_dx < 0 ? WEST : NONE)) | (step_dy > 0 ? NORTH : (step_dy < 0 ? SOUTH : NONE))
								var/jps_turn_wait = dmrun_ai_turn_check(moving, jps_dir, eff_jps_delay)
								if(jps_turn_wait > 0)
									dmrun_interval = jps_turn_wait
									dmrun_partial = TRUE
									return MOVELOOP_NOT_READY
							if(!(flags & MOVEMENT_LOOP_IGNORE_GLIDE) || moving.glide_size <= 0)
								moving.set_glide_size(DELAY_TO_GLIDE_SIZE(delay))
							var/prev_second_dist = vlen
							if(moving.dmrun_step_pixels(step_dx, step_dy, !(flags & MOVEMENT_LOOP_NO_DIR_UPDATE)))
								if(QDELETED(src) || QDELETED(moving))
									return MOVELOOP_FAILURE
								dmrun_pixel_accum = exact_stride >= 2 ? clamp(next_accum - stride, -1, 1) : 0
								dmrun_interval = step_dt
								var/turf/cur_turf = get_turf(moving)
								if(cur_turf == second_step)
									if(length(movement_path) >= 2)
										movement_path.Cut(1, 3)
									return MOVELOOP_SUCCESS
								if(cur_turf == next_step)
									var/cleared_corner = FALSE
									if(second_step.x != next_step.x && second_step.y == next_step.y)
										cleared_corner = (abs(moving.step_y) <= 8)
									else if(second_step.y != next_step.y && second_step.x == next_step.x)
										cleared_corner = (abs(moving.step_x) <= 8)
									else
										cleared_corner = (dmrun_pixel_dist(moving, next_step) <= 10)
									if(cleared_corner)
										if(length(movement_path))
											movement_path.Cut(1, 2)
										return MOVELOOP_SUCCESS
									dmrun_partial = TRUE
									return MOVELOOP_SUCCESS
								var/new_second_dist = dmrun_pixel_dist(moving, second_step)
								if(new_second_dist < prev_second_dist)
									dmrun_partial = (moving.loc == old_loc)
									return MOVELOOP_SUCCESS
	if(moving && moving.loc == next_step && length(movement_path) >= 2)
		movement_path.Cut(1, 2)
		next_step = movement_path[1]
		prev_dist = dmrun_pixel_dist(moving, next_step)
	var/pixel_result = get_dist(moving, next_step) == 1 ? dmrun_directional_move(next_step, get_dir(moving, next_step)) : null
	if(!isnull(pixel_result))
		if(dmrun_partial)
			return pixel_result
	else
		moving.Move(next_step, get_dir(moving, next_step), FALSE, !(flags & MOVEMENT_LOOP_NO_DIR_UPDATE))
	if(QDELETED(src))
		return MOVELOOP_FAILURE

	. = (old_loc != moving?.loc) ? MOVELOOP_SUCCESS : MOVELOOP_FAILURE

	if(get_turf(moving) == next_step)
		if(length(movement_path))
			movement_path.Cut(1, 2)
	else if(moving && next_step && dmrun_pixel_dist(moving, next_step) < prev_dist)
		return MOVELOOP_SUCCESS
	else
		if(moving && moving.dmrun_last_pixel_blocker)
			var/obj/machinery/door/blocking_door
			if(istype(moving.dmrun_last_pixel_blocker, /obj/machinery/door))
				blocking_door = moving.dmrun_last_pixel_blocker
			else if(istype(moving.dmrun_last_pixel_blocker, /obj/structure/fluff/airlock_filler))
				var/obj/structure/fluff/airlock_filler/blocker_filler = moving.dmrun_last_pixel_blocker
				blocking_door = blocker_filler.filled_airlock
			if(blocking_door && blocking_door.operating && blocking_door.density)
				dmrun_interval = 2
				dmrun_partial = TRUE
				return MOVELOOP_NOT_READY
		return handle_move_attempt_failure()

/// Pixel-space distance check for move_to loops. Returns TRUE/FALSE or null when inactive.
/datum/move_loop/has_target/dist_bound/move_to/proc/dmrun_check_dist()
	if(!dmrun_cell_movement_enabled() || !moving || !target || QDELETED(target))
		return null
	if(distance <= 0)
		if(!moving.dmrun_can_pixel_move())
			return get_dist(moving, target) > 0
		return get_dist(moving, target) > 0 || dmrun_pixel_dist(moving, target) > 8
	if(distance == 1 && !isarea(target))
		return !moving.Adjacent(target)
	return dmrun_pixel_dist(moving, target) > distance * ICON_SIZE_ALL + 12

/// Executes one move_to step with sub-tile closing and pixel directional movement.
/datum/move_loop/has_target/dist_bound/move_to/proc/dmrun_move_to()
	var/atom/old_loc = moving.loc
	var/tried_pdir = NONE
	if(moving && target && !QDELETED(target) && get_dist(moving, target) <= 1)
		var/needs_pixel_close = (distance <= 0) || (distance == 1 && dmrun_pixel_dist(moving, target) > dmrun_reach_px(moving)) || (distance > 1 && dmrun_pixel_dist(moving, target) > distance * ICON_SIZE_ALL + 12)
		if(needs_pixel_close)
			var/pdir = dmrun_pixel_dir(moving, target)
			if(pdir)
				var/close_result = dmrun_close_subtile(pdir)
				if(close_result == MOVELOOP_SUCCESS || close_result == MOVELOOP_NOT_READY)
					return close_result
				if(QDELETED(src) || QDELETED(moving))
					return MOVELOOP_FAILURE
				if(close_result == MOVELOOP_FAILURE)
					tried_pdir = pdir
	var/turf/next = get_step_to(moving, target)
	if(tried_pdir && (!next || next == moving.loc || get_dir(moving, next) == tried_pdir))
		return MOVELOOP_FAILURE
	var/pixel_result = dmrun_directional_move(next, get_dir(moving, next))
	if(!isnull(pixel_result))
		return pixel_result
	moving.Move(next, get_dir(moving, next), FALSE, !(flags & MOVEMENT_LOOP_NO_DIR_UPDATE))
	return old_loc != moving?.loc ? MOVELOOP_SUCCESS : MOVELOOP_FAILURE

/// Pixel-space distance check for move_away loops. Returns TRUE/FALSE or null when inactive.
/datum/move_loop/has_target/dist_bound/move_away/proc/dmrun_check_dist()
	if(!dmrun_cell_movement_enabled() || !moving || !target || QDELETED(target))
		return null
	if(distance <= 0)
		return FALSE
	return dmrun_pixel_dist(moving, target) < distance * ICON_SIZE_ALL

/// Executes one move_away step with same-tile pixel escape and pixel directional movement.
/datum/move_loop/has_target/dist_bound/move_away/proc/dmrun_move_away()
	var/atom/old_loc = moving.loc
	var/turf/next = get_step_away(moving, target)
	if(moving && target && !QDELETED(target) && moving.loc == target.loc)
		var/toward_dir = dmrun_pixel_dir(moving, target)
		if(toward_dir)
			var/away_dir = REVERSE_DIR(toward_dir)
			var/turf/away_turf = get_step(moving, away_dir)
			var/same_tile_result = dmrun_directional_move(away_turf || moving.loc, away_dir)
			if(!isnull(same_tile_result))
				return same_tile_result
			if(away_turf)
				next = away_turf
	var/pixel_result = dmrun_directional_move(next, get_dir(moving, next))
	if(!isnull(pixel_result))
		return pixel_result
	moving.Move(next, get_dir(moving, next), FALSE, !(flags & MOVEMENT_LOOP_NO_DIR_UPDATE))
	return old_loc != moving?.loc ? MOVELOOP_SUCCESS : MOVELOOP_FAILURE

/// Executes one move_towards step with pending sub-tile turf continuation and pixel directional movement.
/datum/move_loop/has_target/move_towards/proc/dmrun_move_towards()
	var/atom/old_loc = moving.loc
	if(dmrun_pending_turf)
		if(moving && dmrun_pending_turf.z == moving.z && get_dist(moving, dmrun_pending_turf) == 1)
			moving_towards = dmrun_pending_turf
			var/pending_result = dmrun_directional_move(moving_towards, get_dir(moving, moving_towards))
			if(!isnull(pending_result))
				if(QDELETED(src))
					return MOVELOOP_FAILURE
				if((pending_result == MOVELOOP_SUCCESS || pending_result == MOVELOOP_NOT_READY) && dmrun_partial)
					return pending_result
				dmrun_pending_turf = null
				if(home && target && get_turf(moving) == get_turf(target))
					x_rate = 0
					y_rate = 0
					return
				return pending_result
			dmrun_pending_turf = null
			moving.Move(moving_towards, get_dir(moving, moving_towards), FALSE, !(flags & MOVEMENT_LOOP_NO_DIR_UPDATE))
			if(QDELETED(src))
				return MOVELOOP_FAILURE
			if(home && target && get_turf(moving) == get_turf(target))
				x_rate = 0
				y_rate = 0
				return
			return old_loc != moving?.loc ? MOVELOOP_SUCCESS : MOVELOOP_FAILURE
		dmrun_pending_turf = null
	if(x_rate)
		x_ticker = FLOOR(x_ticker + x_rate, x_rate)
	if(y_rate)
		y_ticker = FLOOR(y_ticker + y_rate, y_rate)

	var/x = moving.x
	var/y = moving.y
	var/z = moving.z

	moving_towards = locate(x + round(x_ticker) * x_sign, y + round(y_ticker) * y_sign, z)
	if(x_ticker >= 1)
		x_ticker = MODULUS(x_ticker, 1)
	if(y_ticker >= 1)
		y_ticker = MODULUS(x_ticker, 1)
	if(moving_towards && moving_towards != moving.loc && get_dist(moving, moving_towards) == 1)
		var/pixel_result = dmrun_directional_move(moving_towards, get_dir(moving, moving_towards))
		if(!isnull(pixel_result))
			if(QDELETED(src))
				return MOVELOOP_FAILURE
			if((pixel_result == MOVELOOP_SUCCESS || pixel_result == MOVELOOP_NOT_READY) && dmrun_partial)
				dmrun_pending_turf = moving_towards
				return pixel_result
			if(home && target && get_turf(moving) == get_turf(target))
				x_rate = 0
				y_rate = 0
				return
			return pixel_result
	moving.Move(moving_towards, get_dir(moving, moving_towards), FALSE, !(flags & MOVEMENT_LOOP_NO_DIR_UPDATE))

	if(home && get_turf(moving) == get_turf(target))
		x_rate = 0
		y_rate = 0
		return
	return old_loc != moving?.loc ? MOVELOOP_SUCCESS : MOVELOOP_FAILURE

/// Executes one move_rand step with active sub-tile direction persistence.
/datum/move_loop/move_rand/proc/dmrun_move_rand()
	var/failed_dir = NONE
	if(dmrun_active_dir)
		var/turf/active_dest = get_step(moving, dmrun_active_dir)
		var/active_result = dmrun_directional_move(active_dest, dmrun_active_dir)
		if(!isnull(active_result))
			if(QDELETED(src))
				return MOVELOOP_FAILURE
			if(active_result == MOVELOOP_NOT_READY)
				return MOVELOOP_NOT_READY
			if(active_result == MOVELOOP_SUCCESS)
				if(!dmrun_partial)
					dmrun_active_dir = NONE
				return MOVELOOP_SUCCESS
			failed_dir = dmrun_active_dir
			dmrun_active_dir = NONE
		else
			dmrun_active_dir = NONE
	var/list/potential_dirs = potential_directions.Copy()
	if(failed_dir)
		potential_dirs -= failed_dir
	while(potential_dirs.len)
		var/testdir = pick(potential_dirs)
		var/turf/moving_towards = get_step(moving, testdir)
		var/atom/old_loc = moving.loc
		var/pixel_result = dmrun_directional_move(moving_towards, testdir)
		if(!isnull(pixel_result))
			if(QDELETED(src))
				return MOVELOOP_FAILURE
			if(pixel_result == MOVELOOP_NOT_READY)
				dmrun_active_dir = testdir
				return MOVELOOP_NOT_READY
			if(pixel_result == MOVELOOP_SUCCESS)
				dmrun_active_dir = dmrun_partial ? testdir : NONE
				return MOVELOOP_SUCCESS
			potential_dirs -= testdir
			continue
		moving.Move(moving_towards, testdir, FALSE, !(flags & MOVEMENT_LOOP_NO_DIR_UPDATE))
		if(old_loc != moving?.loc)
			return MOVELOOP_SUCCESS
		potential_dirs -= testdir
	return MOVELOOP_FAILURE

/// Executes one move_to_rand step with active sub-tile direction persistence.
/datum/move_loop/move_to_rand/proc/dmrun_move_to_rand()
	var/atom/old_loc = moving.loc
	var/turf/failed_dest
	if(dmrun_active_dir)
		var/turf/active_dest = get_step(moving, dmrun_active_dir)
		var/active_result = dmrun_directional_move(active_dest, dmrun_active_dir)
		if(!isnull(active_result))
			if(QDELETED(src))
				return MOVELOOP_FAILURE
			if(active_result == MOVELOOP_NOT_READY)
				return MOVELOOP_NOT_READY
			if(active_result == MOVELOOP_SUCCESS)
				if(!dmrun_partial)
					dmrun_active_dir = NONE
				return MOVELOOP_SUCCESS
			failed_dest = active_dest
			dmrun_active_dir = NONE
		else
			dmrun_active_dir = NONE
	var/turf/next = get_step_rand(moving)
	if(failed_dest && next == failed_dest)
		return MOVELOOP_FAILURE
	var/testdir = get_dir(moving, next)
	var/pixel_result = dmrun_directional_move(next, testdir)
	if(!isnull(pixel_result))
		if(QDELETED(src))
			return MOVELOOP_FAILURE
		if(pixel_result == MOVELOOP_NOT_READY)
			dmrun_active_dir = testdir
			return MOVELOOP_NOT_READY
		if(pixel_result == MOVELOOP_SUCCESS)
			dmrun_active_dir = dmrun_partial ? testdir : NONE
			return MOVELOOP_SUCCESS
		dmrun_active_dir = NONE
		return MOVELOOP_FAILURE
	moving.Move(next, get_dir(moving, next), FALSE, !(flags & MOVEMENT_LOOP_NO_DIR_UPDATE))
	return old_loc != moving?.loc ? MOVELOOP_SUCCESS : MOVELOOP_FAILURE

/// Clears DMRUN velocity and pending-turf state on smooth_move Destroy().
/datum/move_loop/smooth_move/proc/dmrun_clear_state()
	dmrun_pending_turf = null
	dmrun_pending_diag = FALSE
	dmrun_vx = 0
	dmrun_vy = 0
	dmrun_rx = 0
	dmrun_ry = 0

/// Recomputes continuous 2D pixel velocity (px/ds) from the current angle and saved_delay.
/datum/move_loop/smooth_move/proc/dmrun_sync_velocity()
	var/speed = ICON_SIZE_ALL / max(saved_delay || delay || DEFAULT_INERTIA_SPEED, world.tick_lag)
	dmrun_vx = sin(angle) * speed
	dmrun_vy = cos(angle) * speed

/// Directly sets continuous 2D pixel velocity (px/ds) and updates angle/rates/delay to match.
/datum/move_loop/smooth_move/proc/dmrun_set_velocity(vx, vy)
	dmrun_vx = vx
	dmrun_vy = vy
	var/speed = sqrt(vx * vx + vy * vy)
	if(speed <= 0)
		return
	angle = delta_to_angle(vx, vy)
	x_rate = sin(angle)
	y_rate = cos(angle)
	x_sign = sign(x_rate)
	y_sign = sign(y_rate)
	x_rate = abs(x_rate)
	y_rate = abs(y_rate)
	x_ticker = 0
	y_ticker = 0
	dmrun_pending_turf = null
	dmrun_pending_diag = FALSE
	var/new_delay = clamp(ICON_SIZE_ALL / speed, world.tick_lag, 50)
	delay = new_delay
	saved_delay = new_delay

/// Resets sub-pixel remainders and resyncs continuous velocity after set_angle().
/datum/move_loop/smooth_move/proc/dmrun_on_set_angle()
	dmrun_pending_turf = null
	dmrun_pending_diag = FALSE
	dmrun_rx = 0
	dmrun_ry = 0
	dmrun_sync_velocity()

/// Executes one smooth_move step with continuous 2D zero-G pixel velocity and pending-turf fallback.
/datum/move_loop/smooth_move/proc/dmrun_smooth_move()
	var/atom/old_loc = moving.loc
	if(dmrun_cell_movement_enabled() && moving && !istype(moving, /obj/effect) && !istype(moving, /obj/projectile) && moving.dmrun_can_pixel_move())
		if(!dmrun_vx && !dmrun_vy)
			dmrun_sync_velocity()
		var/step_dt = world.tick_lag
		dmrun_rx += dmrun_vx * step_dt
		dmrun_ry += dmrun_vy * step_dt
		var/round_dx = round(dmrun_rx, 1)
		var/round_dy = round(dmrun_ry, 1)
		dmrun_rx -= round_dx
		dmrun_ry -= round_dy
		dmrun_interval = step_dt
		if(!round_dx && !round_dy)
			return MOVELOOP_SUCCESS
		var/start_px = dmrun_pixel_x(moving)
		var/start_py = dmrun_pixel_y(moving)
		var/start_z = moving.z
		moving.dmrun_step_pixels(round_dx, round_dy, FALSE)
		if(QDELETED(src) || QDELETED(moving) || !isturf(moving.loc))
			return MOVELOOP_FAILURE
		if(moving.z != start_z)
			return MOVELOOP_SUCCESS
		var/actual_dx = dmrun_pixel_x(moving) - start_px
		var/actual_dy = dmrun_pixel_y(moving) - start_py
		if(moving.dmrun_last_pixel_blocker)
			var/blocked_x = round_dx && (abs(actual_dx) < abs(round_dx) || sign(actual_dx) != sign(round_dx))
			var/blocked_y = round_dy && (abs(actual_dy) < abs(round_dy) || sign(actual_dy) != sign(round_dy))
			if(blocked_x)
				dmrun_vx = 0
				dmrun_rx = 0
			if(blocked_y)
				dmrun_vy = 0
				dmrun_ry = 0
			var/rem_speed = sqrt(dmrun_vx * dmrun_vx + dmrun_vy * dmrun_vy)
			if(rem_speed < 0.2)
				dmrun_vx = 0
				dmrun_vy = 0
				return MOVELOOP_FAILURE
			if(blocked_x || blocked_y)
				dmrun_set_velocity(dmrun_vx, dmrun_vy)
		return (actual_dx || actual_dy || (dmrun_vx || dmrun_vy)) ? MOVELOOP_SUCCESS : MOVELOOP_FAILURE
	if(dmrun_pending_turf)
		if(moving && dmrun_pending_turf.z == moving.z && get_dist(moving, dmrun_pending_turf) == 1)
			var/turf/pending_turf = dmrun_pending_turf
			var/pending_diag = dmrun_pending_diag
			var/prev_delay = delay
			delay = pending_diag ? (saved_delay * 1.4) : saved_delay
			var/pending_result = dmrun_directional_move(pending_turf, get_dir(moving, pending_turf))
			if(!isnull(pending_result))
				if(QDELETED(src))
					return MOVELOOP_FAILURE
				if(pending_result == MOVELOOP_SUCCESS)
					if(!dmrun_partial)
						dmrun_pending_turf = null
						dmrun_pending_diag = FALSE
					return MOVELOOP_SUCCESS
				delay = prev_delay
				dmrun_pending_turf = null
				dmrun_pending_diag = FALSE
				return MOVELOOP_FAILURE
			delay = prev_delay
			dmrun_pending_turf = null
			dmrun_pending_diag = FALSE
			moving.Move(pending_turf, get_dir(moving, pending_turf), FALSE, !(flags & MOVEMENT_LOOP_NO_DIR_UPDATE))
			if(QDELETED(src) || old_loc == moving?.loc)
				return MOVELOOP_FAILURE
			delay = pending_diag ? (saved_delay * 1.4) : saved_delay
			return MOVELOOP_SUCCESS
		dmrun_pending_turf = null
		dmrun_pending_diag = FALSE

	var/x_to_move = x_rate > 0 ? (1 - x_ticker) / x_rate : 2
	var/y_to_move = y_rate > 0 ? (1 - y_ticker) / y_rate : 2
	var/move_dist = min(x_to_move, y_to_move)
	x_ticker += x_rate * move_dist
	y_ticker += y_rate * move_dist

	var/move_x = (x_ticker + x_rate * 0.5) > 1
	var/move_y = (y_ticker + y_rate * 0.5) > 1
	if (move_x)
		x_ticker = 0
	if (move_y)
		y_ticker = 0

	var/turf/next_turf = locate(moving.x + (move_x ? x_sign : 0), moving.y + (move_y ? y_sign : 0), moving.z)
	if(next_turf && next_turf != moving.loc && get_dist(moving, next_turf) == 1)
		var/prev_delay = delay
		var/is_diag = (move_x && move_y)
		delay = is_diag ? (saved_delay * 1.4) : saved_delay
		var/pixel_result = dmrun_directional_move(next_turf, get_dir(moving, next_turf))
		if(!isnull(pixel_result))
			if(QDELETED(src))
				return MOVELOOP_FAILURE
			if(pixel_result == MOVELOOP_SUCCESS)
				if(dmrun_partial)
					dmrun_pending_turf = next_turf
					dmrun_pending_diag = is_diag
				return MOVELOOP_SUCCESS
			delay = prev_delay
			return MOVELOOP_FAILURE
		delay = prev_delay
	moving.Move(next_turf, get_dir(moving, next_turf), FALSE, !(flags & MOVEMENT_LOOP_NO_DIR_UPDATE))

	if (old_loc == moving?.loc)
		return MOVELOOP_FAILURE

	delay = saved_delay
	if (move_x && move_y)
		delay *= 1.4

	return MOVELOOP_SUCCESS

// ============================================================================
// 4. Tesla Energy Ball (`code/modules/power/tesla/energy_ball.dm`)
// ============================================================================

/// Dusts carbons overlapping the energy ball's visual AABB in pixel-movement mode.
/obj/energy_ball/proc/dmrun_dust_overlapping_mobs()
	if(!dmrun_cell_movement_enabled())
		return FALSE
	var/list/ball_box = dmrun_visual_box(src)
	for(var/mob/living/carbon/mob_to_dust in range(1, src))
		if(mob_to_dust.loc == loc || (ball_box && dmrun_boxes_overlap(ball_box, dmrun_body_box(mob_to_dust))))
			dust_mobs(mob_to_dust)
	return TRUE

// Priority values matching STRUCTURE..BIKE in code/modules/power/tesla/energy_ball.dm.
#define DMRUN_TESLA_STRUCTURE (1)
#define DMRUN_TESLA_BLOB (DMRUN_TESLA_STRUCTURE + 1)
#define DMRUN_TESLA_MACHINERY (DMRUN_TESLA_BLOB + 1)
#define DMRUN_TESLA_LIVING (DMRUN_TESLA_MACHINERY + 1)
#define DMRUN_TESLA_RIDE (DMRUN_TESLA_LIVING + 1)
#define DMRUN_TESLA_ROD (DMRUN_TESLA_RIDE + 1)
#define DMRUN_TESLA_COIL (DMRUN_TESLA_ROD + 1)
#define DMRUN_TESLA_BIKE (DMRUN_TESLA_COIL + 1)

/// Selects the highest-priority / pixel-closest Tesla zap target when pixel movement is enabled.
/// Returns null if pixel movement is disabled, otherwise list(closest_atom, closest_type).
/proc/dmrun_tesla_find_target(atom/source, zap_range, zap_flags, list/shocked_targets, list/things_to_shock)
	if(!dmrun_cell_movement_enabled())
		return null
	var/atom/closest_atom
	var/closest_type = 0
	var/closest_dist = INFINITY
	var/max_zap_px = (zap_range + 2) * ICON_SIZE_ALL
	for(var/atom/A as anything in typecache_filter_list(oview(zap_range + 2, source), things_to_shock))
		if(!(zap_flags & ZAP_ALLOW_DUPLICATES) && LAZYACCESS(shocked_targets, A))
			continue
		var/cand_dist = dmrun_pixel_dist(source, A)
		if(cand_dist > max_zap_px)
			continue
		var/cand_type = 0
		if(istype(A, /obj/vehicle/ridden/bicycle))
			var/obj/vehicle/ridden/bicycle/B = A
			if(!HAS_TRAIT(B, TRAIT_BEING_SHOCKED) && B.can_buckle)
				cand_type = DMRUN_TESLA_BIKE
		else if(closest_type <= DMRUN_TESLA_COIL && istype(A, /obj/machinery/power/energy_accumulator/tesla_coil))
			if(!HAS_TRAIT(A, TRAIT_BEING_SHOCKED))
				cand_type = DMRUN_TESLA_COIL
		else if(closest_type <= DMRUN_TESLA_ROD && istype(A, /obj/machinery/power/energy_accumulator/grounding_rod))
			cand_type = DMRUN_TESLA_ROD
		else if(closest_type <= DMRUN_TESLA_RIDE && istype(A, /obj/vehicle/ridden))
			var/obj/vehicle/ridden/R = A
			if(R.can_buckle && !HAS_TRAIT(R, TRAIT_BEING_SHOCKED))
				cand_type = DMRUN_TESLA_RIDE
		else if(closest_type <= DMRUN_TESLA_LIVING && isliving(A))
			var/mob/living/L = A
			if(L.stat != DEAD && !HAS_TRAIT(L, TRAIT_TESLA_SHOCKIMMUNE) && !HAS_TRAIT(L, TRAIT_BEING_SHOCKED))
				cand_type = DMRUN_TESLA_LIVING
		else if(closest_type <= DMRUN_TESLA_MACHINERY && ismachinery(A))
			if(!HAS_TRAIT(A, TRAIT_BEING_SHOCKED))
				cand_type = DMRUN_TESLA_MACHINERY
		else if(closest_type <= DMRUN_TESLA_BLOB && istype(A, /obj/structure/blob))
			if(!HAS_TRAIT(A, TRAIT_BEING_SHOCKED))
				cand_type = DMRUN_TESLA_BLOB
		else if(closest_type <= DMRUN_TESLA_STRUCTURE && isstructure(A))
			if(!HAS_TRAIT(A, TRAIT_BEING_SHOCKED))
				cand_type = DMRUN_TESLA_STRUCTURE
		if(cand_type > closest_type || (cand_type && cand_type == closest_type && cand_dist < closest_dist))
			closest_type = cand_type
			closest_atom = A
			closest_dist = cand_dist
	return list(closest_atom, closest_type)

#undef DMRUN_TESLA_BIKE
#undef DMRUN_TESLA_COIL
#undef DMRUN_TESLA_ROD
#undef DMRUN_TESLA_RIDE
#undef DMRUN_TESLA_LIVING
#undef DMRUN_TESLA_MACHINERY
#undef DMRUN_TESLA_BLOB
#undef DMRUN_TESLA_STRUCTURE

// ============================================================================
// 5. Force Move Component (`code/datums/components/force_move.dm`)
// ============================================================================

/// Starts continuous pixel sliding for /datum/component/force_move when pixel movement is enabled.
/datum/component/force_move/proc/dmrun_try_pixel_init(mob/mob_parent, atom/target, spin, slide_dx, slide_dy, is_ice, slide_tiles)
	if(!dmrun_cell_movement_enabled() || !mob_parent.dmrun_can_pixel_move())
		return FALSE
	var/ux = slide_dx
	var/uy = slide_dy
	if(!ux && !uy)
		ux = mob_parent.dmrun_active_step_dx
		uy = mob_parent.dmrun_active_step_dy
	if(!ux && !uy && target && dmrun_pixel_dist(mob_parent, target) > 0)
		ux = dmrun_pixel_dx(mob_parent, target)
		uy = dmrun_pixel_dy(mob_parent, target)
	if(!ux && !uy)
		var/ang = dir2angle(mob_parent.dir)
		ux = sin(ang)
		uy = cos(ang)
	var/ulen = sqrt(ux * ux + uy * uy)
	if(ulen <= 0)
		return FALSE
	ux /= ulen
	uy /= ulen
	var/tiles = slide_tiles > 0 ? slide_tiles : max(1, get_dist(mob_parent, target))
	var/init_speed = ICON_SIZE_ALL
	dmrun_vx = ux * init_speed
	dmrun_vy = uy * init_speed
	dmrun_rx = 0
	dmrun_ry = 0
	dmrun_rem_px = tiles * ICON_SIZE_ALL
	dmrun_slide_ice = !!is_ice
	dmrun_spin = !!spin
	dmrun_spin_accum = 0
	dmrun_pixel_active = TRUE
	RegisterSignal(mob_parent, COMSIG_MOB_CLIENT_PRE_LIVING_MOVE, PROC_REF(stop_move))
	RegisterSignal(mob_parent, COMSIG_ATOM_PRE_PRESSURE_PUSH, PROC_REF(stop_pressure))
	START_PROCESSING(SSnewtonian_movement, src)
	return TRUE

/datum/component/force_move/InheritComponent(datum/component/force_move/new_comp, i_am_original)
	if(dmrun_pixel_active && istype(new_comp) && new_comp.dmrun_pixel_active)
		dmrun_rem_px = max(dmrun_rem_px, new_comp.dmrun_rem_px)
		if(new_comp.dmrun_slide_ice)
			dmrun_slide_ice = TRUE
		if(new_comp.dmrun_spin)
			dmrun_spin = TRUE

/datum/component/force_move/Destroy(force)
	if(dmrun_pixel_active)
		STOP_PROCESSING(SSnewtonian_movement, src)
		dmrun_pixel_active = FALSE
	return ..()

/datum/component/force_move/process(seconds_per_tick)
	if(!dmrun_pixel_active || QDELETED(src) || !ismob(parent) || QDELETED(parent))
		qdel(src)
		return PROCESS_KILL
	var/mob/mob_parent = parent
	if(!isturf(mob_parent.loc) || !mob_parent.dmrun_can_pixel_move())
		qdel(src)
		return PROCESS_KILL

	var/turf/cur_turf = mob_parent.loc
	var/datum/component/slippery/turf_slip = cur_turf.GetComponent(/datum/component/slippery)
	var/on_ice = dmrun_slide_ice && turf_slip && (turf_slip.lube_flags & SLIDE_ICE)

	var/dt_ds = max(world.tick_lag, seconds_per_tick * 10)
	var/speed = sqrt(dmrun_vx * dmrun_vx + dmrun_vy * dmrun_vy)
	if(speed < 3 || (!on_ice && dmrun_rem_px <= 1))
		qdel(src)
		return PROCESS_KILL

	var/step_budget = on_ice ? (speed * dt_ds) : min(speed * dt_ds, dmrun_rem_px)
	var/scale = (speed > 0) ? (step_budget / speed) : 0
	dmrun_rx += dmrun_vx * scale
	dmrun_ry += dmrun_vy * scale
	var/step_dx = round(dmrun_rx, 1)
	var/step_dy = round(dmrun_ry, 1)
	dmrun_rx -= step_dx
	dmrun_ry -= step_dy

	if(!step_dx && !step_dy)
		if(abs(dmrun_vx) >= abs(dmrun_vy))
			step_dx = sign(dmrun_vx)
		else
			step_dy = sign(dmrun_vy)

	var/start_px = dmrun_pixel_x(mob_parent)
	var/start_py = dmrun_pixel_y(mob_parent)
	var/start_z = mob_parent.z
	mob_parent.set_glide_size(clamp(speed * world.tick_lag, MIN_GLIDE_SIZE, MAX_GLIDE_SIZE))
	mob_parent.dmrun_step_pixels(step_dx, step_dy, FALSE)

	if(QDELETED(src) || QDELETED(mob_parent) || !isturf(mob_parent.loc) || mob_parent.z != start_z)
		qdel(src)
		return PROCESS_KILL

	var/actual_dx = dmrun_pixel_x(mob_parent) - start_px
	var/actual_dy = dmrun_pixel_y(mob_parent) - start_py
	var/moved_dist = sqrt(actual_dx * actual_dx + actual_dy * actual_dy)

	if(dmrun_spin && moved_dist > 0)
		dmrun_spin_accum += moved_dist
		while(dmrun_spin_accum >= ICON_SIZE_ALL)
			dmrun_spin_accum -= ICON_SIZE_ALL
			mob_parent.spin(1, 1)

	if(!on_ice)
		dmrun_rem_px = max(0, dmrun_rem_px - moved_dist)

	if(mob_parent.dmrun_last_pixel_blocker)
		var/blocked_x = step_dx && (abs(actual_dx) < abs(step_dx) || sign(actual_dx) != sign(step_dx))
		var/blocked_y = step_dy && (abs(actual_dy) < abs(step_dy) || sign(actual_dy) != sign(step_dy))
		if(blocked_x)
			dmrun_vx = 0
			dmrun_rx = 0
		if(blocked_y)
			dmrun_vy = 0
			dmrun_ry = 0
		if((!actual_dx && !actual_dy) || sqrt(dmrun_vx * dmrun_vx + dmrun_vy * dmrun_vy) < 4)
			qdel(src)
			return PROCESS_KILL

	// Apply friction damping (near-zero friction while overlapping ice on SLIDE_ICE).
	var/friction = on_ice ? 0.99 : (dmrun_slide_ice ? 0.84 : 0.92)
	dmrun_vx *= friction
	dmrun_vy *= friction
	var/new_speed = sqrt(dmrun_vx * dmrun_vx + dmrun_vy * dmrun_vy)
	if(on_ice && new_speed > 0 && new_speed < 18)
		var/ice_boost = 18 / new_speed
		dmrun_vx *= ice_boost
		dmrun_vy *= ice_boost
	else if(!on_ice && dmrun_rem_px > 1 && new_speed > 0 && new_speed < 6)
		var/min_boost = 6 / new_speed
		dmrun_vx *= min_boost
		dmrun_vy *= min_boost

	if(!on_ice && dmrun_rem_px <= 1)
		qdel(src)
		return PROCESS_KILL

// ============================================================================
// 6. Openspace Turf (`code/game/turfs/open/openspace.dm`)
// ============================================================================

/// Computes the fraction [0..1] of AM's foot footprint box that lies over unprotected chasm/openspace turfs (or unprotected lava turfs when hazard_turf is lava).
/proc/dmrun_pit_overlap_fraction(atom/movable/AM, turf/hazard_turf = null)
	if(!AM || QDELETED(AM))
		return 1
	var/turf/T0 = get_turf(AM)
	if(!T0)
		return 1
	var/list/fbox = isliving(AM) ? dmrun_foot_box(AM) : dmrun_nav_box(AM)
	if(!fbox)
		return 1
	var/x1 = fbox[1]
	var/y1 = fbox[2]
	var/x2 = fbox[3]
	var/y2 = fbox[4]
	var/total_area = (x2 - x1) * (y2 - y1)
	if(total_area <= 0)
		return 1
	var/check_lava = islava(hazard_turf)
	var/min_tx = clamp(floor((x1 + ICON_SIZE_X * 0.5) / ICON_SIZE_X) + 1, 1, world.maxx)
	var/max_tx = clamp(floor((x2 - 0.0001 + ICON_SIZE_X * 0.5) / ICON_SIZE_X) + 1, 1, world.maxx)
	var/min_ty = clamp(floor((y1 + ICON_SIZE_Y * 0.5) / ICON_SIZE_Y) + 1, 1, world.maxy)
	var/max_ty = clamp(floor((y2 - 0.0001 + ICON_SIZE_Y * 0.5) / ICON_SIZE_Y) + 1, 1, world.maxy)
	if(min_tx == max_tx && min_ty == max_ty)
		var/turf/only_t = locate(min_tx, min_ty, T0.z)
		if(!only_t)
			return 0
		if(check_lava)
			if(islava(only_t))
				var/turf/open/lava/only_lava = only_t
				return !only_lava.is_safe()
			return 0
		if(ischasm(only_t))
			if(HAS_TRAIT(only_t, TRAIT_CHASM_STOPPED))
				return 0
			for(var/atom/thing as anything in only_t)
				if(HAS_TRAIT(thing, TRAIT_CHASM_STOPPER))
					return 0
			return 1
		if(isopenspaceturf(only_t) && only_t.zPassOut(DOWN))
			return 1
		return 0
	var/pit_area = 0
	for(var/ty in min_ty to max_ty)
		var/t_y1 = (ty - 1) * ICON_SIZE_Y - ICON_SIZE_Y * 0.5
		var/oy = min(y2, t_y1 + ICON_SIZE_Y) - max(y1, t_y1)
		if(oy <= 0)
			continue
		for(var/tx in min_tx to max_tx)
			var/t_x1 = (tx - 1) * ICON_SIZE_X - ICON_SIZE_X * 0.5
			var/ox = min(x2, t_x1 + ICON_SIZE_X) - max(x1, t_x1)
			if(ox <= 0)
				continue
			var/turf/T = locate(tx, ty, T0.z)
			if(!T)
				continue
			var/is_pit = FALSE
			if(check_lava)
				if(islava(T))
					var/turf/open/lava/L_turf = T
					if(!L_turf.is_safe())
						is_pit = TRUE
			else if(ischasm(T) && !HAS_TRAIT(T, TRAIT_CHASM_STOPPED))
				is_pit = TRUE
				for(var/atom/thing as anything in T)
					if(HAS_TRAIT(thing, TRAIT_CHASM_STOPPER))
						is_pit = FALSE
						break
			else if(isopenspaceturf(T) && T.zPassOut(DOWN))
				is_pit = TRUE
			if(is_pit)
				pit_area += ox * oy
	return pit_area / total_area

/turf/open/openspace/Exited(atom/movable/gone, direction)
	. = ..()
	UnregisterSignal(gone, COMSIG_DMRUN_PIXEL_STEP)

/turf/open/openspace/proc/dmrun_on_pixel_step(atom/movable/mover, old_sx, old_sy, new_sx, new_sy)
	SIGNAL_HANDLER
	if(QDELETED(mover) || mover.loc != src)
		UnregisterSignal(mover, COMSIG_DMRUN_PIXEL_STEP)
		return
	if(dmrun_pit_overlap_fraction(mover) > 0.65)
		UnregisterSignal(mover, COMSIG_DMRUN_PIXEL_STEP)
		INVOKE_ASYNC(src, PROC_REF(zfall_if_on_turf), mover)

/turf/open/openspace/zFall(atom/movable/falling, levels = 1, force = FALSE, falling_from_move = FALSE)
	var/atom/movable/actual_falling = falling
	if(isliving(falling))
		var/mob/living/falling_living = falling
		if(falling_living.buckled)
			actual_falling = falling_living.buckled
	if(!force && dmrun_cell_movement_enabled() && actual_falling && dmrun_pit_overlap_fraction(actual_falling) <= 0.65)
		actual_falling.set_currently_z_moving(FALSE, TRUE)
		RegisterSignal(actual_falling, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_on_pixel_step), override = TRUE)
		return FALSE
	var/saved_sx = actual_falling ? actual_falling.step_x : 0
	var/saved_sy = actual_falling ? actual_falling.step_y : 0
	. = ..()
	if(. && dmrun_cell_movement_enabled() && (saved_sx || saved_sy) && !QDELETED(actual_falling) && isturf(actual_falling.loc) && actual_falling.loc != src && !actual_falling.anchored)
		var/turf/below_turf = actual_falling.loc
		var/obj/structure/stairs/landed_stairs = locate(/obj/structure/stairs) in below_turf
		if(landed_stairs)
			if(landed_stairs.dir & (NORTH | SOUTH))
				saved_sy = 0
			else if(landed_stairs.dir & (EAST | WEST))
				saved_sx = 0
		if(saved_sx || saved_sy)
			var/bx = (below_turf.x - 1) * ICON_SIZE_X + saved_sx
			var/by = (below_turf.y - 1) * ICON_SIZE_Y + saved_sy
			var/list/dest_box = dmrun_nav_box(actual_falling, bx, by)
			if(dest_box)
				var/clear = TRUE
				var/list/near_turfs = block(
					max(1, below_turf.x - 1), max(1, below_turf.y - 1), below_turf.z,
					min(world.maxx, below_turf.x + 1), min(world.maxy, below_turf.y + 1), below_turf.z,
				)
				for(var/turf/NT as anything in near_turfs)
					if(NT != below_turf && NT.density)
						var/ncx = (NT.x - 1) * ICON_SIZE_X
						var/ncy = (NT.y - 1) * ICON_SIZE_Y
						if(dmrun_boxes_overlap(dest_box, list(ncx - 16, ncy - 16, ncx + 16, ncy + 16)))
							clear = FALSE
							break
					for(var/atom/movable/obs as anything in NT.contents)
						if(obs == actual_falling || !obs.density || (actual_falling.buckled_mobs && (obs in actual_falling.buckled_mobs)))
							continue
						if(dmrun_box_hits_atom(dest_box, obs))
							clear = FALSE
							break
					if(!clear)
						break
				if(clear)
					dmrun_set_cell_step(actual_falling, saved_sx, saved_sy)
					actual_falling.dmrun_sync_attachments()

// ============================================================================
// 7. Hot-Reload Lifecycle Hook (DMRun Engine Layer 1)
// ============================================================================

/// Extracts `<X>` from a `/datum/controller/global_vars/[proc/]InitGlobal<X>` path string,
/// returning null for non-matching paths, subtypes, or empty suffixes.
/proc/dmrun_extract_global_init_var_from_proc(proc_path)
	if(!istext(proc_path))
		return null
	var/prefix = "/datum/controller/global_vars/"
	var/prefix_len = length(prefix)
	if(copytext(proc_path, 1, prefix_len + 1) != prefix)
		return null
	var/rest = copytext(proc_path, prefix_len + 1)
	if(copytext(rest, 1, 6) == "proc/")
		rest = copytext(rest, 6)
	if(findtext(rest, "/"))
		return null
	if(copytext(rest, 1, 11) != "InitGlobal")
		return null
	var/var_name = copytext(rest, 11)
	if(!length(var_name))
		return null
	return var_name

/// Extracts `<X>` from a `/datum/controller/global_vars/var/[global/.../]<X>` path string,
/// returning null for non-matching paths or empty suffixes.
/proc/dmrun_extract_global_var_name(var_path)
	if(!istext(var_path))
		return null
	var/prefix = "/datum/controller/global_vars/var/"
	var/prefix_len = length(prefix)
	if(copytext(var_path, 1, prefix_len + 1) != prefix)
		return null
	var/rest = copytext(var_path, prefix_len + 1)
	var/last_slash = findlasttext(rest, "/")
	if(last_slash)
		rest = copytext(rest, last_slash + 1)
	if(!length(rest))
		return null
	return rest

/// Post-hot-reload lifecycle hook called by DMRun after a hot-reload batch commits.
/// Runs `InitGlobal*()` initializers for newly added `/datum/controller/global_vars` (`GLOB`)
/// variables without re-initializing existing globals, logs a concise summary, and returns
/// the list of initialized global variable names.
/world/proc/dmrun_on_hot_reload(list/info)
	var/list/initialized = list()
	if(!GLOB)
		return initialized
#ifndef UNIT_TESTS
	if(lang_runtime_is_ready())
		INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(lang_hot_reload_catalogs))
#endif
	if(!islist(GLOB.gvars_datum_init_order))
		GLOB.gvars_datum_init_order = list()
	if(!islist(GLOB.gvars_datum_protected_varlist))
		GLOB.gvars_datum_protected_varlist = list()
		GLOB.gvars_datum_protected_varlist[NAMEOF(GLOB, gvars_datum_protected_varlist)] = TRUE

	var/list/new_procs = islist(info) ? info["new_procs"] : null
	var/list/new_vars = islist(info) ? info["new_vars"] : null
	var/list/reloaded_procs = islist(info) ? info["reloaded_procs"] : null
	var/has_info_lists = islist(new_procs) || islist(new_vars) || islist(reloaded_procs)

	// Map of var_name -> require_null_check.
	// FALSE for newly added procs/vars; TRUE for reloaded procs or fallback GLOB.vars scans.
	var/list/candidates = list()
	if(has_info_lists)
		if(islist(new_procs))
			for(var/proc_path in new_procs)
				var/var_name = dmrun_extract_global_init_var_from_proc(proc_path)
				if(var_name)
					candidates[var_name] = FALSE
		if(islist(new_vars))
			for(var/var_path in new_vars)
				var/var_name = dmrun_extract_global_var_name(var_path)
				if(var_name && isnull(candidates[var_name]))
					candidates[var_name] = FALSE
		if(islist(reloaded_procs))
			for(var/proc_path in reloaded_procs)
				var/var_name = dmrun_extract_global_init_var_from_proc(proc_path)
				if(var_name && isnull(candidates[var_name]))
					candidates[var_name] = TRUE
		if(!length(candidates))
			return initialized

	var/list/already_initialized = list()
	for(var/existing_name in GLOB.gvars_datum_init_order)
		already_initialized[existing_name] = TRUE

	var/list/in_built = list("vars" = TRUE)
	in_built[NAMEOF(GLOB, gvars_datum_protected_varlist)] = TRUE
	in_built[NAMEOF(GLOB, gvars_datum_in_built_vars)] = TRUE
	in_built[NAMEOF(GLOB, gvars_datum_init_order)] = TRUE
	if(islist(GLOB.gvars_datum_in_built_vars))
		for(var/built_name in GLOB.gvars_datum_in_built_vars)
			in_built[built_name] = TRUE

	var/list/glob_vars = GLOB.vars
	var/list/glob_var_lookup = null
	if(!has_info_lists)
		for(var/var_name in glob_vars)
			if(in_built[var_name] || already_initialized[var_name])
				continue
			if(!isnull(glob_vars[var_name]))
				continue
			candidates[var_name] = TRUE
	else if(length(candidates) > 8)
		glob_var_lookup = list()
		for(var/gv_name in glob_vars)
			glob_var_lookup[gv_name] = TRUE

	for(var/var_name in candidates)
		if(!istext(var_name) || !length(var_name))
			continue
		if(in_built[var_name] || already_initialized[var_name])
			continue
		var/require_null = candidates[var_name]
		var/has_var = !has_info_lists ? TRUE : (glob_var_lookup ? !!glob_var_lookup[var_name] : (var_name in glob_vars))
		if(require_null)
			if(!has_var || !isnull(glob_vars[var_name]))
				continue
		var/proc_name = "InitGlobal[var_name]"
		if(!hascall(GLOB, proc_name))
			continue
		var/prev_init_len = length(GLOB.gvars_datum_init_order)
		var/was_protected = GLOB.gvars_datum_protected_varlist[var_name]
		var/prev_val = has_var ? glob_vars[var_name] : null
		var/start_tick = world.time
		call(GLOB, proc_name)()
		var/end_tick = world.time
		if(end_tick - start_tick)
			warning("Hot-reloaded global [var_name] slept during initialization!")
		var/new_init_len = length(GLOB.gvars_datum_init_order)
		var/did_manage = (new_init_len > prev_init_len)
		if(did_manage)
			for(var/idx in (prev_init_len + 1) to new_init_len)
				var/added_name = GLOB.gvars_datum_init_order[idx]
				if(istext(added_name))
					already_initialized[added_name] = TRUE
		var/did_protect = (!was_protected && GLOB.gvars_datum_protected_varlist[var_name])
		var/did_change_val = has_var && (glob_vars[var_name] != prev_val)
		if(did_manage || did_protect || did_change_val)
			initialized += var_name
			already_initialized[var_name] = TRUE

	if(length(initialized))
		var/preview = length(initialized) <= 20 ? initialized.Join(", ") : "[initialized.Copy(1, 21).Join(", ")] (+[length(initialized) - 20] more)"
		log_world("DMRUN hot-reload: initialized [length(initialized)] GLOB var(s): [preview]")
	return initialized

// ============================================================================
// 8. Context Menu Display-Name Localization Hook (DMRun Engine Layer 1)
// ============================================================================

/// Optional low-frequency hook invoked by DMRun's right-click context menu for
/// atoms whose runtime `name` differs from `initial(name)` (or lacks a static
/// `i18n/<locale>.json` entry), reusing `modular_zh`'s dynamic localization.
/world/proc/dmrun_localize_display_name(atom/target, current_name, locale)
	if(!GLOB || !lang_runtime_is_ready())
		return null
	if(!istype(target) || !istext(current_name) || !length(current_name))
		return null
	if(!istext(locale) || locale == DEFAULT_UI_LOCALE || locale != GLOB.i18n_server_locale)
		return null
	return target.lang_localize_name_for_display(current_name)

#if defined(UNIT_TESTS) || defined(SPACEMAN_DMM)
GLOBAL_VAR_INIT(dmrun_hot_reload_test_var, "hot_reloaded_value")
GLOBAL_PROTECT(dmrun_hot_reload_test_var)
GLOBAL_LIST_INIT(dmrun_hot_reload_test_list, list("alpha" = 1, "beta" = 2))
GLOBAL_VAR(dmrun_hot_reload_test_unmanaged)

/datum/unit_test/dmrun_hot_reload_globals

/datum/unit_test/dmrun_hot_reload_globals/proc/run_cases(list/orig_init_order)
	// Case 1: Path extraction helpers handle valid, qualified, and invalid inputs.
	if(dmrun_extract_global_init_var_from_proc("/datum/controller/global_vars/proc/InitGlobalfoo") != "foo")
		return "Failed to extract var name from /proc/InitGlobalfoo"
	if(dmrun_extract_global_init_var_from_proc("/datum/controller/global_vars/InitGlobalfoo_bar") != "foo_bar")
		return "Failed to extract var name from /InitGlobalfoo_bar"
	if(!isnull(dmrun_extract_global_init_var_from_proc("/datum/controller/global_vars/proc/Initialize")))
		return "Should reject non-InitGlobal proc Initialize"
	if(!isnull(dmrun_extract_global_init_var_from_proc("/datum/controller/global_vars/proc/InitGlobal")))
		return "Should reject empty InitGlobal suffix"
	if(!isnull(dmrun_extract_global_init_var_from_proc("/datum/controller/global_vars/sub/proc/InitGlobalfoo")))
		return "Should reject global_vars subtype proc path"
	if(!isnull(dmrun_extract_global_init_var_from_proc("/mob/living/proc/InitGlobalfoo")))
		return "Should reject non-global_vars proc path"
	if(dmrun_extract_global_var_name("/datum/controller/global_vars/var/foo") != "foo")
		return "Failed to extract var name from /var/foo"
	if(dmrun_extract_global_var_name("/datum/controller/global_vars/var/global/list/foo") != "foo")
		return "Failed to extract var name from qualified /var/global/list/foo"
	if(!isnull(dmrun_extract_global_var_name("/mob/living/var/foo")))
		return "Should reject non-global_vars var path"

	// Case 2: Newly hot-reloaded managed global (with GLOBAL_PROTECT) via new_procs + new_vars.
	GLOB.gvars_datum_init_order -= "dmrun_hot_reload_test_var"
	GLOB.dmrun_hot_reload_test_var = null
	GLOB.gvars_datum_protected_varlist -= "dmrun_hot_reload_test_var"
	var/list/res = world.dmrun_on_hot_reload(list(
		"structural_reload" = TRUE,
		"changed_files" = list("modular_dmrun/code/hooks_core.dm"),
		"new_vars" = list("/datum/controller/global_vars/var/dmrun_hot_reload_test_var"),
		"new_procs" = list("/datum/controller/global_vars/proc/InitGlobaldmrun_hot_reload_test_var"),
		"reloaded_procs" = list("/datum/controller/global_vars/InitGlobaldmrun_hot_reload_test_var"),
	))
	if(length(res) != 1 || res[1] != "dmrun_hot_reload_test_var")
		return "Case 2: expected list('dmrun_hot_reload_test_var'), got [json_encode(res)]"
	if(GLOB.dmrun_hot_reload_test_var != "hot_reloaded_value")
		return "Case 2: expected GLOB.dmrun_hot_reload_test_var to be initialized, got [GLOB.dmrun_hot_reload_test_var]"
	if(!("dmrun_hot_reload_test_var" in GLOB.gvars_datum_init_order))
		return "Case 2: expected dmrun_hot_reload_test_var to be appended to gvars_datum_init_order"
#ifndef TESTING
	if(!GLOB.gvars_datum_protected_varlist["dmrun_hot_reload_test_var"])
		return "Case 2: expected GLOBAL_PROTECT override to mark dmrun_hot_reload_test_var protected"
#endif

	// Case 3: Idempotency — already-initialized globals must NOT be re-run (even when mutated or set to null).
	GLOB.dmrun_hot_reload_test_var = "live_runtime_state"
	res = world.dmrun_on_hot_reload(list(
		"structural_reload" = TRUE,
		"new_vars" = list("/datum/controller/global_vars/var/dmrun_hot_reload_test_var"),
		"new_procs" = list("/datum/controller/global_vars/proc/InitGlobaldmrun_hot_reload_test_var"),
		"reloaded_procs" = list("/datum/controller/global_vars/InitGlobaldmrun_hot_reload_test_var"),
	))
	if(length(res) != 0 || GLOB.dmrun_hot_reload_test_var != "live_runtime_state")
		return "Case 3a: already-initialized global must not be overwritten"
	GLOB.dmrun_hot_reload_test_var = null
	res = world.dmrun_on_hot_reload(null)
	if(length(res) != 0 || !isnull(GLOB.dmrun_hot_reload_test_var))
		return "Case 3b: already-initialized global set to null at runtime must not be re-initialized by fallback scan"

	// Case 4: reloaded_procs-only format initializes null uninitialized managed list global.
	GLOB.gvars_datum_init_order -= "dmrun_hot_reload_test_list"
	GLOB.dmrun_hot_reload_test_list = null
	res = world.dmrun_on_hot_reload(list(
		"structural_reload" = TRUE,
		"new_vars" = list(),
		"new_procs" = list(),
		"reloaded_procs" = list("/datum/controller/global_vars/InitGlobaldmrun_hot_reload_test_list"),
	))
	if(length(res) != 1 || res[1] != "dmrun_hot_reload_test_list")
		return "Case 4: expected dmrun_hot_reload_test_list to initialize via reloaded_procs, got [json_encode(res)]"
	if(!islist(GLOB.dmrun_hot_reload_test_list) || GLOB.dmrun_hot_reload_test_list["alpha"] != 1 || GLOB.dmrun_hot_reload_test_list["beta"] != 2)
		return "Case 4: GLOB.dmrun_hot_reload_test_list contents did not match initializer"

	// Case 5: reloaded_procs must NOT overwrite a non-null global missing from gvars_datum_init_order.
	GLOB.gvars_datum_init_order -= "dmrun_hot_reload_test_var"
	GLOB.dmrun_hot_reload_test_var = "preexisting_non_null"
	res = world.dmrun_on_hot_reload(list(
		"structural_reload" = FALSE,
		"new_vars" = list(),
		"new_procs" = list(),
		"reloaded_procs" = list("/datum/controller/global_vars/InitGlobaldmrun_hot_reload_test_var"),
	))
	if(length(res) != 0 || GLOB.dmrun_hot_reload_test_var != "preexisting_non_null")
		return "Case 5: reloaded_procs must not clobber a non-null global"

	// Case 6: new_vars-only format discovers InitGlobal* via hascall().
	GLOB.dmrun_hot_reload_test_var = null
	res = world.dmrun_on_hot_reload(list(
		"structural_reload" = TRUE,
		"new_vars" = list("/datum/controller/global_vars/var/global/dmrun_hot_reload_test_var"),
		"new_procs" = list(),
		"reloaded_procs" = list(),
	))
	if(length(res) != 1 || res[1] != "dmrun_hot_reload_test_var" || GLOB.dmrun_hot_reload_test_var != "hot_reloaded_value")
		return "Case 6: expected new_vars-only info to initialize dmrun_hot_reload_test_var"

	// Case 7: null info fallback scan discovers uninitialized managed global and skips unmanaged null globals.
	GLOB.gvars_datum_init_order -= "dmrun_hot_reload_test_var"
	GLOB.dmrun_hot_reload_test_var = null
	GLOB.dmrun_hot_reload_test_unmanaged = null
	res = world.dmrun_on_hot_reload(null)
	if(!("dmrun_hot_reload_test_var" in res) || ("dmrun_hot_reload_test_unmanaged" in res))
		return "Case 7: fallback scan should initialize managed global and ignore unmanaged no-op global, got [json_encode(res)]"
	if(GLOB.dmrun_hot_reload_test_var != "hot_reloaded_value" || !isnull(GLOB.dmrun_hot_reload_test_unmanaged))
		return "Case 7: unexpected values after fallback scan"
	res = world.dmrun_on_hot_reload(null)
	if(length(res) != 0)
		return "Case 7b: second fallback scan should initialize 0 globals, got [json_encode(res)]"

	// Case 8: Non-global reload and bogus/nonexistent proc/var paths are safely ignored.
	res = world.dmrun_on_hot_reload(list(
		"structural_reload" = FALSE,
		"new_vars" = list("/datum/controller/global_vars/var/dmrun_nonexistent_global_xyz"),
		"new_procs" = list("/datum/controller/global_vars/proc/InitGlobaldmrun_nonexistent_global_xyz", "/mob/living/proc/Life"),
		"reloaded_procs" = list("/datum/controller/global_vars/InitGlobaldmrun_nonexistent_global_xyz", "/datum/controller/global_vars/Initialize"),
	))
	if(length(res) != 0)
		return "Case 8: nonexistent/non-global paths should initialize 0 globals, got [json_encode(res)]"

	// Case 9: Recovers cleanly if gvars_datum_init_order is null.
	GLOB.gvars_datum_init_order = null
	GLOB.dmrun_hot_reload_test_var = null
	res = world.dmrun_on_hot_reload(list(
		"new_procs" = list("/datum/controller/global_vars/proc/InitGlobaldmrun_hot_reload_test_var"),
	))
	if(!islist(GLOB.gvars_datum_init_order) || length(res) != 1 || res[1] != "dmrun_hot_reload_test_var" || GLOB.dmrun_hot_reload_test_var != "hot_reloaded_value")
		return "Case 9: expected null gvars_datum_init_order guard to recover and initialize dmrun_hot_reload_test_var"
	GLOB.gvars_datum_init_order = orig_init_order.Copy()

	return null

/datum/unit_test/dmrun_hot_reload_globals/Run()
	var/orig_var = GLOB.dmrun_hot_reload_test_var
	var/orig_list = GLOB.dmrun_hot_reload_test_list
	var/orig_unmanaged = GLOB.dmrun_hot_reload_test_unmanaged
	var/list/orig_init_order = islist(GLOB.gvars_datum_init_order) ? GLOB.gvars_datum_init_order.Copy() : list()
	var/orig_protected = islist(GLOB.gvars_datum_protected_varlist) ? GLOB.gvars_datum_protected_varlist["dmrun_hot_reload_test_var"] : null

	var/err = run_cases(orig_init_order)

	GLOB.dmrun_hot_reload_test_var = orig_var
	GLOB.dmrun_hot_reload_test_list = orig_list
	GLOB.dmrun_hot_reload_test_unmanaged = orig_unmanaged
	GLOB.gvars_datum_init_order = orig_init_order
	if(islist(GLOB.gvars_datum_protected_varlist))
		if(orig_protected)
			GLOB.gvars_datum_protected_varlist["dmrun_hot_reload_test_var"] = orig_protected
		else
			GLOB.gvars_datum_protected_varlist -= "dmrun_hot_reload_test_var"

	if(err)
		Fail(err, __FILE__, __LINE__)
#endif

#endif
