// Modular DMRun pixel-movement hooks for vehicles, mecha, golfcarts, and vehicle riding.
#ifdef DMRUN

// ============================================================================
// code/modules/vehicles/_vehicle.dm
// ============================================================================

/obj/vehicle
	/// Instantaneous vehicle travel speed in pixels per second (px/s), updated on pixel/grid moves.
	var/tmp/dmrun_speed_px = 0
	/// Last movement travel angle in BYOND degrees (0 = N, 90 = E, 180 = S, 270 = W).
	var/tmp/dmrun_move_angle = 0
	/// Previous tracked absolute pixel position and timestamp for computing speed & travel angle.
	var/tmp/dmrun_last_px = null
	var/tmp/dmrun_last_py = null
	var/tmp/dmrun_last_z = null
	var/tmp/dmrun_last_move_time = 0

/obj/vehicle/proc/dmrun_trailer_pixel_synced()
	return dmrun_cell_movement_enabled() && dmrun_pixel_step_verified && trailer.dmrun_can_pixel_move() && trailer.z == z && dmrun_pixel_dist(src, trailer) <= ICON_SIZE_ALL * 2.5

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


// ============================================================================
// code/modules/vehicles/cars/golfcart/golfcart.dm
// ============================================================================

/obj/vehicle/ridden/golfcart
	/// Per-victim cooldown timestamps (REF -> next world.time) for pixel-overlap roadkill checks.
	var/tmp/list/dmrun_roadkill_cd

/obj/vehicle/ridden/golfcart/proc/dmrun_bump_throw(mob/living/mob)
	if(dmrun_cell_movement_enabled())
		var/throw_ang = dmrun_speed_px > 0 ? dmrun_move_angle : ((dmrun_pixel_dist(src, mob) > 0) ? dmrun_pixel_angle(src, mob) : dir2angle(dir))
		dmrun_throw_along_vector(mob, sin(throw_ang), cos(throw_ang), 2, 3)
	else
		mob.throw_at(get_edge_target_turf(mob, dir), 2, 3)

/obj/vehicle/ridden/golfcart/proc/dmrun_is_reversing(atom/newloc, direct)
	if(dmrun_cell_movement_enabled() && child && isturf(child.loc) && isturf(loc))
		var/ddx = !!(direct & EAST) - !!(direct & WEST)
		var/ddy = !!(direct & NORTH) - !!(direct & SOUTH)
		return (ddx * dmrun_pixel_dx(src, child) + ddy * dmrun_pixel_dy(src, child)) > 0
	return get_turf(child) == newloc

/obj/vehicle/ridden/golfcart/proc/dmrun_is_turn_blocked(atom/behind)
	if(dmrun_cell_movement_enabled())
		var/turf/behind_turf = isturf(behind) ? behind : null
		return isnull(dmrun_clamp_child_step(behind_turf, step_x, step_y))
	return !behind.Enter(child, child.loc)

/obj/vehicle/ridden/golfcart/proc/dmrun_check_roadkill()
	SIGNAL_HANDLER
	if(!is_hotrod() || !dmrun_cell_movement_enabled() || !isturf(loc))
		return
	var/list/cart_box = dmrun_pixel_box(src)
	if(!cart_box)
		return
	for(var/mob/living/victim in range(1, loc))
		if(QDELETED(victim) || (victim in buckled_mobs) || (child && (victim in child.buckled_mobs)))
			continue
		var/key = REF(victim)
		if(LAZYACCESS(dmrun_roadkill_cd, key) > world.time)
			continue
		if(!dmrun_boxes_overlap(cart_box, dmrun_body_box(victim)))
			continue
		LAZYSET(dmrun_roadkill_cd, key, world.time + 1 SECONDS)
		run_over(victim)

