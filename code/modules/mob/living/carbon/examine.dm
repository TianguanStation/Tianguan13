// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
/// Adds a newline to the examine list if the above entry is not empty and it is not the first element in the list
#define ADD_NEWLINE_IF_NECESSARY(list) if(length(list) > 0 && list[length(list)]) { list += "" }

/mob/living/carbon/human/get_examine_icon(mob/user)
	return null

/mob/living/carbon/examine(mob/user)
	if(HAS_TRAIT(src, TRAIT_UNKNOWN_APPEARANCE) && !isobserver(user))
		return list(span_warning("You're struggling to make out any details..."))
	// BUBBER EDIT ADDITION BEGIN
	if (HAS_TRAIT(user, TRAIT_PARANOIAS_EYE))
		return list(span_hypnophrase("THE LIGHT BLINDS YOU."))
	// BUBBER EDIT ADDITION END

	var/t_He = p_They()
	var/t_His = p_Their()
	var/t_his = p_their()
	var/t_him = p_them()
	var/t_has = p_have()
	var/t_is = p_are()

	. = list()
	. += get_clothing_examine_info(user)
	// give us some space between clothing examine and the rest
	ADD_NEWLINE_IF_NECESSARY(.)

	var/appears_dead = FALSE
	var/just_sleeping = FALSE

	if(IS_DEAD_OR_FAKING(src))
		appears_dead = TRUE

		var/obj/item/clothing/glasses/shades = get_item_by_slot(ITEM_SLOT_EYES)
		var/are_we_in_weekend_at_bernies = shades?.tint && buckled && istype(buckled, /obj/vehicle/ridden/wheelchair)

		if(isliving(user) && (HAS_MIND_TRAIT(user, TRAIT_NAIVE) || are_we_in_weekend_at_bernies))
			just_sleeping = TRUE

		if(!just_sleeping)
			// since this is relatively important and giving it space makes it easier to read
			ADD_NEWLINE_IF_NECESSARY(.)
			if(HAS_TRAIT(src, TRAIT_SUICIDED))
				. += span_warning(LANG("mob.8ebd1be201e71028", list(t_He, p_s())))

			. += generate_death_examine_text()

	//Status effects
	var/list/status_examines = get_status_effect_examinations(user)
	if (length(status_examines))
		. += status_examines

	// SPLURT EDIT START: - Sizecode
	var/list/size_examines = get_size_examine_info(user)
	if (length(size_examines))
		. += size_examines
	// SPLURT EDIT END

	if(get_bodypart(BODY_ZONE_HEAD) && !get_organ_by_type(/obj/item/organ/brain))
		. += span_deadsay(LANG("mob.37e04bfc0c53bf46", list(t_his)))

	var/list/disabled = list()
	for(var/obj/item/bodypart/body_part as anything in get_bodyparts())
		if(body_part.bodypart_disabled)
			disabled += body_part

		var/treatment_distance = isliving(user) && get_dist(src, user) <= CARBON_EXAMINE_EMBEDDING_MAX_DIST
		for(var/obj/item/embedded as anything in body_part.embedded_objects)
			if(embedded.get_embed().stealthy_embed)
				continue
			var/harmless = embedded.get_embed().is_harmless()
			// ZH EDIT CHANGE START - I18N: localize embedded/stuck-to examine lines with localized item name & body zone without feeding HTML tags into lang_localize_arg
			var/embed_text
			if(GLOB.i18n_server_locale == DEFAULT_UI_LOCALE)
				var/stuck_wordage = harmless ? "stuck to" : "embedded in"
				var/embed_line = "\a [embedded]"
				if (treatment_distance)
					embed_line = "<a href='byond://?src=[REF(src)];embedded_object=[REF(embedded)];embedded_limb=[REF(body_part)]'>\a [embedded]</a>"
				embed_text = "[t_He] [t_has] [icon2html(embedded, user)] [embed_line] [stuck_wordage] [t_his] [body_part.plaintext_zone]!"
			else
				var/embed_label = embedded.lang_localize_name_for_display(embedded.name)
				var/embed_line = embed_label
				if (treatment_distance)
					embed_line = "<a href='byond://?src=[REF(src)];embedded_object=[REF(embedded)];embedded_limb=[REF(body_part)]'>[embed_label]</a>"
				var/embed_prefix = LANG(harmless ? "manual.w4_examine_stuck_prefix" : "manual.w4_examine_embedded_prefix", list(t_He, lang_zone(body_part.plaintext_zone)))
				embed_text = "[embed_prefix][icon2html(embedded, user)] [embed_line][LANG("manual.w4_examine_excl", null)]"
			// ZH EDIT CHANGE END
			if (harmless)
				. += span_italics(span_notice(embed_text))
			else
				. += span_boldwarning(embed_text)

		var/obj/item/tourniquet/current_tourniquet = LAZYACCESS(body_part.applied_items, LIMB_ITEM_TOURNIQUET)
		if(current_tourniquet)
			// ZH EDIT CHANGE START - I18N: localize tourniquet examine line with localized item & zone
			var/tourniquet_msg
			if(GLOB.i18n_server_locale == DEFAULT_UI_LOCALE)
				var/tourniquet_href = "\a [current_tourniquet]"
				if(treatment_distance)
					tourniquet_href = "<a href='byond://?src=[REF(src)];remove_tourniquet=[REF(body_part)]'>[tourniquet_href]</a>"
				tourniquet_msg = "[t_He] [t_has] [icon2html(current_tourniquet, user)] [tourniquet_href] tightly secured around [t_his] [body_part.body_zone == BODY_ZONE_HEAD ? "neck" : body_part.plaintext_zone]."
			else
				var/tq_label = current_tourniquet.lang_localize_name_for_display(current_tourniquet.name)
				var/tourniquet_href = tq_label
				if(treatment_distance)
					tourniquet_href = "<a href='byond://?src=[REF(src)];remove_tourniquet=[REF(body_part)]'>[tq_label]</a>"
				var/tq_prefix = (body_part.body_zone == BODY_ZONE_HEAD) \
					? LANG("manual.w4_examine_tourniquet_neck_prefix", list(t_He)) \
					: LANG("manual.w4_examine_tourniquet_prefix", list(t_He, lang_zone(body_part.plaintext_zone)))
				tourniquet_msg = "[tq_prefix][icon2html(current_tourniquet, user)] [tourniquet_href][LANG("manual.w4_scan_period", null)]"
			// ZH EDIT CHANGE END
			if(body_part.body_zone == BODY_ZONE_HEAD)
				. += span_boldwarning(tourniquet_msg)
			else
				. += span_notice(tourniquet_msg)

		for(var/datum/wound/iter_wound as anything in body_part.wounds)
			if(isnull(iter_wound.examine_desc))
				continue
			. += span_danger(iter_wound.get_examine_description(user))

		var/surgery_examine = body_part.get_surgery_examine()
		if(surgery_examine)
			. += surgery_examine


	for(var/obj/item/bodypart/body_part as anything in disabled)
		var/damage_text
		if(HAS_TRAIT(body_part, TRAIT_DISABLED_BY_WOUND))
			continue // skip if it's disabled by a wound (cuz we'll be able to see the bone sticking out!)
		if(body_part.get_damage() < body_part.max_damage) //we don't care if it's stamcritted
			damage_text = "limp and lifeless"
		else
			damage_text = (body_part.brute_dam >= body_part.burn_dam) ? body_part.heavy_brute_msg : body_part.heavy_burn_msg
		. += span_boldwarning(LANG("mob.3a6ab5948095f8be", list(capitalize(t_his), body_part.plaintext_zone, damage_text)))

	//stores missing limbs
	var/l_limbs_missing = 0
	var/r_limbs_missing = 0
	for(var/missing_limb in get_missing_limbs())
		if(missing_limb == BODY_ZONE_HEAD)
			. += span_deadsay(LANG("mob.ff5e16b5bd6dcba1", list(t_His, parse_zone(missing_limb))))
			continue
		if(missing_limb == BODY_ZONE_L_ARM || missing_limb == BODY_ZONE_L_LEG)
			l_limbs_missing++
		else if(missing_limb == BODY_ZONE_R_ARM || missing_limb == BODY_ZONE_R_LEG)
			r_limbs_missing++

		. += span_boldwarning(LANG("mob.7fb1cb669d3ff6eb", list(capitalize(t_his), parse_zone(missing_limb))))

	if(l_limbs_missing >= 2 && r_limbs_missing == 0)
		. += span_tinydanger(LANG("mob.2fc5c3ffa3747194", list(t_He, p_s())))
	else if(l_limbs_missing == 0 && r_limbs_missing >= 2)
		. += span_tinydanger(LANG("mob.3fa55ef1ce8082b8", list(t_He, p_s())))
	else if(l_limbs_missing >= 2 && r_limbs_missing >= 2)
		. += span_tinydanger(LANG("mob.7b71d6124ecead56", list(t_He, p_do())))

	if(!(user == src && has_status_effect(/datum/status_effect/grouped/screwy_hud/fake_healthy))) //fake healthy
		var/temp
		if(user == src && has_status_effect(/datum/status_effect/grouped/screwy_hud/fake_crit))//fake damage
			temp = 50
		else
			temp = get_brute_loss()
		var/list/damage_desc = get_majority_bodypart_damage_desc()
		if(temp)
			if(temp < 25)
				. += span_danger(LANG("mob.b5ed0f3021875b0c", list(t_He, t_has, damage_desc[BRUTE])))
			else if(temp < 50)
				. += span_danger(LANG("mob.1ba5fe30c4225fd2", list(t_He, t_has, damage_desc[BRUTE])))
			else
				. += span_bolddanger(LANG("mob.499c2b119bd6b2dc", list(t_He, t_has, damage_desc[BRUTE])))

		temp = get_fire_loss()
		if(temp)
			if(temp < 25)
				. += span_danger(LANG("mob.b5ed0f3021875b0c", list(t_He, t_has, damage_desc[BURN])))
			else if (temp < 50)
				. += span_danger(LANG("mob.1ba5fe30c4225fd2", list(t_He, t_has, damage_desc[BURN])))
			else
				. += span_bolddanger(LANG("mob.499c2b119bd6b2dc", list(t_He, t_has, damage_desc[BURN])))

	if(pulledby?.grab_state)
		. += span_warning(LANG("mob.268cc937ef725ee6", list(t_He, t_is, pulledby)))

	if(nutrition < NUTRITION_LEVEL_STARVING - 50)
		. += span_warning(LANG("mob.aa467093ae982b91", list(t_He, t_is)))
	else if(nutrition >= NUTRITION_LEVEL_FAT)
		if(user.nutrition < NUTRITION_LEVEL_STARVING - 50)
			. += span_hypnophrase(LANG("mob.62d773746a4addb6", list(t_He, t_is)))
		else
			. += LANG("mob.002771a97ef81f70", list(t_He, t_is))

	if(water_level < THIRST_LEVEL_PARCHED - 50) // SPLURT ADDITION - THIRST
		. += LANG("mob.09145bfffada76fa", list(t_He, t_is)) // SPLURT ADDITION - THIRST

	switch(disgust)
		if(DISGUST_LEVEL_GROSS to DISGUST_LEVEL_VERYGROSS)
			. += LANG("mob.0644e3b96a2003ef", list(t_He, p_s()))
		if(DISGUST_LEVEL_VERYGROSS to DISGUST_LEVEL_DISGUSTED)
			. += LANG("mob.65e4e21d0851c356", list(t_He, p_s()))
		if(DISGUST_LEVEL_DISGUSTED to INFINITY)
			. += LANG("mob.dde353dfbfba4b79", list(t_He, p_s()))

	var/apparent_blood_volume = CAN_HAVE_BLOOD(src) ? get_blood_volume(apply_modifiers = TRUE) : BLOOD_VOLUME_NORMAL
	if(HAS_TRAIT(src, TRAIT_USES_SKINTONES) && ishuman(src))
		var/mob/living/carbon/human/husrc = src // gross istypesrc but easier than refactoring even further for now
		if(husrc.skin_tone == "albino")
			apparent_blood_volume -= (BLOOD_VOLUME_NORMAL * 0.25) // knocks you down a few pegs
	switch(apparent_blood_volume)
		if(BLOOD_VOLUME_OKAY to BLOOD_VOLUME_SAFE)
			. += span_warning(LANG("mob.9a539b7d241f58f6", list(t_He, t_has)))
		if(BLOOD_VOLUME_BAD to BLOOD_VOLUME_OKAY)
			. += span_boldwarning(LANG("mob.b1f473b7ab330b31", list(t_He, p_s())))
		if(-INFINITY to BLOOD_VOLUME_BAD)
			. += span_deadsay(LANG("mob.0c558c7b45274080", list(t_He, p_s())))

	if(is_bleeding())
		var/list/bleeding_limbs = list()
		var/list/grasped_limbs = list()

		for(var/obj/item/bodypart/body_part as anything in get_bodyparts())
			if(body_part.cached_bleed_rate)
				bleeding_limbs += lang_zone(body_part.plaintext_zone) // ZH EDIT CHANGE - I18N: localize bleeding limb names
			if(body_part.grasped_by)
				grasped_limbs += lang_zone(body_part.plaintext_zone) // ZH EDIT CHANGE - I18N: localize grasped limb names

		if(LAZYLEN(bleeding_limbs))
			// ZH EDIT CHANGE START - I18N: natural whole-sentence bleeding examine with localized limb list instead of broken "她 正是从她流血 right leg!"
			var/limbs_text = lang_english_list(bleeding_limbs, and_text = " and ")
			var/bleed_line
			if(appears_dead)
				bleed_line = (GLOB.i18n_server_locale == DEFAULT_UI_LOCALE) \
					? "[LANG("mob.665d1eb2ca6d850f", list(t_his))][limbs_text][LANG("mob.f14c43efc66a83e4", null)]" \
					: LANG("manual.w4_examine_bleeding_dead", list(t_He, limbs_text))
				. += "<b><span class='deadsay'>[bleed_line]</span></b>"
			else
				if(GLOB.i18n_server_locale == DEFAULT_UI_LOCALE)
					bleed_line = "[LANG("mob.84cca7d2c28c0043", list(t_He, t_is, t_his))][limbs_text][HAS_TRAIT(src, TRAIT_BLOOD_FOUNTAIN) ? LANG("mob.79bd4a649f7e7ddf", null) : ""]!"
				else
					bleed_line = LANG(HAS_TRAIT(src, TRAIT_BLOOD_FOUNTAIN) ? "manual.w4_examine_bleeding_fountain" : "manual.w4_examine_bleeding", list(t_He, limbs_text))
				. += "<b><span class='warning'>[bleed_line]</span></b>"
			// ZH EDIT CHANGE END
			if(LAZYLEN(grasped_limbs))
				for(var/grasped_part in grasped_limbs)
					. += LANG("mob.f89190fe599b8c75", list(t_He, t_is, t_his, grasped_part))

	if(reagents.has_reagent(/datum/reagent/teslium, needs_metabolizing = TRUE))
		. += span_smallnoticeital(LANG("mob.aa0089035ee64e29", list(t_He, t_is))) // this should be signalized

	var/mob/living/living_user = user
	SEND_SIGNAL(living_user, COMSIG_CARBON_MID_EXAMINE, src, .) // Adds examine text after clothing and wounds but before death and scars
	if(just_sleeping)
		. += span_notice(LANG("mob.738a70885ee906d8", list(t_He, t_is, t_him, p_s())))
	else if(!appears_dead)
		if(src != user)
			if(HAS_TRAIT(user, TRAIT_SPIRITUAL) && mind?.holy_role && user != src)
				. += LANG("mob.664ba4bde0fe5bb1", list(t_He, t_has, t_him))
				living_user.add_mood_event("religious_comfort", /datum/mood_event/religiously_comforted)

		if(IS_UNCONSCIOUS(src))
			. += span_notice(LANG("mob.738a70885ee906d8", list(t_He, t_is, t_him, p_s())))
		else if(stat == SOFT_CRIT)
			. += span_notice(LANG("mob.089eac990e726009", list(t_He, t_is)))
		else if(HAS_TRAIT(src, TRAIT_DUMB))
			. += LANG("mob.124f9dfa580fca7d", list(t_He, t_has, t_his))

		var/obj/item/organ/brain/brain = get_organ_by_type(/obj/item/organ/brain)
		if(brain && isnull(ai_controller))
			var/npc_message = ""
			if(HAS_TRAIT(brain, TRAIT_GHOSTROLE_ON_REVIVE) || HAS_TRAIT(src, TRAIT_GHOSTROLE_ON_REVIVE))
				npc_message = "Soul is pending..."
			else if(!key)
				npc_message = "[t_He] [t_is] totally catatonic. The stresses of life in deep-space must have been too much for [t_him]. Any recovery is unlikely."
			else if(!client)
				npc_message = "[t_He] [t_has] a blank, absent-minded stare and [t_has] been completely unresponsive to anything for [round(((world.time - lastclienttime) / (1 MINUTES)),1)] minutes. [t_He] may snap out of it soon." // BUBBER EDIT CHANGE - SSD_INDICATOR - ORIGINAL: npc_message ="[t_He] [t_has] a blank, absent-minded stare and appears completely unresponsive to anything. [t_He] may snap out of it soon."
			if(npc_message)
				// give some space since this is usually near the end
				ADD_NEWLINE_IF_NECESSARY(.)
				. += span_deadsay(npc_message)

	var/scar_severity = 0
	for(var/datum/scar/scar as anything in all_scars)
		if(scar.is_visible(user))
			scar_severity += scar.severity

	if(scar_severity >= 1)
		// give some space since this is even more usually near the end
		ADD_NEWLINE_IF_NECESSARY(.)
		switch(scar_severity)
			if(1 to 4)
				. += span_tinynoticeital(LANG("mob.76524eb48d70ae02", list(t_He, t_has)))
			if(5 to 8)
				. += span_smallnoticeital(LANG("mob.201cf0165cba6b19", list(t_He, t_has)))
			if(9 to 11)
				. += span_notice(LANG("mob.69bfba01c6b68964", list(t_He, t_has)))
			if(12 to INFINITY)
				. += span_notice(LANG("mob.5d17a5c831803eb4", list(t_He, t_is)))

	if(HAS_TRAIT(src, TRAIT_HUSK))
		if(HAS_TRAIT_FROM(src, TRAIT_HUSK, /datum/status_effect/zombie::id))
			. += span_warning(LANG("mob.49f57ffc006debbf", list(t_His))) // future todo: lizards don't have skin, they have scales
		else
			. += span_warning(LANG("mob.e8e8db676b7259fc", null))
	if(HAS_MIND_TRAIT(user, TRAIT_MORBID))
		if(HAS_TRAIT(src, TRAIT_DISSECTED))
			. += span_notice(LANG("mob.3467cf10343ebfc2", list(t_He, p_s())))
		if(HAS_TRAIT(src, TRAIT_SURGICALLY_ANALYZED))
			. += span_notice(LANG("mob.cd7bf0f02333bb88", list(user.p_them())))
	if(isliving(user) && HAS_MIND_TRAIT(user, TRAIT_EXAMINE_FITNESS))
		. += compare_fitness(user)

	var/hud_info = get_hud_examine_info(user)
	if(length(hud_info))
		. += hud_info

	if(isobserver(user))
		ADD_NEWLINE_IF_NECESSARY(.)
		. += LANG("mob.8bd56559fb1a369e", list(get_quirk_string(FALSE, CAT_QUIRK_ALL)))

	//SKYRAT EDIT ADDITION BEGIN - CUSTOMIZATION

	var/flavor_text_link = get_flavor_text()
	if(flavor_text_link)
		. += flavor_text_link

	//BUBBER EDIT ADDITION BEGIN - EXAMINE RECORDS
	if (isobserver(user) || user.mind.can_see_exploitables || user.mind.has_exploitables_override)
		var/perpname = get_face_name(get_id_name(""))
		var/datum/record/locked/target_records = find_record(perpname, TRUE) //apparantly golden is okay with offstation roles having no records, FYI
		var/exploitable_text = target_records?.exploitable_information
		if (target_records && ((length(exploitable_text) > RECORDS_INVISIBLE_THRESHOLD) && ((exploitable_text) != EXPLOITABLE_DEFAULT_TEXT)))
			. += LANG("mob.bc67db17c61007fe", list(REF(src)))
	//BUBBER EDIT END

	//Temporary flavor text addition:
	if(temporary_flavor_text)
		if(length_char(temporary_flavor_text) < TEMPORARY_FLAVOR_PREVIEW_LIMIT)
			. += span_revennotice(LANG("mob.1b8fbf67ef441f98", list(temporary_flavor_text)))
		else
			. += span_revennotice(LANG("mob.e709f289acec8e9a", list(copytext_char(temporary_flavor_text, 1, TEMPORARY_FLAVOR_PREVIEW_LIMIT), REF(src))))

	if(client)
		var/line = get_gender_attraction_string(client.prefs.read_preference(/datum/preference/choiced/display_gender))
		if(line)
			. += span_info(line)
	// SKYRAT EDIT END

	SEND_SIGNAL(src, COMSIG_ATOM_EXAMINE, user, .)
	if(length(.))
		.[1] = "<span class='info'>" + .[1]
		.[length(.)] += "</span>"
	return .

