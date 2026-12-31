// Modular DMRun pixel-movement hooks for movement/combat components, drift, wrestling, AI shove decorator, baseball bat, and hostile simple animals.
#ifdef DMRUN

// ============================================================================
// code/datums/components/jetpack.dm
// ============================================================================

/datum/component/jetpack/proc/dmrun_activate(mob/new_user)
	dmrun_pixel_travel = 0
	dmrun_last_px = null
	dmrun_last_py = null
	dmrun_last_z = null
	RegisterSignal(new_user, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_pixel_step_react), override = TRUE)

/datum/component/jetpack/proc/dmrun_deactivate(mob/old_user)
	dmrun_pixel_travel = 0
	dmrun_last_px = null
	dmrun_last_py = null
	dmrun_last_z = null
	UnregisterSignal(old_user, COMSIG_DMRUN_PIXEL_STEP)

/datum/component/jetpack/proc/dmrun_reset_last_pos()
	dmrun_last_px = null
	dmrun_last_py = null
	dmrun_last_z = null

/datum/component/jetpack/proc/dmrun_on_move_react(mob/source)
	if(!dmrun_cell_movement_enabled())
		return FALSE
	dmrun_record_travel(source, TRUE)
	return TRUE

/datum/component/jetpack/proc/dmrun_pixel_step_react(mob/source, old_step_x, old_step_y, new_step_x, new_step_y)
	SIGNAL_HANDLER
	if(!dmrun_cell_movement_enabled())
		return
	if(!should_trigger(source))
		dmrun_reset_last_pos()
		return
	dmrun_record_travel(source, FALSE)

/datum/component/jetpack/proc/dmrun_record_travel(mob/source, from_moved = FALSE)
	var/cur_px = dmrun_pixel_x(source)
	var/cur_py = dmrun_pixel_y(source)
	var/cur_z = source.z
	if(isnull(cur_px) || isnull(cur_py))
		return
	if(!isnull(dmrun_last_px) && dmrun_last_z == cur_z)
		var/dx = cur_px - dmrun_last_px
		var/dy = cur_py - dmrun_last_py
		var/step_dist = sqrt(dx * dx + dy * dy)
		if(step_dist <= ICON_SIZE_ALL * 2)
			dmrun_pixel_travel += step_dist
	else if(from_moved)
		dmrun_pixel_travel += ICON_SIZE_ALL
	dmrun_last_px = cur_px
	dmrun_last_py = cur_py
	dmrun_last_z = cur_z
	while(dmrun_pixel_travel >= ICON_SIZE_ALL)
		dmrun_pixel_travel -= ICON_SIZE_ALL
		if(source.client.intended_direction && check_on_move.Invoke(TRUE))
			if(trail && (!trail.oldposition || trail.oldposition == get_turf(source)))
				trail.oldposition = get_step(source, REVERSE_DIR(source.client.intended_direction)) || get_turf(source)
			trail?.generate_effect()

/datum/component/jetpack/proc/dmrun_block_pushoff(mob/source, movement_dir, atom/backup)
	if(dmrun_cell_movement_enabled() && backup)
		if(source == backup || dmrun_pixel_dist(source, backup) < 4)
			return TRUE
		var/to_backup = dmrun_pixel_angle(source, backup)
		if(movement_dir && abs(closer_angle_difference(dir2angle(movement_dir), to_backup)) <= 45)
			return TRUE
		if(!source.client?.intended_direction || abs(closer_angle_difference(dir2angle(source.client.intended_direction), to_backup)) <= 45)
			return TRUE
		return FALSE
	if(get_dir(source, backup) == movement_dir || source.loc == backup.loc)
		return TRUE
	if(!source.client?.intended_direction || source.client.intended_direction == get_dir(source, backup))
		return TRUE
	return FALSE


// ============================================================================
// code/datums/components/boomerang.dm
// ============================================================================

/datum/component/boomerang/proc/dmrun_schedule_return(obj/item/true_parent, mob/thrown_by, return_speed)
	if(dmrun_cell_movement_enabled())
		addtimer(CALLBACK(src, PROC_REF(dmrun_launch_return), WEAKREF(thrown_by), return_speed), 0.1 SECONDS)
	else
		addtimer(CALLBACK(true_parent, TYPE_PROC_REF(/atom/movable, throw_at), thrown_by, boomerang_throw_range, return_speed, thrown_by, TRUE), 0.1 SECONDS)

/datum/component/boomerang/proc/dmrun_launch_return(datum/weakref/thrower_ref, return_speed)
	if(QDELETED(src) || QDELETED(parent))
		return
	var/mob/thrown_by = thrower_ref?.resolve()
	var/obj/item/true_parent = parent
	if(!istype(thrown_by) || !isturf(true_parent.loc))
		return
	true_parent.throw_at(thrown_by, boomerang_throw_range, return_speed, thrown_by, TRUE)
	if(!QDELETED(true_parent) && true_parent.throwing?.dmrun_pixel_active)
		dmrun_homing_thrower = thrower_ref
		dmrun_homing_throw = WEAKREF(true_parent.throwing)
		RegisterSignal(true_parent, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_steer_return), TRUE)
		RegisterSignal(true_parent, COMSIG_MOVABLE_MOVED, PROC_REF(dmrun_steer_return), TRUE)

/datum/component/boomerang/proc/dmrun_stop_homing()
	if(dmrun_homing_throw || dmrun_homing_thrower)
		dmrun_homing_throw = null
		dmrun_homing_thrower = null
		if(parent && !QDELETED(parent))
			UnregisterSignal(parent, list(COMSIG_DMRUN_PIXEL_STEP, COMSIG_MOVABLE_MOVED))

