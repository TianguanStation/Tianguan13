/// Regression unit tests for Feedback Center fixes:
/// - #296: Zeta security level alert description non-blank (elevating & lowering)
/// - #308: Pulling and throwing dead mobs/corpses under pixel movement
/// - #309: Heretic focus i18n keys (and all backfilled modular_zubbers LANG keys) + Moon Amulet focus/examine
/// - #312: Action button drag self-drop, cancelled drag mouseup cleanup, and null screen_loc guard
/// - #313: Standalone mech bay recharge port charging without a linked console

/datum/unit_test/feedback_296_zeta_alert

/datum/unit_test/feedback_296_zeta_alert/Run()
	var/zeta_cfg = CONFIG_GET(string/alert_zeta)
	TEST_ASSERT(length(zeta_cfg) > 0, "CONFIG_GET(string/alert_zeta) must not be blank (#296).")
	TEST_ASSERT(findtext(zeta_cfg, "Zeta"), "Zeta alert config string must contain Zeta protocol announcement text.")

	var/datum/security_level/zeta = SSsecurity_level.available_levels["zeta"]
	TEST_ASSERT_NOTNULL(zeta, "SSsecurity_level.available_levels must register zeta.")
	TEST_ASSERT_EQUAL(zeta.elevating_to_announcement, zeta_cfg, "Zeta elevating_to_announcement must match alert_zeta config default.")
	TEST_ASSERT_EQUAL(zeta.lowering_to_announcement, zeta_cfg, "Zeta lowering_to_announcement must match alert_zeta config default.")

#ifdef DMRUN
/datum/unit_test/feedback_308_dead_mob_pixel_pull

/datum/unit_test/feedback_308_dead_mob_pixel_pull/Run()
	TEST_ASSERT(dmrun_cell_movement_enabled(), "Expected dmrun pixel movement enabled during DMRUN unit tests.")

	var/turf/bl = run_loc_floor_bottom_left
	var/turf/puller_start = locate(bl.x + 3, bl.y + 2, bl.z)
	var/turf/corpse_start = locate(bl.x + 4, bl.y + 2, bl.z)
	TEST_ASSERT_NOTNULL(puller_start, "Expected valid puller_start turf.")
	TEST_ASSERT_NOTNULL(corpse_start, "Expected valid corpse_start turf.")

	var/mob/living/carbon/human/consistent/puller = allocate(/mob/living/carbon/human/consistent, puller_start)
	var/mob/living/carbon/human/consistent/corpse = allocate(/mob/living/carbon/human/consistent, corpse_start)
	corpse.death()
	TEST_ASSERT_EQUAL(corpse.stat, DEAD, "Corpse must be DEAD for #308 test.")
	TEST_ASSERT(corpse.dmrun_can_pixel_move(), "Dead mob must remain eligible for pixel movement/tether pulling (#308).")

	var/turf/throw_target = locate(bl.x + 1, bl.y + 2, bl.z)
	corpse.throw_at(throw_target, 3, 1, puller, quickstart = FALSE)
	TEST_ASSERT_NOTNULL(corpse.throwing, "Dead mob throw_at must create a /datum/thrownthing.")
	TEST_ASSERT(corpse.throwing.dmrun_pixel_active, "Dead mob throw must activate continuous pixel throwing (#308).")
	TEST_ASSERT(corpse.throwing.dmrun_can_pixel_throw(corpse), "Dead mob must remain eligible for pixel throwing (#308).")
	corpse.throwing.finalize()
	TEST_ASSERT_NULL(corpse.throwing, "Finalized throw must clear corpse.throwing.")

	puller.start_pulling(corpse)
	TEST_ASSERT_EQUAL(puller.pulling, corpse, "Puller must start pulling the corpse.")
	var/corpse_px_before = dmrun_pixel_x(corpse)

	for(var/i in 1 to 18)
		puller.dmrun_step_direction(WEST, 4)
		TEST_ASSERT_EQUAL(puller.pulling, corpse, "Pulling dead mob must not drop on step [i] (#308).")
		TEST_ASSERT_EQUAL(corpse.pulledby, puller, "Dead mob pulledby must stay puller on step [i] (#308).")

	TEST_ASSERT(dmrun_pixel_x(corpse) < corpse_px_before, "Dragged corpse must move westward with puller under pixel movement.")
	puller.stop_pulling()
#endif

/datum/unit_test/feedback_309_heretic_focus_and_i18n
	var/saved_locale

/datum/unit_test/feedback_309_heretic_focus_and_i18n/Destroy()
	if(!isnull(saved_locale))
		GLOB.i18n_server_locale = saved_locale
	return ..()

