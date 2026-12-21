/// 验证天关赞助者配装（modular_tianguan/modules/sponsor_loadout_items）：
/// 1) 解锁清单与自建条目均存在于 GLOB.all_loadout_datums 且 donator_only = TRUE；
/// 2) 全仓所有配装条目与捐赠者公寓模板均不再残留 ckeywhitelist 锁定；
/// 3) 所有 donator 条目的 donator_tier 均已归一化到 <= DONATOR_TIER_1。
/datum/unit_test/tianguan_sponsor_loadout

/datum/unit_test/tianguan_sponsor_loadout/Run()
	for(var/path in tianguan_sponsor_item_paths())
		var/datum/loadout_item/entry = GLOB.all_loadout_datums[path]
		if(isnull(entry))
			TEST_FAIL("赞助者解锁清单里的 [path] 没有对应的配装条目（上游改名或删除了？）")
			continue
		if(!entry.donator_only)
			TEST_FAIL("[entry.type]（[path]）应为 donator_only")
		if(LAZYLEN(entry.ckeywhitelist))
			TEST_FAIL("[entry.type]（[path]）的 ckeywhitelist 应已清空，实为 [jointext(entry.ckeywhitelist, ", ")]")

	var/list/own_items = list(
		/obj/item/storage/box/balloons,
		/obj/item/skillchip/job/clown,
		/obj/item/holosign_creator/hardlight_wheelchair,
		/obj/item/toy/plush/tianguan/xindiliya,
		/obj/item/toy/plush/tianguan/huitu,
		/obj/item/toy/plush/tianguan/luna,
		/obj/item/toy/plush/tianguan/lanhongqiu,
		/obj/item/toy/plush/tianguan/mona,
		/obj/item/toy/plush/tianguan/pope_cat,
		/obj/item/clothing/glasses/lhq_glasses,
		/obj/item/clothing/shoes/lhq_shoes,
		/obj/item/clothing/suit/lhq_coat,
	)
	for(var/path in own_items)
		var/datum/loadout_item/entry = GLOB.all_loadout_datums[path]
		if(isnull(entry))
			TEST_FAIL("缺少天关赞助者配装条目：[path]")
			continue
		if(!entry.donator_only)
			TEST_FAIL("天关赞助者配装条目 [entry.type] 应为 donator_only")
		if(LAZYLEN(entry.ckeywhitelist))
			TEST_FAIL("天关赞助者配装条目 [entry.type] 不应保留 ckeywhitelist")

	// 第一届绘画接龙的获奖者专属奖品：ckey 白名单是真实私人限定，赞助者解锁不得清空它
	var/list/reward_items = list(
		/obj/item/toy/plush/tianguan/ap = list("lv19874900"),
		/obj/item/toy/plush/tianguan/wenyi = list("wytbqn"),
		/obj/item/toy/plush/tianguan/sage = list("wytbqn"),
		/obj/item/clothing/suit/bankai_suit = list("lv19874900"),
	)
	for(var/reward_path in reward_items)
		var/datum/loadout_item/reward_entry = GLOB.all_loadout_datums[reward_path]
		if(isnull(reward_entry))
			TEST_FAIL("缺少绘画接龙奖品配装条目：[reward_path]")
			continue
		if(!reward_entry.private_ckey_lock)
			TEST_FAIL("绘画接龙奖品 [reward_entry.type] 应标记 private_ckey_lock，否则赞助者解锁会清空它的 ckeywhitelist")
		if(reward_entry.donator_only)
			TEST_FAIL("绘画接龙奖品 [reward_entry.type] 不应被赞助者解锁改成 donator_only")
		if(reward_entry.donator_tier)
			TEST_FAIL("绘画接龙奖品 [reward_entry.type] 不应带有 donator_tier：实为 [reward_entry.donator_tier]")
		if(!LAZYLEN(reward_entry.ckeywhitelist))
			TEST_FAIL("绘画接龙奖品 [reward_entry.type] 的 ckeywhitelist 不应为空")
			continue
		if(length(reward_entry.ckeywhitelist) != length(reward_items[reward_path]))
			TEST_FAIL("绘画接龙奖品 [reward_entry.type] 的 ckeywhitelist 数量不符：期望 [length(reward_items[reward_path])]，实为 [jointext(reward_entry.ckeywhitelist, ", ")]")
		for(var/owner in reward_items[reward_path])
			if(!(owner in reward_entry.ckeywhitelist))
				TEST_FAIL("绘画接龙奖品 [reward_entry.type] 的 ckeywhitelist 缺少 [owner]：实为 [jointext(reward_entry.ckeywhitelist, ", ")]")

	for(var/path in GLOB.all_loadout_datums)
		var/datum/loadout_item/entry = GLOB.all_loadout_datums[path]
		if(entry.private_ckey_lock)
			continue // 真实私人限定（如蓝红球召唤信标），不属于赞助者解锁范围
		if(LAZYLEN(entry.ckeywhitelist))
			TEST_FAIL("配装条目 [entry.type]（[path]）仍残留个人 ckeywhitelist：[jointext(entry.ckeywhitelist, ", ")]")
		if(entry.donator_tier > DONATOR_TIER_1)
			TEST_FAIL("配装条目 [entry.type]（[path]）的 donator_tier 为 [entry.donator_tier]，应已归一化为 <= DONATOR_TIER_1")

	// 蓝红球召唤信标：白名单是真实私人限定，必须保留指定 ckey，且不受赞助者解锁影响
	var/datum/loadout_item/lanhongqiu_beacon = GLOB.all_loadout_datums[/obj/item/summon_beacon/donatepet/lanhongqiu]
	if(isnull(lanhongqiu_beacon))
		TEST_FAIL("缺少蓝红球召唤信标的配装条目（modular_tianguan/modules/lanhongqiu_pet）")
	else
		if(!lanhongqiu_beacon.private_ckey_lock)
			TEST_FAIL("蓝红球召唤信标应标记 private_ckey_lock，否则赞助者解锁会清空它的 ckeywhitelist")
		if(lanhongqiu_beacon.donator_only)
			TEST_FAIL("蓝红球召唤信标不应被赞助者解锁改成 donator_only")
		if(lanhongqiu_beacon.donator_tier)
			TEST_FAIL("蓝红球召唤信标不应带有 donator_tier：实为 [lanhongqiu_beacon.donator_tier]")
		for(var/owner in list("lanhongqiu", "lv19874900"))
			if(!(owner in lanhongqiu_beacon.ckeywhitelist))
				TEST_FAIL("蓝红球召唤信标的 ckeywhitelist 缺少 [owner]：实为 [jointext(lanhongqiu_beacon.ckeywhitelist, ", ")]")
