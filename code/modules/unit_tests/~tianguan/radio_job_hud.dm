/// 验证无线电职业 HUD（modular_tianguan/modules/radio_job_hud）：
/// 1) 聊天图集只收录职业/AI/无 ID 图标（不含血条、通缉等无关 hud.dmi 状态），并补全 SPLURT 独有职业图标；
/// 2) 人类随佩戴/手持 ID 卡、改职称、换 trim 即时切换图标与悬停职称，特殊字符做 HTML 转义；
/// 3) 匿名电台、姓名覆写、未知外貌/声音与独立变声伪装均回退无 ID 图标；绑定 ID 声纹伪装沿用伪造 ID；
/// 4) AI 与已部署 AI shell 显示 AI 图标；未部署 shell、普通机器人与机械设备不显示 HUD。
/datum/unit_test/tianguan_radio_job_hud

/datum/unit_test/tianguan_radio_job_hud/Run()
	var/datum/asset/spritesheet_batched/chat/sheet = get_asset_datum(/datum/asset/spritesheet_batched/chat)
	sheet.ensure_ready()

	var/no_id_sprite = radio_job_hud_sprite_name(DEFAULT_HUDS_DMI, SECHUD_NO_ID)
	var/ai_sprite = radio_job_hud_sprite_name(DEFAULT_HUDS_DMI, "hudai")
	var/captain_sprite = radio_job_hud_sprite_name(DEFAULT_HUDS_DMI, SECHUD_CAPTAIN)
	var/trainer_sprite = radio_job_hud_sprite_name(DEFAULT_HUDS_DMI, SECHUD_NT_CREWTRAINER)
	var/uar_sprite = radio_job_hud_sprite_name(/datum/id_trim/job/uar_inspector::sechud_icon, /datum/id_trim/job/uar_inspector::sechud_icon_state)

	TEST_ASSERT_NOTNULL(sheet.icon_tag(no_id_sprite), "聊天图集应包含无 ID 职业 HUD 图标")
	TEST_ASSERT_NOTNULL(sheet.icon_tag(ai_sprite), "聊天图集应包含 AI 职业 HUD 图标")
	TEST_ASSERT_NOTNULL(sheet.icon_tag(captain_sprite), "聊天图集应包含舰长职业 HUD 图标")
	TEST_ASSERT(findtext(sheet.icon_tag(ai_sprite), "chat20x20"), "无线电职业 HUD 图标应缩为 20×20")
	TEST_ASSERT(findtext(sheet.generate_css(), ".radio_job_hud_icon{vertical-align:middle;}"), "聊天图集 CSS 应自带无线电职业 HUD 垂直居中对齐规则")
	TEST_ASSERT_NOTNULL(sheet.icon_tag(trainer_sprite), "聊天图集应补全纳米传讯船员训练师 HUD 图标")
	TEST_ASSERT_NOTNULL(sheet.icon_tag(uar_sprite), "聊天图集应收录团结联盟审查官自定义图集 HUD 图标")
	TEST_ASSERT_NULL(sheet.icon_tag(radio_job_hud_sprite_name(DEFAULT_HUDS_DMI, "hudhealthy")), "聊天图集不应混入医疗状态等无关 hud.dmi 图标")
	TEST_ASSERT_NULL(sheet.icon_tag(radio_job_hud_sprite_name(DEFAULT_HUDS_DMI, "electrified")), "聊天图集不应混入非职业 hud.dmi 图标")

	var/mob/living/carbon/human/speaker = allocate(/mob/living/carbon/human/consistent)
	var/obj/item/radio/radio = allocate(/obj/item/radio)

	// 无 ID 时显示无 ID 图标
	var/atom/movable/virtualspeaker/vs_no_id = allocate(/atom/movable/virtualspeaker, null, speaker, radio)
	var/hud_no_id = vs_no_id.compose_radio_job_hud(list())
	TEST_ASSERT(findtext(hud_no_id, no_id_sprite), "无 ID 碳基应显示无 ID 图标：[hud_no_id]")
	TEST_ASSERT(findtext(hud_no_id, html_encode(lang_localize_job_title("No ID"))), "无 ID 悬停文本应为本地化后的 No ID：[hud_no_id]")

	// 佩戴舰长 ID 后显示舰长图标，并能反映自定义 assignment 与 XSS 转义
	var/obj/item/clothing/under/color/grey/jumpsuit = allocate(/obj/item/clothing/under/color/grey)
	TEST_ASSERT(speaker.equip_to_slot_if_possible(jumpsuit, ITEM_SLOT_ICLOTHING, disable_warning = TRUE), "应能穿上基础制服以装备 ID 卡")
	var/obj/item/card/id/advanced/gold/cap_id = allocate(/obj/item/card/id/advanced/gold)
	SSid_access.apply_trim_to_card(cap_id, /datum/id_trim/job/captain)
	cap_id.assignment = "Acting \"Captain\" <script>"
	TEST_ASSERT(speaker.equip_to_slot_if_possible(cap_id, ITEM_SLOT_ID, disable_warning = TRUE), "应能佩戴舰长 ID 卡")

	var/atom/movable/virtualspeaker/vs_cap = allocate(/atom/movable/virtualspeaker, null, speaker, radio)
	var/hud_cap = vs_cap.compose_radio_job_hud(list())
	TEST_ASSERT(findtext(hud_cap, captain_sprite), "佩戴舰长卡后应显示舰长图标：[hud_cap]")
	TEST_ASSERT(findtext(hud_cap, "chat20x20"), "无线电职业 HUD 应使用 20×20 聊天图集类：[hud_cap]")
	TEST_ASSERT(findtext(hud_cap, "radio_job_hud_icon"), "无线电职业 HUD 应带垂直居中对齐用的样式类：[hud_cap]")
	TEST_ASSERT(findtext(hud_cap, html_encode("Acting \"Captain\" <script>")), "悬停职称应反映卡片自定义 assignment 并经 HTML 转义：[hud_cap]")
	TEST_ASSERT(!findtext(hud_cap, "<script>"), "悬停职称不得保留未转义的 HTML 标签：[hud_cap]")

	// 手持另一张 ID 卡时优先手持卡
	var/obj/item/card/id/advanced/trainer_id = allocate(/obj/item/card/id/advanced)
	SSid_access.apply_trim_to_card(trainer_id, /datum/id_trim/job/nanotrasen_crew_trainer)
	TEST_ASSERT(speaker.put_in_hands(trainer_id), "应能手持训练师 ID 卡")
	var/hud_held = vs_cap.compose_radio_job_hud(list())
	TEST_ASSERT(findtext(hud_held, trainer_sprite), "手持训练师卡时应优先显示训练师图标：[hud_held]")
	speaker.dropItemToGround(trainer_id, force = TRUE)

	// 匿名电台 / 名称覆写 / 未知外貌 / 未知声音 / 独立变声伪装均回退无 ID
	radio.anonymize = TRUE
	TEST_ASSERT(findtext(vs_cap.compose_radio_job_hud(list()), no_id_sprite), "匿名电台应回退无 ID 图标")
	radio.anonymize = FALSE

	TEST_ASSERT(findtext(vs_cap.compose_radio_job_hud(list(MODE_SPEAKER_NAME_OVERRIDE = "Unknown")), no_id_sprite), "姓名覆写修饰应回退无 ID 图标")

	ADD_TRAIT(speaker, TRAIT_UNKNOWN_APPEARANCE, TRAIT_SOURCE_UNIT_TESTS)
	TEST_ASSERT(findtext(vs_cap.compose_radio_job_hud(list()), no_id_sprite), "TRAIT_UNKNOWN_APPEARANCE 应回退无 ID 图标")
	REMOVE_TRAIT(speaker, TRAIT_UNKNOWN_APPEARANCE, TRAIT_SOURCE_UNIT_TESTS)

	ADD_TRAIT(speaker, TRAIT_UNKNOWN_VOICE, TRAIT_SOURCE_UNIT_TESTS)
	TEST_ASSERT(findtext(vs_cap.compose_radio_job_hud(list()), no_id_sprite), "TRAIT_UNKNOWN_VOICE 应回退无 ID 图标")
	REMOVE_TRAIT(speaker, TRAIT_UNKNOWN_VOICE, TRAIT_SOURCE_UNIT_TESTS)

	speaker.override_voice = "Fake Voice"
	TEST_ASSERT(findtext(vs_cap.compose_radio_job_hud(list()), no_id_sprite), "独立变声伪装（override_voice）不得泄露真实 ID 图标")
	ADD_TRAIT(speaker, TRAIT_VOICE_MATCHES_ID, TRAIT_SOURCE_UNIT_TESTS)
	TEST_ASSERT(findtext(vs_cap.compose_radio_job_hud(list()), captain_sprite), "绑定 ID 声纹（TRAIT_VOICE_MATCHES_ID）应沿用伪造/佩戴 ID 图标")
	REMOVE_TRAIT(speaker, TRAIT_VOICE_MATCHES_ID, TRAIT_SOURCE_UNIT_TESTS)
	speaker.override_voice = ""

	// 普通机器人与未部署 shell 不显示 HUD；已部署 AI shell 显示 AI 图标；机械设备不显示 HUD
	var/mob/living/silicon/robot/borg = allocate(/mob/living/silicon/robot)
	var/atom/movable/virtualspeaker/vs_borg = allocate(/atom/movable/virtualspeaker, null, borg, radio)
	TEST_ASSERT_EQUAL(vs_borg.compose_radio_job_hud(list()), "", "普通机器人不应显示无线电职业 HUD")

	borg.shell = TRUE
	borg.deployed = FALSE
	TEST_ASSERT_EQUAL(vs_borg.compose_radio_job_hud(list()), "", "未部署的 AI shell 不应显示无线电职业 HUD")

	borg.deployed = TRUE
	var/hud_shell = vs_borg.compose_radio_job_hud(list())
	TEST_ASSERT(findtext(hud_shell, ai_sprite), "已部署的 AI shell 应显示 AI 图标：[hud_shell]")

	var/atom/movable/virtualspeaker/vs_obj = allocate(/atom/movable/virtualspeaker, null, radio, radio)
	TEST_ASSERT_EQUAL(vs_obj.compose_radio_job_hud(list()), "", "机械/物品说话者不应显示无线电职业 HUD")

	// 端到端 compose_message：无线电发言包含职业 HUD，非无线电发言不插入职业 HUD
	var/radio_msg = speaker.compose_message(vs_cap, /datum/language/common, "hello", FREQ_COMMON, RADIO_CHANNEL_COMMON, null, list())
	TEST_ASSERT(findtext(radio_msg, captain_sprite), "无线电 compose_message 应插入职业 HUD：[radio_msg]")
	var/local_msg = speaker.compose_message(vs_cap, /datum/language/common, "hello", null, null, null, list())
	TEST_ASSERT(!findtext(local_msg, captain_sprite), "非无线电 compose_message 不应插入职业 HUD：[local_msg]")
