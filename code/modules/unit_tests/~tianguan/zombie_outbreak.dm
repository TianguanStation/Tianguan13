/// 回归验证 PR #46（三阶段僵尸感染、阻滞剂、喷涌性大出血、快速转化与尸潮 AI）：
/// 1) 阻滞剂合成、阶段速率乘数、清除太空西林及 2u 过量自清；
/// 2) 阶段三全身撕裂伤遇止血触发喷涌性大出血（3 倍上限出血量）；
/// 3) Romero（含 converts_living）与 HNZ1 的死亡转化、治愈取消定时器、重复信号无报错、僵尸耐力免疫；
/// 4) 尸潮热点缓存字符串键不越界、弱引用与 Destroy 清理、relay_attackers 反击、目标上限 4、
///    远距第三阶段拖拽先寻路移动、玩家召集/解除/尸潮/指挥进攻技能，以及健康扫描显示；
/// 5) 僵尸攻击载有乘员的机甲、护盾/装甲吸收时不撕部件、撕部件冷却与门槛、目标优先级与跟随间距；
/// 6) 被指挥进攻的僵尸会破坏当前路径上的可破坏障碍物，到点后自动结束指令并回归跟随；
/// 7) 无机物种不会感染/尸变（合并 main 回归）。
/datum/unit_test/tianguan_zombie_outbreak

/datum/unit_test/tianguan_zombie_outbreak/Run()
	test_blocker_and_stage_progression()
	test_stage_three_hemorrhage_eruption()
	test_romero_and_hnz1_lifecycle_and_stamina_immunity()
	test_modsuit_limb_coverage_and_healthscan()
	test_zombie_ai_retaliation_escort_and_skills()
	test_zombie_tile_crowding_limits()
	test_zombie_fire_standing_and_route_breaking()
	test_zombie_mecha_and_command_assault()
	test_zombie_command_assault_breaks_path_obstacles()
	test_zombie_mecha_rip_rules()
	test_zombie_mecha_shield_and_emp()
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
	var/atom/found_target = find_zombie_attack_target(zombie, controller)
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
	TEST_ASSERT_NOTNULL(leader_instinct.command_assault_action, "僵尸应获得指挥进攻技能")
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

