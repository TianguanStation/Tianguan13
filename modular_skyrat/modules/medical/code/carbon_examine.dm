// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
/mob/living/carbon/examine_more(mob/user)
	. = ..()
	var/t_His = p_Their()
	var/t_He = p_They()
	var/t_Has = p_have()

	var/any_bodypart_damage = FALSE
	for(var/X in bodyparts)
		var/obj/item/bodypart/LB = X
		if(LB.bodypart_flags & BODYPART_PSEUDOPART)
			continue
		var/limb_max_damage = LB.max_damage
		var/limb_label = (GLOB.i18n_server_locale == DEFAULT_UI_LOCALE) ? LB.name : LB.lang_localize_name_for_display(LB.name)
		// ZH EDIT CHANGE START - I18N - localize brute and burn state phrases separately before joining
		var/brute_part = ""
		var/burn_part = ""
		var/brutedamage = round(LB.brute_dam/limb_max_damage*100)
		var/burndamage = round(LB.burn_dam/limb_max_damage*100)
		switch(brutedamage)
			if(20 to 50)
				brute_part = LB.light_brute_msg
			if(51 to 75)
				brute_part = LB.medium_brute_msg
			if(76 to 100)
				brute_part = LB.heavy_brute_msg

		switch(burndamage)
			if(20 to 50)
				burn_part = LB.light_burn_msg
			if(51 to 75)
				burn_part = LB.medium_burn_msg
			if(76 to 100)
				burn_part = LB.heavy_burn_msg

		var/status = ""
		if(GLOB.i18n_server_locale != DEFAULT_UI_LOCALE)
			if(brute_part && burn_part)
				status = "[lang_localize_arg(brute_part)]，[lang_localize_arg(burn_part)]"
			else if(brute_part)
				status = lang_localize_arg(brute_part)
			else if(burn_part)
				status = lang_localize_arg(burn_part)
		else
			status = brute_part
			if(burn_part && status)
				status += LANG("mob.4cbed25e0ca56ee1", null)
			status += burn_part

		if(status)
			any_bodypart_damage = TRUE
			. += LANG("mob.32521617c00eaeb8", list(t_His, limb_label, status))

		for(var/thing in LB.wounds)
			any_bodypart_damage = TRUE
			var/datum/wound/W = thing
			switch(W.severity)
				if(WOUND_SEVERITY_TRIVIAL)
					. += LANG("mob.d2ac56ce9f718713", list(t_His, limb_label, W.a_or_from, W.get_topic_name(user)))
				if(WOUND_SEVERITY_MODERATE)
					. += LANG("mob.faf36cc6996a55b7", list(t_His, limb_label, W.a_or_from, W.get_topic_name(user)))
				if(WOUND_SEVERITY_SEVERE)
					. += LANG("mob.a29cd597781e7d83", list(t_His, limb_label, W.a_or_from, W.get_topic_name(user)))
				if(WOUND_SEVERITY_CRITICAL)
					. += LANG("mob.b2137071f44b1a3e", list(t_His, limb_label, W.a_or_from, W.get_topic_name(user)))
		var/obj/item/stack/medical/wrap/current_gauze = LAZYACCESS(LB.applied_items, LIMB_ITEM_GAUZE)
		if(current_gauze)
			var/gauze_verb = current_gauze.is_splinting(LB) ? "splinted" : "bandaged"
			. += LANG("mob.7524be229bcc12d5", list(t_His, limb_label, gauze_verb, REF(current_gauze), current_gauze.name))
		// ZH EDIT CHANGE END

	if(!any_bodypart_damage)
		. += LANG("mob.d4aac760936343fe", list(t_He, t_Has))

	var/list/visible_scars
	if(all_scars)
		for(var/i in all_scars)
			var/datum/scar/S = i
			if(S.is_visible(user))
				LAZYADD(visible_scars, S)

	if(!visible_scars)
		. += LANG("mob.cded1d50dfff74ac", list(t_He, t_Has))

	return .
