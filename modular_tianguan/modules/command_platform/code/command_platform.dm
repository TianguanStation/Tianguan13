// Pure item implementation of the handheld command communications platform.
// It deliberately does not create or inherit from a machinery atom.

GLOBAL_LIST_EMPTY(tianguan_command_platform_consoles)

#define TIANGUAN_CP_STATE_MAIN "main"
#define TIANGUAN_CP_STATE_MESSAGES "messages"
#define TIANGUAN_CP_STATE_CHANGING_STATUS "changing_status"

#define TIANGUAN_CP_STANDBY_DRAIN (STANDARD_CELL_CHARGE * 0.002)
#define TIANGUAN_CP_ANNOUNCEMENT_COST 0.15
#define TIANGUAN_CP_SECURITY_LEVEL_COST 0.15
#define TIANGUAN_CP_EMERGENCY_ACCESS_COST 0.15
#define TIANGUAN_CP_ENG_OVERRIDE_COST 0.15
#define TIANGUAN_CP_ASSOCIATE_MESSAGE_COST 0.20
#define TIANGUAN_CP_SHUTTLE_COST 0.30
#define TIANGUAN_CP_RESTRICTED_DELAY (4 SECONDS)
#define TIANGUAN_CP_SHUTTLE_DELAY (5 SECONDS)
#define TIANGUAN_CP_IMPORTANT_ACTION_COOLDOWN (60 SECONDS)
#define TIANGUAN_CP_EMP_LIGHT_LOCKOUT (30 SECONDS)
#define TIANGUAN_CP_EMP_HEAVY_LOCKOUT (90 SECONDS)
#define TIANGUAN_CP_EMAG_LOCKOUT (60 SECONDS)

/obj/item/command_platform
	name = "指挥平台电脑"
	desc = "便携式指挥通讯控制台。由可更换电池供电，并通过站内固定通讯台、NTNet 与电信链路建立受限的指挥通讯连接。"
	icon = 'modular_tianguan/modules/command_platform/icons/cotablet.dmi'
	icon_state = "Cotablet"
	inhand_icon_state = "electronic"
	lefthand_file = 'icons/mob/inhands/items/devices_lefthand.dmi'
	righthand_file = 'icons/mob/inhands/items/devices_righthand.dmi'
	w_class = WEIGHT_CLASS_NORMAL
	slot_flags = ITEM_SLOT_BELT
	max_integrity = 90

	/// Login state for the current, single viewing session. Cleared on close, logout, drop, transfer, EMP or EMAG.
	var/authenticated = FALSE
	var/list/authorize_access
	var/authorize_name
	var/current_page = TIANGUAN_CP_STATE_MAIN
	/// Messages received while the terminal is carried on a station or CentCom level.
	var/list/datum/comm_message/messages
	var/alert_level_tick = 0
	var/next_important_action_at = 0
	var/list/last_status_display
	/// Installed removable power cell. Starts with a high-capacity cell.
	var/obj/item/stock_parts/power_store/cell/power_cell
	var/ui_open = FALSE
	var/screen_drain_timer
	var/mob/living/current_user
	/// World time until EMP/EMAG interference ends.
	var/disabled_until = 0
#ifdef UNIT_TESTS
	/// Lets unit tests bypass the station infrastructure gate without changing production behavior.
	var/tianguan_unit_test_uplink_override = FALSE
#endif

/obj/item/command_platform/Initialize(mapload)
	. = ..()
	power_cell = new /obj/item/stock_parts/power_store/cell/high(src)
	GLOB.tianguan_command_platform_consoles += src

/obj/item/command_platform/Destroy()
	stop_screen_drain()
	GLOB.tianguan_command_platform_consoles -= src
	QDEL_NULL(power_cell)
	return ..()

/obj/item/command_platform/Moved(atom/old_loc, movement_dir, forced, list/old_locs, momentum_change = TRUE)
	. = ..()
	if(authenticated || ui_open)
		if(current_user && loc == current_user && current_user.is_holding(src))
			return
		end_session(TRUE)

/obj/item/command_platform/examine(mob/user)
	. = ..()
	if(isnull(power_cell))
		. += span_warning("电池仓是空的。")
	else
		. += span_notice("电池电量：[get_battery_percent()]%。")
	if(disabled_until > world.time)
		. += span_warning("终端仍在电磁干扰后的重启过程中。")

/obj/item/command_platform/attack_self(mob/user, modifiers)
	if(disabled_until > world.time)
		to_chat(user, span_warning("[src]仍在重启，暂时无法开机。"))
		playsound(src, 'sound/machines/terminal/terminal_prompt_deny.ogg', 50, FALSE)
		return TRUE
	if(!has_usable_power())
		to_chat(user, span_warning("[src]没有可用的电力。"))
		playsound(src, 'sound/machines/terminal/terminal_prompt_deny.ogg', 50, FALSE)
		return TRUE
	ui_interact(user)
	return TRUE

