// Stage-three zombie lacerations react catastrophically to hemostatic treatment.

#define ZOMBIE_ERUPTIVE_BLOODFLOW (WOUND_MAX_BLOODFLOW * 3)

/// Full-body stage-three lacerations. They do not clot naturally, and any
/// deliberate reduction in blood flow (bandages, coagulants, cautery, etc.)
/// converts every one of them into an eruptive hemorrhage.
/datum/wound/slash/flesh/severe/zombie_hemorrhage
	clot_rate = 0
	/// Upper bound used by this wound's overridden adjust_blood_flow.
	var/max_blood_flow = WOUND_MAX_BLOODFLOW
	/// Whether hemostatic treatment should transform this wound.
	var/triggers_eruption = TRUE

/datum/wound/slash/flesh/severe/zombie_hemorrhage/adjust_blood_flow(adjust_by, minimum = 0)
	if(!adjust_by)
		return

	var/old_flow = blood_flow
	blood_flow = clamp(blood_flow + adjust_by, minimum, max_blood_flow)

	if(adjust_by < 0 && triggers_eruption && victim && !QDELETED(victim))
		var/mob/living/carbon/human/human_victim = victim
		if(istype(human_victim))
			var/datum/status_effect/zombie_infection_stage/stage_effect = human_victim.has_status_effect(/datum/status_effect/zombie_infection_stage)
			if(stage_effect && stage_effect.stage >= 3)
				human_victim.trigger_zombie_eruptive_hemorrhage()
				return

	if(old_flow == blood_flow)
		return

	if(blood_flow < minimum_flow && !QDELETED(src))
		if(demotes_to)
			replace_wound(new demotes_to)
		else
			if(victim && limb)
				to_chat(victim, span_green(LANG("datum.6021d62df756722c", list(limb.plaintext_zone, !limb.can_bleed() ? "healed up" : "stopped bleeding"))))
			qdel(src)
		return

	if(limb)
		limb.refresh_bleed_rate()

/// The new, full-body eruptive hemorrhage suffered after treating stage-three wounds.
/// It is three times the regular maximum wound blood flow and needs exceptional care.
/datum/wound/slash/flesh/severe/zombie_hemorrhage/eruptive
	severity = WOUND_SEVERITY_CRITICAL
	initial_flow = ZOMBIE_ERUPTIVE_BLOODFLOW
	minimum_flow = 0.1
	clot_rate = 0
	demotes_to = null
	max_blood_flow = ZOMBIE_ERUPTIVE_BLOODFLOW
	triggers_eruption = FALSE

/datum/wound/slash/flesh/severe/zombie_hemorrhage/eruptive/New()
	. = ..()
	name = LANG("manual.zombie_eruptive_hemorrhage_name", null)

/// Called from a zombie laceration when hemostatic treatment lowers its blood flow.
/mob/living/carbon/human/proc/trigger_zombie_eruptive_hemorrhage()
	var/list/datum/wound/slash/flesh/severe/zombie_hemorrhage/wounds_to_convert = list()
	for(var/obj/item/bodypart/limb as anything in get_bodyparts())
		for(var/datum/wound/slash/flesh/severe/zombie_hemorrhage/zombie_wound in limb.wounds)
			if(!QDELETED(zombie_wound) && zombie_wound.triggers_eruption)
				wounds_to_convert += zombie_wound

	if(!length(wounds_to_convert))
		return

	for(var/datum/wound/slash/flesh/severe/zombie_hemorrhage/zombie_wound as anything in wounds_to_convert)
		if(!QDELETED(zombie_wound) && zombie_wound.triggers_eruption)
			zombie_wound.replace_wound(new /datum/wound/slash/flesh/severe/zombie_hemorrhage/eruptive)

	visible_message(span_userdanger(LANG("manual.zombie_eruptive_hemorrhage_trigger", list(src))))
	playsound(get_turf(src), 'sound/effects/wounds/blood3.ogg', 70, TRUE)

/datum/wound_pregen_data/flesh_slash/zombie_hemorrhage
	abstract = FALSE
	wound_path_to_generate = /datum/wound/slash/flesh/severe/zombie_hemorrhage
	can_be_randomly_generated = FALSE
	threshold_minimum = 50

/datum/wound_pregen_data/flesh_slash/zombie_eruptive_hemorrhage
	abstract = FALSE
	wound_path_to_generate = /datum/wound/slash/flesh/severe/zombie_hemorrhage/eruptive
	can_be_randomly_generated = FALSE
	threshold_minimum = 80

#undef ZOMBIE_ERUPTIVE_BLOODFLOW