/datum/component/boomerang/proc/dmrun_steer_return(atom/movable/source)
	SIGNAL_HANDLER
	if(!dmrun_cell_movement_enabled())
		dmrun_stop_homing()
		return
	var/datum/thrownthing/active_throw = dmrun_homing_throw?.resolve()
	var/mob/thrown_by = dmrun_homing_thrower?.resolve()
	if(!active_throw || source.throwing != active_throw || !active_throw.dmrun_pixel_active || !istype(thrown_by) || !isturf(source.loc) || source.z != thrown_by.z)
		dmrun_stop_homing()
		return
	var/tx = dmrun_pixel_x(thrown_by)
	var/ty = dmrun_pixel_y(thrown_by)
	var/sx = dmrun_pixel_x(source)
	var/sy = dmrun_pixel_y(source)
	if(!isnum(tx) || !isnum(ty) || !isnum(sx) || !isnum(sy))
		return
	var/dx = tx - sx
	var/dy = ty - sy
	var/dist = sqrt(dx * dx + dy * dy)
	if(dist > 0)
		active_throw.dmrun_vx = dx / dist
		active_throw.dmrun_vy = dy / dist
		active_throw.dmrun_target_px = tx
		active_throw.dmrun_target_py = ty
		active_throw.dmrun_target_dist = min(active_throw.maxrange * ICON_SIZE_ALL, active_throw.dmrun_px_travelled + dist)


// ============================================================================
// code/datums/components/jousting.dm
// ============================================================================

#define DMRUN_JOUST_MOVEMENT_RESET_COOLDOWN_TIME (0.3 SECONDS)

/datum/component/jousting/proc/dmrun_on_equip()
	RegisterSignal(current_holder, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_pixel_move), TRUE)
	RegisterSignal(current_holder, COMSIG_MOB_BUCKLED, PROC_REF(dmrun_on_buckled), TRUE)
	RegisterSignal(current_holder, COMSIG_MOB_UNBUCKLED, PROC_REF(dmrun_on_unbuckled), TRUE)
	if(ismovable(current_holder.buckled))
		dmrun_on_buckled(current_holder, current_holder.buckled)

/datum/component/jousting/proc/dmrun_on_drop()
	UnregisterSignal(current_holder, list(COMSIG_DMRUN_PIXEL_STEP, COMSIG_MOB_BUCKLED, COMSIG_MOB_UNBUCKLED))
	dmrun_on_unbuckled(current_holder)

/datum/component/jousting/proc/dmrun_in_joust_arc(mob/user, mob/living/target, turf/target_turf)
	if(dmrun_cell_movement_enabled())
		var/joust_angle = isnum(dmrun_charge_angle) ? dmrun_charge_angle : dir2angle(current_direction)
		return dmrun_pixel_dist(user, target) <= DMRUN_MELEE_REACH_PX + 16 && abs(closer_angle_difference(joust_angle, dmrun_pixel_angle(user, target))) <= 75
	return (target in range(1, target_turf))

/datum/component/jousting/proc/dmrun_reset_charge()
	dmrun_charge_px = 0
	dmrun_charge_angle = null

/datum/component/jousting/proc/dmrun_on_buckled(mob/source, atom/movable/buckled_to)
	SIGNAL_HANDLER
	dmrun_on_unbuckled(source)
	if(ismovable(buckled_to))
		dmrun_tracked_mount = buckled_to
		RegisterSignal(buckled_to, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_pixel_move), TRUE)

/datum/component/jousting/proc/dmrun_on_unbuckled(mob/source, atom/movable/buckled_to)
	SIGNAL_HANDLER
	if(dmrun_tracked_mount)
		if(!QDELETED(dmrun_tracked_mount))
			UnregisterSignal(dmrun_tracked_mount, COMSIG_DMRUN_PIXEL_STEP)
		dmrun_tracked_mount = null

/datum/component/jousting/proc/dmrun_pixel_move(atom/movable/source, old_step_x, old_step_y, new_step_x, new_step_y)
	SIGNAL_HANDLER
	if(!dmrun_cell_movement_enabled() || !current_holder || !current_holder.buckled)
		return
	var/dx = new_step_x - old_step_x
	var/dy = new_step_y - old_step_y
	if(!dx && !dy)
		return
	var/step_dist = sqrt(dx * dx + dy * dy)
	var/step_angle = delta_to_angle(dx, dy)
	if(isnum(dmrun_charge_angle) && abs(closer_angle_difference(dmrun_charge_angle, step_angle)) > 60)
		dmrun_charge_px = 0
		current_tile_charge = 0
	dmrun_charge_angle = step_angle
	current_direction = angle2dir(step_angle)
	dmrun_charge_px = min(dmrun_charge_px + step_dist, max_tile_charge * ICON_SIZE_ALL)
	current_tile_charge = max(current_tile_charge, floor(dmrun_charge_px / ICON_SIZE_ALL))
	addtimer(CALLBACK(src, PROC_REF(reset_charge)), DMRUN_JOUST_MOVEMENT_RESET_COOLDOWN_TIME, TIMER_UNIQUE | TIMER_OVERRIDE)

#undef DMRUN_JOUST_MOVEMENT_RESET_COOLDOWN_TIME


// ============================================================================
// code/datums/components/tackle.dm
// ============================================================================

