/// Regression coverage for nutrition diseases, food fatigue, nutrition supplement safety, and offline pause.
/datum/unit_test/tianguan_food_health

/datum/unit_test/tianguan_food_health/Run()
	test_malnutrition_onset_scan_and_recovery()
	test_excellent_quality_food_substitute()
	test_warm_donkpocket_extends_malnutrition_grace()
	test_caramel_trigger_and_food_fatigue()
	test_stomach_perforation_and_bed_treatment()
	test_nutrition_supplement_recipe_and_treatment()
	test_offline_food_pause()

/datum/unit_test/tianguan_food_health/proc/test_malnutrition_onset_scan_and_recovery()
	var/mob/living/carbon/human/consistent/human = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	human.tianguan_unit_test_online = TRUE
	human.tianguan_ensure_food_state()
	human.nutrition = NUTRITION_LEVEL_FAT
	TEST_ASSERT_NULL(tianguan_get_disease(human, /datum/disease/malnutrition), "新角色不应患有营养不良")

	human.tianguan_last_handmade_food_at = world.time - (30 MINUTES + 1)
	human.handle_tianguan_food_health(0.5)
	var/datum/disease/malnutrition/malnutrition = tianguan_get_disease(human, /datum/disease/malnutrition)
	TEST_ASSERT_NOTNULL(malnutrition, "三十分钟未吃手工制作食物应患上营养不良")
	TEST_ASSERT(findtext(healthscan(human, human, tochat = FALSE), "营养不良"), "健康扫描仪应检测出营养不良")
	var/list/examine_lines = list()
	malnutrition.on_examine(human, human, examine_lines)
	TEST_ASSERT(findtext(jointext(examine_lines, ""), "面黄肌瘦"), "营养不良的角色应能被检视出面黄肌瘦")
	var/obj/item/gun/energy/laser/test_gun = allocate(/obj/item/gun/energy/laser, run_loc_floor_bottom_left)
	TEST_ASSERT(tianguan_is_weapon(test_gun), "枪械应被识别为武器")
	ADD_TRAIT(test_gun, TRAIT_NODROP, "tianguan_unit_test")
	TEST_ASSERT(!tianguan_is_weapon(test_gun), "带 NODROP 的物品不应被营养不良强行掉落")
	REMOVE_TRAIT(test_gun, TRAIT_NODROP, "tianguan_unit_test")
	var/obj/item/wrench/test_wrench = allocate(/obj/item/wrench, run_loc_floor_bottom_left)
	TEST_ASSERT(!tianguan_is_weapon(test_wrench), "普通低伤害工具不应被当作武器掉落")

	var/list/bonus_spread_values = list(0, 0)
	SEND_SIGNAL(human, COMSIG_MOB_FIRED_GUN, test_gun, human, null, null, bonus_spread_values)
	TEST_ASSERT(bonus_spread_values[MIN_BONUS_SPREAD_INDEX] > 0, "营养不良应提高枪械射击散布（降低命中率）")

	var/obj/item/food/bread/plain/handmade = allocate(/obj/item/food/bread/plain, run_loc_floor_bottom_left)
	ADD_TRAIT(handmade, TRAIT_HANDMADE, "tianguan_unit_test")
	SEND_SIGNAL(human, COMSIG_LIVING_EAT_FOOD, handmade, NONE)
	TEST_ASSERT(malnutrition.recovery_started_at > 0, "吃手工制作食物应开始缓解营养不良")
	TEST_ASSERT(!tianguan_malnutrition_symptomatic(human), "缓解期间主要症状应暂停")

	human.nutrition = 0
	malnutrition.stage_act(0.5)
	TEST_ASSERT_EQUAL(malnutrition.recovery_started_at, 0, "饱食度低于60%应中断缓解")
	TEST_ASSERT(tianguan_malnutrition_symptomatic(human), "缓解中断后营养不良症状应恢复")

	human.nutrition = NUTRITION_LEVEL_FAT
	SEND_SIGNAL(human, COMSIG_LIVING_EAT_FOOD, handmade, NONE)
	TEST_ASSERT(malnutrition.recovery_started_at > 0, "再次吃手工制作食物应重新开始缓解")
	malnutrition.recovery_started_at = world.time - (10 MINUTES + 1)
	malnutrition.stage_act(0.5)
	TEST_ASSERT_NULL(tianguan_get_disease(human, /datum/disease/malnutrition), "保持饱食度60%以上十分钟应治愈营养不良")

	// fully_heal 治愈后应重置计时，避免下一 tick 立刻复发。
	human.tianguan_last_handmade_food_at = world.time - (30 MINUTES + 1)
	human.handle_tianguan_food_health(0.5)
	TEST_ASSERT_NOTNULL(tianguan_get_disease(human, /datum/disease/malnutrition), "复发前应先患上营养不良")
	human.fully_heal()
	human.handle_tianguan_food_health(0.5)
	TEST_ASSERT_NULL(tianguan_get_disease(human, /datum/disease/malnutrition), "fully_heal 后不应在下一 tick 立刻重新患上营养不良")

