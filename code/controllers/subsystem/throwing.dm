#define MAX_THROWING_DIST 1280 // 5 z-levels on default width
#define MAX_TICKS_TO_MAKE_UP 3 //how many missed ticks will we attempt to make up for this run.

SUBSYSTEM_DEF(throwing)
	name = "Throwing"
	priority = FIRE_PRIORITY_THROWING
	wait = 1
	ss_flags = SS_NO_INIT | SS_TICKER
	runlevels = RUNLEVEL_GAME | RUNLEVEL_POSTGAME

	var/list/currentrun
	var/list/processing = list()

/datum/controller/subsystem/throwing/stat_entry(msg)
	msg = "P:[length(processing)]"
	return ..()


/datum/controller/subsystem/throwing/fire(resumed = 0)
	if (!resumed)
		src.currentrun = processing.Copy()

	//cache for sanic speed (lists are references anyways)
	var/list/currentrun = src.currentrun

	while(length(currentrun))
		var/atom/movable/AM = currentrun[currentrun.len]
		var/datum/thrownthing/TT = currentrun[AM]
		currentrun.len--
		if (QDELETED(AM) || QDELETED(TT))
			processing -= AM
			if (MC_TICK_CHECK)
				return
			continue

		TT.tick()

		if (MC_TICK_CHECK)
			return

	currentrun = null

/datum/thrownthing
	///Defines the atom that has been thrown (Objects and Mobs, mostly.)
	var/atom/movable/thrownthing
	///Weakref to the original intended target of the throw, to prevent hardDels
	var/datum/weakref/initial_target
	///The turf that the target was on, if it's not a turf itself.
	var/turf/target_turf
	///The turf that we were thrown from.
	var/turf/starting_turf
	///If the target happens to be a carbon and that carbon has a body zone aimed at, this is carried on here.
	var/target_zone
	///The initial direction of the thrower of the thrownthing for building the trajectory of the throw.
	var/init_dir
	///The maximum number of turfs that the thrownthing will travel to reach its target.
	var/maxrange
	///Turfs to travel per tick
	var/speed
	///If a mob is the one who has thrown the object, then it's moved here. This can be null and must be null checked before trying to use it.
	var/datum/weakref/thrower
	///A variable that helps in describing objects thrown at an angle, if it should be moved diagonally first or last.
	var/diagonals_first
	///Set to TRUE if the throw is exclusively diagonal (45 Degree angle throws for example)
	var/pure_diagonal
	///Tracks how far a thrownthing has traveled mid-throw for the purposes of maxrange
	var/dist_travelled = 0
	///The start_time obtained via world.time for the purposes of tiles moved/tick.
	var/start_time
	///Distance to travel in the X axis/direction.
	var/dist_x
	///Distance to travel in the y axis/direction.
	var/dist_y
	///The Horizontal direction we're traveling (EAST or WEST)
	var/dx
	///The VERTICAL direction we're traveling (NORTH or SOUTH)
	var/dy
	///The movement force provided to a given object in transit. More info on these in move_force.dm
	var/force = MOVE_FORCE_DEFAULT
	///If the throw is gentle, then the thrownthing is harmless on impact.
	var/gentle = FALSE
	///How many tiles that need to be moved in order to travel to the target.
	var/diagonal_error
	///If a thrown thing has a callback, it can be invoked here within thrownthing.
	var/datum/callback/callback
	///Mainly exists for things that would freeze a thrown object in place, like a timestop'd tile. Or a Tractor Beam.
	var/paused = FALSE
	///How long an object has been paused for, to be added to the travel time.
	var/delayed_time = 0
	///The last world.time value stored when the thrownthing was moving.
	var/last_move = 0
	/// If our thrownthing has been blocked
	var/blocked = FALSE
#ifdef DMRUN
	/// Whether continuous pixel-space throwing is active for this throw.
	var/dmrun_pixel_active = FALSE
	/// Continuous world-pixel X position of the thrown atom.
	var/dmrun_px = 0
	/// Continuous world-pixel Y position of the thrown atom.
	var/dmrun_py = 0
	/// Normalized direction vector X component (pixels per pixel traveled).
	var/dmrun_vx = 0
	/// Normalized direction vector Y component (pixels per pixel traveled).
	var/dmrun_vy = 0
	/// Target world-pixel X coordinate.
	var/dmrun_target_px = 0
	/// Target world-pixel Y coordinate.
	var/dmrun_target_py = 0
	/// Total world-pixel distance from launch position to intended target.
	var/dmrun_target_dist = 0
	/// Total world-pixel distance traveled so far along the throw vector.
	var/dmrun_px_travelled = 0
