// Shared stage progression for Romero and HNZ1 infections.

#define ZOMBIE_INFECTION_STAGE_DURATION (2 MINUTES / 10)
#define ZOMBIE_INFECTION_SPACEACILLIN_RATE 0.4

/// Progress-rate multiplier while the zombie blocker is delaying an early stage.
/proc/zombie_blocker_stage_progress_multiplier(stage)
	switch(stage)
		if(1)
			return 1 / 15
		if(2)
			return 0.1
	return 1

/// Returns TRUE if the target still has an active Romero or HNZ1 infection.
/proc/zombie_infection_is_active(mob/living/target)
	if(!zombie_can_be_infected(target))
		return FALSE
	var/mob/living/carbon/carbon_target = target
	if(carbon_target.get_organ_slot(ORGAN_SLOT_ZOMBIE))
		return TRUE
	var/datum/component/mutant_infection/infection = carbon_target.GetComponent(/datum/component/mutant_infection)
	return infection && !QDELETED(infection) && !infection.cured

/// Makes sure an active infection has exactly one stage tracking status effect.
/proc/refresh_zombie_infection_progression(mob/living/target)
	if(!iscarbon(target))
		return
	if(zombie_infection_is_active(target) && !zombie_is_mob(target))
		if(!target.has_status_effect(/datum/status_effect/zombie_infection_stage))
			target.apply_status_effect(/datum/status_effect/zombie_infection_stage)
	else
		target.remove_status_effect(/datum/status_effect/zombie_infection_stage)

/// Tracks stages, stage timing, and the intermittent symptoms of a zombie infection.
/datum/status_effect/zombie_infection_stage
	id = "zombie_infection_stage"
	alert_type = null
	duration = STATUS_EFFECT_PERMANENT
	tick_interval = 1 SECONDS

	/// Current infection stage, from 1 to 3.
	var/stage = 1
	/// Progress towards the next stage, stored in seconds.
	var/stage_progress = 0
	/// Which stage-two symptom should happen next. They rotate so all three occur.
	var/stage_two_symptom = 1
	/// When the next intermittent symptom is due.
	var/next_symptom_time = 0

/datum/status_effect/zombie_infection_stage/on_apply()
	. = ..()
	next_symptom_time = world.time + rand(10 SECONDS, 20 SECONDS)
	return .

/datum/status_effect/zombie_infection_stage/tick(seconds_between_ticks)
	if(QDELETED(owner) || !zombie_infection_is_active(owner))
		qdel(src)
		return
	if(!ishuman(owner))
		qdel(src)
		return

	var/mob/living/carbon/human/human_owner = owner
	if(human_owner.stat == DEAD)
		return
	if(zombie_is_mob(human_owner))
		qdel(src)
		return

	var/stage_advance = seconds_between_ticks
	stage_advance *= get_stage_progress_rate()
	stage_progress += stage_advance

	while(stage < 3 && stage_progress >= ZOMBIE_INFECTION_STAGE_DURATION)
		stage_progress -= ZOMBIE_INFECTION_STAGE_DURATION
		stage++
		on_stage_increase()

	if(stage == 3)
		stage_progress = min(stage_progress, ZOMBIE_INFECTION_STAGE_DURATION)
		// The third stage is a continuous convulsion; the burst symptoms are handled below.
		human_owner.set_stamina_loss(human_owner.max_stamina, forced = TRUE)
		human_owner.do_jitter_animation(300)

	if(world.time >= next_symptom_time)
		trigger_stage_symptom(human_owner)
		next_symptom_time = world.time + rand(20 SECONDS, 40 SECONDS)

/// Called when the infection advances to a new stage.
/datum/status_effect/zombie_infection_stage/proc/on_stage_increase()
	if(stage == 3)
		stage_progress = 0
		next_symptom_time = world.time
	else
		next_symptom_time = world.time + rand(5 SECONDS, 15 SECONDS)

/// Applies the current stage's intermittent symptom.
/datum/status_effect/zombie_infection_stage/proc/trigger_stage_symptom(mob/living/carbon/human/human_owner)
	switch(stage)
		if(1)
			human_owner.adjust_dizzy_up_to(10 SECONDS, 20 SECONDS)
			human_owner.Paralyze(3 SECONDS)
		if(2)
			switch(stage_two_symptom)
				if(1)
					human_owner.vomit(VOMIT_CATEGORY_DEFAULT)
				if(2)
					human_owner.cause_hallucination(/datum/hallucination/delusion/preset/zombie/infected_inversion, "zombie infection", duration = 15 SECONDS)
				if(3)
					human_owner.adjust_slurring(15 SECONDS)
			stage_two_symptom = stage_two_symptom % 3 + 1
		if(3)
			human_owner.emote("scream")
			for(var/obj/item/bodypart/limb as anything in human_owner.get_bodyparts())
				if(limb.is_woundable())
					limb.force_wound_upwards(/datum/wound/slash/flesh/severe/zombie_hemorrhage, wound_source = "zombie infection")

