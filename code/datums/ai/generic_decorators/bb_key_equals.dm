/// Passes if the given blackboard key equals the expected value.
/datum/bt_node/decorator/bb_key_equals
	var/key
	var/value

/datum/bt_node/decorator/bb_key_equals/register_observe_signals(atom/pawn)
	if(!pawn || isnull(key))
		return FALSE
	RegisterSignals(pawn, list(COMSIG_AI_BLACKBOARD_KEY_SET(key), COMSIG_AI_BLACKBOARD_KEY_CLEARED(key)), PROC_REF(on_signal_changed))
	return TRUE

/datum/bt_node/decorator/bb_key_equals/unregister_observe_signals(atom/pawn)
	if(pawn && !isnull(key))
		UnregisterSignal(pawn, list(COMSIG_AI_BLACKBOARD_KEY_SET(key), COMSIG_AI_BLACKBOARD_KEY_CLEARED(key)))

/datum/bt_node/decorator/bb_key_equals/check_condition(datum/ai_controller/controller)
	return bb_key_equals(controller, key, value)
