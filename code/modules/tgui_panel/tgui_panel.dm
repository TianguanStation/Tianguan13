/*!
 * Copyright (c) 2020 Aleksej Komarov
 * SPDX-License-Identifier: MIT
 */

/**
 * tgui_panel datum
 * Hosts tgchat and other nice features.
 */
/datum/tgui_panel
	var/client/client
	var/datum/tgui_window/window
	var/broken = FALSE
	var/initialized_at
	/// Only a mounted command bar may request the holder-only completion index.
	var/verb_index_requested = FALSE
	var/verb_index_url
	/// Each client notifies on protected playback, so this prevents spamming admins.
	var/static/admins_warned = FALSE

/datum/tgui_panel/New(client/client, id)
	src.client = client
	window = new(client, id)
	window.subscribe(src, PROC_REF(on_message))

/datum/tgui_panel/proc/verb_typepaths_url()
	if(!verb_index_requested || !client?.holder || !window?.is_ready())
		return null
	if(verb_index_url)
		return verb_index_url

	var/datum/admins/owner = client.holder
	var/datum/asset/json/spawn_menu/asset = get_asset_datum(/datum/asset/json/spawn_menu)
	if(!asset || client?.holder != owner || !window?.is_ready())
		return null
	var/list/urls = asset.get_url_mappings()
	var/url = urls["[asset.name].json"]
	if(!istext(url) || !length(url))
		return null

	// Keep legacy panel mappings ahead of verbs/init. Do not enlist this
	// private asset in window.sent_assets for unconditional reloads.
	asset.send(client)
	window.send_raw_message(asset.get_serialized_url_mappings())
	verb_index_url = url
	return url

/datum/tgui_panel/proc/forget_verb_typepaths()
	if(!verb_index_url)
		return
	verb_index_url = null
	window?.send_message("verbs/remove", list("names" = list(), "clear_typepaths" = TRUE))

/datum/tgui_panel/Del()
	window.unsubscribe(src)
	window.close()
	return ..()

/**
 * public
 *
 * TRUE if panel is initialized and ready to receive messages.
 */
/datum/tgui_panel/proc/is_ready()
	return !broken && window.is_ready()

/**
 * public
 *
 * Initializes tgui panel.
 */
/datum/tgui_panel/proc/initialize(force = FALSE)
	set waitfor = FALSE
	// Minimal sleep to defer initialization to after client constructor
	sleep(1 TICKS)
	initialized_at = world.time
	// Perform a clean initialization
	window.initialize(
		strict_mode = TRUE,
		assets = list(
			get_asset_datum(/datum/asset/simple/tgui_panel),
		),
		inline_js = @"(function(){var B=window.Byond;if(B&&typeof B.sendMessage==='function'){var origSend=B.sendMessage.bind(B);var logCount=0;B.sendMessage=function(a,b){var isLog=(a==='log')||(a&&typeof a==='object'&&a.type==='log');if(isLog){var msg=(a&&typeof a==='object'&&typeof a.message==='string')?a.message:'';if(msg.indexOf('message is missing text payload')!==-1)return;if(++logCount>16)return;}return origSend(a,b);};}var S=window.hubStorage;if(S&&typeof S.getItem==='function'){var origGet=S.getItem.bind(S);function cleanRaw(k,raw){if(typeof raw!=='string'||!raw)return raw;try{var arr=JSON.parse(raw);if(!Array.isArray(arr))return raw;var clean=arr.filter(function(m){return m&&(m.text||m.html||m.type==='internal/reconnected');});if(clean.length!==arr.length){var out=JSON.stringify(clean);if(typeof S.setItem==='function')try{S.setItem(k,out);}catch(_){}return out;}}catch(_){}return raw;}S.getItem=function(k){var p=origGet(k);if(k!=='chat-messages')return p;if(p&&typeof p.then==='function')return p.then(function(raw){return cleanRaw(k,raw);});return cleanRaw(k,p);};}})();")
	window.send_asset(get_asset_datum(/datum/asset/simple/namespaced/fontawesome))
	window.send_asset(get_asset_datum(/datum/asset/simple/namespaced/tgfont))
	window.send_asset(get_asset_datum(/datum/asset/spritesheet_batched/chat))
	// Other setup
	request_telemetry()
	addtimer(CALLBACK(src, PROC_REF(on_initialize_timed_out)), 5 SECONDS)
	window.send_message("testTelemetryCommand")

/**
 * private
 *
 * Called when initialization has timed out.
 */
/datum/tgui_panel/proc/on_initialize_timed_out()
	// Currently does nothing but sending a message to old chat.
	SEND_TEXT(client, span_userdanger("Failed to load fancy chat, click <a href='byond://?src=[REF(src)];reload_tguipanel=1'>HERE</a> to attempt to reload it."))

/**
 * private
 *
 * Callback for handling incoming tgui messages.
 */
