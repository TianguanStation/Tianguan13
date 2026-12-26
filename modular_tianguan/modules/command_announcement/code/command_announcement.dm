#define COMMAND_ANNOUNCEMENT_WIDTH 360
#define COMMAND_ANNOUNCEMENT_HEIGHT 90
#define COMMAND_ANNOUNCEMENT_PORTRAIT_LEFT 12
#define COMMAND_ANNOUNCEMENT_PORTRAIT_TOP 17
#define COMMAND_ANNOUNCEMENT_PORTRAIT_WIDTH 58
#define COMMAND_ANNOUNCEMENT_PORTRAIT_HEIGHT 58
#define COMMAND_ANNOUNCEMENT_TEXT_X 76
#define COMMAND_ANNOUNCEMENT_TEXT_TOP 8
#define COMMAND_ANNOUNCEMENT_TEXT_WIDTH 278
#define COMMAND_ANNOUNCEMENT_MAX_LENGTH 80
#define COMMAND_ANNOUNCEMENT_EDGE_MARGIN 8

#define COMMAND_ANNOUNCEMENT_FONT "font-family: \"Fusion Pixel 12px Mono zh_hans\";"

/**
 * Holds the generated image and maptext for a command announcement.
 *
 * The actual display is an /image anchored to each client's eye (see below).
 * DMRun 0.1.70 corrupts the whole frame when a HUD /atom/movable/screen has
 * maptext, so the HUD object is only used as a data container and never added
 * to a client's screen list. World-rendered images containing the same
 * maptext do not trigger that renderer bug.
 */
/atom/movable/screen/command_announcement_overlay
	icon = null
	icon_state = null
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	plane = ABOVE_HUD_PLANE
	layer = ADMIN_POPUP_LAYER
	screen_loc = "LEFT,TOP"
	maptext_x = COMMAND_ANNOUNCEMENT_TEXT_X
	maptext_y = 6
	maptext_width = COMMAND_ANNOUNCEMENT_TEXT_WIDTH
	maptext_height = COMMAND_ANNOUNCEMENT_HEIGHT - COMMAND_ANNOUNCEMENT_TEXT_TOP
	appearance_flags = APPEARANCE_UI_IGNORE_ALPHA

	var/announcement_title = "中央指挥部"
	var/announcement_speaker = "未知人员"
	var/announcement_role = "未知职务"
	var/announcement_title_color = "#45b7ff"
	var/announcement_line_color = "#237fb6"
	var/announcement_body_color = "#d7efff"
	var/announcement_signature_color = "#70bfe0"
	var/announcement_outline_color = "#001019"

/atom/movable/screen/command_announcement_overlay/proc/update_body(visible_body, visible_signature)
	var/header = html_encode(announcement_title)
	var/body = html_encode(visible_body)
	body = replacetext(body, "\n", "<br>")
	var/signature = html_encode("— [announcement_speaker]，[announcement_role]")
	if(!isnull(visible_signature))
		signature = html_encode(visible_signature)
	maptext = {"<span style='[COMMAND_ANNOUNCEMENT_FONT] font-size: 12pt; color: [announcement_title_color]; -dm-text-outline: 1px [announcement_outline_color];'>&gt;&gt; [header] &lt;&lt;</span><br><span style='[COMMAND_ANNOUNCEMENT_FONT] font-size: 7pt; color: [announcement_line_color];'>──────────────────────────</span><br><span style='[COMMAND_ANNOUNCEMENT_FONT] font-size: 9pt; color: [announcement_body_color]; -dm-text-outline: 1px [announcement_outline_color];'>[body]</span><br><span style='[COMMAND_ANNOUNCEMENT_FONT] font-size: 7pt; color: [announcement_signature_color];'>[signature]</span>"}

/// An image used to display a command announcement in the world rendering pass.
/image/command_announcement
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	layer = ADMIN_POPUP_LAYER
	appearance_flags = APPEARANCE_UI_IGNORE_ALPHA
	var/image/command_announcement_scanline/scanline_overlay

