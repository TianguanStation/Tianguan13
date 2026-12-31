/// 回归验证 PR #46（三阶段僵尸感染、阻滞剂、喷涌性大出血、快速转化与尸潮 AI）：
/// 1) 阻滞剂合成、阶段速率乘数、清除太空西林及 2u 过量自清；
/// 2) 阶段三全身撕裂伤遇止血触发喷涌性大出血（3 倍上限出血量）；
/// 3) Romero（含 converts_living）与 HNZ1 的死亡转化、治愈取消定时器、重复信号无报错、僵尸耐力免疫；
/// 4) 尸潮热点缓存字符串键不越界、弱引用与 Destroy 清理、relay_attackers 反击、目标上限 4、
///    远距第三阶段拖拽先寻路移动、玩家召集/解除/尸潮技能，以及健康扫描显示。
/datum/unit_test/tianguan_zombie_outbreak

/datum/unit_test/tianguan_zombie_outbreak/Run()
	test_blocker_and_stage_progression()
	test_stage_three_hemorrhage_eruption()
	test_romero_and_hnz1_lifecycle_and_stamina_immunity()
	test_modsuit_limb_coverage_and_healthscan()
	test_zombie_ai_retaliation_escort_and_skills()
	test_zombie_tile_crowding_limits()
	test_zombie_fire_standing_and_route_breaking()
	test_inorganic_species_zombie_immunity()

/datum/unit_test/tianguan_zombie_outbreak/proc/test_blocker_and_stage_progression()
	// 1. 合成公式：3u 阿托品 + 2u 水杨酸 + 5u 太空西林 -> 1u 阻滞剂
	var/obj/item/reagent_containers/cup/beaker/beaker = allocate(/obj/item/reagent_containers/cup/beaker)
	beaker.reagents.add_reagent(/datum/reagent/medicine/atropine, 3)
	beaker.reagents.add_reagent(/datum/reagent/medicine/sal_acid, 2)
	beaker.reagents.add_reagent(/datum/reagent/medicine/spaceacillin, 5)
	TEST_ASSERT_EQUAL(beaker.reagents.get_reagent_amount(/datum/reagent/medicine/zombie_blocker), 1, "阻滞剂配方应合成 1u 阻滞剂")
	TEST_ASSERT_EQUAL(beaker.reagents.get_reagent_amount(/datum/reagent/medicine/spaceacillin), 0, "合成消耗完太空西林")

	// 2. 阶段速率：默认 1.0 -> 太空西林 0.4 -> 阻滞剂阶段一 1/15、阶段二 0.1、阶段三 1.0（并清太空西林）
	var/mob/living/carbon/human/consistent/patient = allocate(/mob/living/carbon/human/consistent)
	var/obj/item/organ/zombie_infection/tumor = allocate(/obj/item/organ/zombie_infection)
	tumor.Insert(patient)

	var/datum/status_effect/zombie_infection_stage/stage_fx = patient.has_status_effect(/datum/status_effect/zombie_infection_stage)
	TEST_ASSERT_NOTNULL(stage_fx, "插入僵尸感染器官后应自动挂载感染阶段状态效果")
	TEST_ASSERT_EQUAL(stage_fx.stage, 1, "初始感染阶段应为 1")
	TEST_ASSERT_EQUAL(stage_fx.get_stage_progress_rate(), 1, "无药物时阶段速率应为 1")

	patient.reagents.add_reagent(/datum/reagent/medicine/spaceacillin, 5)
	TEST_ASSERT_EQUAL(stage_fx.get_stage_progress_rate(), 0.4, "太空西林存在时阶段速率应为 0.4")

	patient.reagents.add_reagent(/datum/reagent/medicine/zombie_blocker, 1)
	TEST_ASSERT_EQUAL(stage_fx.get_stage_progress_rate(), 1 / 15, "阻滞剂在阶段一应将速率降至 1/15")

	// 阻滞剂 on_mob_life 应清除血液与胃部中的太空西林
	var/obj/item/organ/stomach/belly = patient.get_organ_slot(ORGAN_SLOT_STOMACH)
	belly?.reagents?.add_reagent(/datum/reagent/medicine/spaceacillin, 3)
	var/datum/reagent/medicine/zombie_blocker/blocker = patient.reagents.has_reagent(/datum/reagent/medicine/zombie_blocker)
	TEST_ASSERT_NOTNULL(blocker, "患者体内应存在阻滞剂")
	blocker.on_mob_life(patient, 2, 1)
	TEST_ASSERT_EQUAL(patient.reagents.get_reagent_amount(/datum/reagent/medicine/spaceacillin), 0, "阻滞剂应清除血液中的太空西林")
	if(belly?.reagents)
		TEST_ASSERT_EQUAL(belly.reagents.get_reagent_amount(/datum/reagent/medicine/spaceacillin), 0, "阻滞剂应清除胃里的太空西林")

	stage_fx.stage = 2
	TEST_ASSERT_EQUAL(stage_fx.get_stage_progress_rate(), 0.1, "阻滞剂在阶段二应将速率降至 0.1")
	stage_fx.stage = 3
	TEST_ASSERT_EQUAL(stage_fx.get_stage_progress_rate(), 1, "阻滞剂在阶段三应失效（速率 1）")

	// 3. 2u 过量：清除自身并造成 5 点毒素伤害
	var/tox_before = patient.get_tox_loss()
	patient.reagents.add_reagent(/datum/reagent/medicine/zombie_blocker, 1.5)
	patient.reagents.metabolize_reagent(patient, blocker, 2, can_overdose = TRUE)
	TEST_ASSERT_EQUAL(patient.reagents.get_reagent_amount(/datum/reagent/medicine/zombie_blocker), 0, "2u 阻滞剂过量应在同 tick 清除自身")
	TEST_ASSERT(patient.get_tox_loss() >= tox_before + 5, "阻滞剂过量应造成 5 点毒素伤害")
	qdel(patient)

