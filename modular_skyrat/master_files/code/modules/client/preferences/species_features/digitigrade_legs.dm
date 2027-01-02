/// Legs
/datum/preference/choiced/digitigrade_legs
	savefile_key = "digitigrade_legs"
	savefile_identifier = PREFERENCE_CHARACTER
	category = PREFERENCE_CATEGORY_CHARACTER_BASICS
	priority = PREFERENCE_PRIORITY_BODYPARTS

/datum/preference/choiced/digitigrade_legs/create_default_value()
	return NORMAL_LEGS

/datum/preference/choiced/digitigrade_legs/init_possible_values()
	return list(NORMAL_LEGS, DIGITIGRADE_LEGS)

/datum/preference/choiced/digitigrade_legs/is_accessible(datum/preferences/preferences)
	return ..() && is_usable(preferences)

/**
 * Actually rendered. Slimmed down version of the logic in is_available() that actually works when spawning or drawing the character.
 *
 * Returns if feature value is usable.
 *
 * Arguments:
 * * preferences - The relevant character preferences.
 */
/datum/preference/choiced/digitigrade_legs/proc/is_usable(datum/preferences/preferences)
	var/datum/species/species_type = preferences.read_preference(/datum/preference/choiced/species)
	return initial(species_type.digitigrade_customization) == DIGITIGRADE_OPTIONAL

/datum/preference/choiced/digitigrade_legs/apply_to_human(mob/living/carbon/human/target, value, datum/preferences/preferences)
	if(!preferences || !is_usable(preferences))
		return FALSE

	var/old_value = target.dna.features[FEATURE_LEGS]
	if(value == old_value && ((value == DIGITIGRADE_LEGS) == !!(target.bodyshape & BODYSHAPE_DIGITIGRADE)))
		return FALSE

	target.dna.features[FEATURE_LEGS] = value

	if(value == DIGITIGRADE_LEGS)
		target.dna.species.try_make_digitigrade(target)
	else
		var/datum/species/species_prototype = GLOB.species_prototypes[target.dna.species.type]
		if(species_prototype)
			target.dna.species.bodypart_overrides = species_prototype.bodypart_overrides.Copy()
		else if(ispath(target.dna.species.type))
			var/datum/species/cursed_species_we_need_for_a_list = new target.dna.species.type
			target.dna.species.bodypart_overrides = cursed_species_we_need_for_a_list.bodypart_overrides.Copy()
			qdel(cursed_species_we_need_for_a_list)
	target.dna.species.replace_body(target, target.dna.species) // TODO: Replace this with something less stupidly expensive.
	target.update_body()

	// SPLURT EDIT START - Update underwear after leg type changes
	target.update_underwear_on_bodytype_change()
	// SPLURT EDIT END

	return TRUE