/datum/unit_test/feedback_309_heretic_focus_and_i18n/Run()
	saved_locale = GLOB.i18n_server_locale
	var/list/backfilled_keys = list(
		"atom.4166d8078aa2dd2e",
		"atom.a769b9a2a7467e33",
		"client.11f12452629a0a87",
		"client.4c3193563af77d4b",
		"client.ad08a62ae8a1c599",
		"client.d4b38d34aede49c1",
		"datum.1faf45a85395b865",
		"datum.204bab66d42f89d7",
		"datum.37e1335fff457a7e",
		"datum.7041aca4ab75b3bf",
		"datum.8313ec9c9953e9fd",
		"datum.9722c0cd32301eea",
		"datum.a1f607163830989c",
		"datum.abafb3655e1a9bfa",
		"datum.b9b2895c7372615b",
		"datum.bf734d7a92e5d9a8",
		"datum.c1890ebb463b5cfc",
		"datum.c6aee232af052573",
		"datum.d1b58e1c0d140ac4",
		"mob.83a3e96620d7e204",
		"mob.91bcab30acaa083f",
		"obj.1333394cb882a88f",
		"obj.3205b418a6419827",
		"obj.53d2057c7ae56fd0",
		"obj.7adf7d43dd3f7205",
		"obj.9d48857826887912",
		"obj.c4406a2e8d44cbde",
		"obj.fe95d30538213af5",
	)

	GLOB.i18n_server_locale = DEFAULT_UI_LOCALE
	TEST_ASSERT_EQUAL(LANG("datum.37e1335fff457a7e", null), "you need a focus!", "EN catalog must resolve datum.37e1335fff457a7e.")
	for(var/key in backfilled_keys)
		var/en_val = LANG(key, list("A", "B"))
		TEST_ASSERT_NOTEQUAL(en_val, key, "EN catalog must resolve backfilled key [key].")

	if(lang_catalog_locale_is_loaded(LANGUAGE_LOCALE_ZH_HANS))
		GLOB.i18n_server_locale = LANGUAGE_LOCALE_ZH_HANS
		TEST_ASSERT_EQUAL(LANG("datum.37e1335fff457a7e", null), "你需要佩戴焦点！", "zh-Hans catalog must resolve heretic focus warning (#309).")
		for(var/key in backfilled_keys)
			var/zh_val = LANG(key, list("A", "B"))
			TEST_ASSERT_NOTEQUAL(zh_val, key, "zh-Hans catalog must resolve backfilled key [key].")
			GLOB.i18n_server_locale = DEFAULT_UI_LOCALE
			var/en_val = LANG(key, list("A", "B"))
			GLOB.i18n_server_locale = LANGUAGE_LOCALE_ZH_HANS
			TEST_ASSERT_NOTEQUAL(zh_val, en_val, "zh-Hans catalog must provide a Chinese translation for [key].")

	GLOB.i18n_server_locale = saved_locale

	// Verify Moon Amulet acts as a heretic focus, uses fixed examine override, and REF-scoped trait sources work cleanly.
	var/mob/living/carbon/human/consistent/heretic = allocate(/mob/living/carbon/human/consistent)
	heretic.mind_initialize()
	heretic.mind.add_antag_datum(/datum/antagonist/heretic/event)
	TEST_ASSERT(IS_HERETIC(heretic), "Test mob must be a heretic.")
	TEST_ASSERT(!HAS_TRAIT(heretic, TRAIT_ALLOW_HERETIC_CASTING), "Heretic without focus must not have TRAIT_ALLOW_HERETIC_CASTING.")

	var/obj/item/clothing/neck/moon_amulet/amulet = allocate(/obj/item/clothing/neck/moon_amulet)
	TEST_ASSERT(heretic.equip_to_slot_if_possible(amulet, ITEM_SLOT_NECK, disable_warning = TRUE), "Heretic must be able to equip moon_amulet on neck.")
	TEST_ASSERT(HAS_TRAIT(heretic, TRAIT_ALLOW_HERETIC_CASTING), "Equipped moon_amulet must grant TRAIT_ALLOW_HERETIC_CASTING (#309).")

	var/list/examine_lines = amulet.examine(heretic)
	var/joined_examine = examine_lines.Join("\n")
	TEST_ASSERT(findtext(joined_examine, LANG("datum.c6aee232af052573", null)), "Moon amulet examine must include heretic focus notice.")
	TEST_ASSERT(findtext(joined_examine, LANG("obj.4663ae24f01f5d20", null)), "Moon amulet examine must include modular_zubbers moon.dm notice.")

	// Renaming an equipped focus must not leak TRAIT_ALLOW_HERETIC_CASTING on drop (ELEMENT_TRAIT(REF(source))).
	amulet.name = "renamed moonlight amulet"
	heretic.dropItemToGround(amulet, force = TRUE)
	TEST_ASSERT(!HAS_TRAIT(heretic, TRAIT_ALLOW_HERETIC_CASTING), "Dropping a renamed focus must cleanly remove TRAIT_ALLOW_HERETIC_CASTING.")

