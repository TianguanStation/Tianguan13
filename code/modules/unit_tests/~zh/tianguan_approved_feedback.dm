/datum/unit_test/tianguan_cybersun_headset/Run()
	var/obj/item/radio/headset/cybersun/crew = allocate(/obj/item/radio/headset/cybersun, run_loc_floor_bottom_left)
	var/obj/item/radio/headset/cybersun/captain/command = allocate(/obj/item/radio/headset/cybersun/captain, run_loc_floor_bottom_left)

	TEST_ASSERT_EQUAL(crew.get_frequency(), FREQ_CYBERSUN, "Crew default radio should use the private frequency.")
	TEST_ASSERT_EQUAL(command.get_frequency(), FREQ_CYBERSUN, "Captain should share the crew's default frequency.")
	TEST_ASSERT(crew.channels[RADIO_CHANNEL_CYBERSUN], "Crew should have access to the encrypted channel.")
	TEST_ASSERT(crew.special_channels & RADIO_SPECIAL_CENTCOM, "The headset must be able to use the private superspace route.")
	TEST_ASSERT(command.command, "Captain should retain command mode.")
	TEST_ASSERT_EQUAL(crew.freqlock, RADIO_FREQENCY_LOCKED, "The assigned frequency should be locked.")
	crew.recalculateChannels()
	TEST_ASSERT_EQUAL(crew.get_frequency(), FREQ_CYBERSUN, "Recalculating encryption must retain the private frequency.")

/datum/unit_test/tianguan_handheld_flash_cooldown/Run()
	var/mob/living/carbon/human/user = allocate(/mob/living/carbon/human/consistent)
	var/obj/item/assembly/flash/handheld/first_flash = allocate(/obj/item/assembly/flash/handheld, user)
	var/obj/item/assembly/flash/handheld/second_flash = allocate(/obj/item/assembly/flash/handheld, user)
	first_flash.burnout_resistance = 1
	second_flash.burnout_resistance = 1

	TEST_ASSERT(first_flash.try_use_flash(user), "The first point flash should discharge immediately.")
	TEST_ASSERT(!second_flash.AOE_flash(range = 0, user = user), "A second device should share the user's point-flash cooldown.")
	TEST_ASSERT_EQUAL(COOLDOWN_TIMELEFT(user, handheld_flash_cooldown), 6 SECONDS, "The discharge should start a six-second cooldown.")
	COOLDOWN_RESET(user, handheld_flash_cooldown)
	TEST_ASSERT(second_flash.AOE_flash(range = 0, user = user), "An area flash should discharge after the cooldown.")
	TEST_ASSERT(!first_flash.try_use_flash(user), "An area flash should also block immediate point flashes.")

/datum/unit_test/tianguan_warden_kaza_ruk_cooldown/Run()
	var/mob/living/carbon/human/attacker = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/defender = allocate(/mob/living/carbon/human/consistent)
	var/datum/martial_art/kaza_ruk/warden/style = allocate(/datum/martial_art/kaza_ruk/warden)
	var/datum/martial_art/kaza_ruk/warden/replacement_style = allocate(/datum/martial_art/kaza_ruk/warden)
	style.streak = "low_sweep"
	TEST_ASSERT(style.check_streak(attacker, defender), "The warden should be able to perform a sweep.")
	TEST_ASSERT(defender.IsKnockdown(), "The initial sweep should knock the target down.")
	TEST_ASSERT_EQUAL(COOLDOWN_TIMELEFT(attacker, warden_kaza_ruk_cooldown), 5 SECONDS, "A successful move starts a five-second cooldown.")
	replacement_style.streak = "quick_choke"
	var/oxygen_loss = defender.get_oxy_loss()
	replacement_style.check_streak(attacker, defender)
	TEST_ASSERT_EQUAL(defender.get_oxy_loss(), oxygen_loss, "Equipping another pair of gloves must not bypass the special-move cooldown.")
	COOLDOWN_RESET(attacker, warden_kaza_ruk_cooldown)
	style.streak = "low_sweep"
	style.check_streak(attacker, defender)
	TEST_ASSERT(COOLDOWN_FINISHED(attacker, warden_kaza_ruk_cooldown), "A sweep blocked by an existing knockdown must not consume the cooldown.")