#endif

/datum/thrownthing/New(thrownthing, target, init_dir, maxrange, speed, thrower, diagonals_first, force, gentle, callback, target_zone)
	. = ..()
	src.thrownthing = thrownthing
	RegisterSignal(thrownthing, COMSIG_QDELETING, PROC_REF(on_thrownthing_qdel))
	src.starting_turf = get_turf(thrownthing)
	src.target_turf = get_turf(target)
	if(target_turf != target)
		src.initial_target = WEAKREF(target)
	src.init_dir = init_dir
	src.maxrange = maxrange
	src.speed = speed
	if(thrower)
		src.thrower = WEAKREF(thrower)
	src.diagonals_first = diagonals_first
	src.force = force
#ifdef DMRUN
	if(ismovable(src.thrownthing))
		var/thrown_scale = isliving(src.thrownthing) ? dmrun_mob_scale(src.thrownthing) : dmrun_effective_scale(src.thrownthing)
		if(thrown_scale > 1.25 || thrown_scale < 0.75)
			src.force = round(src.force * clamp(thrown_scale, 0.5, 2.5), 1)
#endif
	src.gentle = gentle
	src.callback = callback
	src.target_zone = target_zone
#ifdef DMRUN
	if(dmrun_cell_movement_enabled() && ismovable(src.thrownthing) && src.thrownthing.dmrun_can_pixel_move())
		var/start_px = dmrun_pixel_x(src.thrownthing)
		var/start_py = dmrun_pixel_y(src.thrownthing)
		var/list/tbox = target ? dmrun_visual_box(target) : null
		var/targ_px = tbox ? (tbox[1] + tbox[3]) * 0.5 : dmrun_pixel_x(target)
		var/targ_py = tbox ? (tbox[2] + tbox[4]) * 0.5 : dmrun_pixel_y(target)
		if(isnum(start_px) && isnum(start_py) && isnum(targ_px) && isnum(targ_py) && src.starting_turf && src.target_turf && src.starting_turf.z == src.target_turf.z)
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
#endif

/datum/thrownthing/Destroy()
	SSthrowing.processing -= thrownthing
	SSthrowing.currentrun -= thrownthing
	thrownthing.throwing = null
	thrownthing = null
	thrower = null
	initial_target = null
	callback = null
	return ..()

///Defines the datum behavior on the thrownthing's qdeletion event.
/datum/thrownthing/proc/on_thrownthing_qdel(atom/movable/source, force)
	SIGNAL_HANDLER

	qdel(src)

/// Returns the thrower, or null
/datum/thrownthing/proc/get_thrower()
	. = thrower?.resolve()
	if(isnull(.))
		thrower = null

