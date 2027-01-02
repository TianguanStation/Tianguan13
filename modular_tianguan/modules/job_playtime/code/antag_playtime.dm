// Tianguan antagonist playtime requirements.
//
// Each entry maps an antagonist preference flag to a list of
// list(experience_type, required_minutes) conditions. The experience type can be:
// - a JOB_* title (e.g. "Chaplain");
// - a department experience type (e.g. EXP_TYPE_SECURITY);
// - EXP_TYPE_LIVING for total tracked playtime.
//
// A role unlocks once every condition is met. Entries are only enforced while
// experience tracking and the database are active; see
// /client/proc/get_missing_antag_playtime_requirements().
//
// Midround, latejoin and other preference variants of a restricted role share
// the same requirements as the base role, so players cannot bypass a lock by
// joining through a variant. Roles not listed here (Morph, Slaughter Demon,
// Malf AI, Blood Worm, Blob Infection, etc.) intentionally have no playtime
// requirement.
//
// These conditions only gate initial antagonist preference selection and
// candidate rolls. They must not be used to block in-round conversion or
// recruitment (for example cult or heretic conversion of existing players).

GLOBAL_LIST_INIT(antag_playtime_requirements, list(
	// Traitor and its preference variants: latejoin Syndicate Infiltrator and
	// midround Syndicate Sleeper Agent (also used by Storyteller sleeper events).
	ROLE_TRAITOR = list(list(EXP_TYPE_LIVING, 30 * 60)),
	ROLE_SYNDICATE_INFILTRATOR = list(list(EXP_TYPE_LIVING, 30 * 60)),
	ROLE_SLEEPER_AGENT = list(list(EXP_TYPE_LIVING, 30 * 60)),

	// Acolyte / Heretic and Cultist share the same requirements.
	ROLE_HERETIC = list(
		list(JOB_CHAPLAIN, 20 * 60),
		list(EXP_TYPE_SECURITY, 25 * 60),
	),
	ROLE_CULTIST = list(
		list(JOB_CHAPLAIN, 20 * 60),
		list(EXP_TYPE_SECURITY, 25 * 60),
	),

	// Blood Brother.
	ROLE_BROTHER = list(list(EXP_TYPE_LIVING, 15 * 60)),

	// Bloodsucker / Vampire and its midround and latejoin variants.
	ROLE_BLOODSUCKER = list(
		list(JOB_CHAPLAIN, 5 * 60),
		list(EXP_TYPE_SECURITY, 15 * 60),
	),
	ROLE_VAMPIRICACCIDENT = list(
		list(JOB_CHAPLAIN, 5 * 60),
		list(EXP_TYPE_SECURITY, 15 * 60),
	),
	ROLE_BLOODSUCKERBREAKOUT = list(
		list(JOB_CHAPLAIN, 5 * 60),
		list(EXP_TYPE_SECURITY, 15 * 60),
	),

	// Changeling / shapeshifter and its midround and latejoin variants.
	ROLE_CHANGELING = list(
		list(EXP_TYPE_SECURITY, 15 * 60),
		list(EXP_TYPE_LIVING, 20 * 60),
	),
	ROLE_CHANGELING_MIDROUND = list(
		list(EXP_TYPE_SECURITY, 15 * 60),
		list(EXP_TYPE_LIVING, 20 * 60),
	),
	ROLE_STOWAWAY_CHANGELING = list(
		list(EXP_TYPE_SECURITY, 15 * 60),
		list(EXP_TYPE_LIVING, 20 * 60),
	),

	// Head Revolutionary and its latejoin Provocateur variant.
	ROLE_REV_HEAD = list(
		list(JOB_CAPTAIN, 15 * 60),
		list(EXP_TYPE_SECURITY, 15 * 60),
	),
	ROLE_PROVOCATEUR = list(
		list(JOB_CAPTAIN, 15 * 60),
		list(EXP_TYPE_SECURITY, 15 * 60),
	),

	// Spy.
	ROLE_SPY = list(
		list(EXP_TYPE_LIVING, 30 * 60),
		list(JOB_STATION_ENGINEER, 5 * 60),
	),

	// Nuclear Operative and its midround Nuclear Assailant variant.
	ROLE_OPERATIVE = list(
		list(EXP_TYPE_MEDICAL, 15 * 60),
		list(EXP_TYPE_SECURITY, 15 * 60),
		list(EXP_TYPE_ENGINEERING, 15 * 60),
		list(EXP_TYPE_COMMAND, 15 * 60),
	),
	ROLE_OPERATIVE_MIDROUND = list(
		list(EXP_TYPE_MEDICAL, 15 * 60),
		list(EXP_TYPE_SECURITY, 15 * 60),
		list(EXP_TYPE_ENGINEERING, 15 * 60),
		list(EXP_TYPE_COMMAND, 15 * 60),
	),

	// Clown Operative and its midround variant: the Nuclear Operative
	// requirements plus 15 hours as Clown.
	ROLE_CLOWN_OPERATIVE = list(
		list(EXP_TYPE_MEDICAL, 15 * 60),
		list(EXP_TYPE_SECURITY, 15 * 60),
		list(EXP_TYPE_ENGINEERING, 15 * 60),
		list(EXP_TYPE_COMMAND, 15 * 60),
		list(JOB_CLOWN, 15 * 60),
	),
	ROLE_CLOWN_OPERATIVE_MIDROUND = list(
		list(EXP_TYPE_MEDICAL, 15 * 60),
		list(EXP_TYPE_SECURITY, 15 * 60),
		list(EXP_TYPE_ENGINEERING, 15 * 60),
		list(EXP_TYPE_COMMAND, 15 * 60),
		list(JOB_CLOWN, 15 * 60),
	),

	// Abductor.
	ROLE_ABDUCTOR = list(
		list(EXP_TYPE_SECURITY, 15 * 60),
		list(EXP_TYPE_MEDICAL, 15 * 60),
	),

	// Blob.
	ROLE_BLOB = list(
		list(EXP_TYPE_COMMAND, 5 * 60),
		list(EXP_TYPE_ENGINEERING, 5 * 60),
	),

	// Lone Operative.
	ROLE_LONE_OPERATIVE = list(list(EXP_TYPE_SECURITY, 15 * 60)),

	// Space Dragon.
	ROLE_SPACE_DRAGON = list(
		list(JOB_CARGO_TECHNICIAN, 5 * 60),
		list(EXP_TYPE_SECURITY, 5 * 60),
	),

	// Solo midround roles that use the same requirement as Traitor.
	ROLE_OBSESSED = list(list(EXP_TYPE_LIVING, 30 * 60)),
	ROLE_NIGHTMARE = list(list(EXP_TYPE_LIVING, 30 * 60)),
	ROLE_PARADOX_CLONE = list(list(EXP_TYPE_LIVING, 30 * 60)),

	// Voidwalker.
	ROLE_VOIDWALKER = list(
		list(EXP_TYPE_SECURITY, 10 * 60),
		list(JOB_STATION_ENGINEER, 5 * 60),
	),

	// Xenomorph.
	ROLE_ALIEN = list(
		list(JOB_SCIENTIST, 5 * 60),
		list(EXP_TYPE_SECURITY, 10 * 60),
	),

	// Space Ninja.
	ROLE_NINJA = list(
		list(JOB_ROBOTICIST, 10 * 60),
		list(JOB_RESEARCH_DIRECTOR, 8 * 60),
		list(EXP_TYPE_SECURITY, 10 * 60),
	),

	// Wizard and its midround variant.
	ROLE_WIZARD = list(
		list(EXP_TYPE_SECURITY, 30 * 60),
		list(EXP_TYPE_ENGINEERING, 15 * 60),
		list(EXP_TYPE_MEDICAL, 15 * 60),
		list(JOB_CAPTAIN, 10 * 60),
	),
	ROLE_WIZARD_MIDROUND = list(
		list(EXP_TYPE_SECURITY, 30 * 60),
		list(EXP_TYPE_ENGINEERING, 15 * 60),
		list(EXP_TYPE_MEDICAL, 15 * 60),
		list(JOB_CAPTAIN, 10 * 60),
	),
))