/// Rate at which this stage advances relative to its normal two-minute duration.
/datum/status_effect/zombie_infection_stage/proc/get_stage_progress_rate()
	if(QDELETED(owner))
		return 1
	if(owner.has_reagent(/datum/reagent/medicine/zombie_blocker))
		if(stage < 3)
			return zombie_blocker_stage_progress_multiplier(stage)
		// The blocker has no protective effect in stage three, and clears spaceacillin.
		if(!owner.has_reagent(/datum/reagent/medicine/spaceacillin))
			return 1
	if(owner.has_reagent(/datum/reagent/medicine/spaceacillin))
		return ZOMBIE_INFECTION_SPACEACILLIN_RATE
	return 1

/// Returns the long-form health-scan tooltip: symptoms plus exact stage progress.
/datum/status_effect/zombie_infection_stage/proc/get_healthscan_tooltip()
	if(QDELETED(owner))
		return ""

	var/symptom_text
	switch(stage)
		if(1)
			symptom_text = LANG("manual.zombie_infection_stage_1_symptoms", null)
		if(2)
			symptom_text = LANG("manual.zombie_infection_stage_2_symptoms", null)
		if(3)
			symptom_text = LANG("manual.zombie_infection_stage_3_symptoms", null)

	var/progress_percent = round(clamp(stage_progress / ZOMBIE_INFECTION_STAGE_DURATION, 0, 1) * 100)
	if(stage >= 3)
		return "[symptom_text] [LANG("manual.zombie_infection_stage_progress_final", list(progress_percent))]"

	var/progress_rate = get_stage_progress_rate()
	var/seconds_remaining = round(max(0, ZOMBIE_INFECTION_STAGE_DURATION - stage_progress) / progress_rate)
	return "[symptom_text] [LANG("manual.zombie_infection_stage_progress", list(progress_percent, seconds_remaining))]"

/// A clawed carrier may have the blocker torn out of them. X-class bio protection is much more resistant.
/proc/zombie_claw_try_clear_blocker(mob/living/carbon/human/target, obj/item/bodypart/limb)
	if(!target.has_reagent(/datum/reagent/medicine/zombie_blocker))
		return
	var/is_x_class_bio = armor_to_protection_class(target.getarmor(limb, BIO)) == "X"
	var/clear_chance = is_x_class_bio ? 1 : 20
	if(!prob(clear_chance))
		return
	var/datum/reagents/blood_holder = target.reagents
	var/amount = blood_holder?.get_reagent_amount(/datum/reagent/medicine/zombie_blocker)
	if(amount <= 0)
		return
	blood_holder.remove_reagent(/datum/reagent/medicine/zombie_blocker, amount)
	to_chat(target, span_warning(LANG("manual.zombie_blocker_cleared", null)))

/// Applies the target's protective suit interaction for one claw scratch.
/// Returns null if no MODsuit is protecting the hit limb, FALSE if the MODsuit
/// stopped the scratch, or TRUE if the MODsuit was penetrated.
/proc/zombie_claw_attempt_protection_breach(mob/living/carbon/human/target, obj/item/bodypart/limb)
	var/list/obj/item/clothing/limb_clothing = target.get_clothing_on_part(limb)
	var/obj/item/mod/control/mod_suit = locate(/obj/item/mod/control) in target.get_equipped_items()
	if(mod_suit && mod_suit.wearer == target)
		var/mod_suit_covers_limb = FALSE
		for(var/obj/item/part as anything in mod_suit.get_parts())
			if(part.loc == target && (part in limb_clothing))
				mod_suit_covers_limb = TRUE
				break
		if(mod_suit_covers_limb)
			var/armor_type = mod_suit.theme?.armor_type
			var/datum/armor/suit_armor = armor_type ? get_armor_by_type(armor_type) : null
			var/wound_protection = suit_armor ? suit_armor.get_rating(WOUND) : 0
			var/puncture_chance = wound_protection < 5 ? 1 : 0.1
			if(prob(puncture_chance))
				return TRUE
			return FALSE

	for(var/obj/item/clothing/suit/bio_suit/bio_suit in limb_clothing)
		var/shred_chance = istype(bio_suit, /obj/item/clothing/suit/bio_suit/security) ? 5 : 30
		if(prob(shred_chance))
			bio_suit.atom_destruction(MELEE)
		break

	return null

/// A stage-two delusion that makes healthy humans look like zombies.
/// Infected humans are skipped so the infected viewer sees them as human.
/datum/hallucination/delusion/preset/zombie/infected_inversion
	random_hallucination_weight = 0
	affects_us = FALSE
	affects_others = TRUE
	skip_infected = TRUE
	duration = 15 SECONDS

#undef ZOMBIE_INFECTION_STAGE_DURATION
#undef ZOMBIE_INFECTION_SPACEACILLIN_RATE