/mob/living/carbon/examine_more(mob/user)
	. = ..()
	if(HAS_TRAIT(src, TRAIT_INVISIBLE_MAN))
		return
	for(var/datum/scar/iter_scar as anything in all_scars)
		if(iter_scar.is_visible(user))
			. += iter_scar.get_examine_description(user)

/**
 * Shows any and all examine text related to any status effects the user has.
 */
/mob/living/proc/get_status_effect_examinations(mob/examiner)
	var/list/examine_list = list()

	for(var/datum/status_effect/effect as anything in status_effects)
		var/effect_text = effect.get_examine_text(examiner)
		if(!effect_text)
			continue

		examine_list += effect_text

	if(!length(examine_list))
		return

	return examine_list.Join("<br>")

/// Returns death message for mob examine text
/mob/living/carbon/proc/generate_death_examine_text()
	var/mob/dead/observer/ghost = get_ghost(TRUE, TRUE)
	var/t_He = p_They()
	var/t_his = p_their()
	var/t_is = p_are()
	//This checks to see if the body is revivable
	var/obj/item/organ/brain = get_organ_by_type(/obj/item/organ/brain)
	if((brain && HAS_TRAIT(brain, TRAIT_GHOSTROLE_ON_REVIVE)) || HAS_TRAIT(src, TRAIT_GHOSTROLE_ON_REVIVE))
		return span_deadsay("[t_He] [t_is] limp and unresponsive; there are no signs of life, but another soul may take [t_his] place...")
	var/client_like = client || HAS_TRAIT(src, TRAIT_MIND_TEMPORARILY_GONE)
	var/valid_ghost = ghost?.can_reenter_corpse && ghost?.client
	var/valid_soul = brain || !HAS_TRAIT(src, TRAIT_FAKE_SOULLESS)
	if((brain && client_like) || (valid_ghost && valid_soul))
		return span_deadsay("[t_He] [t_is] limp and unresponsive; there are no signs of life...")
	return span_deadsay("[t_He] [t_is] limp and unresponsive; there are no signs of life and [t_his] soul has departed...")