/// Side-effect-free pixel-box clearance check for the golfcart rear bed at (target_turf, cand_sx, cand_sy).
/obj/vehicle/ridden/golfcart/proc/dmrun_child_pos_clear(turf/target_turf, cand_sx = 0, cand_sy = 0)
	if(!isturf(target_turf) || !child || QDELETED(child) || target_turf.density)
		return FALSE
	if(!target_turf.CanPass(child, get_dir(target_turf, child.loc || loc)))
		return FALSE
	var/cx = (target_turf.x - 1) * ICON_SIZE_X + cand_sx
	var/cy = (target_turf.y - 1) * ICON_SIZE_Y + cand_sy
	var/list/cbox = isturf(child.loc) ? dmrun_composite_nav_box(child, cx, cy) : dmrun_nav_box(child, cx, cy)
	if(!cbox)
		return TRUE
	var/list/near_turfs = block(
		max(1, target_turf.x - 1), max(1, target_turf.y - 1), target_turf.z,
		min(world.maxx, target_turf.x + 1), min(world.maxy, target_turf.y + 1), target_turf.z,
	)
	for(var/turf/NT as anything in near_turfs)
		if(NT != target_turf && NT.density)
			var/ncx = (NT.x - 1) * ICON_SIZE_X
			var/ncy = (NT.y - 1) * ICON_SIZE_Y
			if(dmrun_boxes_overlap(cbox, list(ncx - 16, ncy - 16, ncx + 16, ncy + 16)) && !NT.CanPass(child, get_dir(NT, target_turf)))
				return FALSE
		for(var/atom/movable/obs as anything in NT.contents)
			if(obs == child || obs == src || QDELETED(obs))
				continue
			if((buckled_mobs && (obs in buckled_mobs)) || (child.buckled_mobs && (obs in child.buckled_mobs)))
				continue
			if(!obs.density && !(obs.flags_1 & ON_BORDER_1) && !dmrun_is_nondense_blocker(obs))
				continue
			var/obs_border = dmrun_is_directional_border(obs)
			var/obs_dir = obs_border ? obs.dir : get_dir(obs, child)
			if(obs.CanPass(child, obs_dir))
				continue
			if(dmrun_box_hits_atom(cbox, obs))
				return FALSE
	return TRUE