/// A small render layer of moving CRT scanlines drawn over the hologram.
/image/command_announcement_scanline
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	layer = ADMIN_POPUP_LAYER + 1
	appearance_flags = APPEARANCE_UI_IGNORE_ALPHA
	var/base_pixel_x = 0
	var/base_pixel_y = 0

/proc/command_announcement_anchor_image(image/command_announcement/overlay_image, client/recipient_client)
	if(!overlay_image || !recipient_client?.eye)
		return
	var/list/view_size = getviewsize(recipient_client.view)
	if(length(view_size) < 2)
		return

	// The image is attached to the eye, then pushed to the top-left corner of
	// the client's view. The margin keeps it visually separate from the edge.
	var/horizontal_center = round((view_size[1] - 1) / 2)
	var/vertical_center = round((view_size[2] - 1) / 2)
	var/overlay_tiles = COMMAND_ANNOUNCEMENT_HEIGHT / ICON_SIZE_Y
	overlay_image.loc = recipient_client.eye
	overlay_image.pixel_x = -horizontal_center * ICON_SIZE_X + COMMAND_ANNOUNCEMENT_EDGE_MARGIN
	overlay_image.pixel_y = (vertical_center - overlay_tiles + 1) * ICON_SIZE_Y - COMMAND_ANNOUNCEMENT_EDGE_MARGIN

/proc/build_command_announcement_icon(mob/living/speaker)
	var/icon/panel = icon('icons/effects/alphacolors.dmi', "white")
	panel.Scale(COMMAND_ANNOUNCEMENT_WIDTH, COMMAND_ANNOUNCEMENT_HEIGHT)
	panel.DrawBox(null, 1, 1, COMMAND_ANNOUNCEMENT_WIDTH, COMMAND_ANNOUNCEMENT_HEIGHT)

	var/portrait_left = COMMAND_ANNOUNCEMENT_PORTRAIT_LEFT
	var/portrait_top = COMMAND_ANNOUNCEMENT_PORTRAIT_TOP
	var/portrait_width = COMMAND_ANNOUNCEMENT_PORTRAIT_WIDTH
	var/portrait_height = COMMAND_ANNOUNCEMENT_PORTRAIT_HEIGHT
	var/portrait_right = portrait_left + portrait_width - 1
	var/portrait_bottom = COMMAND_ANNOUNCEMENT_HEIGHT - portrait_top - portrait_height
	var/portrait_top_y = portrait_bottom + portrait_height - 1

	// The character has its own small CRT status screen. The surrounding
	// announcement has no box or fill; only this framed status display remains.
	panel.DrawBox(rgb(75, 175, 238, 255), portrait_left, portrait_bottom, portrait_right, portrait_top_y)
	panel.DrawBox(rgb(4, 16, 26, 250), portrait_left + 2, portrait_bottom + 2, portrait_right - 2, portrait_top_y - 2)

	if(speaker?.appearance)
		var/mutable_appearance/portrait_appearance = new(speaker.appearance)
		portrait_appearance.dir = SOUTH
		var/icon/portrait = getFlatIcon(portrait_appearance, no_anim = TRUE)
		if(portrait && portrait.Width() && portrait.Height())
			portrait.Blend(rgb(150, 215, 255), ICON_MULTIPLY)
			var/max_width = portrait_width - 12
			var/max_height = portrait_height - 12
			var/scale = min(max_width / portrait.Width(), max_height / portrait.Height())
			portrait.Scale(max(1, round(portrait.Width() * scale)), max(1, round(portrait.Height() * scale)))

			var/draw_left = portrait_left + round((portrait_width - portrait.Width()) / 2)
			var/draw_top = portrait_top + round((portrait_height - portrait.Height()) / 2)
			var/draw_bottom = COMMAND_ANNOUNCEMENT_HEIGHT - draw_top - portrait.Height()
			panel.Blend(portrait, ICON_OVERLAY, draw_left, draw_bottom)

	return panel

