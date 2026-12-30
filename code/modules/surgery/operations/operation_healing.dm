/// Allow brute healing operation
#define BRUTE_SURGERY (1<<0)
/// Allow burn healing operation
#define BURN_SURGERY (1<<1)
/// Allow combo healing operation
#define COMBO_SURGERY (1<<2)

/datum/surgery_operation/basic/tend_wounds
	name = "tend wounds"
	rnd_name = "Tend Wounds"
	desc = "Perform superficial wound care on a patient's bruises and burns."
	implements = list(
		TOOL_HEMOSTAT = 1,
		TOOL_SCREWDRIVER = 1.5,
		TOOL_WIRECUTTER = 1.67,
		/obj/item/pen = 1.8,
	)
	time = 2.5 SECONDS
	operation_flags = OPERATION_LOOPING | OPERATION_IGNORE_CLOTHES
	success_sound = 'sound/items/handling/surgery/retractor2.ogg'
	failure_sound = 'sound/items/handling/surgery/organ2.ogg'
	required_biotype = MOB_ORGANIC|MOB_HUMANOID
	required_bodytype = NONE
	any_surgery_states_required = ALL_SURGERY_SKIN_STATES
	replaced_by = /datum/surgery_operation/basic/tend_wounds/upgraded
	/// Radial slice datums for every healing option we can provide
	VAR_PRIVATE/list/cached_healing_options
	/// Bitflag of which healing types this operation can perform
	var/can_heal = BRUTE_SURGERY | BURN_SURGERY
	/// Flat amount of healing done per operation
	var/healing_amount = 5
	/// The amount of damage healed scales based on how much damage the patient has times this multiplier
	var/healing_multiplier = 0.07

/datum/surgery_operation/basic/tend_wounds/all_required_strings()
	return ..() + list("the patient must have brute or burn damage")

/datum/surgery_operation/basic/tend_wounds/state_check(mob/living/patient)
	return patient.get_brute_loss() > 0 || patient.get_fire_loss() > 0

/datum/surgery_operation/basic/tend_wounds/get_default_radial_image()
	return image(/obj/item/storage/medkit)

/datum/surgery_operation/basic/tend_wounds/get_radial_options(mob/living/patient, obj/item/tool, operating_zone)
	var/list/options = list()

	if(can_heal & COMBO_SURGERY)
		var/datum/radial_menu_choice/all_healing = LAZYACCESS(cached_healing_options, "[COMBO_SURGERY]")
		if(!all_healing)
			all_healing = new()
			all_healing.image = image(/obj/item/storage/medkit/advanced)
			all_healing.name = "tend bruises and burns"
			all_healing.info = "Heal a patient's superficial bruises, cuts, and burns."
			LAZYSET(cached_healing_options, "[COMBO_SURGERY]", all_healing)

		options[all_healing] = list(
			"[OPERATION_ACTION]" = "heal",
			"[OPERATION_BRUTE_HEAL]" = healing_amount,
			"[OPERATION_BURN_HEAL]" = healing_amount,
			"[OPERATION_BRUTE_MULTIPLIER]" = healing_multiplier,
			"[OPERATION_BURN_MULTIPLIER]" = healing_multiplier,
		)

	if((can_heal & BRUTE_SURGERY) && patient.get_brute_loss() > 0)
		var/datum/radial_menu_choice/brute_healing = LAZYACCESS(cached_healing_options, "[BRUTE_SURGERY]")
		if(!brute_healing)
			brute_healing = new()
			brute_healing.image = image(/obj/item/storage/medkit/brute)
			brute_healing.name = "tend bruises"
			brute_healing.info = "Heal a patient's superficial bruises and cuts."
			LAZYSET(cached_healing_options, "[BRUTE_SURGERY]", brute_healing)

		options[brute_healing] = list(
			"[OPERATION_ACTION]" = "heal",
			"[OPERATION_BRUTE_HEAL]" = healing_amount,
			"[OPERATION_BRUTE_MULTIPLIER]" = healing_multiplier,
		)

	if((can_heal & BURN_SURGERY) && patient.get_fire_loss() > 0)
		var/datum/radial_menu_choice/burn_healing = LAZYACCESS(cached_healing_options, "[BURN_SURGERY]")
		if(!burn_healing)
			burn_healing = new()
			burn_healing.image = image(/obj/item/storage/medkit/fire)
			burn_healing.name = "tend burns"
			burn_healing.info = "Heal a patient's superficial burns."
			LAZYSET(cached_healing_options, "[BURN_SURGERY]", burn_healing)

		options[burn_healing] = list(
			"[OPERATION_ACTION]" = "heal",
			"[OPERATION_BURN_HEAL]" = healing_amount,
			"[OPERATION_BURN_MULTIPLIER]" = healing_multiplier,
		)

	return options

