/datum/action/cooldown/spell/return_back
	name = "Return"
	desc = "Activates your return beacon."
	sound = 'sound/effects/magic/Repulse.ogg'
	button_icon_state = "lightning"
	spell_requirements = NONE
	invocation = "Return on!"
	invocation_type = INVOCATION_WHISPER
	school = SCHOOL_EVOCATION


/datum/action/cooldown/spell/return_back/can_cast_spell(feedback)
	return TRUE


/datum/action/cooldown/spell/return_back/get_caster_from_target(atom/target)
	return target


/datum/action/cooldown/spell/return_back/cast(atom/cast_on)
	. = ..()
	if(!ismob(cast_on) || isobserver(cast_on))
		return
	var/mob/user = cast_on
	if(!user.key || IS_FAKE_KEY(user.key))
		return

	if(istype(user.loc, /obj/vehicle/sealed))
		var/obj/vehicle/sealed/sealed_vehicle = user.loc
		sealed_vehicle.mob_exit(user, silent = TRUE)

	var/mob/dead/observer/ghost = user.ghostize(FALSE)
	if(!ghost)
		return

	do_sparks(10, TRUE, user, spark_type = /datum/effect_system/basic/spark_spread/quantum)

	qdel(user)

	// Get them back to their regular name.
	ghost.set_ghost_appearance()
	if(ghost.client && ghost.client.prefs)
		ghost.deadchat_name = ghost.client.prefs?.read_preference(/datum/preference/name/real_name)

/datum/action/cooldown/spell/return_back/ghostcafe
	name = "Leave Cafe"
	desc = "Leave the Cafe to observe the round."
	invocation_type = INVOCATION_NONE