/proc/build_command_announcement_scanline_icon(frame)
	var/width = COMMAND_ANNOUNCEMENT_PORTRAIT_WIDTH - 4
	var/height = COMMAND_ANNOUNCEMENT_PORTRAIT_HEIGHT - 4
	var/icon/scanlines = icon('icons/effects/alphacolors.dmi', "white")
	scanlines.Scale(width, height)
	scanlines.DrawBox(null, 1, 1, width, height)
	for(var/scan_y = frame % 3; scan_y < height; scan_y += 3)
		scanlines.DrawBox(rgb(125, 220, 255, 60), 1, scan_y, width, scan_y)
	var/bright_y = (frame * 17 + 9) % height
	scanlines.DrawBox(rgb(200, 245, 255, 155), 1, bright_y, width, bright_y)
	var/bright_y2 = (bright_y + round(height / 2)) % height
	scanlines.DrawBox(rgb(175, 235, 255, 85), 1, bright_y2, width, bright_y2)
	return scanlines

/proc/animate_command_announcement_scanlines(list/overlay_images, list/scanline_icons, animation_tick)
	for(var/image/command_announcement/world_overlay as anything in overlay_images)
		var/image/command_announcement_scanline/scanline = world_overlay.scanline_overlay
		if(!scanline)
			continue
		scanline.icon = scanline_icons[(animation_tick % length(scanline_icons)) + 1]
		scanline.pixel_x = scanline.base_pixel_x + pick(-1, 0, 1)
		scanline.pixel_y = scanline.base_pixel_y + pick(-1, 0, 1)
		scanline.alpha = pick(170, 225, 255)

