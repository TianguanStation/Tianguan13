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
	// DMRUN HOOK
	if(dmrun_try_pixel_init(mob_parent, target, spin, slide_dx, slide_dy, is_ice, slide_tiles))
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