/datum/unit_test/tianguan_food_health/proc/test_excellent_quality_food_substitute()
	var/mob/living/carbon/human/consistent/human = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	human.tianguan_unit_test_online = TRUE
	human.tianguan_ensure_food_state()
	human.nutrition = NUTRITION_LEVEL_FAT
	human.tianguan_last_handmade_food_at = world.time - (30 MINUTES + 1)
	human.handle_tianguan_food_health(0.5)
	var/datum/disease/malnutrition/malnutrition = tianguan_get_disease(human, /datum/disease/malnutrition)
	TEST_ASSERT_NOTNULL(malnutrition, "测试前角色应患有营养不良")

	var/obj/item/food/bread/plain/excellent = allocate(/obj/item/food/bread/plain, run_loc_floor_bottom_left)
	var/obj/item/food/bread/plain/excellent_ingredient = allocate(/obj/item/food/bread/plain, run_loc_floor_bottom_left)
	excellent_ingredient.AddElement(/datum/element/quality_food_ingredient, FOOD_COMPLEXITY_5)
	SEND_SIGNAL(excellent_ingredient, COMSIG_ITEM_USED_AS_INGREDIENT, excellent)
	var/datum/component/edible/excellent_edible = IS_EDIBLE(excellent)
	TEST_ASSERT_NOTNULL(excellent_edible, "测试用高品质食物应带有可食用组件")
	TEST_ASSERT(!HAS_TRAIT(excellent, TRAIT_HANDMADE), "测试用高品质食物不应同时是手工制作食物")
	TEST_ASSERT(excellent_edible.get_perceived_food_quality(human) >= FOOD_QUALITY_FANTASTIC, "测试食物的实际感知品质应达到极好")
	human.tianguan_caramel_since_handmade = 19
	SEND_SIGNAL(human, COMSIG_LIVING_EAT_FOOD, excellent, NONE)
	TEST_ASSERT(malnutrition.recovery_started_at > 0, "吃下感知品质极好的非手工食物应开始缓解营养不良")
	TEST_ASSERT(world.time - human.tianguan_last_handmade_food_at < 1 SECONDS, "极好品质的食物应重置缺少手工食物的计时")
	TEST_ASSERT_EQUAL(human.tianguan_caramel_since_handmade, 0, "极好品质的食物应清零焦糖累计")

	var/mob/living/carbon/human/consistent/very_good_eater = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	very_good_eater.tianguan_unit_test_online = TRUE
	very_good_eater.tianguan_ensure_food_state()
	very_good_eater.nutrition = NUTRITION_LEVEL_FAT
	very_good_eater.tianguan_last_handmade_food_at = world.time - (30 MINUTES + 1)
	very_good_eater.handle_tianguan_food_health(0.5)
	var/datum/disease/malnutrition/very_good_malnutrition = tianguan_get_disease(very_good_eater, /datum/disease/malnutrition)
	TEST_ASSERT_NOTNULL(very_good_malnutrition, "测试前第二位角色应患有营养不良")
	var/obj/item/food/bread/plain/very_good = allocate(/obj/item/food/bread/plain, run_loc_floor_bottom_left)
	var/obj/item/food/bread/plain/very_good_ingredient = allocate(/obj/item/food/bread/plain, run_loc_floor_bottom_left)
	very_good_ingredient.AddElement(/datum/element/quality_food_ingredient, FOOD_COMPLEXITY_4)
	SEND_SIGNAL(very_good_ingredient, COMSIG_ITEM_USED_AS_INGREDIENT, very_good)
	var/datum/component/edible/very_good_edible = IS_EDIBLE(very_good)
	TEST_ASSERT_NOTNULL(very_good_edible, "测试用普通高品质食物应带有可食用组件")
	TEST_ASSERT(very_good_edible.get_perceived_food_quality(very_good_eater) < FOOD_QUALITY_FANTASTIC, "测试食物应低于极好品质")
	very_good_eater.tianguan_caramel_since_handmade = 19
	SEND_SIGNAL(very_good_eater, COMSIG_LIVING_EAT_FOOD, very_good, NONE)
	TEST_ASSERT_EQUAL(very_good_malnutrition.recovery_started_at, 0, "低于极好品质的非手工食物不应开始缓解营养不良")
	TEST_ASSERT_EQUAL(very_good_eater.tianguan_caramel_since_handmade, 19, "低于极好品质的非手工食物不应清零焦糖累计")

