
/datum/quirk
	/// special case logic for quirks that don't quite handle being transferred properly
	var/cleanup = TRUE

/// Remove any quirks that the client's prefs do not have, and apply any new ones
/datum/controller/subsystem/processing/quirks/proc/OverrideQuirks(mob/living/user, client/applied_client, spawn_items = TRUE)
	apply_quirk_overrides(user, applied_client.prefs.all_quirks, applied_client, spawn_items)

/datum/controller/subsystem/processing/quirks/proc/apply_quirk_overrides(mob/living/user, list/required_quirks, client/applied_client, spawn_items = TRUE)
	var/list/present_quirks = list()
	for(var/datum/quirk/quirk in user.quirks)
		present_quirks[initial(quirk.name)] = TRUE
		quirk.cleanup = FALSE
		quirk.remove_from_current_holder(TRUE)

	for(var/quirk_name in required_quirks)
		var/existing_quirk = present_quirks[quirk_name]
		var/quirk_type = quirks[quirk_name]
		// TIANGUAN EDIT ADDITION START - QUIRK_REMOVED_MIGRATION
		// 老存档里可能残留已被删除（或 hidden_quirk）的特质名：registry 里取不到类型时
		// 下面 new quirk_type 会踩空报错。这里跳过即可 —— 真正把名字从存档里清掉是
		// AssignQuirks() 的职责（它会对无效名字 stack_trace 并保存）。
		if(!ispath(quirk_type))
			continue
		// TIANGUAN EDIT ADDITION END
		var/datum/quirk/quirk = new quirk_type
		if (!spawn_items)
			quirk.set_item_giving_paused(TRUE)
		quirk.add_to_holder(user, existing_quirk, applied_client)
		quirk.set_item_giving_paused(FALSE)