/proc/refresh_command_announcement_portrait(list/overlay_images, mob/living/speaker)
	if(!speaker || QDELETED(speaker))
		return
	var/icon/snapshot = build_command_announcement_icon(speaker)
	for(var/image/command_announcement/world_overlay as anything in overlay_images)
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

	if(!speaker || !length(text))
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

	var/atom/movable/screen/command_announcement_overlay/overlay = new
	overlay.announcement_title = title
	overlay.announcement_speaker = speaker.real_name || speaker.name || "未知人员"
	var/job_title = speaker.mind?.assigned_role?.title
	overlay.announcement_role = job_title ? lang_reverse_text(job_title) : "未知职务"
	if(red_text)
		overlay.announcement_title_color = "#ff5a5a"
		overlay.announcement_line_color = "#a33b45"
		overlay.announcement_body_color = "#ffd4d4"
		overlay.announcement_signature_color = "#ff9ca0"
		overlay.announcement_outline_color = "#180205"
	overlay.icon = build_command_announcement_icon(speaker)
	overlay.update_body("", "")
	overlay.alpha = 255

	var/list/scanline_icons = list(
		build_command_announcement_scanline_icon(0),
		build_command_announcement_scanline_icon(1),
		build_command_announcement_scanline_icon(2),
	)
	var/list/overlay_images = list()
	var/list/overlay_clients = list()
	for(var/client/recipient_client as anything in recipient_clients)
		if(!recipient_client.eye)
			continue
		var/list/stale_images = list()
		for(var/image/stale_image as anything in recipient_client.images)
			if(istype(stale_image, /image/command_announcement))
				stale_images += stale_image
		for(var/image/command_announcement/stale as anything in stale_images)
			recipient_client.images -= stale

		var/image/command_announcement/overlay_image = new
		overlay_image.icon = overlay.icon
		overlay_image.maptext = overlay.maptext
		overlay_image.maptext_x = overlay.maptext_x
		overlay_image.maptext_y = overlay.maptext_y
		overlay_image.maptext_width = overlay.maptext_width
		overlay_image.maptext_height = overlay.maptext_height
		overlay_image.layer = overlay.layer
		SET_PLANE_EXPLICIT(overlay_image, ABOVE_HUD_PLANE, recipient_client.eye)
		command_announcement_anchor_image(overlay_image, recipient_client)
		recipient_client.images += overlay_image

		var/image/command_announcement_scanline/scanline_image = new
		scanline_image.icon = scanline_icons[1]
		scanline_image.loc = recipient_client.eye
		scanline_image.pixel_x = overlay_image.pixel_x + COMMAND_ANNOUNCEMENT_PORTRAIT_LEFT + 2
		scanline_image.pixel_y = overlay_image.pixel_y + COMMAND_ANNOUNCEMENT_HEIGHT - COMMAND_ANNOUNCEMENT_PORTRAIT_TOP - COMMAND_ANNOUNCEMENT_PORTRAIT_HEIGHT + 2
		scanline_image.base_pixel_x = scanline_image.pixel_x
		scanline_image.base_pixel_y = scanline_image.pixel_y
		SET_PLANE_EXPLICIT(scanline_image, ABOVE_HUD_PLANE, recipient_client.eye)
		recipient_client.images += scanline_image
		overlay_image.scanline_overlay = scanline_image

		overlay_images += overlay_image
		overlay_clients += recipient_client
	if(!length(overlay_images))
		qdel(overlay)
		return

	var/total_chars = length_char(display_text)
	var/full_signature = "— [overlay.announcement_speaker]，[overlay.announcement_role]"
	var/signature_chars = length_char(full_signature)
	var/reveal_chars_total = total_chars + signature_chars
	var/reveal_steps = clamp(ceil(reveal_chars_total / 3), 4, 24)
	var/animation_tick = 0
	for(var/step in 1 to reveal_steps)
		if(QDELETED(overlay))
			return
		var/revealed_total = ceil(reveal_chars_total * step / reveal_steps)
		var/body_shown = min(total_chars, revealed_total)
		var/signature_shown = max(0, revealed_total - total_chars)
		overlay.update_body(copytext_char(display_text, 1, body_shown + 1), copytext_char(full_signature, 1, signature_shown + 1))
		for(var/image/overlay_image in overlay_images)
			overlay_image.maptext = overlay.maptext
		animation_tick++
		animate_command_announcement_scanlines(overlay_images, scanline_icons, animation_tick)
		if(animation_tick % 2 == 0)
			refresh_command_announcement_portrait(overlay_images, speaker)
		sleep(1)
	if(QDELETED(overlay))
		return
	overlay.update_body(display_text, full_signature)
	for(var/image/overlay_image in overlay_images)
		overlay_image.maptext = overlay.maptext
	refresh_command_announcement_portrait(overlay_images, speaker)

	// Hold the complete text for long enough to read after the left-to-right reveal.
	var/read_ticks = clamp(round(total_chars * 0.12), 7 SECONDS, 16 SECONDS)
	for(var/tick in 1 to read_ticks)
		if(QDELETED(overlay))
			return
		animation_tick++
		animate_command_announcement_scanlines(overlay_images, scanline_icons, animation_tick)
		if(animation_tick % 2 == 0)
			refresh_command_announcement_portrait(overlay_images, speaker)
		sleep(1)
	if(QDELETED(overlay))
		return
	for(var/client/overlay_client in overlay_clients)
		for(var/image/command_announcement/overlay_image as anything in overlay_images)
			overlay_client.images -= overlay_image
			if(overlay_image.scanline_overlay)
				overlay_client.images -= overlay_image.scanline_overlay
	for(var/image/command_announcement/overlay_image as anything in overlay_images)
		if(overlay_image.scanline_overlay)
			qdel(overlay_image.scanline_overlay)
		qdel(overlay_image)
	qdel(overlay)

