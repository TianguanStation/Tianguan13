/// Passes if the given blackboard key holds a number >= minimum. Returns FAILURE if the key is unset or below minimum.
/datum/bt_node/decorator/bb_key_at_least
	var/key
	var/minimum

/datum/bt_node/decorator/bb_key_at_least/register_observe_signals(atom/pawn)
	if(!pawn || isnull(key))
		return FALSE
	RegisterSignals(pawn, list(COMSIG_AI_BLACKBOARD_KEY_SET(key), COMSIG_AI_BLACKBOARD_KEY_CLEARED(key)), PROC_REF(on_signal_changed))
	return TRUE

/datum/bt_node/decorator/bb_key_at_least/unregister_observe_signals(atom/pawn)
	if(pawn && !isnull(key))
		UnregisterSignal(pawn, list(COMSIG_AI_BLACKBOARD_KEY_SET(key), COMSIG_AI_BLACKBOARD_KEY_CLEARED(key)))

/datum/bt_node/decorator/bb_key_at_least/check_condition(datum/ai_controller/controller)
	var/value = controller.blackboard[key]
	return !isnull(value) && value >= minimum
