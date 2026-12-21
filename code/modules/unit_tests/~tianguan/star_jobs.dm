/// 验证纳米传讯顾问与纳米传讯船员训练师的职业限制与 mentors_only 机制：
/// 1) 纳米传讯顾问为天关之星限制、恢复常规船员/指挥经验配置且不限人类；
/// 2) 纳米传讯船员训练师为仅导师职业（mentors_only），按普通船员时长计算且不受主管时长配置覆盖；
/// 3) 溢出职业与 HR 职位管理程序排除 mentors_only 职业，JOB_NOT_MENTOR 返回有效提示文本。
/datum/unit_test/tianguan_star_jobs

/datum/unit_test/tianguan_star_jobs/Run()
	var/datum/job/consultant = SSjob.get_job_type(/datum/job/nanotrasen_consultant)
	TEST_ASSERT_NOTNULL(consultant, "应存在 /datum/job/nanotrasen_consultant")
	TEST_ASSERT(consultant.tianguan_stars_only, "纳米传讯顾问应保留 tianguan_stars_only = TRUE")
	TEST_ASSERT(!consultant.mentors_only, "纳米传讯顾问不应为 mentors_only")
	TEST_ASSERT_EQUAL(consultant.exp_required_type, EXP_TYPE_CREW, "纳米传讯顾问基础经验类型应为 EXP_TYPE_CREW")
	TEST_ASSERT_EQUAL(consultant.exp_required_type_department, EXP_TYPE_COMMAND, "纳米传讯顾问部门经验类型应为 EXP_TYPE_COMMAND")
	TEST_ASSERT_EQUAL(consultant.exp_granted_type, EXP_TYPE_CREW, "纳米传讯顾问授予经验类型应为 EXP_TYPE_CREW")
	TEST_ASSERT_EQUAL(consultant.human_authority, JOB_AUTHORITY_NON_HUMANS_ALLOWED, "纳米传讯顾问应取消仅限人类限制")
	TEST_ASSERT(consultant in SSjob.experience_jobs_map[EXP_TYPE_CREW], "纳米传讯顾问应计入 EXP_TYPE_CREW 时长")
	TEST_ASSERT(consultant in SSjob.experience_jobs_map[EXP_TYPE_COMMAND], "纳米传讯顾问应计入 EXP_TYPE_COMMAND 时长")

	var/datum/job/trainer = SSjob.get_job_type(/datum/job/nanotrasen_crew_trainer)
	TEST_ASSERT_NOTNULL(trainer, "应存在 /datum/job/nanotrasen_crew_trainer")
	TEST_ASSERT(trainer.mentors_only, "纳米传讯船员训练师应为 mentors_only = TRUE")
	TEST_ASSERT(!trainer.tianguan_stars_only, "纳米传讯船员训练师不应为 tianguan_stars_only")
	TEST_ASSERT_EQUAL(trainer.exp_required_type, EXP_TYPE_CREW, "纳米传讯船员训练师基础经验类型应为 EXP_TYPE_CREW")
	TEST_ASSERT_EQUAL(trainer.exp_required_type_department, "", "纳米传讯船员训练师不应设置 exp_required_type_department")
	TEST_ASSERT_EQUAL(trainer.exp_granted_type, EXP_TYPE_CREW, "纳米传讯船员训练师授予经验类型应为 EXP_TYPE_CREW")
	TEST_ASSERT_EQUAL(trainer.get_exp_req_type(), EXP_TYPE_CREW, "纳米传讯船员训练师实际校验的经验类型应为 EXP_TYPE_CREW")
	TEST_ASSERT_EQUAL(trainer.get_exp_req_amount(), trainer.exp_requirements, "纳米传讯船员训练师不应被主管小时数覆盖")

	for(var/datum/job/overflow_job as anything in SSjob.get_valid_overflow_jobs())
		if(overflow_job.mentors_only)
			TEST_FAIL("溢出职业清单不应包含 mentors_only 职业：[overflow_job.type]")
		if(overflow_job.tianguan_stars_only)
			TEST_FAIL("溢出职业清单不应包含 tianguan_stars_only 职业：[overflow_job.type]")

	var/datum/computer_file/program/job_management/hr = allocate(/datum/computer_file/program/job_management)
	TEST_ASSERT(!hr.can_edit_job(trainer), "HR 职位管理程序不应允许修改纳米传讯船员训练师槽位")
	var/datum/job/assistant/mentor_probe = allocate(/datum/job/assistant)
	mentor_probe.mentors_only = TRUE
	TEST_ASSERT(!hr.can_edit_job(mentor_probe), "HR 职位管理程序应排除 mentors_only 职业")

	TEST_ASSERT_NOTEQUAL(JOB_NOT_MENTOR, JOB_NOT_TIANGUAN_STAR, "JOB_NOT_MENTOR 不应与 JOB_NOT_TIANGUAN_STAR 冲突")
	var/mentor_error = get_job_unavailable_error_message(JOB_NOT_MENTOR, JOB_NT_TRN)
	TEST_ASSERT_NOTEQUAL(mentor_error, GENERIC_JOB_UNAVAILABLE_ERROR, "JOB_NOT_MENTOR 应返回专属提示而非未知错误")
