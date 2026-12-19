/// Amount of time to wait before executing attack if not specified
#define DEFAULT_ATTACK_DELAY (0.4 SECONDS)

/// Perform a melee attack on the target specified.
/datum/bt_node/ai_behavior/basic_melee_attack
	var/target_key
	var/targeting_strategy = BB_TARGETING_STRATEGY
	var/hiding_location_key

/datum/bt_node/ai_behavior/basic_melee_attack/setup(datum/ai_controller/controller)
	. = ..()


	if(!ispath(targeting_strategy))
		targeting_strategy = controller.blackboard[targeting_strategy]

	if(!targeting_strategy)
		CRASH("No targeting strategy was supplied in the blackboard for [controller.pawn]")
	var/atom/target = controller.blackboard[hiding_location_key] || controller.blackboard[target_key]
	if(QDELETED(target))
		return FALSE

/datum/bt_node/ai_behavior/basic_melee_attack/perform(seconds_per_tick, datum/ai_controller/controller)
	var/atom/target = controller.blackboard[target_key]
	if (isnull(target))
		return AI_BEHAVIOR_INSTANT | AI_BEHAVIOR_FAILED
	if (!target.IsReachableBy(controller.pawn))
		controller.clear_blackboard_key(BB_BASIC_MOB_MELEE_COOLDOWN_TIMER)
		return AI_BEHAVIOR_INSTANT | AI_BEHAVIOR_FAILED

	var/can_attack_time = controller.blackboard[BB_BASIC_MOB_MELEE_COOLDOWN_TIMER]
	if (isnull(can_attack_time))
		var/blackboard_delay = controller.blackboard[BB_BASIC_MOB_MELEE_DELAY]
		var/attack_delay = isnull(blackboard_delay) ? DEFAULT_ATTACK_DELAY : blackboard_delay
		controller.set_blackboard_key(BB_BASIC_MOB_MELEE_COOLDOWN_TIMER, world.time + attack_delay)
		return AI_BEHAVIOR_INSTANT | AI_BEHAVIOR_FAILED
	if (can_attack_time > world.time)
		return AI_BEHAVIOR_INSTANT | AI_BEHAVIOR_FAILED

	if (isliving(controller.pawn))
		var/mob/living/pawn = controller.pawn
		if (world.time < pawn.next_move)
			return AI_BEHAVIOR_INSTANT | AI_BEHAVIOR_FAILED

	var/datum/targeting_strategy/strategy = GET_TARGETING_STRATEGY(targeting_strategy)
	if(!strategy.is_valid_target(controller.pawn, target, controller = controller))
		controller.clear_blackboard_key(target_key)
		return AI_BEHAVIOR_INSTANT | AI_BEHAVIOR_FAILED

	var/hiding_target = strategy.find_hidden_mobs(controller.pawn, target) //If this is valid, theyre hidden in something!

	controller.set_blackboard_key(hiding_location_key, hiding_target)

	var/atom/final_target = hiding_target || target
	INVOKE_ASYNC(controller, TYPE_PROC_REF(/datum/ai_controller, ai_interact), final_target, TRUE)
	return AI_BEHAVIOR_DELAY | AI_BEHAVIOR_SUCCEEDED

/// Single-hit variant: terminates after one successful attack and always clears the target key.
/datum/bt_node/ai_behavior/basic_melee_attack/interact_once

/datum/bt_node/ai_behavior/basic_melee_attack/interact_once/finish_action(datum/ai_controller/controller, succeeded)
	. = ..()
	controller.clear_blackboard_key(target_key)

//Basic ranged attack behavior
/datum/bt_node/ai_behavior/basic_ranged_attack
	var/target_key
	var/targeting_strategy = BB_TARGETING_STRATEGY
	var/hiding_location_key
	time_between_perform = 0.6 SECONDS
	/// Max range at which we can fire. Make sure your movement actually gets you this close please
	var/max_range = 9
	/// Avoid shooting through friendlies.
	var/avoid_friendly_fire = FALSE

/datum/bt_node/ai_behavior/basic_ranged_attack/setup(datum/ai_controller/controller)
	. = ..()
	if(HAS_TRAIT(controller.pawn, TRAIT_HANDS_BLOCKED))
		return FALSE
	var/atom/target = controller.blackboard[hiding_location_key] || controller.blackboard[target_key]
	if(QDELETED(target))
		return FALSE
	return TRUE

