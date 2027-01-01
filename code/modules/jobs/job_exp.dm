GLOBAL_LIST_EMPTY(exp_to_update)
GLOBAL_PROTECT(exp_to_update)

/// Whether this job's configured playtime requirement(s) are currently enforced.
/datum/job/proc/is_xp_locked()
	if(length(playtime_requirements))
		return CONFIG_GET(flag/use_exp_restrictions_heads) || CONFIG_GET(flag/use_exp_restrictions_other)
	if(!exp_requirements)
		return FALSE
	if(exp_required_type_department && CONFIG_GET(flag/use_exp_restrictions_heads))
		return TRUE
	if(exp_required_type && CONFIG_GET(flag/use_exp_restrictions_other))
		return TRUE
	return FALSE

// Procs
/datum/job/proc/required_playtime_remaining(client/C)
	if(!C)
		return 0
	if(!CONFIG_GET(flag/use_exp_tracking))
		return 0
	if(!SSdbcore.Connect())
		return 0
	if(!is_xp_locked())
		return 0
	if(CONFIG_GET(flag/use_exp_restrictions_admin_bypass) && check_rights_for(C,R_ADMIN))
		return 0
	var/isexempt = C.prefs.db_flags & DB_FLAG_EXEMPT
	if(isexempt)
		return 0
	// BUBBER EDIT START - Job exemption
	if(is_job_exempt_from(C.ckey, title))
		return 0
	// BUBBER EDIT END
	var/remaining = 0
	for(var/list/requirement as anything in get_playtime_requirements())
		remaining += get_playtime_requirement_remaining(C, requirement)
	return remaining

/// Returns the full list of playtime requirements for this job as list(experience_type, minutes).
/// A job with playtime_requirements set uses those instead of the legacy single requirement.
/datum/job/proc/get_playtime_requirements()
	if(length(playtime_requirements))
		return playtime_requirements
	var/required_type = get_exp_req_type()
	var/required_amount = get_exp_req_amount()
	if(!required_type || required_amount <= 0)
		return list()
	return list(list(required_type, required_amount))

/datum/job/proc/get_playtime_requirement_remaining(client/C, list/requirement)
	if(!C || !C.prefs)
		return 0
	return get_playtime_requirement_remaining_from_exp(C.prefs.exp, requirement)

/// Returns how many minutes remain for a single playtime requirement.
/// Requirement entries are list(experience_type, required_minutes).
/proc/calc_playtime_requirement_remaining_from_exp(list/exp_map, list/requirement, exclude_job_type)
	if(!islist(requirement) || length(requirement) < 2)
		return 0
	var/required = requirement[2]
	if(!isnum(required))
		return 0
	var/have = get_playtime_minutes_from_exp(exp_map, requirement[1], exclude_job_type)
	return max(0, required - have)

/datum/job/proc/get_playtime_requirement_remaining_from_exp(list/exp_map, list/requirement)
	if(!islist(requirement) || length(requirement) < 2)
		return 0
	return calc_playtime_requirement_remaining_from_exp(exp_map, requirement, get_exp_excluded_job(requirement[1]))

/datum/job/proc/get_missing_playtime_requirements(client/C)
	if(!C || !C.prefs)
		return list()
	return get_missing_playtime_requirements_from_exp(C.prefs.exp)

/datum/job/proc/get_missing_playtime_requirements_from_exp(list/exp_map)
	var/list/missing = list()
	for(var/list/requirement as anything in get_playtime_requirements())
		var/remaining = get_playtime_requirement_remaining_from_exp(exp_map, requirement)
		if(remaining <= 0)
			continue
		missing += list(list(
			"experience_type" = requirement[1],
			"required_playtime" = remaining,
			"requirement_text" = get_playtime_requirement_text(requirement[1], remaining),
		))
	return missing

/// Localized display label for an experience type or job title used by a playtime requirement.
/proc/get_playtime_requirement_type_label(experience_type)
	if(experience_type == EXP_TYPE_CREW)
		return LANG("manual.job_playtime_type_crew", null)
	if(experience_type == EXP_TYPE_LIVING)
		return LANG("manual.job_playtime_type_living", null)
	return lang_localize_job_title(experience_type)