/datum/component/tackler/proc/dmrun_launch_tackle(mob/living/carbon/user, atom/clicked_atom, list/modifiers)
	if(dmrun_cell_movement_enabled())
		var/leap_dx = dmrun_pixel_dx(user, clicked_atom)
		var/leap_dy = dmrun_pixel_dy(user, clicked_atom)
		var/list/click_off = dmrun_click_pixel_offset(clicked_atom, modifiers)
		if(click_off && isturf(clicked_atom))
			leap_dx += click_off[1]
			leap_dy += click_off[2]
		if(!leap_dx && !leap_dy)
			var/fall_ang = dir2angle(user.dir)
			leap_dx = sin(fall_ang)
			leap_dy = cos(fall_ang)
		var/leap_dist_tiles = sqrt(leap_dx * leap_dx + leap_dy * leap_dy) / ICON_SIZE_ALL
		if((min_distance && leap_dist_tiles < min_distance) || (isturf(clicked_atom) && click_off))
			var/proj_range = (min_distance && leap_dist_tiles < min_distance) ? max(min_distance, 1) : min(range, max(leap_dist_tiles, 0.25))
			user.Knockdown(base_knockdown, ignore_canstun = TRUE)
			user.adjust_stamina_loss(stamina_cost)
			dmrun_throw_along_vector(user, leap_dx, leap_dy, proj_range, speed, user, spin = FALSE)
			addtimer(CALLBACK(src, PROC_REF(resetTackle)), base_knockdown, TIMER_STOPPABLE)
			return COMSIG_MOB_CANCEL_CLICKON
	else if(get_dist(user, clicked_atom) < min_distance)
		var/tackle_angle = get_angle(user, clicked_atom)
		clicked_atom = get_turf_in_angle(tackle_angle, get_turf(user), min_distance)

	user.Knockdown(base_knockdown, ignore_canstun = TRUE)
	user.adjust_stamina_loss(stamina_cost)
	user.throw_at(clicked_atom, range, speed, user, FALSE)
	addtimer(CALLBACK(src, PROC_REF(resetTackle)), base_knockdown, TIMER_STOPPABLE)
	return COMSIG_MOB_CANCEL_CLICKON

/datum/component/tackler/proc/dmrun_find_tackle_table(mob/living/carbon/owner, turf/our_turf)
	if(!dmrun_cell_movement_enabled())
		return locate(/obj/structure/table) in our_turf.contents
	var/list/owner_box = dmrun_pixel_box(owner)
	if(!owner_box)
		return null
	for(var/obj/structure/table/table in our_turf.contents)
		if(dmrun_box_hits_atom(owner_box, table))
			return table
	for(var/turf/adj_turf in RANGE_TURFS(1, our_turf))
		if(adj_turf == our_turf)
			continue
		for(var/obj/structure/table/table in adj_turf.contents)
			if(dmrun_box_hits_atom(owner_box, table))
				return table
	return null


// ============================================================================
// code/datums/components/tether.dm
// ============================================================================

/datum/component/tether/proc/dmrun_register_signals()
	RegisterSignal(parent, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_on_pixel_step), override = TRUE)
	if(ismovable(tether_target) && tether_target != parent)
		RegisterSignal(tether_target, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_on_pixel_step), override = TRUE)

/datum/component/tether/proc/dmrun_check_line_clear(atom/start, atom/end, turf/start_loc, turf/end_loc)
	if(!dmrun_cell_movement_enabled() || !start_loc || !end_loc || start_loc.z != end_loc.z)
		return FALSE
	var/sx = dmrun_pixel_x(start)
	var/sy = dmrun_pixel_y(start)
	var/ex = dmrun_pixel_x(end)
	var/ey = dmrun_pixel_y(end)
	return isnum(sx) && isnum(sy) && isnum(ex) && isnum(ey) && dmrun_pixel_ray_clear(sx, sy, ex, ey, start_loc.z, end, ismovable(start) ? start : null, NONE)

/datum/component/tether/proc/dmrun_on_pixel_step(atom/movable/mover, old_step_x, old_step_y, new_step_x, new_step_y)
	SIGNAL_HANDLER
	if(!dmrun_cell_movement_enabled() || force_moving_target || QDELETED(src))
		return
	var/atom/movable/anchor = (mover == tether_target ? parent : tether_target)
	if(!isturf(mover.loc) || !isturf(anchor?.loc) || mover.z != anchor.z)
		snap()
		return
	var/dist_tiles = dmrun_pixel_dist_tiles(anchor, mover)
	if(dist_tiles > cur_dist + 1.25)
		snap()
		return
	if(dist_tiles > cur_dist + 0.5)
		if(istype(anchor) && !anchor.anchored && anchor.move_resist <= mover.move_force && anchor.dmrun_can_pixel_move())
			var/dx = dmrun_pixel_dx(anchor, mover)
			var/dy = dmrun_pixel_dy(anchor, mover)
			var/dlen = sqrt(dx * dx + dy * dy)
			if(dlen > 0)
				var/pull_px = max(1, ceil(dlen - (cur_dist + 0.5) * ICON_SIZE_ALL))
				force_moving_target = TRUE
				anchor.dmrun_step_pixels(round(dx * pull_px / dlen, 1), round(dy * pull_px / dlen, 1), FALSE)
				force_moving_target = FALSE
		if(!QDELETED(src) && dmrun_pixel_dist_tiles(anchor, mover) > cur_dist + 0.5)
			dmrun_set_cell_step(mover, old_step_x, old_step_y)


// ============================================================================
// code/datums/components/chasm.dm
// ============================================================================

