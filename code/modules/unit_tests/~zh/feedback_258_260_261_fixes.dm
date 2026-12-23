/datum/unit_test/feedback_258_dullahan_hearing/Run()
	var/turf/base_turf = run_loc_floor_bottom_left
	var/mob/living/carbon/human/consistent/dullahan = allocate(/mob/living/carbon/human/consistent, base_turf)
	var/mob/living/carbon/human/consistent/speaker = allocate(/mob/living/carbon/human/consistent, base_turf)

	// 1. Spawning / switching to Dullahan with custom ears in preferences must keep chest-mounted
	// dullahan ears rather than swapping to head-zoned mutant ears that get dropped with the head.
	var/list/custom_mutantparts = list(
		"ears" = list(MUTANT_INDEX_NAME = "Cat, normal", MUTANT_INDEX_COLOR_LIST = list("#FFFFFF", "#FFFFFF", "#FFFFFF")),
	)
	dullahan.set_species(/datum/species/dullahan, icon_update = FALSE, pref_load = FALSE, override_mutantparts = custom_mutantparts)

	var/obj/item/organ/ears/dullahan_ears = dullahan.get_organ_slot(ORGAN_SLOT_EARS)
	TEST_ASSERT(istype(dullahan_ears, /obj/item/organ/ears/dullahan), "Dullahan with custom ear prefs must retain /obj/item/organ/ears/dullahan, got [dullahan_ears?.type || "null"].")
	TEST_ASSERT_EQUAL(dullahan_ears.zone, BODY_ZONE_CHEST, "Dullahan ears must remain in BODY_ZONE_CHEST.")
	TEST_ASSERT(!HAS_TRAIT(dullahan, TRAIT_DEAF), "Dullahan must not have TRAIT_DEAF after species gain with custom ears.")
	TEST_ASSERT_NULL(dullahan.get_bodypart(BODY_ZONE_HEAD), "Dullahan body should have detached its head.")

	// 2. Switching to Dullahan from a mob that already holds /obj/item/organ/ears/mutant in its head
	// must install chest-mounted dullahan ears before dropping the head.
	var/mob/living/carbon/human/consistent/converted = allocate(/mob/living/carbon/human/consistent, base_turf)
	var/obj/item/organ/ears/mutant/preexisting_ears = new()
	preexisting_ears.Insert(converted, special = TRUE, movement_flags = DELETE_IF_REPLACED)
	converted.set_species(/datum/species/dullahan)
	TEST_ASSERT(istype(converted.get_organ_slot(ORGAN_SLOT_EARS), /obj/item/organ/ears/dullahan), "Converted Dullahan must replace pre-existing head mutant ears with chest dullahan ears.")
	TEST_ASSERT(!HAS_TRAIT(converted, TRAIT_DEAF), "Converted Dullahan must not become deaf after detaching its head.")

	// 3. LOOC listener resolution via mob_only_listeners() must resolve the dullahan head relay back to the dullahan mob.
	var/list/looc_hearers = mob_only_listeners(get_hearers_in_view(LOOC_RANGE, speaker))
	TEST_ASSERT(dullahan in looc_hearers, "Dullahan holding their head relay must be resolved by mob_only_listeners() for LOOC.")

/datum/unit_test/feedback_260_lycan_underwear_preserve/Run()
	var/turf/base_turf = run_loc_floor_bottom_left
	var/mob/living/carbon/human/consistent/cursekin = allocate(/mob/living/carbon/human/consistent, base_turf)

	var/underwear_name
	var/underwear_type
	for(var/key in SSaccessories.underwear_list)
		var/datum/sprite_accessory/clothing/underwear/acc = SSaccessories.underwear_list[key]
		if(acc?.briefs_obj)
			underwear_name = key
			underwear_type = acc.briefs_obj
			break
	var/bra_name
	var/bra_type
	for(var/key in SSaccessories.bra_list)
		var/datum/sprite_accessory/clothing/bra/acc = SSaccessories.bra_list[key]
		if(acc?.bra_obj)
			bra_name = key
			bra_type = acc.bra_obj
			break
	TEST_ASSERT_NOTNULL(underwear_type, "Expected at least one underwear accessory with briefs_obj.")
	TEST_ASSERT_NOTNULL(bra_type, "Expected at least one bra accessory with bra_obj.")

	// Equip initial underwear via normal preference application.
	cursekin.underwear = underwear_name
	cursekin.bra = bra_name
	cursekin.undershirt = "Nude"
	cursekin.socks = "Nude"
	SEND_SIGNAL(cursekin, COMSIG_HUMAN_PREFS_APPLIED)
	var/obj/item/clothing/underwear/initial_briefs = cursekin.w_underwear
	var/obj/item/clothing/underwear/initial_bra = cursekin.w_bra
	TEST_ASSERT(istype(initial_briefs, underwear_type), "Initial preference apply should equip briefs.")
	TEST_ASSERT(istype(initial_bra, bra_type), "Initial preference apply should equip bra.")

	// Simulate Cursekin -> Lycan slot preference load (Lycan IC has no underwear) under TRAIT_PRESERVE_WORN_UNDERWEAR.
	ADD_TRAIT(cursekin, TRAIT_PRESERVE_WORN_UNDERWEAR, TRAIT_SOURCE_UNIT_TESTS)
	cursekin.underwear = "Nude"
	cursekin.bra = "Nude"
	SEND_SIGNAL(cursekin, COMSIG_HUMAN_PREFS_APPLIED)
	REMOVE_TRAIT(cursekin, TRAIT_PRESERVE_WORN_UNDERWEAR, TRAIT_SOURCE_UNIT_TESTS)

	TEST_ASSERT_EQUAL(cursekin.w_underwear, initial_briefs, "Transforming into Lycan must not drop or replace worn briefs.")
	TEST_ASSERT_EQUAL(cursekin.w_bra, initial_bra, "Transforming into Lycan must not drop or replace worn bra.")
	var/floor_underwear_count = 0
	for(var/obj/item/clothing/underwear/dropped in base_turf)
		floor_underwear_count++
	TEST_ASSERT_EQUAL(floor_underwear_count, 0, "Transforming must not drop any underwear items on the ground.")

	// Simulate naked Cursekin transforming back: must not spawn free underwear out of thin air.
	cursekin.dropItemToGround(initial_briefs, force = TRUE)
	cursekin.dropItemToGround(initial_bra, force = TRUE)
	qdel(initial_briefs)
	qdel(initial_bra)
	ADD_TRAIT(cursekin, TRAIT_PRESERVE_WORN_UNDERWEAR, TRAIT_SOURCE_UNIT_TESTS)
	cursekin.underwear = underwear_name
	cursekin.bra = bra_name
	SEND_SIGNAL(cursekin, COMSIG_HUMAN_PREFS_APPLIED)
	REMOVE_TRAIT(cursekin, TRAIT_PRESERVE_WORN_UNDERWEAR, TRAIT_SOURCE_UNIT_TESTS)
	TEST_ASSERT_NULL(cursekin.w_underwear, "Transforming back while naked must not spawn free briefs from prefs.")
	TEST_ASSERT_NULL(cursekin.w_bra, "Transforming back while naked must not spawn free bra from prefs.")