/datum/unit_test/tianguan_zombie_outbreak/proc/test_zombie_mecha_and_command_assault()
	var/turf/origin = run_loc_floor_bottom_left
	var/turf/neighbor = get_step(origin, EAST)
	var/turf/third = get_step(neighbor, EAST)
	TEST_ASSERT(isopenturf(origin) && isopenturf(neighbor) && isopenturf(third), "测试房间应有连续三个开放格子")
	TEST_ASSERT_EQUAL(zombie_tile_occupancy(origin, TRUE), 0, "前序测试结束后原点不应残留僵尸")

	var/list/cleanup = list()

	// 跟随保持相邻格：即使玩家丧尸所在格有空位，跟随者也不挤入同一格。
	var/mob/living/carbon/human/consistent/follow_leader = allocate(/mob/living/carbon/human/consistent, origin)
	cleanup += follow_leader
	follow_leader.apply_status_effect(/datum/status_effect/zombie)
	var/mob/living/carbon/human/consistent/follower = allocate(/mob/living/carbon/human/consistent, third)
	cleanup += follower
	follower.apply_status_effect(/datum/status_effect/zombie)
	var/datum/status_effect/zombie_instinct/follower_instinct = follower.has_status_effect(/datum/status_effect/zombie_instinct)
	var/datum/ai_controller/zombie/follower_controller = follower.ai_controller
	follower_instinct.set_follow_leader(follow_leader)
	follower_controller.follow_zombie_leader(follower, follow_leader)
	TEST_ASSERT_EQUAL(follower_controller.current_min_distance, 1, "跟随者应保持一格间距，不挤入玩家丧尸所在格")
	TEST_ASSERT_EQUAL(follower_controller.ai_movement.moving_controllers[follower_controller], follow_leader, "跟随者应朝玩家丧尸移动")
	follower_controller.stop_zombie_movement()
	follower.forceMove(neighbor)
	follower_controller.follow_zombie_leader(follower, follow_leader)
	TEST_ASSERT_EQUAL(follower_controller.current_min_distance, 1, "跟随者停在相邻格时仍应按一格间距等待")
	TEST_ASSERT(!follower_controller.ai_movement.moving_controllers[follower_controller], "邻接玩家丧尸时跟随者不应继续挤入同一格")

	for(var/mob/living/carbon/human/consistent/cleanup_mob as anything in cleanup)
		qdel(cleanup_mob)
	cleanup.Cut()
	TEST_ASSERT_EQUAL(zombie_tile_occupancy(origin, TRUE), 0, "跟随测试对象应已全部清理")

	// 指挥进攻：只调动正在跟随自己的僵尸，保留跟随关系，未跟随着不受影响。
	var/mob/living/carbon/human/consistent/commander = allocate(/mob/living/carbon/human/consistent, origin)
	cleanup += commander
	commander.apply_status_effect(/datum/status_effect/zombie)
	var/datum/status_effect/zombie_instinct/commander_instinct = commander.has_status_effect(/datum/status_effect/zombie_instinct)
	var/mob/living/carbon/human/consistent/command_follower = allocate(/mob/living/carbon/human/consistent, neighbor)
	cleanup += command_follower
	command_follower.apply_status_effect(/datum/status_effect/zombie)
	var/datum/status_effect/zombie_instinct/command_follower_instinct = command_follower.has_status_effect(/datum/status_effect/zombie_instinct)
	var/mob/living/carbon/human/consistent/bystander = allocate(/mob/living/carbon/human/consistent, third)
	cleanup += bystander
	bystander.apply_status_effect(/datum/status_effect/zombie)
	var/datum/status_effect/zombie_instinct/bystander_instinct = bystander.has_status_effect(/datum/status_effect/zombie_instinct)
	TEST_ASSERT_NOTNULL(commander_instinct.command_assault_action, "玩家丧尸应获得指挥进攻技能")
	commander_instinct.command_assault_action.set_click_ability(commander)
	TEST_ASSERT_EQUAL(commander.click_intercept, commander_instinct.command_assault_action, "指挥进攻进入选点状态时应接管点击")
	TEST_ASSERT(!commander_instinct.command_assault_action.Activate(third), "没有跟随者时不应启动指挥进攻")
	TEST_ASSERT_NULL(commander.click_intercept, "没有跟随者而失败后应退出选点状态")
	command_follower_instinct.set_follow_leader(commander)
	TEST_ASSERT(commander_instinct.command_assault_action.Activate(third), "指挥进攻应命令跟随者前往指定位置")
	TEST_ASSERT_EQUAL(command_follower_instinct.horde_destination, third, "跟随者应收到指挥进攻指定的目的地")
	TEST_ASSERT(command_follower_instinct.horde_is_assault, "指挥进攻应标记为进攻指令")
	TEST_ASSERT_EQUAL(command_follower_instinct.follow_leader?.resolve(), commander, "指挥进攻不应解除跟随关系")
	TEST_ASSERT_NULL(bystander_instinct.horde_destination, "未跟随的僵尸不应收到指挥进攻命令")

	for(var/mob/living/carbon/human/consistent/cleanup_mob as anything in cleanup)
		qdel(cleanup_mob)
	cleanup.Cut()
	TEST_ASSERT_EQUAL(zombie_tile_occupancy(origin, TRUE), 0, "指挥进攻测试对象应已全部清理")

	// 僵尸攻击载有乘员的机甲，并可在判定命中时撕下部件。
	var/obj/vehicle/sealed/mecha/ripley/mech = allocate(/obj/vehicle/sealed/mecha/ripley, origin)
	cleanup += mech
	var/obj/item/mecha_parts/mecha_equipment/hydraulic_clamp/clamp = allocate(/obj/item/mecha_parts/mecha_equipment/hydraulic_clamp)
	clamp.attach(mech)
	cleanup += clamp
	var/mob/living/carbon/human/consistent/pilot = allocate(/mob/living/carbon/human/consistent, third)
	cleanup += pilot
	var/mob/living/carbon/human/consistent/mech_zombie = allocate(/mob/living/carbon/human/consistent, neighbor)
	cleanup += mech_zombie
	mech_zombie.apply_status_effect(/datum/status_effect/zombie)
	var/datum/ai_controller/zombie/mech_controller = mech_zombie.ai_controller
	TEST_ASSERT(!zombie_can_target(mech_zombie, mech), "空机甲不应成为僵尸的攻击目标")
	mech.mob_enter(pilot, silent = TRUE)
	TEST_ASSERT(pilot in mech.occupants, "测试驾驶员应进入机甲")
	TEST_ASSERT(zombie_can_target(mech_zombie, mech), "载有可攻击乘员的机甲应成为僵尸目标")
	var/atom/found_target = find_zombie_attack_target(mech_zombie, mech_controller)
	TEST_ASSERT_EQUAL(found_target, mech, "目标扫描应能找到载人机甲")

	// 机甲目标基础降权：有暴露活人时先攻击人；机甲真实近战或弹道攻击僵尸后，驾驶员获得反击状态并优先集火机甲。
	var/mob/living/carbon/human/consistent/exposed_human = allocate(/mob/living/carbon/human/consistent, third)
	cleanup += exposed_human
	TEST_ASSERT_EQUAL(find_zombie_attack_target(mech_zombie, mech_controller), exposed_human, "有暴露活人时应优先于机甲")

	// 1) 机甲近战攻击（COMSIG_ATOM_ATTACK_MECH -> relay_attackers -> COMSIG_ATOM_WAS_ATTACKED）
	mech_controller.attack_target = null
	SEND_SIGNAL(mech_zombie, COMSIG_ATOM_ATTACK_MECH, mech, pilot)
	TEST_ASSERT(pilot.has_status_effect(/datum/status_effect/zombie_retaliation), "机甲近战攻击僵尸后驾驶员应获得反击状态")
	TEST_ASSERT_EQUAL(mech_controller.attack_target?.resolve(), mech, "机甲近战攻击僵尸后僵尸应锁定机甲")
	TEST_ASSERT_EQUAL(find_zombie_attack_target(mech_zombie, mech_controller), mech, "机甲近战反击后目标扫描应优先于暴露活人")

	// 2) 机甲武器弹道攻击（firer = mech -> COMSIG_PROJECTILE_PREHIT -> relay_attackers）
	pilot.remove_status_effect(/datum/status_effect/zombie_retaliation)
	mech_controller.attack_target = null
	TEST_ASSERT_EQUAL(find_zombie_attack_target(mech_zombie, mech_controller), exposed_human, "移除反击状态后应恢复优先攻击暴露活人")
	var/obj/projectile/beam/laser/mech_shot = allocate(/obj/projectile/beam/laser, origin)
	cleanup += mech_shot
	mech_shot.firer = mech
	SEND_SIGNAL(mech_zombie, COMSIG_PROJECTILE_PREHIT, mech_shot)
	TEST_ASSERT(pilot.has_status_effect(/datum/status_effect/zombie_retaliation), "机甲武器弹道命中僵尸后驾驶员应获得反击状态")
	TEST_ASSERT_EQUAL(mech_controller.attack_target?.resolve(), mech, "机甲武器攻击僵尸后僵尸应锁定机甲")
	TEST_ASSERT_EQUAL(find_zombie_attack_target(mech_zombie, mech_controller), mech, "机甲武器反击后目标扫描应优先于暴露活人")
	qdel(mech_shot)
	cleanup -= mech_shot

	qdel(exposed_human)
	cleanup -= exposed_human

	var/pre_equipment_count = length(mech.flat_equipment)
	var/pre_mech_integrity = mech.get_integrity()
	var/damage_taken = mech.attack_hand(mech_zombie, list())
	TEST_ASSERT(damage_taken > 0, "僵尸爪击应对机甲造成伤害")
	TEST_ASSERT(mech.get_integrity() < pre_mech_integrity, "僵尸攻击应降低机甲耐久")
	TEST_ASSERT_EQUAL(length(mech.flat_equipment), pre_equipment_count, "满耐久机甲不应被撕下部件")
	TEST_ASSERT_EQUAL(mech.next_zombie_part_rip, 0, "未满足门槛时不应进入撕部件冷却")
	// 玩家丧尸使用爪物品攻击机甲时，pre_attack 也应拦截到同一套爪击逻辑，并复用爪物品属性。
	var/obj/item/mutant_hand/zombie/claw_item = new /obj/item/mutant_hand/zombie()
	var/pre_claw_integrity = mech.get_integrity()
	TEST_ASSERT(claw_item.pre_attack(mech, mech_zombie, list(), list()), "僵尸爪的 pre_attack 应拦截机甲目标")
	TEST_ASSERT(mech.get_integrity() < pre_claw_integrity, "玩家僵尸使用爪物品攻击机甲时应造成伤害")
	TEST_ASSERT_EQUAL(length(mech.flat_equipment), pre_equipment_count, "满耐久机甲被爪物品攻击也不应被撕下部件")
	qdel(claw_item)

	for(var/atom/cleanup_atom as anything in cleanup)
		qdel(cleanup_atom)
	cleanup.Cut()

