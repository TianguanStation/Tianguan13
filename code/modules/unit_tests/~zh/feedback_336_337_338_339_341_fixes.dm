/// Regression unit tests for Feedback Center fixes:
/// - #341: span_* macro parameter parenthesization (ternary precedence) & /datum/status_effect/tased end_tase / fullheal
/// - #337: modular_zubbers autolathe design disks typepaths, /datum/design/super_battery AUTOLATHE flag, and autolathe busy reset
/// - #339: quick-gather / storage insertion resets floor pixel_x/y/w/z offsets to base_pixel_*
/// - #336: custom preference chat color persists across name changes / ID removal, process_chat_color hue range, and merged ID dropped()
/// - #338: Chinese text allowed in custom drink name/desc and renamed custom desc preserved verbatim
/// - #229: Botanical Chem Dispenser circuitboard distinct name, service color, and zh-Hans localization

/datum/unit_test/feedback_341_span_macros_and_taser

/datum/unit_test/feedback_341_span_macros_and_taser/Run()
	// 1. span_* macros must parenthesize their parameter so ?: binds inside the macro argument
	var/datum/test_ref = new()
	var/datum/null_ref = null
	TEST_ASSERT_EQUAL(span_warning(TRUE ? "a" : "b"), "<span class='warning'>a</span>", "span_warning(TRUE ? ...) must not hit + vs ?: precedence crash (#341).")
	TEST_ASSERT_EQUAL(span_warning(FALSE ? "a" : "b"), "<span class='warning'>b</span>", "span_warning(FALSE ? ...) must evaluate false branch cleanly (#341).")
	TEST_ASSERT_EQUAL(span_danger(test_ref ? "a" : "b"), "<span class='danger'>a</span>", "span_danger(datum_ref ? ...) must evaluate cleanly without type mismatch (#341).")
	TEST_ASSERT_EQUAL(span_danger(null_ref ? "a" : "b"), "<span class='danger'>b</span>", "span_danger(null_ref ? ...) must evaluate false branch cleanly (#341).")
	TEST_ASSERT_EQUAL(span_notice(TRUE ? "yes" : "no"), "<span class='notice'>yes</span>", "span_notice(TRUE ? ...) must evaluate cleanly (#341).")
	TEST_ASSERT_EQUAL(span_pink(TRUE ? "p" : "q"), "<span class='pink'>p</span>", "Skyrat span_pink ternary must evaluate cleanly (#341).")
	TEST_ASSERT_EQUAL(span_subtle(TRUE ? "s" : "t"), "<span class='subtle'>s</span>", "Bubber span_subtle ternary must evaluate cleanly (#341).")
	TEST_ASSERT_EQUAL(span_love(TRUE ? "l" : "m"), "<span class='love'>l</span>", "Splurt span_love ternary must evaluate cleanly (#341).")
	TEST_ASSERT_EQUAL(span_tooltip(TRUE ? "tip" : "no", FALSE ? "bad" : "body"), "<span data-component=\"Tooltip\" data-content=\"tip\" class=\"tooltip\">body</span>", "span_tooltip must parenthesize both parameters (#341).")
	qdel(test_ref)

	// 2. /datum/status_effect/tased end_tase() must cleanly delete the status effect and support fullheal
	var/mob/living/carbon/human/consistent/victim = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/shooter = allocate(/mob/living/carbon/human/consistent)
	var/obj/item/gun/energy/taser/taser = allocate(/obj/item/gun/energy/taser)

	var/datum/status_effect/tased/effect = victim.apply_status_effect(/datum/status_effect/tased, taser, shooter)
	TEST_ASSERT_NOTNULL(effect, "Precondition: victim must receive /datum/status_effect/tased.")
	TEST_ASSERT_EQUAL(effect.remove_on_fullheal, TRUE, "/datum/status_effect/tased must have remove_on_fullheal = TRUE (#341).")
	TEST_ASSERT_EQUAL(effect.heal_flag_necessary, HEAL_CC_STATUS, "/datum/status_effect/tased must have heal_flag_necessary = HEAL_CC_STATUS (#341).")

	effect.end_tase()
	TEST_ASSERT(QDELETED(effect), "end_tase() must delete the tased status effect cleanly with zero runtime (#341).")
	TEST_ASSERT(!victim.has_status_effect(/datum/status_effect/tased), "Victim must no longer have /datum/status_effect/tased after end_tase() (#341).")

	var/datum/status_effect/tased/heal_effect = victim.apply_status_effect(/datum/status_effect/tased, taser, shooter)
	TEST_ASSERT_NOTNULL(heal_effect, "Precondition: victim must receive second /datum/status_effect/tased.")
	victim.fully_heal(HEAL_CC_STATUS)
	TEST_ASSERT(QDELETED(heal_effect), "fully_heal(HEAL_CC_STATUS) must remove /datum/status_effect/tased (#341).")