/obj/item/command_platform/ui_state(mob/user)
	return GLOB.hands_state

/obj/item/command_platform/ui_interact(mob/user, datum/tgui/ui)
	if(!user?.client || !user.is_holding(src))
		return
	ui = SStgui.try_update_ui(user, src, ui)
	if(isnull(ui))
		ui = new /datum/tgui(user, src, "CommunicationsConsole")
		if(!ui.open())
			return
	ui_open = TRUE
	current_user = user
	start_screen_drain()

/obj/item/command_platform/ui_close(mob/user)
	end_session(FALSE)

/obj/item/command_platform/ui_static_data(mob/user)
	return list(
		"voiceCatalog" = null,
		"callShuttleReasonMinLength" = CALL_SHUTTLE_REASON_LENGTH,
		"maxStatusLineLength" = MAX_STATUS_LINE_LENGTH,
		"maxMessageLength" = MAX_MESSAGE_LEN,
		"displayed_currency_full_name" = " [MONEY_NAME]",
		"displayed_currency_name" = " [MONEY_SYMBOL]",
		"isPortable" = TRUE,
	)

/obj/item/command_platform/ui_data(mob/user)
	var/has_power = has_usable_power()
	var/uplink_reason = get_uplink_failure_reason()
	var/has_connection = has_power && isnull(uplink_reason)
	var/list/data = list(
		"authenticated" = authenticated,
		"voiceEditor" = null,
		"emagged" = FALSE,
		"syndicate" = FALSE,
		"hasConnection" = has_connection,
		"canSetStationVoices" = FALSE,
		"canRequestSafeCode" = FALSE,
		"safeCodeDeliveryWait" = 0,
		"safeCodeDeliveryArea" = null,
		"canManageSecurityCyborgs" = FALSE,
		"isPortable" = TRUE,
		"batteryPercent" = get_battery_percent(),
		"batteryInstalled" = !isnull(power_cell),
		"portableNotice" = !has_power ? get_power_failure_reason() : uplink_reason,
	)

	if(!authenticated)
		return data

	var/has_captain_clearance = has_captain_id(user)
	data["canLogOut"] = TRUE
	data["page"] = current_page
	data["authorizeName"] = authorize_name
	data["canBuyShuttles"] = FALSE
	data["canMakeAnnouncement"] = has_captain_clearance
	data["canMessageAssociates"] = has_captain_clearance
	data["canRecallShuttles"] = TRUE
	data["canRequestNuke"] = FALSE
	data["canSendToSectors"] = FALSE
	data["canSetAlertLevel"] = has_captain_clearance ? "SWIPE_NEEDED" : FALSE
	data["canToggleEmergencyAccess"] = has_captain_clearance
	data["canToggleEngineeringOverride"] = has_captain_clearance
	data["emergencyAccess"] = GLOB.emergency_access
	data["engineeringOverride"] = GLOB.force_eng_override
	data["alertLevelTick"] = alert_level_tick
	data["importantActionReady"] = world.time >= next_important_action_at
	data["shuttleCalled"] = FALSE
	data["shuttleLastCalled"] = FALSE
	data["aprilFools"] = check_holidays(APRIL_FOOLS)
	data["alertLevel"] = SSsecurity_level.get_current_level_as_text()
	data["shuttleCanEvacOrFailReason"] = SSshuttle.canEvac()
	if(has_captain_clearance)
		data["associateDestinations"] = tianguan_get_associate_buttons()

	if(SSshuttle.emergency.mode != SHUTTLE_IDLE && SSshuttle.emergency.mode != SHUTTLE_RECALL)
		data["shuttleCalled"] = TRUE
		data["shuttleRecallable"] = SSshuttle.can_recall(user)

	if(SSshuttle.emergencyCallAmount)
		data["shuttleCalledPreviously"] = TRUE
		if(SSshuttle.emergency_last_call_loc)
			data["shuttleLastCalled"] = format_text(SSshuttle.emergency_last_call_loc.name)

	if(current_page == TIANGUAN_CP_STATE_MESSAGES)
		data["messages"] = list()
		if(messages)
			for(var/datum/comm_message/message as anything in messages)
				data["messages"] += list(list(
					"answered" = message.answered,
					"content" = message.content,
					"title" = message.title,
					"possibleAnswers" = message.possible_answers,
				))
	else if(current_page == TIANGUAN_CP_STATE_CHANGING_STATUS)
		data["upperText"] = last_status_display ? last_status_display[1] : ""
		data["lowerText"] = last_status_display ? last_status_display[2] : ""

	return data