/datum/unit_test/feedback_261_mod_hardlight_poweroff/Run()
	var/turf/base_turf = run_loc_floor_bottom_left
	var/mob/living/carbon/human/consistent/wearer = allocate(/mob/living/carbon/human/consistent, base_turf)

	var/datum/sprite_accessory/tails/tail_acc
	for(var/key in SSaccessories.sprite_accessories["tail"])
		var/datum/sprite_accessory/tails/candidate = SSaccessories.sprite_accessories["tail"][key]
		if(istype(candidate) && candidate.use_custom_mod_icon && candidate.factual)
			tail_acc = candidate
			break
	TEST_ASSERT_NOTNULL(tail_acc, "Expected a hardlight-eligible tail sprite accessory.")

	var/obj/item/mod/control/pre_equipped/standard/mod = allocate(/obj/item/mod/control/pre_equipped/standard, base_turf)
	TEST_ASSERT(wearer.equip_to_slot_if_possible(mod, ITEM_SLOT_BACK, qdel_on_fail = FALSE, disable_warning = TRUE), "Wearer should equip standard MODsuit.")
	TEST_ASSERT(mod.theme?.hardlight, "Standard MODsuit theme should support hardlight.")

	// Deployed & sealed: hardlight overlay must be active on species accessories.
	mod.quick_activation()
	TEST_ASSERT(mod.active, "MODsuit should be active after quick_activation().")
	TEST_ASSERT(tail_acc.mod_overlay_active(wearer), "Hardlight overlay must be active while MODsuit chestplate is sealed.")

	// Simulate shutdown sequence: activating=TRUE while power turns off and chestplate unseals.
	mod.activating = TRUE
	mod.control_activation(is_on = FALSE)
	mod.seal_part(wearer.wear_suit, is_sealed = FALSE)
	TEST_ASSERT(!tail_acc.mod_overlay_active(wearer), "Hardlight overlay must turn off immediately when chestplate unseals during power-off, even while activating is still TRUE.")
	mod.activating = FALSE
	TEST_ASSERT(!tail_acc.mod_overlay_active(wearer), "Hardlight overlay must stay off after MODsuit power-off completes.")

	// Also verify bodypart overlay render cache key differs between sealed (hardlight on) and unsealed (hardlight off).
	var/datum/bodypart_overlay/mutant/overlay = new()
	overlay.sprite_datum = tail_acc
	overlay.modsuit_affected = TRUE
	var/obj/item/bodypart/chest = wearer.get_bodypart(BODY_ZONE_CHEST)
	var/list/off_key = overlay.icon_render_key(chest)
	mod.seal_part(wearer.wear_suit, is_sealed = TRUE)
	var/list/on_key = overlay.icon_render_key(chest)
	TEST_ASSERT_NOTEQUAL(off_key.Join("|"), on_key.Join("|"), "Mutant bodypart overlay render cache key must differ between MOD hardlight on and off.")
	mod.seal_part(wearer.wear_suit, is_sealed = FALSE)
	var/list/off_key_again = overlay.icon_render_key(chest)
	TEST_ASSERT_EQUAL(off_key.Join("|"), off_key_again.Join("|"), "Mutant bodypart overlay render cache key must return to unsealed key after MOD power-off.")
	qdel(overlay)
