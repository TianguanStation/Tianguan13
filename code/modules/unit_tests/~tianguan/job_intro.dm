/// Regression coverage for the job introduction panel's eligibility check, payload, and close timing.
/datum/unit_test/tianguan_job_intro

/datum/unit_test/tianguan_job_intro/Run()
	var/datum/job/assistant = SSjob.get_job_type(/datum/job/assistant)
	TEST_ASSERT_NOTNULL(assistant, "The assistant job should exist")

	var/mob/living/carbon/human/consistent/human = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	human.mind_initialize()
	var/datum/client_interface/mock_client = new
	mock_client.prefs = new(mock_client)
	human.mock_client = mock_client
	var/datum/job/unassigned = SSjob.get_job_type(/datum/job/unassigned)
	human.mind.set_assigned_role(unassigned)
	TEST_ASSERT(!human.tianguan_job_intro_eligible(), "Unassigned players should not see the introduction panel")
	human.mind.set_assigned_role(assistant)

	mock_client.prefs.exp[assistant.title] = 0
	TEST_ASSERT(human.tianguan_job_intro_eligible(), "A player with no hours in the job should see the introduction panel")
	mock_client.prefs.exp[assistant.title] = 20 * 60 - 1
	TEST_ASSERT(human.tianguan_job_intro_eligible(), "A player with 1199 minutes in the job should still see the introduction panel")
	mock_client.prefs.exp[assistant.title] = 20 * 60
	TEST_ASSERT(!human.tianguan_job_intro_eligible(), "A player with exactly 20 hours in the job should not see the introduction panel")
	mock_client.prefs.exp[assistant.title] = 20 * 60 + 1
	TEST_ASSERT(!human.tianguan_job_intro_eligible(), "A player with more than 20 hours in the job should not see the introduction panel")

	var/datum/tianguan_job_intro_panel/panel = new(human, assistant)
	var/list/static_data = panel.ui_static_data(human)
	TEST_ASSERT_EQUAL(static_data["job_name"], lang_localize_job_title(assistant.title), "The TGUI payload should contain the localized job name")
	TEST_ASSERT(istext(static_data["hud_icon"]) && length(static_data["hud_icon"]) > 100, "The TGUI payload should contain the enlarged job HUD as image data")
	TEST_ASSERT_EQUAL(static_data["intro"], "职业介绍内容占位。", "Jobs without configured text should keep the placeholder introduction")

	var/datum/job/captain = SSjob.get_job_type(/datum/job/captain)
	var/datum/tianguan_job_intro_panel/captain_panel = new(human, captain)
	var/list/captain_data = captain_panel.ui_static_data(human)
	TEST_ASSERT(findtext(captain_data["intro"], "舰长负责整座空间站与全体船员") > 0, "The captain's introduction should be populated")
	TEST_ASSERT(findtext(captain_data["intro"], "确保所有事情都做正确") > 0, "The captain's introduction should include the full briefing")
	TEST_ASSERT(findtext(captain_data["should"], "向船员宣布本次轮班的任务") > 0, "The captain's duties should be populated")
	TEST_ASSERT(findtext(captain_data["should"], "任务。\n\n使用通讯控制台") > 0, "The captain's duties should be split into paragraphs")
	TEST_ASSERT(findtext(captain_data["should"], "资本主义。)\n\n在有危险") > 0, "The parenthetical duty should stay together while the next duty starts a new paragraph")
	TEST_ASSERT(findtext(captain_data["should_not"], "弄丢你的核磁盘") > 0, "The captain's prohibitions should be populated")
	TEST_ASSERT(findtext(captain_data["should_not"], "核磁盘。\n\n懒政。") > 0, "The captain's prohibitions should be split into paragraphs")
	TEST_ASSERT_EQUAL(captain_data["guide"], "清楚了解你的通讯控制台作用，当空间站有解决不了的危险时呼叫紧急穿梭机。(当然别忘了问其他主管的意见）", "The captain's basic operations guide should be populated")

	panel.close_available_at = world.time + 10 SECONDS
	TEST_ASSERT(!panel.can_close(), "The intro panel must not be closable during its first ten seconds")
	var/list/ui_data = panel.ui_data(human)
	TEST_ASSERT_EQUAL(ui_data["close_delay_seconds"], 10, "The TGUI payload should start with a ten-second close countdown")
	panel.close_available_at = world.time
	TEST_ASSERT(panel.can_close(), "The intro panel should be closable once ten seconds have elapsed")
	QDEL_NULL(captain_panel)
	QDEL_NULL(panel)