/// Returns the configured requirement list for an antagonist preference flag.
/proc/get_antag_playtime_requirements(antag_role)
	if(!antag_role || !islist(GLOB.antag_playtime_requirements))
		return list()
	var/list/requirements = GLOB.antag_playtime_requirements[antag_role]
	return requirements || list()

/// Returns all unmet requirements for an antagonist flag against an exp map.
/// Each entry contains experience_type, required_playtime and localized requirement_text.
/proc/get_missing_antag_playtime_requirements_from_exp(list/exp_map, antag_role)
	var/list/missing = list()
	for(var/list/requirement as anything in get_antag_playtime_requirements(antag_role))
		var/remaining = calc_playtime_requirement_remaining_from_exp(exp_map, requirement, null)
		if(remaining <= 0)
			continue
		missing += list(list(
			"experience_type" = requirement[1],
			"required_playtime" = remaining,
			"requirement_text" = get_playtime_requirement_text(requirement[1], remaining),
		))
	return missing

/// Returns the combined remaining minutes for every unmet requirement.
/proc/get_antag_playtime_total_remaining_from_exp(list/exp_map, antag_role)
	var/total_remaining = 0
	for(var/list/requirement as anything in get_missing_antag_playtime_requirements_from_exp(exp_map, antag_role))
		total_remaining += requirement["required_playtime"]
	return total_remaining