/datum/bt_node/ai_behavior/basic_ranged_attack/perform(seconds_per_tick, datum/ai_controller/controller)
	var/mob/living/basic/basic_mob = controller.pawn
	var/atom/target = controller.blackboard[target_key]

	if(!ispath(targeting_strategy))
		targeting_strategy = controller.blackboard[targeting_strategy]

	var/datum/targeting_strategy/strategy = GET_TARGETING_STRATEGY(targeting_strategy)

	var/atom/hiding_target = strategy.find_hidden_mobs(basic_mob, target)
	var/atom/final_target = hiding_target ? hiding_target : target
	controller.set_blackboard_key(hiding_location_key, hiding_target)

	if(!can_see(basic_mob, final_target, max_range))
		return AI_BEHAVIOR_INSTANT | AI_BEHAVIOR_FAILED

	if(avoid_friendly_fire && check_friendly_in_path(basic_mob, target, strategy))
		adjust_position(basic_mob, target)
		return AI_BEHAVIOR_INSTANT | AI_BEHAVIOR_FAILED

	basic_mob.RangedAttack(final_target)
	return AI_BEHAVIOR_DELAY | AI_BEHAVIOR_SUCCEEDED

/datum/bt_node/ai_behavior/basic_ranged_attack/proc/check_friendly_in_path(mob/living/source, atom/target, datum/targeting_strategy/targeting_strategy)
	var/list/turfs_list = calculate_trajectory(source, target)
#ifdef DMRUN
	var/pixel_ray = dmrun_cell_movement_enabled()
	var/x1 = pixel_ray ? dmrun_pixel_x(source) : null
	var/y1 = pixel_ray ? dmrun_pixel_y(source) : null
	var/x2 = pixel_ray ? dmrun_pixel_x(target) : null
	var/y2 = pixel_ray ? dmrun_pixel_y(target) : null
	if(isnull(x1) || isnull(y1) || isnull(x2) || isnull(y2))
		pixel_ray = FALSE
#endif
	for(var/turf/possible_turf as anything in turfs_list)
		for(var/mob/living/potential_friend in possible_turf)
			if(potential_friend == source || potential_friend == target)
				continue
			if(!targeting_strategy.is_valid_target(source, potential_friend))
#ifdef DMRUN
				if(pixel_ray && !dmrun_ray_hits_atom(x1, y1, x2, y2, potential_friend))
					continue
#endif
				return TRUE
	return FALSE

/datum/bt_node/ai_behavior/basic_ranged_attack/proc/adjust_position(mob/living/living_pawn, atom/target)
	var/turf/our_turf = get_turf(living_pawn)
	var/list/possible_turfs = list()
#ifdef DMRUN
	var/pixel_mode = dmrun_cell_movement_enabled()
	var/cur_dist = pixel_mode ? dmrun_pixel_dist_tiles(living_pawn, target) : get_dist(living_pawn, target)
#else
	var/cur_dist = get_dist(living_pawn, target)
#endif
	for(var/direction in GLOB.alldirs)
		var/turf/target_turf = get_step(our_turf, direction)
		if(isnull(target_turf))
			continue
#ifdef DMRUN
		var/step_dist = pixel_mode ? dmrun_pixel_dist_tiles(target_turf, target) : get_dist(target_turf, target)
#else
		var/step_dist = get_dist(target_turf, target)
#endif
		if(target_turf.is_blocked_turf() || step_dist > cur_dist)
			continue
		possible_turfs += target_turf
	if(!length(possible_turfs))
		return
	var/turf/picked_turf = get_closest_atom(/turf, possible_turfs, target)
	var/step_dir = get_dir(living_pawn, picked_turf)
#ifdef DMRUN
	if(pixel_mode && living_pawn.dmrun_can_pixel_move())
		if(living_pawn.glide_size <= 0)
			living_pawn.set_glide_size(DELAY_TO_GLIDE_SIZE(max(living_pawn.cached_multiplicative_slowdown || 2, 2)))
		living_pawn.dmrun_step_direction(step_dir, rand(12, 24))
		return
#endif
	step(living_pawn, step_dir)

/datum/bt_node/ai_behavior/basic_ranged_attack/proc/calculate_trajectory(mob/living/source, atom/target)
	var/list/turf_list = get_line(source, target)
	var/list_length = length(turf_list) - 1
	for(var/i in 1 to list_length)
		var/turf/current_turf = turf_list[i]
		var/turf/next_turf = turf_list[i+1]
		var/direction_to_turf = get_dir(current_turf, next_turf)
		if(!ISDIAGONALDIR(direction_to_turf))
			continue
		for(var/cardinal_direction in GLOB.cardinals)
			if(cardinal_direction & direction_to_turf)
				turf_list += get_step(current_turf, cardinal_direction)
	turf_list -= get_turf(source)
	turf_list -= get_turf(target)
	return turf_list

/datum/bt_node/ai_behavior/basic_ranged_attack/avoid_friendly_fire
	avoid_friendly_fire = TRUE

#undef DEFAULT_ATTACK_DELAY
