/**
 * 无线电职业 HUD
 *
 * 只给复杂生物（碳基生物）和 AI 的无线电消息显示职业 HUD，悬停时显示职业名称。
 * 图标取自 ID 卡当前 trim 的 sechud 图标；每次成文时重新读取，所以换卡、伪造卡、
 * 改职称或更换 trim 后会立即反映到之后的无线电消息。AI 没有 ID 卡，固定显示 AI 图标。
 * 匿名电台、被隐藏的姓名、未知外貌/声音以及独立变声伪装时一律显示「无 ID」图标，
 * 避免借聊天图标泄露身份。基础生物、普通机器人、pAI 和机械设备的无线电消息不插入 HUD。
 */

/// 当 DEFAULT_HUDS_DMI 缺少某些上游/分支 trim 引用的 sechud 状态时，按序从这些图集补取像素。
#define RADIO_JOB_HUD_FALLBACK_DMIS list( \
	'modular_zzplurt/icons/mob/huds/hud.dmi', \
	'modular_skyrat/master_files/icons/mob/huds/hud.dmi', \
)

/// 把一份 HUD 图标（32x32 的 trim 图集）缩成 20x20 聊天图标。
/// 精灵名由文件与状态共同哈希并做静态缓存，避免不同图集里的同名状态互相覆盖及重复哈希。
/proc/radio_job_hud_sprite_name(hud_file, hud_state)
	if(!hud_file || !hud_state)
		return null
	var/static/list/sprite_name_cache = list()
	var/cache_key = "[hud_file]|[hud_state]"
	var/cached = sprite_name_cache[cache_key]
	if(cached)
		return cached
	cached = "idhud-[md5(cache_key)]"
	sprite_name_cache[cache_key] = cached
	return cached

/datum/asset/spritesheet_batched/chat/create_spritesheets()
	. = ..()
	insert_radio_job_hud_icons()

/datum/asset/spritesheet_batched/chat/generate_css()
	. = ..()
	// tgui/public 的构建产物不入库，把对齐样式同步写入运行时生成的 spritesheet_chat.css，
	// 确保无需额外重编前端产物即可在深/浅色聊天主题、聊天日志导出和终端界面里生效。
	return "[.]\n.radio_job_hud_icon{vertical-align:middle;}"

/datum/asset/spritesheet_batched/chat/proc/insert_radio_job_hud_icons()
	// 只收录实际会被职业 ID / AI / 无 ID 使用的 sechud 状态，避免把 DEFAULT_HUDS_DMI 里的
	// 血条、医疗、纳米与分隔符等百余张无关状态裁成空白图标塞进聊天图集。
	var/list/file_refs = list()
	var/list/wanted_states_by_file = list()
	var/default_file_key = "[DEFAULT_HUDS_DMI]"
	file_refs[default_file_key] = DEFAULT_HUDS_DMI
	wanted_states_by_file[default_file_key] = list(
		SECHUD_NO_ID = TRUE,
		SECHUD_UNKNOWN = TRUE,
		"hudai" = TRUE,
		"hud_nri_police_lead" = TRUE, // modular_skyrat/modules/encounters/code/nri_raiders.dm 运行时动态切换
	)

	for(var/datum/id_trim/trim_type as anything in subtypesof(/datum/id_trim))
		var/hud_file = initial(trim_type.sechud_icon) || DEFAULT_HUDS_DMI
		var/hud_state = initial(trim_type.sechud_icon_state)
		if(!hud_state)
			continue
		var/file_key = "[hud_file]"
		file_refs[file_key] = hud_file
		if(!wanted_states_by_file[file_key])
			wanted_states_by_file[file_key] = list()
		wanted_states_by_file[file_key][hud_state] = TRUE

	var/list/fallback_files = RADIO_JOB_HUD_FALLBACK_DMIS
	var/list/state_lookup_by_file = list()
	for(var/file_key in wanted_states_by_file)
		var/hud_file = file_refs[file_key]
		var/list/states_in_file = state_lookup_by_file[file_key]
		if(isnull(states_in_file))
			states_in_file = list()
			for(var/state_name in icon_states(hud_file))
				states_in_file[state_name] = TRUE
			state_lookup_by_file[file_key] = states_in_file

		for(var/hud_state in wanted_states_by_file[file_key])
			var/source_file
			if(states_in_file[hud_state])
				source_file = hud_file
			else
				for(var/fallback_file in fallback_files)
					var/fallback_key = "[fallback_file]"
					var/list/fallback_states = state_lookup_by_file[fallback_key]
					if(isnull(fallback_states))
						fallback_states = list()
						for(var/state_name in icon_states(fallback_file))
							fallback_states[state_name] = TRUE
						state_lookup_by_file[fallback_key] = fallback_states
					if(fallback_states[hud_state])
						source_file = fallback_file
						break
			if(!source_file)
				continue

			// 固定取第 1 帧，避免多帧动画状态（如 hudscrambled）产生多余帧或歧义。
			var/datum/universal_icon/hud_icon = uni_icon(source_file, hud_state, frame = 1)
			// sechud 图集是 32x32 画布，但职业徽记实际只占画布左侧中部的 8x8 像素。
			// 直接整张缩小会把徽记压成 4x4；先裁出徽记再放大，悬停时也能看清。
			hud_icon.crop(1, 17, 8, 24)
			hud_icon.scale(20, 20)
			insert_icon(radio_job_hud_sprite_name(hud_file, hud_state), hud_icon)