/datum/unit_test/tianguan_master_of_the_house/Run()
	var/mob/living/carbon/human/hemophage = allocate(/mob/living/carbon/human/consistent)
	TEST_ASSERT(hemophage.add_quirk(/datum/quirk/hemophage, announce = FALSE), "The test subject should receive hemophagia.")
	var/obj/item/organ/heart/hemophage/tumor = hemophage.get_organ_slot(ORGAN_SLOT_HEART)
	TEST_ASSERT(istype(tumor), "Hemophagia should provide a tumor.")
	var/stamina = hemophage.max_stamina
	TEST_ASSERT(HAS_TRAIT_FROM(hemophage, TRAIT_NOBREATH, QUIRK_TRAIT), "Hemophagia should initially provide breathing immunity.")
	hemophage.apply_status_effect(/datum/status_effect/blood_regen_active)
	var/datum/status_effect/hemophage_master_of_the_house/house = hemophage.apply_status_effect(/datum/status_effect/hemophage_master_of_the_house)
	TEST_ASSERT_NOTNULL(house, "The house effect should be applied.")
	TEST_ASSERT(!hemophage.has_status_effect(/datum/status_effect/blood_regen_active), "House mode should stop spending blood on tissue repair.")
	var/baseline_blood = tumor.max_blood_capacity * 0.5
	hemophage.set_blood_volume(baseline_blood)
	TEST_ASSERT(!house.try_regenerate_blood(tumor.max_blood_capacity, 2), "Blood should not regenerate before a successful breath.")
	TEST_ASSERT_EQUAL(hemophage.get_blood_volume(), baseline_blood, "A failed breath should not restore blood.")
	hemophage.failed_last_breath = FALSE
	TEST_ASSERT(house.try_regenerate_blood(tumor.max_blood_capacity, 2), "Normal breathing should allow recovery.")
	TEST_ASSERT_EQUAL(hemophage.get_blood_volume(), baseline_blood + 1, "Normal breathing should restore half a unit per second.")
	var/blood_limit = tumor.max_blood_capacity * 0.6
	hemophage.set_blood_volume(blood_limit - 0.5)
	house.try_regenerate_blood(tumor.max_blood_capacity, 2)
	TEST_ASSERT_EQUAL(hemophage.get_blood_volume(), blood_limit, "House mode should stop at 60 percent capacity.")
	TEST_ASSERT(!HAS_TRAIT_FROM(hemophage, TRAIT_NOBREATH, QUIRK_TRAIT), "The active effect should require breathing.")
	TEST_ASSERT_EQUAL(hemophage.max_stamina, stamina * 0.5, "The active effect should halve stamina.")
	tumor.Remove(hemophage, special = TRUE)
	TEST_ASSERT(!hemophage.has_status_effect(/datum/status_effect/hemophage_master_of_the_house), "Removing the tumor should end the effect.")
	TEST_ASSERT_EQUAL(hemophage.max_stamina, stamina, "Removing the effect should restore the initial stamina.")
	TEST_ASSERT(HAS_TRAIT_FROM(hemophage, TRAIT_NOBREATH, QUIRK_TRAIT), "The remaining quirk should again provide breathing immunity.")
	qdel(tumor)

/datum/unit_test/tianguan_pacifist_job_restrictions/Run()
	for(var/job_type in list(/datum/job/chief_medical_officer, /datum/job/captain, /datum/job/quartermaster, /datum/job/research_director))
		var/datum/job/job = SSjob.get_job_type(job_type)
		TEST_ASSERT(!("Pacifist" in job.banned_quirks), "[job_type] should allow Pacifist.")
		TEST_ASSERT("Blind" in job.banned_quirks, "[job_type] should retain its other restrictions.")
	for(var/job_type in list(/datum/job/security_officer, /datum/job/head_of_security, /datum/job/blueshield))
		var/datum/job/job = SSjob.get_job_type(job_type)
		TEST_ASSERT("Pacifist" in job.banned_quirks, "[job_type] should still disallow Pacifist.")