/datum/surgery_operation/basic/tend_wounds/can_loop(mob/living/patient, mob/living/operating_on, mob/living/surgeon, tool, list/operation_args)
	. = ..()
	if(!.)
		return FALSE
	var/brute_heal = operation_args[OPERATION_BRUTE_HEAL] > 0
	var/burn_heal = operation_args[OPERATION_BURN_HEAL] > 0
	if(brute_heal && burn_heal)
		return patient.get_brute_loss() > 0 || patient.get_fire_loss() > 0
	else if(brute_heal)
		return patient.get_brute_loss() > 0
	else if(burn_heal)
		return patient.get_fire_loss() > 0
	return FALSE

/datum/surgery_operation/basic/tend_wounds/on_preop(mob/living/patient, mob/living/surgeon, tool, list/operation_args)
	// ZH EDIT CHANGE START - I18N
	var/brute_heal = operation_args[OPERATION_BRUTE_HEAL] > 0
	var/burn_heal = operation_args[OPERATION_BURN_HEAL] > 0
	var/wound_key
	if(brute_heal && burn_heal)
		wound_key = "wounds"
	else if(brute_heal)
		wound_key = "bruises"
	else //why are you trying to 0,0...?
		wound_key = "burns"
	display_results(
		surgeon,
		patient,
		span_notice(LANG("manual.tend_wounds_preop_self_[wound_key]", list(patient))),
		span_notice(LANG("manual.tend_wounds_preop_other_[wound_key]", list(surgeon, patient))),
		span_notice(LANG("manual.tend_wounds_preop_other_[wound_key]", list(surgeon, patient))),
	)
	display_pain(patient, LANG("manual.tend_wounds_pain_[wound_key]", null))
	// ZH EDIT CHANGE END

/// Returns a string letting the surgeon know roughly how much longer the surgery is estimated to take at the going rate
/datum/surgery_operation/basic/tend_wounds/proc/get_progress(mob/living/surgeon, mob/living/patient, brute_healed, burn_healed)
	var/estimated_remaining_steps = 0
	if(brute_healed > 0)
		estimated_remaining_steps = max(0, (patient.get_brute_loss() / brute_healed))
	if(burn_healed > 0)
		estimated_remaining_steps = max(estimated_remaining_steps, (patient.get_fire_loss() / burn_healed)) // whichever is higher between brute or burn steps

	// ZH EDIT CHANGE START - I18N
	var/progress_text = ""

	if(show_stats(surgeon, patient))
		if(brute_healed > 0 && patient.get_brute_loss() > 0)
			progress_text += LANG("manual.tend_wounds_remaining_brute", list(patient.get_brute_loss()))
		if(burn_healed > 0 && patient.get_fire_loss() > 0)
			progress_text += LANG("manual.tend_wounds_remaining_burn", list(patient.get_fire_loss()))
		return progress_text

	var/dmg_kind = (brute_healed > 0 && burn_healed > 0) ? "combo" : (brute_healed > 0 ? "brute" : "burn")
	switch(estimated_remaining_steps)
		if(-INFINITY to 1)
			return ""
		if(1 to 3)
			progress_text += LANG("manual.tend_wounds_prog_1_[dmg_kind]", null)
		if(3 to 6)
			progress_text += LANG("manual.tend_wounds_prog_2_[dmg_kind]", null)
		if(6 to 9)
			progress_text += LANG("manual.tend_wounds_prog_3_[dmg_kind]", list(patient.p_their()))
		if(9 to 12)
			progress_text += LANG("manual.tend_wounds_prog_4", null)
		if(12 to 15)
			progress_text += LANG("manual.tend_wounds_prog_5_[dmg_kind]", list(patient.p_they(), patient.p_s()))
		if(15 to INFINITY)
			progress_text += LANG("manual.tend_wounds_prog_6_[dmg_kind]", list(patient.p_their()))

	return progress_text
	// ZH EDIT CHANGE END

/// Checks whether we show precise damage stats during the surgery
/datum/surgery_operation/basic/tend_wounds/proc/show_stats(mob/living/surgeon, mob/living/patient)
	if(surgeon.is_holding_item_of_type(/obj/item/healthanalyzer))
		return TRUE
	for(var/obj/machinery/vitals_reader/vitals in view(4, patient))
		if(vitals.patient == patient)
			return TRUE
#ifdef DMRUN
	if(dmrun_cell_movement_enabled())
		for(var/obj/machinery/computer/operating/op_pc in range(2, patient))
			if(op_pc.table?.patient == patient && dmrun_pixel_dist(patient, op_pc) <= DMRUN_MELEE_REACH_PX + 16)
				return TRUE
	else
		for(var/obj/machinery/computer/operating/op_pc in range(1, patient))
			if(op_pc.table?.patient == patient)
				return TRUE
#else
	for(var/obj/machinery/computer/operating/op_pc in range(1, patient))
		if(op_pc.table?.patient == patient)
			return TRUE
#endif
	for(var/obj/item/mod/control/modsuit in surgeon.get_equipped_items())
		if(modsuit.active && istype(modsuit.selected_module, /obj/item/mod/module/health_analyzer))
			return TRUE
	return FALSE