/datum/unit_test/tianguan_food_health/proc/test_warm_donkpocket_extends_malnutrition_grace()
	var/mob/living/carbon/human/consistent/human = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	human.tianguan_unit_test_online = TRUE
	human.tianguan_ensure_food_state()
	human.nutrition = NUTRITION_LEVEL_FAT
	human.tianguan_last_handmade_food_at = world.time - (30 MINUTES + 1)
	var/last_handmade_before = human.tianguan_last_handmade_food_at
	var/obj/item/food/donkpocket/warm/warm = allocate(/obj/item/food/donkpocket/warm, run_loc_floor_bottom_left)
	var/datum/component/edible/warm_edible = IS_EDIBLE(warm)
	TEST_ASSERT_NOTNULL(warm_edible, "测试用热口袋饼应带有可食用组件")
	TEST_ASSERT(warm_edible.get_perceived_food_quality(human) < FOOD_QUALITY_FANTASTIC, "测试用热口袋饼不应靠极好品质走替代食物逻辑")
	SEND_SIGNAL(human, COMSIG_LIVING_EAT_FOOD, warm, NONE)
	TEST_ASSERT(human.tianguan_last_warm_donkpocket_at > 0, "吃热口袋饼应记录延后营养不良的计时")
	TEST_ASSERT_EQUAL(human.tianguan_last_handmade_food_at, last_handmade_before, "热口袋饼不应重置手工食物的替代计时")
	human.handle_tianguan_food_health(0.5)
	TEST_ASSERT_NULL(tianguan_get_disease(human, /datum/disease/malnutrition), "吃热口袋饼后一小时内不应因缺少手工食物患上营养不良")

	human.tianguan_last_warm_donkpocket_at = world.time - (60 MINUTES - 1)
	human.handle_tianguan_food_health(0.5)
	TEST_ASSERT_NULL(tianguan_get_disease(human, /datum/disease/malnutrition), "热口袋饼的延长效果应持续到一小时之前")
	human.tianguan_last_warm_donkpocket_at = world.time - (60 MINUTES + 1)
	human.handle_tianguan_food_health(0.5)
	TEST_ASSERT_NOTNULL(tianguan_get_disease(human, /datum/disease/malnutrition), "热口袋饼的一小时延长效果结束后应患上营养不良")

	var/mob/living/carbon/human/consistent/cold_eater = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	cold_eater.tianguan_unit_test_online = TRUE
	cold_eater.tianguan_ensure_food_state()
	cold_eater.nutrition = NUTRITION_LEVEL_FAT
	cold_eater.tianguan_last_handmade_food_at = world.time - (30 MINUTES + 1)
	var/obj/item/food/donkpocket/cold = allocate(/obj/item/food/donkpocket, run_loc_floor_bottom_left)
	SEND_SIGNAL(cold_eater, COMSIG_LIVING_EAT_FOOD, cold, NONE)
	TEST_ASSERT_EQUAL(cold_eater.tianguan_last_warm_donkpocket_at, 0, "未加热的口袋饼不应延长营养不良产生时间")
	cold_eater.handle_tianguan_food_health(0.5)
	TEST_ASSERT_NOTNULL(tianguan_get_disease(cold_eater, /datum/disease/malnutrition), "超过三十分钟未吃替代食物且只吃冷口袋饼应患上营养不良")

	var/mob/living/carbon/human/consistent/caramel_eater = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	caramel_eater.tianguan_unit_test_online = TRUE
	caramel_eater.tianguan_ensure_food_state()
	caramel_eater.nutrition = NUTRITION_LEVEL_FAT
	SEND_SIGNAL(caramel_eater, COMSIG_LIVING_EAT_FOOD, warm, NONE)
	caramel_eater.tianguan_record_caramel_ingested(19)
	caramel_eater.tianguan_record_caramel_ingested(1)
	TEST_ASSERT_NOTNULL(tianguan_get_disease(caramel_eater, /datum/disease/malnutrition), "热口袋饼不应阻止焦糖过量触发的营养不良")

