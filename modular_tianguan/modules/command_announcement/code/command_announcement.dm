#define COMMAND_ANNOUNCEMENT_HEIGHT 96
#define COMMAND_ANNOUNCEMENT_PORTRAIT_LEFT 12
#define COMMAND_ANNOUNCEMENT_PORTRAIT_TOP 17
#define COMMAND_ANNOUNCEMENT_PORTRAIT_WIDTH 58
#define COMMAND_ANNOUNCEMENT_PORTRAIT_HEIGHT 58
#define COMMAND_ANNOUNCEMENT_PORTRAIT_BOTTOM (COMMAND_ANNOUNCEMENT_HEIGHT - COMMAND_ANNOUNCEMENT_PORTRAIT_TOP - COMMAND_ANNOUNCEMENT_PORTRAIT_HEIGHT)
#define COMMAND_ANNOUNCEMENT_TEXT_X (COMMAND_ANNOUNCEMENT_PORTRAIT_WIDTH + 6)
#define COMMAND_ANNOUNCEMENT_TEXT_Y (6 - COMMAND_ANNOUNCEMENT_PORTRAIT_BOTTOM)
#define COMMAND_ANNOUNCEMENT_TEXT_WIDTH 278
#define COMMAND_ANNOUNCEMENT_TEXT_HEIGHT 96
#define COMMAND_ANNOUNCEMENT_MAX_LENGTH 80
#define COMMAND_ANNOUNCEMENT_EDGE_MARGIN 8
#define COMMAND_ANNOUNCEMENT_PORTRAIT_REFRESH_INTERVAL (1 SECONDS)
#define COMMAND_ANNOUNCEMENT_MIN_HOLD (7 SECONDS)
#define COMMAND_ANNOUNCEMENT_MAX_HOLD (16 SECONDS)

#define COMMAND_ANNOUNCEMENT_FONT_12 "font-family: \"Fusion Pixel 12px Mono zh_hans\";"
#define COMMAND_ANNOUNCEMENT_FONT_10 "font-family: \"Fusion Pixel 10px Mono zh_hans\";"

/// Active top-left command announcement image per client (client -> /image/command_announcement).
GLOBAL_LIST_EMPTY(active_command_announcement_overlays)

/// An image used to display a command announcement in the world rendering pass.
/// Anchored to each client's eye rather than client.screen to avoid DMRun 0.1.70
/// HUD maptext blur while still displaying above the HUD plane.
/image/command_announcement
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	layer = ADMIN_POPUP_LAYER
	appearance_flags = APPEARANCE_UI_IGNORE_ALPHA
	var/image/command_announcement_scanline/scanline_overlay
	var/last_view
	var/last_client_px = 0
	var/last_client_py = 0
	var/last_client_pz = 0

/// A small render layer of moving CRT scanlines drawn over the portrait interior.
/image/command_announcement_scanline
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	layer = ADMIN_POPUP_LAYER + 1
	appearance_flags = APPEARANCE_UI_IGNORE_ALPHA

/// Formats the maptext markup for the holographic announcement header, body, and signature.
/proc/build_command_announcement_maptext(title, visible_body, visible_signature, red_text = FALSE)
	var/title_color = red_text ? "#ff5a5a" : "#45b7ff"
	var/line_color = red_text ? "#a33b45" : "#237fb6"
	var/body_color = red_text ? "#ffd4d4" : "#d7efff"
	var/signature_color = red_text ? "#ff9ca0" : "#70bfe0"
	var/outline_color = red_text ? "#180205" : "#001019"

	var/header = html_encode(title || "中央指挥部")
	var/body = html_encode(visible_body || "")
	body = replacetext(body, "\n", "<br>")
	var/signature = html_encode(visible_signature || "")
	return {"<span style='[COMMAND_ANNOUNCEMENT_FONT_12] font-size: 9pt; color: [title_color]; -dm-text-outline: 1px [outline_color];'>&gt;&gt; [header] &lt;&lt;</span><br><span style='[COMMAND_ANNOUNCEMENT_FONT_10] font-size: 7.5pt; color: [line_color];'>──────────────────────────</span><br><span style='[COMMAND_ANNOUNCEMENT_FONT_12] font-size: 9pt; color: [body_color]; -dm-text-outline: 1px [outline_color];'>[body]</span><br><span style='[COMMAND_ANNOUNCEMENT_FONT_10] font-size: 7.5pt; color: [signature_color];'>[signature]</span>"}