/obj/item/command_platform/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return FALSE
	if(!istype(ui))
		return FALSE
	var/mob/living/user = ui.user
	if(!istype(user) || !user.is_holding(src))
		return FALSE

	if(action == "toggleAuthentication")
		return toggle_portable_authentication(user)

	if(action in list("purchaseShuttle", "requestNukeCodes", "requestSafeCodes", "sendToOtherSector", "restoreBackupRoutingData", "stationVoices", "callThePolice", "callTheCatmos", "callTheParameds", "callThePizza"))
		to_chat(user, span_warning("该功能仅在固定通讯台上可用。"))
		playsound(src, 'sound/machines/terminal/terminal_prompt_deny.ogg', 50, FALSE)
		return TRUE

	if(!authenticated || disabled_until > world.time || !has_station_uplink() || !has_usable_power())
		return FALSE

	switch(action)
		if("setState")
			if(params["state"] in list(TIANGUAN_CP_STATE_MAIN, TIANGUAN_CP_STATE_MESSAGES, TIANGUAN_CP_STATE_CHANGING_STATUS))
				current_page = params["state"]
			return TRUE
		if("answerMessage")
			answer_portable_message(user, params)
			return TRUE
		if("deleteMessage")
			delete_portable_message(params)
			return TRUE
		if("setStatusMessage")
			if(!send_portable_status_message(user, params))
				return TRUE
			return TRUE
		if("setStatusPicture")
			send_portable_status_picture(user, params)
			return TRUE
		if("makePriorityAnnouncement")
			make_portable_announcement(user)
			return TRUE
		if("messageAssociates")
			send_portable_associate_message(user, params)
			return TRUE
		if("changeSecurityLevel")
			change_portable_security_level(user, params)
			return TRUE
		if("toggleEmergencyAccess")
			toggle_portable_emergency_access(user)
			return TRUE
		if("toggleEngOverride")
			toggle_portable_eng_override(user)
			return TRUE
		if("callShuttle")
			call_portable_shuttle(user, params)
			return TRUE
		if("recallShuttle")
			recall_portable_shuttle(user)
			return TRUE
	return FALSE

/* ───────────────────────── Session and power helpers ───────────────────────── */

/obj/item/command_platform/proc/end_session(close_window = TRUE)
	stop_screen_drain()
	authenticated = FALSE
	authorize_access = null
	authorize_name = null
	current_page = TIANGUAN_CP_STATE_MAIN
	ui_open = FALSE
	current_user = null
	if(close_window)
		SStgui.close_uis(src)

/obj/item/command_platform/proc/clear_login()
	authenticated = FALSE
	authorize_access = null
	authorize_name = null
	current_page = TIANGUAN_CP_STATE_MAIN

/obj/item/command_platform/proc/start_screen_drain()
	if(screen_drain_timer)
		return
	screen_drain_timer = addtimer(CALLBACK(src, PROC_REF(screen_drain_tick)), 1 SECONDS, TIMER_LOOP | TIMER_STOPPABLE)

/obj/item/command_platform/proc/stop_screen_drain()
	if(screen_drain_timer)
		deltimer(screen_drain_timer)
		screen_drain_timer = null

/obj/item/command_platform/proc/screen_drain_tick()
	if(QDELETED(src) || !ui_open)
		stop_screen_drain()
		return
	if(isnull(power_cell) || power_cell.charge <= 0)
		shutdown_for_power_loss()
		return
	power_cell.use(min(power_cell.charge, TIANGUAN_CP_STANDBY_DRAIN), force = TRUE)
	if(power_cell.charge <= 0)
		shutdown_for_power_loss()
		return
	SStgui.update_uis(src)

/obj/item/command_platform/proc/shutdown_for_power_loss()
	var/mob/living/user = current_user
	end_session(TRUE)
	if(istype(user))
		to_chat(user, span_warning("[src]电量耗尽，屏幕熄灭，登录状态已清除。"))
		playsound(src, 'sound/machines/terminal/terminal_off.ogg', 50, FALSE)

/obj/item/command_platform/proc/has_usable_power()
	return !QDELETED(power_cell) && power_cell.charge > 0

/obj/item/command_platform/proc/get_battery_percent()
	if(QDELETED(power_cell) || power_cell.maxcharge <= 0)
		return 0
	return clamp(round(100 * power_cell.charge / power_cell.maxcharge), 0, 100)

/obj/item/command_platform/proc/get_power_failure_reason()
	if(isnull(power_cell))
		return "No battery installed."
	if(power_cell.charge <= 0)
		return "Battery depleted."
	return null

/obj/item/command_platform/proc/can_afford_energy_fraction(fraction)
	return !QDELETED(power_cell) && power_cell.charge >= power_cell.maxcharge * fraction

/obj/item/command_platform/proc/spend_energy_fraction(fraction)
	if(!can_afford_energy_fraction(fraction))
		return FALSE
	power_cell.use(power_cell.maxcharge * fraction)
	SStgui.update_uis(src)
	return TRUE

/* ───────────────────────── Authentication and credentials ───────────────────────── */

/obj/item/command_platform/proc/get_carried_id(mob/living/user, required_access)
	if(!istype(user))
		return null
	for(var/obj/item/card/id/id_card as anything in user.get_all_contents_type(/obj/item/card/id))
		if(required_access in id_card.GetAccess())
			return id_card
	return null

