// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
/// Returns TRUE if the target is an organic carbon eligible to carry and progress a Romero zombie infection.
/proc/zombie_can_be_infected(mob/living/target)
	return iscarbon(target) && (target.mob_biotypes & MOB_ORGANIC) && !HAS_TRAIT(target, TRAIT_UNHUSKABLE)

/obj/item/organ/zombie_infection
	name = "festering ooze"
	desc = "A black web of pus and viscera."
	zone = BODY_ZONE_HEAD
	slot = ORGAN_SLOT_ZOMBIE
	icon_state = "blacktumor"
	var/causes_damage = TRUE
	var/living_transformation_time = 3 SECONDS
	var/converts_living = FALSE

	var/revive_time_min = 1 MINUTES
	var/revive_time_max = 1 MINUTES
	var/timer_id
	/// Set when this infection kills its host in stage three.
	var/fast_revive = FALSE

	var/datum/weakref/ghost_poll

/obj/item/organ/zombie_infection/Initialize(mapload)
	. = ..()
	if(iscarbon(loc))
		Insert(loc)
	GLOB.zombie_infection_list += src

/obj/item/organ/zombie_infection/Destroy()
	GLOB.zombie_infection_list -= src
	. = ..()

/obj/item/organ/zombie_infection/feel_for_damage(self_aware)
	// keep stealthy for now, revisit later
	return ""

/obj/item/organ/zombie_infection/on_mob_insert(mob/living/carbon/new_owner, special = FALSE, movement_flags)
	. = ..()
	START_PROCESSING(SSobj, src)
	refresh_zombie_infection_progression(new_owner)
	RegisterSignal(new_owner, COMSIG_LIVING_DEATH, PROC_REF(on_owner_death))
	try_schedule_zombification()

/obj/item/organ/zombie_infection/on_mob_remove(mob/living/carbon/new_owner, special = FALSE, movement_flags)
	. = ..()
	UnregisterSignal(new_owner, COMSIG_LIVING_DEATH)
	STOP_PROCESSING(SSobj, src)
	if(timer_id)
		deltimer(timer_id)
		timer_id = null
	fast_revive = FALSE
	QDEL_NULL(ghost_poll)
	refresh_zombie_infection_progression(new_owner)

/obj/item/organ/zombie_infection/on_find(mob/living/finder)
	to_chat(finder, span_warning(LANG("obj.2a51c14529b60c65", null)))

/obj/item/organ/zombie_infection/process(seconds_per_tick)
	if(!owner)
		return
	if(!(src in owner.organs))
		Remove(owner)
	if(!zombie_can_be_infected(owner)) // does not process in inorganic things
		return
	if(timer_id || HAS_TRAIT(owner, TRAIT_SUICIDED) || !owner.get_organ_by_type(/obj/item/organ/brain))
		return
	if(owner.stat != DEAD && !converts_living)
		return
	try_schedule_zombification()

/obj/item/organ/zombie_infection/proc/on_owner_death(datum/source)
	SIGNAL_HANDLER
	try_schedule_zombification()

/obj/item/organ/zombie_infection/proc/try_schedule_zombification()
	if(!owner || timer_id || (owner.stat != DEAD && !converts_living))
		return FALSE
	if(!zombie_can_be_infected(owner))
		return FALSE
	if(HAS_TRAIT(owner, TRAIT_SUICIDED) || !owner.get_organ_by_type(/obj/item/organ/brain))
		return FALSE
	if(owner.has_status_effect(/datum/status_effect/zombie))
		return FALSE

	var/datum/status_effect/zombie_infection_stage/stage_effect = owner.has_status_effect(/datum/status_effect/zombie_infection_stage)
	fast_revive = owner.stat == DEAD && stage_effect && stage_effect.stage >= 3

	to_chat(owner, span_cult_large(LANG("obj.35245f8e900fcd82", null)))
	var/revive_time = fast_revive ? 5 SECONDS : rand(revive_time_min, revive_time_max)
	var/flags = TIMER_STOPPABLE
	timer_id = addtimer(CALLBACK(src, PROC_REF(zombify), owner), revive_time, flags)
	return TRUE

