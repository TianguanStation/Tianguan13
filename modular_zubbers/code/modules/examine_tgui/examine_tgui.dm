/atom/movable/screen/map_view/examine_panel_screen/proc/update_character(mob/target)
	var/mutable_appearance/current_mob_appearance = new(target.appearance)
	current_mob_appearance.setDir(SOUTH)
	current_mob_appearance.transform = matrix() // We reset their rotation, in case they're lying down.

	// In case they're pixel-shifted, we bring 'em back!
	current_mob_appearance.pixel_x = 0
	current_mob_appearance.pixel_y = 0
	cut_overlays()
	add_overlay(current_mob_appearance)

/datum/examine_panel
	/// Mob that the examine panel belongs to.
	var/mob/living/holder
	/// Lazy assoc list of viewers to screens
	var/list/viewer_screens


/mob/living/carbon/human/Destroy()
	QDEL_NULL(tgui)
	. = ..()

/mob/living/silicon/Destroy()
	QDEL_NULL(examine_panel)
	. = ..()

/datum/examine_panel/ui_state(mob/user)
	return GLOB.always_state

/datum/examine_panel/ui_close(mob/user)
	var/viewer_screen = LAZYACCESS(viewer_screens, user)
	LAZYREMOVE(viewer_screens, user)
	qdel(viewer_screen)

/datum/examine_panel/Destroy(force)
	holder = null
	QDEL_LIST_ASSOC_VAL(viewer_screens)
	. = ..()

/datum/examine_panel/ui_interact(mob/user, datum/tgui/ui)
	var/atom/movable/screen/map_view/examine_panel_screen/viewer_screen = LAZYACCESS(viewer_screens, user)
	if(isnull(viewer_screen))
		viewer_screen = new
		viewer_screen.generate_view("examine_panel_[REF(holder)]_[REF(user)]_map")
		viewer_screen.update_character(holder)
		LAZYSET(viewer_screens, user, viewer_screen)

	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "ExaminePanel")
		ui.open()
		viewer_screen.display_to(user, ui.window)