/datum/component/chasm/proc/dmrun_on_pixel_step(atom/movable/mover, old_sx, old_sy, new_sx, new_sy)
	SIGNAL_HANDLER
	if(QDELETED(mover) || mover.loc != parent)
		UnregisterSignal(mover, COMSIG_DMRUN_PIXEL_STEP)
		return
	drop_stuff(mover)

/datum/component/chasm/proc/dmrun_drop_to_below_turf(atom/movable/dropped_thing, turf/below_turf)
	var/saved_sx = dropped_thing.step_x
	var/saved_sy = dropped_thing.step_y
	dropped_thing.forceMove(below_turf)
	if(!dmrun_cell_movement_enabled() || (!saved_sx && !saved_sy) || QDELETED(dropped_thing) || dropped_thing.loc != below_turf || !isturf(below_turf) || dropped_thing.anchored)
		return
	var/bx = (below_turf.x - 1) * ICON_SIZE_X + saved_sx
	var/by = (below_turf.y - 1) * ICON_SIZE_Y + saved_sy
	var/list/dest_box = dmrun_nav_box(dropped_thing, bx, by)
	if(!dest_box)
		return
	var/clear = TRUE
	var/list/near_turfs = block(
		max(1, below_turf.x - 1), max(1, below_turf.y - 1), below_turf.z,
		min(world.maxx, below_turf.x + 1), min(world.maxy, below_turf.y + 1), below_turf.z,
	)
	for(var/turf/near_turf as anything in near_turfs)
		if(near_turf != below_turf && near_turf.density)
			var/ncx = (near_turf.x - 1) * ICON_SIZE_X
			var/ncy = (near_turf.y - 1) * ICON_SIZE_Y
			if(dmrun_boxes_overlap(dest_box, list(ncx - 16, ncy - 16, ncx + 16, ncy + 16)))
				clear = FALSE
				break
		for(var/atom/movable/obs as anything in near_turf.contents)
			if(obs == dropped_thing || !obs.density || (dropped_thing.buckled_mobs && (obs in dropped_thing.buckled_mobs)))
				continue
			if(dmrun_box_hits_atom(dest_box, obs))
				clear = FALSE
				break
		if(!clear)
			break
	if(clear)
		dmrun_set_cell_step(dropped_thing, saved_sx, saved_sy)
		dropped_thing.dmrun_sync_attachments()


// ============================================================================
// code/datums/components/parry.dm
// ============================================================================

/datum/component/parriable_projectile/proc/dmrun_on_turf_click(turf/source, params, mob/user, obj/projectile/proj_parent)
	var/click_angle = null
	if(dmrun_cell_movement_enabled())
		var/list/modifiers = islist(params) ? params : (params ? params2list(params) : null)
		if(modifiers && LAZYACCESS(modifiers, ICON_X) && source)
			var/list/calc = calculate_projectile_angle_and_pixel_offsets(user, source, modifiers)
			click_angle = calc[1]
		else if(source && (dmrun_pixel_dx(user, source) || dmrun_pixel_dy(user, source)))
			click_angle = dmrun_pixel_angle(user, source)
		else if(proj_parent.firer && proj_parent.firer != user)
			click_angle = dmrun_pixel_angle(user, proj_parent.firer)
	if(proj_parent.firer == user && (fire_time + grace_period > world.time) && !parried)
		if(dmrun_cell_movement_enabled() && dmrun_pixel_dist(proj_parent, user) > DMRUN_MELEE_REACH_PX + 16)
			return
		attempt_parry(proj_parent, user, click_angle)
		return
	if(dmrun_cell_movement_enabled() && !parried && dmrun_pixel_dist(proj_parent, user) <= DMRUN_MELEE_REACH_PX + 16)
		attempt_parry(proj_parent, user, click_angle)
		return
	if(isnum(click_angle))
		LAZYSET(dmrun_parry_angles, user, click_angle)
	parriers[user] = world.time + grace_period

/datum/component/parriable_projectile/proc/dmrun_before_hit(obj/projectile/source, mob/living/user)
	var/stored_angle = LAZYACCESS(dmrun_parry_angles, user)
	LAZYREMOVE(dmrun_parry_angles, user)
	if(dmrun_cell_movement_enabled() && dmrun_pixel_dist(source, user) > DMRUN_MELEE_REACH_PX + 16)
		return
	return attempt_parry(source, user, stored_angle)

/datum/component/parriable_projectile/proc/dmrun_deflect_projectile(obj/projectile/source, mob/user, aim_angle)
	if(dmrun_cell_movement_enabled())
		var/deflect_angle = isnum(aim_angle) ? aim_angle : (source.firer ? dmrun_pixel_angle(user, source.firer) : SIMPLIFY_DEGREES(source.angle + 180))
		source.set_angle(SIMPLIFY_DEGREES(deflect_angle + rand(-3, 3)))
	else if(abs(source.angle - dir2angle(user.dir)) < 15)
		source.set_angle((source.angle + 180) % 360 + rand(-3, 3))
	else
		source.set_angle(dir2angle(user.dir) + rand(-3, 3))


// ============================================================================
// code/datums/components/conveyor_movement.dm
// ============================================================================