/datum/unit_test/feedback_312_action_button_drag

/datum/unit_test/feedback_312_action_button_drag/Run()
	var/mob/living/carbon/human/consistent/dummy = allocate(/mob/living/carbon/human/consistent)
	var/datum/client_interface/mock_client = new()
	mock_client.mob = dummy
	dummy.mock_client = mock_client
	dummy.set_hud_used(new dummy.hud_type(dummy))

	var/datum/action/innate/action = new(dummy)
	action.Grant(dummy)
	var/atom/movable/screen/movable/action_button/button = action.viewers[dummy.hud_used]
	TEST_ASSERT_NOTNULL(button, "Granted action must create an action_button on the mob's HUD.")
	TEST_ASSERT_EQUAL(button.location, SCRN_OBJ_IN_LIST, "Action button should start in SCRN_OBJ_IN_LIST.")

	var/atom/movable/screen/button_palette/palette = dummy.hud_used.screen_objects[HUD_MOB_TOGGLE_PALETTE]
	TEST_ASSERT_NOTNULL(palette, "HUD must have a button_palette screen object.")
	TEST_ASSERT_EQUAL(palette.invisibility, INVISIBILITY_ABSTRACT, "Empty button palette should initially be hidden.")

	var/old_usr = usr
	usr = dummy

	// 1. MouseDrag starts landings and registers one-shot COMSIG_CLIENT_MOUSEUP cleanup; self-drop hides landings cleanly.
	button.MouseDrag(button, null, null, null, null, "left=1;screen-loc=1:16,15:16")
	TEST_ASSERT_NOTNULL(button.last_hovored_ref, "MouseDrag must record last_hovored_ref.")
	TEST_ASSERT_NOTNULL(dummy.hud_used.listed_actions.landing, "MouseDrag must generate listed_actions landing.")
	TEST_ASSERT_NOTNULL(dummy.hud_used.palette_actions.landing, "MouseDrag must generate palette_actions landing.")
	TEST_ASSERT_EQUAL(palette.invisibility, INVISIBILITY_NONE, "MouseDrag must reveal button palette landing.")

	button.mouse_drop_dragged(button, dummy, null, null, "left=1;screen-loc=1:16,15:16")
	TEST_ASSERT_NULL(button.last_hovored_ref, "Self-drop must clear last_hovored_ref.")
	TEST_ASSERT_NULL(dummy.hud_used.listed_actions.landing, "Self-drop must clear listed_actions landing.")
	TEST_ASSERT_NULL(dummy.hud_used.palette_actions.landing, "Self-drop must clear palette_actions landing.")
	TEST_ASSERT_EQUAL(palette.invisibility, INVISIBILITY_ABSTRACT, "Self-drop must re-hide empty button palette.")
	TEST_ASSERT_EQUAL(button.location, SCRN_OBJ_IN_LIST, "Self-drop must keep button in SCRN_OBJ_IN_LIST.")

	// 2. Cancelled drag (no MouseDrop, only COMSIG_CLIENT_MOUSEUP) must clean up landings and last_hovored_ref.
	button.MouseDrag(button, null, null, null, null, "left=1;screen-loc=1:16,15:16")
	TEST_ASSERT_NOTNULL(button.last_hovored_ref, "Second MouseDrag must set last_hovored_ref.")
	TEST_ASSERT_NOTNULL(dummy.hud_used.listed_actions.landing, "Second MouseDrag must generate landings.")
	SEND_SIGNAL(mock_client, COMSIG_CLIENT_MOUSEUP, null, null, null, "left=1")
	TEST_ASSERT_NULL(button.last_hovored_ref, "Cancelled drag mouseup must clear last_hovored_ref (#312).")
	TEST_ASSERT_NULL(dummy.hud_used.listed_actions.landing, "Cancelled drag mouseup must clear listed_actions landing (#312).")
	TEST_ASSERT_NULL(dummy.hud_used.palette_actions.landing, "Cancelled drag mouseup must clear palette_actions landing (#312).")
	TEST_ASSERT_EQUAL(palette.invisibility, INVISIBILITY_ABSTRACT, "Cancelled drag mouseup must re-hide empty button palette (#312).")

	// 3. Drop with missing SCREEN_LOC in params must NOT corrupt button position or float it with null screen_loc.
	var/orig_screen_loc = button.screen_loc
	button.MouseDrag(button, null, null, null, null, "left=1;screen-loc=1:16,15:16")
	button.mouse_drop_dragged(run_loc_floor_bottom_left, dummy, null, null, "left=1")
	TEST_ASSERT_EQUAL(button.location, SCRN_OBJ_IN_LIST, "Drop without screen-loc must keep button in SCRN_OBJ_IN_LIST (#312).")
	TEST_ASSERT_EQUAL(button.screen_loc, orig_screen_loc, "Drop without screen-loc must preserve screen_loc (#312).")
	TEST_ASSERT_EQUAL(length(dummy.hud_used.floating_actions), 0, "Drop without screen-loc must not add button to floating_actions.")
	TEST_ASSERT_EQUAL(palette.invisibility, INVISIBILITY_ABSTRACT, "Drop without screen-loc must re-hide empty button palette.")

	// 4. Drop with valid SCREEN_LOC must float the button with non-null screen_loc and hide landings.
	button.MouseDrag(button, null, null, null, null, "left=1;screen-loc=1:16,15:16")
	button.mouse_drop_dragged(run_loc_floor_bottom_left, dummy, null, null, "left=1;screen-loc=7:16,7:16")
	TEST_ASSERT_EQUAL(button.location, SCRN_OBJ_FLOATING, "Valid drop must move button to SCRN_OBJ_FLOATING.")
	TEST_ASSERT_NOTNULL(button.screen_loc, "Valid drop must assign a non-null screen_loc.")
	TEST_ASSERT_NULL(dummy.hud_used.listed_actions.landing, "Valid drop must clear landings.")

	usr = old_usr
	qdel(action)
	mock_client.mob = null
	dummy.mock_client = null
	qdel(mock_client)