/datum/unit_test/tianguan_zombie_outbreak/proc/test_zombie_command_assault_breaks_path_obstacles()
	var/turf/origin = run_loc_floor_bottom_left
	var/turf/blocked = get_step(origin, EAST)
	var/turf/destination = get_step(blocked, EAST)
	TEST_ASSERT(isopenturf(origin) && isopenturf(blocked) && isopenturf(destination), "测试房间应有连续三个开放格子")
	TEST_ASSERT_EQUAL(zombie_tile_occupancy(origin, TRUE), 0, "前序测试结束后原点不应残留僵尸")

	var/list/cleanup = list()
	var/obj/structure/grille/obstacle = allocate(/obj/structure/grille, blocked)
	cleanup += obstacle
	var/mob/living/carbon/human/consistent/commander = allocate(/mob/living/carbon/human/consistent, origin)
	cleanup += commander
	commander.apply_status_effect(/datum/status_effect/zombie)
	var/datum/status_effect/zombie_instinct/commander_instinct = commander.has_status_effect(/datum/status_effect/zombie_instinct)
	var/mob/living/carbon/human/consistent/follower = allocate(/mob/living/carbon/human/consistent, origin)
	cleanup += follower
	follower.apply_status_effect(/datum/status_effect/zombie)
	var/datum/status_effect/zombie_instinct/follower_instinct = follower.has_status_effect(/datum/status_effect/zombie_instinct)
	var/datum/ai_controller/zombie/follower_controller = follower.ai_controller

	// 没有命令时，格栅是普通寻路障碍。
	var/datum/can_pass_info/blocked_info = new(follower)
	TEST_ASSERT(!blocked_info.zombie_breaking, "未收到指挥进攻命令的僵尸不应将格栅视作可破坏路径")
	TEST_ASSERT(origin.LinkBlockedWithAccess(blocked, blocked_info), "未收到命令时格栅应阻挡通往目的地的路径")

	follower_instinct.set_follow_leader(commander)
	TEST_ASSERT(commander_instinct.command_assault_action.Activate(destination), "指挥进攻应成功命令跟随者")
	TEST_ASSERT_EQUAL(follower_instinct.horde_destination, destination, "跟随者应收到指挥进攻目的地")
	TEST_ASSERT(follower_instinct.horde_is_assault, "指挥进攻应标记为进攻指令")

	// 收到命令且尚未到达时，可破坏障碍会被纳入寻路，僵尸会沿实际移动路径攻击挡路物。
	var/datum/can_pass_info/breaking_info = new(follower)
	TEST_ASSERT(breaking_info.zombie_breaking, "被指挥进攻且尚未到达的僵尸应启用破障寻路")
	TEST_ASSERT(!origin.LinkBlockedWithAccess(blocked, breaking_info), "指挥进攻的寻路应允许穿过路径上的可破坏格栅")
	follower_controller.start_zombie_movement(follower, destination)
	var/datum/move_loop/has_target/jps/path_loop = GLOB.move_manager.processing_on(follower, SSai_movement)
	TEST_ASSERT(istype(path_loop), "指挥进攻中的僵尸应建立 JPS 移动循环")
	if(istype(path_loop))
		path_loop.movement_path = list(blocked, destination)
		TEST_ASSERT(follower_controller.try_break_path_obstacles(follower, destination), "当前路径被格栅阻挡时僵尸应尝试破坏该障碍")
		TEST_ASSERT(follower_controller.next_obstacle_attack > world.time, "僵尸应进入针对路径障碍的攻击冷却")

	// 障碍被破坏后路径恢复通行，僵尸可继续前往；到达目的地或命令过期后不再破障寻路。
	qdel(obstacle)
	cleanup -= obstacle
	var/datum/can_pass_info/clear_info = new(follower)
	TEST_ASSERT(!origin.LinkBlockedWithAccess(blocked, clear_info), "障碍被破坏后通往目的地的路径应恢复通行")
	follower_controller.next_obstacle_attack = 0
	TEST_ASSERT(!follower_controller.try_break_path_obstacles(follower, destination), "障碍被破坏后僵尸不应继续攻击已恢复通行的路径")
	follower_controller.stop_zombie_movement()
	// 过期后不再破障寻路。
	follower_instinct.horde_expires_at = world.time - 1
	TEST_ASSERT(!zombie_is_breaking_path(follower), "指挥进攻命令过期后不应继续启用破障寻路")
	// 重新下达命令，验证到点后无敌停留、自动结束并回归跟随。
	commander_instinct.command_assault_action.ResetCooldown()
	TEST_ASSERT(commander_instinct.command_assault_action.Activate(destination), "重置冷却后应能重新下达指挥进攻")
	follower.forceMove(destination)
	follower_controller.SelectBehaviors(0.5)
	TEST_ASSERT(follower_instinct.horde_arrived_at > 0, "指挥进攻到点后应开始无敌停留计时")
	TEST_ASSERT_NOTNULL(follower_instinct.horde_destination, "刚到点时应保留指挥进攻指令")
	follower_instinct.horde_arrived_at = world.time - 6 SECONDS
	follower_controller.SelectBehaviors(0.5)
	TEST_ASSERT_NULL(follower_instinct.horde_destination, "到点无敌停留结束后应清除指挥进攻指令")
	TEST_ASSERT(!follower_instinct.horde_is_assault, "指挥进攻结束后应清除进攻指令标记")
	follower_controller.next_move_retry = 0
	follower_controller.SelectBehaviors(0.5)
	TEST_ASSERT_EQUAL(follower_controller.ai_movement.moving_controllers[follower_controller], commander, "指挥进攻结束后应回归跟随指挥者")
	follower_controller.stop_zombie_movement()

	for(var/atom/cleanup_atom as anything in cleanup)
		qdel(cleanup_atom)
	cleanup.Cut()