/datum/unit_test/tianguan_zombie_outbreak/proc/test_stage_three_hemorrhage_eruption()
	var/mob/living/carbon/human/consistent/victim = allocate(/mob/living/carbon/human/consistent)
	var/obj/item/organ/zombie_infection/tumor = allocate(/obj/item/organ/zombie_infection)
	tumor.Insert(victim)

	var/datum/status_effect/zombie_infection_stage/stage_fx = victim.has_status_effect(/datum/status_effect/zombie_infection_stage)
	stage_fx.stage = 3
	stage_fx.trigger_stage_symptom(victim)

	var/obj/item/bodypart/chest = victim.get_bodypart(BODY_ZONE_CHEST)
	var/datum/wound/slash/flesh/severe/zombie_hemorrhage/base_wound = locate(/datum/wound/slash/flesh/severe/zombie_hemorrhage) in chest.wounds
	TEST_ASSERT_NOTNULL(base_wound, "第三阶段症状应在肉体部位生成僵尸撕裂伤")
	TEST_ASSERT(base_wound.triggers_eruption, "初始僵尸撕裂伤应可被止血触发喷涌")
	// 同一肢体混有常规创伤时，遍历 limb.wounds 不得误读非僵尸创伤变量
	var/obj/item/bodypart/l_arm = victim.get_bodypart(BODY_ZONE_L_ARM)
	l_arm?.force_wound_upwards(/datum/wound/burn/flesh/moderate, wound_source = "unit test")

	// 模拟止血治疗（降低 blood_flow）
	base_wound.adjust_blood_flow(-1)
	var/datum/wound/slash/flesh/severe/zombie_hemorrhage/eruptive/erupted = locate(/datum/wound/slash/flesh/severe/zombie_hemorrhage/eruptive) in chest.wounds
	TEST_ASSERT_NOTNULL(erupted, "止血治疗应将第三阶段撕裂伤转为喷涌性大出血")
	TEST_ASSERT_EQUAL(erupted.blood_flow, WOUND_MAX_BLOODFLOW * 3, "喷涌性大出血流量应为常规上限的三倍")
	qdel(victim)

