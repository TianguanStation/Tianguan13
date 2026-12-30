/datum/hallucination/message
	random_hallucination_weight = 60
	hallucination_tier = HALLUCINATION_TIER_COMMON

/datum/hallucination/message/start()
	if(IS_UNCONSCIOUS(hallucinator))
		return FALSE

	var/list/nearby_humans = list()
	var/adjacent_to_us = FALSE
	var/mob/living/carbon/human/suspicious_personnel
	for(var/mob/living/carbon/human/nearby_human in oview(hallucinator, 7))
		if(get_dist(nearby_human, hallucinator) <= 1)
			suspicious_personnel = nearby_human
			adjacent_to_us = TRUE
			break
		nearby_humans += nearby_human

	if(!suspicious_personnel && length(nearby_humans))
		suspicious_personnel = pick(nearby_humans)

	var/list/message_pool = list()
	if(suspicious_personnel)
		if(adjacent_to_us)
			message_pool[span_warning(LANG("datum.d366f84feb09c62c", null))] = 5 // ZH EDIT CHANGE - I18N

		var/obj/item/storage/equipped_backpack = suspicious_personnel.get_item_by_slot(ITEM_SLOT_BACK)
		if(istype(equipped_backpack))
			// in the future, this could / should be de-harcoded and
			// just draw from a pool uplink, theft, and antag item typepaths
			var/static/list/stash_item_paths = list(
				/obj/item/blueprints,
				/obj/item/assembly/flash,
				/obj/item/card/id/advanced/gold/captains_spare,
				/obj/item/card/emag,
				/obj/item/circular_saw,
				/obj/item/codex_cicatrix,
				/obj/item/grenade/c4,
				/obj/item/gun/ballistic/revolver,
				/obj/item/gun/energy/e_gun/hos,
				/obj/item/gun/energy/laser/captain,
				/obj/item/gun/energy/recharge/ebow,
				/obj/item/gun/syringe/syndicate,
				/obj/item/hand_tele,
				/obj/item/melee/baton/security,
				/obj/item/melee/cultblade/dagger,
				/obj/item/melee/energy,
				/obj/item/powersink, //this is a bulky item what
				/obj/item/reagent_containers/hypospray/cmo,
				/obj/item/spellbook,
			)
			var/obj/item/stashed_item = pick(stash_item_paths)
			message_pool[span_notice(LANG("manual.hallucination_stash_item", list(suspicious_personnel, initial(stashed_item.name), equipped_backpack)))] = 5 // ZH EDIT CHANGE - I18N

		message_pool[LANG(pick("manual.hallucination_nearby_sneezes", "manual.hallucination_nearby_coughs"), list(suspicious_personnel))] = 1 // ZH EDIT CHANGE - I18N

	// ZH EDIT CHANGE START - I18N
	message_pool[span_notice(LANG("datum.118be0372c7c80af", null))] = 1

	message_pool[span_warning(LANG(pick("manual.hallucination_itch_arm", "manual.hallucination_itch_leg", "manual.hallucination_itch_back", "manual.hallucination_itch_head"), null))] = 1
	message_pool[span_warning(LANG(pick("manual.hallucination_feel_hot", "manual.hallucination_feel_cold", "manual.hallucination_feel_dry", "manual.hallucination_feel_wet", "manual.hallucination_feel_woozy", "manual.hallucination_feel_faint"), null))] = 1
	message_pool[span_warning(LANG("datum.200b6fea99986e8f", null))] = 1
	message_pool[span_warning(LANG("datum.60d845f35de563d2", null))] = 1
	message_pool[span_warning(LANG("datum.777142d12f0830b1", null))] = 1

	if(prob(10))
		message_pool[span_warning(LANG("datum.7114d2c852696310", null))] = 1
		message_pool[span_warning(LANG("datum.cbf92621d1af0569", null))] = 1
		message_pool[span_warning(LANG("datum.f3671d5454ec6aff", null))] = 1
		message_pool[span_warning(LANG("datum.647a1cfa871b16e4", null))] = 2
	// ZH EDIT CHANGE END

	if(prob(30))
		var/some_help = pick_list_replacements(HALLUCINATION_FILE, "advice")
		message_pool[some_help] = 4

	var/chosen = pick_weight(message_pool)
	feedback_details += "Message: [chosen]"
	to_chat(hallucinator, chosen)
	qdel(src)
	return TRUE