/obj/item/command_platform/proc/has_captain_id(mob/living/user)
	return !isnull(get_carried_id(user, ACCESS_CAPTAIN))

/obj/item/command_platform/proc/toggle_portable_authentication(mob/living/user)
	if(authenticated)
		clear_login()
		playsound(src, 'sound/machines/terminal/terminal_off.ogg', 50, FALSE)
		return TRUE
	if(disabled_until > world.time || !has_usable_power())
		playsound(src, 'sound/machines/terminal/terminal_prompt_deny.ogg', 50, FALSE)
		return TRUE
	var/obj/item/card/id/id_card = get_carried_id(user, ACCESS_COMMAND)
	if(isnull(id_card))
		to_chat(user, span_warning("需要随身携带有效的指挥权限 ID 卡才能登录。"))
		playsound(src, 'sound/machines/terminal/terminal_prompt_deny.ogg', 50, FALSE)
		return TRUE
	authenticated = TRUE
	authorize_access = id_card.access.Copy()
	authorize_name = "[id_card.registered_name] - [id_card.assignment]"
	current_page = TIANGUAN_CP_STATE_MAIN
	playsound(src, 'sound/machines/terminal/terminal_on.ogg', 50, FALSE)
	return TRUE

/* ───────────────────────── Infrastructure dependency ───────────────────────── */

/obj/item/command_platform/proc/get_uplink_failure_reason()
	if(disabled_until > world.time)
		return "Terminal interference: rebooting."
#ifdef UNIT_TESTS
	if(tianguan_unit_test_uplink_override)
		return null
#endif
	var/turf/current_turf = get_turf(src)
	if(isnull(current_turf) || !is_station_level(current_turf.z))
		return "Uplink unavailable outside station z-levels."
	var/ntnet_online = FALSE
	for(var/obj/machinery/ntnet_relay/relay as anything in SSmachines.get_machines_by_type(/obj/machinery/ntnet_relay))
		var/turf/relay_turf = get_turf(relay)
		if(relay.is_operational && !isnull(relay_turf) && is_station_level(relay_turf.z))
			ntnet_online = TRUE
			break
	if(!ntnet_online)
		return "NTNet relay offline."
	var/telecom_online = FALSE
	for(var/obj/machinery/telecomms/telecomms as anything in GLOB.telecomm_machines)
		var/turf/telecom_turf = get_turf(telecomms)
		if(telecomms.on && !isnull(telecom_turf) && is_station_level(telecom_turf.z))
			telecom_online = TRUE
			break
	if(!telecom_online)
		return "Telecommunications network offline."
	for(var/obj/machinery/computer/communications/base_console as anything in GLOB.shuttle_caller_list)
		if(!istype(base_console))
			continue
		var/turf/base_turf = get_turf(base_console)
		if(!(base_console.machine_stat & (BROKEN|NOPOWER|MAINT)) && base_console.is_operational && !isnull(base_turf) && is_station_level(base_turf.z))
			return null
	return "No powered fixed communications console base station online."

/obj/item/command_platform/proc/has_station_uplink()
	return isnull(get_uplink_failure_reason())

/// Used by the communications controller for incoming messages without touching nullspace turfs.
/obj/item/command_platform/proc/can_receive_comm_message()
	if(QDELETED(src) || !has_usable_power())
		return FALSE
	var/turf/current_turf = get_turf(src)
	if(isnull(current_turf))
		return FALSE
#ifdef UNIT_TESTS
	if(tianguan_unit_test_uplink_override)
		return TRUE
#endif
	return is_station_level(current_turf.z) || is_centcom_level(current_turf.z)

/obj/item/command_platform/proc/receive_comm_message(datum/comm_message/sending, unique = FALSE)
	if(unique)
		add_message(sending)
	else
		add_message(new /datum/comm_message(sending.title, sending.content, sending.possible_answers.Copy()))

/obj/item/command_platform/proc/add_message(datum/comm_message/new_message)
	LAZYADD(messages, new_message)

/* ───────────────────────── Console page actions ───────────────────────── */

/obj/item/command_platform/proc/answer_portable_message(mob/living/user, list/params)
	if(!authenticated)
		return
	var/answer_index = params["answer"]
	var/message_index = params["message"]
	if(!isnum(answer_index) || !isnum(message_index))
		message_admins("[ADMIN_LOOKUPFLW(user)] provided an invalid index type when replying to a message on [src] [ADMIN_JMP(src)]. This should not happen.")
		return
	if(answer_index < 1 || message_index < 1 || message_index > length(messages))
		return
	var/datum/comm_message/message = messages[message_index]
	if(!istype(message) || message.answered)
		return
	message.answered = answer_index
	message.answer_callback.InvokeAsync()

