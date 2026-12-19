// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
/datum/action/cooldown/spell/pointed/cleave
	name = "Cleave"
	desc = "Causes severe bleeding on a target and several targets around them."
	background_icon_state = "bg_heretic"
	overlay_icon_state = "bg_heretic_border"
	button_icon = 'icons/mob/actions/actions_ecult.dmi'
	button_icon_state = "cleave"
	ranged_mousepointer = 'icons/effects/mouse_pointers/throw_target.dmi'

	school = SCHOOL_FORBIDDEN
	cooldown_time = 45 SECONDS

	invocation = "CL'VE!"
	invocation_type = INVOCATION_WHISPER
	spell_requirements = NONE

	cast_range = 4

	/// The radius of the cleave effect
	var/cleave_radius = 1
	/// What type of wound we apply
	var/wound_type = /datum/wound/slash/flesh/critical/cleave

/datum/action/cooldown/spell/pointed/cleave/is_valid_target(atom/cast_on)
	return ..() && ishuman(cast_on)

/datum/action/cooldown/spell/pointed/cleave/cast(mob/living/carbon/human/cast_on)
	. = ..()
	var/list/mob/living/carbon/human/victims = list()
#ifdef DMRUN
	var/pixel_mode = dmrun_cell_movement_enabled()
	for(var/mob/living/carbon/human/victim in range(cleave_radius, cast_on))
		if(pixel_mode && dmrun_pixel_dist_tiles(cast_on, victim) > cleave_radius + 0.4)
			continue
		victims += victim
	if(pixel_mode && cast_on.z)
		var/cleave_pad = ceil(cleave_radius + 1)
		var/ov_min_tx = cast_on.x - cleave_pad
		var/ov_min_ty = cast_on.y - cleave_pad
		var/ov_max_tx = cast_on.x + cleave_pad
		var/ov_max_ty = cast_on.y + cleave_pad
		if(dmrun_is_oversized_transform(cast_on))
			var/list/cbox = dmrun_visual_box(cast_on)
			if(cbox)
				var/cleave_px = (cleave_radius + 0.5) * ICON_SIZE_ALL
				ov_min_tx = min(ov_min_tx, floor((cbox[1] - cleave_px + 16) / ICON_SIZE_X) + 1)
				ov_min_ty = min(ov_min_ty, floor((cbox[2] - cleave_px + 16) / ICON_SIZE_Y) + 1)
				ov_max_tx = max(ov_max_tx, floor((cbox[3] + cleave_px + 16) / ICON_SIZE_X) + 1)
				ov_max_ty = max(ov_max_ty, floor((cbox[4] + cleave_px + 16) / ICON_SIZE_Y) + 1)
		var/list/atom/movable/oversized = dmrun_get_oversized_atoms(cast_on.z, ov_min_tx, ov_min_ty, ov_max_tx, ov_max_ty, 0)
		if(length(oversized))
			for(var/atom/movable/big_atom as anything in oversized)
				if(!ishuman(big_atom) || QDELETED(big_atom) || !isturf(big_atom.loc) || big_atom.z != cast_on.z || (big_atom in victims))
					continue
				if(dmrun_pixel_dist_tiles(cast_on, big_atom) <= cleave_radius + 0.4)
					victims += big_atom
#else
	for(var/mob/living/carbon/human/victim in range(cleave_radius, cast_on))
		victims += victim
#endif
	for(var/mob/living/carbon/human/victim as anything in victims)
		if(victim == owner || IS_HERETIC_OR_MONSTER(victim))
			continue
		if(victim.can_block_magic(antimagic_flags))
			victim.visible_message(
				span_danger(LANG("datum.35940b451c73969b", list(victim))),
				span_danger(LANG("datum.69dd3ba26bca270e", null))
			)
			continue

		if(!CAN_HAVE_BLOOD(victim))
			continue

		victim.visible_message(
			span_danger(LANG("datum.45a570a0847b7f73", list(victim, victim.p_their()))),
			span_danger(LANG("datum.cefd7c559d9568d1", null))
		)

		var/obj/item/bodypart/bodypart = pick(victim.get_bodyparts())
		var/datum/wound/slash/flesh/crit_wound = new wound_type()
		crit_wound.apply_wound(bodypart)
		victim.apply_damage(20, BURN, wound_bonus = CANT_WOUND)

		new /obj/effect/temp_visual/cleave(get_turf(victim))

	return TRUE

/datum/action/cooldown/spell/pointed/cleave/long
	name = "Lesser Cleave"
	cooldown_time = 60 SECONDS
	wound_type = /datum/wound/slash/flesh/severe

/obj/effect/temp_visual/cleave
	icon = 'icons/effects/eldritch.dmi'
	icon_state = "cleave"
	duration = 6