/// Computes the reading hold duration (in deciseconds) based on character count.
/proc/command_announcement_hold_duration(total_chars)
	return clamp(5 SECONDS + round(total_chars * 1.4), COMMAND_ANNOUNCEMENT_MIN_HOLD, COMMAND_ANNOUNCEMENT_MAX_HOLD)

/// Anchors both the portrait+maptext image and its scanline image to the top-left of the client's view.
/proc/command_announcement_anchor_image(image/command_announcement/overlay_image, client/recipient_client, force = FALSE)
	if(!overlay_image || !recipient_client?.eye)
		return FALSE
	var/atom/eye_atom = recipient_client.eye
	if(!istype(eye_atom))
		return FALSE
	var/current_view = recipient_client.view
	var/cpx = recipient_client.pixel_x
	var/cpy = recipient_client.pixel_y
	var/cpz = recipient_client.pixel_z
	if(!force && overlay_image.loc == eye_atom && overlay_image.last_view == current_view && overlay_image.last_client_px == cpx && overlay_image.last_client_py == cpy && overlay_image.last_client_pz == cpz)
		return TRUE

	var/list/view_size = getviewsize(current_view)
	if(length(view_size) < 2)
		return FALSE

	// Offset from the viewport center to the top-left corner, compensating for
	// client camera shifts (peering, screen shake, DMRun scaled-mob pixel_z).
	var/half_view_px_x = round((view_size[1] - 1) * ICON_SIZE_X / 2)
	var/half_view_px_y = round((view_size[2] - 1) * ICON_SIZE_Y / 2)
	var/panel_origin_x = -half_view_px_x + COMMAND_ANNOUNCEMENT_EDGE_MARGIN + cpx
	var/panel_origin_y = half_view_px_y + ICON_SIZE_Y - COMMAND_ANNOUNCEMENT_HEIGHT - COMMAND_ANNOUNCEMENT_EDGE_MARGIN + cpy + cpz

	overlay_image.loc = eye_atom
	overlay_image.pixel_x = panel_origin_x + COMMAND_ANNOUNCEMENT_PORTRAIT_LEFT
	overlay_image.pixel_y = panel_origin_y + COMMAND_ANNOUNCEMENT_PORTRAIT_BOTTOM
	SET_PLANE_EXPLICIT(overlay_image, ABOVE_HUD_PLANE, eye_atom)

	overlay_image.last_view = current_view
	overlay_image.last_client_px = cpx
	overlay_image.last_client_py = cpy
	overlay_image.last_client_pz = cpz

	var/image/command_announcement_scanline/scanline = overlay_image.scanline_overlay
	if(scanline)
		scanline.loc = eye_atom
		scanline.pixel_x = overlay_image.pixel_x + 2
		scanline.pixel_y = overlay_image.pixel_y + 2
		SET_PLANE_EXPLICIT(scanline, ABOVE_HUD_PLANE, eye_atom)
	return TRUE

/// Removes any active command announcement (and its scanline overlay) from a client.
/proc/clear_command_announcement_for_client(client/target_client)
	if(!target_client)
		return
	var/image/command_announcement/existing = GLOB.active_command_announcement_overlays[target_client]
	GLOB.active_command_announcement_overlays -= target_client
	if(!existing)
		return
	var/image/command_announcement_scanline/scanline = existing.scanline_overlay
	existing.scanline_overlay = null
	if(scanline)
		target_client.images -= scanline
		scanline.loc = null
	target_client.images -= existing
	existing.loc = null

/// Builds a compact 58x58 framed CRT portrait icon for the speaker.
/proc/build_command_announcement_icon(mob/living/speaker, red_text = FALSE)
	var/width = COMMAND_ANNOUNCEMENT_PORTRAIT_WIDTH
	var/height = COMMAND_ANNOUNCEMENT_PORTRAIT_HEIGHT
	var/icon/panel = icon('icons/effects/alphacolors.dmi', "white")
	panel.Scale(width, height)
	panel.DrawBox(null, 1, 1, width, height)

	var/border_color = red_text ? rgb(238, 85, 85, 255) : rgb(75, 175, 238, 255)
	var/backdrop_color = red_text ? rgb(26, 5, 9, 250) : rgb(4, 16, 26, 250)
	var/tint_color = red_text ? rgb(255, 165, 165) : rgb(150, 215, 255)

	panel.DrawBox(border_color, 1, 1, width, height)
	panel.DrawBox(backdrop_color, 3, 3, width - 2, height - 2)

	if(speaker?.appearance)
		var/mutable_appearance/portrait_appearance = new(speaker.appearance)
		portrait_appearance.dir = SOUTH
		var/icon/portrait = getFlatIcon(portrait_appearance, no_anim = TRUE)
		if(portrait && portrait.Width() && portrait.Height())
			portrait.Blend(tint_color, ICON_MULTIPLY)
			var/max_width = width - 12
			var/max_height = height - 12
			var/scale = min(max_width / portrait.Width(), max_height / portrait.Height())
			portrait.Scale(max(1, round(portrait.Width() * scale)), max(1, round(portrait.Height() * scale)))

			var/draw_left = 1 + round((width - portrait.Width()) / 2)
			var/draw_bottom = 1 + round((height - portrait.Height()) / 2)
			panel.Blend(portrait, ICON_OVERLAY, draw_left, draw_bottom)

	return panel

