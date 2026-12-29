/// Regression unit tests for Feedback Center fixes:
/// - #333: /atom/movable/screen/fullscreen/cursor_catcher mouse_opacity must be MOUSE_OPACITY_OPAQUE
/// - #334: safe_transfer_prefs_to() stray random tail/mutant organ cleanup after apply_prefs_to()
///         and /obj/item/organ/taur_body (+ serpentine) qdel runtime / leg-recreation guard

/datum/unit_test/feedback_334_safe_transfer_prefs_stray_tail

/datum/unit_test/feedback_334_safe_transfer_prefs_stray_tail/Run()
	var/datum/preferences/prefs = new(new /datum/client_interface)
	prefs.write_preference(GLOB.preference_entries[/datum/preference/choiced/species], SPECIES_MAMMAL)
	prefs.write_preference(GLOB.preference_entries[/datum/preference/toggle/mutant_toggle/tail], FALSE)
	prefs.write_preference(GLOB.preference_entries[/datum/preference/toggle/mutant_toggle/ears], FALSE)
	prefs.write_preference(GLOB.preference_entries[/datum/preference/toggle/mutant_toggle/snout], FALSE)

	var/mob/living/carbon/human/consistent/human = allocate(/mob/living/carbon/human/consistent)
	human.set_species(/datum/species/mammal)

	// Ensure physical mutant organs exist on the freshly spawned mammal (reproducing Ghost Cafe spawn)
	if(isnull(human.get_organ_slot(ORGAN_SLOT_EXTERNAL_TAIL)))
		var/obj/item/organ/tail/fluffy/stray_tail = new()
		stray_tail.Insert(human, special = TRUE, movement_flags = DELETE_IF_REPLACED)
	if(isnull(human.get_organ_slot(ORGAN_SLOT_EXTERNAL_SNOUT)))
		var/obj/item/organ/snout/stray_snout = new()
		stray_snout.Insert(human, special = TRUE, movement_flags = DELETE_IF_REPLACED)
	if(!istype(human.get_organ_slot(ORGAN_SLOT_EARS), /obj/item/organ/ears/mutant))
		var/obj/item/organ/ears/mutant/stray_ears = new()
		stray_ears.Insert(human, special = TRUE, movement_flags = DELETE_IF_REPLACED)

	TEST_ASSERT_NOTNULL(human.get_organ_slot(ORGAN_SLOT_EXTERNAL_TAIL), "Precondition: mammal must have a physical tail organ before pref transfer.")
	TEST_ASSERT_NOTNULL(human.get_organ_slot(ORGAN_SLOT_EXTERNAL_SNOUT), "Precondition: mammal must have a physical snout organ before pref transfer.")
	TEST_ASSERT(istype(human.get_organ_slot(ORGAN_SLOT_EARS), /obj/item/organ/ears/mutant), "Precondition: mammal must have mutant ears before pref transfer.")

	// Reproduce ghost_role/special(): apply_prefs_to() without species sets mutant_bodyparts[key] to "None"
	// while leaving the physical mutant organs attached.
	prefs.apply_prefs_to(human, icon_updates = TRUE, do_not_apply = typesof(/datum/preference/name, /datum/preference/choiced/species))
	TEST_ASSERT_EQUAL(human.dna.mutant_bodyparts[FEATURE_TAIL_GENERIC]?[MUTANT_INDEX_NAME], SPRITE_ACCESSORY_NONE, "Precondition: apply_prefs_to() sets dna.mutant_bodyparts[tail] to None.")
	TEST_ASSERT_NOTNULL(human.get_organ_slot(ORGAN_SLOT_EXTERNAL_TAIL), "Precondition: apply_prefs_to() alone leaves the stray physical tail organ attached.")

	var/obj/item/organ/heart/orig_heart = human.get_organ_slot(ORGAN_SLOT_HEART)
	TEST_ASSERT_NOTNULL(orig_heart, "Precondition: human must have a heart organ.")

	// Now run safe_transfer_prefs_to() as modular_skyrat's ghost_role/create() does.
	prefs.safe_transfer_prefs_to(human)

	TEST_ASSERT_NULL(human.get_organ_slot(ORGAN_SLOT_EXTERNAL_TAIL), "safe_transfer_prefs_to() must remove stray tail organ even when mutant_bodyparts[tail] was already None (#334).")
	TEST_ASSERT_NULL(human.get_organ_slot(ORGAN_SLOT_EXTERNAL_SNOUT), "safe_transfer_prefs_to() must remove stray snout organ even when mutant_bodyparts[snout] was already None (#334).")
	var/obj/item/organ/ears/final_ears = human.get_organ_slot(ORGAN_SLOT_EARS)
	TEST_ASSERT_NOTNULL(final_ears, "safe_transfer_prefs_to() must keep hearing ears after removing stray mutant ears (#334).")
	TEST_ASSERT_EQUAL(final_ears.type, /obj/item/organ/ears, "Standard hearing ears must replace stray mutant ears when ears preference is disabled (#334).")
	TEST_ASSERT_EQUAL(human.get_organ_slot(ORGAN_SLOT_HEART), orig_heart, "safe_transfer_prefs_to() must not delete unrelated internal organs.")

	// Positive case: enabling tail preference attaches the selected tail cleanly
	prefs.write_preference(GLOB.preference_entries[/datum/preference/toggle/mutant_toggle/tail], TRUE)
	prefs.write_preference(GLOB.preference_entries[/datum/preference/choiced/mutant_choice/tail], "Fox")
	prefs.safe_transfer_prefs_to(human)
	TEST_ASSERT_NOTNULL(human.get_organ_slot(ORGAN_SLOT_EXTERNAL_TAIL), "safe_transfer_prefs_to() must install the chosen tail organ when tail preference is enabled (#334).")
	TEST_ASSERT_EQUAL(human.dna.mutant_bodyparts[FEATURE_TAIL_GENERIC]?[MUTANT_INDEX_NAME], "Fox", "Selected tail preference must be reflected in dna.mutant_bodyparts.")

