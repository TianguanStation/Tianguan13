/// 回归验证 fb-354（AI 无法通过聊天链接追踪佩戴舰长备用金卡的代理舰长）：
/// 1) 代理舰长（real_name = "Alice"，佩戴 /obj/item/card/id/advanced/gold/captains_spare，
///    name == "Alice (as Captain)"）在无线电（track=Alice）、zh-Hans 下的本地/中继语音
///    （可见显示保留「作为」，track= 参数保持未本地化规范名）、PDA 消息（track=Captain）
///    三种聊天链接下均可被 AI 正常追踪；
/// 2) 负向防超游校验：遮面说话者（name == "Captain" 或 "Unknown"）不得被 track=<真名> 追踪，
///    精确匹配优先级高于可见身份回退，且不可追踪目标（can_track == FALSE）不得被匹配。
/datum/unit_test/tianguan_ai_tracking_acting_captain
	var/saved_locale

/datum/unit_test/tianguan_ai_tracking_acting_captain/Destroy()
	if(!isnull(saved_locale))
		GLOB.i18n_server_locale = saved_locale
		saved_locale = null
	return ..()

/datum/unit_test/tianguan_ai_tracking_acting_captain/Run()
	saved_locale = GLOB.i18n_server_locale
	GLOB.i18n_server_locale = LANGUAGE_LOCALE_ZH_HANS

	var/turf/station_turf
	var/obj/effect/landmark/observer_start/observer_point = locate(/obj/effect/landmark/observer_start) in GLOB.landmarks_list
	if(observer_point)
		var/turf/candidate = get_turf(observer_point)
		if(candidate && is_station_level(candidate.z) && isopenturf(candidate))
			station_turf = candidate
	if(isnull(station_turf))
		for(var/station_z in SSmapping.levels_by_trait(ZTRAIT_STATION))
			for(var/turf/open/floor/candidate in Z_TURFS(station_z))
				if(!candidate.is_blocked_turf(exclude_mobs = TRUE))
					station_turf = candidate
					break
			if(station_turf)
				break
	if(isnull(station_turf))
		var/list/station_levels = SSmapping.levels_by_trait(ZTRAIT_STATION)
		if(length(station_levels))
			var/turf/fallback = locate(round(world.maxx * 0.5), round(world.maxy * 0.5), station_levels[1])
			if(isopenturf(fallback))
				station_turf = fallback
	TEST_ASSERT_NOTNULL(station_turf, "应能在空间站楼层找到可用格用于 AI 摄像头追踪测试")

	var/turf/room_turf = station_turf
	var/turf/ai_turf = run_loc_floor_top_right
	var/obj/machinery/camera/cam = allocate(/obj/machinery/camera, room_turf)
	TEST_ASSERT(cam.can_use(), "测试房间的监控摄像头应处于可用状态")

	var/mob/dead/observer/fake_ghost = allocate(/mob/dead/observer, ai_turf)
	var/mob/living/silicon/ai/ai = allocate(/mob/living/silicon/ai, ai_turf, fake_ghost)
	TEST_ASSERT_NOTNULL(ai.ai_tracking_tool, "AI 应初始化 ai_tracking_tool")

	// 创建代理舰长 Alice，佩戴舰长备用金卡
	var/mob/living/carbon/human/consistent/alice = allocate(/mob/living/carbon/human/consistent, room_turf)
	alice.fully_replace_character_name(null, "Alice")
	var/obj/item/clothing/under/color/grey/alice_suit = allocate(/obj/item/clothing/under/color/grey)
	TEST_ASSERT(alice.equip_to_slot_if_possible(alice_suit, ITEM_SLOT_ICLOTHING, disable_warning = TRUE), "代理舰长应能穿上基础制服以佩戴 ID 卡")
	var/obj/item/card/id/advanced/gold/captains_spare/spare_id = allocate(/obj/item/card/id/advanced/gold/captains_spare)
	TEST_ASSERT(alice.equip_to_slot_if_possible(spare_id, ITEM_SLOT_ID, disable_warning = TRUE), "代理舰长应能佩戴舰长备用金卡")
	alice.update_visible_name()
	TEST_ASSERT_EQUAL(alice.name, "Alice (as Captain)", "佩戴舰长备用金卡的代理舰长可见名应为 Alice (as Captain)")
	TEST_ASSERT(alice.can_track(ai), "位于摄像头视野内的代理舰长应满足 can_track(ai)")

	// (a) 无线电聊天链接（virtualspeaker -> track=Alice）
	var/obj/item/radio/radio = allocate(/obj/item/radio, room_turf)
	var/atom/movable/virtualspeaker/vs_alice = allocate(/atom/movable/virtualspeaker, null, alice, radio)
	var/radio_html = ai.compose_message(vs_alice, /datum/language/common, "All hands on deck.", FREQ_COMMON, RADIO_CHANNEL_COMMON, null, list())
	var/track_marker = ";track="
	var/track_pos = findtext(radio_html, track_marker)
	TEST_ASSERT(track_pos > 0, "无线电聊天消息应为 AI 生成 track= 链接：[radio_html]")
	var/track_start = track_pos + length(track_marker)
	var/track_end = findtext(radio_html, "'", track_start)
	TEST_ASSERT(track_end > track_start, "无线电 track= 链接应完整闭合：[radio_html]")
	var/radio_track_param = copytext(radio_html, track_start, track_end)
	TEST_ASSERT_EQUAL(radio_track_param, "Alice", "代理舰长无线电 track= 参数应为未本地化的 Alice：[radio_html]")

	ai.ai_tracking_tool.reset_tracking()
	ai.ai_tracking_tool.track_name(ai, radio_track_param)
	TEST_ASSERT_EQUAL(ai.ai_tracking_tool.tracked_mob, alice, "AI 点击代理舰长无线电链接 (track=Alice) 应能追踪到 Alice (fb-354)")

	// (b) zh-Hans 下的本地与中继语音：显示保留「作为」，track= 规范名保持 unlocalized " (as ...)"
	var/display_voice = alice.get_message_voice()
	var/canonical_voice = alice.get_message_voice(localize = FALSE)
	TEST_ASSERT(findtext(display_voice, "作为"), "zh-Hans 下本地/中继显示名应保留本地化「作为」：[display_voice]")
	TEST_ASSERT_EQUAL(canonical_voice, "Alice (as Captain)", "规范 track 名必须保持未本地化的 Alice (as Captain)：[canonical_voice]")

	var/local_html = ai.compose_message(alice, /datum/language/common, "Status report.", null, null, null, list())
	TEST_ASSERT(findtext(local_html, "作为"), "zh-Hans 下聊天可见文本应保留「作为」：[local_html]")
	// 验证 relay_speech 路径在 zh-Hans 下无报错执行，且规范 track 名可准确追踪
	ai.relay_speech(alice, /datum/language/common, "Status report.", null, list())
	ai.ai_tracking_tool.reset_tracking()
	ai.ai_tracking_tool.track_name(ai, canonical_voice)
	TEST_ASSERT_EQUAL(ai.ai_tracking_tool.tracked_mob, alice, "AI 点击中继语音链接 (track=Alice (as Captain)) 应能追踪到 Alice (fb-354)")

	// (c) PDA 消息链接（track=Captain）
	TEST_ASSERT_EQUAL(spare_id.registered_name, "Captain", "舰长备用金卡的 registered_name 应为 Captain")
	ai.ai_tracking_tool.reset_tracking()
	ai.ai_tracking_tool.track_name(ai, spare_id.registered_name)
	TEST_ASSERT_EQUAL(ai.ai_tracking_tool.tracked_mob, alice, "AI 点击代理舰长 PDA 消息链接 (track=Captain) 应能追踪到 Alice (fb-354)")

	// (d) 负向防超游校验：遮面者（name == "Captain" / "Unknown"）不得被 track=<真名> 追踪
	var/mob/living/carbon/human/consistent/obscured_cap = allocate(/mob/living/carbon/human/consistent, room_turf)
	obscured_cap.fully_replace_character_name(null, "Bob")
	var/obj/item/clothing/under/color/grey/bob_suit = allocate(/obj/item/clothing/under/color/grey)
	TEST_ASSERT(obscured_cap.equip_to_slot_if_possible(bob_suit, ITEM_SLOT_ICLOTHING, disable_warning = TRUE), "遮面测试目标应能穿上制服")
	var/obj/item/card/id/advanced/gold/captains_spare/bob_spare = allocate(/obj/item/card/id/advanced/gold/captains_spare)
	TEST_ASSERT(obscured_cap.equip_to_slot_if_possible(bob_spare, ITEM_SLOT_ID, disable_warning = TRUE), "遮面测试目标应能佩戴舰长备用金卡")
	var/obj/item/bodypart/head/bob_head = obscured_cap.get_bodypart(BODY_ZONE_HEAD)
	ADD_TRAIT(bob_head, TRAIT_DISFIGURED, TRAIT_SOURCE_UNIT_TESTS)
	obscured_cap.update_visible_name()
	TEST_ASSERT_EQUAL(obscured_cap.name, "Captain", "遮面且佩戴舰长卡的可见名应仅为 Captain")
	TEST_ASSERT(obscured_cap.can_track(ai), "遮面舰长在摄像头视野内应可被按可见名追踪")

	ai.ai_tracking_tool.reset_tracking()
	ai.ai_tracking_tool.track_name(ai, "Bob")
	TEST_ASSERT_NULL(ai.ai_tracking_tool.tracked_mob, "遮面说话者（name == Captain）不得被 track=Bob 追踪，防止超游泄露 (fb-354)")

	// 精确匹配优先级高于可见身份回退：当同时存在 name=="Captain" 与 name=="Alice (as Captain)" 时，track=Captain 必须优先命中精确匹配
	ai.ai_tracking_tool.reset_tracking()
	ai.ai_tracking_tool.track_name(ai, "Captain")
	TEST_ASSERT_EQUAL(ai.ai_tracking_tool.tracked_mob, obscured_cap, "存在精确匹配 name == Captain 时，应优先命中精确匹配而非回退匹配 (fb-354)")

	var/mob/living/carbon/human/consistent/unknown_mob = allocate(/mob/living/carbon/human/consistent, room_turf)
	unknown_mob.fully_replace_character_name(null, "Charlie")
	ADD_TRAIT(unknown_mob, TRAIT_UNKNOWN_APPEARANCE, TRAIT_SOURCE_UNIT_TESTS)
	unknown_mob.update_visible_name()
	TEST_ASSERT_EQUAL(unknown_mob.name, "Unknown", "未知外貌目标的可见名应为 Unknown")

	ai.ai_tracking_tool.reset_tracking()
	ai.ai_tracking_tool.track_name(ai, "Charlie")
	TEST_ASSERT_NULL(ai.ai_tracking_tool.tracked_mob, "未知外貌目标（name == Unknown）不得被 track=Charlie 追踪 (fb-354)")

	// 不可追踪的代理舰长不得被回退匹配
	alice.invisibility = INVISIBILITY_MAXIMUM
	TEST_ASSERT(!alice.can_track(ai), "隐身代理舰长应满足 !can_track(ai)")
	ai.ai_tracking_tool.reset_tracking()
	ai.ai_tracking_tool.track_name(ai, "Alice")
	TEST_ASSERT_NULL(ai.ai_tracking_tool.tracked_mob, "不满足 can_track 的代理舰长不得被 track=Alice 追踪 (fb-354)")

	GLOB.i18n_server_locale = saved_locale
	saved_locale = null