/datum/unit_test/tianguan_moonstation_bunker_access/Run()
	var/obj/machinery/door/airlock/vault/door = allocate(/obj/machinery/door/airlock/vault)
	var/obj/effect/mapping_helpers/airlock/access/any/command/tianguan_secure_bunker/helper = allocate(/obj/effect/mapping_helpers/airlock/access/any/command/tianguan_secure_bunker)
	helper.payload(door)
	var/list/head_trims = list(
		/datum/id_trim/job/captain,
		/datum/id_trim/job/head_of_personnel,
		/datum/id_trim/job/head_of_security,
		/datum/id_trim/job/chief_engineer,
		/datum/id_trim/job/chief_medical_officer,
		/datum/id_trim/job/research_director,
		/datum/id_trim/job/quartermaster,
		/datum/id_trim/job/nanotrasen_consultant,
		/datum/id_trim/job/blueshield,
	)
	for(var/trim_path in head_trims)
		var/datum/id_trim/job/trim = SSid_access.trim_singletons_by_path[trim_path]
		TEST_ASSERT(door.check_access_list(trim.minimal_access | trim.minimal_wildcard_access), "[trim_path] should open the main bunker door.")
	for(var/trim_path in list(/datum/id_trim/job/bridge_assistant, /datum/id_trim/job/security_officer, /datum/id_trim/job/cargo_technician))
		var/datum/id_trim/job/trim = SSid_access.trim_singletons_by_path[trim_path]
		TEST_ASSERT(!door.check_access_list(trim.minimal_access | trim.minimal_wildcard_access), "[trim_path] should not open the main bunker door.")

/datum/unit_test/tianguan_ore_vent_timed_waves/Run()
	var/obj/structure/ore_vent/vent = allocate(/obj/structure/ore_vent)
	var/mob/living/basic/node_drone/node = allocate(/mob/living/basic/node_drone, get_turf(vent))
	vent.node = node
	vent.wave_timer = 2
	vent.defending_mobs = list(/mob/living/basic/mining/cazador)
	vent.start_wave_defense()
	var/datum/component/spawner/spawner = vent.GetComponent(/datum/component/spawner)
	spawner.effect = null // Spawn synchronously so the test can step the wave timer.
	spawner.max_spawn_per_attempt = 1
	for(var/expected_waves in 1 to 2)
		COOLDOWN_RESET(spawner, spawn_delay)
		spawner.try_spawn_mob()
		TEST_ASSERT_EQUAL(spawner.completed_waves, expected_waves, "A living mob from a previous wave must not block the next one.")
		TEST_ASSERT_EQUAL(length(spawner.spawned_things), expected_waves, "The previous attackers should still be alive.")
		var/datum/weakref/latest = spawner.spawned_things[expected_waves]
		allocated += latest.resolve()
	vent.handle_wave_conclusion(node)
	TEST_ASSERT(!vent.tapped, "A movement signal from the drone on the same turf should not finish the defense.")
	COOLDOWN_RESET(spawner, spawn_delay)
	spawner.try_spawn_mob()
	TEST_ASSERT(vent.tapped, "The vent should start producing ore even while attackers are alive.")
	TEST_ASSERT(QDELETED(spawner), "Completed drilling should stop spawning attackers.")