/datum/unit_test/tianguan_food_health/proc/test_caramel_trigger_and_food_fatigue()
	var/mob/living/carbon/human/consistent/human = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	human.tianguan_unit_test_online = TRUE
	human.tianguan_ensure_food_state()
	human.tianguan_record_caramel_ingested(19)
	TEST_ASSERT_NULL(tianguan_get_disease(human, /datum/disease/malnutrition), "不足20u焦糖不应触发营养不良")
	human.tianguan_record_caramel_ingested(1)
	TEST_ASSERT_NOTNULL(tianguan_get_disease(human, /datum/disease/malnutrition), "累计20u焦糖且未吃手工食物应立刻患上营养不良")

	var/mob/living/carbon/human/consistent/eater = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	eater.tianguan_unit_test_online = TRUE
	eater.tianguan_ensure_food_state()
	var/obj/item/food/bread/plain/plain = allocate(/obj/item/food/bread/plain, run_loc_floor_bottom_left)
	var/datum/component/edible/edible = IS_EDIBLE(plain)
	TEST_ASSERT_NOTNULL(edible, "测试食物应带有可食用组件")
	edible.handmade_complexity = FOOD_COMPLEXITY_0
	eater.tianguan_record_food_fatigue(plain, edible)
	var/simple_gain = eater.tianguan_food_fatigue[plain.type]
	TEST_ASSERT(simple_gain > 0, "吃食物应累计对这类食物的吃腻程度")

	// 吃完整份多口食物累计吃腻度不应因剩余体积缩小而呈调和级数倍增（每份应约 <= 45）。
	eater.tianguan_food_fatigue.Cut()
	plain.reagents.clear_reagents()
	plain.reagents.add_reagent(/datum/reagent/consumable/nutriment, 20, no_react = TRUE)
	edible.bite_consumption = 2
	edible.bitecount = 0
	for(var/bite in 1 to 10)
		eater.tianguan_record_food_fatigue(plain, edible)
		plain.reagents.remove_all(2)
		edible.bitecount++
	TEST_ASSERT(eater.tianguan_food_fatigue[plain.type] <= 45, "吃完一整份 10 口普通食物不应一次就累计接近满值吃腻度")

	eater.tianguan_food_fatigue.Cut()
	plain.reagents.add_reagent(/datum/reagent/consumable/nutriment, 20, no_react = TRUE)
	edible.bitecount = 0
	edible.handmade_complexity = FOOD_COMPLEXITY_5
	ADD_TRAIT(plain, TRAIT_HANDMADE, "tianguan_unit_test")
	eater.tianguan_record_food_fatigue(plain, edible)
	var/complex_gain = eater.tianguan_food_fatigue[plain.type]
	TEST_ASSERT(complex_gain < simple_gain, "高复杂度手工食物应更不容易吃腻")

	eater.tianguan_food_fatigue[plain.type] = 100
	var/attempt_result = SEND_SIGNAL(eater, COMSIG_CARBON_ATTEMPT_EAT, plain)
	TEST_ASSERT(attempt_result & BLOCK_EAT_ATTEMPT, "吃腻到上限时应拒绝吃下相关食物或呕吐")

	var/mob/living/carbon/human/consistent/handmade_eater = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	handmade_eater.tianguan_unit_test_online = TRUE
	handmade_eater.tianguan_ensure_food_state()
	handmade_eater.tianguan_record_caramel_ingested(19)
	SEND_SIGNAL(handmade_eater, COMSIG_LIVING_EAT_FOOD, plain, NONE)
	TEST_ASSERT_EQUAL(handmade_eater.tianguan_caramel_since_handmade, 0, "吃手工制作食物应清零焦糖累计")
	handmade_eater.tianguan_record_caramel_ingested(19)
	TEST_ASSERT_NULL(tianguan_get_disease(handmade_eater, /datum/disease/malnutrition), "吃手工制作食物后重新累计不足20u焦糖不应触发疾病")