/datum/unit_test/tianguan_zombie_outbreak/proc/test_zombie_mecha_rip_rules()
	var/turf/origin = run_loc_floor_bottom_left
	var/turf/neighbor = get_step(origin, EAST)
	var/turf/third = get_step(neighbor, EAST)
	TEST_ASSERT(isopenturf(origin) && isopenturf(neighbor) && isopenturf(third), "测试房间应有连续三个开放格子")
	TEST_ASSERT_EQUAL(zombie_tile_occupancy(origin, TRUE), 0, "前序测试结束后原点不应残留僵尸")

	var/list/cleanup = list()
	var/obj/vehicle/sealed/mecha/ripley/mech = allocate(/obj/vehicle/sealed/mecha/ripley, origin)
	cleanup += mech
	var/mob/living/carbon/human/consistent/pilot = allocate(/mob/living/carbon/human/consistent, third)
	cleanup += pilot
	mech.mob_enter(pilot, silent = TRUE)
	var/mob/living/carbon/human/consistent/zombie = allocate(/mob/living/carbon/human/consistent, neighbor)
	cleanup += zombie
	zombie.apply_status_effect(/datum/status_effect/zombie)
	var/obj/item/mecha_parts/mecha_equipment/hydraulic_clamp/clamp = allocate(/obj/item/mecha_parts/mecha_equipment/hydraulic_clamp)
	clamp.attach(mech)
	cleanup += clamp

	// 完整耐久时，即使调用撕部件也不会成功。
	TEST_ASSERT_EQUAL(mech.atom_integrity, mech.max_integrity, "测试机甲初始应满耐久")
	TEST_ASSERT_NULL(mech.zombie_rip_mecha_part(zombie), "满耐久机甲不应被撕下部件")
	TEST_ASSERT(clamp in mech.flat_equipment, "满耐久时机甲外部装备应保持安装")
	TEST_ASSERT_EQUAL(mech.next_zombie_part_rip, 0, "未撕下部件时不应进入冷却")

	// 完整性低于 75% 时，实际攻击造成伤害后可撕下外部装备。
	mech.atom_integrity = round(mech.max_integrity * 0.74)
	var/pre_rip_integrity = mech.get_integrity()
	var/pre_equipment_count = length(mech.flat_equipment)
	mech.zombie_attack_mecha(zombie, 100)
	TEST_ASSERT(mech.get_integrity() < pre_rip_integrity, "测试攻击应实际降低机甲耐久")
	TEST_ASSERT_EQUAL(length(mech.flat_equipment), pre_equipment_count - 1, "机甲受损后应撕下一个外部装备")
	TEST_ASSERT(!(clamp in mech.flat_equipment), "被撕下的应为可拆卸的外部装备")
	TEST_ASSERT_EQUAL(get_turf(clamp), origin, "被撕下的外部装备应掉落在机甲所在格")
	TEST_ASSERT(mech.next_zombie_part_rip > world.time, "撕下外部装备后应进入撕部件冷却")

	// 冷却期间即使再次满足条件也不会撕下部件。
	var/obj/item/mecha_parts/mecha_equipment/hydraulic_clamp/second_clamp = allocate(/obj/item/mecha_parts/mecha_equipment/hydraulic_clamp)
	cleanup += second_clamp
	second_clamp.attach(mech)
	mech.atom_integrity = round(mech.max_integrity * 0.7)
	TEST_ASSERT_NULL(mech.zombie_rip_mecha_part(zombie), "撕部件冷却期间不应再次撕下部件")
	TEST_ASSERT(second_clamp in mech.flat_equipment, "冷却期间新装的外部装备应保持安装")
	mech.next_zombie_part_rip = 0
	TEST_ASSERT_EQUAL(mech.zombie_rip_mecha_part(zombie), second_clamp, "冷却结束后应能再次撕下外部装备")
	TEST_ASSERT(!(second_clamp in mech.flat_equipment), "第二次撕下的外部装备应被移除")
	TEST_ASSERT_EQUAL(get_turf(second_clamp), origin, "第二次撕下的外部装备也应掉落在机甲所在格")

	// 外部装备拆完后，面板关闭且机体仍高于 50% 时不可直接掏内部组件。
	mech.next_zombie_part_rip = 0
	mech.atom_integrity = round(mech.max_integrity * 0.6)
	mech.mecha_flags &= ~PANEL_OPEN
	mech.internal_damage = NONE
	TEST_ASSERT_NULL(mech.zombie_rip_mecha_part(zombie), "外部装备拆完但机体高于内部门槛且面板关闭时不应撕内部组件")
	TEST_ASSERT_NOTNULL(mech.cell, "未被撕下的电池应仍在机甲内")
	TEST_ASSERT_NOTNULL(mech.capacitor, "未被撕下的电容应仍在机甲内")

	// 低于 50% 时允许撕内部组件。
	mech.atom_integrity = round(mech.max_integrity * 0.4)
	var/obj/item/stock_parts/ripped_low_health = mech.zombie_rip_mecha_part(zombie)
	TEST_ASSERT_NOTNULL(ripped_low_health, "机体低于 50% 时应能撕下内部组件")
	TEST_ASSERT_EQUAL(get_turf(ripped_low_health), origin, "被撕下的内部部件应掉落在机甲所在格")
	cleanup += ripped_low_health

	// 面板开启时，即使机体耐久较高也可撕内部组件。
	mech.next_zombie_part_rip = 0
	mech.atom_integrity = round(mech.max_integrity * 0.6)
	mech.mecha_flags |= PANEL_OPEN
	var/obj/item/stock_parts/ripped_panel_open = mech.zombie_rip_mecha_part(zombie)
	TEST_ASSERT_NOTNULL(ripped_panel_open, "面板开启时应能撕下内部组件")
	TEST_ASSERT_EQUAL(get_turf(ripped_panel_open), origin, "面板开启时撕下的内部部件应掉落在机甲所在格")
	cleanup += ripped_panel_open
	mech.mecha_flags &= ~PANEL_OPEN

	// 内部受损（破损）时，即使机体耐久较高且面板关闭也可撕内部组件。
	mech.next_zombie_part_rip = 0
	mech.atom_integrity = round(mech.max_integrity * 0.6)
	mech.internal_damage |= MECHA_INT_SHORT_CIRCUIT
	var/obj/item/stock_parts/ripped_internal_damage = mech.zombie_rip_mecha_part(zombie)
	TEST_ASSERT_NOTNULL(ripped_internal_damage, "内部受损时应能撕下内部组件")
	TEST_ASSERT_EQUAL(get_turf(ripped_internal_damage), origin, "内部受损时撕下的内部部件应掉落在机甲所在格")
	cleanup += ripped_internal_damage

	for(var/atom/cleanup_atom as anything in cleanup)
		qdel(cleanup_atom)
	cleanup.Cut()