/datum/unit_test/tianguan_zombie_outbreak/proc/test_romero_and_hnz1_lifecycle_and_stamina_immunity()
	// 1. Romero converts_living = TRUE 仍可排期转化，且僵尸免疫耐力伤害
	var/mob/living/carbon/human/consistent/romero_host = allocate(/mob/living/carbon/human/consistent)
	var/obj/item/organ/zombie_infection/living_tumor = allocate(/obj/item/organ/zombie_infection)
	living_tumor.converts_living = TRUE
	living_tumor.Insert(romero_host)
	TEST_ASSERT_NOTNULL(living_tumor.timer_id, "converts_living = TRUE 的僵尸肿瘤在宿主存活时仍应能排期转化")
	var/obj/item/bodypart/romero_chest = romero_host.get_bodypart(BODY_ZONE_CHEST)
	romero_chest.force_wound_upwards(/datum/wound/slash/flesh/severe/zombie_hemorrhage, wound_source = "unit test")
	TEST_ASSERT(length(romero_host.all_wounds) > 0, "转化前宿主应带有出血伤口")
	living_tumor.zombify(romero_host)
	TEST_ASSERT(zombie_is_mob(romero_host), "zombify 后宿主应成为僵尸")
	TEST_ASSERT_NULL(romero_host.has_status_effect(/datum/status_effect/zombie_infection_stage), "转化为僵尸后应清除感染阶段效果")
	TEST_ASSERT_NOTNULL(romero_host.has_status_effect(/datum/status_effect/zombie_instinct), "Romero 僵尸应自动挂载 zombie_instinct")
	TEST_ASSERT_EQUAL(length(romero_host.all_wounds), 0, "转化为僵尸后应清除原有出血伤口")
	TEST_ASSERT(!romero_host.can_bleed(), "Romero 僵尸不应流血")

	romero_host.set_stamina_loss(0, forced = TRUE)
	romero_host.adjust_stamina_loss(50)
	TEST_ASSERT_EQUAL(romero_host.get_stamina_loss(), 0, "Romero 僵尸应免疫耐力伤害")
	var/datum/status_effect/zombie/romero_fx = romero_host.has_status_effect(/datum/status_effect/zombie)
	TEST_ASSERT_NOTNULL(romero_fx, "Romero 僵尸应持有 zombie 状态效果")
	romero_fx.max_stun_length = 5
	TEST_ASSERT_EQUAL(romero_host.spec_stun(100), 5, "僵尸眩晕信号应正确接收 amount 并截断上限")
	romero_host.remove_status_effect(/datum/status_effect/zombie)
	TEST_ASSERT(romero_host.can_bleed(), "解除 Romero 僵尸状态后应恢复正常流血判定")

	// 2. HNZ1 治愈取消待转化计时器；死亡转化后不报重复信号且免疫耐力伤害
	var/mob/living/carbon/human/consistent/cured_host = allocate(/mob/living/carbon/human/consistent)
	var/datum/component/mutant_infection/cured_comp = cured_host.AddComponent(/datum/component/mutant_infection)
	cured_host.death()
	TEST_ASSERT_NOTNULL(cured_comp.timer_id, "HNZ1 感染者死亡应排期转化")
	SEND_SIGNAL(cured_host, COMSIG_MUTANT_CURED)
	TEST_ASSERT_NULL(cured_comp.timer_id, "治愈 HNZ1 感染必须立即取消待执行的转化计时器")
	TEST_ASSERT_NULL(cured_host.has_status_effect(/datum/status_effect/zombie_infection_stage), "治愈后应移除感染阶段状态")

	var/mob/living/carbon/human/consistent/hnz_host = allocate(/mob/living/carbon/human/consistent)
	hnz_host.mind_initialize()
	var/datum/component/mutant_infection/hnz_comp = hnz_host.AddComponent(/datum/component/mutant_infection)
	var/datum/status_effect/zombie_infection_stage/hnz_stage = hnz_host.has_status_effect(/datum/status_effect/zombie_infection_stage)
	TEST_ASSERT_NOTNULL(hnz_stage, "HNZ1 感染应挂载阶段状态")
	hnz_stage.stage = 3
	var/obj/item/bodypart/hnz_chest = hnz_host.get_bodypart(BODY_ZONE_CHEST)
	hnz_chest.force_wound_upwards(/datum/wound/slash/flesh/severe/zombie_hemorrhage, wound_source = "unit test")
	hnz_host.death()
	TEST_ASSERT(hnz_comp.fast_revive, "HNZ1 阶段三死亡应标记快速转化")
	if(hnz_comp.timer_id)
		deltimer(hnz_comp.timer_id)
	hnz_comp.transform_host()
	TEST_ASSERT(zombie_is_mob(hnz_host), "HNZ1 转化后应被识别为僵尸")
	TEST_ASSERT_NOTNULL(hnz_host.has_status_effect(/datum/status_effect/zombie_reanimation_haste), "HNZ1 阶段三快速复活应获得 4 秒加速")
	TEST_ASSERT_EQUAL(length(hnz_host.all_wounds), 0, "HNZ1 转化为僵尸后应清除原有出血伤口")
	TEST_ASSERT(!hnz_host.can_bleed(), "HNZ1 僵尸不应流血")
	hnz_host.set_stamina_loss(0, forced = TRUE)
	hnz_host.adjust_stamina_loss(50)
	TEST_ASSERT_EQUAL(hnz_host.get_stamina_loss(), 0, "HNZ1 僵尸应免疫耐力伤害")
	qdel(romero_host)
	qdel(cured_host)
	qdel(hnz_host)

