/// 验证多前置游玩时长限制：
/// 1) 12 个岗位的多条件配置与需求一致，且每个条件都能解析到岗位、部门或 Living 总时长；
/// 2) 多条件岗位完全使用 playtime_requirements，旧的单一 exp_requirements 仍按原规则生效；
/// 3) 岗位时长、部门汇总时长、Living 总时长与安保医疗兵排除规则的纯计算正确；
/// 4) 缺失条件按顺序返回，提示文本按剩余分钟向上取整小时。
/datum/unit_test/tianguan_job_playtime_requirements

/datum/unit_test/tianguan_job_playtime_requirements/Run()
	var/list/expected_jobs = list(
		list(/datum/job/captain, list(
			list(JOB_CHIEF_ENGINEER, 600),
			list(JOB_RESEARCH_DIRECTOR, 600),
			list(JOB_HEAD_OF_SECURITY, 900),
			list(JOB_QUARTERMASTER, 300),
			list(JOB_CHIEF_MEDICAL_OFFICER, 600),
			list(JOB_AI, 300),
		)),
		list(/datum/job/head_of_security, list(
			list(JOB_WARDEN, 300),
			list(JOB_SECURITY_OFFICER, 600),
			list(JOB_SECURITY_MEDIC, 300),
			list(JOB_DETECTIVE, 180),
		)),
		list(/datum/job/chief_medical_officer, list(
			list(JOB_MEDICAL_DOCTOR, 900),
			list(JOB_PARAMEDIC, 300),
			list(JOB_CHEMIST, 600),
		)),
		list(/datum/job/head_of_personnel, list(
			list(JOB_BOTANIST, 300),
			list(JOB_COOK, 300),
			list(JOB_BARTENDER, 300),
		)),
		list(/datum/job/quartermaster, list(
			list(JOB_CARGO_TECHNICIAN, 300),
			list(JOB_SHAFT_MINER, 600),
		)),
		list(/datum/job/research_director, list(
			list(JOB_SCIENTIST, 600),
			list(JOB_ROBOTICIST, 300),
			list(JOB_GENETICIST, 300),
		)),
		list(/datum/job/chief_engineer, list(
			list(JOB_STATION_ENGINEER, 600),
			list(JOB_ATMOSPHERIC_TECHNICIAN, 300),
			list(JOB_TELECOMMS_SPECIALIST, 300),
		)),
		list(/datum/job/ai, list(
			list(JOB_CYBORG, 1800),
			list(JOB_RESEARCH_DIRECTOR, 900),
		)),
		list(/datum/job/security_medic, list(
			list(JOB_MEDICAL_DOCTOR, 900),
			list(EXP_TYPE_SECURITY, 600),
		)),
		list(/datum/job/security_officer, list(
			list(EXP_TYPE_LIVING, 1800),
		)),
		list(/datum/job/corrections_officer, list(
			list(EXP_TYPE_LIVING, 1800),
		)),
		list(/datum/job/detective, list(
			list(EXP_TYPE_SECURITY, 900),
		)),
	)

	for(var/list/expected as anything in expected_jobs)
		var/job_type = expected[1]
		var/list/expected_requirements = expected[2]
		var/datum/job/job = SSjob.get_job_type(job_type)
		TEST_ASSERT_NOTNULL(job, "应存在职业 [job_type]")
		TEST_ASSERT_EQUAL(length(job.playtime_requirements), length(expected_requirements), "[job.title] 的多前置时长条件数量不符")
		for(var/i in 1 to length(expected_requirements))
			var/list/expected_requirement = expected_requirements[i]
			var/list/actual_requirement = job.playtime_requirements[i]
			TEST_ASSERT_EQUAL(actual_requirement[1], expected_requirement[1], "[job.title] 第 [i] 个前置时长类型不符")
			TEST_ASSERT_EQUAL(actual_requirement[2], expected_requirement[2], "[job.title] 第 [i] 个前置时长分钟数不符")

			var/requirement_type = actual_requirement[1]
			if(requirement_type == EXP_TYPE_LIVING)
				continue
			if(SSjob.experience_jobs_map[requirement_type])
				continue
			TEST_ASSERT_NOTNULL(SSjob.get_job(requirement_type), "[job.title] 的前置时长类型 [requirement_type] 无法解析为岗位或部门")

		var/list/effective_requirements = job.get_playtime_requirements()
		TEST_ASSERT_EQUAL(length(effective_requirements), length(expected_requirements), "[job.title] 实际生效的多前置时长条件数量不符")
		for(var/i in 1 to length(expected_requirements))
			TEST_ASSERT_EQUAL(effective_requirements[i][1], expected_requirements[i][1], "[job.title] 实际生效的第 [i] 个前置时长类型不符")
			TEST_ASSERT_EQUAL(effective_requirements[i][2], expected_requirements[i][2], "[job.title] 实际生效的第 [i] 个前置时长分钟数不符")

	var/datum/job/captain = SSjob.get_job_type(/datum/job/captain)
	var/list/partial_exp = list(
		JOB_CHIEF_ENGINEER = "600",
		JOB_RESEARCH_DIRECTOR = 600,
		JOB_HEAD_OF_SECURITY = 600,
		JOB_QUARTERMASTER = 300,
		JOB_CHIEF_MEDICAL_OFFICER = 600,
		JOB_AI = 300,
	)
	TEST_ASSERT_EQUAL(captain.get_playtime_requirement_remaining_from_exp(partial_exp, list(JOB_CHIEF_ENGINEER, 600)), 0, "已满足的岗位时长不应再有剩余要求")
	TEST_ASSERT_EQUAL(captain.get_playtime_requirement_remaining_from_exp(partial_exp, list(JOB_HEAD_OF_SECURITY, 900)), 300, "舰长的安保主管时长应还差 300 分钟")
	TEST_ASSERT_EQUAL(captain.get_playtime_requirement_remaining_from_exp(null, list(JOB_HEAD_OF_SECURITY, 900)), 900, "缺少经验记录时应按 0 分钟计算剩余要求")

	var/list/captain_missing = captain.get_missing_playtime_requirements_from_exp(partial_exp)
	TEST_ASSERT_EQUAL(length(captain_missing), 1, "舰长只有安保主管时长未满足时应只返回 1 条缺失条件")
	TEST_ASSERT_EQUAL(captain_missing[1]["experience_type"], JOB_HEAD_OF_SECURITY, "舰长缺失条件应为安保主管")
	TEST_ASSERT_EQUAL(captain_missing[1]["required_playtime"], 300, "舰长缺失的安保主管时长应为 300 分钟")
	var/captain_requirement_text = captain_missing[1]["requirement_text"]
	TEST_ASSERT(findtext(captain_requirement_text, "5"), "缺失 300 分钟应显示为 5 小时：[captain_requirement_text]")
	TEST_ASSERT(findtext(captain_requirement_text, lang_localize_job_title(JOB_HEAD_OF_SECURITY)), "缺失条件文本应包含本地化岗位名：[captain_requirement_text]")

	var/list/captain_satisfied = partial_exp.Copy()
	captain_satisfied[JOB_HEAD_OF_SECURITY] = 900
	TEST_ASSERT_EQUAL(length(captain.get_missing_playtime_requirements_from_exp(captain_satisfied)), 0, "舰长全部前置时长满足后不应再返回缺失条件")
	for(var/list/requirement as anything in captain.playtime_requirements)
		TEST_ASSERT_EQUAL(captain.get_playtime_requirement_remaining_from_exp(captain_satisfied, requirement), 0, "舰长的每个前置条件都应已满足")

	var/list/captain_missing_all = captain.get_missing_playtime_requirements_from_exp(list())
	TEST_ASSERT_EQUAL(length(captain_missing_all), length(captain.playtime_requirements), "没有任何时长时舰长应返回全部前置条件")
	for(var/i in 1 to length(captain_missing_all))
		TEST_ASSERT_EQUAL(captain_missing_all[i]["experience_type"], captain.playtime_requirements[i][1], "舰长缺失条件 [i] 的岗位/类型顺序应与配置一致")
		TEST_ASSERT_EQUAL(captain_missing_all[i]["required_playtime"], captain.playtime_requirements[i][2], "舰长缺失条件 [i] 的分钟数应与配置一致")

	var/datum/job/ai = SSjob.get_job_type(/datum/job/ai)
	var/list/ai_partial_exp = list(
		JOB_CYBORG = 1799,
		JOB_RESEARCH_DIRECTOR = 900,
	)
	var/list/ai_missing = ai.get_missing_playtime_requirements_from_exp(ai_partial_exp)
	TEST_ASSERT_EQUAL(length(ai_missing), 1, "AI 只差 1 分钟赛博时长时应只返回 1 条缺失条件")
	TEST_ASSERT_EQUAL(ai_missing[1]["experience_type"], JOB_CYBORG, "AI 缺失条件应为赛博")
	TEST_ASSERT_EQUAL(ai_missing[1]["required_playtime"], 1, "AI 的赛博时长应还差 1 分钟")
	var/ai_requirement_text = ai_missing[1]["requirement_text"]
	TEST_ASSERT(findtext(ai_requirement_text, lang_localize_job_title(JOB_CYBORG)), "AI 缺失条件文本应包含本地化赛博岗位名：[ai_requirement_text]")
	TEST_ASSERT_EQUAL(ai_requirement_text, LANG("manual.job_playtime_requirement_line", list(1, ai.get_playtime_requirement_type_label(JOB_CYBORG))), "剩余 1 分钟应按向上取整显示为 1 小时")
	TEST_ASSERT_EQUAL(ai.get_playtime_requirement_text(JOB_CYBORG, 61), LANG("manual.job_playtime_requirement_line", list(2, ai.get_playtime_requirement_type_label(JOB_CYBORG))), "剩余 61 分钟应向上取整显示为 2 小时")

	var/list/security_exp = list(
		JOB_SECURITY_OFFICER = 600,
		JOB_WARDEN = 300,
		JOB_SECURITY_MEDIC = 120,
	)
	TEST_ASSERT_EQUAL(get_playtime_minutes_from_exp(security_exp, EXP_TYPE_SECURITY), 1020, "安保部时长应汇总所有安保岗位的时长")
	TEST_ASSERT_EQUAL(get_playtime_minutes_from_exp(security_exp, JOB_SECURITY_OFFICER), 600, "具体岗位时长应只读取该岗位标题的时长")

	var/datum/job/head_of_security = SSjob.get_job_type(/datum/job/head_of_security)
	var/excluded_job = head_of_security.get_exp_excluded_job(EXP_TYPE_SECURITY)
	TEST_ASSERT_EQUAL(excluded_job, /datum/job/security_medic, "安保主管的安保部时长应排除安保医疗兵")
	TEST_ASSERT_EQUAL(get_playtime_minutes_from_exp(security_exp, EXP_TYPE_SECURITY, excluded_job), 900, "排除安保医疗兵后安保部时长应只计算其余安保岗位")

	var/datum/job/security_medic = SSjob.get_job_type(/datum/job/security_medic)
	var/list/security_medic_exp = list(
		JOB_MEDICAL_DOCTOR = 900,
		JOB_SECURITY_OFFICER = 300,
		JOB_SECURITY_MEDIC = 120,
	)
	var/list/security_medic_missing = security_medic.get_missing_playtime_requirements_from_exp(security_medic_exp)
	TEST_ASSERT_EQUAL(length(security_medic_missing), 1, "安保医疗兵医疗时长已满但安保部时长不足时应只返回安保部条件")
	TEST_ASSERT_EQUAL(security_medic_missing[1]["experience_type"], EXP_TYPE_SECURITY, "安保医疗兵缺失条件应为安保部时长")
	TEST_ASSERT_EQUAL(security_medic_missing[1]["required_playtime"], 180, "安保医疗兵 420 分钟安保部时长距 10 小时应还差 180 分钟")
	security_medic_exp[JOB_SECURITY_OFFICER] = 480
	TEST_ASSERT_EQUAL(length(security_medic.get_missing_playtime_requirements_from_exp(security_medic_exp)), 0, "安保医疗兵医疗 15 小时与安保部 10 小时均满足后不应再有缺失条件")

	var/datum/job/security_officer = SSjob.get_job_type(/datum/job/security_officer)
	var/list/living_exp = list(
		EXP_TYPE_LIVING = 1200,
		JOB_SECURITY_OFFICER = 3000,
		EXP_TYPE_SECURITY = 3000,
	)
	var/list/officer_missing = security_officer.get_missing_playtime_requirements_from_exp(living_exp)
	TEST_ASSERT_EQUAL(length(officer_missing), 1, "安保官只应按游戏总时长计算，不应被岗位或部门时长满足")
	TEST_ASSERT_EQUAL(officer_missing[1]["experience_type"], EXP_TYPE_LIVING, "安保官缺失条件应为游戏总时长")
	TEST_ASSERT_EQUAL(officer_missing[1]["required_playtime"], 600, "安保官 20 小时游戏时长距 30 小时应还差 600 分钟")
	var/officer_requirement_text = officer_missing[1]["requirement_text"]
	TEST_ASSERT(findtext(officer_requirement_text, LANG("manual.job_playtime_type_living", null)), "安保官缺失条件文本应包含游戏时长标签：[officer_requirement_text]")
	TEST_ASSERT(findtext(officer_requirement_text, "10"), "安保官剩余 600 分钟应向上取整显示为 10 小时：[officer_requirement_text]")
	TEST_ASSERT_EQUAL(security_officer.get_playtime_requirement_type_label(EXP_TYPE_CREW), LANG("manual.job_playtime_type_crew", null), "Crew 类型标签应使用独立的船员文案")
	living_exp[EXP_TYPE_LIVING] = "1800"
	TEST_ASSERT_EQUAL(length(security_officer.get_missing_playtime_requirements_from_exp(living_exp)), 0, "安保官游戏时长达到 30 小时后不应再有缺失条件")

	var/datum/job/warden = SSjob.get_job_type(/datum/job/warden)
	TEST_ASSERT_NOTNULL(warden, "应存在典狱长职业")
	TEST_ASSERT_EQUAL(length(warden.playtime_requirements), 0, "典狱长不应配置多前置时长列表")
	var/list/warden_legacy_requirements = warden.get_playtime_requirements()
	TEST_ASSERT_EQUAL(length(warden_legacy_requirements), 1, "未配置多前置时长的岗位应回落到旧的单一条件")
	TEST_ASSERT_EQUAL(warden_legacy_requirements[1][1], warden.get_exp_req_type(), "旧单一条件的类型应保持原逻辑")
	TEST_ASSERT_EQUAL(warden_legacy_requirements[1][2], warden.get_exp_req_amount(), "旧单一条件的分钟数应保持原逻辑")

	var/datum/job/station_engineer = SSjob.get_job_type(/datum/job/station_engineer)
	TEST_ASSERT_NOTNULL(station_engineer, "应存在站点工程师职业")
	TEST_ASSERT_EQUAL(length(station_engineer.playtime_requirements), 0, "站点工程师不应配置多前置时长列表")

	var/old_heads = CONFIG_GET(flag/use_exp_restrictions_heads)
	var/old_other = CONFIG_GET(flag/use_exp_restrictions_other)
	CONFIG_SET(flag/use_exp_restrictions_heads, FALSE)
	CONFIG_SET(flag/use_exp_restrictions_other, FALSE)
	TEST_ASSERT(!captain.is_xp_locked(), "主管与其他经验限制均关闭时多前置岗位不应锁定")
	TEST_ASSERT(!station_engineer.is_xp_locked(), "主管与其他经验限制均关闭时旧单一条件岗位不应锁定")
	CONFIG_SET(flag/use_exp_restrictions_heads, TRUE)
	TEST_ASSERT(captain.is_xp_locked(), "开启主管经验限制时多前置岗位应锁定")
	TEST_ASSERT(!station_engineer.is_xp_locked(), "仅开启主管经验限制时旧单一条件的普通岗位不应锁定")
	CONFIG_SET(flag/use_exp_restrictions_heads, FALSE)
	CONFIG_SET(flag/use_exp_restrictions_other, TRUE)
	TEST_ASSERT(captain.is_xp_locked(), "开启其他经验限制时多前置岗位也应锁定")
	TEST_ASSERT(station_engineer.is_xp_locked(), "开启其他经验限制时旧单一条件的普通岗位应锁定")
	CONFIG_SET(flag/use_exp_restrictions_heads, old_heads)
	CONFIG_SET(flag/use_exp_restrictions_other, old_other)
