// THIS IS A TIANGUAN MODULE FILE
// 模块：round_end_sound —— 管理员「回合结束音效」设置面板

GLOBAL_LIST_EMPTY(tianguan_round_end_sound_uis)
GLOBAL_VAR_INIT(tianguan_round_end_sound_key, null)
GLOBAL_VAR_INIT(tianguan_round_end_music_key, null)

/// 显示名映射表：track_file（含扩展名）→ 面板里显示的名字。
/// 文件名保持 ASCII（稳定 / 合规），这里只负责「显示名」本地化。
/// 未在此列出的文件，显示名回退为去扩展名后的文件名。
/// 用法：在下方按 `"文件名.ogg" = "显示名"` 添加条目即可。
GLOBAL_LIST_INIT(tianguan_round_end_display_names, list(
	"title0.ogg" = "标题曲目 0",
	"title1.mod" = "标题曲目 1",
	"title2.ogg" = "标题曲目 2",
	"title3.ogg" = "标题曲目 3",
	"clown.ogg" = "小丑进行曲",
))

/// 返回 track_file 的面板显示名：优先查映射表，否则回退为去扩展名后的文件名。
/proc/tianguan_round_end_display_name(track_file)
	var/mapped = GLOB.tianguan_round_end_display_names[track_file]
	if(mapped)
		return mapped
	return strip_filepath_extension(track_file, SSsounds.safe_formats)

/// 返回 config/reboot_themes/ 的缓存目录：track_file -> list("name", "path")
/proc/tianguan_round_end_catalog()
	var/static/list/catalog
	var/static/list/cached_listing
	var/list/tracks = flist("[global.config.directory]/reboot_themes/")
	if(!isnull(catalog) && length(tracks ^ cached_listing) == 0)
		return catalog
	catalog = list()
	cached_listing = tracks.Copy()
	for(var/track_file in tracks)
		var/path = "[global.config.directory]/reboot_themes/[track_file]"
		if(!IS_SOUND_FILE(path))
			continue
		catalog[track_file] = list(
			"name" = tianguan_round_end_display_name(track_file),
			"path" = path,
		)
	return catalog

/// 返回 config/title_music/sounds/ 的缓存目录：track_file -> list("name", "path")。
/// 若配置目录暂无音频文件，回退到内置大厅曲库清单（与 lobby_music_playlist 保持一致）。
/proc/tianguan_round_end_music_catalog()
	var/static/list/catalog
	var/static/list/cached_listing
	var/list/tracks = flist("[global.config.directory]/title_music/sounds/")
	if(!isnull(catalog) && length(tracks ^ cached_listing) == 0)
		return catalog
	catalog = list()
	cached_listing = tracks.Copy()
	for(var/track_file in tracks)
		var/path = "[global.config.directory]/title_music/sounds/[track_file]"
		if(!IS_SOUND_FILE(path))
			continue
		catalog[track_file] = list(
			"name" = tianguan_round_end_display_name(track_file),
			"path" = path,
		)
	if(!length(catalog))
		for(var/fallback_file in GLOB.tianguan_lobby_music_rsc_keep)
			var/full_path = "[fallback_file]"
			var/slash_idx = findlasttext(full_path, "/")
			var/track_file = slash_idx ? copytext(full_path, slash_idx + 1) : full_path
			catalog[track_file] = list(
				"name" = tianguan_round_end_display_name(track_file),
				"path" = fallback_file,
			)
	return catalog

/client/var/datum/tianguan_round_end_sound_ui/tianguan_round_end_sound_ui

/proc/tianguan_round_end_sound_open(client/user)
	if(!user)
		return
	if(!user.mob)
		to_chat(user, span_warning("面板打不开：这个客户端还没有 mob。"))
		return
	var/datum/tianguan_round_end_sound_ui/ui_datum = user.tianguan_round_end_sound_ui
	if(!ui_datum)
		ui_datum = new /datum/tianguan_round_end_sound_ui(user)
	ui_datum.ui_interact(user.mob)

/datum/tianguan_round_end_sound_ui
	parent_type = /datum/tianguan_admin_ui
	interface_name = "TianGuanRoundEndSound"
	required_rights = R_SOUND

/datum/tianguan_round_end_sound_ui/New(user)
	..()
	if(holder)
		holder.tianguan_round_end_sound_ui = src

/datum/tianguan_round_end_sound_ui/get_active_ui_list()
	return GLOB.tianguan_round_end_sound_uis

/datum/tianguan_round_end_sound_ui/clear_client_reference()
	if(holder && holder.tianguan_round_end_sound_ui == src)
		holder.tianguan_round_end_sound_ui = null

