/// Requires all preferences to implement required methods.
/datum/unit_test/preferences_implement_everything

/datum/unit_test/preferences_implement_everything/Run()
	var/datum/preferences/preferences = new(new /datum/client_interface)
	var/mob/living/carbon/human/human = allocate(/mob/living/carbon/human/consistent)

	for (var/preference_type in GLOB.preference_entries)
		var/datum/preference/preference = GLOB.preference_entries[preference_type]
		if (preference.savefile_identifier == PREFERENCE_CHARACTER)
			preference.apply_to_human(human, preference.create_informed_default_value(preferences), preferences)

		if (istype(preference, /datum/preference/choiced))
			var/datum/preference/choiced/choiced_preference = preference
			choiced_preference.init_possible_values()

		// Smoke-test is_valid
		preference.is_valid(TRUE)
		preference.is_valid("string")
		preference.is_valid(100)
		preference.is_valid(list(1, 2, 3))

/// Requires all preferences to have a valid, unique savefile_identifier.
/datum/unit_test/preferences_valid_savefile_key

/datum/unit_test/preferences_valid_savefile_key/Run()
	var/list/known_savefile_keys = list()

	for (var/preference_type in GLOB.preference_entries)
		var/datum/preference/preference = GLOB.preference_entries[preference_type]
		if (!istext(preference.savefile_key))
			TEST_FAIL("[preference_type] has an invalid savefile_key.")

		if (preference.savefile_key in known_savefile_keys)
			TEST_FAIL("[preference_type] has a non-unique savefile_key `[preference.savefile_key]`!")

		known_savefile_keys += preference.savefile_key

/// Requires all main features have a main_feature_name
/datum/unit_test/preferences_valid_main_feature_name

/datum/unit_test/preferences_valid_main_feature_name/Run()
	for (var/preference_type in GLOB.preference_entries)
		var/datum/preference/choiced/preference = GLOB.preference_entries[preference_type]
		if (!istype(preference))
			continue

		if (preference.category != PREFERENCE_CATEGORY_FEATURES && preference.category != PREFERENCE_CATEGORY_CLOTHING)
			continue

		TEST_ASSERT(!isnull(preference.main_feature_name), "Preference [preference_type] does not have a main_feature_name set!")

/// Validates that every choiced preference with should_generate_icons implements icon_for,
/// and that every one that doesn't, doesn't.
/datum/unit_test/preferences_should_generate_icons_sanity

/datum/unit_test/preferences_should_generate_icons_sanity/Run()
	for (var/preference_type in GLOB.preference_entries)
		var/datum/preference/choiced/choiced_preference = GLOB.preference_entries[preference_type]
		if (!istype(choiced_preference) || choiced_preference.abstract_type == preference_type)
			continue

		var/list/values = choiced_preference.get_choices()

		if (choiced_preference.should_generate_icons)
			for (var/value in values)
				var/icon = choiced_preference.icon_for(value)
				TEST_ASSERT(istype(icon, /datum/universal_icon) || ispath(icon), "[preference_type] gave [icon] as an icon for [value], which is not a valid value")
		else
			var/errored = FALSE

			try
				choiced_preference.icon_for(values[1])
			catch
				errored = TRUE

			TEST_ASSERT(errored, "[preference_type] implemented icon_for, but does not have should_generate_icons = TRUE")

/// Verifies that changing TTS preferences in Character Setup syncs immediately to the active character or silicon.
/datum/unit_test/preferences_tts_live_sync