/// Returns a clamped list(safe_sx, safe_sy) for child on behind without clipping adjacent walls/blockers, or null if behind is blocked.
/obj/vehicle/ridden/golfcart/proc/dmrun_clamp_child_step(turf/behind, want_sx, want_sy)
	if(!isturf(behind) || !child || QDELETED(child) || behind.density)
		return null
	if(dmrun_child_pos_clear(behind, want_sx, want_sy))
		return list(want_sx, want_sy)
	if(!dmrun_child_pos_clear(behind, 0, 0))
		return null
	var/cx0 = (behind.x - 1) * ICON_SIZE_X
	var/cy0 = (behind.y - 1) * ICON_SIZE_Y
	var/list/cbox0 = isturf(child.loc) ? dmrun_composite_nav_box(child, cx0, cy0) : dmrun_nav_box(child, cx0, cy0)
	var/x_left = cbox0 ? max(0, cx0 - cbox0[1]) : dmrun_base_half(child)
	var/x_right = cbox0 ? max(0, cbox0[3] - cx0) : dmrun_base_half(child)
	var/y_bot = cbox0 ? max(0, cy0 - cbox0[2]) : dmrun_base_half(child)
	var/y_top = cbox0 ? max(0, cbox0[4] - cy0) : dmrun_base_half(child)
	var/min_sx = -(ICON_SIZE_X * 0.5)
	var/max_sx = ICON_SIZE_X * 0.5 - 1
	var/min_sy = -(ICON_SIZE_Y * 0.5)
	var/max_sy = ICON_SIZE_Y * 0.5 - 1
	var/list/near_turfs = block(
		max(1, behind.x - 1), max(1, behind.y - 1), behind.z,
		min(world.maxx, behind.x + 1), min(world.maxy, behind.y + 1), behind.z,
	)
	for(var/turf/NT as anything in near_turfs)
		if(NT != behind && NT.density && !NT.CanPass(child, get_dir(NT, behind)))
			var/tx1 = (NT.x - 1) * ICON_SIZE_X - 16
			var/ty1 = (NT.y - 1) * ICON_SIZE_Y - 16
			var/tx2 = tx1 + ICON_SIZE_X
			var/ty2 = ty1 + ICON_SIZE_Y
			if(cy0 - y_bot < ty2 && cy0 + y_top > ty1)
				if(tx1 >= cx0)
					max_sx = min(max_sx, max(0, floor(tx1 - cx0 - x_right)))
				else if(tx2 <= cx0)
					min_sx = max(min_sx, -max(0, floor(cx0 - tx2 - x_left)))
			if(cx0 - x_left < tx2 && cx0 + x_right > tx1)
				if(ty1 >= cy0)
					max_sy = min(max_sy, max(0, floor(ty1 - cy0 - y_top)))
				else if(ty2 <= cy0)
					min_sy = max(min_sy, -max(0, floor(cy0 - ty2 - y_bot)))
		for(var/atom/movable/obs as anything in NT.contents)
			if(obs == child || obs == src || QDELETED(obs))
				continue
			if((buckled_mobs && (obs in buckled_mobs)) || (child.buckled_mobs && (obs in child.buckled_mobs)))
				continue
			if(!obs.density && !(obs.flags_1 & ON_BORDER_1) && !dmrun_is_nondense_blocker(obs))
				continue
			var/obs_border = dmrun_is_directional_border(obs)
			var/obs_dir = obs_border ? obs.dir : get_dir(obs, child)
			if(obs.CanPass(child, obs_dir))
				continue
			var/list/oboxes = dmrun_pixel_boxes(obs)
			if(!oboxes)
				continue
			for(var/list/obox as anything in oboxes)
				if(cy0 - y_bot < obox[4] && cy0 + y_top > obox[2])
					if(obox[1] >= cx0)
						max_sx = min(max_sx, max(0, floor(obox[1] - cx0 - x_right)))
					else if(obox[3] <= cx0)
						min_sx = max(min_sx, -max(0, floor(cx0 - obox[3] - x_left)))
				if(cx0 - x_left < obox[3] && cx0 + x_right > obox[1])
					if(obox[2] >= cy0)
						max_sy = min(max_sy, max(0, floor(obox[2] - cy0 - y_top)))
					else if(obox[4] <= cy0)
						min_sy = max(min_sy, -max(0, floor(cy0 - obox[4] - y_bot)))
	var/safe_sx = clamp(want_sx, min_sx, max_sx)
	var/safe_sy = clamp(want_sy, min_sy, max_sy)
	if(dmrun_child_pos_clear(behind, safe_sx, safe_sy))
		return list(safe_sx, safe_sy)
	if(safe_sx && dmrun_child_pos_clear(behind, safe_sx, 0))
		return list(safe_sx, 0)
	if(safe_sy && dmrun_child_pos_clear(behind, 0, safe_sy))
		return list(0, safe_sy)
	return list(0, 0)

/obj/vehicle/ridden/golfcart/dmrun_face_step(direction)
	if(child && isturf(loc) && isturf(child.loc))
		var/ddx = !!(direction & EAST) - !!(direction & WEST)
		var/ddy = !!(direction & NORTH) - !!(direction & SOUTH)
		if(ddx * dmrun_pixel_dx(src, child) + ddy * dmrun_pixel_dy(src, child) > 0)
			direction = turn(direction, 180)
	var/old_dir = dir
	. = ..(direction)
	if(dir != old_dir)
		var/turf/behind = get_step(loc, turn(dir, 180))
		var/list/safe_step = (behind && behind != get_turf(src)) ? dmrun_clamp_child_step(behind, step_x, step_y) : null
		if(!behind || (!safe_step && behind != get_turf(src)))
			setDir(old_dir)
		else
			if(safe_step && (safe_step[1] != step_x || safe_step[2] != step_y))
				dmrun_set_cell_step(src, safe_step[1], safe_step[2])
				for(var/mob/driver as anything in buckled_mobs)
					if(driver.loc == loc)
						dmrun_set_cell_step(driver, safe_step[1], safe_step[2])
			update_appearance(UPDATE_ICON)

