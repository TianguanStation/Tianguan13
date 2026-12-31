// THIS IS A TIANGUAN MODULE FILE
// 模块：round_end_sound —— 管理员「回合结束音效」设置面板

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
			"name" = strip_filepath_extension(track_file, SSsounds.safe_formats),
			"path" = path,
		)
	return catalog

/// 返回 config/title_music/sounds/ 的缓存目录：track_file -> list("name", "path")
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
			"name" = strip_filepath_extension(track_file, SSsounds.safe_formats),
			"path" = path,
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
	return list(
		"themes" = sound_rows,
		"music_tracks" = music_rows,
		"using_random" = isnull(SSticker.round_end_sound),
		"using_default_music" = isnull(SSticker.round_end_music),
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
			SEND_SOUND(holder, sound(track["path"]))
			return TRUE
		if("set")
			var/track_file = params["key"]
			var/list/track = tianguan_round_end_catalog()[track_file]
			if(!track)
				return TRUE
			SSticker.SetRoundEndSound(track["path"])
			log_admin("[key_name(holder)] set the round end sound to [track_file]")
			message_admins("[key_name_admin(holder)] set the round end sound to [track_file]")
			BLACKBOX_LOG_ADMIN_VERB("Set Round End Sound")
			SStgui.update_uis(src)
			return TRUE
		if("reset")
			SSticker.ClearRoundEndSound()
			log_admin("[key_name(holder)] reset the round end sound to random rotation")
			message_admins("[key_name_admin(holder)] reset the round end sound to random rotation")
			BLACKBOX_LOG_ADMIN_VERB("Reset Round End Sound")
			SStgui.update_uis(src)
			return TRUE
		if("pick_file")
			INVOKE_ASYNC(src, PROC_REF(pick_file_async), holder)
			return TRUE
		if("preview_music")
			var/track_file = params["key"]
			var/list/track = tianguan_round_end_music_catalog()[track_file]
			if(!track)
				return TRUE
			SEND_SOUND(holder, sound(track["path"]))
			return TRUE
		if("set_music")
			var/track_file = params["key"]
			var/list/track = tianguan_round_end_music_catalog()[track_file]
			if(!track)
				return TRUE
			SSticker.SetRoundEndMusic(track["path"])
			log_admin("[key_name(holder)] set the round end music to [track_file]")
			message_admins("[key_name_admin(holder)] set the round end music to [track_file]")
			BLACKBOX_LOG_ADMIN_VERB("Set Round End Music")
			SStgui.update_uis(src)
			return TRUE
		if("reset_music")
			SSticker.ClearRoundEndMusic()
			log_admin("[key_name(holder)] reset the round end music to lobby music")
			message_admins("[key_name_admin(holder)] reset the round end music to lobby music")
			BLACKBOX_LOG_ADMIN_VERB("Reset Round End Music")
			SStgui.update_uis(src)
			return TRUE
		if("pick_music_file")
			INVOKE_ASYNC(src, PROC_REF(pick_music_file_async), holder)
			return TRUE

/datum/tianguan_round_end_sound_ui/proc/pick_file_async(client/user)
	var/sound_file = input(user, "选择一个声音文件", "设置回合结束音效") as null|sound
	if(!sound_file)
		return
	if(!IS_SOUND_FILE(sound_file))
		tgui_alert(user, "无效的音效文件。", "设置回合结束音效", list("确定"))
		return
	SSticker.SetRoundEndSound(sound_file)
	log_admin("[key_name(user)] set the round end sound to [sound_file]")
	message_admins("[key_name_admin(user)] set the round end sound to [sound_file]")
	BLACKBOX_LOG_ADMIN_VERB("Set Round End Sound")
	SStgui.update_uis(src)

/datum/tianguan_round_end_sound_ui/proc/pick_music_file_async(client/user)
	var/music_file = input(user, "选择一个音乐文件", "设置回合结束音乐") as null|sound
	if(!music_file)
		return
	if(!IS_SOUND_FILE(music_file))
		tgui_alert(user, "无效的音效文件。", "设置回合结束音乐", list("确定"))
		return
	SSticker.SetRoundEndMusic(music_file)
	log_admin("[key_name(user)] set the round end music to [music_file]")
	message_admins("[key_name_admin(user)] set the round end music to [music_file]")
	BLACKBOX_LOG_ADMIN_VERB("Set Round End Music")
	SStgui.update_uis(src)
