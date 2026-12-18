/obj/item/clothing/suit/costume/samurai/reinforced
	name = "reinforced samurai armor"
	desc = "Heavy armor built from forged plates over a leather lining."
	body_parts_covered = CHEST | GROIN | ARMS
	armor_type = /datum/armor/reinforced_samurai
	resistance_flags = FIRE_PROOF
	slowdown = 0.5
	material_flags = MATERIAL_EFFECTS | MATERIAL_ADD_PREFIX | MATERIAL_COLOR | MATERIAL_AFFECT_STATISTICS

/obj/item/clothing/suit/costume/samurai/reinforced/Initialize(mapload)
	. = ..()
	allowed = allowed + list(/obj/item/melee/forged_reagent_weapon, /obj/item/katana)
	AddComponent(/datum/component/reagent_imbued/clothing, \
		list(FORGE_EFFECT_ARMOR = /datum/armor/smithing_oil_armor_bonus), \
		integrity = REAGENT_INJECT_ARMOR_FAILURE_PERCENT, \
		set_slot = ITEM_SLOT_OCLOTHING, \
		reagent_integrity_loss_factor = REAGENT_INTEGRITY_DAMAGE_ARMOR_AMOUNT, \
		reagent_integrity_loss_random = REAGENT_INTEGRITY_DAMAGE_WEARABLE_RANDOM)
	AddComponent(/datum/component/forge_smithable, \
		FORGING_CLOTHING_REFORGING_MAX_QUALITY, \
		TRUE, \
		FORGING_CLOTHING_REFORGING_MAX_PERFECT_HITS, \
		FORGING_CLOTHING_REFORGING_MAX_BAD_HITS, \
		FORGING_CLOTHING_REFORGING_AVERAGE_WAIT, \
		perfection_effects = list(FORGE_EFFECT_ARMOR = /datum/armor/perfect_forged_armor_bonus), \
		incompletion_effects = list(FORGE_EFFECT_ARMOR, FORGE_EFFECT_DURABILITY))

/obj/item/clothing/suit/costume/samurai/reinforced/change_material_integrity(datum/material/material, amount, multiplier, removing = FALSE)
	blacksmithing_change_material_integrity(src, material, amount, multiplier, removing)

/obj/item/clothing/suit/costume/samurai/reinforced/change_material_strength(datum/material/material, mat_amount, multiplier, remove = FALSE)
	blacksmithing_change_material_strength(src, material, mat_amount, multiplier, remove)

/datum/armor/reinforced_samurai
	melee = 30
	bullet = 15
	laser = 10
	bio = 5
	fire = 50

/datum/crafting_bench_recipe/wearable/plate_armor/samurai
	recipe_name = "reinforced samurai armor"
	recipe_desc = "Heavy armor built from forged plates over a leather lining."
	recipe_requirements = list(
		/obj/item/stack/sheet/leather = 3,
		/obj/item/forging/complete/plate = 2,
	)
	resulting_item = /obj/item/clothing/suit/costume/samurai/reinforced
	time_to_assemble = 5 SECONDS
	relevant_skill_level = SKILL_LEVEL_EXPERT

/obj/structure/reagent_crafting_bench/New(loc, ...)
	if(/datum/crafting_bench_recipe/wearable/plate_armor/plate_vest in allowed_choices)
		allowed_choices = allowed_choices | /datum/crafting_bench_recipe/wearable/plate_armor/samurai
	return ..()

/obj/item/storage/belt/sheath/katana
	storage_type = /datum/storage/katana_sheath/tianguan

/datum/storage/katana_sheath/tianguan/New(atom/parent, max_slots, max_specific_storage, max_total_storage, rustle_sound, remove_rustle_sound)
	. = ..()
	set_holdable(list(/obj/item/katana, /obj/item/melee/forged_reagent_weapon/katana))