/datum/unit_test/tianguan_zombie_outbreak/proc/test_modsuit_limb_coverage_and_healthscan()
	var/mob/living/carbon/human/consistent/wearer = allocate(/mob/living/carbon/human/consistent)
	var/obj/item/mod/control/pre_equipped/standard/mod = allocate(/obj/item/mod/control/pre_equipped/standard)
	TEST_ASSERT(wearer.equip_to_slot_if_possible(mod, ITEM_SLOT_BACK, disable_warning = TRUE), "应能穿戴标准模块服")
	var/obj/item/bodypart/head = wearer.get_bodypart(BODY_ZONE_HEAD)
	// 未部署模块服部件时不应误判为已受模块服保护
	TEST_ASSERT_NULL(zombie_claw_attempt_protection_breach(wearer, head), "未部署覆盖该部位的模块服时应返回 null")

	// 健康扫描应包含阶段标签、悬停提示与阻滞剂提示
	var/obj/item/organ/zombie_infection/tumor = allocate(/obj/item/organ/zombie_infection)
	tumor.Insert(wearer)
	var/scan_html = healthscan(wearer, wearer, tochat = FALSE)
	TEST_ASSERT(findtext(scan_html, "priorityannounce"), "健康扫描应以大字体显示感染阶段")
	TEST_ASSERT(findtext(scan_html, LANG("manual.zombie_infection_blocker_hint", null)), "未用阻滞剂时健康扫描应提示可使用阻滞剂")
	wearer.reagents.add_reagent(/datum/reagent/medicine/zombie_blocker, 1)
	var/scan_with_blocker = healthscan(wearer, wearer, tochat = FALSE)
	TEST_ASSERT(findtext(scan_with_blocker, LANG("manual.zombie_infection_blocker_active_hint", null)), "使用阻滞剂后健康扫描应提示阻滞剂生效")
	qdel(wearer)

/datum/unit_test/tianguan_zombie_outbreak/proc/test_zombie_ai_retaliation_escort_and_skills()
	var/mob/living/carbon/human/consistent/zombie = allocate(/mob/living/carbon/human/consistent)
	zombie.apply_status_effect(/datum/status_effect/zombie)
	var/datum/status_effect/zombie_instinct/instinct = zombie.has_status_effect(/datum/status_effect/zombie_instinct)
	TEST_ASSERT_NOTNULL(instinct, "僵尸应持有 zombie_instinct")
	var/datum/ai_controller/zombie/controller = zombie.ai_controller
	TEST_ASSERT(istype(controller), "僵尸应挂载 /datum/ai_controller/zombie")
	TEST_ASSERT(HAS_TRAIT(zombie, TRAIT_RELAYING_ATTACKER), "僵尸应挂载 relay_attackers 以接收受击反击信号")

	// 热点缓存不得因整数 z_level 索引空列表而越界崩溃
	var/mob/living/carbon/human/consistent/prey = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/hotspot = get_zombie_crowd_hotspot(zombie)
	TEST_ASSERT_NOTNULL(hotspot, "同 Z 层存在活人时应返回人群热点且不越界")
	var/turf/infected_spot = get_zombie_infected_hotspot(zombie)
	TEST_ASSERT(isnull(infected_spot) || isturf(infected_spot), "感染者热点缓存查询不应越界")
	var/mob/living/found_target = find_zombie_attack_target(zombie, controller)
	TEST_ASSERT(isliving(found_target) && zombie_can_target(zombie, found_target), "视野扫描应找到活人目标且无类型过滤异常")

	// 远距阶段三感染者拖拽扫描与先寻路接近逻辑
	var/mob/living/carbon/human/consistent/leader = allocate(/mob/living/carbon/human/consistent)
	leader.apply_status_effect(/datum/status_effect/zombie)
	var/datum/status_effect/zombie_instinct/leader_instinct = leader.has_status_effect(/datum/status_effect/zombie_instinct)
	TEST_ASSERT_NOTNULL(leader_instinct.rally_action, "僵尸应获得召集技能")
	TEST_ASSERT_NOTNULL(leader_instinct.dismiss_action, "僵尸应获得解除跟随技能")
	TEST_ASSERT_NOTNULL(leader_instinct.horde_action, "僵尸应获得召唤尸潮技能")

	var/mob/living/carbon/human/consistent/stage3_victim = allocate(/mob/living/carbon/human/consistent)
	var/obj/item/organ/zombie_infection/stage3_tumor = allocate(/obj/item/organ/zombie_infection)
	stage3_tumor.Insert(stage3_victim)
	var/datum/status_effect/zombie_infection_stage/stage3_fx = stage3_victim.has_status_effect(/datum/status_effect/zombie_infection_stage)
	stage3_fx.stage = 3
	var/turf/far_turf = locate(zombie.x + 2, zombie.y, zombie.z)
	var/turf/leader_turf = locate(zombie.x + 5, zombie.y, zombie.z)
	if(far_turf && leader_turf)
		stage3_victim.forceMove(far_turf)
		leader.forceMove(leader_turf)
		TEST_ASSERT_EQUAL(find_zombie_escort_target(zombie), stage3_victim, "拖拽扫描应能识别附近阶段三感染者")
		TEST_ASSERT(controller.try_zombie_escort(zombie), "远距阶段三感染者应触发护送寻路而非直接放弃")
		TEST_ASSERT_EQUAL(controller.escort_target?.resolve(), stage3_victim, "护送目标应保持弱引用锁定")
		controller.try_break_obstacles(zombie, stage3_victim)
		controller.release_escort()

	// 受击反击：通过 relay_attackers 触发 COMSIG_ATOM_WAS_ATTACKED
	SEND_SIGNAL(zombie, COMSIG_ATOM_WAS_ATTACKED, prey, ATTACKER_DAMAGING_ATTACK, NORTH)
	TEST_ASSERT_NOTNULL(prey.has_status_effect(/datum/status_effect/zombie_retaliation), "攻击僵尸后攻击者应获得反击标记")
	TEST_ASSERT_EQUAL(controller.attack_target?.resolve(), prey, "僵尸 AI 应立即锁定攻击者为攻击目标")

	// 玩家指令技能：召集、解除跟随、召唤尸潮
	leader_instinct.rally_action.Activate(leader)
	TEST_ASSERT_EQUAL(instinct.follow_leader?.resolve(), leader, "召集技能应让附近僵尸跟随施法者")
	leader_instinct.dismiss_action.Activate(leader)
	TEST_ASSERT_NULL(instinct.follow_leader, "解除跟随技能应清空跟随目标")
	leader_instinct.horde_action.Activate(leader)
	TEST_ASSERT_EQUAL(instinct.horde_destination, get_turf(leader), "召唤尸潮应将同 Z 层僵尸目标设为施法者位置")
	qdel(stage3_victim)
	qdel(prey)
	qdel(leader)
	qdel(zombie)