/datum/component/convey/proc/dmrun_try_pixel_convey(datum/move_loop/source, atom/movable/moving_parent, obj/machinery/conveyor/belt)
	if(!dmrun_cell_movement_enabled() || !moving_parent.dmrun_can_pixel_move() || length(moving_parent.loc.contents) > 30)
		return FALSE
	var/move_dir = belt.movedir
	if(!move_dir)
		return FALSE
	var/belt_delay = max(belt.speed * 1 SECONDS, world.tick_lag)
	speed = belt_delay
	source.delay = belt_delay
	if(istype(source, /datum/move_loop/move))
		var/datum/move_loop/move/move_source = source
		move_source.direction = move_dir
	var/min_step_dt = isliving(moving_parent) ? 0.15 SECONDS : 0.25 SECONDS
	var/step_dt = max(world.tick_lag * 2, min(belt_delay, min_step_dt))
	var/exact_stride = ICON_SIZE_ALL * step_dt / max(belt_delay, 0.2)
	var/stride
	if(exact_stride >= 2)
		var/next_accum = source.dmrun_pixel_accum + exact_stride
		stride = clamp(round(next_accum, 1), 2, ICON_SIZE_ALL)
		source.dmrun_pixel_accum = clamp(next_accum - stride, -1, 1)
	else
		stride = 2
		step_dt = max(world.tick_lag, belt_delay * stride / ICON_SIZE_ALL)
		source.dmrun_pixel_accum = 0
	var/dx = stride * (!!(move_dir & EAST) - !!(move_dir & WEST))
	var/dy = stride * (!!(move_dir & NORTH) - !!(move_dir & SOUTH))
	var/center_speed = max(2, round(stride * 0.6, 1))
	if(!dx && dy)
		dx = clamp(-moving_parent.step_x, -center_speed, center_speed)
	else if(!dy && dx)
		dy = clamp(-moving_parent.step_y, -center_speed, center_speed)
	if(dx || dy)
		var/turf/old_turf = moving_parent.loc
		var/old_rotation = current_rotation
		moving_parent.set_glide_size(DELAY_TO_GLIDE_SIZE(belt_delay))
		var/moved = moving_parent.dmrun_step_pixels(dx, dy, FALSE, FALSE, FALSE, TRUE)
		if(QDELETED(src) || QDELETED(moving_parent))
			return TRUE
		if(moved)
			source.dmrun_interval = step_dt
			if(old_rotation && moving_parent.loc != old_turf)
				moving_parent.setDir(turn(moving_parent.dir, old_rotation))
	return TRUE


// ============================================================================
// code/datums/components/leash.dm
// ============================================================================

/datum/component/leash/proc/dmrun_on_parent_pixel_step(atom/movable/source, old_step_x, old_step_y, new_step_x, new_step_y)
	SIGNAL_HANDLER
	PRIVATE_PROC(TRUE)

	if(performing_path_move || !dmrun_cell_movement_enabled() || QDELETED(owner))
		return
	if(dmrun_pixel_dist_tiles(source, owner) > distance + 0.5)
		dmrun_set_cell_step(source, old_step_x, old_step_y)

/datum/component/leash/proc/dmrun_try_pixel_pull(atom/movable/atom_parent)
	PRIVATE_PROC(TRUE)

	if(!dmrun_cell_movement_enabled() || performing_path_move || !atom_parent.dmrun_can_pixel_move() || dmrun_pixel_dist_tiles(atom_parent, owner) > distance + 1.5)
		return FALSE
	var/ldx = dmrun_pixel_dx(atom_parent, owner)
	var/ldy = dmrun_pixel_dy(atom_parent, owner)
	var/ldlen = sqrt(ldx * ldx + ldy * ldy)
	if(ldlen > 0)
		var/pull_px = max(1, ceil(ldlen - (distance + 0.4) * ICON_SIZE_ALL))
		performing_path_move = TRUE
		atom_parent.dmrun_step_pixels(round(ldx * pull_px / ldlen, 1), round(ldy * pull_px / ldlen, 1), FALSE)
		performing_path_move = FALSE
		if(!QDELETED(src) && dmrun_pixel_dist_tiles(parent, owner) <= distance + 0.5)
			return TRUE
	return FALSE


// ============================================================================
// code/datums/components/riding/riding_mob.dm
// ============================================================================

/datum/component/riding/creature/proc/dmrun_driver_pixel_step(mob/living/living_parent, direction, modified_move_delay)
	if(!dmrun_cell_movement_enabled() || !living_parent.dmrun_can_pixel_move())
		return FALSE
	var/base_delay = max(modified_move_delay, world.tick_lag)
	var/tile_delay = ISDIAGONALDIR(direction) ? (base_delay * sqrt(2)) : base_delay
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
	living_parent.set_glide_size(DELAY_TO_GLIDE_SIZE(tile_delay))
	if(living_parent.dmrun_step_direction(direction, stride))
		dmrun_pixel_accum = clamp(next_accum - stride, 0, 1)
	else
		dmrun_pixel_accum = 0
	COOLDOWN_START(src, vehicle_move_cooldown, step_cooldown)
	if(!QDELETED(src))
		update_parent_layer_and_offsets(living_parent.dir)
	return TRUE


// ============================================================================
// code/datums/drift_handler.dm
// ============================================================================

