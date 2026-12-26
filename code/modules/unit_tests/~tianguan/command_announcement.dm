/// Regression tests for holographic command announcements and ERT/NukeOp squad communicators.
/datum/unit_test/tianguan_command_announcement

/datum/unit_test/tianguan_command_announcement/Run()
	test_hold_duration_scales_with_length()
	test_icons_and_maptext_theme()
	test_team_matching_and_communicator_distribution()

/datum/unit_test/tianguan_command_announcement/proc/test_hold_duration_scales_with_length()
	var/short_hold = command_announcement_hold_duration(5)
	var/medium_hold = command_announcement_hold_duration(40)
	var/long_hold = command_announcement_hold_duration(80)
	TEST_ASSERT_EQUAL(short_hold, 7 SECONDS, "短公告应保底停留 7 秒")
	TEST_ASSERT(medium_hold > short_hold && medium_hold < 16 SECONDS, "中等长度公告应按字数延长停留时间")
	TEST_ASSERT_EQUAL(long_hold, 16 SECONDS, "长公告应上限停留 16 秒")

/datum/unit_test/tianguan_command_announcement/proc/test_icons_and_maptext_theme()
	var/mob/living/carbon/human/consistent/speaker = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	var/icon/blue_panel = build_command_announcement_icon(speaker, FALSE)
	var/icon/red_panel = build_command_announcement_icon(speaker, TRUE)
	TEST_ASSERT_EQUAL(blue_panel.Width(), 58, "头像底图宽度应紧凑为 58px 而不是整块 360px 透明垫片")
	TEST_ASSERT_EQUAL(blue_panel.Height(), 58, "头像底图高度应紧凑为 58px")
	TEST_ASSERT_NOTEQUAL(blue_panel.GetPixel(1, 1), red_panel.GetPixel(1, 1), "红色主题头像边框应与蓝色主题区分")

	var/list/blue_scans = get_command_announcement_scanline_icons(FALSE)
	var/list/red_scans = get_command_announcement_scanline_icons(TRUE)
	TEST_ASSERT_EQUAL(length(blue_scans), 3, "蓝色扫描线应静态缓存 3 帧")
	TEST_ASSERT_EQUAL(length(red_scans), 3, "红色扫描线应静态缓存 3 帧")
	TEST_ASSERT_EQUAL(blue_scans, get_command_announcement_scanline_icons(FALSE), "重复获取扫描线应复用静态缓存")
	var/icon/first_scan = blue_scans[1]
	TEST_ASSERT_EQUAL(first_scan.Width(), 54, "扫描线宽度应严格匹配 54px 内框")
	TEST_ASSERT_EQUAL(first_scan.Height(), 54, "扫描线高度应严格匹配 54px 内框")
	TEST_ASSERT_NOTNULL(first_scan.GetPixel(1, 1), "第 0 帧扫描线第 1 行应落在 1-based 有效坐标内")

	var/blue_markup = build_command_announcement_maptext("指挥部", "<script>", "— 舰长，舰长", FALSE)
	var/red_markup = build_command_announcement_maptext("核特工小队", "行动开始", "— 队长，特工", TRUE)
	TEST_ASSERT(findtext(blue_markup, "&lt;script&gt;"), "公告正文必须经过 HTML 转义")
	TEST_ASSERT(findtext(blue_markup, "#45b7ff"), "普通主题应使用蓝色标题色")
	TEST_ASSERT(findtext(red_markup, "#ff5a5a"), "核特工主题应使用红色标题色")

/datum/unit_test/tianguan_command_announcement/proc/test_team_matching_and_communicator_distribution()
	var/mob/living/carbon/human/consistent/ert_member = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	ert_member.mind_initialize()
	var/datum/team/ert/ert_team = new
	ert_team.mission = new /datum/objective()
	ert_team.mission.explanation_text = "测试任务"
	var/datum/antagonist/ert/security/ert_antag = new
	ert_antag.equip_ert = FALSE
	ert_member.mind.add_antag_datum(ert_antag, ert_team)

	var/mob/living/carbon/human/consistent/nuke_leader = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	nuke_leader.mind_initialize()
	var/datum/team/nuclear/nuke_team = new
	var/datum/antagonist/nukeop/leader/nuke_antag = new
	nuke_antag.spawn_ship = FALSE
	nuke_antag.send_to_spawnpoint = FALSE
	nuke_antag.give_bonus_tc = FALSE
	nuke_leader.mind.add_antag_datum(nuke_antag, nuke_team)

	TEST_ASSERT_EQUAL(get_command_announcement_team_for_mob(ert_member, /datum/team/ert), ert_team, "ERT 成员应匹配 ERT 小队")
	TEST_ASSERT_NULL(get_command_announcement_team_for_mob(ert_member, /datum/team/nuclear), "ERT 成员不应匹配核特工通话器")
	TEST_ASSERT_EQUAL(get_command_announcement_team_for_mob(nuke_leader, /datum/team/nuclear), nuke_team, "核特工队长应匹配核特工小队")
	TEST_ASSERT_NULL(get_command_announcement_team_for_mob(nuke_leader, /datum/team/ert), "核特工成员不应匹配 ERT 通话器")

	var/obj/item/ert_squad_communicator/nuclear/leader_comm = locate(/obj/item/ert_squad_communicator/nuclear) in nuke_leader.get_all_contents()
	TEST_ASSERT_NOTNULL(leader_comm, "核特工队长在 on_gain 后应持有核特工队长通话器")

	var/datum/antagonist/ert/official/official_type = /datum/antagonist/ert/official
	var/datum/antagonist/ert/intern/intern_type = /datum/antagonist/ert/intern
	TEST_ASSERT(!initial(official_type.give_squad_communicator), "中央指挥部官员不应自动配发 ERT 小队通话器")
	TEST_ASSERT(!initial(intern_type.give_squad_communicator), "中央指挥部实习生不应自动配发 ERT 小队通话器")

	qdel(ert_team)
	qdel(nuke_team)
