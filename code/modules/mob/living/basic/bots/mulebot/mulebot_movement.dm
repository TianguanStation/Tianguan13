// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
#ifdef DMRUN
/mob/living/basic/bot/mulebot
	/// Weakrefs of lying humans currently overlapping our chassis so pixel-step roadkill fires once per pass.
	var/tmp/list/dmrun_runover_refs
#endif

/mob/living/basic/bot/mulebot/MobBump(mob/bumped_mob) // called when the bot bumps into a mob
	if(mind || !isliving(bumped_mob)) //if there's a sentience controlling the bot, they aren't allowed to harm folks.
		return ..()
	var/mob/living/bumped_living = bumped_mob
	if(wires.is_cut(WIRE_AVOIDANCE)) // usually just bumps, but if the avoidance wire is cut, knocks them over.
		if(iscyborg(bumped_living))
			visible_message(span_danger(LANG("mob.483fdb419a8a55a1", list(src, bumped_living))))
		else if(bumped_living.Knockdown(8 SECONDS))
			log_combat(src, bumped_living, "knocked down")
			visible_message(span_danger(LANG("mob.7a852f12993f9f44", list(src, bumped_living))))
	return ..()

/mob/living/basic/bot/mulebot/on_bot_movement(atom/movable/source, atom/oldloc, dir, forced)
	cell?.use(cell_move_power_usage)
	set_cell_hud()

	if(isnull(buckled) && isnull(pulledby) && isnull(throwing) && has_gravity())
#ifdef DMRUN
		if(dmrun_cell_movement_enabled())
			RegisterSignal(src, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_on_pixel_step_roadkill), override = TRUE)
			dmrun_check_pixel_roadkill()
		else
			for(var/mob/living/carbon/human/future_pancake in loc)
				if(future_pancake.body_position == LYING_DOWN)
					run_over(future_pancake)
#else
		for(var/mob/living/carbon/human/future_pancake in loc)
			if(future_pancake.body_position == LYING_DOWN)
				run_over(future_pancake)
#endif

	return ..()

#ifdef DMRUN
/mob/living/basic/bot/mulebot/proc/dmrun_on_pixel_step_roadkill(datum/source, old_step_x, old_step_y, new_step_x, new_step_y)
	SIGNAL_HANDLER
	dmrun_check_pixel_roadkill()

/mob/living/basic/bot/mulebot/proc/dmrun_check_pixel_roadkill()
	if(!dmrun_cell_movement_enabled() || QDELETED(src) || !isturf(loc))
		dmrun_runover_refs = null
		return
	if(!isnull(buckled) || !isnull(pulledby) || !isnull(throwing) || !has_gravity())
		dmrun_runover_refs = null
		return
	var/list/mule_box = dmrun_pixel_box(src)
	if(!mule_box)
		dmrun_runover_refs = null
		return
	if(length(dmrun_runover_refs))
		var/list/stale_keys
		for(var/key in dmrun_runover_refs)
			var/datum/weakref/wr = dmrun_runover_refs[key]
			var/mob/living/carbon/human/prev = wr?.resolve()
			if(!prev || QDELETED(prev) || !isturf(prev.loc) || prev.z != z || prev.body_position != LYING_DOWN || !dmrun_boxes_overlap(mule_box, dmrun_body_box(prev)))
				LAZYADD(stale_keys, key)
		if(stale_keys)
			dmrun_runover_refs -= stale_keys
			if(!length(dmrun_runover_refs))
				dmrun_runover_refs = null
	var/turf/origin = loc
	var/min_tx = clamp(floor((mule_box[1] + 8) / ICON_SIZE_X) + 1, max(1, origin.x - 1), min(world.maxx, origin.x + 1))
	var/min_ty = clamp(floor((mule_box[2] + 8) / ICON_SIZE_Y) + 1, max(1, origin.y - 1), min(world.maxy, origin.y + 1))
	var/max_tx = clamp(floor((mule_box[3] + 24) / ICON_SIZE_X) + 1, max(1, origin.x - 1), min(world.maxx, origin.x + 1))
	var/max_ty = clamp(floor((mule_box[4] + 24) / ICON_SIZE_Y) + 1, max(1, origin.y - 1), min(world.maxy, origin.y + 1))
	var/list/scan_turfs = (min_tx == max_tx && min_ty == max_ty) ? list(locate(min_tx, min_ty, origin.z)) : block(min_tx, min_ty, origin.z, max_tx, max_ty, origin.z)
	for(var/turf/T as anything in scan_turfs)
		if(!T)
			continue
		for(var/mob/living/carbon/human/future_pancake in T.contents)
			if(QDELETED(future_pancake) || future_pancake.body_position != LYING_DOWN)
				continue
			var/key = REF(future_pancake)
			if(LAZYACCESS(dmrun_runover_refs, key))
				continue
			if(!dmrun_boxes_overlap(mule_box, dmrun_body_box(future_pancake)))
				continue
			LAZYSET(dmrun_runover_refs, key, WEAKREF(future_pancake))
			run_over(future_pancake)
			if(QDELETED(src) || loc != origin)
				return
#endif

///Checks if the bot is on or if it has charge
/mob/living/basic/bot/mulebot/proc/on_pre_move()
	SIGNAL_HANDLER

	if(!(bot_mode_flags & BOT_MODE_ON))
		return COMPONENT_MOB_BOT_BLOCK_PRE_STEP

	if((cell && (cell.charge < cell_move_power_usage)) || !has_power())
		turn_off()
		return COMPONENT_MOB_BOT_BLOCK_PRE_STEP

// when mulebot is in the same loc
/mob/living/basic/bot/mulebot/proc/run_over(mob/living/carbon/human/crushed)
	if (!(bot_access_flags & BOT_COVER_EMAGGED) && !wires.is_cut(WIRE_AVOIDANCE))
		if (!has_status_effect(/datum/status_effect/careful_driving))
			crushed.visible_message(span_notice(LANG("mob.8fa70cd998d1e549", list(src, crushed))))
		apply_status_effect(/datum/status_effect/careful_driving)
		return // Player mules must be emagged before they can trample

	log_combat(src, crushed, "run over", addition = "(DAMTYPE: [uppertext(BRUTE)])")
	crushed.visible_message(
		span_danger(LANG("mob.bb65eec42eebe72b", list(src, crushed))),
		span_userdanger(LANG("mob.8300e9d1ec69d67c", list(src))),
	)

	playsound(src, 'sound/effects/splat.ogg', 50, TRUE)

	var/damage = rand(5, 15)
	var/static/list/zone_damages = list(
		BODY_ZONE_HEAD = 2,
		BODY_ZONE_CHEST = 2,
		BODY_ZONE_L_LEG = 0.5,
		BODY_ZONE_R_LEG = 0.5,
		BODY_ZONE_L_ARM = 0.5,
		BODY_ZONE_R_ARM = 0.5,
	)
	for(var/body_zone in zone_damages)
		crushed.apply_damage(zone_damages[body_zone] * damage, BRUTE, body_zone, run_armor_check(body_zone, MELEE))

	add_mob_blood(crushed)

	var/turf/below_us = get_turf(src)
	below_us.add_mob_blood(crushed)

	AddComponent(/datum/component/blood_walk, \
		blood_type = /obj/effect/decal/cleanable/blood/tracks, \
		target_dir_change = TRUE, \
		transfer_blood_dna = TRUE, \
		max_blood = 4)
