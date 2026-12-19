// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
/obj/machinery/botpad
	name = "Bot pad"
	desc = "A lighter version of the orbital mech pad modified to launch bots. Requires linking to a remote to function."
	icon = 'icons/obj/machines/telepad.dmi'
	icon_state = "botpad"
	base_icon_state = "botpad"
	circuit = /obj/item/circuitboard/machine/botpad
	// ID of the console, used for linking up
	var/id = "botlauncher"
	var/obj/item/botpad_remote/connected_remote
	var/datum/weakref/launched_bot // we need this to recall the bot

/obj/machinery/botpad/Destroy()
	if(connected_remote)
		connected_remote.connected_botpad = null
		connected_remote = null
	launched_bot = null
	return ..()

/obj/machinery/botpad/update_icon_state()
	. = ..()
	icon_state = panel_open ? "[base_icon_state]-open" : base_icon_state

/obj/machinery/botpad/screwdriver_act(mob/user, obj/item/tool)
	return default_deconstruction_screwdriver(user, tool)

/obj/machinery/botpad/crowbar_act(mob/user, obj/item/tool)
	return default_deconstruction_crowbar(user, tool)

/obj/machinery/botpad/multitool_act(mob/living/user, obj/item/multitool/tool)
	if(!panel_open)
		return NONE
	var/obj/item/multitool/multitool = tool
	multitool.set_buffer(src)
	balloon_alert(user, LANG("obj.84afb909aab2db8b", null))
	return ITEM_INTERACT_SUCCESS

// Checks the turf for a bot and launches it if it's the only mob on the pad.
/obj/machinery/botpad/proc/launch(mob/living/user)
	var/turf/reverse_turf = get_turf(user)
	var/turf/pad_turf = get_turf(src)
	var/atom/movable/possible_bot
#ifdef DMRUN
	var/list/mob_candidates
	if(dmrun_cell_movement_enabled() && isturf(pad_turf))
		mob_candidates = list()
		var/px = dmrun_pixel_x(src)
		var/py = dmrun_pixel_y(src)
		var/list/pad_box = list(px - 12, py - 12, px + 12, py + 12)
		var/list/scan_turfs = block(
			max(1, pad_turf.x - 1), max(1, pad_turf.y - 1), pad_turf.z,
			min(world.maxx, pad_turf.x + 1), min(world.maxy, pad_turf.y + 1), pad_turf.z,
		)
		for(var/turf/T as anything in scan_turfs)
			for(var/mob/living/L in T.contents)
				if(T == pad_turf)
					if(dmrun_boxes_overlap(pad_box, dmrun_nav_box(L)))
						mob_candidates += L
				else if(dmrun_boxes_overlap(pad_box, dmrun_nav_box(L)) && dmrun_turf_adj_clear(pad_turf, T, L, L))
					mob_candidates += L
	else
		mob_candidates = pad_turf.contents
	for(var/mob/living/robot in mob_candidates)
#else
	for(var/mob/living/robot in pad_turf)
#endif
		if(!isbot(robot))
			user.balloon_alert(user, LANG("obj.5f208fb88c767ab5", null))
			return
		if(!isnull(possible_bot))
			user.balloon_alert(user, LANG("obj.e7f897503f58b73a", null))
			return
		possible_bot = robot  // We don't change the launched_bot var here because we are not sure if there is another bot on the pad.

	if(!use_energy(active_power_usage, force = FALSE))
		balloon_alert(user, LANG("obj.204cf586a1a03b27", null))
		return
#ifdef DMRUN
	if(possible_bot && possible_bot.loc != pad_turf)
		possible_bot.forceMove(pad_turf)
#endif
	launched_bot = WEAKREF(possible_bot)
	podspawn(list(
		"target" = pad_turf,
		"path" = /obj/structure/closet/supplypod/transport/botpod,
		"style" = /datum/pod_style/seethrough,
		"reverse_dropoff_coords" = list(reverse_turf.x, reverse_turf.y, reverse_turf.z)
	))

/obj/machinery/botpad/proc/recall(mob/living/user)
	var/atom/our_bot = launched_bot?.resolve()
	if(isnull(our_bot))
		user.balloon_alert(user, LANG("obj.81676f692409932d", null))
		return
	user.balloon_alert(user, LANG("obj.342d35a147ad8e72", null))
	var/mob/living/basic/bot/basic_bot = our_bot
	basic_bot.summon_bot(src)

/obj/structure/closet/supplypod/transport/botpod
	reverse_option_list = list("Mobs"=TRUE,"Objects"=FALSE,"Anchored"=FALSE,"Underfloor"=FALSE,"Wallmounted"=FALSE,"Floors"=FALSE,"Walls"=FALSE,"Mecha"=FALSE)
	leavingSound = 'sound/vehicles/rocketlaunch.ogg'