/datum/unit_test/feedback_313_mech_bay_standalone_recharge

/datum/unit_test/feedback_313_mech_bay_standalone_recharge/Run()
	var/turf/bl = run_loc_floor_bottom_left
	var/turf/port_turf = locate(bl.x + 1, bl.y + 2, bl.z)
	var/turf/mech_turf = locate(bl.x + 2, bl.y + 2, bl.z)
	var/turf/away_turf = locate(bl.x + 3, bl.y + 2, bl.z)
	TEST_ASSERT_NOTNULL(port_turf, "Expected valid port_turf.")
	TEST_ASSERT_NOTNULL(mech_turf, "Expected valid mech_turf.")
	TEST_ASSERT_NOTNULL(away_turf, "Expected valid away_turf.")

	var/obj/machinery/mech_bay_recharge_port/port = allocate(/obj/machinery/mech_bay_recharge_port, port_turf)
	port.setDir(EAST)
	TEST_ASSERT_NULL(port.recharge_console, "Standalone recharge port must have no linked console.")
	TEST_ASSERT_EQUAL(port.recharging_turf, mech_turf, "Recharge port facing EAST must target mech_turf.")
	TEST_ASSERT(!(port.machine_stat & NOPOWER), "Recharge port in unit test area should be powered.")

	var/obj/vehicle/sealed/mecha/clarke/mech = allocate(/obj/vehicle/sealed/mecha/clarke, mech_turf)
	TEST_ASSERT_NOTNULL(mech.cell, "Test mech must have an internal power cell.")
	mech.cell.charge = 100
	var/charge_before = mech.cell.charge

	port.process(2)
	TEST_ASSERT(mech.cell.charge > charge_before, "Standalone mech bay recharge port without console must charge mech (#313).")
	TEST_ASSERT_EQUAL(port.recharging_mech_ref?.resolve(), mech, "Recharge port must track the recharging mech.")

	// Full cell branch with null recharge_console must not runtime.
	mech.cell.charge = mech.cell.maxcharge
	port.process(2)
	TEST_ASSERT_EQUAL(mech.cell.charge, mech.cell.maxcharge, "Full mech cell must remain full after process.")

	// Departure branch with null recharge_console must clear recharging_mech_ref without runtime.
	mech.forceMove(away_turf)
	port.process(2)
	TEST_ASSERT_NULL(port.recharging_mech_ref, "Recharge port must clear recharging_mech_ref once mech leaves.")