/// Returns the command team of the given player, if they belong to an ERT or nuclear operative squad.
/proc/get_command_announcement_team_for_mob(mob/user)
	if(!user?.mind)
		return null
	for(var/datum/antagonist/antag_datum as anything in user.mind.antag_datums)
		if(istype(antag_datum, /datum/antagonist/ert))
			var/datum/antagonist/ert/ert_datum = antag_datum
			if(ert_datum.ert_team)
				return ert_datum.ert_team
		if(istype(antag_datum, /datum/antagonist/nukeop))
			var/datum/antagonist/nukeop/nuke_datum = antag_datum
			if(nuke_datum.nuke_team)
				return nuke_datum.nuke_team
	return null

/// Equips an ERT member or nuclear operative leader with a squad communicator.
/proc/give_squad_communicator(mob/living/carbon/human/recipient, communicator_type = /obj/item/ert_squad_communicator)
	if(!istype(recipient) || !get_command_announcement_team_for_mob(recipient))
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
	COOLDOWN_DECLARE(squad_announcement_cooldown)

/obj/item/ert_squad_communicator/examine(mob/user)
	. = ..()
	. += span_notice("点击可向所属小队发送带全息投影的公告。")

/obj/item/ert_squad_communicator/attack_self(mob/user, modifiers)
	var/datum/team/team = get_command_announcement_team_for_mob(user)
	if(!team)
		to_chat(user, span_warning("只有所属小队的成员才能使用这个通话器。"))
		return
	if(!COOLDOWN_FINISHED(src, squad_announcement_cooldown))
		var/time_left = DisplayTimeText(COOLDOWN_TIMELEFT(src, squad_announcement_cooldown), 1)
		to_chat(user, span_warning("通话器正在冷却，[time_left] 后才能再次使用。"))
		return

	var/message = tgui_input_text(user, "输入要发送给所属小队的公告。", name, max_length = MAX_MESSAGE_LEN)
	if(!message)
		return
	var/list/message_data = user.treat_message(message)
	message = html_decode(message_data["message"])
	if(!length(message))
		return

	var/list/mob/recipients = list()
	for(var/datum/mind/member as anything in team.members)
		if(!member?.current?.client)
			continue
		recipients |= member.current
	if(!length(recipients))
		to_chat(user, span_warning("当前没有可以接收公告的小队成员。"))
		return

	COOLDOWN_START(src, squad_announcement_cooldown, 30 SECONDS)
	minor_announce(message, "[announcement_title]公告", players = recipients, tts_speaker = user.voice, color_override = (red_text ? "red" : null))
	show_command_announcement_overlay(recipients, user, message, announcement_title, red_text)
	user.log_talk(message, LOG_SAY, tag="squad announcement")
	message_admins("[ADMIN_LOOKUPFLW(user)] has made a [announcement_title] announcement.")

/obj/item/ert_squad_communicator/nuclear
	name = "核特工队长通话器"
	desc = "配发给核特工队长的红色加密通话器。点击可向所属核特工小队发送带红色全息投影的公告。"
	announcement_title = "核特工小队"
	red_text = TRUE

#undef COMMAND_ANNOUNCEMENT_WIDTH
#undef COMMAND_ANNOUNCEMENT_HEIGHT
#undef COMMAND_ANNOUNCEMENT_PORTRAIT_LEFT
#undef COMMAND_ANNOUNCEMENT_PORTRAIT_TOP
#undef COMMAND_ANNOUNCEMENT_PORTRAIT_WIDTH
#undef COMMAND_ANNOUNCEMENT_PORTRAIT_HEIGHT
#undef COMMAND_ANNOUNCEMENT_TEXT_X
#undef COMMAND_ANNOUNCEMENT_TEXT_TOP
#undef COMMAND_ANNOUNCEMENT_TEXT_WIDTH
#undef COMMAND_ANNOUNCEMENT_MAX_LENGTH
#undef COMMAND_ANNOUNCEMENT_EDGE_MARGIN
#undef COMMAND_ANNOUNCEMENT_FONT