/datum/unit_test/tianguan_zombie_outbreak/proc/test_zombie_tile_crowding_limits()
	var/turf/origin = run_loc_floor_bottom_left
	var/turf/neighbor = get_step(origin, EAST)
	TEST_ASSERT(isopenturf(origin) && isopenturf(neighbor), "测试房间应有相邻的开放格子用于验证尸群分散")
	TEST_ASSERT_EQUAL(zombie_tile_occupancy(origin, TRUE), 0, "前序测试结束后原点不应残留僵尸")

	var/list/zombies = list()
	for(var/i in 1 to 6)
		var/mob/living/carbon/human/consistent/new_zombie = allocate(/mob/living/carbon/human/consistent, origin)
		new_zombie.apply_status_effect(/datum/status_effect/zombie)
		zombies += new_zombie
	TEST_ASSERT_EQUAL(zombie_tile_occupancy(origin, TRUE), 6, "重叠站立的六只僵尸都应计入格子占用")

	var/turf/relief = get_zombie_overcrowding_relief_turf(zombies[1])
	TEST_ASSERT_NOTNULL(relief, "超过上限的僵尸应找到一个相邻的疏散格")
	TEST_ASSERT_NOTEQUAL(relief, origin, "疏散格不能是当前已经过载的格子")
	TEST_ASSERT(zombie_tile_occupancy(relief, TRUE) < 4, "疏散格必须仍有容量")

	for(var/i in 1 to 4)
		zombies[i].forceMove(relief)
	TEST_ASSERT_EQUAL(zombie_tile_occupancy(relief, TRUE), 4, "相邻格应能站满四只僵尸")
	TEST_ASSERT(!zombies[5].can_mobswap_with(zombies[1]), "满四只的格子不应允许第五只 AI 僵尸穿过")
	TEST_ASSERT(!zombies[1].CanAllowThrough(zombies[5], WEST), "满四只的格子应阻挡另外的僵尸进入")

	// 即使格内僵尸倒地，满四只的格子也必须继续阻挡第五只僵尸进入。
	zombies[1].set_body_position(LYING_DOWN)
	TEST_ASSERT(!zombies[1].CanAllowThrough(zombies[5], WEST), "倒地僵尸不应让满四只的格子被第五只僵尸穿透")
	zombies[1].set_body_position(STANDING_UP)

	var/datum/can_pass_info/zombie_path_info = new(zombies[5])
	TEST_ASSERT(zombie_path_info.is_zombie, "僵尸寻路信息应带有分散规则标记")
	TEST_ASSERT(origin.LinkBlockedWithAccess(relief, zombie_path_info), "僵尸寻路应将已满四只的格子视为不可进入")

	zombies[4].forceMove(origin)
	TEST_ASSERT(zombies[5].can_mobswap_with(zombies[1]), "未满的格子应允许僵尸穿过同类")
	TEST_ASSERT(zombies[1].CanAllowThrough(zombies[5], WEST), "未满的格子应允许僵尸通过同类")
	TEST_ASSERT(!origin.LinkBlockedWithAccess(relief, zombie_path_info), "未满的格子不应阻挡僵尸寻路")

	for(var/mob/living/carbon/human/zombie_to_clean as anything in zombies)
		qdel(zombie_to_clean)