/// Builds a single 54x54 CRT scanline frame using 1-based BYOND icon coordinates.
/proc/build_command_announcement_scanline_icon(frame, red_text = FALSE)
	var/width = COMMAND_ANNOUNCEMENT_PORTRAIT_WIDTH - 4
	var/height = COMMAND_ANNOUNCEMENT_PORTRAIT_HEIGHT - 4
	var/icon/scanlines = icon('icons/effects/alphacolors.dmi', "white")
	scanlines.Scale(width, height)
	scanlines.DrawBox(null, 1, 1, width, height)

	var/base_band = red_text ? rgb(255, 130, 130, 60) : rgb(125, 220, 255, 60)
	var/bright_band = red_text ? rgb(255, 205, 205, 155) : rgb(200, 245, 255, 155)
	var/secondary_band = red_text ? rgb(255, 175, 175, 85) : rgb(175, 235, 255, 85)

	for(var/scan_y = (frame % 3) + 1; scan_y <= height; scan_y += 3)
		scanlines.DrawBox(base_band, 1, scan_y, width, scan_y)
	var/bright_y = ((frame * 17 + 9) % height) + 1
	scanlines.DrawBox(bright_band, 1, bright_y, width, bright_y)
	var/bright_y2 = (((bright_y - 1) + round(height / 2)) % height) + 1
	scanlines.DrawBox(secondary_band, 1, bright_y2, width, bright_y2)
	return scanlines

/// Returns the cached 3-frame scanline icon list for the blue or red theme.
/proc/get_command_announcement_scanline_icons(red_text = FALSE)
	var/static/list/blue_scanlines
	var/static/list/red_scanlines
	if(red_text)
		if(!red_scanlines)
			red_scanlines = list(
				build_command_announcement_scanline_icon(0, TRUE),
				build_command_announcement_scanline_icon(1, TRUE),
				build_command_announcement_scanline_icon(2, TRUE),
			)
		return red_scanlines
	if(!blue_scanlines)
		blue_scanlines = list(
			build_command_announcement_scanline_icon(0, FALSE),
			build_command_announcement_scanline_icon(1, FALSE),
			build_command_announcement_scanline_icon(2, FALSE),
		)
	return blue_scanlines

/// Prunes disconnected or superseded clients, keeps anchors synced, and animates scanlines.
/proc/step_command_announcement_overlays(list/client_overlays, list/scanline_icons, animation_tick)
	var/list/stale_clients = list()
	var/icon/frame_icon = scanline_icons[(animation_tick % length(scanline_icons)) + 1]
	var/frame_alpha = pick(170, 225, 255)
	for(var/client/recipient_client as anything in client_overlays)
		var/image/command_announcement/overlay_image = client_overlays[recipient_client]
		if(QDELETED(recipient_client) || GLOB.active_command_announcement_overlays[recipient_client] != overlay_image)
			stale_clients += recipient_client
			continue
		command_announcement_anchor_image(overlay_image, recipient_client)
		var/image/command_announcement_scanline/scanline = overlay_image.scanline_overlay
		if(scanline)
			scanline.icon = frame_icon
			scanline.alpha = frame_alpha
	for(var/stale_client as anything in stale_clients)
		client_overlays -= stale_client

/proc/refresh_command_announcement_portrait(list/client_overlays, mob/living/speaker, red_text = FALSE)
	if(!speaker || QDELETED(speaker) || !length(client_overlays))
		return
	var/icon/snapshot = build_command_announcement_icon(speaker, red_text)
	for(var/client/recipient_client as anything in client_overlays)
		var/image/command_announcement/world_overlay = client_overlays[recipient_client]
		if(world_overlay)
			world_overlay.icon = snapshot