/datum/examine_panel/proc/localize_pref_value(value)
	if(GLOB.i18n_server_locale == DEFAULT_UI_LOCALE || !istext(value))
		return value
	var/static/list/pref_keys = list(
		"Unset" = "manual.examine_pref_unset",
		"Check OOC" = "manual.examine_pref_check_ooc",
		"Check OOC Notes" = "manual.examine_pref_check_ooc_notes",
		"No Preference" = "manual.examine_pref_no_preference",
		"A few sentences" = "manual.examine_pref_few_sentences",
		"1-2 Paragraphs" = "manual.examine_pref_1_2_paragraphs",
		"Multi-Paragraph" = "manual.examine_pref_multi_paragraph",
		"I'll Match You" = "manual.examine_pref_match_you",
		"Approach IC" = "manual.examine_pref_approach_ic",
		"Approach OOC" = "manual.examine_pref_approach_ooc",
		"Any" = "manual.examine_pref_any",
		"Both" = "manual.examine_pref_both",
		"See Below" = "manual.examine_pref_see_below",
		"Yes" = "manual.examine_pref_yes",
		"No" = "manual.examine_pref_no",
		"No ERP" = "manual.examine_pref_no_erp",
		"Maybe" = "manual.examine_pref_maybe",
		"Ask" = "manual.examine_pref_ask",
		"Ask (L)OOC" = "manual.examine_pref_ask_looc",
		"None" = "manual.examine_pref_none",
		"Male" = "manual.examine_pref_male",
		"Female" = "manual.examine_pref_female",
		"Nonbinary" = "manual.examine_pref_nonbinary",
		"Genderfluid" = "manual.examine_pref_genderfluid",
		"Trans" = "manual.examine_pref_trans",
		"Transmasc" = "manual.examine_pref_transmasc",
		"Transfem" = "manual.examine_pref_transfem",
		"Andromorph" = "manual.examine_pref_andromorph",
		"Gynomorph" = "manual.examine_pref_gynomorph",
		"Agender" = "manual.examine_pref_agender",
		"Plural" = "manual.examine_pref_plural",
		"Omnigender" = "manual.examine_pref_omnigender",
		"Straight" = "manual.examine_pref_straight",
		"Lesbian" = "manual.examine_pref_lesbian",
		"Gay" = "manual.examine_pref_gay",
		"Bisexual" = "manual.examine_pref_bisexual",
		"Pansexual" = "manual.examine_pref_pansexual",
		"Polysexual" = "manual.examine_pref_polysexual",
		"Asexual" = "manual.examine_pref_asexual",
		"Aromantic" = "manual.examine_pref_aromantic",
		"Aro/Ace" = "manual.examine_pref_aro_ace",
		"Skoliosexual" = "manual.examine_pref_skoliosexual",
		"Omnisexual" = "manual.examine_pref_omnisexual",
		"Top - Dom" = "manual.examine_pref_top_dom",
		"Top - Switch" = "manual.examine_pref_top_switch",
		"Top - Sub" = "manual.examine_pref_top_sub",
		"Verse-Top - Dom" = "manual.examine_pref_verse_top_dom",
		"Verse-Top - Switch" = "manual.examine_pref_verse_top_switch",
		"Verse-Top - Sub" = "manual.examine_pref_verse_top_sub",
		"Verse - Dom" = "manual.examine_pref_verse_dom",
		"Verse - Switch" = "manual.examine_pref_verse_switch",
		"Verse - Sub" = "manual.examine_pref_verse_sub",
		"Verse-Bottom - Dom" = "manual.examine_pref_verse_bottom_dom",
		"Verse-Bottom - Switch" = "manual.examine_pref_verse_bottom_switch",
		"Verse-Bottom - Sub" = "manual.examine_pref_verse_bottom_sub",
		"Bottom - Dom" = "manual.examine_pref_bottom_dom",
		"Bottom - Switch" = "manual.examine_pref_bottom_switch",
		"Bottom - Sub" = "manual.examine_pref_bottom_sub",
		"Yes - Dom" = "manual.examine_pref_yes_dom",
		"Yes - Switch" = "manual.examine_pref_yes_switch",
		"Yes - Sub" = "manual.examine_pref_yes_sub",
		"Yes - Pred" = "manual.examine_pref_yes_pred",
		"Yes - Prey" = "manual.examine_pref_yes_prey",
		"Always/Whenever" = "manual.examine_pref_always_whenever",
		"Gameplay Only" = "manual.examine_pref_gameplay_only",
		"Roleplay only" = "manual.examine_pref_roleplay_only",
		"Mechanical only" = "manual.examine_pref_mechanical_only",
		"Mechanical and Roleplay" = "manual.examine_pref_mechanical_and_roleplay",
	)
	var/key = pref_keys[value]
	return key ? LANG(key, null) : value