/// Returns a list of "damtype" => damage description based off of which bodypart description is most common
/mob/living/carbon/proc/get_majority_bodypart_damage_desc()
	var/list/seen_damage = list() // This looks like: ({Damage type} = list({Damage description for that damage type} = {number of times it has appeared}, ...), ...)
	var/list/most_seen_damage = list() // This looks like: ({Damage type} = {Frequency of the most common description}, ...)
	var/list/final_descriptions = list() // This looks like: ({Damage type} = {Most common damage description for that type}, ...)
	for(var/obj/item/bodypart/part as anything in get_bodyparts())
		for(var/damage_type in part.damage_examines)
			var/damage_desc = part.damage_examines[damage_type]
			if(!seen_damage[damage_type])
				seen_damage[damage_type] = list()

			if(!seen_damage[damage_type][damage_desc])
				seen_damage[damage_type][damage_desc] = 1
			else
				seen_damage[damage_type][damage_desc] += 1

			if(seen_damage[damage_type][damage_desc] > most_seen_damage[damage_type])
				most_seen_damage[damage_type] = seen_damage[damage_type][damage_desc]
				final_descriptions[damage_type] = damage_desc
	return final_descriptions

// BUBBER EDIT BEGIN - replaced examine_title with examine_title_worn across whole proc
/// Coolects examine information about the mob's clothing and equipment
/mob/living/carbon/proc/get_clothing_examine_info(mob/living/user)
	. = list()
	var/t_He = p_They()
	var/t_His = p_Their()
	var/t_his = p_their()
	var/t_has = p_have()
	var/t_is = p_are()
	//Hands
	for(var/obj/item/held_thing in held_items)
		if((held_thing.item_flags & (ABSTRACT|HAND_ITEM)) || HAS_TRAIT(held_thing, TRAIT_EXAMINE_SKIP))
			continue
		. += LANG("mob.01050c2671fcc1d4", list(t_He, t_is, held_thing.examine_title_worn(user), t_his, get_held_index_name(get_held_index_of_item(held_thing)))) // BUBBER EDIT CHANGE - ORIGINAL: . += "[t_He] [t_is] holding [held_thing.examine_title(user)] in [t_his] [get_held_index_name(get_held_index_of_item(held_thing))]."
	for(var/obj/item/bodypart/arm/part in get_bodyparts())
		if(!(part.bodypart_flags & BODYPART_PSEUDOPART))
			continue
		var/obj/item/corresponding_item = get_item_for_held_index(part.held_index) || part
		. += LANG("mob.e3f5487571d78a19", list(t_He, t_has, corresponding_item.examine_title(user), t_his, initial(part.plaintext_zone)))
	//handcuffed?
	if(handcuffed)
		var/cables_or_cuffs = istype(handcuffed, /obj/item/restraints/handcuffs/cable) ? "restrained with cable" : "handcuffed"
		. += span_warning("[t_He] [t_is] [icon2html(handcuffed, user)] [cables_or_cuffs]!")
	//eyes
	if(!(obscured_slots & HIDEEYES))
		if(HAS_TRAIT(src, TRAIT_UNNATURAL_RED_GLOWY_EYES))
			. += span_warning(LANG("mob.fbd6a33401133345", list(t_His)))
		else if(HAS_TRAIT(src, TRAIT_BLOODSHOT_EYES))
			. += span_warning(LANG("mob.1e3341119414ac17", list(t_His)))