/datum/unit_test/feedback_337_autolathe_advpart_disks

/datum/unit_test/feedback_337_autolathe_advpart_disks/Run()
	var/obj/item/disk/design_disk/advanced_parts/adv_disk = allocate(/obj/item/disk/design_disk/advanced_parts)
	var/obj/item/disk/design_disk/high_tech_parts/ht_disk = allocate(/obj/item/disk/design_disk/high_tech_parts)

	TEST_ASSERT(length(adv_disk.blueprints) > 0, "advanced_parts disk must have blueprints (#337).")
	TEST_ASSERT(length(ht_disk.blueprints) > 0, "high_tech_parts disk must have blueprints (#337).")

	for(var/design_path in adv_disk.blueprints + ht_disk.blueprints)
		TEST_ASSERT(ispath(design_path, /datum/design), "Disk blueprint [design_path] must be a /datum/design typepath, not an instance (#337).")
		var/datum/design/design = SSresearch.techweb_designs[design_path]
		TEST_ASSERT_NOTNULL(design, "Disk blueprint [design_path] must exist in SSresearch.techweb_designs (#337).")
		TEST_ASSERT(design.build_type & AUTOLATHE, "Disk blueprint [design_path] must have AUTOLATHE in build_type (#337).")

	var/datum/design/super_battery_design = SSresearch.techweb_designs[/datum/design/super_battery]
	TEST_ASSERT_NOTNULL(super_battery_design, "/datum/design/super_battery must exist in SSresearch.techweb_designs (#337).")
	TEST_ASSERT((super_battery_design.build_type & (PROTOLATHE | AWAY_LATHE | AUTOLATHE | MECHFAB)) == (PROTOLATHE | AWAY_LATHE | AUTOLATHE | MECHFAB), "/datum/design/super_battery must include AUTOLATHE while preserving existing build_type flags (#337).")

	// Upload disks to an autolathe and verify busy resets to FALSE and designs import cleanly
	var/obj/machinery/autolathe/lathe = allocate(/obj/machinery/autolathe)
	lathe.machine_stat = NONE
	var/mob/living/carbon/human/consistent/user = allocate(/mob/living/carbon/human/consistent)
	user.put_in_active_hand(adv_disk)
	var/upload_result = lathe.base_item_interaction(user, adv_disk)
	TEST_ASSERT_EQUAL(upload_result, ITEM_INTERACT_SUCCESS, "Uploading advanced_parts disk to autolathe must succeed (#337).")
	TEST_ASSERT_EQUAL(lathe.busy, FALSE, "Autolathe must not remain busy = TRUE after disk upload (#337).")
	TEST_ASSERT(/datum/design/super_battery in lathe.imported_designs, "super_battery must be imported into autolathe (#337).")

	// Legacy instance blueprint compatibility + non-null guard in ui_static_data
	var/obj/item/disk/design_disk/legacy_disk = allocate(/obj/item/disk/design_disk)
	var/datum/design/legacy_instance = new /datum/design/super_capacitor()
	legacy_disk.blueprints = list(legacy_instance)
	user.dropItemToGround(adv_disk)
	user.put_in_active_hand(legacy_disk)
	lathe.base_item_interaction(user, legacy_disk)
	TEST_ASSERT_EQUAL(lathe.busy, FALSE, "Autolathe must reset busy even on legacy design instance disks (#337).")
	TEST_ASSERT(/datum/design/super_capacitor in lathe.imported_designs, "Autolathe must coerce legacy design instances to typepaths (#337).")
	qdel(legacy_instance)

	// Guard against null lookup in handle_designs / ui_static_data
	LAZYSET(lathe.imported_designs, /datum/design, TRUE)
	var/list/static_data = lathe.ui_static_data(user)
	TEST_ASSERT(islist(static_data), "autolathe ui_static_data must tolerate missing techweb_designs entries cleanly (#337).")

/datum/unit_test/feedback_339_storage_pixel_offset_reset