/atom/movable/virtualspeaker/compose_radio_job_hud(list/message_mods)
	if(QDELETED(source))
		return ""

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
			var/voice_disguised = FALSE
			if(ishuman(carbon_source))
				var/mob/living/carbon/human/human_source = carbon_source
				// 变形怪模仿声音、调音面具或变声症状覆盖了声音（且未绑定 ID 声纹）时，
				// 不应借无线电职业图标暴露本人真实 ID 卡。
				if(human_source.override_voice && !HAS_TRAIT(human_source, TRAIT_VOICE_MATCHES_ID))
					voice_disguised = TRUE
			if(!voice_disguised && !HAS_TRAIT(carbon_source, TRAIT_UNKNOWN_APPEARANCE) && !HAS_TRAIT(carbon_source, TRAIT_UNKNOWN_VOICE))
				id_card = carbon_source.get_idcard(hand_first = TRUE)

	if(id_card)
		hud_file = id_card.get_sechud_job_icon()
		hud_state = id_card.get_sechud_job_icon_state()
		job_title = id_card.get_job_title() || id_card.get_trim_assignment()
		if(!hud_state)
			hud_file = DEFAULT_HUDS_DMI
			hud_state = SECHUD_NO_ID
			job_title = null
		else
			job_title = lang_localize_job_title(job_title)

	if(!length(job_title))
		job_title = lang_localize_job_title(hud_state == SECHUD_NO_ID ? "No ID" : "Unknown")

	var/datum/asset/spritesheet_batched/chat/sheet = get_asset_datum(/datum/asset/spritesheet_batched/chat)
	var/icon_class = sheet.icon_class_name(radio_job_hud_sprite_name(hud_file, hud_state))
	if(!icon_class)
		// 图集里没有这张图标（例如运行时被 VV 改成了未收录的文件）时退回无 ID 标记。
		job_title = lang_localize_job_title("No ID")
		icon_class = sheet.icon_class_name(radio_job_hud_sprite_name(DEFAULT_HUDS_DMI, SECHUD_NO_ID))
	if(!icon_class)
		return ""

	// 单独加一个稳定类名，供聊天样式把徽标与文字行垂直居中对齐。
	var/icon_tag = "<span class='[icon_class] radio_job_hud_icon'></span>"
	// 职业名来自可被伪造/自定义的 ID 卡，放进 data-content 属性前必须转义。
	return "[span_tooltip_subtle(html_encode(job_title), icon_tag)] "

#undef RADIO_JOB_HUD_FALLBACK_DMIS