// Yes there's a lot of copypasta here, we can improve this later when carbons are less dumb in general
// BUBBER EDIT BEGIN - replaced examine_title with examine_title_worn across whole proc
/mob/living/carbon/human/get_clothing_examine_info(mob/living/user)
	. = list()
	var/t_He = p_They()
	var/t_His = p_Their()
	var/t_his = p_their()
	var/t_has = p_have()
	var/t_is = p_are()

	//uniform
	if(w_uniform && !(obscured_slots & HIDEJUMPSUIT) && !HAS_TRAIT(w_uniform, TRAIT_EXAMINE_SKIP))
		//accessory
		var/accessory_message = ""
		if(istype(w_uniform, /obj/item/clothing/under))
			var/obj/item/clothing/under/undershirt = w_uniform
			var/list/accessories = undershirt.list_accessories_with_icon(user)
			if(length(accessories))
				accessory_message = " with [english_list(accessories)] attached"

		. += LANG("mob.d3e3a886946b81f0", list(t_He, t_is, w_uniform.examine_title_worn(user), accessory_message))
	// SPLURT EDIT - shirt
	if(w_shirt && !undershirt_hidden() && !HAS_TRAIT(w_shirt, TRAIT_EXAMINE_SKIP))
		. += LANG("mob.a8e61db4b015c379", list(t_He, t_is, w_shirt.examine_title_worn(user)))
	// SPLURT EDIT - bra
	if(w_bra && !bra_hidden() && !HAS_TRAIT(w_bra, TRAIT_EXAMINE_SKIP))
		. += LANG("mob.a8e61db4b015c379", list(t_He, t_is, w_bra.examine_title_worn(user)))
	// SPLURT EDIT - underwear
	if(w_underwear && !underwear_hidden() && !HAS_TRAIT(w_underwear, TRAIT_EXAMINE_SKIP))
		. += LANG("mob.a8e61db4b015c379", list(t_He, t_is, w_underwear.examine_title_worn(user)))
	//head
	if(head && !(obscured_slots & HIDEHEADGEAR) && !HAS_TRAIT(head, TRAIT_EXAMINE_SKIP))
		. += LANG("mob.0cfdca4415cabe9f", list(t_He, t_is, head.examine_title_worn(user), t_his))
	// SPLURT EDIT - socks
	if(w_socks && !socks_hidden() && !HAS_TRAIT(w_socks, TRAIT_EXAMINE_SKIP))
		. += LANG("mob.9a62d1c3beed6c0c", list(t_He, t_is, w_socks.examine_title_worn(user), t_his))
	//mask
	if(wear_mask && !(obscured_slots & HIDEMASK)  && !HAS_TRAIT(wear_mask, TRAIT_EXAMINE_SKIP))
		. += LANG("mob.cd240e464fcbeb86", list(t_He, t_has, wear_mask.examine_title_worn(user), t_his))
	//neck
	if(wear_neck && !(obscured_slots & HIDENECK)  && !HAS_TRAIT(wear_neck, TRAIT_EXAMINE_SKIP))
		. += LANG("mob.9bd1e97731255717", list(t_He, t_is, wear_neck.examine_title_worn(user), t_his))
	//eyes
	if(!(obscured_slots & HIDEEYES))
		if(glasses  && !HAS_TRAIT(glasses, TRAIT_EXAMINE_SKIP))
			. += LANG("mob.541facdeb973c422", list(t_He, t_has, glasses.examine_title_worn(user), t_his))
		else if(HAS_TRAIT(src, TRAIT_UNNATURAL_RED_GLOWY_EYES))
			. += span_warning(LANG("mob.fbd6a33401133345", list(t_His)))
		else if(HAS_TRAIT(src, TRAIT_BLOODSHOT_EYES))
			. += span_warning(LANG("mob.1e3341119414ac17", list(t_His)))
	//ears
	if(ears && !(obscured_slots & HIDEEARS) && !HAS_TRAIT(ears, TRAIT_EXAMINE_SKIP)) // SPLURT EDIT - ears extra
		. += LANG("mob.34c52ef71e35ab2b", list(t_He, t_has, ears.examine_title_worn(user), t_his)) // extra inventory

	// SPLURT EDIT - ears extra
	if(ears_extra && !(obscured_slots & HIDEEARS) && !HAS_TRAIT(ears_extra, TRAIT_EXAMINE_SKIP))
		. += LANG("mob.ed30b001c9069e93", list(t_He, t_has, ears_extra.examine_title_worn(user), t_his))

	// SPLURT EDIT - ears extra
	//wearing two ear items makes you look like an idiot
	if((istype(ears, /obj/item/radio/headset) && !(obscured_slots & HIDEEARS) && !HAS_TRAIT(ears, TRAIT_EXAMINE_SKIP)) && (istype(ears_extra, /obj/item/radio/headset) && !(obscured_slots & HIDEEARS) && !HAS_TRAIT(ears_extra, TRAIT_EXAMINE_SKIP)))
		. += span_warning(LANG("mob.1ee49a8edc449705", list(t_He, ears.name, ears_extra.name, t_his)))

	//
	//suit/armor
	if(wear_suit && !HAS_TRAIT(wear_suit, TRAIT_EXAMINE_SKIP))
		. += LANG("mob.a8e61db4b015c379", list(t_He, t_is, wear_suit.examine_title_worn(user)))
		//suit/armor storage
		if(s_store && !(obscured_slots & HIDESUITSTORAGE) && !HAS_TRAIT(s_store, TRAIT_EXAMINE_SKIP))
			. += LANG("mob.a1105a267029cd70", list(t_He, t_is, s_store.examine_title_worn(user), t_his, wear_suit.name))
	//back
	if(back && !HAS_TRAIT(back, TRAIT_EXAMINE_SKIP))
		. += LANG("mob.127d04788ec75484", list(t_He, t_has, back.examine_title_worn(user), t_his))
	//ID
	if(wear_id && !HAS_TRAIT(wear_id, TRAIT_EXAMINE_SKIP))
		var/obj/item/card/id/id = wear_id.GetID()
		if(id && get_dist(user, src) <= ID_EXAMINE_DISTANCE)
			var/id_href = "<a href='byond://?src=[REF(src)];see_id=1;id_ref=[REF(id)];id_name=[id.registered_name];examine_time=[world.time]'>[wear_id.examine_title(user)]</a>"
			. += LANG("mob.a8e61db4b015c379", list(t_He, t_is, id_href))

		else
			. += LANG("mob.a8e61db4b015c379", list(t_He, t_is, wear_id.examine_title_worn(user)))
	//Hands
	for(var/obj/item/held_thing in held_items)
		if((held_thing.item_flags & (ABSTRACT|HAND_ITEM)) || HAS_TRAIT(held_thing, TRAIT_EXAMINE_SKIP))
			continue
		. += LANG("mob.01050c2671fcc1d4", list(t_He, t_is, held_thing.examine_title_worn(user), t_his, get_held_index_name(get_held_index_of_item(held_thing)))) // BUBBER EDIT CHANGE - ORIGINAL: . += "[t_He] [t_is] holding [held_thing.examine_title(user)] in [t_his] [get_held_index_name(get_held_index_of_item(held_thing))]."
	for(var/obj/item/bodypart/arm/part in get_bodyparts())
		if(!(part.bodypart_flags & BODYPART_PSEUDOPART))
			continue
		var/obj/item/corresponding_item = get_item_for_held_index(part.held_index) || part
		. += LANG("mob.670b31d9ee3baec4", list(t_He, t_has, corresponding_item.examine_title_worn(user), t_his, lang_zone(initial(part.plaintext_zone)))) // ZH EDIT CHANGE - I18N // BUBBER EDIT CHANGE - ORIGINAL: . += "[t_He] [t_has] [corresponding_item.examine_title(user)] in place of [t_his] [initial(part.plaintext_zone)]."
	//gloves
	if(gloves && !(obscured_slots & HIDEGLOVES) && !HAS_TRAIT(gloves, TRAIT_EXAMINE_SKIP))
		. += LANG("mob.b09af6724a47da04", list(t_He, t_has, gloves.examine_title_worn(user), t_his))
	else if(GET_ATOM_BLOOD_DECAL_LENGTH(src) && num_hands)
		var/list/blood_stains = GET_ATOM_BLOOD_DECALS(src)
		var/datum/blood_type/blood_type = blood_stains[blood_stains[length(blood_stains)]]
		var/blood_descriptior = "blood"
		if(istype(blood_type))
			blood_descriptior = LOWER_TEXT(blood_type.get_blood_name())
		. += span_warning(LANG(num_hands > 1 ? "manual.examine_stained_hands_plural" : "manual.examine_stained_hand_singular", list(t_He, t_has, blood_descriptior))) // ZH EDIT CHANGE - I18N
	else if (blood_in_hands && num_hands)
		. += span_warning(LANG(num_hands > 1 ? "manual.examine_blood_hands_plural" : "manual.examine_blood_hand_singular", list(t_He, t_has))) // ZH EDIT CHANGE - I18N
	// SPLURT EDIT - wrists
	if(wrists && !wrists_hidden() && !HAS_TRAIT(wrists, TRAIT_EXAMINE_SKIP))
		. += LANG("mob.a8e61db4b015c379", list(t_He, t_is, wrists.examine_title_worn(user)))
	//handcuffed?
	if(handcuffed)
		. += span_warning(LANG(istype(handcuffed, /obj/item/restraints/handcuffs/cable) ? "manual.examine_cable_cuffed" : "manual.examine_handcuffed", list(t_He, t_is, icon2html(handcuffed, user)))) // ZH EDIT CHANGE - I18N
	//belt
	if(belt && !(obscured_slots & HIDEBELT) && !HAS_TRAIT(belt, TRAIT_EXAMINE_SKIP))
		. += LANG("mob.e82d58d378ba9373", list(t_He, t_has, belt.examine_title_worn(user), t_his))
	//shoes
	if(shoes && !(obscured_slots & HIDESHOES)  && !HAS_TRAIT(shoes, TRAIT_EXAMINE_SKIP))
		. += LANG("mob.9a62d1c3beed6c0c", list(t_He, t_is, shoes.examine_title_worn(user), t_his))