/obj/item/command_platform/proc/delete_portable_message(list/params)
	if(!authenticated)
		return
	var/message_index = text2num(params["message"])
	if(!message_index || message_index < 1 || message_index > length(messages))
		return
	LAZYREMOVE(messages, LAZYACCESS(messages, message_index))

/obj/item/command_platform/proc/send_portable_status_message(mob/living/user, list/params)
	if(!authenticated)
		return FALSE
	var/line_one = reject_bad_text(params["upperText"] || "", MAX_STATUS_LINE_LENGTH)
	var/line_two = reject_bad_text(params["lowerText"] || "", MAX_STATUS_LINE_LENGTH)
	post_portable_status("message", line_one, line_two, user)
	last_status_display = list(line_one, line_two)
	return TRUE

/obj/item/command_platform/proc/send_portable_status_picture(mob/living/user, list/params)
	if(!authenticated)
		return
	var/picture = params["picture"]
	if(!(picture in GLOB.status_display_approved_pictures))
		return
	if(picture in GLOB.status_display_state_pictures)
		post_portable_status(picture, null, null, user)
	else if(picture == "currentalert")
		post_portable_status("alert", SSsecurity_level?.current_security_level?.status_display_icon_state || "greenalert", null, user)
	else
		post_portable_status("alert", picture, null, user)

/obj/item/command_platform/proc/post_portable_status(command, data1, data2, mob/living/user)
	var/datum/radio_frequency/frequency = SSradio.return_frequency(FREQ_STATUS_DISPLAYS)
	if(!frequency)
		return
	var/datum/signal/status_signal = new(list("command" = command))
	switch(command)
		if("message")
			status_signal.data["top_text"] = data1
			status_signal.data["bottom_text"] = data2
			log_game("[key_name(user)] has changed the station status display message to \"[data1] [data2]\" [loc_name(user)]")
		if("alert")
			status_signal.data["picture_state"] = data1
			log_game("[key_name(user)] has changed the station status display message to \"[data1]\" [loc_name(user)]")
	frequency.post_signal(src, status_signal)

/obj/item/command_platform/proc/make_portable_announcement(mob/living/user)
	if(!has_captain_id(user))
		to_chat(user, span_warning("需要随身携带有效的舰长 ID 卡才能发布优先公告。"))
		playsound(src, 'sound/machines/terminal/terminal_prompt_deny.ogg', 50, FALSE)
		return
	if(!can_afford_energy_fraction(TIANGUAN_CP_ANNOUNCEMENT_COST))
		report_low_battery(user)
		return
	if(!GLOB.communications_controller.can_announce(user, FALSE))
		to_chat(user, span_alert("指挥部公告频道仍在冷却中。"))
		return
	var/input = tgui_input_text(user, "请输入全站优先公告内容。", "优先公告", max_length = MAX_MESSAGE_LEN)
	if(!input || !user.can_perform_action(src, ALLOW_SILICON_REACH))
		return
	if(!authenticated || !user.is_holding(src) || !has_station_uplink() || !has_captain_id(user) || !can_afford_energy_fraction(TIANGUAN_CP_ANNOUNCEMENT_COST))
		return
	if(!(GLOB.communications_controller.can_announce(user, FALSE)))
		return
	if(user.try_speak(input))
		input = user.treat_message(input)["message"]
	else
		input = "..."
		user.visible_message(span_notice("[user]无法发出声音，[src]代替发出了公告。"), span_notice("你无法发出声音，[src]代你发出了公告。"))
	spend_energy_fraction(TIANGUAN_CP_ANNOUNCEMENT_COST)
	var/turf/user_turf = get_turf(user)
	var/announcement_style_title = (!isnull(user_turf) && is_centcom_level(user_turf.z)) ? "中央指挥部" : "指挥部"
	playsound(src, 'sound/machines/terminal/terminal_prompt_confirm.ogg', 50, FALSE)
	GLOB.communications_controller.make_announcement(user, FALSE, input, FALSE, GLOB.player_list, TRUE, announcement_style_title)
	deadchat_broadcast(" made a priority announcement from [span_name("[get_area_name(user, TRUE)]")].", span_name("[user.real_name]"), user, message_type = DEADCHAT_ANNOUNCEMENT)

