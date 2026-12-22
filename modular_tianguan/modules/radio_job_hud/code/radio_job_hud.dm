/**
 * 无线电职业 HUD
 *
 * 只给复杂生物（碳基生物）和 AI 的无线电消息显示职业 HUD，悬停时显示职业名称。
 * 图标取自 ID 卡当前 trim 的 sechud 图标；每次成文时重新读取，所以换卡、伪造卡或
 * 更换 trim 后会立即反映到之后的无线电消息。AI 没有 ID 卡，固定显示 AI 图标。
 * 匿名电台、被隐藏的姓名以及未知外貌/声音时一律显示「无 ID」图标，避免借聊天图标
 * 泄露身份。基础生物、机器人、pAI 和机械设备的无线电消息不插入 HUD。
 */

/// 把一份 HUD 图标（32x32 的 trim 图集）缩成 24x24 聊天图标。
/// 精灵名由文件与状态共同哈希，避免不同图集里的同名状态互相覆盖。
/proc/radio_job_hud_sprite_name(hud_file, hud_state)
	if(!hud_file || !hud_state)
		return null
	return "idhud-[md5("[hud_file]|[hud_state]")]"

/datum/asset/spritesheet_batched/chat/create_spritesheets()
	. = ..()
	insert_radio_job_hud_icons()

/datum/asset/spritesheet_batched/chat/proc/insert_radio_job_hud_icons()
	var/list/hud_files = list(DEFAULT_HUDS_DMI)
	for(var/datum/id_trim/trim_type as anything in subtypesof(/datum/id_trim))
		var/hud_file = initial(trim_type.sechud_icon)
		if(hud_file)
			hud_files |= hud_file

	for(var/hud_file in hud_files)
		for(var/hud_state in icon_states(hud_file))
			var/datum/universal_icon/hud_icon = uni_icon(hud_file, hud_state)
			// sechud 图集是 32x32 画布，但职业徽记实际只占画布左侧中部的 8x8 像素。
			// 直接整张缩小会把徽记压成 4x4；先裁出徽记再放大，悬停时也能看清。
			hud_icon.crop(1, 17, 8, 24)
			hud_icon.scale(24, 24)
			insert_icon(radio_job_hud_sprite_name(hud_file, hud_state), hud_icon)

/atom/movable/virtualspeaker/compose_radio_job_hud(list/message_mods)
	// 只有复杂生物（碳基生物）和 AI 的无线电语音附带 HUD；基础生物、机器人、
	// pAI、机械设备等其他说话者不显示。
	var/is_ai_speaker = isAI(source)
	if(!is_ai_speaker && istype(source, /mob/living/silicon/robot))
		var/mob/living/silicon/robot/robot_speaker = source
		is_ai_speaker = robot_speaker.shell && robot_speaker.deployed
	if(!iscarbon(source) && !is_ai_speaker)
		return ""

	var/obj/item/card/id/id_card
	var/hud_file = DEFAULT_HUDS_DMI
	var/hud_state = SECHUD_NO_ID

	// 匿名无线电和用于隐藏说话者姓名的修饰不得通过职业图标泄露身份。
	var/identity_hidden = radio?.anonymize || (message_mods && message_mods[MODE_SPEAKER_NAME_OVERRIDE])
	var/job_title
	if(!identity_hidden)
		if(is_ai_speaker)
			// AI 没有 ID 卡，固定使用 AI 职业 HUD。
			hud_state = "hudai"
			job_title = lang_localize_job_title("AI")
		else
			var/mob/living/carbon/carbon_source = source
			if(!HAS_TRAIT(carbon_source, TRAIT_UNKNOWN_APPEARANCE) && !HAS_TRAIT(carbon_source, TRAIT_UNKNOWN_VOICE))
				id_card = carbon_source.get_idcard(hand_first = TRUE)

	if(id_card)
		hud_file = id_card.get_sechud_job_icon()
		hud_state = id_card.get_sechud_job_icon_state()
		job_title = id_card.get_trim_assignment()
		if(!hud_state)
			hud_file = DEFAULT_HUDS_DMI
			hud_state = SECHUD_NO_ID
		job_title = lang_localize_job_title(job_title)

	if(!length(job_title))
		job_title = lang_localize_job_title(hud_state == SECHUD_NO_ID ? "No ID" : "Unknown")

	var/datum/asset/spritesheet_batched/chat/sheet = get_asset_datum(/datum/asset/spritesheet_batched/chat)
	var/icon_tag = sheet.icon_tag(radio_job_hud_sprite_name(hud_file, hud_state))
	if(!icon_tag)
		// 图集里没有这张图标（例如运行时被 VV 改成了未收录的文件）时退回无 ID 标记。
		job_title = lang_localize_job_title("No ID")
		icon_tag = sheet.icon_tag(radio_job_hud_sprite_name(DEFAULT_HUDS_DMI, SECHUD_NO_ID))
	if(!icon_tag)
		return ""

	// 职业名来自可被伪造/自定义的 ID 卡，放进 data-content 属性前必须转义。
	return "[span_tooltip_subtle(html_encode(job_title), icon_tag)] "