/obj/vehicle/ridden/golfcart/dmrun_sync_attachments()
	. = ..()
	if(!dmrun_cell_movement_enabled() || !child || QDELETED(child) || !isturf(loc))
		return
	var/turf/behind = get_step(loc, turn(dir, 180))
	if(!behind)
		return
	child.set_glide_size(glide_size)
	if(child.dir != dir)
		child.setDir(dir)
	if(child.loc != behind)
		child.move_from_parent(behind)
	if(!QDELETED(child) && child.loc == behind)
		var/list/safe_step = dmrun_clamp_child_step(behind, step_x, step_y)
		var/sync_sx = safe_step ? safe_step[1] : 0
		var/sync_sy = safe_step ? safe_step[2] : 0
		if(sync_sx != step_x || sync_sy != step_y)
			dmrun_set_cell_step(src, sync_sx, sync_sy)
			for(var/mob/driver as anything in buckled_mobs)
				if(driver.loc == loc)
					dmrun_set_cell_step(driver, sync_sx, sync_sy)
		dmrun_set_cell_step(child, sync_sx, sync_sy)
		for(var/mob/rear_passenger as anything in child.buckled_mobs)
			if(rear_passenger.loc == child.loc)
				rear_passenger.set_glide_size(glide_size)
				dmrun_set_cell_step(rear_passenger, child.step_x, child.step_y)


// ============================================================================
// code/modules/vehicles/mecha/mecha_movement.dm
// ============================================================================

/obj/vehicle/sealed/mecha
	var/tmp/dmrun_drive_fraction = 1
	/// Accumulated pixel travel toward the next 32px mecha step sound.
	var/tmp/dmrun_step_sound_accum = 0
	var/tmp/dmrun_sound_last_px = null
	var/tmp/dmrun_sound_last_py = null
	var/tmp/dmrun_sound_last_z = null
	/// Recursion guard while continuing remaining pixel stride after try_bumpsmash.
	var/tmp/dmrun_bumpsmash_guard = FALSE

/obj/vehicle/sealed/mecha/proc/dmrun_collect_ore()
	if(!dmrun_cell_movement_enabled())
		return FALSE
	for(var/obj/item/stack/ore/ore in range(1, src))
		if(dmrun_pixel_dist(src, ore) <= 44 && ore.Adjacent(src) && ((dmrun_pixel_dir(src, ore) & dir) || ore.loc == loc))
			ore.forceMove(ore_box)
	for(var/obj/item/boulder/boulder in range(1, src))
		if(dmrun_pixel_dist(src, boulder) <= 44 && boulder.Adjacent(src) && ((dmrun_pixel_dir(src, boulder) & dir) || boulder.loc == loc))
			boulder.forceMove(ore_box)
	return TRUE

/obj/vehicle/sealed/mecha/dmrun_sync_attachments()
	. = ..()
	if(!dmrun_cell_movement_enabled() || !isturf(loc))
		return
	collect_ore()
	var/cur_px = dmrun_pixel_x(src)
	var/cur_py = dmrun_pixel_y(src)
	var/cur_z = z
	if(!isnull(cur_px) && !isnull(cur_py))
		if(!isnull(dmrun_sound_last_px) && dmrun_sound_last_z == cur_z)
			var/dx = cur_px - dmrun_sound_last_px
			var/dy = cur_py - dmrun_sound_last_py
			var/step_dist = sqrt(dx * dx + dy * dy)
			if(step_dist > 0 && step_dist <= ICON_SIZE_ALL * 2)
				dmrun_step_sound_accum += step_dist
				while(dmrun_step_sound_accum >= ICON_SIZE_ALL)
					dmrun_step_sound_accum -= ICON_SIZE_ALL
					play_stepsound()
		dmrun_sound_last_px = cur_px
		dmrun_sound_last_py = cur_py
		dmrun_sound_last_z = cur_z