/obj/item/command_platform/proc/send_portable_associate_message(mob/living/user, list/params)
	if(!authenticated || !has_captain_id(user))
		return
	if(world.time < next_important_action_at)
		to_chat(user, span_warning("指挥通讯链路仍在冷却，请稍后再试。"))
		return
	var/destination = params["destination"]
	var/recipient = tianguan_get_associate_recipient(destination)
	if(!isnull(destination) && !recipient)
		return
	var/message = trim(html_encode(params["message"] || ""), MAX_MESSAGE_LEN)
	if(!length(message))
		return
	if(!begin_restricted_action(user, TIANGUAN_CP_ASSOCIATE_MESSAGE_COST, TIANGUAN_CP_RESTRICTED_DELAY, "向中央指挥部或外联阵营发送消息", TRUE))
		return
	if(!authenticated || !has_captain_id(user))
		return
	recipient = tianguan_get_associate_recipient(destination)
	if(!isnull(destination) && !recipient)
		return
	playsound(src, 'sound/machines/terminal/terminal_prompt_confirm.ogg', 50, FALSE)
	var/associates = recipient || "CentCom"
	if(recipient)
		tianguan_send_associate_message(message, user, recipient)
	else
		message_centcom(message, user)
	to_chat(user, span_notice("你的消息已发送至[associates]。"))
	user.log_talk(message, LOG_SAY, tag = "message to [associates]")
	deadchat_broadcast(" has messaged [associates], \"[message]\" at [span_name("[get_area_name(user, TRUE)]")].", span_name("[user.real_name]"), user, message_type = DEADCHAT_ANNOUNCEMENT)
	next_important_action_at = world.time + TIANGUAN_CP_IMPORTANT_ACTION_COOLDOWN

/obj/item/command_platform/proc/change_portable_security_level(mob/living/user, list/params)
	if(!authenticated || !has_captain_id(user))
		to_chat(user, span_warning("需要随身携带有效的舰长 ID 卡才能更改警戒级别。"))
		playsound(src, 'sound/machines/terminal/terminal_prompt_deny.ogg', 50, FALSE)
		return
	var/new_sec_level = SSsecurity_level.text_level_to_number(params["newSecurityLevel"])
	if(new_sec_level < SEC_LEVEL_GREEN || new_sec_level > SEC_LEVEL_AMBER)
		return
	if(SSsecurity_level.get_current_level_as_number() >= SEC_LEVEL_DELTA)
		to_chat(user, span_warning("当前警戒级别受到限制，无法更改。"))
		return
	if(SSsecurity_level.get_current_level_as_number() == new_sec_level)
		return
	if(!begin_restricted_action(user, TIANGUAN_CP_SECURITY_LEVEL_COST, TIANGUAN_CP_RESTRICTED_DELAY, "更改警戒级别", TRUE))
		return
	if(!authenticated || !has_captain_id(user))
		return
	if(SSsecurity_level.get_current_level_as_number() != new_sec_level)
		SSsecurity_level.set_level(new_sec_level)
	to_chat(user, span_notice("警戒级别已更改。"))
	playsound(src, 'sound/machines/terminal/terminal_prompt_confirm.ogg', 50, FALSE)
	user.log_message("changed the security level to [params["newSecurityLevel"]] with [src].", LOG_GAME)
	message_admins("[ADMIN_LOOKUPFLW(user)] has changed the security level to [params["newSecurityLevel"]] with [src] at [AREACOORD(user)].")
	deadchat_broadcast(" has changed the security level to [params["newSecurityLevel"]] with [src] at [span_name("[get_area_name(user, TRUE)]")].", span_name("[user.real_name]"), user, message_type = DEADCHAT_ANNOUNCEMENT)
	alert_level_tick += 1

/obj/item/command_platform/proc/toggle_portable_emergency_access(mob/living/user)
	if(!authenticated || !has_captain_id(user))
		to_chat(user, span_warning("需要随身携带有效的舰长 ID 卡才能切换紧急维护通道。"))
		playsound(src, 'sound/machines/terminal/terminal_prompt_deny.ogg', 50, FALSE)
		return
	if(!begin_restricted_action(user, TIANGUAN_CP_EMERGENCY_ACCESS_COST, TIANGUAN_CP_RESTRICTED_DELAY, "切换紧急维护通道", TRUE))
		return
	if(GLOB.emergency_access)
		revoke_maint_all_access()
		user.log_message("disabled emergency maintenance access.", LOG_GAME)
		message_admins("[ADMIN_LOOKUPFLW(user)] disabled emergency maintenance access.")
		deadchat_broadcast(" disabled emergency maintenance access at [span_name("[get_area_name(user, TRUE)]")].", span_name("[user.real_name]"), user, message_type = DEADCHAT_ANNOUNCEMENT)
	else
		make_maint_all_access()
		user.log_message("enabled emergency maintenance access.", LOG_GAME)
		message_admins("[ADMIN_LOOKUPFLW(user)] enabled emergency maintenance access.")
		deadchat_broadcast(" enabled emergency maintenance access at [span_name("[get_area_name(user, TRUE)]")].", span_name("[user.real_name]"), user, message_type = DEADCHAT_ANNOUNCEMENT)

