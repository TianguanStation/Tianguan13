// A slow-metabolizing inhibitor for the zombie infection.

#define ZOMBIE_BLOCKER_RATE_NO_INFECTION (1 / 1800)
#define ZOMBIE_BLOCKER_RATE_STAGE_ONE (1 / 1800)
#define ZOMBIE_BLOCKER_RATE_STAGE_TWO (1 / 1200)
#define ZOMBIE_BLOCKER_RATE_STAGE_THREE (1 / 600)

/datum/reagent/medicine/zombie_blocker
	name = "Stasisin"
	description = "A slow-metabolizing blocker for zombie infections. Clears Spaceacillin from the body. Stage one takes 30 minutes instead of 2, and stage two takes 20 minutes instead of 2; it has no effect in stage three. At 2u it causes an overdose that clears itself and deals mild toxin damage."
	color = "#D8A63D"
	metabolization_rate = ZOMBIE_BLOCKER_RATE_NO_INFECTION
	overdose_threshold = 2
	ph = 7.2
	chemical_flags = REAGENT_CAN_BE_SYNTHESIZED
	/// Set by overdose_start; the blocker is purged during the same life tick.
	var/purge_pending = FALSE

/datum/reagent/medicine/zombie_blocker/compute_metabolization(mob/living/carbon/affected_mob, seconds_per_tick)
	var/original_rate = metabolization_rate
	metabolization_rate = get_blocker_metabolism_rate(affected_mob)
	. = ..()
	metabolization_rate = original_rate
	return .

/datum/reagent/medicine/zombie_blocker/proc/get_blocker_metabolism_rate(mob/living/carbon/affected_mob)
	var/datum/status_effect/zombie_infection_stage/stage_effect = affected_mob.has_status_effect(/datum/status_effect/zombie_infection_stage)
	if(!stage_effect)
		return ZOMBIE_BLOCKER_RATE_NO_INFECTION
	switch(stage_effect.stage)
		if(1)
			return ZOMBIE_BLOCKER_RATE_STAGE_ONE
		if(2)
			return ZOMBIE_BLOCKER_RATE_STAGE_TWO
		if(3)
			return ZOMBIE_BLOCKER_RATE_STAGE_THREE
	return ZOMBIE_BLOCKER_RATE_NO_INFECTION

/datum/reagent/medicine/zombie_blocker/on_mob_life(mob/living/carbon/affected_mob, seconds_per_tick, metabolization_ratio)
	. = ..()
	if(purge_pending)
		holder?.remove_reagent(type, volume)
		return .
	clear_spaceacillin(affected_mob)
	return .

/datum/reagent/medicine/zombie_blocker/overdose_start(mob/living/carbon/affected_mob, metabolization_ratio)
	. = ..()
	purge_pending = TRUE
	affected_mob.adjust_tox_loss(5)
	to_chat(affected_mob, span_warning(LANG("manual.zombie_blocker_overdose", null)))
	return . | UPDATE_MOB_HEALTH

/datum/reagent/medicine/zombie_blocker/proc/clear_spaceacillin(mob/living/carbon/affected_mob)
	var/datum/reagents/blood_holder = affected_mob.reagents
	if(blood_holder)
		var/blood_amount = blood_holder.get_reagent_amount(/datum/reagent/medicine/spaceacillin)
		if(blood_amount > 0)
			blood_holder.remove_reagent(/datum/reagent/medicine/spaceacillin, blood_amount)

	var/obj/item/organ/stomach/belly = affected_mob.get_organ_slot(ORGAN_SLOT_STOMACH)
	if(belly?.reagents)
		var/stomach_amount = belly.reagents.get_reagent_amount(/datum/reagent/medicine/spaceacillin)
		if(stomach_amount > 0)
			belly.reagents.remove_reagent(/datum/reagent/medicine/spaceacillin, stomach_amount)

/datum/chemical_reaction/medicine/zombie_blocker
	results = list(/datum/reagent/medicine/zombie_blocker = 1)
	required_reagents = list(
		/datum/reagent/medicine/atropine = 3,
		/datum/reagent/medicine/sal_acid = 2,
		/datum/reagent/medicine/spaceacillin = 5,
	)
	reaction_tags = REACTION_TAG_MODERATE | REACTION_TAG_HEALING | REACTION_TAG_OTHER

#undef ZOMBIE_BLOCKER_RATE_NO_INFECTION
#undef ZOMBIE_BLOCKER_RATE_STAGE_ONE
#undef ZOMBIE_BLOCKER_RATE_STAGE_TWO
#undef ZOMBIE_BLOCKER_RATE_STAGE_THREE
