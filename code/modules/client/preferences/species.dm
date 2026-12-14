/// Species preference
/datum/preference/choiced/species
	savefile_identifier = PREFERENCE_CHARACTER
	savefile_key = "species"
	priority = PREFERENCE_PRIORITY_SPECIES
	randomize_by_default = FALSE

/datum/preference/choiced/species/deserialize(input, datum/preferences/preferences)
	var/datum/species/selected
	if(ispath(input, /datum/species) && (input in get_choices()))
		selected = input
	else
		selected = GLOB.species_list[sanitize_inlist(input, get_choices_serialized(), SPECIES_HUMAN)]
	if(selected::tianguan_stars_only && !can_choose_star_species(preferences))
		return /datum/species/human
	return selected

/datum/preference/choiced/species/proc/can_choose_star_species(datum/preferences/preferences)
	if(!GLOB.tianguan_star_restrictions || !preferences)
		return TRUE
	return istype(preferences.parent, /client) && SSplayer_ranks.is_tianguan_star(preferences.parent)

/datum/preference/choiced/species/serialize(input)
	var/datum/species/species = input
	return initial(species.id)

/datum/preference/choiced/species/create_default_value()
	return /datum/species/human

/datum/preference/choiced/species/create_random_value(datum/preferences/preferences)
	var/list/choices = get_choices()
	if(!can_choose_star_species(preferences))
		choices = choices.Copy()
		for(var/datum/species/possible as anything in get_choices())
			if(possible::tianguan_stars_only)
				choices -= possible
	return pick(choices)

/datum/preference/choiced/species/init_possible_values()
	var/list/values = list()

	for (var/species_id in get_selectable_species())
		values += GLOB.species_list[species_id]

	//SKYRAT EDIT ADDITION
	for (var/species_id in get_customizable_races())
		values += GLOB.species_list[species_id]
	//SKYRAT EDIT END

	return values

/datum/preference/choiced/species/apply_to_human(mob/living/carbon/human/target, value, datum/preferences/preferences)
	target.set_species(value, icon_update = FALSE, pref_load = FALSE, override_features = preferences?.features.Copy(), override_mutantparts = preferences?.mutant_bodyparts.Copy(), override_markings = preferences?.body_markings.Copy()) // SKYRAT EDIT - Customization


/datum/preference/choiced/species/compile_constant_data()
	var/list/data = list()

	for (var/species_id in (get_selectable_species() + get_customizable_races())) //SKYRAT EDIT CHANGE
		var/species_type = GLOB.species_list[species_id]
		var/datum/species/species = GLOB.species_prototypes[species_type]

		data[species_id] = list()
		data[species_id]["name"] = species.name
		// ZH EDIT START - i18n - 物种描述/背景反查（常量 asset 绕过 P1，在此整串/逐段反查；译文进目录即生效）
		data[species_id]["desc"] = lang_reverse_text_or_list(species.get_species_description()) // ORIGINAL: data[species_id]["desc"] = species.get_species_description()
		data[species_id]["lore"] = lang_reverse_string_list(species.get_species_lore()) // ORIGINAL: data[species_id]["lore"] = species.get_species_lore()
		// ZH EDIT END
		data[species_id]["icon"] = sanitize_css_class_name(species.name)
		data[species_id]["use_skintones"] = (TRAIT_USES_SKINTONES in species.inherent_traits)
		data[species_id]["sexes"] = species.sexes
		data[species_id]["enabled_features"] = species.get_features()
		data[species_id]["perks"] = lang_reverse_perks(species.get_species_perks(), species) // ZH EDIT - i18n: 反查特征 name/description + 物种名整词替换。ORIGINAL: data[species_id]["perks"] = species.get_species_perks()
		data[species_id]["diet"] =  species.get_species_diet()
		data[species_id]["tianguan_stars_only"] = species.tianguan_stars_only
		data[species_id]["sort_bottom"] = species.sort_bottom //BUBBER EDIT ADDITION: Do we sort the species to the bottom?

	return data
