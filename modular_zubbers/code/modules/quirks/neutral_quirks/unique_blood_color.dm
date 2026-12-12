// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
//i dont enjoy this implementation, but we're also not going to figure out how to write a proper do-all replace_blood_type() without |some| help....

/datum/quirk/item_quirk/unique_blood_color
	name = "Blood Pigmentation"
	desc = "Your blood has a different colour than what your species usually has."
	gain_text = span_purple("Your flesh shifts in hue.")
	lose_text = span_purple("Your flesh returns to a natural look.")
	medical_record_text = "Patient has unusual blood pigmentation."
	value = 0
	icon = FA_ICON_DROPLET
	//this should only ever be a hex
	var/color_code = NONE
	var/datum/blood_type/new_blood = NONE
	//for removal, and having an un-appended type name
	var/datum/blood_type/old_blood = NONE

/datum/quirk_constant_data/uniquebloodcolor
	associated_typepath = /datum/quirk/item_quirk/unique_blood_color
	customization_options = list(
		/datum/preference/color/input_blood_color,
		/datum/preference/choiced/select_blood_color,
		)


/datum/quirk/item_quirk/unique_blood_color/add(client/client_source)
	var/mob/living/carbon/human/human_holder = quirk_holder
	//If you want to change the blood of a non-human mob, just varedit. It'll reset when changing species tho
	if(!istype(human_holder) || isnull(human_holder.dna?.blood_type))
		return
	var/datum/blood_type/current_blood = human_holder.dna.blood_type
	old_blood = current_blood.base_blood_type || current_blood
	var/selected_color = client_source?.prefs.read_preference(/datum/preference/choiced/select_blood_color) || "Custom"
	testing("selected_color is [selected_color]")
	if(selected_color != "Custom" && (selected_color in GLOB.custom_blood_colors))
		color_code = GLOB.custom_blood_colors[selected_color]
		testing("selected_color is not Custom")
	else
		color_code = client_source?.prefs.read_preference(/datum/preference/color/input_blood_color)
		testing("selected_color is Custom")
	color_code = sanitize_hexcolor(color_code)
	testing("color_code set to [color_code]")
	if(!color_code)
		return
	change_blood_color(quirked = human_holder, override = color_code)

/datum/quirk/item_quirk/unique_blood_color/remove()
	var/mob/living/carbon/human/human_holder = quirk_holder
	if (!istype(human_holder) || isnull(old_blood))
		return
	var/datum/blood_type/restored_blood = get_blood_type(old_blood.id) || old_blood
	human_holder.set_blood_type(restored_blood)
	human_holder.dna.species.exotic_bloodtype = initial(human_holder.dna.species.exotic_bloodtype)

//someone could turn this into a universal replace_blood() or something... but not me

/datum/quirk/item_quirk/unique_blood_color/proc/change_blood_color(datum/source, mob/living/carbon/human/quirked, override, update_cached_blood_dna_info)
	SIGNAL_HANDLER
	var/datum/blood_type/base_blood = old_blood || quirked.dna.blood_type?.base_blood_type || quirked.dna.blood_type
	if(isnull(base_blood))
		return
	var/normalized_override = sanitize_hexcolor(override)
	if(!normalized_override)
		return
	color_code = normalized_override
///Check if new blood color matches the mob's natural base blood color
	var/base_color = base_blood.get_color()
	if(istext(base_color) && lowertext(base_color) == lowertext(normalized_override))
		if(quirked.dna.blood_type == base_blood)
			to_chat(quirked, span_notice(LANG("datum.96a21ac3e9be3843", null)))
			remove_from_current_holder()
			WARNING("quirk 'unique_blood_color' automatically removed from [quirked.name]")
			return
		// Appearance custom_blood_color previously recolored it; quirk explicitly requested natural color
		quirked.set_blood_type(base_blood)
		return
///Making the new blood type
	new_blood = get_recolored_blood_type(base_blood, normalized_override)
	if(isnull(new_blood))
		return
	NOTICE("finalized new blood type [new_blood.id] for [quirked.name]")
	quirked.dna.species.exotic_bloodtype = new_blood.id
	quirked.set_blood_type(new_blood)


/datum/quirk/item_quirk/unique_blood_color/add_unique(client/client_source)
	if(QDELETED(src) || isnull(quirk_holder) || isnull(old_blood) || !color_code)
		return
	var/get_bloodtype_id = old_blood.name
	var/obj/item/clothing/accessory/dogtag/unique_blood/dogtag = new(quirk_holder, get_bloodtype_id, color_code)
	give_item_to_holder(dogtag, list(LOCATION_BACKPACK, LOCATION_HANDS), flavour_text = "Medical should probably see this...", notify_player = TRUE)