/**
 * Shows the top-left holo-announcement to the given mobs.
 *
 * Callers decide eligibility: command console announcements check for red
 * alert or higher, while squad communicators work at any alert level. The
 * full text is still printed to chat; this overlay uses a compact version so
 * it always fits on screen.
 */
/proc/show_command_announcement_overlay(list/mob/recipients, mob/living/speaker, text, title = "中央指挥部", red_text = FALSE)
	set waitfor = FALSE

	if(!speaker || !length(text) || !length(recipients))
		return

	var/list/client/recipient_clients = list()
	for(var/mob/recipient as anything in recipients)
		if(!recipient?.client || isnewplayer(recipient))
			continue
		recipient_clients |= recipient.client
	if(!length(recipient_clients))
		return

	var/display_text = text
	if(length_char(display_text) > COMMAND_ANNOUNCEMENT_MAX_LENGTH)
		display_text = copytext_char(display_text, 1, COMMAND_ANNOUNCEMENT_MAX_LENGTH + 1) + "……"

	var/speaker_name = speaker.real_name || speaker.name || "未知人员"
	var/job_title = speaker.mind?.assigned_role?.title
	var/speaker_role = job_title ? lang_localize_job_title(job_title) : "未知职务"
	var/full_signature = "— [speaker_name]，[speaker_role]"

	var/icon/initial_portrait = build_command_announcement_icon(speaker, red_text)
	var/initial_maptext = build_command_announcement_maptext(title, "", "", red_text)
	var/list/scanline_icons = get_command_announcement_scanline_icons(red_text)

	var/list/client_overlays = list()
	for(var/client/recipient_client as anything in recipient_clients)
		if(!recipient_client.eye)
			continue
		clear_command_announcement_for_client(recipient_client)

		var/image/command_announcement/overlay_image = new
		overlay_image.icon = initial_portrait
		overlay_image.maptext = initial_maptext
		overlay_image.maptext_x = COMMAND_ANNOUNCEMENT_TEXT_X
		overlay_image.maptext_y = COMMAND_ANNOUNCEMENT_TEXT_Y
		overlay_image.maptext_width = COMMAND_ANNOUNCEMENT_TEXT_WIDTH
		overlay_image.maptext_height = COMMAND_ANNOUNCEMENT_TEXT_HEIGHT

		var/image/command_announcement_scanline/scanline_image = new
		scanline_image.icon = scanline_icons[1]
		overlay_image.scanline_overlay = scanline_image

		if(!command_announcement_anchor_image(overlay_image, recipient_client, force = TRUE))
			overlay_image.scanline_overlay = null
			continue

		GLOB.active_command_announcement_overlays[recipient_client] = overlay_image
		recipient_client.images += overlay_image
		recipient_client.images += scanline_image
		client_overlays[recipient_client] = overlay_image

	if(!length(client_overlays))
		return

	var/total_chars = length_char(display_text)
	var/signature_chars = length_char(full_signature)
	var/reveal_chars_total = total_chars + signature_chars
	var/reveal_steps = clamp(ceil(reveal_chars_total / 3), 4, 24)
	var/animation_tick = 0
	var/next_portrait_refresh = world.time + COMMAND_ANNOUNCEMENT_PORTRAIT_REFRESH_INTERVAL

	for(var/step in 1 to reveal_steps)
		if(!length(client_overlays))
			return
		var/revealed_total = ceil(reveal_chars_total * step / reveal_steps)
		var/body_shown = min(total_chars, revealed_total)
		var/signature_shown = max(0, revealed_total - total_chars)
		var/step_maptext = build_command_announcement_maptext(
			title,
			copytext_char(display_text, 1, body_shown + 1),
			copytext_char(full_signature, 1, signature_shown + 1),
			red_text,
		)
		for(var/client/recipient_client as anything in client_overlays)
			var/image/command_announcement/overlay_image = client_overlays[recipient_client]
			if(overlay_image)
				overlay_image.maptext = step_maptext
		animation_tick++
		step_command_announcement_overlays(client_overlays, scanline_icons, animation_tick)
		if(world.time >= next_portrait_refresh)
			next_portrait_refresh = world.time + COMMAND_ANNOUNCEMENT_PORTRAIT_REFRESH_INTERVAL
			refresh_command_announcement_portrait(client_overlays, speaker, red_text)
		sleep(1)

	if(!length(client_overlays))
		return

	var/final_maptext = build_command_announcement_maptext(title, display_text, full_signature, red_text)
	for(var/client/recipient_client as anything in client_overlays)
		var/image/command_announcement/overlay_image = client_overlays[recipient_client]
		if(overlay_image)
			overlay_image.maptext = final_maptext
	refresh_command_announcement_portrait(client_overlays, speaker, red_text)
	next_portrait_refresh = world.time + COMMAND_ANNOUNCEMENT_PORTRAIT_REFRESH_INTERVAL

	// Hold the complete text for long enough to read after the left-to-right reveal.
	var/hold_until = world.time + command_announcement_hold_duration(total_chars)
	while(world.time < hold_until && length(client_overlays))
		animation_tick++
		step_command_announcement_overlays(client_overlays, scanline_icons, animation_tick)
		if(world.time >= next_portrait_refresh)
			next_portrait_refresh = world.time + COMMAND_ANNOUNCEMENT_PORTRAIT_REFRESH_INTERVAL
			refresh_command_announcement_portrait(client_overlays, speaker, red_text)
		sleep(1)

	for(var/client/overlay_client as anything in client_overlays)
		if(QDELETED(overlay_client))
			GLOB.active_command_announcement_overlays -= overlay_client
			continue
		if(GLOB.active_command_announcement_overlays[overlay_client] == client_overlays[overlay_client])
			clear_command_announcement_for_client(overlay_client)