/obj/item/command_platform/proc/toggle_portable_eng_override(mob/living/user)
	if(!authenticated || !has_captain_id(user))
		to_chat(user, span_warning("需要随身携带有效的舰长 ID 卡才能切换工程越权。"))
		playsound(src, 'sound/machines/terminal/terminal_prompt_deny.ogg', 50, FALSE)
		return
	if(!begin_restricted_action(user, TIANGUAN_CP_ENG_OVERRIDE_COST, TIANGUAN_CP_RESTRICTED_DELAY, "切换气闸工程越权", TRUE))
		return
	if(GLOB.force_eng_override)
		toggle_eng_override()
		user.log_message("disabled airlock engineering override.", LOG_GAME)
		deadchat_broadcast(" disabled airlock engineering override at [span_name("[get_area_name(user, TRUE)]")].", span_name("[user.real_name]"), user, message_type = DEADCHAT_ANNOUNCEMENT)
	else
		toggle_eng_override()
		user.log_message("enabled airlock engineering override.", LOG_GAME)
		deadchat_broadcast(" enabled airlock engineering override at [span_name("[get_area_name(user, TRUE)]")].", span_name("[user.real_name]"), user, message_type = DEADCHAT_ANNOUNCEMENT)

/obj/item/command_platform/proc/call_portable_shuttle(mob/living/user, list/params)
	var/reason = trim(params["reason"] || "", MAX_MESSAGE_LEN)
	if(length(reason) < CALL_SHUTTLE_REASON_LENGTH)
		return
	var/can_evac = SSshuttle.canEvac()
	if(can_evac != TRUE)
		if(istext(can_evac))
			to_chat(user, span_warning("[can_evac]"))
		return
	if(!begin_restricted_action(user, TIANGUAN_CP_SHUTTLE_COST, TIANGUAN_CP_SHUTTLE_DELAY, "呼叫紧急穿梭机", FALSE))
		return
	SSshuttle.requestEvac(user, reason)
	post_portable_status("shuttle", null, null, user)

/obj/item/command_platform/proc/recall_portable_shuttle(mob/living/user)
	if(!SSshuttle.can_recall(user))
		return
	if(!begin_restricted_action(user, TIANGUAN_CP_SHUTTLE_COST, TIANGUAN_CP_SHUTTLE_DELAY, "召回紧急穿梭机", FALSE))
		return
	SSshuttle.cancel_evac(user)

/* ───────────────────────── Restricted action timing and warnings ───────────────────────── */

/obj/item/command_platform/proc/portable_action_still_valid(mob/living/user, cost_fraction, needs_captain = TRUE)
	if(QDELETED(src) || QDELETED(user) || !istype(user) || !user.is_holding(src))
		return FALSE
	if(!authenticated || disabled_until > world.time || !has_usable_power() || !has_station_uplink())
		return FALSE
	if(needs_captain && !has_captain_id(user))
		return FALSE
	return can_afford_energy_fraction(cost_fraction)

/obj/item/command_platform/proc/begin_restricted_action(mob/living/user, cost_fraction, delay, action_label, needs_captain = TRUE)
	if(!authenticated || !user.is_holding(src))
		return FALSE
	if(needs_captain && !has_captain_id(user))
		to_chat(user, span_warning("需要随身携带有效的舰长 ID 卡才能执行该指令。"))
		playsound(src, 'sound/machines/terminal/terminal_prompt_deny.ogg', 50, FALSE)
		return FALSE
	var/uplink_reason = get_uplink_failure_reason()
	if(!isnull(uplink_reason))
		to_chat(user, span_warning("指挥链路不可用：[uplink_reason]"))
		playsound(src, 'sound/machines/terminal/terminal_prompt_deny.ogg', 50, FALSE)
		return FALSE
	if(!can_afford_energy_fraction(cost_fraction))
		report_low_battery(user, cost_fraction)
		return FALSE
	user.visible_message(
		span_warning("[user]手中的[src]亮起警示灯并发出警报声，正在请求执行[action_label]。"),
		span_warning("你手中的[src]亮起警示灯并发出警报声，正在执行[action_label]。"),
	)
	playsound(src, 'sound/machines/terminal/terminal_alert.ogg', 60, FALSE)
	var/datum/callback/check = CALLBACK(src, PROC_REF(portable_action_still_valid), user, cost_fraction, needs_captain)
	if(!do_after(user, delay, src, extra_checks = check))
		to_chat(user, span_warning("操作中断。"))
		return FALSE
	if(!portable_action_still_valid(user, cost_fraction, needs_captain))
		return FALSE
	if(!spend_energy_fraction(cost_fraction))
		report_low_battery(user, cost_fraction)
		return FALSE
	return TRUE

/obj/item/command_platform/proc/report_low_battery(mob/living/user, cost_fraction)
	to_chat(user, span_warning("[src]电量不足，无法执行该指令。"))
	playsound(src, 'sound/machines/terminal/terminal_prompt_deny.ogg', 50, FALSE)
	if(cost_fraction && !QDELETED(power_cell))
		var/required = round(power_cell.maxcharge * cost_fraction)
		var/remaining = round(power_cell.charge)
		to_chat(user, span_notice("该指令需要约 [required] J，当前电量为 [remaining] J。"))

/* ───────────────────────── Durability, battery replacement, EMP and EMAG ───────────────────────── */

