// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
#define BEAST_FORM_EXPOSITION_LINK "beast_form_exposition_link"

/datum/status_effect/beast_form
	id = "lycan_beast_form"
	alert_type = null // TODO - maybe add an alert??
	var/datum/dna/initial_dna
	var/datum/weakref/preference_owner
	var/initial_character_slot
	/// The body size before the Large Transformation quirk was applied.
	var/size_before_transformation

/datum/status_effect/beast_form/on_apply()
	. = ..()
	if (!.)
		return FALSE

	var/mob/living/carbon/human_owner = owner
	if (!istype(human_owner))
		return FALSE

	var/obj/item/organ/brain/lycan/lycan_brain = human_owner.get_organ_by_type(/obj/item/organ/brain/lycan)
	if (!istype(lycan_brain))
		return FALSE

	var/large_transformation = human_owner.has_quirk(/datum/quirk/big_transformation)

	var/datum/species/human/cursekin/current_wolf = human_owner.dna.species
	if(!istype(current_wolf))
		return FALSE
	initial_dna = new
	human_owner.dna.copy_dna(initial_dna)
	initial_dna.real_name = human_owner.real_name

	human_owner.visible_message(span_warning(LANG("datum.f7058ab91c345f3a", list(human_owner, human_owner.p_their()))))

	var/client/target_client = human_owner.client
	var/datum/brain_trauma/severe/split_personality/personality = human_owner.has_trauma_type(/datum/brain_trauma/severe/split_personality)
	if(personality)
		target_client = personality.get_original_client()
	if (!isnull(target_client))
		var/name = human_owner.real_name
		var/datum/preferences/preferences = target_client.prefs
		var/previous_slot = preferences.default_slot
		var/slot = preferences.read_preference(/datum/preference/numeric/cursekin_char_slot)
		if(preferences.load_character(slot) && ispath(preferences.read_preference(/datum/preference/choiced/species), current_wolf.lycanthropy_species))
			preference_owner = WEAKREF(target_client)
			initial_character_slot = lycan_brain.last_slot_owner == target_client.ckey ? lycan_brain.last_slot : previous_slot
			transfer_form_prefs(preferences, human_owner)
			human_owner.real_name = name
			human_owner.name = name
			SSquirks.OverrideQuirks(human_owner, target_client, spawn_items = FALSE)
			human_owner.dna.update_dna_identity()
		else
			to_chat(human_owner, span_warning(LANG("datum.3a13b8e9d320fe96", null)))
			human_owner.set_species(current_wolf.lycanthropy_species, TRUE, TRUE, FALSE)
		if(preferences.default_slot != previous_slot)
			preferences.load_character(previous_slot)
	else
		human_owner.set_species(current_wolf.lycanthropy_species, TRUE, TRUE, FALSE)

	if(large_transformation)
		size_before_transformation = get_size(human_owner)
		human_owner.update_size(RESIZE_BIG)
	ADD_TRAIT(human_owner, TRAIT_BEAST_FORM, SPECIES_TRAIT)
	playsound(human_owner, lycan_brain.to_lycan_sfx, 50)

/datum/status_effect/beast_form/on_remove()
	. = ..()

	var/mob/living/carbon/human_owner = owner
	if(!istype(human_owner) || !initial_dna)
		return

	var/obj/item/organ/brain/lycan/lycan_brain = human_owner.get_organ_by_type(/obj/item/organ/brain/lycan)
	if (!istype(lycan_brain))
		if(size_before_transformation)
			human_owner.update_size(size_before_transformation)
		REMOVE_TRAIT(human_owner, TRAIT_BEAST_FORM, SPECIES_TRAIT)
		return

	human_owner.visible_message(span_warning(LANG("datum.546643253e4342bc", list(human_owner))))

	var/client/target_client = preference_owner?.resolve()
	var/datum/preferences/preferences = target_client?.prefs
	var/restored_profile = FALSE
	if(preferences && initial_character_slot)
		var/previous_slot = preferences.default_slot
		if(preferences.load_character(initial_character_slot) && preferences.read_preference(/datum/preference/choiced/species) == initial_dna.species.type)
			transfer_form_prefs(preferences, human_owner)
			SSquirks.OverrideQuirks(human_owner, target_client, spawn_items = FALSE)
			restored_profile = TRUE
		if(preferences.default_slot != previous_slot)
			preferences.load_character(previous_slot)
	if(!restored_profile)
		var/previous_visual_only_organs = human_owner.visual_only_organs
		human_owner.visual_only_organs = TRUE
		initial_dna.copy_dna(human_owner.dna, COPY_DNA_SPECIES)
		human_owner.visual_only_organs = previous_visual_only_organs
		human_owner.updateappearance(mutcolor_update = TRUE)
	human_owner.real_name = initial_dna.real_name
	human_owner.name = human_owner.get_visible_name()
	human_owner.dna.update_dna_identity()

	if(size_before_transformation)
		human_owner.update_size(size_before_transformation)
	REMOVE_TRAIT(human_owner, TRAIT_BEAST_FORM, SPECIES_TRAIT)
	playsound(human_owner, lycan_brain.to_human_sfx, 50)