/datum/tianguan_round_end_sound_ui/ui_data(mob/user)
	var/list/sound_rows = list()
	var/list/sound_catalog = tianguan_round_end_catalog()
	for(var/track_file in sound_catalog)
		var/list/track = sound_catalog[track_file]
		sound_rows += list(list(
			"key" = track_file,
			"name" = track["name"],
		))
	var/list/music_rows = list()
	var/list/music_catalog = tianguan_round_end_music_catalog()
	for(var/track_file in music_catalog)
		var/list/track = music_catalog[track_file]
		music_rows += list(list(
			"key" = track_file,
			"name" = track["name"],
		))
	var/using_random = isnull(SSticker.round_end_sound)
	var/using_default_music = isnull(SSticker.round_end_music)
	var/current_sound_key = using_random ? null : GLOB.tianguan_round_end_sound_key
	var/current_music_key = using_default_music ? null : GLOB.tianguan_round_end_music_key
	return list(
		"themes" = sound_rows,
		"music_tracks" = music_rows,
		"using_random" = using_random,
		"using_default_music" = using_default_music,
		"current_sound_key" = current_sound_key,
		"current_sound_name" = current_sound_key ? (sound_catalog[current_sound_key]?["name"] || tianguan_round_end_display_name(current_sound_key)) : null,
		"current_music_key" = current_music_key,
		"current_music_name" = current_music_key ? (music_catalog[current_music_key]?["name"] || tianguan_round_end_display_name(current_music_key)) : null,
	)

/datum/tianguan_round_end_sound_ui/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return
	if(!holder || !check_rights_for(holder, R_SOUND))
		return TRUE
	switch(action)
		if("preview")
			var/track_file = params["key"]
			var/list/track = tianguan_round_end_catalog()[track_file]
			if(!track)
				return TRUE
			SEND_SOUND(holder, sound(track["path"], channel = CHANNEL_ADMIN))
			return TRUE
		if("set")
			var/track_file = params["key"]
			var/list/track = tianguan_round_end_catalog()[track_file]
			if(!track)
				return TRUE
			GLOB.tianguan_round_end_sound_key = track_file
			SSticker.SetRoundEndSound(track["path"])
			log_admin("[key_name(holder)] set the round end sound to [track_file]")
			message_admins("[key_name_admin(holder)] set the round end sound to [track_file]")
			BLACKBOX_LOG_ADMIN_VERB("Set Round End Sound")
			tianguan_update_ui_list(GLOB.tianguan_round_end_sound_uis)
			return TRUE
		if("reset")
			GLOB.tianguan_round_end_sound_key = null
			SSticker.ClearRoundEndSound()
			log_admin("[key_name(holder)] reset the round end sound to random rotation")
			message_admins("[key_name_admin(holder)] reset the round end sound to random rotation")
			BLACKBOX_LOG_ADMIN_VERB("Reset Round End Sound")
			tianguan_update_ui_list(GLOB.tianguan_round_end_sound_uis)
			return TRUE
		if("preview_music")
			var/track_file = params["key"]
			var/list/track = tianguan_round_end_music_catalog()[track_file]
			if(!track)
				return TRUE
			SEND_SOUND(holder, sound(track["path"], channel = CHANNEL_ADMIN))
			return TRUE
		if("set_music")
			var/track_file = params["key"]
			var/list/track = tianguan_round_end_music_catalog()[track_file]
			if(!track)
				return TRUE
			GLOB.tianguan_round_end_music_key = track_file
			SSticker.SetRoundEndMusic(track["path"])
			log_admin("[key_name(holder)] set the round end music to [track_file]")
			message_admins("[key_name_admin(holder)] set the round end music to [track_file]")
			BLACKBOX_LOG_ADMIN_VERB("Set Round End Music")
			tianguan_update_ui_list(GLOB.tianguan_round_end_sound_uis)
			return TRUE
		if("reset_music")
			GLOB.tianguan_round_end_music_key = null
			SSticker.ClearRoundEndMusic()
			log_admin("[key_name(holder)] reset the round end music to lobby music")
			message_admins("[key_name_admin(holder)] reset the round end music to lobby music")
			BLACKBOX_LOG_ADMIN_VERB("Reset Round End Music")
			tianguan_update_ui_list(GLOB.tianguan_round_end_sound_uis)
			return TRUE
		if("stop_preview")
			SEND_SOUND(holder, sound(null, channel = CHANNEL_ADMIN))
			return TRUE
