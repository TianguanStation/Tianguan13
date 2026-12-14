
/datum/preference/choiced/announcer
	savefile_key = "preferred_announcer"
	savefile_identifier = PREFERENCE_PLAYER
	category = PREFERENCE_CATEGORY_GAME_PREFERENCES

/datum/preference/choiced/announcer/init_possible_values()
	return list(
		"Use Station Default",
		"Tibbets",
		"Lait",
		"Dagoth Ur",
		"Bubber",
		"TG Intern",
		"Medbot"
	)

/datum/preference/choiced/announcer/create_default_value()
	return "Use Station Default"

// This revision reserves 1013 above the dynamic pool. No other consumer
// uses CHANNEL_ESCAPEMENU. Recheck that invariant when rebasing.
#define ANNOUNCER_PREVIEW_CHANNEL CHANNEL_ESCAPEMENU

/datum/preference_middleware/announcer_preview
	action_delegations = list(
		"preview_announcer_welcome" = PROC_REF(play_welcome),
		"stop_announcer_preview" = PROC_REF(stop_requested),
	)
	COOLDOWN_DECLARE(preview_cooldown)
	var/client/listener

/datum/preference_middleware/announcer_preview/proc/current_listener(list/params, mob/user)
	return user?.client && user.client == preferences?.parent && user.client.mob == user && user.client.prefs == preferences && params?["slot"] == preferences.default_slot

/datum/preference_middleware/announcer_preview/proc/play_welcome(list/params, mob/user)
	if(!current_listener(params, user))
		return FALSE
	if(!preferences.read_preference(/datum/preference/toggle/sound_announcements) || HAS_TRAIT(user, TRAIT_DEAF))
		stop_preview()
		return FALSE
	if(!COOLDOWN_FINISHED(src, preview_cooldown))
		return FALSE
	var/selection = preferences.read_preference(/datum/preference/choiced/announcer)
	var/sample = params["sample"]
	if(params["selection"] != selection || !istext(sample) || (sample != "Bubber" && sample != selection))
		return FALSE
	// Never resolve or disclose a round's hidden station traits from the lobby.
	var/pack_type = GLOB.announcer_type_keys[sample]
	if(!pack_type || !SSstation?.announcers)
		return FALSE
	var/datum/centcom_announcer/pack = SSstation.announcers[pack_type]
	if(!istype(pack) || QDELETED(pack) || !islist(pack.welcome_sounds) || !length(pack.welcome_sounds))
		return FALSE
	var/clip = pack.welcome_sounds[1]
	if(!isfile(clip))
		return FALSE

	COOLDOWN_START(src, preview_cooldown, 0.5 SECONDS)
	if(listener != user.client)
		stop_preview()
		listener = user.client
		RegisterSignal(listener, COMSIG_CLIENT_MOB_LOGIN, PROC_REF(on_mob_login))
	SEND_SOUND(listener, sound(clip, repeat = FALSE, wait = FALSE, channel = ANNOUNCER_PREVIEW_CHANNEL, volume = 45))
	return FALSE

/datum/preference_middleware/announcer_preview/proc/stop_requested(list/params, mob/user)
	if(current_listener(params, user))
		stop_preview()
	return FALSE

/datum/preference_middleware/announcer_preview/proc/stop_preview()
	if(!listener)
		return
	UnregisterSignal(listener, COMSIG_CLIENT_MOB_LOGIN)
	SEND_SOUND(listener, sound(null, repeat = FALSE, wait = FALSE, channel = ANNOUNCER_PREVIEW_CHANNEL))
	listener = null

/datum/preference_middleware/announcer_preview/proc/on_mob_login()
	SIGNAL_HANDLER
	stop_preview()

/datum/preference_middleware/announcer_preview/pre_set_preference(mob/user, preference, value)
	if(preference == "preferred_announcer" || preference == "sound_announcements")
		stop_preview()
	return FALSE

/datum/preference_middleware/announcer_preview/on_new_character(mob/user)
	stop_preview()

/datum/preference_middleware/announcer_preview/Destroy()
	stop_preview()
	return ..()

#undef ANNOUNCER_PREVIEW_CHANNEL