/// Returns the localized job/department names of all unmet requirements.
/proc/get_antag_playtime_unlock_type_text(list/missing_requirements)
	var/list/requirement_names = list()
	for(var/list/requirement as anything in missing_requirements)
		requirement_names += get_playtime_requirement_type_label(requirement["experience_type"])
	return jointext(requirement_names, LANG("manual.antag_playtime_unlock_separator", null))

/// Returns the localized unlock tooltip for a combined remaining playtime and its requirements.
/proc/get_antag_playtime_unlock_text(total_remaining, list/missing_requirements)
	if(total_remaining <= 0 || !length(missing_requirements))
		return null
	return LANG("manual.antag_playtime_unlock_total", list(ceil(total_remaining / 60), get_antag_playtime_unlock_type_text(missing_requirements)))

/// Pure helper used by tests and callers that already have an experience map.
/proc/is_antag_playtime_eligible_from_exp(list/exp_map, antag_role)
	return !length(get_missing_antag_playtime_requirements_from_exp(exp_map, antag_role))

/// Returns an antagonist's unmet playtime requirements for this client.
/// Locks are disabled when tracking or the database is unavailable, matching
/// job playtime behavior, and honor the admin bypass and DB exemption flags.
/client/proc/get_missing_antag_playtime_requirements(antag_role)
	if(!length(get_antag_playtime_requirements(antag_role)))
		return list()
	if(!CONFIG_GET(flag/use_exp_tracking))
		return list()
	if(!SSdbcore.Connect())
		return list()
	if(CONFIG_GET(flag/use_exp_restrictions_admin_bypass) && check_rights_for(src, R_ADMIN))
		return list()
	if(prefs && (prefs.db_flags & DB_FLAG_EXEMPT))
		return list()
	return get_missing_antag_playtime_requirements_from_exp(prefs?.exp, antag_role)

/// Whether this client is still locked out of the given antagonist preference.
/client/proc/is_antag_playtime_locked(antag_role)
	return length(get_missing_antag_playtime_requirements(antag_role)) > 0
