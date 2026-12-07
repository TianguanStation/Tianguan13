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