// BUBBER EDIT END

/// Collects info displayed about any HUDs the user has when examining src
/mob/living/carbon/proc/get_hud_examine_info(mob/living/user)
	return

/mob/living/carbon/human/get_hud_examine_info(mob/living/user)
	. = list()

	var/perpname = get_face_name(get_id_name(""))
	var/title = ""
	if(perpname && (HAS_TRAIT(user, TRAIT_SECURITY_HUD) || HAS_TRAIT(user, TRAIT_MEDICAL_HUD)) && (!IS_UNCONSCIOUS_OR_CRIT(user) || isobserver(user)) && user != src)
		var/datum/record/crew/target_record = find_record(perpname)
		if(target_record)
			. += LANG("mob.63d84f9d2d09e43f", list(lang_localize_job_title(target_record.rank)))
			. += LANG("mob.4b800153558486e0", list(REF(src), world.time, REF(src), world.time))
		if(HAS_TRAIT(user, TRAIT_MEDICAL_HUD) && HAS_TRAIT(user, TRAIT_SECURITY_HUD))
			title = separator_hr("Medical & Security Analysis")
			. += get_medhud_examine_info(user, target_record)
			. += get_sechud_examine_info(user, target_record)

		else if(HAS_TRAIT(user, TRAIT_MEDICAL_HUD))
			title = separator_hr("Medical Analysis")
			. += get_medhud_examine_info(user, target_record)

		else if(HAS_TRAIT(user, TRAIT_SECURITY_HUD))
			title = separator_hr("Security Analysis")
			. += get_sechud_examine_info(user, target_record)

	// applies the separator correctly without an extra line break
	if(title && length(.))
		.[1] = title + .[1]
	return .