/proc/get_playtime_requirement_text(experience_type, remaining)
	var/required_hours = ceil(remaining / 60)
	return LANG("manual.job_playtime_requirement_line", list(required_hours, get_playtime_requirement_type_label(experience_type)))


/datum/job/proc/get_exp_req_amount()
	if(exp_required_type_department)
		var/uerhh = CONFIG_GET(number/use_exp_restrictions_heads_hours)
		if(uerhh)
			return uerhh * 60
	return exp_requirements


/datum/job/proc/get_exp_req_type()
	if(exp_required_type_department && CONFIG_GET(flag/use_exp_restrictions_heads_department))
		return exp_required_type_department
	return exp_required_type


/// Optional job path to exclude from this particular qualification, without changing department totals.
/datum/job/proc/get_exp_excluded_job(experience_type)
	return null

/// Sums a role-time map over an experience category (Crew, a department, etc.).
/proc/calc_exp_type_from_exp(list/exp_map, exptype, exclude_job_type)
	if(!islist(exp_map))
		return -1
	var/list/job_list = SSjob.experience_jobs_map[exptype]
	if(!job_list)
		return -1
	. = 0
	for(var/datum/job/job as anything in job_list)
		if(exclude_job_type && istype(job, exclude_job_type))
			continue
		. += exp_map_value_to_minutes(exp_map[job.title])

/proc/exp_map_value_to_minutes(value)
	if(isnum(value))
		return max(0, value)
	if(istext(value))
		return max(0, text2num(value) || 0)
	return 0

/client/proc/calc_exp_type(exptype, exclude_job_type)
	return calc_exp_type_from_exp(prefs?.exp, exptype, exclude_job_type)

/// Returns tracked minutes for a playtime requirement: a job title, an experience category,
/// or total Living playtime.
/proc/get_playtime_minutes_from_exp(list/exp_map, experience_type, exclude_job_type)
	if(!islist(exp_map))
		return 0
	if(experience_type == EXP_TYPE_LIVING)
		return exp_map_value_to_minutes(exp_map[EXP_TYPE_LIVING])
	if(SSjob.experience_jobs_map[experience_type])
		return max(0, calc_exp_type_from_exp(exp_map, experience_type, exclude_job_type))
	return exp_map_value_to_minutes(exp_map[experience_type])


/client/proc/get_exp_living(pure_numeric = FALSE)
	if(!prefs.exp || !prefs.exp[EXP_TYPE_LIVING])
		return pure_numeric ? 0 : "No data"
	var/exp_living = text2num(prefs.exp[EXP_TYPE_LIVING])
	return pure_numeric ? exp_living : get_exp_format(exp_living)

/proc/get_exp_format(expnum)
	if(expnum > 60)
		return num2text(round(expnum / 60)) + "h"
	else if(expnum > 0)
		return num2text(expnum) + "m"
	else
		return "0h"

/datum/controller/subsystem/blackbox/proc/update_exp(mins)
	if(!SSdbcore.Connect())
		return -1
	for(var/client/L in GLOB.clients)
		if(L.is_afk())
			continue
		L.update_exp_list(mins)
		L.update_living_minutes(mins) // BUBBER EDIT BEGIN - Voting timers

/datum/controller/subsystem/blackbox/proc/update_exp_db()
	set waitfor = FALSE
	var/list/old_minutes = GLOB.exp_to_update
	GLOB.exp_to_update = null
	SSdbcore.MassInsert(format_table_name("role_time"), old_minutes, duplicate_key = "ON DUPLICATE KEY UPDATE minutes = minutes + VALUES(minutes)")