/datum/unit_test/tianguan_regular_pay_and_starting_funds/Run()
	var/datum/job/assistant = SSjob.get_job_type(/datum/job/assistant)
	var/datum/job/engineer = SSjob.get_job_type(/datum/job/station_engineer)
	var/datum/job/chief = SSjob.get_job_type(/datum/job/chief_engineer)
	var/datum/job/bridge_assistant = SSjob.get_job_type(/datum/job/bridge_assistant)
	TEST_ASSERT_EQUAL(assistant.tianguan_starting_funds(), 300, "Assistants should receive 300 starting credits.")
	TEST_ASSERT_EQUAL(engineer.tianguan_starting_funds(), 500, "Crew should receive 500 starting credits.")
	TEST_ASSERT_EQUAL(chief.tianguan_starting_funds(), 800, "Command should receive 800 starting credits.")
	TEST_ASSERT_EQUAL(bridge_assistant.tianguan_starting_funds(), 500, "Bridge assistants should receive the crew amount.")
	var/datum/bank_account/account = allocate(/datum/bank_account, "Payroll test", engineer, 1, FALSE)
	TEST_ASSERT_EQUAL(account.get_regular_paycheck(), 50, "Regular crew should still receive a base paycheck of 50 CR.")
	account.payday_modifier = 1.5
	var/station_target = SSeconomy.station_target
	var/paid = account.payday(1, free = TRUE)
	SSeconomy.station_target = station_target
	TEST_ASSERT(paid, "A raised paycheck should reach the employee account.")
	TEST_ASSERT_EQUAL(account.account_balance, 75, "A 50 percent raise must survive the single-paycheck cap.")
	account.payday_modifier = 1.7
	TEST_ASSERT_EQUAL(account.get_regular_paycheck(), 85, "An exceptional 70 percent raise should be possible.")
	var/obj/machinery/computer/accounting/console = allocate(/obj/machinery/computer/accounting)
	var/mob/living/carbon/human/consistent/clerk = allocate(/mob/living/carbon/human/consistent)
	var/obj/item/card/id/card = allocate(/obj/item/card/id/advanced/silver)
	clerk.put_in_hands(card)
	card.access = list(ACCESS_COMMAND)
	TEST_ASSERT(!console.can_manage_payroll(clerk), "General command access should not allow payroll changes.")
	card.access = list(ACCESS_CAPTAIN, ACCESS_HOP)
	card.trim = SSid_access.trim_singletons_by_path[/datum/id_trim/job/blueshield]
	TEST_ASSERT(!console.can_manage_payroll(clerk), "Escort access should not include payroll management.")
	card.trim = SSid_access.trim_singletons_by_path[/datum/id_trim/job/head_of_personnel]
	TEST_ASSERT(console.can_manage_payroll(clerk), "The Head of Personnel should manage payroll.")

/datum/unit_test/tianguan_cargo_approved_changes/Run()
	var/obj/machinery/computer/cargo/express/console = allocate(/obj/machinery/computer/cargo/express)
	var/datum/supply_pack/lighting = SSshuttle.supply_packs[/datum/supply_pack/goody/rapid_lighting_device]
	var/datum/supply_pack/gloves = SSshuttle.supply_packs[/datum/supply_pack/goody/sologamermitts]
	var/datum/supply_pack/ammo = SSshuttle.supply_packs[/datum/supply_pack/goody/dumdum38]
	TEST_ASSERT_NOTNULL(lighting, "The lighting pack should be registered.")
	TEST_ASSERT_NOTNULL(gloves, "The gloves pack should be registered.")
	TEST_ASSERT_NOTNULL(ammo, "The ammo pack should be registered.")
	TEST_ASSERT(console.can_buy_publicly(lighting), "Cargo funds should buy the approved lighting tool.")
	TEST_ASSERT(console.can_buy_publicly(gloves), "Cargo funds should buy the approved gloves.")
	TEST_ASSERT(!console.can_buy_publicly(ammo), "A private ammo pack must not become a public purchase.")
	console.cargo_account = ACCOUNT_INT
	TEST_ASSERT(!console.can_buy_publicly(lighting), "The extra public list should only apply to station Cargo.")
	var/obj/item/mod/control/pre_equipped/loader/loader = allocate(/obj/item/mod/control/pre_equipped/loader)
	TEST_ASSERT_EQUAL(loader.slot_flags, ITEM_SLOT_BELT, "The loader should occupy the belt slot.")
	TEST_ASSERT(istype(loader.atom_storage, /datum/storage/mod_storage/belt), "It should use compact belt storage.")
	for(var/obj/item/mod/module/tool as anything in loader.modules)
		TEST_ASSERT(tool.has_required_parts(loader.mod_parts), "[tool.type] should remain usable on the belt loader.")
	var/obj/structure/closet/secure_closet/quartermaster/locker = allocate(/obj/structure/closet/secure_closet/quartermaster)
	locker.PopulateContents()
	TEST_ASSERT(locate(/obj/item/flatpacked_machine) in locker, "The quartermaster locker should contain a rapid construction fabricator.")