/datum/drift_handler/proc/dmrun_newtonian_impulse(inertia_angle, additional_force, controlled_cap, force_loop)
	if(!dmrun_cell_movement_enabled() || !parent?.dmrun_can_pixel_move())
		return FALSE
	var/cap = isnull(controlled_cap) ? INERTIA_FORCE_CAP : min(controlled_cap, INERTIA_FORCE_CAP)
	var/imp_force = clamp(additional_force / max(parent.inertia_force_weight, 0.01), 0, cap)
	if(imp_force < 0.05)
		return TRUE
	var/mult = max(min(parent.inertia_move_multiplier_passive, parent.inertia_move_multiplier_active), 0.05)
	var/base_speed = ICON_SIZE_ALL / max(DEFAULT_INERTIA_SPEED * mult, world.tick_lag)
	var/cap_delay = max((DEFAULT_INERTIA_SPEED / ((1 - INERTIA_SPEED_COEF) + cap * INERTIA_SPEED_COEF)) * mult, world.tick_lag)
	var/max_speed = min(ICON_SIZE_ALL / max(cap_delay, world.tick_lag), ICON_SIZE_ALL / max(world.tick_lag, 0.1))
	if(!drifting_loop.dmrun_vx && !drifting_loop.dmrun_vy)
		drifting_loop.dmrun_sync_velocity()
	var/vx = drifting_loop.dmrun_vx + sin(inertia_angle) * base_speed * imp_force
	var/vy = drifting_loop.dmrun_vy + cos(inertia_angle) * base_speed * imp_force
	var/new_speed = sqrt(vx * vx + vy * vy)
	if(new_speed < 0.5)
		qdel(src)
		return TRUE
	if(new_speed > max_speed)
		var/scale = max_speed / new_speed
		vx *= scale
		vy *= scale
		new_speed = max_speed
	drift_force = clamp((((new_speed / ICON_SIZE_ALL) * DEFAULT_INERTIA_SPEED * mult) - (1 - INERTIA_SPEED_COEF)) / INERTIA_SPEED_COEF, 0.1, cap)
	drifting_loop.dmrun_set_velocity(vx, vy)
	if(drifting_loop.timer <= world.time && force_loop)
		SSnewtonian_movement.fire_moveloop(drifting_loop)
	return TRUE

/datum/drift_handler/proc/dmrun_on_drift_created(instant, start_delay)
	if(instant || start_delay || !drifting_loop || !dmrun_cell_movement_enabled() || !parent?.dmrun_can_pixel_move())
		return
	// A pixel-movement step lasts one world.tick_lag, not a full 32px tile glide; start drifting
	// on the very next tick so gravity -> zero-G transitions never stall motionless in mid-air.
	drifting_loop.pause_for(world.tick_lag)

/datum/drift_handler/proc/dmrun_handle_glidesize_update(glide_size)
	if(!drifting_loop || !dmrun_cell_movement_enabled() || !parent?.dmrun_can_pixel_move())
		return FALSE
	// Active pixel steps and fresh next-tick pixel drift transitions must not trigger a full-tile pause.
	if(parent.dmrun_active_step_dx || parent.dmrun_active_step_dy || drifting_loop.timer <= world.time + world.tick_lag)
		return TRUE
	return FALSE

/datum/drift_handler/proc/dmrun_halt_delay(visual_delay)
	return (dmrun_cell_movement_enabled() && drifting_loop?.dmrun_interval) ? (drifting_loop.dmrun_interval * SSnewtonian_movement.visual_delay) : visual_delay


// ============================================================================
// code/datums/martial/wrestling.dm
// ============================================================================

/datum/martial_art/wrestling/proc/dmrun_sync_step(atom/movable/mover, atom/movable/reference, turf/expected_turf = null)
	if(!dmrun_cell_movement_enabled())
		return
	if(expected_turf)
		if(mover.loc == expected_turf)
			dmrun_set_cell_step(mover, reference.step_x, reference.step_y)
	else if(isturf(reference.loc) && mover.loc == reference.loc)
		dmrun_set_cell_step(mover, reference.step_x, reference.step_y)

/datum/martial_art/wrestling/proc/dmrun_check_strike_turf(mob/living/attacker, turf/target_turf, orig_sx, orig_sy)
	if(attacker && target_turf && isturf(target_turf) && (dmrun_cell_movement_enabled() ? dmrun_in_pixel_reach(attacker, target_turf, DMRUN_MELEE_REACH_PX, target_turf, attacker) : (get_dist(attacker, target_turf) <= 1)))
		attacker.forceMove(target_turf)
		if(dmrun_cell_movement_enabled() && attacker.loc == target_turf)
			dmrun_set_cell_step(attacker, orig_sx, orig_sy)

/datum/martial_art/wrestling/proc/dmrun_strike_lunge(mob/living/attacker, mob/living/defender, turf/orig_turf)
	var/orig_sx = attacker.step_x
	var/orig_sy = attacker.step_y
	attacker.forceMove(defender.loc)
	if(dmrun_cell_movement_enabled() && attacker.loc == defender.loc)
		dmrun_set_cell_step(attacker, defender.step_x, defender.step_y)
	addtimer(CALLBACK(src, PROC_REF(CheckStrikeTurf), attacker, orig_turf, orig_sx, orig_sy), 0.4 SECONDS)

/datum/martial_art/wrestling/proc/dmrun_find_drop_surface(mob/living/attacker, mob/living/defender)
	var/pixel_mode = dmrun_cell_movement_enabled()
	var/list/drop_candidates = pixel_mode ? oview(2, attacker) : oview(1, attacker)
	for(var/obj/candidate in drop_candidates)
		if(pixel_mode && !dmrun_in_pixel_reach(attacker, candidate, DMRUN_MELEE_REACH_PX, candidate, attacker))
			continue
		if(candidate.density == 1 && candidate != attacker && candidate != defender && !candidate.opacity)
			return candidate
	return null