/obj/vehicle/sealed/mecha/proc/dmrun_mech_stride(direction, forcerotate)
	if((internal_damage & MECHA_INT_CONTROL_LOST) || (!allow_diagonal_movement && ISDIAGONALDIR(direction)))
		return 0
	if(dir != direction)
		if((!strafe || forcerotate) && !pivot_step)
			return 0
		if(strafe)
			for(var/mob/driver as anything in return_drivers())
				if(driver.client?.keys_held["Alt"])
					return 0
	return dmrun_vehicle_stride(direction, movedelay)

/obj/vehicle/sealed/mecha/proc/dmrun_prepare_drive(direction, forcerotate)
	var/stride = dmrun_mech_stride(direction, forcerotate)
	var/drained_energy = 0
	var/previous_fraction = dmrun_drive_fraction
	dmrun_drive_fraction = stride ? stride / ICON_SIZE_ALL : 1
	var/can_drive = can_move(direction)
	if(can_drive && stride && step_energy_drain != 0)
		drained_energy = step_energy_drain * dmrun_drive_fraction
	dmrun_drive_fraction = previous_fraction
	if(!can_drive)
		return null
	if(!dmrun_cell_movement_enabled())
		dmrun_clear_drive_offset()
	return list(stride, drained_energy)

/obj/vehicle/sealed/mecha/proc/dmrun_execute_drive(direction, list/drive_ctx, drive_delay, previous_deadline)
	var/stride = drive_ctx[1]
	var/drained_energy = drive_ctx[2]
	if(stride)
		var/eff_delay = ISDIAGONALDIR(direction) ? (drive_delay * sqrt(2)) : drive_delay
		set_glide_size(DELAY_TO_GLIDE_SIZE(eff_delay))
		if(isnull(dmrun_sound_last_px) && isturf(loc))
			dmrun_sound_last_px = dmrun_pixel_x(src)
			dmrun_sound_last_py = dmrun_pixel_y(src)
			dmrun_sound_last_z = z
		var/start_px = isturf(loc) ? dmrun_pixel_x(src) : null
		var/start_py = isturf(loc) ? dmrun_pixel_y(src) : null
		var/start_z = z
		. = !!dmrun_step_direction(direction, stride, !strafe)
		if(.)
			var/moved_px = stride
			if(!QDELETED(src) && isturf(loc) && z == start_z && !isnull(start_px) && !isnull(start_py))
				moved_px = clamp(max(abs(dmrun_pixel_x(src) - start_px), abs(dmrun_pixel_y(src) - start_py)), 1, stride)
			dmrun_continue_drive(eff_delay, moved_px, previous_deadline)
			if(drained_energy > 0 && moved_px < stride && !QDELETED(src) && cell)
				give_power(drained_energy * (stride - moved_px) / stride)
				diag_hud_set_mechcell()
		else
			dmrun_continue_drive(eff_delay, stride, previous_deadline)
			if(drained_energy > 0 && !QDELETED(src) && cell)
				give_power(drained_energy)
				diag_hud_set_mechcell()
	else
		dmrun_clear_drive_offset()
		. = try_step_multiz(direction)

/obj/vehicle/sealed/mecha/proc/dmrun_bumpsmash_advance(rem_dx, rem_dy)
	if(dmrun_cell_movement_enabled() && dmrun_can_pixel_move())
		if(!dmrun_bumpsmash_guard)
			dmrun_bumpsmash_guard = TRUE
			if(rem_dx || rem_dy)
				dmrun_step_pixels(rem_dx, rem_dy, FALSE)
			else
				dmrun_step_direction(dir, ICON_SIZE_ALL / 2, FALSE)
			dmrun_bumpsmash_guard = FALSE
	else
		step(src, dir)