#ifdef DMRUN
/// Checks if AM can still perform continuous pixel throwing (ignoring AM.throwing itself).
/datum/thrownthing/proc/dmrun_can_pixel_throw(atom/movable/AM)
	if(!isturf(AM.loc) || AM.anchored || AM.currently_z_moving)
		return FALSE
	if(AM.bound_x < 0 || AM.bound_y < 0 || AM.bound_x + AM.bound_width > ICON_SIZE_X || AM.bound_y + AM.bound_height > ICON_SIZE_Y)
		return FALSE
	if(isliving(AM))
		var/mob/living/L = AM
		if(L.stat == DEAD || L.remote_control || L.incorporeal_move || L.buckled || L.has_buckled_mobs())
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
	var/pad = max((x0 == x1 && y0 == y1) ? 3 : 2, thrown_half)
	var/thrower_grace = max(16, thrown_half + 12)
	var/seg_dx = x1 - x0
	var/seg_dy = y1 - y0
	var/has_vel = (dmrun_vx || dmrun_vy)
	var/inc_angle = has_vel ? delta_to_angle(-dmrun_vx, -dmrun_vy) : null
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
			continue
		var/is_extra = (T != T0 && T != T1)
		for(var/atom/movable/obstacle as anything in T)
			if(obstacle == AM || QDELETED(obstacle))
				continue
			if(obstacle == thrower && (!ismob(AM) || dmrun_px_travelled < thrower_grace))
				continue
			if(ismob(obstacle) && (AM.pass_flags & PASSMOB) && (obstacle != actual_target))
				continue
			if(obstacle.pass_flags_self & LETPASSTHROW)
				continue
			if((obstacle in AM.buckled_mobs) || (AM in obstacle.buckled_mobs))
				continue
			var/is_border = dmrun_is_directional_border(obstacle)
			var/list/hit
			if(is_border)
				if(obstacle != actual_target)
					if(!obstacle.density)
						continue
					if(obstacle.CanPass(AM, obstacle.dir))
						continue
				hit = dmrun_ray_hits_atom_normal(x0, y0, x1, y1, obstacle, thrown_half > 16 ? thrown_half : 0, FALSE)
				if(!hit)
					continue
				if(is_extra && (hit[1] <= 0 || (seg_dx * hit[4] + seg_dy * hit[5] >= 0)))
					continue
				if(!is_extra && hit[1] == 0 && (seg_dx * hit[4] + seg_dy * hit[5] > 0))
					continue
			else
				var/is_oversized = dmrun_is_oversized_transform(obstacle)
				if(is_extra && thrown_half <= 16 && !is_oversized && !obstacle.step_x && !obstacle.step_y && !obstacle.pixel_x && !obstacle.pixel_y && !obstacle.pixel_w && !obstacle.pixel_z && obstacle.bound_width <= ICON_SIZE_X && obstacle.bound_height <= ICON_SIZE_Y)
					continue
				if(obstacle != actual_target)
					if(!obstacle.density)
						continue
					if(obstacle.CanPass(AM, get_dir(obstacle, AM) || REVERSE_DIR(init_dir)))
						continue
				var/obs_pad = pad
				if(iscarbon(obstacle) && isnum(inc_angle))
					var/mob/living/carbon/catch_carbon = obstacle
					if(catch_carbon.throw_mode && abs(closer_angle_difference(dir2angle(catch_carbon.dir), inc_angle)) <= 75)
						obs_pad += 6
				hit = dmrun_ray_hits_atom_normal(x0, y0, x1, y1, obstacle, obs_pad, TRUE)
				if(!hit)
					continue
			if(hit[1] < best_t || (hit[1] == best_t && obstacle == actual_target))
				best_t = hit[1]
				best_obstacle = obstacle
				best_hx = hit[2]
				best_hy = hit[3]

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
				if(!obstacle.density)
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
			if(hit[1] < best_t || (hit[1] == best_t && obstacle == actual_target))
				best_t = hit[1]
				best_obstacle = obstacle
				best_hx = hit[2]
				best_hy = hit[3]

	if(best_obstacle)
		return list(best_obstacle, best_t, best_hx, best_hy)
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

/// Smooth continuous pixel-space tick for thrown atoms.
/datum/thrownthing/proc/dmrun_pixel_tick(atom/movable/AM, atom/movable/actual_target, atom/thrower)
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
			finalize(TRUE, idle_hit[1])
			return

	if(last_move && world.time <= last_move)
		return
	var/dt = last_move ? clamp(world.time - last_move, world.tick_lag, MAX_TICKS_TO_MAKE_UP * world.tick_lag) : world.tick_lag
	last_move = world.time
	var/px_to_move = dt * speed * ICON_SIZE_ALL
	var/glide = DELAY_TO_GLIDE_SIZE(1 / speed)

	var/max_px = maxrange * ICON_SIZE_ALL
	var/has_grav = AM.has_gravity(AM.loc)
	var/stop_px = min(max_px, dmrun_target_dist)
	if(has_grav)
		if(dmrun_px_travelled >= stop_px)
			if(actual_target && !(actual_target.pass_flags_self & LETPASSTHROW) && dmrun_ray_hits_atom(dmrun_px, dmrun_py, dmrun_px, dmrun_py, actual_target, 4))
				finalize(TRUE, actual_target)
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
			var/cur_ix = dmrun_pixel_x(AM)
			var/cur_iy = dmrun_pixel_y(AM)
			if(isnum(cur_ix) && isnum(cur_iy))
				var/to_hit_dx = clamp(round(hit_hx, 1) - cur_ix, -15, 15)
				var/to_hit_dy = clamp(round(hit_hy, 1) - cur_iy, -15, 15)
				if((to_hit_dx || to_hit_dy) && abs(AM.step_x + to_hit_dx) < ICON_SIZE_X / 2 && abs(AM.step_y + to_hit_dy) < ICON_SIZE_Y / 2)
					dmrun_set_cell_step(AM, AM.step_x + to_hit_dx, AM.step_y + to_hit_dy)
			dmrun_px_travelled += step_len * hit_t
			dist_travelled = round(dmrun_px_travelled / ICON_SIZE_ALL)
			finalize(TRUE, hit_obs)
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

		if(dmrun_px_travelled > MAX_THROWING_DIST * ICON_SIZE_ALL)
			finalize()
			return

		has_grav = AM.has_gravity(AM.loc)
		if(has_grav && dmrun_px_travelled >= stop_px)
			if(actual_target && !(actual_target.pass_flags_self & LETPASSTHROW) && dmrun_ray_hits_atom(dmrun_px, dmrun_py, dmrun_px, dmrun_py, actual_target, 4))
				finalize(TRUE, actual_target)
				return
			finalize()
			return