/// Returns the command team of the given player, optionally restricted to a specific team type.
/proc/get_command_announcement_team_for_mob(mob/user, required_team_type = null)
	if(!user?.mind)
		return null
	for(var/datum/antagonist/antag_datum as anything in user.mind.antag_datums)
		if(istype(antag_datum, /datum/antagonist/ert))
			var/datum/antagonist/ert/ert_datum = antag_datum
			if(ert_datum.ert_team && (!required_team_type || istype(ert_datum.ert_team, required_team_type)))
				return ert_datum.ert_team
		if(istype(antag_datum, /datum/antagonist/nukeop))
			var/datum/antagonist/nukeop/nuke_datum = antag_datum
			if(nuke_datum.nuke_team && (!required_team_type || istype(nuke_datum.nuke_team, required_team_type)))
				return nuke_datum.nuke_team
	return null

/// Equips an ERT member or nuclear operative leader with a squad communicator.
/proc/give_squad_communicator(mob/living/carbon/human/recipient, communicator_type = /obj/item/ert_squad_communicator)
	if(!istype(recipient))
		return
	var/obj/item/ert_squad_communicator/template_type = communicator_type
	var/required_team = initial(template_type.required_team_type)
	if(!get_command_announcement_team_for_mob(recipient, required_team))
		return
	var/obj/item/ert_squad_communicator/communicator = new communicator_type(get_turf(recipient))
	if(recipient.equip_to_storage(communicator, ITEM_SLOT_BACK, indirect_action = TRUE))
		return
	if(recipient.put_in_hands(communicator))
		return
	// If both hands and the backpack are full, the device waits at their feet.

/obj/item/ert_squad_communicator
	name = "ERT 小队通话器"
	desc = "配发给紧急响应小队的加密通话器。点击可向所属小队发送带全息投影的公告。"
	icon = 'icons/obj/devices/voice.dmi'
	icon_state = "walkietalkie"
	inhand_icon_state = "walkietalkie"
	lefthand_file = 'icons/mob/inhands/items/devices_lefthand.dmi'
	righthand_file = 'icons/mob/inhands/items/devices_righthand.dmi'
	worn_icon_state = "radio"
	w_class = WEIGHT_CLASS_SMALL
	slot_flags = ITEM_SLOT_BELT
	throw_speed = 3
	throw_range = 7
	custom_materials = list(/datum/material/iron = SMALL_MATERIAL_AMOUNT * 0.75, /datum/material/glass = SMALL_MATERIAL_AMOUNT * 0.25)
	var/announcement_title = "紧急响应小队"
	var/red_text = FALSE
	var/required_team_type = /datum/team/ert
	var/announcement_in_use = FALSE
	COOLDOWN_DECLARE(squad_announcement_cooldown)

/obj/item/ert_squad_communicator/examine(mob/user)
	. = ..()
	. += span_notice("点击可向所属小队发送带全息投影的公告。")