//resets a client's exp to what was in the db.
/client/proc/set_exp_from_db()
	if(!CONFIG_GET(flag/use_exp_tracking))
		return -1
	if(!SSdbcore.Connect())
		return -1
	var/datum/db_query/exp_read = SSdbcore.NewQuery(
		"SELECT job, minutes FROM [format_table_name("role_time")] WHERE ckey = :ckey",
		list("ckey" = ckey)
	)
	if(!exp_read.Execute(async = TRUE))
		qdel(exp_read)
		return -1
	var/list/play_records = list()
	while(exp_read.NextRow())
		play_records[exp_read.item[1]] = text2num(exp_read.item[2])
	qdel(exp_read)

	for(var/rtype in SSjob.name_occupations)
		if(!play_records[rtype])
			play_records[rtype] = 0
	for(var/rtype in GLOB.exp_specialmap)
		if(!play_records[rtype])
			play_records[rtype] = 0

	prefs.exp = play_records

//updates player db flags
/client/proc/update_flag_db(newflag, state = FALSE)

	if(!SSdbcore.Connect())
		return -1

	if(!set_db_player_flags())
		return -1

	if((prefs.db_flags & newflag) && !state)
		prefs.db_flags &= ~newflag
	else
		prefs.db_flags |= newflag

	var/datum/db_query/flag_update = SSdbcore.NewQuery(
		"UPDATE [format_table_name("player")] SET flags=:flags WHERE ckey=:ckey",
		list("flags" = "[prefs.db_flags]", "ckey" = ckey)
	)

	if(!flag_update.Execute())
		qdel(flag_update)
		return -1
	qdel(flag_update)

/**
 * Tallies up the exp for the playtime tracking and adds it to the global update list.
 *
 * For a client mob of [/mob/dead/observer], it adds EXP_TYPE_GHOST.
 *
 * For a client mob of [/mob/living], it grabs the exp list from a mob proc call.
 * Being dead but still in your body will tally time towards your /mob/living roles instead of ghost roles.
 * If /mob/living returns an empty list, uses "Unknown" instead.
 *
 * For anything else, it doesn't update anything.
 *
 * Arguments:
 * * minutes - The number of minutes to add to the playtime tally.
 */
/client/proc/update_exp_list(minutes)
	if(!CONFIG_GET(flag/use_exp_tracking))
		return -1
	if(!SSdbcore.Connect())
		return -1
	if (!isnum(minutes))
		return -1

	var/list/play_records = list()

	if(isobserver(mob))
		play_records[EXP_TYPE_GHOST] = minutes
	else if(isliving(mob) && !isnull(mob.mind))
		var/mob/living/living_mob = mob
		var/list/mob_exp_list = living_mob.get_exp_list(minutes)
		if(!length(mob_exp_list))
			play_records["Unknown"] = minutes
		else
			play_records |= mob_exp_list

		play_records[EXP_TYPE_LIVING] = minutes
	// Lobby surfing? /mob/dead/new_player? Not worth any exp!
	else
		return

	if(holder && !holder.deadmined && holder.check_for_rights(R_BAN))
		play_records[EXP_TYPE_ADMIN] = minutes

	for(var/jtype in play_records)
		var/jvalue = play_records[jtype]
		if (!jvalue)
			continue
		if (!isnum(jvalue))
			CRASH("invalid job value [jtype]:[jvalue]")
		LAZYINITLIST(GLOB.exp_to_update)
		GLOB.exp_to_update.Add(list(list(
			"job" = jtype,
			"ckey" = ckey,
			"minutes" = jvalue)))
		prefs.exp[jtype] += jvalue
	addtimer(CALLBACK(SSblackbox, TYPE_PROC_REF(/datum/controller/subsystem/blackbox, update_exp_db)),20,TIMER_OVERRIDE|TIMER_UNIQUE)


//ALWAYS call this at beginning to any proc touching player flags, or your database admin will probably be mad
/client/proc/set_db_player_flags()
	if(!SSdbcore.Connect())
		return FALSE

	var/datum/db_query/flags_read = SSdbcore.NewQuery(
		"SELECT flags FROM [format_table_name("player")] WHERE ckey=:ckey",
		list("ckey" = ckey)
	)

	if(!flags_read.Execute(async = TRUE))
		qdel(flags_read)
		return FALSE

	if(flags_read.NextRow())
		prefs.db_flags = text2num(flags_read.item[1])
	else if(isnull(prefs.db_flags))
		prefs.db_flags = NONE //This PROBABLY won't happen, but better safe than sorry.
	qdel(flags_read)
	return TRUE
