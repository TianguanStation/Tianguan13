///The most brain-dead type of movement, bee-line to the target with no concern of whats in front of us.
/datum/ai_movement/dumb
	max_pathing_attempts = 16

///Put your movement behavior in here!
/datum/ai_movement/dumb/start_moving_towards(datum/ai_controller/controller, atom/current_movement_target, min_distance, delay_override)
	. = ..()
	if(!.)
		return FALSE
	var/atom/movable/moving = controller.pawn
	var/delay = delay_override || controller.movement_delay
	var/datum/move_loop/loop = GLOB.move_manager.move_towards_legacy(moving, current_movement_target, delay, subsystem = SSai_movement, extra_info = controller)
	RegisterSignal(loop, COMSIG_MOVELOOP_PREPROCESS_CHECK, PROC_REF(pre_move))
	RegisterSignal(loop, COMSIG_MOVELOOP_POSTPROCESS, PROC_REF(post_move))


/datum/ai_movement/dumb/update_movement_target(datum/ai_controller/controller, atom/new_target)
	. = ..()
	var/datum/move_loop/has_target/loop = GLOB.move_manager.processing_on(controller.pawn, SSai_movement)
	if(loop)
		loop.target = new_target

/datum/ai_movement/dumb/allowed_to_move(datum/move_loop/has_target/source)
	var/turf/target_turf = get_step_towards(source.moving, source.target)
#ifdef DMRUN
	if(dmrun_cell_movement_enabled() && source.moving && source.target && !QDELETED(source.target))
		var/turf/moving_turf = get_turf(source.moving)
		var/turf/goal_turf = get_turf(source.target)
		if(moving_turf && moving_turf == goal_turf)
			var/pdir = dmrun_pixel_dir(source.moving, source.target)
			target_turf = (pdir ? get_step(moving_turf, pdir) : null) || moving_turf
		else if(moving_turf && get_dist(source.moving, source.target) == 1 && target_turf == goal_turf && !isarea(source.target) && !source.target.Adjacent(source.moving))
			if(moving_turf.can_cross_safely(source.moving))
				return ..()
#endif
	if(!target_turf?.can_cross_safely(source.moving))
		return FALSE
	return ..()