/obj/item/ert_squad_communicator/attack_self(mob/user, modifiers)
	. = ..()
	if(.)
		return
	if(!isliving(user))
		return
	var/mob/living/living_user = user
	if(announcement_in_use)
		to_chat(living_user, span_warning("你正在使用这个通话器输入公告。"))
		return
	var/datum/team/team = get_command_announcement_team_for_mob(living_user, required_team_type)
	if(!team)
		to_chat(living_user, span_warning("只有所属小队的成员才能使用这个通话器。"))
		return
	if(!COOLDOWN_FINISHED(src, squad_announcement_cooldown))
		var/time_left = DisplayTimeText(COOLDOWN_TIMELEFT(src, squad_announcement_cooldown), 1)
		to_chat(living_user, span_warning("通话器正在冷却，[time_left] 后才能再次使用。"))
		return

	announcement_in_use = TRUE
	var/message = tgui_input_text(living_user, "输入要发送给所属小队的公告。", name, max_length = MAX_MESSAGE_LEN)
	announcement_in_use = FALSE
	if(!message || QDELETED(src) || QDELETED(living_user))
		return
	if(IS_UNCONSCIOUS_OR_CRIT(living_user) || living_user.incapacitated || !living_user.is_holding(src))
		to_chat(living_user, span_warning("你现在无法使用这个通话器。"))
		return
	if(!COOLDOWN_FINISHED(src, squad_announcement_cooldown))
		var/time_left = DisplayTimeText(COOLDOWN_TIMELEFT(src, squad_announcement_cooldown), 1)
		to_chat(living_user, span_warning("通话器正在冷却，[time_left] 后才能再次使用。"))
		return
	team = get_command_announcement_team_for_mob(living_user, required_team_type)
	if(!team || QDELETED(team))
		to_chat(living_user, span_warning("只有所属小队的成员才能使用这个通话器。"))
		return

	message = trim(message)
	if(!length(message))
		return
	if(!living_user.try_speak(message))
		to_chat(living_user, span_warning("你现在发不出声音。"))
		return
	var/list/message_data = living_user.treat_message(message)
	message = trim(html_decode(message_data["message"]))
	if(!length(message))
		return

	var/list/mob/recipients = list()
	for(var/datum/mind/member as anything in team.members)
		if(!member?.current?.client)
			continue
		recipients |= member.current
	if(!length(recipients))
		to_chat(living_user, span_warning("当前没有可以接收公告的小队成员。"))
		return

	COOLDOWN_START(src, squad_announcement_cooldown, 30 SECONDS)
	minor_announce(message, "[announcement_title]公告", players = recipients, tts_speaker = living_user.voice, color_override = (red_text ? "red" : null))
	show_command_announcement_overlay(recipients, living_user, message, announcement_title, red_text)
	living_user.log_talk(message, LOG_SAY, tag="squad announcement")
	message_admins("[ADMIN_LOOKUPFLW(living_user)] has made a [announcement_title] announcement.")

/obj/item/ert_squad_communicator/nuclear
	name = "核特工队长通话器"
	desc = "配发给核特工队长的红色加密通话器。点击可向所属核特工小队发送带红色全息投影的公告。"
	announcement_title = "核特工小队"
	red_text = TRUE
	required_team_type = /datum/team/nuclear

#undef COMMAND_ANNOUNCEMENT_HEIGHT
#undef COMMAND_ANNOUNCEMENT_PORTRAIT_LEFT
#undef COMMAND_ANNOUNCEMENT_PORTRAIT_TOP
#undef COMMAND_ANNOUNCEMENT_PORTRAIT_WIDTH
#undef COMMAND_ANNOUNCEMENT_PORTRAIT_HEIGHT
#undef COMMAND_ANNOUNCEMENT_PORTRAIT_BOTTOM
#undef COMMAND_ANNOUNCEMENT_TEXT_X
#undef COMMAND_ANNOUNCEMENT_TEXT_Y
#undef COMMAND_ANNOUNCEMENT_TEXT_WIDTH
#undef COMMAND_ANNOUNCEMENT_TEXT_HEIGHT
#undef COMMAND_ANNOUNCEMENT_MAX_LENGTH
#undef COMMAND_ANNOUNCEMENT_EDGE_MARGIN
#undef COMMAND_ANNOUNCEMENT_PORTRAIT_REFRESH_INTERVAL
#undef COMMAND_ANNOUNCEMENT_MIN_HOLD
#undef COMMAND_ANNOUNCEMENT_MAX_HOLD
#undef COMMAND_ANNOUNCEMENT_FONT_12
#undef COMMAND_ANNOUNCEMENT_FONT_10
