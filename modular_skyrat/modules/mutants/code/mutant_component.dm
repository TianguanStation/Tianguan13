// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
/**
 * Mutant Component
 *
 * This component is used to handle all of the intermediate processes for transforming someone from a human
 * into a zombie.
 */


#define CURE_TIME (10 SECONDS)
#define MUTANT_INFECTION_TRANSFORM_TIME (1 MINUTES)
#define REVIVE_TIME_LOWER (2 MINUTES)
#define REVIVE_TIME_UPPER (3 MINUTES)
#define IMMUNITY_LOWER (5 MINUTES)
#define IMMUNITY_UPPER (10 MINUTES)
#define RNA_REFRESH_TIME (2 MINUTES) // How soon can we extract more RNA?

/datum/component/mutant_infection
	/// The reference to our host body.
	var/mob/living/carbon/human/host
	/// The previous species of the person infected. Used when they are uninfected.
	var/datum/species/old_species = /datum/species/human
	/// A list of possible mutant species we can choose from when someone is converted.
	var/list/mutant_species = list(/datum/species/mutant/infectious/fast, /datum/species/mutant/infectious/slow)
	/// The species we have selected after we have converted.
	var/datum/species/selected_type
	/// A list of phrases people are sent while they are being converted.
	var/list/insanity_phrases = list(
		"You feel too hot! Something isn't right!",
		"You can't think straight, please end the suffering!",
		"AAAAAAAAAAAAAAAGHHHHHHHH!"
		)
	/// Our timer ID used for seperate parts of the infection.
	var/timer_id
	/// Have we have our RNA extracted? If so, we can't have it extracted again.
	var/rna_extracted = FALSE
	/// How much toxin damage we take per tick. - Can probably be a define.
	var/tox_loss_mod = 0.5
	/// Whether the infection has been cured and should no longer be considered active.
	var/cured = FALSE
	/// Whether the host died in stage three and should rise again almost immediately.
	var/fast_revive = FALSE

/datum/component/mutant_infection/Initialize()
	. = ..()
	if(!ishuman(parent))
		return COMPONENT_INCOMPATIBLE
	host = parent

	if(host.stat == DEAD)
		to_chat(host, span_userdanger(LANG("datum.d1495d43e3332d7c", null)))
		schedule_transformation()

	RegisterSignal(parent, COMSIG_MUTANT_CURED, PROC_REF(cure_host))
	RegisterSignal(parent, COMSIG_LIVING_DEATH, PROC_REF(on_host_death))

	START_PROCESSING(SSobj, src)

/datum/component/mutant_infection/RegisterWithParent()
	if(host && !QDELETED(host))
		refresh_zombie_infection_progression(host)

/datum/component/mutant_infection/Destroy(force, silent)
	STOP_PROCESSING(SSobj, src)
	UnregisterSignal(parent, list(COMSIG_MUTANT_CURED, COMSIG_LIVING_DEATH))
	cured = TRUE
	if(timer_id)
		deltimer(timer_id)
		timer_id = null
	if(host)
		if(!QDELETED(host))
			refresh_zombie_infection_progression(host)
			remove_infection()
		host = null
	return ..()

/datum/component/mutant_infection/proc/remove_infection()
	if(ismutant(host) && old_species)
		host.set_species(old_species)
	host.revive(HEAL_ALL,force_grab_ghost = TRUE)
	to_chat(host, span_greentext(LANG("datum.8769e8148a021f71", null)))
	ADD_TRAIT(host, TRAIT_MUTANT_IMMUNE, "mutant_virus")
	host.mind?.remove_antag_datum(/datum/antagonist/mutant)
	host.remove_filter("infection_glow")
	host.update_appearance()
	addtimer(CALLBACK(host, /mob/living/carbon/human/proc/remove_mutant_immunity), rand(IMMUNITY_LOWER, IMMUNITY_UPPER), TIMER_STOPPABLE)

/datum/component/mutant_infection/proc/extract_rna()
	if(rna_extracted)
		return FALSE
	to_chat(host, span_userdanger(LANG("datum.6db8b22388a12b19", null)))
	rna_extracted = TRUE
	addtimer(CALLBACK(src, PROC_REF(refresh_rna)), RNA_REFRESH_TIME, TIMER_STOPPABLE)
	return TRUE

/datum/component/mutant_infection/proc/refresh_rna()
	rna_extracted = FALSE

/mob/living/carbon/human/proc/remove_mutant_immunity()
	REMOVE_TRAIT(src, TRAIT_MUTANT_IMMUNE, "mutant_virus")

/datum/component/mutant_infection/process(seconds_per_tick)
	if(timer_id)
		return
	if(host.stat != DEAD || ismutant(host))
		return
	to_chat(host, span_cult_large(LANG("datum.35245f8e900fcd82", null)))
	schedule_transformation()

/datum/component/mutant_infection/proc/on_host_death(datum/source)
	SIGNAL_HANDLER
	if(timer_id || cured || ismutant(host) || host.stat != DEAD)
		return
	to_chat(host, span_cult_large(LANG("datum.35245f8e900fcd82", null)))
	schedule_transformation()

