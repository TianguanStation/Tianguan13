/// Regression guard for shared/global/interned list aliasing and in-place mutation bugs.
/datum/unit_test/global_list_immutability

/datum/unit_test/global_list_immutability/proc/assert_string_lists_integrity(phase)
	for(var/key in GLOB.string_lists)
		var/list/cached = GLOB.string_lists[key]
		if(!islist(cached))
			TEST_FAIL("GLOB.string_lists\[[key]\] is not a list ([phase]).")
			continue
		var/joined = cached.Join("-")
		if(joined != key)
			TEST_FAIL("GLOB.string_lists\[[key]\] was mutated in-place to \[[joined]\] ([phase]).")

/datum/unit_test/global_list_immutability/proc/cleanup_spawn_turf(turf/spawn_at, list/cached_contents)
	var/list/extra = spawn_at.contents - cached_contents
	for(var/atom/thing as anything in extra)
		if(!QDELETED(thing))
			qdel(thing, force = TRUE)
		thing = null

/datum/unit_test/global_list_immutability/Run()
	assert_string_lists_integrity("baseline")

	var/list/watched_globals = list(
		"GLOB.personal_carry_allowed" = GLOB.personal_carry_allowed,
		"GLOB.colonist_suit_allowed" = GLOB.colonist_suit_allowed,
		"GLOB.security_vest_allowed" = GLOB.security_vest_allowed,
		"GLOB.detective_vest_allowed" = GLOB.detective_vest_allowed,
		"GLOB.mining_suit_allowed" = GLOB.mining_suit_allowed,
		"GLOB.autodrobe_costumes_items" = GLOB.autodrobe_costumes_items,
		"GLOB.autodrobe_supernatural_items" = GLOB.autodrobe_supernatural_items,
		"GLOB.autodrobe_entretainers_items" = GLOB.autodrobe_entretainers_items,
		"GLOB.autodrobe_fancy_items" = GLOB.autodrobe_fancy_items,
		"GLOB.autodrobe_animal_items" = GLOB.autodrobe_animal_items,
		"GLOB.autodrobe_service_items" = GLOB.autodrobe_service_items,
		"GLOB.autodrobe_other_items" = GLOB.autodrobe_other_items,
		"GLOB.autodrobe_premium_items" = GLOB.autodrobe_premium_items,
		"GLOB.autodrobe_contraband_items" = GLOB.autodrobe_contraband_items,
		"GLOB.oddity_loot" = GLOB.oddity_loot,
	)

	var/list/snapshots = list()
	for(var/glob_name in watched_globals)
		var/list/target_list = watched_globals[glob_name]
		TEST_ASSERT(islist(target_list), "Expected [glob_name] to be initialized as a list.")
		snapshots[glob_name] = target_list.Copy()

	var/turf/spawn_at = run_loc_floor_bottom_left
	var/list/cached_contents = spawn_at.contents.Copy()

	// 1. Spawn all non-abstract suits (covers frontier_colonist & loadout variants, armor, berserker, etc.)
	var/list/suit_types = valid_subtypesof(/obj/item/clothing/suit) - uncreatables
	for(var/obj/item/clothing/suit/suit_type as anything in suit_types)
		var/obj/item/clothing/suit/suit = new suit_type(spawn_at)
		if(!QDELETED(suit))
			if(islist(suit.allowed))
				if(suit.allowed == GLOB.personal_carry_allowed)
					TEST_FAIL("[suit_type] aliased allowed directly to GLOB.personal_carry_allowed.")
				if(suit.allowed == GLOB.colonist_suit_allowed)
					TEST_FAIL("[suit_type] aliased allowed directly to GLOB.colonist_suit_allowed.")
				if(istype(suit, /obj/item/clothing/suit/armor))
					if(suit.allowed == GLOB.security_vest_allowed)
						TEST_FAIL("[suit_type] aliased allowed directly to GLOB.security_vest_allowed.")
					if(suit.allowed == GLOB.detective_vest_allowed)
						TEST_FAIL("[suit_type] aliased allowed directly to GLOB.detective_vest_allowed.")
				if(istype(suit, /obj/item/clothing/suit/hooded/berserker))
					if(suit.allowed == GLOB.mining_suit_allowed)
						TEST_FAIL("[suit_type] aliased allowed directly to GLOB.mining_suit_allowed.")
			qdel(suit, force = TRUE)
		suit = null
	cleanup_spawn_turf(spawn_at, cached_contents)

	// Explicitly verify frontier_colonist and its loadout variants preserve intended allowed items without aliasing.
	var/obj/item/clothing/suit/jacket/frontier_colonist/colonist_coat = allocate(/obj/item/clothing/suit/jacket/frontier_colonist, spawn_at)
	TEST_ASSERT(colonist_coat.allowed != GLOB.personal_carry_allowed, "frontier_colonist must not alias GLOB.personal_carry_allowed.")
	TEST_ASSERT(colonist_coat.allowed != GLOB.colonist_suit_allowed, "frontier_colonist must not alias GLOB.colonist_suit_allowed.")
	TEST_ASSERT(/obj/item/gun in colonist_coat.allowed, "frontier_colonist should allow colonist_suit_allowed items.")
	TEST_ASSERT(/obj/item/gun/ballistic/automatic/pistol in colonist_coat.allowed, "frontier_colonist should allow personal_carry_allowed items.")

	var/obj/item/clothing/suit/jacket/frontier_colonist/loadout/colonist_loadout = allocate(/obj/item/clothing/suit/jacket/frontier_colonist/loadout, spawn_at)
	TEST_ASSERT(islist(colonist_loadout.allowed) && !length(colonist_loadout.allowed), "frontier_colonist/loadout should clear its own allowed list without mutating globals.")

	var/obj/item/clothing/suit/frontier_colonist_flak/colonist_flak = allocate(/obj/item/clothing/suit/frontier_colonist_flak, spawn_at)
	TEST_ASSERT(colonist_flak.allowed != GLOB.colonist_suit_allowed, "frontier_colonist_flak must not alias GLOB.colonist_suit_allowed.")
	TEST_ASSERT(deep_compare_list(colonist_flak.allowed, GLOB.colonist_suit_allowed), "frontier_colonist_flak should contain a copy of GLOB.colonist_suit_allowed.")

	// Verify armorkit copies target_allowed instead of aliasing GLOB.security_vest_allowed.
	var/mob/living/carbon/human/consistent/tester = allocate(/mob/living/carbon/human/consistent, spawn_at)
	var/obj/item/clothing/suit/jacket/bomber/bomber = allocate(/obj/item/clothing/suit/jacket/bomber, spawn_at)
	var/obj/item/armorkit/kit = allocate(/obj/item/armorkit, spawn_at)
	TEST_ASSERT_EQUAL(kit.interact_with_atom(bomber, tester), ITEM_INTERACT_SUCCESS, "armorkit should apply to bomber jacket.")
	TEST_ASSERT(bomber.allowed != GLOB.security_vest_allowed, "armorkit must not alias suit.allowed directly to GLOB.security_vest_allowed.")
	TEST_ASSERT(deep_compare_list(bomber.allowed, GLOB.security_vest_allowed), "armorkit should copy GLOB.security_vest_allowed onto target suit.")

	// 2. Spawn all non-abstract glasses (covers modular_skyrat prescription HUD glasses)
	var/list/glasses_types = valid_subtypesof(/obj/item/clothing/glasses) - uncreatables
	for(var/obj/item/clothing/glasses/glasses_type as anything in glasses_types)
		var/obj/item/clothing/glasses/glasses = new glasses_type(spawn_at)
		if(!QDELETED(glasses))
			qdel(glasses, force = TRUE)
		glasses = null
	cleanup_spawn_turf(spawn_at, cached_contents)
	assert_string_lists_integrity("after spawning all glasses")

	// 3. Exercise department_order.set_linked_department() and verify string_list(list(ACCESS_COMMAND)) is intact.
	var/obj/machinery/modular_computer/preset/cargochat/security/order_console = allocate(/obj/machinery/modular_computer/preset/cargochat/security, spawn_at)
	var/datum/computer_file/program/department_order/order_program = order_console.cpu?.find_file_by_name("dept_order")
	TEST_ASSERT_NOTNULL(order_program, "Expected dept_order program on cargochat security console.")
	for(var/dept_type in list(
		/datum/job_department/engineering,
		/datum/job_department/medical,
		/datum/job_department/science,
		/datum/job_department/security,
		/datum/job_department/service,
		/datum/job_department/command,
	))
		order_program.set_linked_department(dept_type)
	var/datum/computer_file/program/card_mod/fresh_card_program = new()
	TEST_ASSERT(deep_compare_list(fresh_card_program.download_access, list(ACCESS_COMMAND)), "department_order.set_linked_department() must not mutate the interned ACCESS_COMMAND download_access list.")
	qdel(fresh_card_program)
	assert_string_lists_integrity("after department_order.set_linked_department()")

	// 4. Spawn AutoDrobe vendors (and any subtypes)
	var/list/autodrobe_types = valid_typesof(/obj/machinery/vending/autodrobe) - uncreatables
	for(var/obj/machinery/vending/autodrobe/vendor_type as anything in autodrobe_types)
		var/obj/machinery/vending/autodrobe/vendor = new vendor_type(spawn_at)
		if(!QDELETED(vendor))
			if(vendor.premium == GLOB.autodrobe_premium_items)
				TEST_FAIL("[vendor_type] aliased premium directly to GLOB.autodrobe_premium_items.")
			if(vendor.contraband == GLOB.autodrobe_contraband_items)
				TEST_FAIL("[vendor_type] aliased contraband directly to GLOB.autodrobe_contraband_items.")
			for(var/list/category in vendor.product_categories)
				var/list/cat_products = category["products"]
				if(cat_products == GLOB.autodrobe_costumes_items \
					|| cat_products == GLOB.autodrobe_supernatural_items \
					|| cat_products == GLOB.autodrobe_entretainers_items \
					|| cat_products == GLOB.autodrobe_fancy_items \
					|| cat_products == GLOB.autodrobe_animal_items \
					|| cat_products == GLOB.autodrobe_service_items \
					|| cat_products == GLOB.autodrobe_other_items)
					TEST_FAIL("[vendor_type] aliased category [category["name"]] products directly to a global autodrobe list.")
			qdel(vendor, force = TRUE)
		vendor = null
	cleanup_spawn_turf(spawn_at, cached_contents)

	// 5. Spawn odd_safe random spawner (and any subtypes)
	var/list/odd_safe_types = valid_typesof(/obj/effect/spawner/random/burgerstation/loot/odd_safe) - uncreatables
	for(var/obj/effect/spawner/random/burgerstation/loot/odd_safe/spawner_type as anything in odd_safe_types)
		var/obj/effect/spawner/random/burgerstation/loot/odd_safe/spawner = new spawner_type(spawn_at)
		if(!QDELETED(spawner))
			if(spawner.loot == GLOB.oddity_loot)
				TEST_FAIL("[spawner_type] aliased loot directly to GLOB.oddity_loot.")
			qdel(spawner, force = TRUE)
		spawner = null
	cleanup_spawn_turf(spawn_at, cached_contents)

	// 6. Verify none of the watched global lists changed (keys, order, or associated values).
	for(var/glob_name in watched_globals)
		var/list/before = snapshots[glob_name]
		var/list/after = watched_globals[glob_name]
		if(!deep_compare_list(before, after))
			TEST_FAIL("[glob_name] was mutated during initialization tests (len before=[length(before)], after=[length(after)]).")