#endif

/datum/thrownthing/proc/tick()
	var/atom/movable/AM = thrownthing
	if (!isturf(AM.loc) || !AM.throwing)
		finalize()
		return

	if(paused)
		delayed_time += world.time - last_move
		return

	var/atom/movable/actual_target = initial_target?.resolve()
	var/atom/thrower = get_thrower()

#ifdef DMRUN
	if(dmrun_pixel_active)
		if(dmrun_cell_movement_enabled() && dmrun_can_pixel_throw(AM))
			dmrun_pixel_tick(AM, actual_target, thrower)
			return
		dmrun_pixel_active = FALSE
		if(AM.step_x || AM.step_y)
			dmrun_set_cell_step(AM, 0, 0)
#endif

	if(dist_travelled) //to catch sneaky things moving on our tile while we slept
		for(var/atom/movable/obstacle as anything in get_turf(thrownthing))
			if(obstacle == thrownthing || (obstacle == thrower && !ismob(thrownthing)))
				continue
			if(ismob(obstacle) && thrownthing.pass_flags & PASSMOB && (obstacle != actual_target))
				continue
			if(obstacle.pass_flags_self & LETPASSTHROW)
				continue
			if (obstacle == actual_target || (obstacle.density && !(obstacle.flags_1 & ON_BORDER_1) && !(obstacle in AM.buckled_mobs) && !(AM in obstacle.buckled_mobs)))
				finalize(TRUE, obstacle)
				return

	var/atom/step

	last_move = world.time

	//calculate how many tiles to move, making up for any missed ticks.
	var/tilestomove = CEILING(min(((((world.time+world.tick_lag) - start_time + delayed_time) * speed) - (dist_travelled ? dist_travelled : -1)), speed*MAX_TICKS_TO_MAKE_UP) * (world.tick_lag * SSthrowing.wait), 1)
	while (tilestomove-- > 0)
#ifdef DMRUN
		if(dmrun_cell_movement_enabled() && !dist_travelled && AM.loc == target_turf && ismovable(actual_target) && actual_target != AM && actual_target != thrower && actual_target.loc == AM.loc && !(actual_target.pass_flags_self & LETPASSTHROW))
			finalize(TRUE, actual_target)
			return
#endif
		if ((dist_travelled >= maxrange || AM.loc == target_turf) && AM.has_gravity(AM.loc))
			finalize()
			return

#ifdef DMRUN
		if ((!dmrun_cell_movement_enabled() || AM.loc != target_turf) && dist_travelled <= max(dist_x, dist_y)) //if we haven't reached the target yet we home in on it, otherwise we use the initial direction
#else
		if (dist_travelled <= max(dist_x, dist_y)) //if we haven't reached the target yet we home in on it, otherwise we use the initial direction
#endif
			step = get_step(AM, get_dir(AM, target_turf))
		else
			step = get_step(AM, init_dir)

		if (!pure_diagonal && !diagonals_first) // not a purely diagonal trajectory and we don't want all diagonal moves to be done first