/datum/surgery_operation/basic/tend_wounds/on_success(mob/living/patient, mob/living/surgeon, tool, list/operation_args)
	var/brute_healed = operation_args[OPERATION_BRUTE_HEAL]
	var/burn_healed = operation_args[OPERATION_BURN_HEAL]

	var/dead_multiplier = patient.stat == DEAD ? 0.2 : 1.0
	var/accessibility_modifier = 1.0
	var/clothed = !patient.is_location_accessible(BODY_ZONE_CHEST, IGNORED_OPERATION_CLOTHING_SLOTS)
	if(clothed)
		accessibility_modifier = 0.55

	var/brute_multiplier = operation_args[OPERATION_BRUTE_MULTIPLIER] * dead_multiplier * accessibility_modifier
	var/burn_multiplier = operation_args[OPERATION_BURN_MULTIPLIER] * dead_multiplier * accessibility_modifier

	brute_healed += round(patient.get_brute_loss() * brute_multiplier, DAMAGE_PRECISION)
	burn_healed += round(patient.get_fire_loss() * burn_multiplier, DAMAGE_PRECISION)

	patient.heal_bodypart_damage(brute_healed, burn_healed)

	// ZH EDIT CHANGE START - I18N
	var/progress_suffix = get_progress(surgeon, patient, brute_healed, burn_healed)
	var/user_msg = clothed \
		? LANG("manual.tend_wounds_success_self_clothed", list(patient, patient.p_they(), patient.p_have(), progress_suffix)) \
		: LANG("manual.tend_wounds_success_self", list(patient, progress_suffix))
	var/target_msg = clothed \
		? LANG("manual.tend_wounds_success_other_clothed", list(surgeon, patient, surgeon.p_they(), patient.p_they(), patient.p_have())) \
		: LANG("manual.tend_wounds_success_other", list(surgeon, patient))
	// ZH EDIT CHANGE END

	if(HAS_MIND_TRAIT(surgeon, TRAIT_MORBID) && patient.stat != DEAD) //Morbid folk don't care about tending the dead as much as tending the living
		surgeon.add_mood_event("morbid_tend_wounds", /datum/mood_event/morbid_tend_wounds)

	display_results(
		surgeon,
		patient,
		span_notice(user_msg),
		span_notice(target_msg),
		span_notice(target_msg),
	)

/datum/surgery_operation/basic/tend_wounds/on_failure(mob/living/patient, mob/living/surgeon, tool, list/operation_args)
	display_results(
		surgeon,
		patient,
		span_warning(LANG("manual.tend_wounds_fail_self", null)), // ZH EDIT CHANGE - I18N
		span_warning(LANG("manual.tend_wounds_fail_other", list(surgeon))), // ZH EDIT CHANGE - I18N
		span_notice(LANG("manual.tend_wounds_success_other", list(surgeon, patient))), // ZH EDIT CHANGE - I18N
		target_detailed = TRUE,
	)
	var/brute_dealt = operation_args[OPERATION_BRUTE_HEAL] * 0.8
	var/burn_dealt = operation_args[OPERATION_BURN_HEAL] * 0.8
	var/brute_multiplier = operation_args[OPERATION_BRUTE_MULTIPLIER] * 0.5
	var/burn_multiplier = operation_args[OPERATION_BURN_MULTIPLIER] * 0.5

	brute_dealt += round(patient.get_brute_loss() * brute_multiplier, 0.1)
	burn_dealt += round(patient.get_fire_loss() * burn_multiplier, 0.1)

	patient.take_bodypart_damage(brute_dealt, burn_dealt, wound_bonus = CANT_WOUND)

/datum/surgery_operation/basic/tend_wounds/upgraded
	rnd_name = parent_type::rnd_name + "+"
	operation_flags = parent_type::operation_flags | OPERATION_LOCKED
	replaced_by = /datum/surgery_operation/basic/tend_wounds/upgraded/master
	healing_multiplier = 0.1

/datum/surgery_operation/basic/tend_wounds/upgraded/master
	rnd_name = parent_type::rnd_name + "+"
	replaced_by = /datum/surgery_operation/basic/tend_wounds/combo/upgraded/master
	healing_multiplier = 0.2

/datum/surgery_operation/basic/tend_wounds/combo
	rnd_name = "Advanced Tend Wounds"
	operation_flags = parent_type::operation_flags | OPERATION_LOCKED
	replaced_by = /datum/surgery_operation/basic/tend_wounds/combo/upgraded
	can_heal = COMBO_SURGERY
	healing_amount = 3
	time = 1 SECONDS

/datum/surgery_operation/basic/tend_wounds/combo/upgraded
	rnd_name = parent_type::rnd_name + "+"
	operation_flags = parent_type::operation_flags | OPERATION_LOCKED
	replaced_by = /datum/surgery_operation/basic/tend_wounds/combo/upgraded/master
	healing_multiplier = 0.1

/datum/surgery_operation/basic/tend_wounds/combo/upgraded/master
	rnd_name = parent_type::rnd_name + "+"
	healing_amount = 1
	healing_multiplier = 0.4

#undef BRUTE_SURGERY
#undef BURN_SURGERY
#undef COMBO_SURGERY
