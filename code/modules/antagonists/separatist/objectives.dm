/datum/objective/destroy_nation
	name = "nation destruction"
	explanation_text = "Make sure no member of the enemy nation escapes alive!"
	team_explanation_text = "Make sure no member of the enemy nation escapes alive!"
	var/datum/team/nation/target_team

/datum/objective/destroy_nation/New(text, target_department)
	. = ..()
	target_team = target_department
	update_explanation_text()

/datum/objective/destroy_nation/Destroy()
	target_team = null
	. = ..()


/datum/objective/destroy_nation/update_explanation_text()
	. = ..()
	if(target_team)
		explanation_text = LANG("manual.obj2_separatist_destroy_nation", list(target_team, target_team.department.department_name))
	else
		explanation_text = LANG("manual.obj2_free_objective", null)

/datum/objective/destroy_nation/check_completion()
	if(!target_team)
		return TRUE

	for(var/datum/antagonist/separatist/separatist_datum in GLOB.antagonists)
		if(separatist_datum.nation.department != target_team.department) //a separatist, but not one part of the department we need to destroy
			continue
		var/datum/mind/target = separatist_datum.owner
		if(target && considered_alive(target) && (target.current.onCentCom() || target.current.onSyndieBase()))
			return FALSE //at least one member got away
	return TRUE

/datum/objective/separatist_fluff

/datum/objective/separatist_fluff/New(text, nation_name)
	explanation_text = pick(list(
		LANG("manual.obj2_separatist_fluff_tax", list(nation_name)),
		LANG("manual.obj2_separatist_fluff_statues", list(nation_name)),
		LANG("manual.obj2_separatist_fluff_bling", list(nation_name)),
		LANG("manual.obj2_separatist_fluff_paragon", list(nation_name)),
		LANG("manual.obj2_separatist_fluff_reinforce", list(nation_name)),
		LANG("manual.obj2_separatist_fluff_offgrid", list(nation_name)),
		LANG("manual.obj2_separatist_fluff_flypeople", list(nation_name)),
		LANG("manual.obj2_separatist_fluff_protectors", list(nation_name)),
		LANG("manual.obj2_separatist_fluff_arms", list(nation_name)),
	))
	..()

/datum/objective/separatist_fluff/check_completion()
	return TRUE

/datum/objective/united_nations
	explanation_text = "Maintain the peace on the station. Ensure every nation has a delegate alive by the end of the round."
	team_explanation_text = "Maintain the peace on the station. Ensure every nation has a delegate alive by the end of the round."

/datum/objective/united_nations/check_completion()
	var/list/all_separatists = list()
	var/list/alive_separatists = list()

	for(var/datum/team/nation/separatist_team in GLOB.antagonist_teams)
		all_separatists |= separatist_team.department
		for(var/datum/mind/separatist as anything in separatist_team.members)
			if(considered_escaped(separatist))
				alive_separatists |= separatist_team.department
				break

	return length(all_separatists) == length(alive_separatists)