#ifdef DMRUN
			var/remaining_dist = dmrun_cell_movement_enabled() ? (round(max(dist_x, dist_y), 1) - dist_travelled) : (max(dist_x, dist_y) - dist_travelled)
			if (diagonal_error >= 0 && remaining_dist != 1) //we do a step forward unless we're right before the target
#else
			if (diagonal_error >= 0 && max(dist_x,dist_y) - dist_travelled != 1) //we do a step forward unless we're right before the target
#endif
				step = get_step(AM, dx)
			diagonal_error += (diagonal_error < 0) ? dist_x/2 : -dist_y

		if (!step) // going off the edge of the map makes get_step return null, don't let things go off the edge
			finalize()
			return

		if(!AM.Move(step, get_dir(AM, step), DELAY_TO_GLIDE_SIZE(1 / speed))) // we hit something during our move...
			if(AM.throwing) // ...but finalize() wasn't called on Bump() because of a higher level definition that doesn't always call parent.
				finalize()
			return

		dist_travelled++

		if(actual_target && !(actual_target.pass_flags_self & LETPASSTHROW) && actual_target.loc == AM.loc) // we crossed a movable with no density (e.g. a mouse or APC) we intend to hit anyway.
			finalize(TRUE, actual_target)
			return

		if (dist_travelled > MAX_THROWING_DIST)
			finalize()
			return

/datum/thrownthing/proc/finalize(hit = FALSE, target=null)
	set waitfor = FALSE
	//done throwing, either because it hit something or it finished moving
	if(!thrownthing)
		return
	thrownthing.throwing = null
	var/drift_force = speed
	if (isitem(thrownthing))
		var/obj/item/thrownitem = thrownthing
		drift_force *= WEIGHT_TO_NEWTONS(thrownitem.w_class)
#ifdef DMRUN
	var/thrown_scale = isliving(thrownthing) ? dmrun_mob_scale(thrownthing) : dmrun_effective_scale(thrownthing)
	var/impact_scale_mult = clamp(thrown_scale, 0.5, 2.5)
	drift_force *= impact_scale_mult
#endif

#ifdef DMRUN
	var/drift_angle = (dmrun_pixel_active && (dmrun_vx || dmrun_vy)) ? delta_to_angle(dmrun_vx, dmrun_vy) : delta_to_angle(dist_x, dist_y)
#else
	var/drift_angle = delta_to_angle(dist_x, dist_y)
#endif
	if (!hit)
		for (var/atom/movable/obstacle as anything in get_turf(thrownthing)) //looking for our target on the turf we land on.
			if (obstacle == target)
				hit = TRUE
				thrownthing.throw_impact(obstacle, src)
				if(QDELETED(thrownthing)) //throw_impact can delete things, such as glasses smashing
					return //deletion should already be handled by on_thrownthing_qdel()
				break
		if (!hit)
			thrownthing.throw_impact(get_turf(thrownthing), src)  // we haven't hit something yet and we still must, let's hit the ground.
			if(QDELETED(thrownthing)) //throw_impact can delete things, such as glasses smashing
				return //deletion should already be handled by on_thrownthing_qdel()
			thrownthing.newtonian_move(drift_angle, drift_force = drift_force)
	else
		thrownthing.newtonian_move(drift_angle, drift_force = drift_force)

	if(target)
		thrownthing.throw_impact(target, src)
		if(QDELETED(thrownthing)) //throw_impact can delete things, such as glasses smashing
			return //deletion should already be handled by on_thrownthing_qdel()
#ifdef DMRUN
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
#endif

	if (callback)
		callback.Invoke()
		// Same can happen in the callback
		if(QDELETED(thrownthing))
			return

	if(!thrownthing.currently_z_moving) // I don't think you can zfall while thrown but hey, just in case.
		var/turf/T = get_turf(thrownthing)
		T?.zFall(thrownthing)

	if(thrownthing)
		SEND_SIGNAL(thrownthing, COMSIG_MOVABLE_THROW_LANDED, src)
		var/turf/landed_turf = get_turf(thrownthing)
		if(landed_turf)
			SEND_SIGNAL(landed_turf, COMSIG_TURF_MOVABLE_THROW_LANDED, thrownthing)

	qdel(src)

#undef MAX_THROWING_DIST
#undef MAX_TICKS_TO_MAKE_UP