/datum/unit_test/tianguan_food_health/proc/test_stomach_perforation_and_bed_treatment()
	var/mob/living/carbon/human/consistent/human = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	human.tianguan_unit_test_online = TRUE
	human.tianguan_ensure_food_state()
	human.nutrition = 0
	human.tianguan_last_food_at = world.time - (30 MINUTES + 1)
	human.handle_tianguan_food_health(0.5)
	var/datum/disease/stomach_perforation/perforation = tianguan_get_disease(human, /datum/disease/stomach_perforation)
	TEST_ASSERT_NOTNULL(perforation, "三十分钟未进食且饱食度为空应患上胃穿孔")
	TEST_ASSERT(findtext(healthscan(human, human, tochat = FALSE), "胃穿孔"), "健康扫描仪应检测出胃穿孔")

	perforation.stage_act(0.5)
	TEST_ASSERT(human.staminaloss >= 85, "胃穿孔应导致严重耐力透支")
	TEST_ASSERT_NULL(human.has_status_effect(/datum/status_effect/incapacitating/stamcrit), "胃穿孔不应把患者永久锁死在耐力昏迷中导致无法进食或卧床")
	var/obj/item/organ/stomach/stomach = human.get_organ_slot(ORGAN_SLOT_STOMACH)
	TEST_ASSERT(istype(stomach), "角色应有胃器官")
	perforation.onset_at = world.time - (5 MINUTES + 1)
	var/initial_damage = stomach.damage
	perforation.stage_act(0.5)
	TEST_ASSERT(stomach.damage > initial_damage, "未治疗超过五分钟应开始下降胃耐久")

	var/obj/structure/bed/bed = allocate(/obj/structure/bed, run_loc_floor_bottom_left)
	human.forceMove(get_turf(bed))
	human.set_body_position(LYING_DOWN)
	perforation.food_treatment = TRUE
	perforation.stage_act(1)
	TEST_ASSERT(perforation.treatment_started_at > 0, "躺在床上并进食应开始治疗（无需强制系绑）")
	perforation.treatment_started_at = world.time - (5 MINUTES + 1)
	perforation.stage_act(0.5)
	TEST_ASSERT_NULL(tianguan_get_disease(human, /datum/disease/stomach_perforation), "持续卧床和进食应治愈胃穿孔")
	TEST_ASSERT_EQUAL(stomach.damage, 0, "治愈胃穿孔后胃耐久应恢复")
	TEST_ASSERT_EQUAL(human.staminaloss, 0, "治愈胃穿孔后应恢复耐力")