/datum/unit_test/tianguan_zombie_outbreak/proc/test_zombie_mecha_shield_and_emp()
	var/turf/origin = run_loc_floor_bottom_left
	var/turf/neighbor = get_step(origin, EAST)
	var/turf/third = get_step(neighbor, EAST)
	TEST_ASSERT(isopenturf(origin) && isopenturf(neighbor) && isopenturf(third), "测试房间应有连续三个开放格子")
	TEST_ASSERT_EQUAL(zombie_tile_occupancy(origin, TRUE), 0, "前序测试结束后原点不应残留僵尸")

	var/list/cleanup = list()

	// 撕掉电容后受到 EMP：缺少电容时按 rating 1 计算，不应读取 null.rating 崩溃。
	var/obj/vehicle/sealed/mecha/ripley/emp_mech = allocate(/obj/vehicle/sealed/mecha/ripley, origin)
	cleanup += emp_mech
	var/obj/item/stock_parts/capacitor/removed_cap = emp_mech.capacitor
	TEST_ASSERT_NOTNULL(removed_cap, "测试机甲应自带电容")
	if(removed_cap)
		removed_cap.forceMove(origin)
		cleanup += removed_cap
	emp_mech.locate_parts()
	TEST_ASSERT_NULL(emp_mech.capacitor, "电容被移走后 capacitor 引用应为 null")
	var/pre_emp_integrity = emp_mech.get_integrity()
	emp_mech.emp_act(2)
	TEST_ASSERT(emp_mech.get_integrity() < pre_emp_integrity, "无电容机甲受到 EMP 不应 runtime，且应正常受到伤害")
	var/obj/item/stock_parts/power_store/removed_cell = emp_mech.cell
	if(removed_cell)
		removed_cell.forceMove(origin)
		emp_mech.locate_parts()
		cleanup += removed_cell
	TEST_ASSERT_NULL(emp_mech.cell, "电池被移走后 cell 引用应为 null")
	TEST_ASSERT(!emp_mech.use_energy(1), "没有电池时 use_energy 应安全返回 FALSE")
	qdel(emp_mech)
	cleanup -= emp_mech
	if(removed_cap)
		qdel(removed_cap)
		cleanup -= removed_cap
	if(removed_cell)
		qdel(removed_cell)
		cleanup -= removed_cell

	// Durand 护盾吸收攻击时本体不会掉血，因此也不应触发撕部件。
	var/obj/vehicle/sealed/mecha/durand/shield_mech = allocate(/obj/vehicle/sealed/mecha/durand, origin)
	cleanup += shield_mech
	var/obj/item/mecha_parts/mecha_equipment/hydraulic_clamp/shield_clamp = allocate(/obj/item/mecha_parts/mecha_equipment/hydraulic_clamp)
	shield_clamp.attach(shield_mech)
	cleanup += shield_clamp
	var/mob/living/carbon/human/consistent/shield_pilot = allocate(/mob/living/carbon/human/consistent, third)
	cleanup += shield_pilot
	shield_mech.mob_enter(shield_pilot, silent = TRUE)
	var/mob/living/carbon/human/consistent/shield_zombie = allocate(/mob/living/carbon/human/consistent, neighbor)
	cleanup += shield_zombie
	shield_zombie.apply_status_effect(/datum/status_effect/zombie)
	shield_mech.dir = EAST
	shield_mech.defense_mode = TRUE
	TEST_ASSERT_NOTNULL(shield_mech.cell, "Durand 应配备电池")
	if(shield_mech.cell)
		shield_mech.cell.charge = shield_mech.cell.maxcharge
	TEST_ASSERT(shield_mech.defense_check(get_turf(shield_zombie)), "Durand 护盾应覆盖测试攻击方向")
	shield_mech.atom_integrity = round(shield_mech.max_integrity * 0.7)
	var/pre_shield_integrity = shield_mech.get_integrity()
	var/pre_shield_equipment = length(shield_mech.flat_equipment)
	shield_mech.zombie_attack_mecha(shield_zombie, 100)
	TEST_ASSERT_EQUAL(shield_mech.get_integrity(), pre_shield_integrity, "Durand 护盾吸收攻击时本体不应掉血")
	TEST_ASSERT_EQUAL(length(shield_mech.flat_equipment), pre_shield_equipment, "护盾吸收攻击时不应撕下部件")
	TEST_ASSERT_EQUAL(shield_mech.next_zombie_part_rip, 0, "护盾吸收未造成本体伤害时不应进入撕部件冷却")
	// 清理前关闭护盾，避免 Destroy 父类调用 mob_exit 时在护盾已释放后再次切换。
	shield_mech.defense_mode = FALSE

	for(var/atom/cleanup_atom as anything in cleanup)
		qdel(cleanup_atom)
	cleanup.Cut()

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
