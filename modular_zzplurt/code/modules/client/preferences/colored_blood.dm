// In PREFS 1 - Togglable stuff
/datum/preference/toggle/custom_blood_color
	category = PREFERENCE_CATEGORY_SECONDARY_FEATURES
	savefile_identifier = PREFERENCE_CHARACTER
	savefile_key = "custom_blood_color"
	default_value = FALSE

/datum/preference/toggle/custom_blood_color/apply_to_human(mob/living/carbon/human/target, value, datum/preferences/preferences)
	return TRUE

// In PREFS 2 - Color of Blood itself
/datum/preference/color/blood_color
	priority = PREFERENCE_PRORITY_LATE_BODY_TYPE
	category = PREFERENCE_CATEGORY_SECONDARY_FEATURES
	savefile_identifier = PREFERENCE_CHARACTER
	savefile_key = "blood_color"

/datum/preference/color/blood_color/apply_to_human(mob/living/carbon/human/target, value, datum/preferences/preferences)
	if(!preferences?.read_preference(/datum/preference/toggle/custom_blood_color))
		if(target.dna?.blood_type?.base_blood_type)
			target.set_blood_type(target.dna.blood_type.base_blood_type)
		return TRUE
	var/datum/blood_type/current_blood = target.get_bloodtype()
	if(isnull(current_blood))
		return TRUE
	var/datum/blood_type/recolored = get_recolored_blood_type(current_blood, value)
	if(recolored)
		target.set_blood_type(recolored)
	return TRUE

/datum/preference/color/blood_color/is_accessible(datum/preferences/preferences)
	if (!..(preferences))
		return FALSE
	return preferences.read_preference(/datum/preference/toggle/custom_blood_color)

/datum/preference/color/blood_color/create_default_value()
	return BLOOD_COLOR_RED
