// Tianguan job playtime requirements.
// These multi-role requirements take precedence over the legacy single exp_requirements and its
// jobconfig.toml "Playtime Requirements" entry for the jobs overridden below.
//
// Requirement types can be:
// - a job title (JOB_* constant), e.g. "Chief Engineer";
// - a department experience type, e.g. EXP_TYPE_SECURITY;
// - EXP_TYPE_LIVING for total recorded living playtime.
//
// All durations are stored in minutes to match exp_requirements and role_time.

/datum/job/captain
	playtime_requirements = list(
		list(JOB_CHIEF_ENGINEER, 10 * 60),
		list(JOB_RESEARCH_DIRECTOR, 10 * 60),
		list(JOB_HEAD_OF_SECURITY, 15 * 60),
		list(JOB_QUARTERMASTER, 5 * 60),
		list(JOB_CHIEF_MEDICAL_OFFICER, 10 * 60),
		list(JOB_AI, 5 * 60),
	)

/datum/job/head_of_security
	playtime_requirements = list(
		list(JOB_WARDEN, 5 * 60),
		list(JOB_SECURITY_OFFICER, 10 * 60),
		list(JOB_SECURITY_MEDIC, 5 * 60),
		list(JOB_DETECTIVE, 3 * 60),
	)

/datum/job/chief_medical_officer
	playtime_requirements = list(
		list(JOB_MEDICAL_DOCTOR, 15 * 60),
		list(JOB_PARAMEDIC, 5 * 60),
		list(JOB_CHEMIST, 10 * 60),
	)

/datum/job/head_of_personnel
	playtime_requirements = list(
		list(JOB_BOTANIST, 5 * 60),
		list(JOB_COOK, 5 * 60),
		list(JOB_BARTENDER, 5 * 60),
	)

/datum/job/quartermaster
	playtime_requirements = list(
		list(JOB_CARGO_TECHNICIAN, 5 * 60),
		list(JOB_SHAFT_MINER, 10 * 60),
	)

/datum/job/research_director
	playtime_requirements = list(
		list(JOB_SCIENTIST, 10 * 60),
		list(JOB_ROBOTICIST, 5 * 60),
		list(JOB_GENETICIST, 5 * 60),
	)

/datum/job/chief_engineer
	playtime_requirements = list(
		list(JOB_STATION_ENGINEER, 10 * 60),
		list(JOB_ATMOSPHERIC_TECHNICIAN, 5 * 60),
		list(JOB_TELECOMMS_SPECIALIST, 5 * 60),
	)

/datum/job/ai
	playtime_requirements = list(
		list(JOB_CYBORG, 30 * 60),
		list(JOB_RESEARCH_DIRECTOR, 15 * 60),
	)

/datum/job/security_medic
	playtime_requirements = list(
		list(JOB_MEDICAL_DOCTOR, 15 * 60),
		list(EXP_TYPE_SECURITY, 10 * 60),
	)

/datum/job/security_officer
	playtime_requirements = list(
		list(EXP_TYPE_LIVING, 30 * 60),
	)

/datum/job/corrections_officer
	playtime_requirements = list(
		list(EXP_TYPE_LIVING, 30 * 60),
	)

/datum/job/detective
	playtime_requirements = list(
		list(EXP_TYPE_SECURITY, 15 * 60),
	)