/datum/martial_art/wrestling/proc/dmrun_drop_too_far(mob/living/attacker, mob/living/defender, falling)
	if(dmrun_cell_movement_enabled())
		return (falling == 0 && !dmrun_in_pixel_reach(attacker, defender, DMRUN_MELEE_REACH_PX, defender, attacker)) || (falling == 1 && dmrun_pixel_dist(attacker, defender) > DMRUN_MELEE_REACH_PX + ICON_SIZE_ALL)
	return (falling == 0 && get_dist(attacker, defender) > 1) || (falling == 1 && get_dist(attacker, defender) > 2)


// ============================================================================
// code/datums/ai/generic_decorators/target_can_be_shove_stunned.dm
// ============================================================================

/datum/bt_node/decorator/target_can_be_shove_stunned/proc/dmrun_shove_will_knockdown(mob/living/living_pawn, mob/living/living_target, turf/target_turf)
	if(!dmrun_cell_movement_enabled() || !target_turf || !living_target.dmrun_can_pixel_move())
		return null
	var/tx = dmrun_pixel_x(living_target)
	var/ty = dmrun_pixel_y(living_target)
	var/list/tbox = dmrun_nav_box(living_target, tx, ty)
	if(!isnum(tx) || !isnum(ty) || !tbox)
		return null
	var/shove_angle
	if(dmrun_pixel_dx(living_pawn, living_target) || dmrun_pixel_dy(living_pawn, living_target))
		shove_angle = dmrun_pixel_angle(living_pawn, living_target)
	else
		shove_angle = dir2angle(get_dir(living_pawn.loc, living_target.loc) || living_pawn.dir)
	var/dx = round(sin(shove_angle) * 28, 1)
	var/dy = round(cos(shove_angle) * 28, 1)
	var/end_x = tx + dx
	var/end_y = ty + dy
	if(end_x < -16 || end_x > (world.maxx - 1) * ICON_SIZE_X + 15 || end_y < -16 || end_y > (world.maxy - 1) * ICON_SIZE_Y + 15)
		return TRUE
	var/x_left = tx - tbox[1]
	var/x_right = tbox[3] - tx
	var/y_bot = ty - tbox[2]
	var/y_top = tbox[4] - ty
	var/min_tx = clamp(floor((min(tx, end_x) - x_left + 16) / ICON_SIZE_X) + 1, max(1, target_turf.x - 2), min(world.maxx, target_turf.x + 2))
	var/min_ty = clamp(floor((min(ty, end_y) - y_bot + 16) / ICON_SIZE_Y) + 1, max(1, target_turf.y - 2), min(world.maxy, target_turf.y + 2))
	var/max_tx = clamp(floor((max(tx, end_x) + x_right + 16) / ICON_SIZE_X) + 1, max(1, target_turf.x - 2), min(world.maxx, target_turf.x + 2))
	var/max_ty = clamp(floor((max(ty, end_y) + y_top + 16) / ICON_SIZE_Y) + 1, max(1, target_turf.y - 2), min(world.maxy, target_turf.y + 2))
	var/list/scan_turfs = block(min_tx, min_ty, target_turf.z, max_tx, max_ty, target_turf.z)
	for(var/turf/scan_turf as anything in scan_turfs)
		if(scan_turf != target_turf && !scan_turf.CanPass(living_target, get_dir(scan_turf, target_turf)))
			var/tcx = (scan_turf.x - 1) * ICON_SIZE_X
			var/tcy = (scan_turf.y - 1) * ICON_SIZE_Y
			if(dmrun_ray_aabb_hit(tx, ty, end_x, end_y, tcx - 16 - x_right, tcy - 16 - y_top, tcx + 16 + x_left, tcy + 16 + y_bot))
				return TRUE
		for(var/atom/movable/obstacle as anything in scan_turf.contents)
			if(obstacle == living_target || obstacle == living_pawn)
				continue
			if(!obstacle.density && !(obstacle.flags_1 & ON_BORDER_1) && !dmrun_is_nondense_blocker(obstacle))
				continue
			var/is_border = dmrun_is_directional_border(obstacle)
			var/check_dir = is_border ? obstacle.dir : get_dir(obstacle, living_target)
			if(obstacle.CanPass(living_target, check_dir))
				continue
			var/list/m_boxes = dmrun_pixel_boxes(obstacle)
			if(!m_boxes)
				continue
			for(var/list/obox as anything in m_boxes)
				if(dmrun_boxes_overlap(tbox, obox))
					var/ocx = (obox[1] + obox[3]) * 0.5
					var/ocy = (obox[2] + obox[4]) * 0.5
					if((tx - ocx) * dx + (ty - ocy) * dy > 0)
						continue
				if(dmrun_ray_aabb_hit(tx, ty, end_x, end_y, obox[1] - x_right, obox[2] - y_top, obox[3] + x_left, obox[4] + y_bot))
					return TRUE
	return FALSE


// ============================================================================
// code/game/objects/items/weaponry/melee/baseball_bat.dm
// ============================================================================

/obj/item/melee/baseball_bat/proc/dmrun_get_knockback_vector(mob/living/target, mob/living/user)
	if(!dmrun_cell_movement_enabled())
		return null
	var/kb_dx = dmrun_pixel_dx(user || src, target)
	var/kb_dy = dmrun_pixel_dy(user || src, target)
	if(!kb_dx && !kb_dy)
		var/kb_ang = dir2angle(user ? user.dir : dir)
		kb_dx = sin(kb_ang)
		kb_dy = cos(kb_ang)
	return list(kb_dx, kb_dy, dmrun_pixel_cardinal_dir(user || src, target) || get_cardinal_dir(src, target))