/datum/unit_test/preferences_tts_live_sync/Run()
	var/old_tts_enabled = SStts.tts_enabled
	var/old_pitch_enabled = SStts.pitch_enabled
	var/old_instruction_enabled = SStts.instruction_enabled
	var/old_rate_enabled = SStts.rate_enabled
	var/list/old_speakers = SStts.available_speakers?.Copy()
	var/list/old_sounds = SStts.supported_sounds?.Copy()
	var/datum/preference/choiced/voice/voice_pref = GLOB.preference_entries[/datum/preference/choiced/voice]
	var/list/old_cached_voices = voice_pref.cached_values?.Copy()

	SStts.tts_enabled = TRUE
	SStts.pitch_enabled = TRUE
	SStts.instruction_enabled = TRUE
	SStts.rate_enabled = TRUE
	SStts.available_speakers = list("test_voice_a", "test_voice_b")
	SStts.supported_sounds = list("laughing")
	voice_pref.cached_values = null

	var/datum/preferences/prefs = new(new /datum/client_interface)
	var/datum/preference_middleware/tts/tts_mw = locate(/datum/preference_middleware/tts) in prefs.middleware
	TEST_ASSERT_NOTNULL(tts_mw, "Expected /datum/preference_middleware/tts in preferences.middleware")

	var/mob/living/carbon/human/consistent/human = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/other_human = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/silicon/robot/borg = allocate(/mob/living/silicon/robot)

	var/char_name = prefs.read_preference(/datum/preference/name/real_name)
	human.real_name = char_name
	other_human.real_name = "[char_name] (Different Slot)"
	other_human.voice = "original_other_voice"

	prefs.write_preference(GLOB.preference_entries[/datum/preference/choiced/voice], "test_voice_a")
	TEST_ASSERT_EQUAL(tts_mw.post_set_preference(human, "tts_voice", "test_voice_a"), FALSE, "post_set_preference must return FALSE so downstream middlewares still run")
	TEST_ASSERT_EQUAL(human.voice, "test_voice_a", "Matching human should immediately receive new tts_voice")

	tts_mw.post_set_preference(other_human, "tts_voice", "test_voice_a")
	TEST_ASSERT_EQUAL(other_human.voice, "original_other_voice", "Non-matching character slot must not overwrite another live character's voice")

	prefs.write_preference(GLOB.preference_entries[/datum/preference/numeric/tts_voice_pitch], 5)
	tts_mw.post_set_preference(human, "tts_voice_pitch", 5)
	TEST_ASSERT_EQUAL(human.pitch, 5, "Matching human should immediately receive new tts_voice_pitch")

	prefs.write_preference(GLOB.preference_entries[/datum/preference/choiced/tts_blip_base], TTS_BLIPS_FEMININE)
	tts_mw.post_set_preference(human, "tts_blip_base", TTS_BLIPS_FEMININE)
	TEST_ASSERT_EQUAL(human.blip_base, "female", "Matching human should immediately receive new tts_blip_base")

	prefs.write_preference(GLOB.preference_entries[/datum/preference/numeric/tts_blip_number], 3)
	tts_mw.post_set_preference(human, "tts_blip_number", 3)
	TEST_ASSERT_EQUAL(human.blip_number, 3, "Matching human should immediately receive new tts_blip_number")

	prefs.write_preference(GLOB.preference_entries[/datum/preference/text/tts_voice_instruction], "沉稳低音")
	tts_mw.post_set_preference(human, "tts_voice_instruction", "沉稳低音")
	TEST_ASSERT_EQUAL(human.tts_instruction, "沉稳低音", "Matching human should immediately receive new tts_voice_instruction")

	prefs.write_preference(GLOB.preference_entries[/datum/preference/numeric/tts_voice_rate], 125)
	tts_mw.post_set_preference(human, "tts_voice_rate", 125)
	TEST_ASSERT_EQUAL(human.tts_rate, 1.25, "Matching human should immediately receive new tts_voice_rate")

	prefs.write_preference(GLOB.preference_entries[/datum/preference/toggle/tts_voiced_emotes], FALSE)
	tts_mw.post_set_preference(human, "tts_voiced_emotes", FALSE)
	TEST_ASSERT_EQUAL(human.tts_voiced_emotes, FALSE, "Matching human should immediately receive new tts_voiced_emotes")

	prefs.write_preference(GLOB.preference_entries[/datum/preference/choiced/voice], "test_voice_b")
	tts_mw.post_set_preference(borg, "tts_voice", "test_voice_b")
	TEST_ASSERT_EQUAL(borg.voice, "test_voice_b", "Active silicon should immediately receive new tts_voice")

	prefs.write_preference(GLOB.preference_entries[/datum/preference/choiced/voice], TTS_VOICE_NONE)
	tts_mw.post_set_preference(borg, "tts_voice", TTS_VOICE_NONE)
	TEST_ASSERT_EQUAL(borg.voice, "", "Active silicon choosing TTS_VOICE_NONE should clear voice immediately")

	prefs.write_preference(GLOB.preference_entries[/datum/preference/numeric/tts_voice_pitch], -4)
	tts_mw.post_set_preference(borg, "tts_voice_pitch", -4)
	TEST_ASSERT_EQUAL(borg.pitch, -4, "Active silicon should immediately receive new tts_voice_pitch")

	SStts.tts_enabled = old_tts_enabled
	SStts.pitch_enabled = old_pitch_enabled
	SStts.instruction_enabled = old_instruction_enabled
	SStts.rate_enabled = old_rate_enabled
	SStts.available_speakers = old_speakers
	SStts.supported_sounds = old_sounds
	voice_pref.cached_values = old_cached_voices