/obj/item/organ/zombie_infection/proc/zombify(mob/living/carbon/target)
	timer_id = null
	var/was_fast = fast_revive
	fast_revive = FALSE

	if(QDELETED(src) || QDELETED(target) || owner != target)
		return
	if(!zombie_can_be_infected(target))
		return
	if(!converts_living && target.stat != DEAD)
		return

	target.remove_status_effect(/datum/status_effect/zombie_infection_stage)
	// The stage-three lacerations are part of the living infection, not the risen zombie.
	// Clear them before applying the zombie status, which may husk the body.
	target.fully_heal(HEAL_WOUNDS)
	// mindless zombies are nerfed a bit to encourage infecting real players instead of random morgue bodies
	if(!target.apply_status_effect(isnull(target.mind) ? /datum/status_effect/zombie/mindless : /datum/status_effect/zombie))
		return

	var/stand_up = IS_UNCONSCIOUS(target)

	//Fully heal the zombie's damage the first time they rise
	if(!target.heal_and_revive(0, span_danger("[target] suddenly convulses, as [target.p_they()][stand_up ? " stagger to [target.p_their()] feet and" : ""] gain a ravenous hunger in [target.p_their()] eyes!")))
		return

	zombie_welcome(target, was_fast)
	if(was_fast)
		target.apply_status_effect(/datum/status_effect/zombie_reanimation_haste)
	if(stand_up && (target.mind || target.client || was_fast))
		target.get_up()
	if(target.mind || target.client)
		return

	fast_revive = was_fast
	ghost_poll = WEAKREF(target.AddComponent( \
		/datum/component/ghost_direct_control, \
		ban_type = NONE, \
		poll_ignore_key = POLL_IGNORE_RECOVERED_CREW, \
		poll_question = "Do you want to be a [span_green("[isnull(target.mind) ? "mindless zombie" : "zombie"]")]?", \
		role_name = "zombie", \
		extra_control_checks = CALLBACK(src, PROC_REF(check_ghost_control_eligibility)), \
		after_assumed_control = CALLBACK(src, PROC_REF(after_ghost_control)), \
		joinable_mobs_title = "Zombies", \
	))
	SSshuttle.shuttle_purchase_requirements_met[SHUTTLE_UNLOCK_TOMBSTONE] = TRUE

/obj/item/organ/zombie_infection/proc/check_ghost_control_eligibility(mob/candidate)
	if(QDELETED(src) || QDELETED(owner))
		return FALSE
	if(!owner.has_status_effect(/datum/status_effect/zombie) || owner.stat == DEAD)
		return FALSE
	return TRUE

/obj/item/organ/zombie_infection/proc/after_ghost_control(mob/candidate)
	if(fast_revive)
		fast_revive = FALSE
		zombie_welcome(owner, TRUE)
		owner.apply_status_effect(/datum/status_effect/zombie_reanimation_haste)
		owner.get_up()
	else
		owner.Knockdown(living_transformation_time)
		zombie_welcome(owner)
	ghost_poll = null

/obj/item/organ/zombie_infection/proc/zombie_welcome(mob/living/carbon/new_zombie, instant = FALSE)
	if(new_zombie.client)
		to_chat(new_zombie, span_alien(LANG("obj.18944b9a2169fca5", null)))
		to_chat(new_zombie, span_alertalien(LANG("obj.284d8817664a3a99", null)))
		new_zombie.playsound_local(get_turf(new_zombie), 'sound/music/antag/zombie_start.ogg', 100, FALSE, pressure_affected = FALSE, use_reverb = FALSE)

	if(!instant)
		new_zombie.do_jitter_animation(living_transformation_time)
		new_zombie.Stun(living_transformation_time)

/obj/item/organ/zombie_infection/nodamage
	causes_damage = FALSE