/// Collects information displayed about src when examined by a user with a medical HUD.
/mob/living/carbon/proc/get_medhud_examine_info(mob/living/user, datum/record/crew/target_record)
	. = list()

	var/list/cybers = list()
	for(var/obj/item/organ/cyberimp/cyberimp in organs)
		if(IS_ROBOTIC_ORGAN(cyberimp) && !(cyberimp.organ_flags & ORGAN_HIDDEN))
			cybers += cyberimp.examine_title(user)
	if(length(cybers))
		. += LANG("mob.6cde43c889bebb8b", null)
		. += "<span class='notice ml-2'>[english_list(cybers, and_text = ", and")]</span>"
	if(target_record)
		. += "<a href='byond://?src=[REF(src)];hud=m;physical_status=1;examine_time=[world.time]'>\[[target_record.physical_status]\]</a>"
		. += "<a href='byond://?src=[REF(src)];hud=m;mental_status=1;examine_time=[world.time]'>\[[target_record.mental_status]\]</a>"
	else
		. += LANG("mob.c448069e6ab573f8", null)
		. += LANG("mob.c448069e6ab573f8", null)
	. += LANG("mob.d6b62fa01ad19ec5", list(REF(src), world.time))
	. += LANG("mob.9e8539b66c13aed2", list(REF(src), world.time))

