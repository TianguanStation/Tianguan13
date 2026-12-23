/datum/species/dullahan/New()
	var/list/extra_inherent_traits = list(
		TRAIT_NOTHIRST
	)

	LAZYADD(inherent_traits, extra_inherent_traits)
	. = ..()

// Keep chest-mounted dullahan ears during customization regenerate_organs() so selecting
// custom ear sprites never swaps them for head-zoned mutant ears that drop with the head.
/obj/item/organ/ears/dullahan
	overrides_sprite_datum_organ_type = TRUE

