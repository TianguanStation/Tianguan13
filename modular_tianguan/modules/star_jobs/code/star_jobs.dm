/// These roles used the same veteran restriction on the original TianGuan server.
/datum/job/blueshield
	tianguan_stars_only = TRUE

/datum/job/bridge_assistant
	tianguan_stars_only = TRUE

/datum/job/nanotrasen_consultant
	tianguan_stars_only = TRUE
	exp_required_type = EXP_TYPE_CREW
	exp_required_type_department = EXP_TYPE_COMMAND
	exp_granted_type = EXP_TYPE_CREW
	human_authority = JOB_AUTHORITY_NON_HUMANS_ALLOWED

/datum/job/nanotrasen_crew_trainer
	mentors_only = TRUE
	exp_required_type = EXP_TYPE_CREW
	exp_required_type_department = EXP_TYPE_CREW

/datum/job/clown
	tianguan_stars_only = TRUE

/datum/job/mime
	tianguan_stars_only = TRUE
