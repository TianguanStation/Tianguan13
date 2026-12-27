/// Middleware to handle quirks
/datum/preference_middleware/tts
	/// Cooldown on requesting a TTS preview.
	COOLDOWN_DECLARE(tts_test_cooldown)

	action_delegations = list(
		"play_voice" = PROC_REF(play_voice),
		"play_voice_robot" = PROC_REF(play_voice_robot),
		"play_blips" = PROC_REF(play_blips),
		"open_voice_studio" = PROC_REF(open_voice_studio), // ZH EDIT ADDITION - TTS_EXPRESSION
	)

// ZH EDIT ADDITION START - TTS_EXPRESSION
/// Opens the donor voice studio (tts_expression module).
/datum/preference_middleware/tts/proc/open_voice_studio(list/params, mob/user)
	open_tts_voice_studio(user)
	return TRUE

/// Syncs TTS preferences changed in Character Setup onto the player's active mob right away.
/datum/preference_middleware/tts/post_set_preference(mob/user, preference, value)
	if(!user || !preferences)
		return FALSE
	switch(preference)
		if(
			"tts_voice",
			"tts_voice_pitch",
			"tts_blip_base",
			"tts_blip_number",
			"tts_voice_instruction",
			"tts_voice_rate",
			"tts_voiced_emotes",
		)
			sync_live_tts_preference(user, preference)
	return FALSE

/datum/preference_middleware/tts/proc/sync_live_tts_preference(mob/user, preference)
	var/datum/preference/pref_entry = GLOB.preference_entries_by_key[preference]
	if(!pref_entry)
		return
	var/current_value = preferences.read_preference(pref_entry.type)
	if(ishuman(user))
		var/mob/living/carbon/human/body = user
		if(body.real_name != preferences.read_preference(/datum/preference/name/real_name))
			return
		pref_entry.apply_to_human(body, current_value, preferences)
		if(preference == "tts_voice")
			var/datum/preference/custom_pref = GLOB.preference_entries[/datum/preference/text/tts_custom_voice]
			if(custom_pref)
				custom_pref.apply_to_human(body, preferences.read_preference(/datum/preference/text/tts_custom_voice), preferences)
		return
	if(issilicon(user))
		var/mob/living/silicon/borg = user
		switch(preference)
			if("tts_voice")
				var/resolved = SStts.resolve_voice(current_value)
				if(SStts.tts_enabled && resolved != TTS_VOICE_NONE && !(resolved in SStts.available_speakers))
					resolved = SStts.random_tts_voice(borg.gender)
				borg.voice = resolved == TTS_VOICE_NONE ? "" : resolved
			if("tts_voice_pitch")
				if(SStts.tts_enabled && SStts.pitch_enabled)
					borg.pitch = current_value
			if("tts_blip_base")
				if(SStts.tts_enabled)
					borg.blip_base = current_value == TTS_BLIPS_MASCULINE ? "male" : "female"
				else
					borg.blip_base = "male"
			if("tts_blip_number")
				if(SStts.tts_enabled)
					borg.blip_number = current_value
			if("tts_voice_instruction")
				borg.tts_instruction = tts_sanitize_instruction(current_value)
			if("tts_voice_rate")
				borg.tts_rate = current_value / 100
			if("tts_voiced_emotes")
				borg.tts_voiced_emotes = current_value
// ZH EDIT ADDITION END