/datum/unit_test/tianguan_food_health/proc/test_nutrition_supplement_recipe_and_treatment()
	TEST_ASSERT_NOTNULL(GLOB.chemical_reactions_list[/datum/chemical_reaction/tianguan_nutrition_supplement], "营养补充剂合成配方应被化学反应系统注册")

	// 普通食物（如含糖+营养+维生素的果冻甜甜圈）和常温烧杯都不应自发反应成营养补充剂。
	var/obj/item/food/donut/jelly/donut = allocate(/obj/item/food/donut/jelly, run_loc_floor_bottom_left)
	TEST_ASSERT(!donut.reagents.has_reagent(/datum/reagent/consumable/nutrition_supplement), "含糖、营养与维生素的现成食物不应被配方劫持转化为营养补充剂")

	var/obj/item/reagent_containers/cup/beaker/beaker = allocate(/obj/item/reagent_containers/cup/beaker, run_loc_floor_bottom_left)
	beaker.reagents.add_reagent(/datum/reagent/consumable/sugar, 1, no_react = TRUE)
	beaker.reagents.add_reagent(/datum/reagent/consumable/nutriment, 1, no_react = TRUE)
	beaker.reagents.add_reagent(/datum/reagent/consumable/nutriment/vitamin, 1, no_react = TRUE)
	beaker.reagents.handle_reactions()
	TEST_ASSERT_EQUAL(beaker.reagents.get_reagent_amount(/datum/reagent/consumable/nutrition_supplement), 0, "常温混合不应自发合成营养补充剂")

	beaker.reagents.expose_temperature(380, coeff = 1)
	TEST_ASSERT_EQUAL(round(beaker.reagents.get_reagent_amount(/datum/reagent/consumable/nutrition_supplement), 0.01), 3, "烧杯内加热至370K以上时 1u糖+1u营养+1u维生素应合成3u营养补充剂")

	var/mob/living/carbon/human/consistent/human = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	human.tianguan_unit_test_online = TRUE
	human.tianguan_ensure_food_state()
	human.nutrition = NUTRITION_LEVEL_FAT
	human.tianguan_last_handmade_food_at = world.time - (30 MINUTES + 1)
	human.handle_tianguan_food_health(0.5)
	var/datum/disease/malnutrition/malnutrition = tianguan_get_disease(human, /datum/disease/malnutrition)
	TEST_ASSERT_NOTNULL(malnutrition, "测试前角色应已患营养不良")
	human.tianguan_caramel_since_handmade = 19
	var/datum/reagent/consumable/nutrition_supplement/supplement = new
	supplement.expose_mob(human, INJECT, 1)
	TEST_ASSERT_EQUAL(malnutrition.recovery_started_at, 0, "微量 1u 营养补充剂不应直接替代整顿手工食物")
	supplement.expose_mob(human, INJECT, 4)
	TEST_ASSERT(malnutrition.recovery_started_at > 0, "累计 5u 营养补充剂应替代手工食物并启动营养不良缓解")
	TEST_ASSERT_EQUAL(human.tianguan_caramel_since_handmade, 0, "营养补充剂应清零焦糖累计")
	TEST_ASSERT(world.time - human.tianguan_last_handmade_food_at < 1 SECONDS, "营养补充剂应重置缺少手工食物的计时")