/obj/item/command_platform/screwdriver_act(mob/living/user, obj/item/tool)
	if(isnull(power_cell))
		to_chat(user, span_warning("[src]的电池仓已经是空的。"))
		return ITEM_INTERACT_BLOCKING
	end_session(TRUE)
	var/obj/item/stock_parts/power_store/cell/ejected = power_cell
	power_cell = null
	if(!user.put_in_hands(ejected))
		ejected.forceMove(drop_location())
	tool.play_tool_sound(src, 50)
	to_chat(user, span_notice("你取出并更换了[src]的电池。"))
	return ITEM_INTERACT_SUCCESS

/obj/item/command_platform/item_interaction(mob/living/user, obj/item/tool, list/modifiers)
	if(!istype(tool, /obj/item/stock_parts/power_store/cell))
		return NONE
	if(!isnull(power_cell))
		to_chat(user, span_warning("[src]的电池仓里已经有一块电池。"))
		return ITEM_INTERACT_BLOCKING
	var/obj/item/stock_parts/power_store/cell/new_cell = tool
	if(!user.transferItemToLoc(new_cell, src))
		return NONE
	power_cell = new_cell
	to_chat(user, span_notice("你将新电池装入了[src]。"))
	return ITEM_INTERACT_SUCCESS

/obj/item/command_platform/welder_act(mob/living/user, obj/item/tool)
	if(atom_integrity >= max_integrity)
		to_chat(user, span_notice("[src]的外壳没有损坏。"))
		return ITEM_INTERACT_BLOCKING
	if(!tool.use_tool(src, user, 3 SECONDS, volume = 50))
		return ITEM_INTERACT_BLOCKING
	repair_damage(20)
	to_chat(user, span_notice("你修复了[src]的一部分外壳损伤。"))
	return ITEM_INTERACT_SUCCESS

/obj/item/command_platform/emp_act(severity)
	. = ..()
	if(. & EMP_PROTECT_SELF)
		return
	end_session(TRUE)
	var/heavy = severity != EMP_LIGHT
	disabled_until = max(disabled_until, world.time + (heavy ? TIANGUAN_CP_EMP_HEAVY_LOCKOUT : TIANGUAN_CP_EMP_LIGHT_LOCKOUT))
	if(!QDELETED(power_cell))
		power_cell.use(power_cell.maxcharge * (heavy ? 1 : 0.25), force = TRUE)
	if(ismob(loc))
		var/mob/holder = loc
		to_chat(holder, span_warning("[src]屏幕闪烁并发出刺耳噪声，登录已失效。"))
	playsound(src, 'sound/machines/terminal/terminal_alert.ogg', 50, FALSE)
	if(heavy)
		take_damage(max_integrity * 0.45, BRUTE, sound_effect = FALSE)

/obj/item/command_platform/emag_act(mob/user, obj/item/card/emag/emag_card)
	if(disabled_until > world.time)
		return FALSE
	end_session(TRUE)
	disabled_until = world.time + TIANGUAN_CP_EMAG_LOCKOUT
	if(!QDELETED(power_cell))
		power_cell.use(power_cell.maxcharge * 0.25, force = TRUE)
	playsound(src, 'sound/machines/terminal/terminal_alert.ogg', 60, FALSE)
	user?.log_message("used an electromagnetic card on [src] at [AREACOORD(user)]; the portable command platform locked out instead of granting access.", LOG_GAME)
	message_admins("[ADMIN_LOOKUPFLW(user)] EMAGed [src] at [AREACOORD(user)]. The portable platform denies extra access and broadcasts a tamper alert.")
	if(ismob(loc))
		var/mob/holder = loc
		to_chat(holder, span_warning("[src]拒绝非法授权并进入电磁锁定，警报已触发。"))
	return TRUE

#undef TIANGUAN_CP_STATE_MAIN
#undef TIANGUAN_CP_STATE_MESSAGES
#undef TIANGUAN_CP_STATE_CHANGING_STATUS
#undef TIANGUAN_CP_STANDBY_DRAIN
#undef TIANGUAN_CP_ANNOUNCEMENT_COST
#undef TIANGUAN_CP_SECURITY_LEVEL_COST
#undef TIANGUAN_CP_EMERGENCY_ACCESS_COST
#undef TIANGUAN_CP_ENG_OVERRIDE_COST
#undef TIANGUAN_CP_ASSOCIATE_MESSAGE_COST
#undef TIANGUAN_CP_SHUTTLE_COST
#undef TIANGUAN_CP_RESTRICTED_DELAY
#undef TIANGUAN_CP_SHUTTLE_DELAY
#undef TIANGUAN_CP_IMPORTANT_ACTION_COOLDOWN
#undef TIANGUAN_CP_EMP_LIGHT_LOCKOUT
#undef TIANGUAN_CP_EMP_HEAVY_LOCKOUT
#undef TIANGUAN_CP_EMAG_LOCKOUT