/datum/unit_test/feedback_339_storage_pixel_offset_reset/Run()
	var/obj/item/storage/pill_bottle/bottle = allocate(/obj/item/storage/pill_bottle)
	var/obj/item/reagent_containers/applicator/pill/floor_pill = allocate(/obj/item/reagent_containers/applicator/pill)

	floor_pill.pixel_x = floor_pill.base_pixel_x + 7
	floor_pill.pixel_y = floor_pill.base_pixel_y - 6
	floor_pill.pixel_w = floor_pill.base_pixel_w + 3
	floor_pill.pixel_z = floor_pill.base_pixel_z - 4

	var/inserted = bottle.atom_storage.attempt_insert(floor_pill, override = TRUE, messages = FALSE)
	TEST_ASSERT(inserted, "Precondition: floor pill must insert into pill bottle.")
	TEST_ASSERT_EQUAL(floor_pill.loc, bottle, "Precondition: pill must be inside pill bottle.")
	TEST_ASSERT_EQUAL(floor_pill.pixel_x, floor_pill.base_pixel_x, "Storage insertion must reset pixel_x to base_pixel_x (#339).")
	TEST_ASSERT_EQUAL(floor_pill.pixel_y, floor_pill.base_pixel_y, "Storage insertion must reset pixel_y to base_pixel_y (#339).")
	TEST_ASSERT_EQUAL(floor_pill.pixel_w, floor_pill.base_pixel_w, "Storage insertion must reset pixel_w to base_pixel_w (#339).")
	TEST_ASSERT_EQUAL(floor_pill.pixel_z, floor_pill.base_pixel_z, "Storage insertion must reset pixel_z to base_pixel_z (#339).")

/datum/chatmessage/test_fb336/New()
	return

/datum/unit_test/feedback_336_chat_color_persistence

/datum/unit_test/feedback_336_chat_color_persistence/Run()
	var/test_name = "Fb336 Test Speaker"
	var/chosen_hex = "#44bb66"
	var/expected_color = process_chat_color(chosen_hex, sat_shift = 1, lum_shift = 1)
	var/expected_dark = process_chat_color(chosen_hex, sat_shift = 0.85, lum_shift = 0.85)

	var/mob/living/carbon/human/consistent/speaker = allocate(/mob/living/carbon/human/consistent)
	speaker.fully_replace_character_name(speaker.real_name, test_name)
	speaker.apply_preference_chat_color(chosen_hex)

	TEST_ASSERT_EQUAL(speaker.chat_color, expected_color, "Preference chat color must be applied to speaker (#336).")
	TEST_ASSERT_EQUAL(speaker.chat_color_darkened, expected_dark, "Darkened preference chat color must be applied to speaker (#336).")
	TEST_ASSERT_EQUAL(GLOB.chat_colors_by_mob_name["Unknown"]?[1], "#ffffff", "Renaming from Unknown must never delete Unknown's default white chat color (#336).")

	// Simulate name changing to Unknown (death + ID card removal / disguise) and then speaking
	var/obj/item/card/id/id_card = allocate(/obj/item/card/id)
	id_card.registered_name = test_name
	speaker.equip_to_slot_if_possible(id_card, ITEM_SLOT_ID, disable_warning = TRUE)
	speaker.dropItemToGround(id_card, force = TRUE)
	TEST_ASSERT_EQUAL(speaker.name, test_name, "ID card dropped() must update visible name cleanly without shadowing (#336).")

	speaker.name = "Unknown"
	speaker.chat_color_name = "Unknown"
	speaker.chat_color = "#ffffff"

	var/datum/chatmessage/test_fb336/msg = new()
	var/resolved_voice = speaker.get_voice()
	TEST_ASSERT_EQUAL(resolved_voice, test_name, "Precondition: get_voice() resolves to real_name.")
	TEST_ASSERT_EQUAL(msg.get_chat_color_string(resolved_voice), expected_color, "get_chat_color_string must restore the preference color after name changes (#336).")
	TEST_ASSERT_EQUAL(msg.get_chat_color_string(resolved_voice, darkened = TRUE), expected_dark, "get_chat_color_string(darkened = TRUE) must restore darkened preference color (#336).")
	TEST_ASSERT_EQUAL(msg.get_chat_color_string("Unknown"), "#ffffff", "Unknown voice must stay white (#336).")
	qdel(msg)

	// process_chat_color hue range (180 < hue < 350): enforce 45% floor for dark blues without crushing bright blues
	var/dark_blue_hsl = rgb2num(process_chat_color("#112255"), COLORSPACE_HSL)
	TEST_ASSERT(dark_blue_hsl[3] >= 44, "Dark blue in hue 180..350 must raise luminance to at least ~45% (#336).")
	var/light_blue_hsl = rgb2num(process_chat_color("#88ccff"), COLORSPACE_HSL)
	TEST_ASSERT(light_blue_hsl[3] >= 65, "Light blue in hue 180..350 must not be crushed down to 45% luminance (#336).")

	GLOB.chat_colors_by_mob_name -= test_name