/datum/unit_test/tianguan_zombie_outbreak/proc/test_zombie_fire_standing_and_route_breaking()
	var/turf/origin = run_loc_floor_bottom_left
	var/turf/neighbor = get_step(origin, EAST)
	var/turf/target_turf = get_step(neighbor, EAST)
	TEST_ASSERT(isopenturf(origin) && isopenturf(neighbor) && isopenturf(target_turf), "测试房间应有连续三个开放格子")
	TEST_ASSERT_EQUAL(zombie_tile_occupancy(origin, TRUE), 0, "前序拥挤测试结束后不应残留僵尸")

	var/mob/living/carbon/human/consistent/zombie = allocate(/mob/living/carbon/human/consistent, origin)
	zombie.apply_status_effect(/datum/status_effect/zombie)
	var/datum/ai_controller/zombie/controller = zombie.ai_controller
	TEST_ASSERT(istype(controller), "僵尸应挂载僵尸 AI 控制器")

	// 健康着火时会自动打滚；打滚期间重伤应立即中止打滚并清除打滚击倒。
	zombie.set_fire_stacks(10)
	zombie.ignite_mob(TRUE)
	TEST_ASSERT(zombie.on_fire, "测试前僵尸应处于着火状态")
	TEST_ASSERT(controller.try_zombie_fire_roll_response(zombie), "健康僵尸着火后应主动打滚灭火")
	TEST_ASSERT_NOTNULL(zombie.has_status_effect(/datum/status_effect/stop_drop_roll), "主动灭火应进入 stop_drop_roll 状态")
	TEST_ASSERT(controller.try_zombie_stand_up(zombie), "打滚期间不应继续执行移动或攻击")
	TEST_ASSERT_EQUAL(zombie.body_position, LYING_DOWN, "打滚期间僵尸应保持倒地")

	zombie.health = zombie.maxHealth * 0.25
	TEST_ASSERT(!controller.try_zombie_fire_roll_response(zombie), "打滚期间降到重伤应立刻中止打滚并返回继续行动")
	TEST_ASSERT_NULL(zombie.has_status_effect(/datum/status_effect/stop_drop_roll), "重伤中止后应移除 stop_drop_roll 状态")
	TEST_ASSERT(!zombie.IsKnockdown(), "重伤中止打滚后应清除残留打滚击倒")
	controller.try_zombie_stand_up(zombie)
	TEST_ASSERT_EQUAL(zombie.body_position, STANDING_UP, "能行动时僵尸应站起来")

	// 重伤僵尸不会重新停下灭火。
	TEST_ASSERT(!controller.try_zombie_fire_roll_response(zombie), "重伤僵尸不应停下来打滚灭火")
	TEST_ASSERT_NULL(zombie.has_status_effect(/datum/status_effect/stop_drop_roll), "重伤僵尸不应进入打滚状态")
	zombie.extinguish_mob()
	zombie.health = zombie.maxHealth

	// 无腿（永久 TRAIT_FLOORED）的僵尸不应在 try_zombie_stand_up 中永久僵直。
	ADD_TRAIT(zombie, TRAIT_FLOORED, LACKING_LOCOMOTION_APPENDAGES_TRAIT)
	zombie.set_body_position(LYING_DOWN)
	TEST_ASSERT(!controller.try_zombie_stand_up(zombie), "无腿僵尸不应被起身逻辑永久冻结")
	REMOVE_TRAIT(zombie, TRAIT_FLOORED, LACKING_LOCOMOTION_APPENDAGES_TRAIT)
	controller.try_zombie_stand_up(zombie)
	TEST_ASSERT_EQUAL(zombie.body_position, STANDING_UP, "恢复腿部能力后僵尸应能正常站起")

	// 追击目标时，可破坏的路径障碍会被寻路视作可穿越，而不可破的高减伤/隐形障碍不会被误判。
	var/mob/living/carbon/human/consistent/prey = allocate(/mob/living/carbon/human/consistent, target_turf)
	controller.attack_target = WEAKREF(prey)
	var/datum/can_pass_info/breaking_info = new(zombie)
	TEST_ASSERT(breaking_info.zombie_breaking, "正在追击目标且未邻接的僵尸应开启破障寻路")
	var/obj/structure/grille/obstacle = allocate(/obj/structure/grille, neighbor)
	TEST_ASSERT(zombie_can_break_obstacle(obstacle), "完整格栅应被识别为可破坏路径障碍")
	TEST_ASSERT(!origin.LinkBlockedWithAccess(neighbor, breaking_info), "追击中的僵尸寻路应穿过可破坏格栅")
	controller.attack_target = null
	var/datum/can_pass_info/normal_info = new(zombie)
	TEST_ASSERT(!normal_info.zombie_breaking, "未追击目标时不应启用破障寻路")
	TEST_ASSERT(origin.LinkBlockedWithAccess(neighbor, normal_info), "普通寻路仍应被格栅阻挡")
	controller.attack_target = WEAKREF(prey)
	TEST_ASSERT(controller.try_break_obstacles(zombie, prey, break_any = TRUE), "格栅挡路时僵尸应攻击路径上的可破坏物")

	var/obj/machinery/door/poddoor/blast_door = allocate(/obj/machinery/door/poddoor, neighbor)
	var/obj/structure/fluff/airlock_filler/filler = allocate(/obj/structure/fluff/airlock_filler, neighbor)
	var/obj/structure/window/reinforced/plasma/plastitanium/plasti_win = allocate(/obj/structure/window/reinforced/plasma/plastitanium, neighbor)
	TEST_ASSERT(!zombie_can_break_obstacle(blast_door), "防爆门高减伤不可破坏，不应被破障寻路当成可穿越障碍")
	TEST_ASSERT(!zombie_can_break_obstacle(filler), "双门隐形填充体不应被破障寻路当成可穿越障碍")
	TEST_ASSERT(!zombie_can_break_obstacle(plasti_win), "高耐久高护甲塑钛窗不应被破障寻路当成零代价通行")

	qdel(plasti_win)
	qdel(filler)
	qdel(blast_door)
	qdel(obstacle)
	qdel(prey)
	qdel(zombie)

