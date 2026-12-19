/// Finds the open turf furthest from the keyed target and stores it, used to pick an escape destination.
/// Returns INSTANT SUCCESS if a turf is found, INSTANT FAILURE if none are available.
/datum/bt_node/ai_behavior/find_furthest_turf_from_target
	/// Blackboard key holding the atom to flee from.
	var/target_key
	/// Blackboard key to store the chosen turf in.
	var/set_key
	/// How many tiles outward from the target to scan.
	var/range = 2

/datum/bt_node/ai_behavior/find_furthest_turf_from_target/perform(seconds_per_tick, datum/ai_controller/controller)
	var/mob/living/living_target = controller.blackboard[target_key]
	if(QDELETED(living_target))
		return AI_BEHAVIOR_INSTANT | AI_BEHAVIOR_FAILED

	var/best_distance = 0
	var/turf/chosen_turf
#ifdef DMRUN
	var/pixel_mode = dmrun_cell_movement_enabled()
#endif
	for(var/turf/open/potential_destination in oview(range, living_target))
		if(potential_destination.is_blocked_turf())
			continue
#ifdef DMRUN
		var/new_distance = pixel_mode ? dmrun_pixel_dist_tiles(potential_destination, living_target) : get_dist(potential_destination, living_target)
#else
		var/new_distance = get_dist(potential_destination, living_target)
#endif
		if(new_distance > best_distance)
			chosen_turf = potential_destination
			best_distance = new_distance
#ifdef DMRUN
		if(!pixel_mode && best_distance == range)
			break // already at the furthest possible distance
#else
		if(best_distance == range)
			break // already at the furthest possible distance
#endif

	if(isnull(chosen_turf))
		return AI_BEHAVIOR_INSTANT | AI_BEHAVIOR_FAILED

	controller.set_blackboard_key(set_key, chosen_turf)
	return AI_BEHAVIOR_INSTANT | AI_BEHAVIOR_SUCCEEDED
