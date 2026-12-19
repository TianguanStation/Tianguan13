///Forced directional movement, but with a twist
///Let's block pressure and client movements while doing it so we can't be interrupted
///Supports spinning on each move, for lube related reasons
/datum/component/force_move
#ifdef DMRUN
	/// Continuous pixel slide velocity components (pixels per decisecond).
	var/tmp/dmrun_vx = 0
	var/tmp/dmrun_vy = 0
	/// Fractional sub-pixel displacement remainders carried across ticks.
	var/tmp/dmrun_rx = 0
	var/tmp/dmrun_ry = 0
	/// Remaining slide distance budget in pixels.
	var/tmp/dmrun_rem_px = 0
	/// TRUE when sliding via SLIDE_ICE (near-zero friction while overlapping ice turfs).
	var/tmp/dmrun_slide_ice = FALSE
	/// Whether to spin every tile traveled while sliding.
	var/tmp/dmrun_spin = FALSE
	/// Pixel distance accumulated toward the next spin visual.
	var/tmp/dmrun_spin_accum = 0
	/// TRUE while processing in continuous pixel slide mode.
	var/tmp/dmrun_pixel_active = FALSE
#endif

/datum/component/force_move/Initialize(atom/target, spin, slide_dx = 0, slide_dy = 0, is_ice = FALSE, slide_tiles = 0)
	if(!target || !ismob(parent))
		return COMPONENT_INCOMPATIBLE

	var/mob/mob_parent = parent
#ifdef DMRUN
	if(dmrun_cell_movement_enabled() && mob_parent.dmrun_can_pixel_move())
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
		if(ulen > 0)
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
			return
#endif
	var/dist = get_dist(mob_parent, target)
	var/datum/move_loop/loop = GLOB.move_manager.move_towards(mob_parent, target, delay = 1, timeout = dist)
	if(!loop)
		return COMPONENT_INCOMPATIBLE
	RegisterSignal(mob_parent, COMSIG_MOB_CLIENT_PRE_LIVING_MOVE, PROC_REF(stop_move))
	RegisterSignal(mob_parent, COMSIG_ATOM_PRE_PRESSURE_PUSH, PROC_REF(stop_pressure))
	if(spin)
		RegisterSignal(loop, COMSIG_MOVELOOP_POSTPROCESS, PROC_REF(slip_spin))
	RegisterSignal(loop, COMSIG_QDELETING, PROC_REF(loop_ended))

#ifdef DMRUN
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
#endif

/datum/component/force_move/proc/stop_move(datum/source)
	SIGNAL_HANDLER
	return COMSIG_MOB_CLIENT_BLOCK_PRE_LIVING_MOVE

/datum/component/force_move/proc/stop_pressure(datum/source)
	SIGNAL_HANDLER
	return COMSIG_ATOM_BLOCKS_PRESSURE

/datum/component/force_move/proc/slip_spin(datum/source)
	SIGNAL_HANDLER
	var/mob/mob_parent = parent
	mob_parent.spin(1, 1)

/datum/component/force_move/proc/loop_ended(datum/source)
	SIGNAL_HANDLER
	if(QDELETED(src))
		return
	qdel(src)