/datum/unit_test/feedback_334_taur_body_qdel_clean

/datum/unit_test/feedback_334_taur_body_qdel_clean/Run()
	// 1. Living removal must still cleanly restore the mob's original legs for both horselike and serpentine taurs
	var/mob/living/carbon/human/consistent/living_human = allocate(/mob/living/carbon/human/consistent)
	var/orig_left_type = living_human.get_bodypart(BODY_ZONE_L_LEG)?.type
	var/orig_right_type = living_human.get_bodypart(BODY_ZONE_R_LEG)?.type
	TEST_ASSERT_NOTNULL(orig_left_type, "Precondition: living human must have a left leg.")
	TEST_ASSERT_NOTNULL(orig_right_type, "Precondition: living human must have a right leg.")

	var/obj/item/organ/taur_body/horselike/living_horse = new()
	living_horse.Insert(living_human, special = TRUE)
	TEST_ASSERT(istype(living_human.get_bodypart(BODY_ZONE_L_LEG), /obj/item/bodypart/leg/left/taur), "Horselike taur insert must install taur left leg.")
	TEST_ASSERT(istype(living_human.get_bodypart(BODY_ZONE_R_LEG), /obj/item/bodypart/leg/right/taur), "Horselike taur insert must install taur right leg.")
	qdel(living_horse)
	TEST_ASSERT_EQUAL(living_human.get_bodypart(BODY_ZONE_L_LEG)?.type, orig_left_type, "Removing horselike taur from living human must restore original left leg.")
	TEST_ASSERT_EQUAL(living_human.get_bodypart(BODY_ZONE_R_LEG)?.type, orig_right_type, "Removing horselike taur from living human must restore original right leg.")

	var/obj/item/organ/taur_body/serpentine/living_naga = new()
	living_naga.Insert(living_human, special = TRUE)
	TEST_ASSERT(istype(living_human.get_bodypart(BODY_ZONE_L_LEG), /obj/item/bodypart/leg/left/taur), "Serpentine taur insert must install taur left leg.")
	qdel(living_naga)
	TEST_ASSERT_EQUAL(living_human.get_bodypart(BODY_ZONE_L_LEG)?.type, orig_left_type, "Removing serpentine taur from living human must restore original left leg.")
	TEST_ASSERT_EQUAL(living_human.get_bodypart(BODY_ZONE_R_LEG)?.type, orig_right_type, "Removing serpentine taur from living human must restore original right leg.")

	// 2. Deleting a human with /obj/item/organ/taur_body/horselike must not recreate legs or trigger stack traces
	var/mob/living/carbon/human/consistent/horse_victim = allocate(/mob/living/carbon/human/consistent)
	var/obj/item/organ/taur_body/horselike/horse_taur = new()
	horse_taur.Insert(horse_victim, special = TRUE)
	qdel(horse_victim)
	TEST_ASSERT(QDELETED(horse_victim), "Horselike taur human must qdel cleanly (#334).")
	TEST_ASSERT(QDELETED(horse_taur), "Horselike taur organ must qdel cleanly with its owner (#334).")

	// 3. Deleting a human with /obj/item/organ/taur_body/serpentine must not add /datum/element/footstep to a qdeleted datum
	var/mob/living/carbon/human/consistent/naga_victim = allocate(/mob/living/carbon/human/consistent)
	var/obj/item/organ/taur_body/serpentine/naga_taur = new()
	naga_taur.Insert(naga_victim, special = TRUE)
	qdel(naga_victim)
	TEST_ASSERT(QDELETED(naga_victim), "Serpentine taur human must qdel cleanly without footstep element runtime (#334).")
	TEST_ASSERT(QDELETED(naga_taur), "Serpentine taur organ must qdel cleanly with its owner (#334).")

/datum/unit_test/feedback_333_cursor_catcher_opacity

/datum/unit_test/feedback_333_cursor_catcher_opacity/Run()
	var/list/catcher_types = list(
		/atom/movable/screen/fullscreen/cursor_catcher,
		/atom/movable/screen/fullscreen/cursor_catcher/scope,
		/atom/movable/screen/fullscreen/cursor_catcher/scope/szot,
		/atom/movable/screen/fullscreen/cursor_catcher/kinesis,
		/atom/movable/screen/fullscreen/cursor_catcher/lock_on,
	)

	for(var/catcher_type in catcher_types)
		var/atom/movable/screen/fullscreen/cursor_catcher/catcher = allocate(catcher_type)
		TEST_ASSERT_EQUAL(catcher.mouse_opacity, MOUSE_OPACITY_OPAQUE, "[catcher_type] must initialize with MOUSE_OPACITY_OPAQUE (#333).")