/datum/unit_test/tianguan_zombie_outbreak/proc/test_inorganic_species_zombie_immunity()
	var/datum/reagent/romerol/romerol = new()
	var/datum/surgery_operation/limb/bionecrosis/bionecrosis = new()
	var/mob/living/carbon/human/consistent/attacker = allocate(/mob/living/carbon/human/consistent)

	// 1. 合成人 / 仿生人 / 魔像 / 变形体均不得被罗梅罗试剂、僵尸利爪、坏死手术感染，也不得推进阶段或在死亡时尸变。
	var/list/inorganic_species = list(
		/datum/species/synthetic,
		/datum/species/android,
		/datum/species/golem,
		/datum/species/protean,
	)
	for(var/species_type in inorganic_species)
		var/mob/living/carbon/human/consistent/subject = allocate(/mob/living/carbon/human/consistent)
		subject.set_species(species_type)
		TEST_ASSERT(!zombie_can_be_infected(subject), "[species_type] 不应通过 zombie_can_be_infected 检查 (fb-355)")
		TEST_ASSERT(!romerol.can_infect(subject, 5, INGEST), "[species_type] 不应允许罗梅罗试剂感染 (fb-355)")

		romerol.expose_mob(subject, INGEST, 5)
		TEST_ASSERT_NULL(subject.get_organ_slot(ORGAN_SLOT_ZOMBIE), "[species_type] 接触罗梅罗试剂后不应植入僵尸感染器官 (fb-355)")
		TEST_ASSERT_NULL(subject.has_status_effect(/datum/status_effect/zombie_infection_stage), "[species_type] 接触罗梅罗试剂后不应挂载感染阶段 (fb-355)")

		try_to_zombie_infect(subject, attacker, BODY_ZONE_CHEST, 100)
		TEST_ASSERT_NULL(subject.get_organ_slot(ORGAN_SLOT_ZOMBIE), "[species_type] 被僵尸抓伤后不应植入僵尸感染器官 (fb-355)")

		var/obj/item/bodypart/head = subject.get_bodypart(BODY_ZONE_HEAD)
		if(head)
			TEST_ASSERT(!bionecrosis.state_check(head), "[species_type] 不应允许施行生物坏死手术 (fb-355)")

		TEST_ASSERT_NULL(subject.apply_status_effect(/datum/status_effect/zombie), "[species_type] 不应被直接施加僵尸状态效果 (fb-355)")

		// 即使以非常规手段强行插入僵尸感染器官，也不应推进阶段、排期转化或在死亡/zombify 时尸变或复活。
		var/obj/item/organ/zombie_infection/forced_tumor = allocate(/obj/item/organ/zombie_infection)
		forced_tumor.Insert(subject)
		TEST_ASSERT(!zombie_infection_is_active(subject), "[species_type] 强行插入感染器官后 zombie_infection_is_active 仍应为 FALSE (fb-355)")
		TEST_ASSERT_NULL(subject.has_status_effect(/datum/status_effect/zombie_infection_stage), "[species_type] 强行插入感染器官后不应获得感染阶段状态 (fb-355)")

		if(species_type == /datum/species/protean)
			forced_tumor.converts_living = TRUE
			TEST_ASSERT(!forced_tumor.try_schedule_zombification(), "[species_type] 即使 converts_living = TRUE 也不应排期尸变 (fb-355)")
			forced_tumor.zombify(subject)
		else
			subject.death()
			TEST_ASSERT_EQUAL(subject.stat, DEAD, "[species_type] 测试死亡后应处于 DEAD 状态 (fb-355)")
			TEST_ASSERT_NULL(forced_tumor.timer_id, "[species_type] 死亡后不应排期尸变计时器 (fb-355)")
			forced_tumor.zombify(subject)
			TEST_ASSERT_EQUAL(subject.stat, DEAD, "[species_type] 调用 zombify 后不应被复活 (fb-355)")

		TEST_ASSERT(!zombie_is_mob(subject), "[species_type] 调用 zombify 后不应成为僵尸 (fb-355)")
		TEST_ASSERT_NULL(subject.has_status_effect(/datum/status_effect/zombie), "[species_type] 调用 zombify 后不应持有僵尸状态效果 (fb-355)")
		qdel(subject)

	// 2. 高功能僵尸物种（/datum/species/zombie）仍可正常获得 /datum/status_effect/zombie/uninfected。
	var/mob/living/carbon/human/consistent/hfz = allocate(/mob/living/carbon/human/consistent)
	hfz.set_species(/datum/species/zombie)
	TEST_ASSERT_NOTNULL(hfz.has_status_effect(/datum/status_effect/zombie/uninfected), "高功能僵尸物种仍应正常挂载 zombie/uninfected 状态效果 (fb-355)")
	TEST_ASSERT(zombie_is_mob(hfz), "高功能僵尸物种仍应被识别为僵尸 (fb-355)")
	qdel(hfz)

	// 3. 常规有机人类仍可经罗梅罗试剂或僵尸抓伤正常感染、推进阶段并在死亡后尸变复活。
	var/mob/living/carbon/human/consistent/organic_romerol = allocate(/mob/living/carbon/human/consistent)
	TEST_ASSERT(zombie_can_be_infected(organic_romerol), "常规有机人类应通过 zombie_can_be_infected 检查 (fb-355)")
	romerol.expose_mob(organic_romerol, INGEST, 5)
	var/obj/item/organ/zombie_infection/organic_tumor = organic_romerol.get_organ_slot(ORGAN_SLOT_ZOMBIE)
	TEST_ASSERT_NOTNULL(organic_tumor, "常规有机人类接触罗梅罗试剂后应植入僵尸感染器官 (fb-355)")
	TEST_ASSERT(zombie_infection_is_active(organic_romerol), "常规有机人类植入感染器官后应判定为活跃感染 (fb-355)")
	TEST_ASSERT_NOTNULL(organic_romerol.has_status_effect(/datum/status_effect/zombie_infection_stage), "常规有机人类感染后应挂载感染阶段状态 (fb-355)")
	organic_romerol.death()
	TEST_ASSERT_NOTNULL(organic_tumor.timer_id, "常规有机人类感染后死亡应排期尸变 (fb-355)")
	if(organic_tumor.timer_id)
		deltimer(organic_tumor.timer_id)
	organic_tumor.zombify(organic_romerol)
	TEST_ASSERT(zombie_is_mob(organic_romerol), "常规有机人类死亡后 zombify 应成功转化为僵尸 (fb-355)")
	TEST_ASSERT_NOTEQUAL(organic_romerol.stat, DEAD, "常规有机人类死亡后 zombify 应成功复活 (fb-355)")
	qdel(organic_romerol)

	var/mob/living/carbon/human/consistent/organic_claw = allocate(/mob/living/carbon/human/consistent)
	try_to_zombie_infect(organic_claw, attacker, BODY_ZONE_CHEST, 100)
	TEST_ASSERT_NOTNULL(organic_claw.get_organ_slot(ORGAN_SLOT_ZOMBIE), "常规有机人类被僵尸抓伤后应正常感染 (fb-355)")
	TEST_ASSERT_NOTNULL(organic_claw.has_status_effect(/datum/status_effect/zombie_infection_stage), "常规有机人类被僵尸抓伤后应进入感染阶段 (fb-355)")
	qdel(organic_claw)

	qdel(attacker)
	qdel(bionecrosis)
	qdel(romerol)