/// Collects information displayed about src when examined by a user with a security HUD.
/mob/living/carbon/proc/get_sechud_examine_info(mob/living/user, datum/record/crew/target_record)
	. = list()

	var/wanted_status = WANTED_NONE
	var/security_note = "None."

	if(target_record)
		wanted_status = target_record.wanted_status
		if(target_record.security_note)
			security_note = target_record.security_note
	// BUBBER EDIT ADDITION START - silly HUDsunglasses replace the criminal status field outright
	var/mob/living/carbon/human/human_examiner = user
	if(ishuman(user) && istype(human_examiner.glasses, /obj/item/clothing/glasses/hud/security/sunglasses/guard/silly))
		. += LANG("mob.b358d4a4280ae247", list(REF(src), world.time, wanted_status))
	else if(ishuman(user))
	// BUBBER EDIT ADDITION END
		. += LANG("mob.880ccdb6c0ab1631", list(REF(src), world.time, wanted_status))
	else
		. += LANG("mob.24a93bada78c42d2", list(wanted_status))
	. += LANG("mob.b2c16cd0c42ec80e", list(security_note))
	. += LANG("mob.c9e964b42d48434a", list(REF(src), world.time))
	if(ishuman(user))
		. += LANG("mob.df1ba23beaadb8a4", list(REF(src), world.time, REF(src), world.time, REF(src), world.time))

