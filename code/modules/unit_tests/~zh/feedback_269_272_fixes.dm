/datum/unit_test/feedback_272_mecha_armor_spritesheet/Run()
	var/datum/asset/spritesheet_batched/mecha_equipment/sheet = get_asset_datum(/datum/asset/spritesheet_batched/mecha_equipment)
	TEST_ASSERT_NOTNULL(sheet, "Expected /datum/asset/spritesheet_batched/mecha_equipment asset datum.")
	if(!sheet.fully_generated)
		sheet.register()
	TEST_ASSERT("roundstartarmor" in sheet.sprites, "mecha_equipment spritesheet must include roundstartarmor for General Purpose Metal Plates (#272).")

/datum/unit_test/feedback_269_candela_beacon_autolink_and_step/Run()
	var/turf/origin = run_loc_floor_bottom_left
	var/turf/near_turf = locate(origin.x + 2, origin.y, origin.z)
	var/turf/far_turf = locate(origin.x + 12, origin.y, origin.z)
	TEST_ASSERT_NOTNULL(near_turf, "Expected near floor turf.")
	TEST_ASSERT_NOTNULL(far_turf, "Expected far floor turf.")

	var/obj/structure/candela_beacon/deployed = allocate(/obj/structure/candela_beacon, origin)
	var/datum/component/candela_node/node = deployed.GetComponent(/datum/component/candela_node)
	TEST_ASSERT_NOTNULL(node, "Deployed candela beacon must have a candela_node component.")
	TEST_ASSERT_NOTNULL(node.network, "Deployed candela beacon must create a mining_beacon_network.")

	// 1. Equipping beacons in pocket while near a deployed beacon must auto-link immediately.
	var/mob/living/carbon/human/consistent/miner = allocate(/mob/living/carbon/human/consistent, near_turf)
	miner.equip_to_slot_or_del(new /obj/item/clothing/under/color/grey(miner), ITEM_SLOT_ICLOTHING)
	var/obj/item/stack/candela_beacon/ten/stack = allocate(/obj/item/stack/candela_beacon/ten, near_turf)
	TEST_ASSERT(miner.equip_to_slot_if_possible(stack, ITEM_SLOT_LPOCKET, disable_warning = TRUE), "Miner should equip candela beacon stack to left pocket.")
	TEST_ASSERT_EQUAL(stack.handler.owner, miner, "Equipped candela beacon handler should track miner as owner.")
	TEST_ASSERT_EQUAL(stack.handler.network, node.network, "Equipping candela beacon near an existing beacon must auto-link to its network.")

	// 2. Stepping to an adjacent cardinal turf while COMSIG_MOB_CLIENT_MOVED reports a diagonal direction
	// (pixel-step diagonal input crossing one turf edge) must keep the link alive instead of severing it.
	var/turf/step_turf = locate(near_turf.x + 1, near_turf.y, near_turf.z)
	miner.forceMove(step_turf)
	SEND_SIGNAL(miner, COMSIG_MOB_CLIENT_MOVED, NORTHEAST, EAST, near_turf)
	TEST_ASSERT_EQUAL(stack.handler.network, node.network, "Adjacent turf crossing with diagonal input dir must not sever candela link.")

	// 3. Walking past MINING_BEACON_MAX_REACH must auto-deploy a new beacon on old_loc instead of dropping.
	var/turf/edge_turf = locate(origin.x + MINING_BEACON_MAX_REACH, origin.y, origin.z)
	var/turf/beyond_turf = locate(origin.x + MINING_BEACON_MAX_REACH + 1, origin.y, origin.z)
	miner.forceMove(edge_turf)
	var/before_amount = stack.amount
	miner.forceMove(beyond_turf)
	SEND_SIGNAL(miner, COMSIG_MOB_CLIENT_MOVED, NORTHEAST, EAST, edge_turf)
	TEST_ASSERT_EQUAL(stack.amount, before_amount - 1, "Crossing max candela reach must auto-deploy one beacon.")
	var/obj/structure/candela_beacon/auto_deployed = locate(/obj/structure/candela_beacon) in edge_turf
	TEST_ASSERT_NOTNULL(auto_deployed, "Auto-deployed beacon must be placed on old_loc.")
	TEST_ASSERT_EQUAL(stack.handler.network, node.network, "Miner should stay linked via the newly auto-deployed beacon.")

	// 4. Manual right-click disconnect must suppress immediate auto-relink on subsequent movement.
	stack.handler.set_network(null, manual = TRUE)
	TEST_ASSERT_NULL(stack.handler.network, "Manual disconnect must clear network.")
	miner.forceMove(near_turf)
	SEND_SIGNAL(miner, COMSIG_MOB_CLIENT_MOVED, WEST, WEST, step_turf)
	TEST_ASSERT_NULL(stack.handler.network, "Manual disconnect must not auto-relink immediately on walk.")

	// Remove the intermediate auto-deployed beacon so far_turf (12 tiles from origin) is out of range.
	qdel(auto_deployed)

	// 5. Wearing an unlinked beacon out of range and walking into range must auto-link.
	var/mob/living/carbon/human/consistent/walker = allocate(/mob/living/carbon/human/consistent, far_turf)
	walker.equip_to_slot_or_del(new /obj/item/clothing/under/color/grey(walker), ITEM_SLOT_ICLOTHING)
	var/obj/item/stack/candela_beacon/ten/walker_stack = allocate(/obj/item/stack/candela_beacon/ten, far_turf)
	TEST_ASSERT(walker.equip_to_slot_if_possible(walker_stack, ITEM_SLOT_LPOCKET, disable_warning = TRUE), "Walker should equip beacon to pocket.")
	TEST_ASSERT_NULL(walker_stack.handler.network, "Beacon equipped far from any network starts unlinked.")
	walker.forceMove(near_turf)
	SEND_SIGNAL(walker, COMSIG_MOB_CLIENT_MOVED, WEST, WEST, far_turf)
	TEST_ASSERT_EQUAL(walker_stack.handler.network, node.network, "Walking into range while wearing unlinked beacon must auto-link.")

/datum/unit_test/gas_mixture_equalize_zero_heat_cap/Run()
	var/datum/gas_mixture/a = new(2500)
	var/datum/gas_mixture/b = new(2500)
	a.temperature = 300
	b.temperature = 250
	// Both mixtures are empty (heat_capacity == 0); equalize() must not trigger division by zero.
	a.equalize(b)
	TEST_ASSERT(isnum(a.temperature) && isnum(b.temperature), "equalize() on empty gas mixtures must keep numeric temperatures without division by zero.")