/obj/vehicle/sealed/mecha/proc/dmrun_bumpsmash_push(atom/movable/pushed, rem_dx, rem_dy)
	if(dmrun_cell_movement_enabled() && pushed.dmrun_can_pixel_move())
		var/svx = rem_dx
		var/svy = rem_dy
		if(!svx && !svy)
			svx = dmrun_pixel_dx(src, pushed)
			svy = dmrun_pixel_dy(src, pushed)
		if(!svx && !svy)
			svx = !!(dir & EAST) - !!(dir & WEST)
			svy = !!(dir & NORTH) - !!(dir & SOUTH)
		var/slen = sqrt(svx * svx + svy * svy)
		var/push_mag = max(ICON_SIZE_ALL / 2, abs(rem_dx), abs(rem_dy))
		var/push_dx = slen > 0 ? round(svx / slen * push_mag, 1) : 0
		var/push_dy = slen > 0 ? round(svy / slen * push_mag, 1) : 0
		pushed.set_glide_size(glide_size)
		if(pushed.dmrun_step_pixels(push_dx, push_dy, FALSE) && !dmrun_bumpsmash_guard && (rem_dx || rem_dy) && dmrun_can_pixel_move())
			dmrun_bumpsmash_guard = TRUE
			dmrun_step_pixels(rem_dx, rem_dy, FALSE)
			dmrun_bumpsmash_guard = FALSE
	else
		step(pushed, dir)


// ============================================================================
// code/datums/components/riding/riding_vehicle.dm
// ============================================================================

/datum/component/riding/vehicle
	var/tmp/dmrun_drive_fraction = 1
	var/tmp/dmrun_pixel_accum = 0
	var/tmp/dmrun_pixel_accum_time = 0

/datum/component/riding/vehicle/proc/dmrun_check_init_rider_size(mob/living/riding_mob, force)
	if(!force && isliving(riding_mob))
		var/mob_scale = dmrun_mob_scale(riding_mob)
		if(HAS_TRAIT(riding_mob, TRAIT_OVERSIZED))
			mob_scale = max(mob_scale, 2.0)
		if(mob_scale > dmrun_effective_scale(parent) * 1.6)
			to_chat(riding_mob, span_warning(LANG("obj.313f0031a1f3e683", null)))
			return TRUE
	return FALSE

/datum/component/riding/vehicle/proc/dmrun_check_driver_size(obj/vehicle/vehicle_parent, mob/living/user)
	if(!isliving(user))
		return FALSE
	var/driver_scale = dmrun_mob_scale(user)
	if(HAS_TRAIT(user, TRAIT_OVERSIZED))
		driver_scale = max(driver_scale, 2.0)
	if(driver_scale > dmrun_effective_scale(vehicle_parent) * 1.6)
		if(ride_check_flags & UNBUCKLE_DISABLED_RIDER)
			vehicle_parent.unbuckle_mob(user, TRUE)
		if(COOLDOWN_FINISHED(src, message_cooldown))
			to_chat(user, span_warning(LANG("obj.313f0031a1f3e683", null)))
			COOLDOWN_START(src, message_cooldown, 5 SECONDS)
		return TRUE
	return FALSE

/datum/component/riding/vehicle/proc/dmrun_handle_ride(mob/user, direction, turf/next, turf/current)
	var/atom/movable/movable_parent = parent
	dmrun_drive_fraction = 1
	var/is_diag = NSCOMPONENT(direction) && EWCOMPONENT(direction)
	var/move_delay = vehicle_move_delay
	if(dmrun_cell_movement_enabled() && movable_parent.dmrun_can_pixel_move())
		var/base_delay = max(move_delay, world.tick_lag)
		var/tile_delay = is_diag ? (base_delay * sqrt(2)) : base_delay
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
		movable_parent.set_glide_size(DELAY_TO_GLIDE_SIZE(tile_delay))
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
	if(is_diag)
		move_delay = FLOOR(move_delay * sqrt(2), world.tick_lag)
	if(!turf_check(next, current))
		to_chat(user, span_warning(LANG("datum.68f10628787bbd95", list(movable_parent, next))))
		return
	if(movable_parent.step_x || movable_parent.step_y)
		dmrun_set_cell_step(movable_parent, 0, 0)
	step(movable_parent, direction)
	COOLDOWN_START(src, vehicle_move_cooldown, move_delay)
	if(QDELETED(src))
		return
	update_parent_layer_and_offsets(movable_parent.dir)
	return TRUE

#endif