/datum/examine_panel/ui_data(mob/user)
	. = ..()
	var/list/data = .

	var/datum/preferences/preferences = holder.client?.prefs

	var/flavor_text
	var/custom_species
	var/custom_species_lore
	var/obscured
	var/name = ""
	var/obscurity_examine_pref = preferences?.read_preference(/datum/preference/toggle/obscurity_examine)
	var/ooc_notes = ""
	var/headshot = ""
	var/art_ref = ""
	var/character_ad = ""

	var/display_gender = preferences?.read_preference(/datum/preference/choiced/display_gender)
	var/emote_length = preferences?.read_preference(/datum/preference/choiced/emote_length)
	var/approach = preferences?.read_preference(/datum/preference/choiced/approach_pref)
	var/furries = preferences?.read_preference(/datum/preference/choiced/directory_character_prefs/furry_pref)
	var/scalies = preferences?.read_preference(/datum/preference/choiced/directory_character_prefs/scalie_pref)
	var/others = preferences?.read_preference(/datum/preference/choiced/directory_character_prefs/other_pref)
	var/demihumans = preferences?.read_preference(/datum/preference/choiced/directory_character_prefs/demihuman_pref)
	var/humans = preferences?.read_preference(/datum/preference/choiced/directory_character_prefs/human_pref)

	//  Handle OOC notes first
	if(preferences)
		if(display_gender != "Unset")
			character_ad += LANG("manual.examine_ad_gender", list(localize_pref_value(display_gender))) + "\n"
		character_ad += LANG("manual.examine_ad_emote_length", list(localize_pref_value(emote_length))) + "\n"
		character_ad += LANG("manual.examine_ad_approach", list(localize_pref_value(approach))) + "\n"
		character_ad += LANG("manual.examine_ad_furries_row", list(localize_pref_value(furries), localize_pref_value(scalies), localize_pref_value(others))) + "\n"
		character_ad += LANG("manual.examine_ad_demis_row", list(localize_pref_value(demihumans), localize_pref_value(humans))) + "\n"
		character_ad += "\n"
		character_ad += preferences.read_preference(/datum/preference/text/character_ad)

		// Now we handle silicon and/or human, order doesn't really matter
		// If other variants of mob/living need to be handled at some point, put them here
		if(issilicon(holder))
			flavor_text = preferences.read_preference(/datum/preference/text/silicon_flavor_text)
			// Silicon prefs and headshot
			custom_species = preferences.read_preference(/datum/preference/text/custom_species/silicon)
			custom_species_lore = preferences.read_preference(/datum/preference/text/custom_species_lore/silicon)
			ooc_notes += preferences.read_preference(/datum/preference/text/ooc_notes/silicon)
			headshot += preferences.read_preference(/datum/preference/text/headshot/silicon)
			name = holder.name

		//Round Removal opt in stuff
		if(CONFIG_GET(flag/use_rr_opt_in_preferences))
			var/rr_prefs = preferences.read_preference(/datum/preference/toggle/be_round_removed)
			ooc_notes += "\n"
			ooc_notes += LANG("_root.examine_rr_opt_in", list(rr_prefs ? "Yes" : "No"))
			ooc_notes += "\n"

	if(ishuman(holder))
		var/mob/living/carbon/human/holder_human = holder
		obscured = (holder_human.covered_slots & HIDEFACE) && obscurity_examine_pref

		//Check if the mob is obscured, then continue to headshot and species lore
		ooc_notes += holder_human.dna?.features["ooc_notes"]
		if((obscured || !holder_human.dna) && !isobserver(user))
			custom_species = "Obscured"
			custom_species_lore = "Obscured"
			flavor_text = "Obscured"
			name = "Unknown"
		else
			headshot = holder_human.dna.features["headshot"]
			flavor_text = holder_human.dna.features["flavor_text"]
			art_ref = holder_human.dna.features["art_ref"]
			name = holder.name

		//Custom species handling. Reports the normal custom species if there is not one set.
			if(holder_human.dna.species.lore_protected || holder_human.dna.features["custom_species"] == "")
				custom_species = holder_human.dna.species.name
			else
				custom_species = holder_human.dna.features["custom_species"]
		//Custom species lore handling. Reports the species lore with summary if there is not one set. Does this separately so you can name your subrace without the lore changing.
			if(holder_human.dna.species.lore_protected || !holder_human.dna.features["custom_species_lore"] || holder_human.dna.features["custom_species_lore"] == "")
				var/list/desc = holder_human.dna.species.get_species_description()
				var/list/lore = holder_human.dna.species.get_species_lore()
				// ZH EDIT ADDITION START - I18N: translate default paragraphs before joining them.
				desc = lang_reverse_string_list(desc)
				lore = lang_reverse_string_list(lore)
				// ZH EDIT ADDITION END
				custom_species_lore += desc.Join("\n\n")
				custom_species_lore += "\n\n\n"
				custom_species_lore += lore.Join("\n\n")
			else
				custom_species_lore = holder_human.dna.features["custom_species_lore"]

	var/atom/movable/screen/map_view/examine_panel_screen/viewer_screen = LAZYACCESS(viewer_screens, user)

	data["obscured"] = obscured ? TRUE : FALSE
	data["character_name"] = name
	data["assigned_map"] = viewer_screen?.assigned_map
	data["flavor_text"] = flavor_text
	data["ooc_notes"] = ooc_notes
	data["custom_species"] = custom_species
	data["custom_species_lore"] = custom_species_lore
	data["headshot"] = headshot
	data["art_ref"] = art_ref
	data["character_ad"] = character_ad
	return data