/datum/component/mutant_infection/proc/schedule_transformation()
	if(timer_id || cured || ismutant(host) || host.stat != DEAD)
		return FALSE
	var/datum/status_effect/zombie_infection_stage/stage_effect = host.has_status_effect(/datum/status_effect/zombie_infection_stage)
	fast_revive = stage_effect && stage_effect.stage >= 3
	var/revive_time = fast_revive ? 5 SECONDS : MUTANT_INFECTION_TRANSFORM_TIME
	to_chat(host, span_redtext(LANG("datum.f52b22ddf2e37358", list(revive_time/10))))
	timer_id = addtimer(CALLBACK(src, PROC_REF(transform_host)), revive_time, TIMER_STOPPABLE)
	return TRUE

/datum/component/mutant_infection/proc/cure_host()
	SIGNAL_HANDLER
	if(host.stat != DEAD)
		to_chat(host, span_notice(LANG("datum.cab1140ef7587fa5", null)))
	cured = TRUE
	fast_revive = FALSE
	if(timer_id)
		deltimer(timer_id)
		timer_id = null
	refresh_zombie_infection_progression(host)
	host.remove_status_effect(/datum/status_effect/zombie_instinct)
	STOP_PROCESSING(SSobj, src)
	addtimer(CALLBACK(src, PROC_REF(Destroy)), CURE_TIME)

/datum/component/mutant_infection/proc/transform_host()
	timer_id = null
	var/was_fast = fast_revive
	fast_revive = FALSE
	if(QDELETED(src) || QDELETED(host) || cured || host.stat != DEAD)
		return
	host.remove_status_effect(/datum/status_effect/zombie_infection_stage)
	host.fully_heal(HEAL_WOUNDS)

	selected_type = pick(mutant_species)

	if(!ismutant(host))
		old_species = host.dna.species
		host.set_species(selected_type)
	zombie_refresh_bleed_state(host)

	var/stand_up = (host.stat == DEAD) || (IS_UNCONSCIOUS_OR_CRIT(host))

	//Fully heal the mutant's damage the first time they rise
	regenerate()
	if(was_fast && host.stat != DEAD)
		host.apply_status_effect(/datum/status_effect/zombie_reanimation_haste)
		host.get_up()

	host.do_jitter_animation(30)
	host.visible_message(span_danger(LANG("datum.e2ac2f24fb1309ef", list(host, host.p_they(), stand_up ? " stagger to [host.p_their()] feet and" : "", host.p_their()))), span_alien(LANG("datum.18944b9a2169fca5", null)))
	playsound(host.loc, 'sound/effects/hallucinations/far_noise.ogg', 50, TRUE)
	if(is_species(host, /datum/species/mutant/infectious/fast))
		to_chat(host, span_redtext(LANG("datum.797e17c9abfebe98", null)))
	else
		to_chat(host, span_redtext(LANG("datum.198293c1962dd34a", null)))
	to_chat(host, span_alertalien(LANG("datum.05a7620c3adfedbd", null)))
	host.mind?.add_antag_datum(/datum/antagonist/mutant)
	create_glow()
	UnregisterSignal(parent, COMSIG_LIVING_DEATH)
	RegisterSignal(parent, COMSIG_LIVING_DEATH, PROC_REF(mutant_death))

/datum/component/mutant_infection/proc/mutant_death()
	SIGNAL_HANDLER
	if(timer_id || cured)
		return
	var/revive_time = rand(REVIVE_TIME_LOWER, REVIVE_TIME_UPPER)
	to_chat(host, span_cult_large(LANG("datum.d09933afdccea9c3", null)))
	to_chat(host, span_redtext(LANG("datum.497013cdffad4671", list(revive_time/10))))
	timer_id = addtimer(CALLBACK(src, PROC_REF(regenerate)), revive_time, TIMER_STOPPABLE)

/datum/component/mutant_infection/proc/regenerate()
	if(!host.mind)
		var/mob/canidate = SSpolling.poll_ghosts_for_target(LANG("datum.d33f436a3416e9b3", list(host.name)), checked_target = host)
		if(!istype(canidate))
			return
		host.key = canidate.key
	to_chat(host, span_notice(LANG("datum.3c911c5750731088", null)))
	playsound(host, 'sound/effects/magic/demon_consume.ogg', 50, TRUE)
	host.revive(HEAL_ALL, force_grab_ghost = TRUE)

/datum/component/mutant_infection/proc/create_glow()
	var/atom/movable/parent_movable = parent
	if(!istype(parent_movable))
		return

	parent_movable.add_filter("infection_glow", 2, list("type" = "outline", "color" = COLOR_RED, "size" = 2))
	addtimer(CALLBACK(src, PROC_REF(start_glow_loop), parent_movable), rand(0.1 SECONDS, 1.9 SECONDS))

/datum/component/mutant_infection/proc/start_glow_loop(atom/movable/parent_movable)
	var/filter = parent_movable.get_filter("infection_glow")
	if(!filter)
		return

	animate(filter, alpha = 110, time = 1.5 SECONDS, loop = -1)
	animate(alpha = 40, time = 2.5 SECONDS)

#undef CURE_TIME
#undef MUTANT_INFECTION_TRANSFORM_TIME
#undef REVIVE_TIME_LOWER
#undef REVIVE_TIME_UPPER
#undef IMMUNITY_LOWER
#undef IMMUNITY_UPPER
#undef RNA_REFRESH_TIME
