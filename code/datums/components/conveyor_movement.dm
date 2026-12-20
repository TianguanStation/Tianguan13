//Make a component to do things like gravity/flying checks
///Manages the loop caused by being on a conveyor belt
///Prevents movement while you're floating, etc
///Takes the direction to move, delay between steps, and time before starting to move as arguments
/datum/component/convey
	var/living_parent = FALSE
	var/speed
	var/current_rotation

/datum/component/convey/Initialize(direction, speed, start_delay)
	if(!ismovable(parent))
		return COMPONENT_INCOMPATIBLE

	living_parent = isliving(parent)
	src.speed = speed
	if(!start_delay)
		start_delay = speed
	var/atom/movable/moving_parent = parent
	var/datum/move_loop/loop = GLOB.move_manager.move(moving_parent, direction, delay = start_delay, subsystem = SSconveyors, flags = MOVEMENT_LOOP_IGNORE_PRIORITY | MOVEMENT_LOOP_OUTSIDE_CONTROL | MOVEMENT_LOOP_NO_DIR_UPDATE)
	RegisterSignal(loop, COMSIG_MOVELOOP_PREPROCESS_CHECK, PROC_REF(should_move))
	RegisterSignal(loop, COMSIG_QDELETING, PROC_REF(loop_ended))
	RegisterSignal(loop, COMSIG_MOVELOOP_POSTPROCESS, PROC_REF(special_rotate))

/datum/component/convey/proc/should_move(datum/move_loop/source)
	SIGNAL_HANDLER
	source.delay = speed //We use the default delay
	if(living_parent)
		var/mob/living/moving_mob = parent
		if((moving_mob.movement_type & MOVETYPES_NOT_TOUCHING_GROUND) && !IS_UNCONSCIOUS_OR_CRIT(moving_mob))
			return MOVELOOP_SKIP_STEP
	var/atom/movable/moving_parent = parent
	if(moving_parent.anchored || !moving_parent.has_gravity())
		return MOVELOOP_SKIP_STEP
	var/obj/machinery/conveyor/belt = locate() in moving_parent.loc
	if(!belt || belt.operating == 0)
		return MOVELOOP_SKIP_STEP
	if(!ISDIAGONALDIR(belt.dir))
		current_rotation = null
	else
		current_rotation = belt.operating * -90 // belt.operating will be CONVEYOR_FORWARD or CONVEYOR_BACKWARD, 1 or -1
		if(belt.inverted ^ belt.flipped)
			current_rotation = -current_rotation
#ifdef DMRUN
	if(dmrun_cell_movement_enabled() && moving_parent.dmrun_can_pixel_move() && length(moving_parent.loc.contents) <= 30)
		var/move_dir = belt.movedir
		if(move_dir)
			var/belt_delay = max(belt.speed * 1 SECONDS, world.tick_lag)
			speed = belt_delay
			source.delay = belt_delay
			if(istype(source, /datum/move_loop/move))
				var/datum/move_loop/move/move_source = source
				move_source.direction = move_dir
			var/step_dt = world.tick_lag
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
					return MOVELOOP_SKIP_STEP
				if(moved)
					source.dmrun_interval = step_dt
					if(old_rotation && moving_parent.loc != old_turf)
						moving_parent.setDir(turn(moving_parent.dir, old_rotation))
			return MOVELOOP_SKIP_STEP
#endif

/datum/component/convey/proc/special_rotate(datum/move_loop/source, result)
	SIGNAL_HANDLER
	if(result == MOVELOOP_SUCCESS && current_rotation)
		var/atom/movable/turning_parent = parent
		turning_parent.setDir(turn(turning_parent.dir, current_rotation))

/datum/component/convey/proc/loop_ended(datum/source)
	SIGNAL_HANDLER
	if(QDELETED(src))
		return
	qdel(src)
