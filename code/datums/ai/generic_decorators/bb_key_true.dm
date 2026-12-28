/// Passes if the given blackboard key equals a true-ey value
/datum/bt_node/decorator/bb_key_true
	var/key

/datum/bt_node/decorator/bb_key_true/register_observe_signals(atom/pawn)
	if(!pawn || isnull(key))
		return FALSE
	RegisterSignals(pawn, list(COMSIG_AI_BLACKBOARD_KEY_SET(key), COMSIG_AI_BLACKBOARD_KEY_CLEARED(key)), PROC_REF(on_signal_changed))
	return TRUE

/datum/bt_node/decorator/bb_key_true/unregister_observe_signals(atom/pawn)
	if(pawn && !isnull(key))
		UnregisterSignal(pawn, list(COMSIG_AI_BLACKBOARD_KEY_SET(key), COMSIG_AI_BLACKBOARD_KEY_CLEARED(key)))

/datum/bt_node/decorator/bb_key_true/check_condition(datum/ai_controller/controller)
	var/result = controller.blackboard[key]
	return !!result