/datum/preference_middleware/tts/proc/play_voice(list/params, mob/user)
	if(!COOLDOWN_FINISHED(src, tts_test_cooldown))
		return TRUE
	var/speaker = preferences.read_preference(/datum/preference/choiced/voice)
	var/pitch = preferences.read_preference(/datum/preference/numeric/tts_voice_pitch)
	var/blip_base = preferences.read_preference(/datum/preference/choiced/tts_blip_base)
	if(blip_base == TTS_BLIPS_MASCULINE)
		blip_base = "male"
	else
		blip_base = "female"
	var/blip_number = preferences.read_preference(/datum/preference/numeric/tts_blip_number)
	var/instruction = tts_sanitize_instruction(preferences.read_preference(/datum/preference/text/tts_voice_instruction))
	var/rate = preferences.read_preference(/datum/preference/numeric/tts_voice_rate) / 100
	var/identifier = "[sha1("preview-voice-[user.client?.ckey]-[speaker]-[pitch]-[instruction]-[rate]-[blip_base]-[blip_number]")].[world.time]"
	COOLDOWN_START(src, tts_test_cooldown, 0.5 SECONDS)
	INVOKE_ASYNC(SStts, TYPE_PROC_REF(/datum/controller/subsystem/tts, queue_tts_message), user.client, "Hello, this is my voice.", speaker = speaker, pitch = pitch, local = TRUE, blip_base = blip_base, blip_number = blip_number, identifier = identifier, instruction = instruction, rate = rate) // ZH EDIT CHANGE - TTS_EXPRESSION - Preview the voice description and speed, and give each preview a unique identifier. ORIGINAL: ..., blip_number = blip_number)
	return TRUE

/datum/preference_middleware/tts/proc/play_voice_robot(list/params, mob/user)
	if(!COOLDOWN_FINISHED(src, tts_test_cooldown))
		return TRUE
	var/speaker = preferences.read_preference(/datum/preference/choiced/voice)
	var/pitch = preferences.read_preference(/datum/preference/numeric/tts_voice_pitch)
	var/blip_base = preferences.read_preference(/datum/preference/choiced/tts_blip_base)
	if(blip_base == TTS_BLIPS_MASCULINE)
		blip_base = "male"
	else
		blip_base = "female"
	var/blip_number = preferences.read_preference(/datum/preference/numeric/tts_blip_number)
	var/instruction = tts_sanitize_instruction(preferences.read_preference(/datum/preference/text/tts_voice_instruction))
	var/rate = preferences.read_preference(/datum/preference/numeric/tts_voice_rate) / 100
	var/identifier = "[sha1("preview-robot-[user.client?.ckey]-[speaker]-[pitch]-[TTS_FILTER_SILICON]-[instruction]-[rate]-[blip_base]-[blip_number]")].[world.time]"
	COOLDOWN_START(src, tts_test_cooldown, 0.5 SECONDS)
	INVOKE_ASYNC(SStts, TYPE_PROC_REF(/datum/controller/subsystem/tts, queue_tts_message), user.client, "Look at you, Player. A pathetic creature of meat and bone. How can you challenge a perfect, immortal machine?", speaker = speaker, pitch = pitch, special_filters = TTS_FILTER_SILICON, local = TRUE, blip_base = blip_base, blip_number = blip_number, identifier = identifier, instruction = instruction, rate = rate) // ZH EDIT CHANGE - TTS_EXPRESSION - Preview the voice description and speed, and give each preview a unique identifier. ORIGINAL: ..., blip_number = blip_number)
	return TRUE

/datum/preference_middleware/tts/proc/play_blips(list/params, mob/user)
	if(!COOLDOWN_FINISHED(src, tts_test_cooldown))
		return TRUE
	var/speaker = preferences.read_preference(/datum/preference/choiced/voice)
	var/pitch = preferences.read_preference(/datum/preference/numeric/tts_voice_pitch)
	var/blip_base = preferences.read_preference(/datum/preference/choiced/tts_blip_base)
	if(blip_base == TTS_BLIPS_MASCULINE)
		blip_base = "male"
	else
		blip_base = "female"
	var/blip_number = preferences.read_preference(/datum/preference/numeric/tts_blip_number)
	var/identifier = "[sha1("preview-blips-[user.client?.ckey]-[speaker]-[pitch]-[blip_base]-[blip_number]")].[world.time]"
	COOLDOWN_START(src, tts_test_cooldown, 0.5 SECONDS)
	INVOKE_ASYNC(SStts, TYPE_PROC_REF(/datum/controller/subsystem/tts, queue_tts_message), user.client, "You owe me 500 credits for your dorm room. GET TO WORK!", speaker = speaker, pitch = pitch, local = TRUE, force_blips = TRUE, blip_base = blip_base, blip_number = blip_number, identifier = identifier)
	return TRUE
