/obj/item/gun/energy
	selfcharge = TRUE

// Recharge-subtype energy guns already recharge themselves via attempt_reload() and empty when dropped.
/obj/item/gun/energy/recharge
	selfcharge = FALSE

// Cyborg-cell weapons draw directly from the cyborg's internal cell in recharge_newshot().
/obj/item/gun/energy/laser/cyborg
	selfcharge = FALSE

/obj/item/gun/energy/e_gun/advtaser/cyborg
	selfcharge = FALSE

/obj/item/gun/energy/e_gun/advtaser/cyborg/secborg
	selfcharge = TRUE

/obj/item/gun/energy/disabler/cyborg
	selfcharge = FALSE

/obj/item/gun/energy/printer
	selfcharge = FALSE

/obj/item/gun/energy/plasmacutter/brg
	selfcharge = FALSE

// Override modular carbine's explicit selfcharge = FALSE so all non-cyborg energy weapons self-charge.
/obj/item/gun/energy/modular_laser_rifle/carbine
	selfcharge = TRUE

/obj/item/gun/energy/New(loc, ...)
	if(use_cyborg_cell)
		selfcharge = FALSE
	return ..()

/obj/item/gun/energy/laser/New(loc, ...)
	if(type == /obj/item/gun/energy/laser || type == /obj/item/gun/energy/laser/carbine)
		selfcharge = TRUE
		charge_delay = 15
		projectile_damage_multiplier *= 0.8
	return ..()

/obj/item/minigunpack/process(seconds_per_tick)
	. = ..()
	if(battery && battery.percent() < 100)
		battery.give(STANDARD_ENERGY_GUN_SELF_CHARGE_RATE * seconds_per_tick)

/obj/item/gun/energy/laser/proc/filter_tianguan_laser_recipes(list/recipes)
	// Slapcrafting elements share the recipe list across standard carbines.
	var/static/list/filtered_recipes
	filtered_recipes ||= recipes - /datum/crafting_recipe/laser/hellgun
	return filtered_recipes

/datum/crafting_recipe/laser/hellgun
	abstract_type = /datum/crafting_recipe/laser/hellgun

/datum/supply_pack/goody/hell_single
	contains = null

/obj/item/weaponcrafting/gunkit/hellgun/Initialize(mapload)
	. = ..()
	return INITIALIZE_HINT_QDEL