/datum/status_effect/beast_form/Destroy()
	. = ..()
	QDEL_NULL(initial_dna)

/// Transfers character slot preferences for beast-form swaps without dropping or duplicating worn Extra Inventory underwear.
/datum/status_effect/beast_form/proc/transfer_form_prefs(datum/preferences/preferences, mob/living/carbon/human/human_owner)
	var/saved_underwear = human_owner.underwear
	var/saved_underwear_color = human_owner.underwear_color
	var/saved_undershirt = human_owner.undershirt
	var/saved_undershirt_color = human_owner.undershirt_color
	var/saved_socks = human_owner.socks
	var/saved_socks_color = human_owner.socks_color
	var/saved_bra = human_owner.bra
	var/saved_bra_color = human_owner.bra_color

	ADD_TRAIT(human_owner, TRAIT_PRESERVE_WORN_UNDERWEAR, REF(src))
	preferences.safe_transfer_prefs_to_with_damage(human_owner)
	REMOVE_TRAIT(human_owner, TRAIT_PRESERVE_WORN_UNDERWEAR, REF(src))

	human_owner.underwear = saved_underwear
	human_owner.underwear_color = saved_underwear_color
	human_owner.undershirt = saved_undershirt
	human_owner.undershirt_color = saved_undershirt_color
	human_owner.socks = saved_socks
	human_owner.socks_color = saved_socks_color
	human_owner.bra = saved_bra
	human_owner.bra_color = saved_bra_color

/datum/status_effect/beast_form/tick(seconds_between_ticks)
	. = ..()

	var/mob/living/carbon/human_owner = owner
	if (!istype(human_owner))
		qdel(src)
		return

	if (human_owner.stat >= HARD_CRIT || human_owner.dna.species.id != SPECIES_LYCAN)
		qdel(src)
		return

/datum/status_effect/beast_form/get_examine_text()
	return span_notice("The NT employee manual has a entry on this species... <a href='byond://?src=[REF(src)];[BEAST_FORM_EXPOSITION_LINK]=1'>Recall what you read?</a>")

/datum/status_effect/beast_form/Topic(href, list/href_list)
	. = ..()

	if (href_list[BEAST_FORM_EXPOSITION_LINK])
		print_exposition(usr)

/datum/status_effect/beast_form/proc/print_exposition(mob/user)
	var/list/render_list = list()

	render_list += LANG("manual.lycan_guide_legends", null)
	render_list += "<hr>"
	render_list += span_notice(LANG("manual.lycan_guide_shared_traits", null))
	render_list += span_notice(LANG("manual.lycan_guide_claws", null))
	render_list += span_notice(LANG("manual.lycan_guide_damage_resistance", null))
	render_list += span_notice(LANG("manual.lycan_guide_equipment", null))
	render_list += span_notice(LANG("manual.lycan_guide_silver", null))
	render_list += span_notice(LANG("manual.lycan_guide_held_weapons", null))
	render_list += span_notice(LANG("manual.lycan_guide_transformation", null))
	render_list += "<hr>"
	render_list += span_warning(LANG("manual.lycan_guide_rare_form", null))
	render_list += span_warning(LANG("manual.lycan_guide_strong_claws", null))
	render_list += span_warning(LANG("manual.lycan_guide_regeneration", null))
	render_list += span_warning(LANG("manual.lycan_guide_control_resistance", null))
	render_list += span_warning(LANG("manual.lycan_guide_endurance", null))
	render_list += span_warning(LANG("manual.lycan_guide_smashing", null))
	render_list += span_boldwarning(LANG("manual.lycan_guide_precautions", null))
	render_list += span_warning(LANG("manual.lycan_guide_avoid_physical", null))
	render_list += span_warning(LANG("manual.lycan_guide_use_silver", null))
	render_list += span_warning(LANG("manual.lycan_guide_aerosolized_silver", null))
	render_list += span_warning(LANG("manual.lycan_guide_pacify", null))

	var/output = jointext(render_list, "")

	to_chat(user, custom_boxed_message("blue_box", output), trailing_newline = FALSE, type = MESSAGE_TYPE_INFO)

#undef BEAST_FORM_EXPOSITION_LINK

/// Thick lycan skin blocks needles. A medic can manually suture an existing wound.
/obj/item/stack/medical/suture/can_heal(mob/living/patient, mob/living/user, healed_zone, silent = FALSE)
	if(!HAS_TRAIT_FROM(patient, TRAIT_LUPINE, SPECIES_TRAIT))
		return ..()

	var/injection_flags = INJECT_CHECK_IGNORE_SPECIES
	if(!silent)
		injection_flags |= INJECT_TRY_SHOW_ERROR_MESSAGE
	return patient.try_inject(user, healed_zone, injection_flags)