/datum/unit_test/feedback_338_chinese_custom_drink

/datum/unit_test/feedback_338_chinese_custom_drink/Run()
	var/zh_name = "星尘特调"
	var/zh_desc = "特调中文饮品描述，微甜带果香。"
	TEST_ASSERT_EQUAL(reject_bad_text(zh_name, 64, ascii_only = FALSE), zh_name, "reject_bad_text(ascii_only = FALSE) must accept Chinese drink name (#338).")
	TEST_ASSERT_EQUAL(reject_bad_text(zh_desc, 128, ascii_only = FALSE), zh_desc, "reject_bad_text(ascii_only = FALSE) must accept Chinese drink desc (#338).")

	var/prev_locale = GLOB.i18n_server_locale
	GLOB.i18n_server_locale = "zh-Hans"
	var/obj/item/reagent_containers/cup/glass/drinkingglass/glass = allocate(/obj/item/reagent_containers/cup/glass/drinkingglass)
	var/stock_desc_zh = glass.lang_localize_desc_for_display(glass.desc)

	ADD_TRAIT(glass, TRAIT_WAS_RENAMED, SHAKER_LABEL_TRAIT)
	// Unmodified stock desc on a renamed item must still localize
	TEST_ASSERT_EQUAL(glass.lang_localize_desc_for_display(glass.desc), stock_desc_zh, "Renamed item with unmodified initial(desc) must still localize stock desc (#338).")
	// Custom desc on a renamed item must be returned verbatim
	glass.desc = zh_desc
	TEST_ASSERT_EQUAL(glass.lang_localize_desc_for_display(glass.desc), zh_desc, "Renamed item with custom Chinese desc must display verbatim (#338).")
	glass.desc = "welding fuel"
	TEST_ASSERT_EQUAL(glass.lang_localize_desc_for_display(glass.desc), "welding fuel", "Renamed item with custom desc colliding with catalog must not be reverse-translated (#338).")
	GLOB.i18n_server_locale = prev_locale

/datum/unit_test/feedback_229_botanical_chem_dispenser_board

/datum/unit_test/feedback_229_botanical_chem_dispenser_board/Run()
	var/obj/item/circuitboard/machine/chem_dispenser/std_board = allocate(/obj/item/circuitboard/machine/chem_dispenser)
	var/obj/item/circuitboard/machine/chem_dispenser/mutagensaltpeter/bot_board = allocate(/obj/item/circuitboard/machine/chem_dispenser/mutagensaltpeter)

	TEST_ASSERT_EQUAL(initial(bot_board.name), "Botanical Chem Dispenser", "mutagensaltpeter circuitboard must have distinct initial name (#229).")
	TEST_ASSERT_NOTEQUAL(bot_board.name, std_board.name, "Botanical Chem Dispenser circuitboard must have distinct name from standard Chem Dispenser board (#229).")
	TEST_ASSERT_EQUAL(bot_board.greyscale_colors, CIRCUIT_COLOR_SERVICE, "Botanical Chem Dispenser circuitboard should use CIRCUIT_COLOR_SERVICE (#229).")

	var/prev_locale = GLOB.i18n_server_locale
	GLOB.i18n_server_locale = "zh-Hans"
	TEST_ASSERT_EQUAL(bot_board.lang_localize_name_for_display(initial(bot_board.name)), "植物化学分配器", "Botanical Chem Dispenser initial name must localize to 植物化学分配器 (#229).")
	TEST_ASSERT_EQUAL(bot_board.lang_localize_name_for_display(bot_board.name), "植物化学分配器（机器电路板）", "Botanical Chem Dispenser (Machine Board) must localize cleanly (#229).")
	GLOB.i18n_server_locale = prev_locale