/obj/item/melee/baseball_bat/proc/dmrun_throw_knockback(mob/living/target, mob/living/user, atom/throw_target, list/kb_vec, throw_dist, throw_spd, gentle = FALSE)
	if(kb_vec)
		dmrun_throw_along_vector(target, kb_vec[1], kb_vec[2], throw_dist, throw_spd, user, gentle = gentle)
	else
		target.throw_at(throw_target, throw_dist, throw_spd, user, gentle = gentle)

/obj/item/melee/baseball_bat/proc/dmrun_pre_attack_launch(atom/movable/target, mob/living/user)
	if(!dmrun_cell_movement_enabled())
		return FALSE
	var/atom/movable/best_thrown = null
	var/best_dist = INFINITY
	for(var/atom/movable/flying as anything in SSthrowing.processing)
		if(QDELETED(flying) || flying == user || flying.z != user.z || !flying.throwing)
			continue
		if(ismob(flying) && !mob_thrower)
			continue
		var/d = dmrun_pixel_dist(user, flying)
		if(d <= DMRUN_MELEE_REACH_PX && d < best_dist)
			best_dist = d
			best_thrown = flying
	return best_thrown && try_launch(best_thrown, user, target)

/obj/item/melee/baseball_bat/proc/dmrun_compute_bat_angle(atom/movable/target, mob/living/user, atom/aim_target, datum/thrownthing/throw_datum)
	if(!dmrun_cell_movement_enabled())
		return null
	if(aim_target && aim_target != target && aim_target != user && (dmrun_pixel_dx(user, aim_target) || dmrun_pixel_dy(user, aim_target)))
		return dmrun_pixel_angle(user, aim_target)
	if(throw_datum.dmrun_pixel_active && (throw_datum.dmrun_vx || throw_datum.dmrun_vy))
		return SIMPLIFY_DEGREES(delta_to_angle(-throw_datum.dmrun_vx, -throw_datum.dmrun_vy) + rand(-10, 10))
	if(throw_datum.starting_turf)
		return SIMPLIFY_DEGREES(dmrun_pixel_angle(user, throw_datum.starting_turf) + rand(-10, 10))
	return null

/obj/item/melee/baseball_bat/proc/dmrun_launch_back(atom/movable/target, mob/living/user, turf/target_turf, datum_throw_speed, launch_angle)
	if(dmrun_cell_movement_enabled() && isnum(launch_angle))
		var/bat_range = max(3, round(target.throw_range * 1.5, 1))
		dmrun_throw_along_vector(target, sin(launch_angle), cos(launch_angle), bat_range, datum_throw_speed + 1, user, callback = CALLBACK(src, PROC_REF(on_hit), target))
	else
		target.throw_at(target_turf, get_dist(target, target_turf), datum_throw_speed + 1, user, callback = CALLBACK(src, PROC_REF(on_hit), target))


// ============================================================================
// code/modules/mob/living/simple_animal/hostile/hostile.dm
// ============================================================================

/mob/living/simple_animal/hostile/proc/dmrun_sidestep_move(chosen_dir)
	if(dmrun_cell_movement_enabled() && dmrun_can_pixel_move())
		if(glide_size <= 0)
			set_glide_size(DELAY_TO_GLIDE_SIZE(max(move_to_delay || cached_multiplicative_slowdown || 2, 2)))
		dmrun_step_direction(chosen_dir, rand(12, 24))
	else
		Move(get_step(src, chosen_dir))

/mob/living/simple_animal/hostile/proc/dmrun_check_friendly_fire(atom/target_atom)
	var/pixel_ray = dmrun_cell_movement_enabled()
	var/x1 = pixel_ray ? dmrun_pixel_x(src) : null
	var/y1 = pixel_ray ? dmrun_pixel_y(src) : null
	var/x2 = pixel_ray ? dmrun_pixel_x(target_atom) : null
	var/y2 = pixel_ray ? dmrun_pixel_y(target_atom) : null
	if(isnull(x1) || isnull(y1) || isnull(x2) || isnull(y2))
		pixel_ray = FALSE
	for(var/turf/line_turf in get_line(src, target_atom))
		for(var/mob/living/living_mob in line_turf)
			if(living_mob == src || living_mob == target_atom)
				continue
			if(faction_check_atom(living_mob) && !attack_same)
				if(pixel_ray && !dmrun_ray_hits_atom(x1, y1, x2, y2, living_mob))
					continue
				return TRUE

/mob/living/simple_animal/hostile/proc/dmrun_post_pixel_move_dodge(move_dir)
	if(dodging && approaching_target && prob(dodge_prob) && isturf(loc) && dmrun_can_pixel_move())
		var/swerve_dir = turn(move_dir, pick(-45, 45))
		addtimer(CALLBACK(src, TYPE_PROC_REF(/atom/movable, dmrun_step_direction), swerve_dir, rand(10, 18)), world.tick_lag)

/mob/living/simple_animal/hostile/proc/dmrun_pixel_dodge(cdir, ccdir, move_direction)
	if(!dmrun_cell_movement_enabled() || !dmrun_can_pixel_move() || dmrun_pixel_step_verified)
		return null
	var/dodge_dir = pick(cdir, ccdir)
	if(glide_size <= 0)
		set_glide_size(DELAY_TO_GLIDE_SIZE(max(move_to_delay || cached_multiplicative_slowdown || 2, 2)))
	var/moved = !!dmrun_step_direction(dodge_dir, rand(12, 24))
	if(!moved)
		moved = !!dmrun_step_direction(move_direction, rand(12, 24))
	dodging = TRUE
	return moved

#endif
