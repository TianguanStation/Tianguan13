/// Decorator that requires the controller's pawn to be within range of a blackboard target.
/datum/bt_node/decorator/is_at_distance
	/// Blackboard key holding the atom to approach. Must be set on the subtype or via configure().
	var/target_key = null
	/// Minimum distance (inclusive) from target. 0 means no lower bound.
	var/min_distance = -1
	/// Maximum distance (inclusive) from target
	var/maximum_distance = -1
	/// If TRUE, also verifies target.IsReachableBy(pawn) before passing to child.
	var/require_reach = FALSE

/datum/bt_node/decorator/is_at_distance/check_condition(datum/ai_controller/controller)
	var/atom/target = controller.blackboard[target_key]
	if(QDELETED(target))
		return FALSE

	var/atom/movable/pawn = controller.pawn
#ifdef DMRUN
	var/pixel_mode = dmrun_cell_movement_enabled()
	var/dist = pixel_mode ? dmrun_pixel_dist_tiles(pawn, target) : get_dist(pawn, target)
	var/reachable = !require_reach || target.IsReachableBy(pawn)
	if(pixel_mode)
		var/max_ok = (maximum_distance == -1) || (dist <= maximum_distance + 0.5)
		var/min_ok = (min_distance <= 0) || (dist >= min_distance - 0.5)
		return max_ok && min_ok && reachable
#else
	var/dist = get_dist(pawn, target)
	var/reachable = !require_reach || target.IsReachableBy(pawn)
#endif

	return (maximum_distance == -1 || dist <= maximum_distance) && dist >= min_distance && reachable