/mob/living/carbon/human/examine_more(mob/user)
	. = ..()

	if(istype(w_uniform, /obj/item/clothing/under) && !(obscured_slots & HIDEJUMPSUIT) && !HAS_TRAIT(w_uniform, TRAIT_EXAMINE_SKIP))
		var/obj/item/clothing/under/undershirt = w_uniform
		if(undershirt.has_sensor == BROKEN_SENSORS)
			. += list(span_notice("\The [undershirt]'s medical sensors are sparking."))

	if((HAS_TRAIT(src, TRAIT_UNKNOWN_APPEARANCE) || HAS_TRAIT(src, TRAIT_INVISIBLE_MAN)) && !isobserver(user))
		return

	var/limbs_text = get_mismatched_limb_text()
	if(LAZYLEN(limbs_text))
		. += limbs_text

	var/agetext = get_age_text()
	if(agetext)
		. += agetext

/// Reports all body parts which are mismatched with the user's species
/mob/living/carbon/human/proc/get_mismatched_limb_text()
	var/list/covered = get_covered_body_zones()
	var/list/texts = list()
	for(var/obj/item/bodypart/part as anything in get_bodyparts())
		var/part_id = part.limb_id
		var/obj/item/bodypart/expected_part = dna?.species?.bodypart_overrides[part.body_zone]
		var/expected_id = initial(expected_part?.limb_id)
		// only report abnormal bodyparts
		if(part_id == expected_id)
			continue
		// same shape bodyparts are concealed by clothing
		// this means you can see ex. digitigrade legs through clothes
		// but you can't see ex. cybernetic legs through clothes
		if(part.bodyshape == initial(expected_part?.bodyshape) && (part.body_zone in covered))
			continue
		// ZH EDIT CHANGE START - I18N - localize mismatched limb examine sentence & limb display name
		if(GLOB.i18n_server_locale != DEFAULT_UI_LOCALE)
			texts += span_notice(LANG("manual.w3_chat_examine_mismatched_limb", list(p_They(), part.lang_localize_name_for_display(part.name))))
		else
			texts += span_notice("[p_They()] [p_have()] \a [part].")
		// ZH EDIT CHANGE END

	return texts

/// Reports how old the mob appears to be
/mob/living/carbon/human/proc/get_age_text()
	if(obscured_slots & HIDEFACE)
		return

	// ZH EDIT CHANGE START - I18N - localize age examine across all age brackets and pronouns
	var/age_key
	switch(age)
		if(-INFINITY to 17) // BUBBER EDIT ADD START -- AGE EXAMINE
			age_key = "manual.examine_age_too_young"
		if(18 to 25)
			age_key = "manual.examine_age_young_adult"
		if(26 to 35)
			age_key = "manual.examine_age_adult" // BUBBER EDIT END
		if(36 to 55)
			age_key = "manual.examine_age_middle_aged"
		if(56 to 75)
			age_key = "manual.examine_age_rather_old"
		if(76 to 100)
			age_key = "manual.examine_age_very_old"
		if(101 to INFINITY)
			age_key = "manual.examine_age_withering"

	return span_notice(LANG(age_key, list(p_They(), p_s())))
	// ZH EDIT CHANGE END

#undef ADD_NEWLINE_IF_NECESSARY
