// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
///How many ticks to try to find a target before giving up.
#define CAMERA_TICK_LIMIT 10

/datum/trackable
	///Reference to the atom that owns us, used for tracking.
	var/atom/tracking_holder

	///What mob are we currently tracking, if any
	var/mob/living/tracked_mob
	///If we're currently rechecking our target's trackability in hopes of something changing
	var/rechecking = FALSE
	///How many times we've failed to locate our target.
	var/cameraticks = 0

	///List of all names that can be tracked.
	VAR_PRIVATE/list/names = list()
	///List of all namecounts for mobs with the exact same name, just in-case.
	VAR_PRIVATE/list/namecounts = list()
	///List of all humans trackable by cameras.
	VAR_PRIVATE/static/list/humans = list()
	///List of all non-humans trackable by cameras, split so humans take priority.
	VAR_PRIVATE/static/list/others = list()

/datum/trackable/New(atom/source)
	. = ..()
	tracking_holder = source
	RegisterSignal(tracking_holder, COMSIG_MOB_RESET_PERSPECTIVE, PROC_REF(perspective_reset))

/datum/trackable/Destroy(force)
	tracking_holder = null
	tracked_mob = null
	STOP_PROCESSING(SSprocessing, src)
	return ..()

///Generates a list of trackable people by name, returning a list of Humans + Non-Humans that can be tracked.
/datum/trackable/proc/find_trackable_mobs()
	RETURN_TYPE(/list)

	names.Cut()
	namecounts.Cut()

	humans.Cut()
	others.Cut()

	for(var/mob/living/living_mob as anything in GLOB.mob_living_list)
		if(!living_mob.can_track(usr))
			continue

		var/name = living_mob.name
		while(name in names)
			namecounts[name]++
			name = "[name] ([namecounts[name]])"
		names.Add(name)
		namecounts[name] = 1

		if(ishuman(living_mob))
			humans[name] = WEAKREF(living_mob)
		else
			others[name] = WEAKREF(living_mob)

	var/list/targets = sort_list(humans) + sort_list(others)
	return targets

/// Takes a mob to track, resets our state and begins trying to follow it
/// Best we can at least
/datum/trackable/proc/set_tracked_mob(mob/living/track)
	set_rechecking(FALSE)
	if(tracked_mob)
		UnregisterSignal(tracked_mob, list(COMSIG_QDELETING, COMSIG_MOVABLE_MOVED, COMSIG_MOVABLE_UPDATE_GLIDE_SIZE))
	if(track && !isliving(track))
		tracked_mob = null
		return
	tracked_mob = track
	if(tracked_mob)
		SEND_SIGNAL(src, COMSIG_TRACKABLE_TRACKING_STARTED, tracked_mob)
		RegisterSignal(tracked_mob, COMSIG_QDELETING, PROC_REF(target_deleted))
		RegisterSignal(tracked_mob, COMSIG_MOVABLE_MOVED, PROC_REF(target_moved))
		RegisterSignal(tracked_mob, COMSIG_MOVABLE_UPDATE_GLIDE_SIZE, PROC_REF(glide_size_changed))
		attempt_track()

/datum/trackable/proc/target_deleted(datum/source)
	SIGNAL_HANDLER
	reset_tracking()

/datum/trackable/proc/perspective_reset(atom/source)
	SIGNAL_HANDLER
	reset_tracking()

/datum/trackable/proc/target_moved(datum/source)
	SIGNAL_HANDLER
	if(attempt_track())
		return
	set_rechecking(TRUE)

/// Controls if we're processing to recheck the conditions that prevent tracking or not
/datum/trackable/proc/set_rechecking(should_check)
	if(should_check)
		START_PROCESSING(SSprocessing, src)
		cameraticks = initial(cameraticks)
		rechecking = TRUE
	else
		STOP_PROCESSING(SSprocessing, src)
		rechecking = FALSE

/datum/trackable/process()
	if(!rechecking)
		return PROCESS_KILL

	if(attempt_track())
		set_rechecking(FALSE)
		return

	if(cameraticks < CAMERA_TICK_LIMIT)
		if(!cameraticks)
			to_chat(tracking_holder, span_warning(LANG("datum.772203cce1cf7ef5", null)))
		cameraticks++
		return

	to_chat(tracking_holder, span_warning(LANG("datum.ca1dee7533f02911", null)))
	reset_tracking()

/// Tries to track onto our target mob. Returns true if it succeeds, false otherwise
/datum/trackable/proc/attempt_track()
	if(!tracked_mob)
		reset_tracking()
		return FALSE

	if(!tracked_mob.can_track(tracking_holder))
		return FALSE
	// In case we've been checking
	set_rechecking(FALSE)
	SEND_SIGNAL(src, COMSIG_TRACKABLE_TRACKING_TARGET, tracked_mob)
	return TRUE

/datum/trackable/proc/glide_size_changed(datum/source, new_glide_size)
	SIGNAL_HANDLER
	SEND_SIGNAL(src, COMSIG_TRACKABLE_GLIDE_CHANGED, tracked_mob, new_glide_size)

