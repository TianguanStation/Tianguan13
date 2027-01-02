/// 验证反派职业时长限制：
/// 1) 各反派及其同类变体的条件清单、顺序与分钟数符合配置，且条件类型都能解析；
/// 2) 所有受限反派都出现在反派偏好选项列表中，未列出的反派保持不受限制；
/// 3) 纯计算覆盖岗位时长、部门汇总时长、Living 游戏时长与缺失条件文本；
/// 4) 缺失条件按配置顺序返回，提示文本按剩余分钟向上取整；
/// 5) 解锁提示将所有未满足条件的剩余分钟合计后，再向上取整为小时，并标明对应的岗位或部门。
/// 以上条件仅用于偏好解锁与初始候选筛选，不用于阻止局内邪教徒/异端转化。
/datum/unit_test/tianguan_antag_playtime_requirements

/datum/unit_test/tianguan_antag_playtime_requirements/Run()
	var/list/expected_groups = list(
		list(
			"name" = "叛徒及其同类变体",
			"roles" = list(ROLE_TRAITOR, ROLE_SYNDICATE_INFILTRATOR, ROLE_SLEEPER_AGENT),
			"requirements" = list(list(EXP_TYPE_LIVING, 30 * 60)),
		),
		list(
			"name" = "侍僧/异端",
			"roles" = list(ROLE_HERETIC),
			"requirements" = list(
				list(JOB_CHAPLAIN, 20 * 60),
				list(EXP_TYPE_SECURITY, 25 * 60),
			),
		),
		list(
			"name" = "邪教徒",
			"roles" = list(ROLE_CULTIST),
			"requirements" = list(
				list(JOB_CHAPLAIN, 20 * 60),
				list(EXP_TYPE_SECURITY, 25 * 60),
			),
		),
		list(
			"name" = "血兄弟",
			"roles" = list(ROLE_BROTHER),
			"requirements" = list(list(EXP_TYPE_LIVING, 15 * 60)),
		),
		list(
			"name" = "吸血鬼及其同类变体",
			"roles" = list(ROLE_BLOODSUCKER, ROLE_VAMPIRICACCIDENT, ROLE_BLOODSUCKERBREAKOUT),
			"requirements" = list(
				list(JOB_CHAPLAIN, 5 * 60),
				list(EXP_TYPE_SECURITY, 15 * 60),
			),
		),
		list(
			"name" = "变形怪/化形及其同类变体",
			"roles" = list(ROLE_CHANGELING, ROLE_CHANGELING_MIDROUND, ROLE_STOWAWAY_CHANGELING),
			"requirements" = list(
				list(EXP_TYPE_SECURITY, 15 * 60),
				list(EXP_TYPE_LIVING, 20 * 60),
			),
		),
		list(
			"name" = "首领革命者及其同类变体",
			"roles" = list(ROLE_REV_HEAD, ROLE_PROVOCATEUR),
			"requirements" = list(
				list(JOB_CAPTAIN, 15 * 60),
				list(EXP_TYPE_SECURITY, 15 * 60),
			),
		),
		list(
			"name" = "间谍",
			"roles" = list(ROLE_SPY),
			"requirements" = list(
				list(EXP_TYPE_LIVING, 30 * 60),
				list(JOB_STATION_ENGINEER, 5 * 60),
			),
		),
		list(
			"name" = "核特工及其同类变体",
			"roles" = list(ROLE_OPERATIVE, ROLE_OPERATIVE_MIDROUND),
			"requirements" = list(
				list(EXP_TYPE_MEDICAL, 15 * 60),
				list(EXP_TYPE_SECURITY, 15 * 60),
				list(EXP_TYPE_ENGINEERING, 15 * 60),
				list(EXP_TYPE_COMMAND, 15 * 60),
			),
		),
		list(
			"name" = "小丑核特工及其同类变体",
			"roles" = list(ROLE_CLOWN_OPERATIVE, ROLE_CLOWN_OPERATIVE_MIDROUND),
			"requirements" = list(
				list(EXP_TYPE_MEDICAL, 15 * 60),
				list(EXP_TYPE_SECURITY, 15 * 60),
				list(EXP_TYPE_ENGINEERING, 15 * 60),
				list(EXP_TYPE_COMMAND, 15 * 60),
				list(JOB_CLOWN, 15 * 60),
			),
		),
		list(
			"name" = "绑架者",
			"roles" = list(ROLE_ABDUCTOR),
			"requirements" = list(
				list(EXP_TYPE_SECURITY, 15 * 60),
				list(EXP_TYPE_MEDICAL, 15 * 60),
			),
		),
		list(
			"name" = "团块",
			"roles" = list(ROLE_BLOB),
			"requirements" = list(
				list(EXP_TYPE_COMMAND, 5 * 60),
				list(EXP_TYPE_ENGINEERING, 5 * 60),
			),
		),
		list(
			"name" = "孤狼特工",
			"roles" = list(ROLE_LONE_OPERATIVE),
			"requirements" = list(list(EXP_TYPE_SECURITY, 15 * 60)),
		),
		list(
			"name" = "太空龙",
			"roles" = list(ROLE_SPACE_DRAGON),
			"requirements" = list(
				list(JOB_CARGO_TECHNICIAN, 5 * 60),
				list(EXP_TYPE_SECURITY, 5 * 60),
			),
		),
		list(
			"name" = "痴迷、噩梦与悖论克隆",
			"roles" = list(ROLE_OBSESSED, ROLE_NIGHTMARE, ROLE_PARADOX_CLONE),
			"requirements" = list(list(EXP_TYPE_LIVING, 30 * 60)),
		),
		list(
			"name" = "虚空行者",
			"roles" = list(ROLE_VOIDWALKER),
			"requirements" = list(
				list(EXP_TYPE_SECURITY, 10 * 60),
				list(JOB_STATION_ENGINEER, 5 * 60),
			),
		),
		list(
			"name" = "异形",
			"roles" = list(ROLE_ALIEN),
			"requirements" = list(
				list(JOB_SCIENTIST, 5 * 60),
				list(EXP_TYPE_SECURITY, 10 * 60),
			),
		),
		list(
			"name" = "太空忍者",
			"roles" = list(ROLE_NINJA),
			"requirements" = list(
				list(JOB_ROBOTICIST, 10 * 60),
				list(JOB_RESEARCH_DIRECTOR, 8 * 60),
				list(EXP_TYPE_SECURITY, 10 * 60),
			),
		),
		list(
			"name" = "巫师及其同类变体",
			"roles" = list(ROLE_WIZARD, ROLE_WIZARD_MIDROUND),
			"requirements" = list(
				list(EXP_TYPE_SECURITY, 30 * 60),
				list(EXP_TYPE_ENGINEERING, 15 * 60),
				list(EXP_TYPE_MEDICAL, 15 * 60),
				list(JOB_CAPTAIN, 10 * 60),
			),
		),
	)

	var/list/all_antag_flags = get_all_antag_flags()
	for(var/list/group as anything in expected_groups)
		var/group_name = group["name"]
		var/list/expected_requirements = group["requirements"]
		for(var/role in group["roles"])
			TEST_ASSERT(role in all_antag_flags, "[group_name] 的受限反派 [role] 应出现在反派偏好选项列表中")
			var/list/actual_requirements = get_antag_playtime_requirements(role)
			TEST_ASSERT_EQUAL(length(actual_requirements), length(expected_requirements), "[group_name]（[role]）的反派时长条件数量不符")
			for(var/i in 1 to length(expected_requirements))
				var/list/expected_requirement = expected_requirements[i]
				var/list/actual_requirement = actual_requirements[i]
				TEST_ASSERT_EQUAL(actual_requirement[1], expected_requirement[1], "[group_name]（[role]）第 [i] 个条件类型不符")
				TEST_ASSERT_EQUAL(actual_requirement[2], expected_requirement[2], "[group_name]（[role]）第 [i] 个条件分钟数不符")
				var/requirement_type = actual_requirement[1]
				if(requirement_type == EXP_TYPE_LIVING || SSjob.experience_jobs_map[requirement_type])
					continue
				TEST_ASSERT_NOTNULL(SSjob.get_job(requirement_type), "[group_name]（[role]）的条件类型 [requirement_type] 无法解析为岗位或部门")

			var/list/missing_empty = get_missing_antag_playtime_requirements_from_exp(list(), role)
			TEST_ASSERT_EQUAL(length(missing_empty), length(expected_requirements), "[group_name]（[role]）在没有任何时长时应返回全部缺失条件")
			for(var/i in 1 to length(expected_requirements))
				var/list/expected_requirement = expected_requirements[i]
				var/list/missing_requirement = missing_empty[i]
				TEST_ASSERT_EQUAL(missing_requirement["experience_type"], expected_requirement[1], "[group_name]（[role]）缺失条件 [i] 的顺序应与配置一致")
				TEST_ASSERT_EQUAL(missing_requirement["required_playtime"], expected_requirement[2], "[group_name]（[role]）缺失条件 [i] 的分钟数应与配置一致")
				var/requirement_text = missing_requirement["requirement_text"]
				TEST_ASSERT(istext(requirement_text) && length(requirement_text), "[group_name]（[role]）缺失条件 [i] 应提供本地化提示文本")

	var/list/unrestricted_roles = list(
		ROLE_MALF,
		ROLE_BLOOD_WORM,
		ROLE_FUGITIVE,
		ROLE_REVENANT,
		ROLE_MORPH,
		ROLE_SPIDER,
		ROLE_BLOB_INFECTION,
		ROLE_SYNDICATE_BOARDER,
	)
	for(var/role in unrestricted_roles)
		TEST_ASSERT_EQUAL(length(get_antag_playtime_requirements(role)), 0, "未列入本次要求的反派 [role] 不应新增时长限制")
	TEST_ASSERT_EQUAL(length(get_antag_playtime_requirements(null)), 0, "空反派标记应返回空条件列表")
	TEST_ASSERT_EQUAL(length(get_antag_playtime_requirements("Unknown Antagonist")), 0, "未知反派标记应返回空条件列表")
	TEST_ASSERT(is_antag_playtime_eligible_from_exp(list(), ROLE_MORPH), "没有配置时长要求的反派应始终视为可参与")
	TEST_ASSERT_EQUAL(get_antag_playtime_total_remaining_from_exp(list(), ROLE_MORPH), 0, "没有配置时长要求的反派合计剩余应为 0")
	TEST_ASSERT_EQUAL(get_antag_playtime_unlock_text(0, list()), null, "没有剩余时长时不应生成解锁提示")

	var/list/traitor_exp = list(EXP_TYPE_LIVING = 1200)
	var/list/traitor_missing = get_missing_antag_playtime_requirements_from_exp(traitor_exp, ROLE_SLEEPER_AGENT)
	TEST_ASSERT_EQUAL(length(traitor_missing), 1, "潜伏特工只差游戏时长时应只返回 1 条缺失条件")
	TEST_ASSERT_EQUAL(traitor_missing[1]["experience_type"], EXP_TYPE_LIVING, "潜伏特工缺失条件应为游戏时长")
	TEST_ASSERT_EQUAL(traitor_missing[1]["required_playtime"], 600, "潜伏特工 20 小时游戏时长距 30 小时应还差 600 分钟")
	var/traitor_requirement_text = traitor_missing[1]["requirement_text"]
	TEST_ASSERT(findtext(traitor_requirement_text, LANG("manual.job_playtime_type_living", null)), "游戏时长缺失文本应包含游戏时长标签：[traitor_requirement_text]")
	TEST_ASSERT(findtext(traitor_requirement_text, "10"), "剩余 600 分钟应向上取整显示为 10 小时：[traitor_requirement_text]")
	TEST_ASSERT_EQUAL(get_antag_playtime_total_remaining_from_exp(traitor_exp, ROLE_SLEEPER_AGENT), 600, "潜伏特工所有缺失条件合计应还差 600 分钟")
	TEST_ASSERT_EQUAL(get_antag_playtime_unlock_text(600, traitor_missing), LANG("manual.antag_playtime_unlock_total", list(10, LANG("manual.job_playtime_type_living", null))), "600 分钟应显示为一共还需 10 小时解锁（游戏时长）")
	TEST_ASSERT_EQUAL(get_antag_playtime_unlock_text(61, traitor_missing), LANG("manual.antag_playtime_unlock_total", list(2, LANG("manual.job_playtime_type_living", null))), "61 分钟应向上取整为 2 小时并保留对应类型")
	TEST_ASSERT(!is_antag_playtime_eligible_from_exp(traitor_exp, ROLE_TRAITOR), "游戏时长不足时叛徒应不可参与")
	TEST_ASSERT(is_antag_playtime_eligible_from_exp(list(EXP_TYPE_LIVING = 1800), ROLE_TRAITOR), "游戏时长达到 30 小时后叛徒应解锁")
	TEST_ASSERT(is_antag_playtime_eligible_from_exp(list(EXP_TYPE_LIVING = 1800), ROLE_SYNDICATE_INFILTRATOR), "游戏时长达到 30 小时后辛迪加渗透舰应解锁")
	var/list/no_data_missing = get_missing_antag_playtime_requirements_from_exp(null, ROLE_TRAITOR)
	TEST_ASSERT_EQUAL(no_data_missing[1]["required_playtime"], 1800, "缺少经验记录时叛徒应按 30 小时未满足处理")

	var/list/brother_missing = get_missing_antag_playtime_requirements_from_exp(list(EXP_TYPE_LIVING = 899), ROLE_BROTHER)
	TEST_ASSERT_EQUAL(length(brother_missing), 1, "血兄弟只差 1 分钟游戏时长时应只返回 1 条缺失条件")
	TEST_ASSERT_EQUAL(brother_missing[1]["required_playtime"], 1, "血兄弟 899 分钟游戏时长距 15 小时应还差 1 分钟")
	TEST_ASSERT(findtext(brother_missing[1]["requirement_text"], "1"), "血兄弟剩余 1 分钟应向上取整显示为 1 小时")

	var/list/heretic_partial = list(
		JOB_CHAPLAIN = 1200,
		JOB_SECURITY_OFFICER = 1000,
	)
	var/list/heretic_missing = get_missing_antag_playtime_requirements_from_exp(heretic_partial, ROLE_HERETIC)
	TEST_ASSERT_EQUAL(length(heretic_missing), 1, "侍僧/异端牧师时长已满但安保部时长不足时应只返回安保部条件")
	TEST_ASSERT_EQUAL(heretic_missing[1]["experience_type"], EXP_TYPE_SECURITY, "侍僧/异端缺失条件应为安保部时长")
	TEST_ASSERT_EQUAL(heretic_missing[1]["required_playtime"], 500, "侍僧/异端 1000 分钟安保部时长距 25 小时应还差 500 分钟")
	var/heretic_security_text = heretic_missing[1]["requirement_text"]
	TEST_ASSERT(findtext(heretic_security_text, lang_localize_job_title(EXP_TYPE_SECURITY)), "侍僧/异端缺失文本应包含本地化部门名：[heretic_security_text]")
	TEST_ASSERT(findtext(heretic_security_text, "9"), "剩余 500 分钟应向上取整显示为 9 小时：[heretic_security_text]")
	var/list/heretic_chaplain_exp = list(
		JOB_CHAPLAIN = 600,
		JOB_SECURITY_OFFICER = 1500,
	)
	var/list/heretic_chaplain_missing = get_missing_antag_playtime_requirements_from_exp(heretic_chaplain_exp, ROLE_HERETIC)
	TEST_ASSERT_EQUAL(length(heretic_chaplain_missing), 1, "侍僧/异端安保部时长已满但牧师时长不足时应只返回牧师条件")
	TEST_ASSERT_EQUAL(heretic_chaplain_missing[1]["experience_type"], JOB_CHAPLAIN, "侍僧/异端缺失条件应为牧师时长")
	TEST_ASSERT_EQUAL(heretic_chaplain_missing[1]["required_playtime"], 600, "侍僧/异端 600 分钟牧师时长距 20 小时应还差 600 分钟")
	TEST_ASSERT(findtext(heretic_chaplain_missing[1]["requirement_text"], lang_localize_job_title(JOB_CHAPLAIN)), "牧师条件文本应包含本地化岗位名")
	TEST_ASSERT(is_antag_playtime_eligible_from_exp(list(JOB_CHAPLAIN = 1200, JOB_SECURITY_OFFICER = 1500), ROLE_HERETIC), "牧师 20 小时与安保部 25 小时均满足后侍僧/异端应解锁")
	var/list/cultist_missing = get_missing_antag_playtime_requirements_from_exp(heretic_partial, ROLE_CULTIST)
	TEST_ASSERT_EQUAL(length(cultist_missing), 1, "邪教徒应与异端同样按牧师与安保部条件检查")
	TEST_ASSERT_EQUAL(cultist_missing[1]["experience_type"], EXP_TYPE_SECURITY, "邪教徒缺失条件应为安保部时长")
	TEST_ASSERT_EQUAL(cultist_missing[1]["required_playtime"], 500, "邪教徒 1000 分钟安保部时长距 25 小时应还差 500 分钟")
	TEST_ASSERT(is_antag_playtime_eligible_from_exp(list(JOB_CHAPLAIN = 1200, JOB_SECURITY_OFFICER = 1500), ROLE_CULTIST), "牧师 20 小时与安保部 25 小时均满足后邪教徒应解锁")

	var/list/spy_partial = list(
		EXP_TYPE_LIVING = 1800,
		JOB_STATION_ENGINEER = 299,
	)
	var/list/spy_missing = get_missing_antag_playtime_requirements_from_exp(spy_partial, ROLE_SPY)
	TEST_ASSERT_EQUAL(length(spy_missing), 1, "间谍游戏时长已满但工程师时长不足时应只返回工程师条件")
	TEST_ASSERT_EQUAL(spy_missing[1]["experience_type"], JOB_STATION_ENGINEER, "间谍缺失条件应为站点工程师时长")
	TEST_ASSERT_EQUAL(spy_missing[1]["required_playtime"], 1, "间谍 299 分钟站点工程师时长距 5 小时应还差 1 分钟")
	TEST_ASSERT(findtext(spy_missing[1]["requirement_text"], lang_localize_job_title(JOB_STATION_ENGINEER)), "间谍缺失文本应包含本地化工程师岗位名")
	TEST_ASSERT(is_antag_playtime_eligible_from_exp(list(EXP_TYPE_LIVING = 1800, JOB_STATION_ENGINEER = 300), ROLE_SPY), "游戏时长 30 小时与站点工程师 5 小时均满足后间谍应解锁")

	var/list/wizard_satisfied = list(
		JOB_SECURITY_OFFICER = 1500,
		JOB_WARDEN = 300,
		JOB_STATION_ENGINEER = 900,
		JOB_MEDICAL_DOCTOR = 900,
		JOB_CAPTAIN = 600,
	)
	TEST_ASSERT(is_antag_playtime_eligible_from_exp(wizard_satisfied, ROLE_WIZARD), "巫师四部门与舰长时长全部满足时应解锁")
	TEST_ASSERT_EQUAL(get_antag_playtime_total_remaining_from_exp(wizard_satisfied, ROLE_WIZARD), 0, "巫师全部条件满足时合计剩余应为 0")
	var/list/wizard_partial = wizard_satisfied.Copy()
	wizard_partial[JOB_SECURITY_OFFICER] = 1200
	wizard_partial[JOB_STATION_ENGINEER] = 840
	var/list/wizard_missing = get_missing_antag_playtime_requirements_from_exp(wizard_partial, ROLE_WIZARD_MIDROUND)
	TEST_ASSERT_EQUAL(length(wizard_missing), 2, "巫师应同时列出安保部与工程部两个未满足条件")
	TEST_ASSERT_EQUAL(wizard_missing[1]["experience_type"], EXP_TYPE_SECURITY, "巫师第一个缺失条件应为安保部时长")
	TEST_ASSERT_EQUAL(wizard_missing[1]["required_playtime"], 300, "巫师 1500 分钟安保部时长距 30 小时应还差 300 分钟")
	TEST_ASSERT_EQUAL(wizard_missing[2]["experience_type"], EXP_TYPE_ENGINEERING, "巫师第二个缺失条件应为工程部时长")
	TEST_ASSERT_EQUAL(wizard_missing[2]["required_playtime"], 60, "巫师 840 分钟工程部时长距 15 小时应还差 60 分钟")
	TEST_ASSERT_EQUAL(get_antag_playtime_total_remaining_from_exp(wizard_partial, ROLE_WIZARD_MIDROUND), 360, "巫师所有缺失条件合计应还差 360 分钟")
	var/list/wizard_missing_types = list()
	for(var/list/requirement as anything in wizard_missing)
		wizard_missing_types += get_playtime_requirement_type_label(requirement["experience_type"])
	var/wizard_unlock_text = get_antag_playtime_unlock_text(360, wizard_missing)
	TEST_ASSERT_EQUAL(wizard_unlock_text, LANG("manual.antag_playtime_unlock_total", list(6, jointext(wizard_missing_types, LANG("manual.antag_playtime_unlock_separator", null)))), "巫师 300+60 分钟应合计显示为还需 6 小时解锁，并列出安保部与工程部")
	TEST_ASSERT(findtext(wizard_unlock_text, get_playtime_requirement_type_label(EXP_TYPE_SECURITY)), "巫师解锁提示应标明安保部：[wizard_unlock_text]")
	TEST_ASSERT(findtext(wizard_unlock_text, get_playtime_requirement_type_label(EXP_TYPE_ENGINEERING)), "巫师解锁提示应标明工程部：[wizard_unlock_text]")
	TEST_ASSERT_EQUAL(get_antag_playtime_total_remaining_from_exp(list(), ROLE_WIZARD), 4200, "巫师全部条件未满足时应合计还差 4200 分钟")
	var/list/wizard_all_missing = get_missing_antag_playtime_requirements_from_exp(list(), ROLE_WIZARD)
	var/wizard_all_unlock_text = get_antag_playtime_unlock_text(4200, wizard_all_missing)
	TEST_ASSERT(findtext(wizard_all_unlock_text, "70"), "巫师全部条件未满足时应合计显示为还需 70 小时解锁：[wizard_all_unlock_text]")
	TEST_ASSERT(findtext(wizard_all_unlock_text, get_playtime_requirement_type_label(EXP_TYPE_SECURITY)), "巫师全部条件提示应标明安保部：[wizard_all_unlock_text]")
	TEST_ASSERT(findtext(wizard_all_unlock_text, get_playtime_requirement_type_label(EXP_TYPE_ENGINEERING)), "巫师全部条件提示应标明工程部：[wizard_all_unlock_text]")
	TEST_ASSERT(findtext(wizard_all_unlock_text, get_playtime_requirement_type_label(EXP_TYPE_MEDICAL)), "巫师全部条件提示应标明医疗部：[wizard_all_unlock_text]")
	TEST_ASSERT(findtext(wizard_all_unlock_text, get_playtime_requirement_type_label(JOB_CAPTAIN)), "巫师全部条件提示应标明舰长：[wizard_all_unlock_text]")

	var/list/nuke_satisfied = list(
		JOB_MEDICAL_DOCTOR = 900,
		JOB_SECURITY_OFFICER = 900,
		JOB_STATION_ENGINEER = 900,
		JOB_CAPTAIN = 900,
	)
	TEST_ASSERT(is_antag_playtime_eligible_from_exp(nuke_satisfied, ROLE_OPERATIVE), "核特工四部门时长全部满足时应解锁")
	nuke_satisfied[JOB_CAPTAIN] = 899
	var/list/nuke_missing = get_missing_antag_playtime_requirements_from_exp(nuke_satisfied, ROLE_OPERATIVE_MIDROUND)
	TEST_ASSERT_EQUAL(length(nuke_missing), 1, "核特工仅指挥部时长不足时应只返回指挥部条件")
	TEST_ASSERT_EQUAL(nuke_missing[1]["experience_type"], EXP_TYPE_COMMAND, "核特工缺失条件应为指挥部时长")
	TEST_ASSERT_EQUAL(nuke_missing[1]["required_playtime"], 1, "核特工 899 分钟指挥部时长距 15 小时应还差 1 分钟")

	var/list/clownop_exp = list(
		JOB_MEDICAL_DOCTOR = 900,
		JOB_SECURITY_OFFICER = 900,
		JOB_STATION_ENGINEER = 900,
		JOB_CAPTAIN = 900,
		JOB_CLOWN = 900,
	)
	TEST_ASSERT(is_antag_playtime_eligible_from_exp(clownop_exp, ROLE_CLOWN_OPERATIVE), "小丑核特工四部门与小丑时长全部满足时应解锁")
	TEST_ASSERT(is_antag_playtime_eligible_from_exp(clownop_exp, ROLE_CLOWN_OPERATIVE_MIDROUND), "小丑核袭击者四部门与小丑时长全部满足时应解锁")
	clownop_exp[JOB_CLOWN] = 899
	var/list/clownop_missing = get_missing_antag_playtime_requirements_from_exp(clownop_exp, ROLE_CLOWN_OPERATIVE)
	TEST_ASSERT_EQUAL(length(clownop_missing), 1, "小丑核特工仅小丑时长不足时应只返回小丑条件")
	TEST_ASSERT_EQUAL(clownop_missing[1]["experience_type"], JOB_CLOWN, "小丑核特工缺失条件应为小丑时长")
	TEST_ASSERT_EQUAL(clownop_missing[1]["required_playtime"], 1, "小丑核特工 899 分钟小丑时长距 15 小时应还差 1 分钟")
	TEST_ASSERT(findtext(clownop_missing[1]["requirement_text"], lang_localize_job_title(JOB_CLOWN)), "小丑核特工缺失文本应包含本地化小丑岗位名")
	TEST_ASSERT_EQUAL(get_antag_playtime_total_remaining_from_exp(clownop_exp, ROLE_CLOWN_OPERATIVE), 1, "小丑核特工仅小丑时长不足时合计应还差 1 分钟")
	TEST_ASSERT_EQUAL(get_antag_playtime_unlock_text(1, clownop_missing), LANG("manual.antag_playtime_unlock_total", list(1, get_playtime_requirement_type_label(JOB_CLOWN))), "剩余 1 分钟应显示为一共还需 1 小时解锁（小丑）")

	var/list/ninja_satisfied = list(
		JOB_ROBOTICIST = 600,
		JOB_RESEARCH_DIRECTOR = 480,
		JOB_SECURITY_OFFICER = 600,
	)
	TEST_ASSERT(is_antag_playtime_eligible_from_exp(ninja_satisfied, ROLE_NINJA), "太空忍者机器人专家、研究主管与安保部时长全部满足时应解锁")
	ninja_satisfied[JOB_ROBOTICIST] = 599
	var/list/ninja_missing = get_missing_antag_playtime_requirements_from_exp(ninja_satisfied, ROLE_NINJA)
	TEST_ASSERT_EQUAL(length(ninja_missing), 1, "太空忍者仅机器人专家时长不足时应只返回该条件")
	TEST_ASSERT_EQUAL(ninja_missing[1]["experience_type"], JOB_ROBOTICIST, "太空忍者缺失条件应为机器人专家时长")
	TEST_ASSERT_EQUAL(ninja_missing[1]["required_playtime"], 1, "太空忍者 599 分钟机器人专家时长距 10 小时应还差 1 分钟")
