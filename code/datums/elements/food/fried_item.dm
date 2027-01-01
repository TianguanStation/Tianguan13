/// Items fried through the deep fryer.
/datum/element/fried_item
	/// List of colors to apply the element target.
	/// Each index corresponds to a different level.
	var/static/list/fried_colors

/datum/element/fried_item/Attach(datum/target, fry_time)
	. = ..()
	if(!isatom(target))
		return ELEMENT_INCOMPATIBLE

	if (isnull(fried_colors))
		fried_colors = list(
			color_transition_filter(COLOR_LIGHT_BROWN, SATURATION_OVERRIDE),
			color_transition_filter(COLOR_BROWNER_BROWN, SATURATION_OVERRIDE),
			color_transition_filter(COLOR_DARKER_BROWN, SATURATION_OVERRIDE),
			color_transition_filter(COLOR_BLACK, SATURATION_OVERRIDE),
		)

	var/atom/this_food = target
	var/already_fried = HAS_TRAIT(this_food, TRAIT_FOOD_FRIED)

	var/base_name = this_food.name
	var/static/list/fried_prefixes = list("lightly-fried ", "deep-fried ", "fried ")
	for(var/prefix in fried_prefixes)
		if(length(base_name) > length(prefix) && findtext(base_name, prefix, 1, length(prefix) + 1))
			base_name = copytext(base_name, length(prefix) + 1)
			break

	switch(fry_time)
		if(0 to FRYING_TIME_FRIED)
			if(!already_fried)
				this_food.add_atom_colour(fried_colors[1], FIXED_COLOUR_PRIORITY)
				this_food.name = "lightly-fried [base_name]"
				this_food.desc += " It's been lightly fried in a deep fryer."

		if(FRYING_TIME_FRIED to FRYING_TIME_PERFECT)
			if(!already_fried)
				this_food.add_atom_colour(fried_colors[2], FIXED_COLOUR_PRIORITY)
				this_food.name = "fried [base_name]"
				this_food.desc += " It's been fried, increasing its tastiness value by [rand(1, 75)]%."

		if(FRYING_TIME_PERFECT to FRYING_TIME_BURNT)
			if(!already_fried)
				this_food.add_atom_colour(fried_colors[3], FIXED_COLOUR_PRIORITY)
				this_food.name = "deep-fried [base_name]"
				this_food.desc += " Deep-fried to perfection."

		if(FRYING_TIME_BURNT to INFINITY)
			this_food.add_atom_colour(fried_colors[4], FIXED_COLOUR_PRIORITY)
			this_food.name = "\proper the physical manifestation of the very concept of fried foods"
			this_food.desc = "A heavily-fried... something. Who can tell anymore?"

	ADD_TRAIT(this_food, TRAIT_FOOD_FRIED, ELEMENT_TRAIT(type))
	// Already edible items will inherent these parameters
	// Otherwise, we will become edible.
	this_food.AddComponentFrom( \
		SOURCE_EDIBLE_FRIED, \
		/datum/component/edible, \
		bite_consumption = 2, \
		food_flags = FOOD_FINGER_FOOD, \
		junkiness = 10, \
		foodtypes = FRIED, \
	)
	SEND_SIGNAL(this_food, COMSIG_ITEM_FRIED, fry_time)

/datum/element/fried_item/Detach(atom/source, ...)
	for(var/color in fried_colors)
		source.remove_atom_colour(FIXED_COLOUR_PRIORITY, color)
	source.name = initial(source.name)
	source.desc = initial(source.desc)
	REMOVE_TRAIT(source, TRAIT_FOOD_FRIED, ELEMENT_TRAIT(type))
	source.RemoveComponentSource(SOURCE_EDIBLE_FRIED, /datum/component/edible)
	return ..()