/datum/unit_test/tianguan_food_health/proc/test_offline_food_pause()
	var/mob/living/carbon/human/consistent/human = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	human.tianguan_unit_test_online = TRUE
	human.tianguan_ensure_food_state()
	human.nutrition = NUTRITION_LEVEL_FED

	human.tianguan_last_handmade_food_at = world.time - (30 MINUTES + 5)
	human.tianguan_unit_test_online = FALSE
	var/handmade_timer_before = human.tianguan_last_handmade_food_at
	human.handle_tianguan_food_health(1)
	TEST_ASSERT_NULL(tianguan_get_disease(human, /datum/disease/malnutrition), "下线期间不应患上营养不良")
	TEST_ASSERT_EQUAL(human.tianguan_last_handmade_food_at, handmade_timer_before + 1 SECONDS, "下线期间应暂停缺少手工食物的计时")

	var/obj/item/organ/stomach/stomach = human.get_organ_slot(ORGAN_SLOT_STOMACH)
	TEST_ASSERT(istype(stomach), "角色应有胃器官")
	var/nutrition_before = human.nutrition
	stomach.on_life(1)
	TEST_ASSERT_EQUAL(human.nutrition, nutrition_before, "下线期间胃不应消耗饱食度")

	// 下线期间口服药物（非食物）仍应正常从胃转移到血液，但食物与水保持暂停。
	stomach.reagents.add_reagent(/datum/reagent/medicine/salbutamol, 5, no_react = TRUE)
	stomach.on_life(1)
	TEST_ASSERT(human.reagents.has_reagent(/datum/reagent/medicine/salbutamol), "下线期间胃内口服药物仍应正常吸收进入血液")

	human.reagents.add_reagent(/datum/reagent/consumable/nutriment, 1, no_react = TRUE)
	human.reagents.add_reagent(/datum/reagent/water, 1, no_react = TRUE)
	var/nutriment_before = human.reagents.get_reagent_amount(/datum/reagent/consumable/nutriment)
	var/water_before = human.reagents.get_reagent_amount(/datum/reagent/water)
	human.reagents.metabolize(human, 1)
	TEST_ASSERT_EQUAL(human.reagents.get_reagent_amount(/datum/reagent/consumable/nutriment), nutriment_before, "下线期间血液里的营养不应继续代谢")
	TEST_ASSERT_EQUAL(human.reagents.get_reagent_amount(/datum/reagent/water), water_before, "下线期间血液里的水分也不应空耗")
	TEST_ASSERT_EQUAL(human.nutrition, nutrition_before, "下线期间营养代谢不应改变饱食度")
	human.adjust_nutrition(-100)
	TEST_ASSERT_EQUAL(human.nutrition, nutrition_before, "下线期间非强制营养调整不应改变饱食度")
	human.adjust_nutrition(-10, forced = TRUE)
	TEST_ASSERT_EQUAL(human.nutrition, nutrition_before - 10, "forced = TRUE 的营养调整应仍生效")
	human.nutrition = nutrition_before

	// 从未有玩家操控的 NPC/假人不应被误判为“玩家下线”。
	var/mob/living/carbon/human/consistent/npc_human = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	TEST_ASSERT(!npc_human.is_food_thirst_paused(), "无玩家归属的 NPC/测试假人不应冻结消化系统")

	human.tianguan_unit_test_online = TRUE
	human.tianguan_last_handmade_food_at = world.time - (30 MINUTES + 1)
	human.handle_tianguan_food_health(0.5)
	var/datum/disease/malnutrition/malnutrition = tianguan_get_disease(human, /datum/disease/malnutrition)
	TEST_ASSERT_NOTNULL(malnutrition, "测试前角色应已患营养不良")
	malnutrition.stage_act(0.5)
	TEST_ASSERT(human.has_movespeed_modifier(/datum/movespeed_modifier/tianguan_malnutrition), "上线时营养不良应降低移动速度")
	malnutrition.recovery_started_at = world.time - (10 MINUTES + 1)
	var/recovery_before = malnutrition.recovery_started_at
	human.tianguan_unit_test_online = FALSE
	malnutrition.stage_act(1)
	TEST_ASSERT_NOTNULL(tianguan_get_disease(human, /datum/disease/malnutrition), "下线期间营养不良不应继续恢复或治愈")
	TEST_ASSERT_EQUAL(malnutrition.recovery_started_at, recovery_before + 1 SECONDS, "下线期间应暂停营养不良恢复计时")
	TEST_ASSERT(!human.has_movespeed_modifier(/datum/movespeed_modifier/tianguan_malnutrition), "下线期间不应保留营养不良的减速症状")

	var/mob/living/carbon/human/consistent/stomach_human = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	stomach_human.tianguan_unit_test_online = TRUE
	stomach_human.tianguan_ensure_food_state()
	stomach_human.nutrition = 0
	stomach_human.tianguan_last_food_at = world.time - (30 MINUTES + 1)
	stomach_human.handle_tianguan_food_health(0.5)
	var/datum/disease/stomach_perforation/perforation = tianguan_get_disease(stomach_human, /datum/disease/stomach_perforation)
	TEST_ASSERT_NOTNULL(perforation, "测试前角色应已患胃穿孔")
	var/obj/item/organ/stomach/stomach_organ = stomach_human.get_organ_slot(ORGAN_SLOT_STOMACH)
	perforation.onset_at = world.time - (5 MINUTES + 1)
	var/onset_before = perforation.onset_at
	var/stomach_damage_before = stomach_organ.damage
	stomach_human.staminaloss = 0
	stomach_human.tianguan_unit_test_online = FALSE
	perforation.stage_act(1)
	TEST_ASSERT_EQUAL(stomach_organ.damage, stomach_damage_before, "下线期间胃穿孔不应继续损耗胃耐久")
	TEST_ASSERT_EQUAL(stomach_human.staminaloss, 0, "下线期间不应出现胃穿孔的耐力损耗症状")
	TEST_ASSERT_EQUAL(perforation.onset_at, onset_before + 1 SECONDS, "下线期间应暂停胃穿孔发病计时")
