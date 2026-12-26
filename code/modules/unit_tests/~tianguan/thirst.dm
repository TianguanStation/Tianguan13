// state macros are defined later in the DME than unit tests, so use local aliases
#define TIANGUAN_TEST_THIRST_STATE_FULL 1
#define TIANGUAN_TEST_THIRST_STATE_FINE 0
#define TIANGUAN_TEST_THIRST_STATE_HUNGRY -1
#define TIANGUAN_TEST_THIRST_STATE_STARVING -2

/// Regression coverage for thirst initialization, HUD state ranges, drain scaling, hydration, and offline freezing.
/datum/unit_test/tianguan_thirst

/datum/unit_test/tianguan_thirst/Run()
	test_initial_thirst_range()
	test_thirst_state_ranges_are_contiguous()
	test_thirst_rate_scaling_and_offline_freeze()
	test_hydration_scales_with_metabolized_volume()

/datum/unit_test/tianguan_thirst/proc/test_initial_thirst_range()
	for(var/attempt in 1 to 4)
		var/mob/living/carbon/human/consistent/human = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
		TEST_ASSERT(human.water_level >= THIRST_LEVEL_START_MIN, "新角色的口渴值应不低于 THIRST_LEVEL_START_MIN")
		TEST_ASSERT(human.water_level <= THIRST_LEVEL_START_MAX, "新角色的口渴值应不高于 THIRST_LEVEL_START_MAX")

/datum/unit_test/tianguan_thirst/proc/test_thirst_state_ranges_are_contiguous()
	var/last_state = get_thirst_state_for_level(0)
	TEST_ASSERT_EQUAL(last_state, TIANGUAN_TEST_THIRST_STATE_STARVING, "饮水值为零时应处于严重缺水状态")
	var/transitions = 0
	for(var/water = 1 to THIRST_LEVEL_THRESHOLD)
		var/current_state = get_thirst_state_for_level(water)
		TEST_ASSERT(current_state >= last_state, "口渴 HUD 状态不应随饮水值上升而倒退")
		if(current_state != last_state)
			transitions++
		last_state = current_state
	TEST_ASSERT_EQUAL(transitions, 3, "口渴 HUD 应连续覆盖严重缺水、口渴、正常和充足四个状态")
	TEST_ASSERT_EQUAL(get_thirst_state_for_level(THIRST_LEVEL_BIT_THIRSTY), TIANGUAN_TEST_THIRST_STATE_FINE, "达到不口渴阈值后应恢复正常状态")
	TEST_ASSERT_EQUAL(get_thirst_state_for_level(THIRST_LEVEL_FULL), TIANGUAN_TEST_THIRST_STATE_FULL, "达到充足阈值后应显示充足状态")

/datum/unit_test/tianguan_thirst/proc/test_thirst_rate_scaling_and_offline_freeze()
	var/mob/living/carbon/human/consistent/human = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	human.tianguan_unit_test_online = TRUE
	var/obj/item/organ/stomach/stomach = human.get_organ_slot(ORGAN_SLOT_STOMACH)
	TEST_ASSERT(istype(stomach), "角色应有胃器官")

	human.water_level = 300
	stomach.handle_thirst(human, 1)
	var/one_second_loss = 300 - human.water_level
	TEST_ASSERT(one_second_loss > 0, "在线时口渴值应随时间下降")
	human.water_level = 300
	stomach.handle_thirst(human, 2)
	var/two_second_loss = 300 - human.water_level
	TEST_ASSERT(abs(two_second_loss - 2 * one_second_loss) < 0.001, "口渴消耗应随 seconds_per_tick 成比例缩放")

	human.water_level = 300
	human.tianguan_unit_test_online = FALSE
	stomach.handle_thirst(human, 2)
	human.adjust_thirst(-10)
	TEST_ASSERT_EQUAL(human.water_level, 300, "玩家下线时口渴值不应下降")
	human.tianguan_unit_test_online = TRUE
	human.adjust_thirst(-10)
	TEST_ASSERT(human.water_level < 300, "玩家重新上线后口渴值应恢复变化")

/datum/unit_test/tianguan_thirst/proc/test_hydration_scales_with_metabolized_volume()
	var/mob/living/carbon/human/consistent/human = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	human.tianguan_unit_test_online = TRUE
	human.metabolism_efficiency = 1
	human.water_level = 100
	human.reagents.add_reagent(/datum/reagent/water, 10, no_react = TRUE)
	var/default_rate_volume = REAGENTS_METABOLISM * human.metabolism_efficiency
	var/expected_default_gain = (10 * REAGENTS_METABOLISM) * REAGENTS_EFFECT_MULTIPLIER * default_rate_volume
	var/before_default = human.water_level
	human.reagents.metabolize(human, 1)
	TEST_ASSERT(abs((human.water_level - before_default) - expected_default_gain) < 0.01, "补水应按实际代谢量缩放，而不是每次固定加成")

	var/mob/living/carbon/human/consistent/juice_drinker = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	juice_drinker.tianguan_unit_test_online = TRUE
	juice_drinker.metabolism_efficiency = 1
	juice_drinker.water_level = 100
	juice_drinker.reagents.add_reagent(/datum/reagent/consumable/orangejuice, 10, no_react = TRUE)
	var/juice_volume = min(REAGENTS_METABOLISM * juice_drinker.metabolism_efficiency, 10)
	var/expected_juice_gain = (8 * REAGENTS_METABOLISM) * REAGENTS_EFFECT_MULTIPLIER * juice_volume
	var/before_juice = juice_drinker.water_level
	juice_drinker.reagents.metabolize(juice_drinker, 1)
	TEST_ASSERT(abs((juice_drinker.water_level - before_juice) - expected_juice_gain) < 0.01, "饮品消耗品补水也应按实际代谢量缩放")

	// 干糖不应带来反直觉的高倍补水。
	var/before_sugar = juice_drinker.water_level
	juice_drinker.reagents.clear_reagents()
	juice_drinker.reagents.add_reagent(/datum/reagent/consumable/sugar, 10, no_react = TRUE)
	juice_drinker.reagents.metabolize(juice_drinker, 1)
	TEST_ASSERT_EQUAL(juice_drinker.water_level, before_sugar, "干糖不应增加口渴水分值")

#undef TIANGUAN_TEST_THIRST_STATE_FULL
#undef TIANGUAN_TEST_THIRST_STATE_FINE
#undef TIANGUAN_TEST_THIRST_STATE_HUNGRY
#undef TIANGUAN_TEST_THIRST_STATE_STARVING