/**
 * reset_tracking
 *
 * Resets our tracking
 */
/datum/trackable/proc/reset_tracking()
	set_tracked_mob(null)

/**
 * track_input
 *
 * Sets a mob as being tracked, will give a tgui input list to find targets to track.
 * Args:
 *  tracker - The person trying to track, used for feedback messages. This is not the same as tracking_holder
 */
/datum/trackable/proc/track_input(mob/living/tracker)
	if(!tracker || tracker.stat == DEAD)
		return

	var/target_name = tgui_input_list(tracker, LANG("datum.28009fc9bda2618d", null), LANG("datum.e0f914fff91b66c8", null), find_trackable_mobs())
	if(!target_name || isnull(target_name))
		return
	var/datum/weakref/mob_ref = isnull(humans[target_name]) ? others[target_name] : humans[target_name]
	if(isnull(mob_ref))
		to_chat(tracker, span_notice(LANG("datum.cf66c0460910afcc", null)))
		return
	set_tracked_mob(mob_ref.resolve())

/**
 * track_name
 *
 * Sets a mob as being tracked, will track the passed in target name's target
 * Args:
 *  tracker - The person trying to track, used for feedback messages. This is not the same as tracking_holder
 *  tracked_mob_name - The person being tracked.
 */
/datum/trackable/proc/track_name(mob/living/tracker, tracked_mob_name)
	if(!tracker || tracker.stat == DEAD)
		return

	var/mob/living/target_mob
	var/datum/weakref/cached_ref = isnull(humans[tracked_mob_name]) ? others[tracked_mob_name] : humans[tracked_mob_name]
	if(!isnull(cached_ref))
		var/mob/living/resolved = cached_ref.resolve()
		if(istype(resolved) && resolved.name == tracked_mob_name && resolved.can_track(usr))
			target_mob = resolved

	var/mob/living/carbon/human/face_match
	var/mob/living/carbon/human/alias_match
	if(isnull(target_mob) && tracked_mob_name)
		var/mob/living/other_match
		var/face_prefix = "[tracked_mob_name] (as "
		var/face_prefix_len = length_char(face_prefix)
		var/alias_suffix = " (as [tracked_mob_name])"
		var/alias_suffix_len = length_char(alias_suffix)
		for(var/mob/living/living_mob as anything in GLOB.mob_living_list)
			var/mob_name = living_mob.name
			var/match_kind = 0
			if(mob_name == tracked_mob_name)
				match_kind = 1
			else if(ishuman(living_mob))
				var/mob_name_len = length_char(mob_name)
				if(isnull(face_match) && mob_name_len > face_prefix_len && copytext_char(mob_name, 1, face_prefix_len + 1) == face_prefix)
					match_kind = 2
				else if(isnull(face_match) && isnull(alias_match) && mob_name_len > alias_suffix_len && copytext_char(mob_name, mob_name_len - alias_suffix_len + 1) == alias_suffix)
					match_kind = 3
			if(!match_kind)
				continue
			if(!living_mob.can_track(usr))
				continue
			switch(match_kind)
				if(1)
					if(ishuman(living_mob))
						target_mob = living_mob
						break
					if(isnull(other_match))
						other_match = living_mob
				if(2)
					face_match = living_mob
				if(3)
					alias_match = living_mob
		if(isnull(target_mob))
			target_mob = other_match

	if(isnull(target_mob) && tracked_mob_name && copytext(tracked_mob_name, -1) == ")")
		find_trackable_mobs() // Fallback for disambiguated duplicate names like "Name (2)".
		var/datum/weakref/mob_ref = isnull(humans[tracked_mob_name]) ? others[tracked_mob_name] : humans[tracked_mob_name]
		target_mob = mob_ref?.resolve()

	if(isnull(target_mob))
		target_mob = face_match || alias_match

	if(isnull(target_mob))
		to_chat(tracker, span_notice(LANG("datum.cf66c0460910afcc", null)))
		return
	to_chat(tracker, span_notice(LANG("datum.9d0448f5768d3319", list(tracked_mob_name))))
	set_tracked_mob(target_mob)

/**
 * track_mob
 *
 * Sets a mob as being tracked, will track the passed in target
 * Args:
 *  tracker - The person trying to track, used for feedback messages. This is not the same as tracking_holder
 *  tracked - The person being tracked.
 */
/datum/trackable/proc/track_mob(mob/living/tracker, mob/living/tracked)
	if(!tracker || tracker.stat == DEAD || QDELETED(tracked))
		return FALSE
	if(!tracked.can_track(tracking_holder))
		to_chat(tracker, span_notice(LANG("datum.cf66c0460910afcc", null)))
		return FALSE
	to_chat(tracker, span_notice(LANG("datum.9d0448f5768d3319", list(tracked.name))))
	set_tracked_mob(tracked)
	return TRUE

#undef CAMERA_TICK_LIMIT