/datum/tgui_panel/proc/on_message(type, payload)
	if(type == "ready")
		broken = FALSE
		window.send_message("update", list(
			"config" = list(
				"client" = list(
					"ckey" = client.ckey,
					"address" = client.address,
					"computer_id" = client.computer_id,
				),
				"window" = list(
					"locked" = FALSE,
				),
			),
			"i18n" = lang_tgui_panel_labels(), // ZH EDIT ADDITION - i18n: independent tgui-panel bundle labels
		))
		send_player_info()
		send_hotkey_mode()
		return TRUE

	if(type == "audio/setAdminMusicVolume")
		client.admin_music_volume = payload["volume"]
		return TRUE

	if(type == "audio/protected")
		if(!admins_warned)
			message_admins(span_notice("Audio returned a protected playback error, likely due to being copyrighted."))
			admins_warned = TRUE
			addtimer(VARSET_CALLBACK(src, admins_warned, FALSE), 10 SECONDS)
		return TRUE

	if(type == "telemetry")
		analyze_telemetry(payload)
		return TRUE

	if(type == "verbs/request_verbs")
		verb_index_requested = TRUE
		verb_index_url = null
		client.init_verbs()
		return TRUE

	if(type == "verbs/request_targets")
		var/verb_path = text2path(payload["verb_type"])
		if(!verb_path)
			return TRUE
		if(!(verb_path in client.verbs) && !(client.mob && (verb_path in client.mob.verbs)))
			return TRUE

		var/list/arg_list
		var/datum/verb_metadata/meta = SSverbs.verbs_by_verb_path[verb_path]
		if(meta)
			arg_list = meta.arguments
		else
			var/datum/admin_verb/av = SSadmin_verbs.admin_verbs_by_verb_path[verb_path]
			if(av)
				arg_list = av.arguments
		if(!length(arg_list))
			return TRUE
		var/datum/verb_arg_metadata/entity_arg
		for(var/datum/verb_arg_metadata/arg in arg_list)
			if(arg.arg_type & VERB_ARG_TYPE_ENTITY)
				entity_arg = arg
				break
		if(!entity_arg)
			return TRUE
		var/list/target_data = list()
		var/list/source_atoms = entity_arg.get_targets(client)
		for(var/atom/target in source_atoms)
			target_data += list(list("name" = "[target]", "ref" = REF(target)))
		window.send_message("verbs/targets", list("targets" = target_data))
		return TRUE

	if(type == "verbs/invoke")
		var/verb_path = text2path(payload["verb_type"])
		if(!verb_path)
			return TRUE

		var/datum/admin_verb/admin_meta = SSadmin_verbs.admin_verbs_by_verb_path[verb_path]
		if(admin_meta)
			var/list/resolved_args = resolve_invoke_args(payload["args"], admin_meta.arguments)
			SSadmin_verbs.dynamic_invoke_verb(client, admin_meta.type, resolved_args)
			return TRUE
		var/datum/verb_metadata/meta = SSverbs.verbs_by_verb_path[verb_path]
		if(!meta)
			return TRUE
		var/target = resolve_verb_target(verb_path)
		if(!target)
			return TRUE
		if(!(verb_path in client.verbs) && !(client.mob && (verb_path in client.mob.verbs)))
			return TRUE
		var/list/resolved_args = resolve_invoke_args(payload["args"], meta.arguments)
		call(target, meta.body_path)(resolved_args)
		return TRUE

	if(type == "requestMetadata")
		send_metadata()
		return TRUE

/datum/tgui_panel/proc/resolve_invoke_args(list/raw_args, list/arg_metadata)
	if(!islist(raw_args))
		raw_args = list()
	var/alist/resolved = alist()
	for(var/datum/verb_arg_metadata/meta in arg_metadata)
		if(!(meta.name in raw_args))
			continue
		var/value = raw_args[meta.name]
		if(meta.arg_type & VERB_ARG_TYPE_NUM)
			value = text2num(value)
		else if(meta.arg_type & VERB_ARG_TYPE_ENTITY && istext(value))
			var/located = locate(value)
			if(!located)
				continue
			var/list/valid_targets = meta.get_targets(client)
			if(length(valid_targets) && !(located in valid_targets))
				continue
			value = located
		resolved[meta.name] = value
	return resolved

/datum/tgui_panel/proc/resolve_verb_target(verb_path)
	if(verb_path in client.verbs)
		return client
	if(client.mob && (verb_path in client.mob.verbs))
		return client.mob
	return null

/**
 * public
 *
 * Sends a round restart notification.
 */
/datum/tgui_panel/proc/send_roundrestart()
	window.send_message("roundrestart")

/**
 * public
 *
 * Sends the client's current job, character and saved character names,
 * used for conditional chat highlights.
 */
/datum/tgui_panel/proc/send_player_info()
	window.send_message("player/set", list(
		"job" = client.mob?.mind?.assigned_role?.title,
		"character" = client.prefs?.read_preference(/datum/preference/name/real_name),
		"characters" = client.prefs?.create_character_profiles(),
	))

/**
 * private
 *
 * Sent when a client requests metadata - used for websocket stuff.
 */
/datum/tgui_panel/proc/send_metadata()
	var/static/list/webroot_asset_urls

	var/list/metadata = list(
		"game_version" = GLOB.game_version,
		"server_name" = CONFIG_GET(string/servername),
		"round_id" = GLOB.round_id,
		"map_name" = SSmapping.current_map?.map_name,
		"round_duration" = round(STATION_TIME_PASSED() / 10, 1),
		"gamestate" = SSticker.current_state,
	)
	// if we're using webroot - also pass along the webroot url and such, so we can embed chat logs with the proper styles/images if desired
	if(istype(SSassets.transport, /datum/asset_transport/webroot))
		if(isnull(webroot_asset_urls))
			webroot_asset_urls = list()
			for(var/asset_type in list(/datum/asset/simple/tgui_panel, /datum/asset/simple/namespaced/fontawesome, /datum/asset/simple/namespaced/tgfont, /datum/asset/spritesheet_batched/chat))
				var/datum/asset/asset = get_asset_datum(asset_type)
				webroot_asset_urls += asset.get_url_mappings()
		metadata["webroot"] = list(
			"base_url" = CONFIG_GET(string/asset_cdn_url),
			"assets" = webroot_asset_urls,
		)
	window.send_message("metadata", metadata)

/datum/tgui_panel/proc/send_hotkey_mode()
	window.send_message("verbs/hotkey_mode", list("hotkeys" = client.hotkeys))
