/// Regression coverage for the pure-item portable command platform computer.
/datum/unit_test/tianguan_command_platform

/datum/unit_test/tianguan_command_platform/Run()
	var/mob/living/carbon/human/consistent/holder = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	var/obj/item/command_platform/tablet = allocate(/obj/item/command_platform, run_loc_floor_bottom_left)

	TEST_ASSERT(istype(tablet, /obj/item), "The command platform computer should be a pure item")
	TEST_ASSERT(!istype(tablet, /obj/machinery), "The command platform computer must not be machinery")
	TEST_ASSERT_EQUAL(tablet.w_class, WEIGHT_CLASS_NORMAL, "The command platform computer should be normal-sized and cannot fit a regular pocket")
	TEST_ASSERT(tablet.slot_flags & ITEM_SLOT_BELT, "The command platform computer should clip to a belt")
	TEST_ASSERT_EQUAL(tablet.max_integrity, 90, "The command platform computer should have repairable integrity")
	TEST_ASSERT_EQUAL(tablet.ui_state(holder), GLOB.hands_state, "The command platform computer should only be operable while held")
	TEST_ASSERT("Cotablet" in icon_states(tablet.icon), "The supplied cotablet icon should expose its Cotablet state")
	TEST_ASSERT(tablet in GLOB.tianguan_command_platform_consoles, "The command platform computer should register for incoming messages")
	TEST_ASSERT_NOTNULL(tablet.power_cell, "The command platform computer should start with a removable battery")
	TEST_ASSERT(istype(tablet.power_cell, /obj/item/stock_parts/power_store/cell/high), "The command platform computer should start with a high-capacity standard cell")
	TEST_ASSERT(tablet.power_cell in tablet, "The battery should be inserted in the terminal")

	TEST_ASSERT(!tablet.ui_open, "No window should be open before use")
	TEST_ASSERT(tablet.get_uplink_failure_reason(), "Without mocked infrastructure the runtime test map should report no station uplink")
	tablet.tianguan_unit_test_uplink_override = TRUE
	TEST_ASSERT(tablet.has_station_uplink(), "The unit-test override should satisfy the infrastructure gate for UI interaction tests")

	holder.put_in_active_hand(tablet)
	TEST_ASSERT(holder.is_holding(tablet), "The holder should be holding the command platform computer")
	var/datum/tgui/test_ui = new /datum/tgui(holder, tablet, "CommunicationsConsole")
	TEST_ASSERT(tablet.ui_act("toggleAuthentication", list(), test_ui, null), "Logging in through ui_act should be handled")
	TEST_ASSERT(!tablet.authenticated, "Without a command ID the portable login should be denied")
	var/obj/item/card/id/advanced/gold/captains_spare/captain_id = allocate(/obj/item/card/id/advanced/gold/captains_spare)
	holder.equip_to_slot(captain_id, ITEM_SLOT_ID)
	TEST_ASSERT(tablet.ui_act("toggleAuthentication", list(), test_ui, null), "Logging in with a carried ID should be handled")
	TEST_ASSERT(tablet.authenticated, "A carried command ID should be accepted for login")
	TEST_ASSERT_NOTNULL(tablet.authorize_name, "Login should record the authorizing name")
	TEST_ASSERT(ACCESS_CAPTAIN in captain_id.access, "The test ID should contain captain access")

	var/list/data = tablet.ui_data(holder)
	TEST_ASSERT(data["authenticated"], "The TGUI payload should report the authenticated session")
	TEST_ASSERT(data["hasConnection"], "The terminal should report uplink after the test infrastructure override")
	TEST_ASSERT(data["isPortable"], "The TGUI payload should identify this as a portable terminal")
	TEST_ASSERT_EQUAL(data["batteryPercent"], 100, "A fresh high cell should show a full battery percentage")
	TEST_ASSERT(!data["canBuyShuttles"], "Portable terminals must not be able to buy replacement shuttles")
	TEST_ASSERT(!data["canRequestNuke"], "Portable terminals must not request nuclear codes")
	TEST_ASSERT(!data["canSendToSectors"], "Portable terminals must not send cross-server messages")
	TEST_ASSERT(data["canSetAlertLevel"], "A carried captain ID should unlock restricted alert-level UI")

	TEST_ASSERT(tablet.ui_act("setState", list("state" = "messages"), test_ui, null), "Changing to the messages page should be handled")
	TEST_ASSERT_EQUAL(tablet.current_page, "messages", "The messages page should become active")
	tablet.messages = list(new /datum/comm_message("Test message", "Test content"))
	TEST_ASSERT(tablet.ui_act("deleteMessage", list("message" = 1), test_ui, null), "Deleting a message should be handled")
	TEST_ASSERT_EQUAL(length(tablet.messages), 0, "The selected message should be removed")
	TEST_ASSERT(tablet.ui_act("setState", list("state" = "main"), test_ui, null), "Returning to the main page should be handled")
	TEST_ASSERT_EQUAL(tablet.current_page, "main", "The main page should become active again")

	tablet.ui_open = TRUE
	tablet.current_user = holder
	holder.dropItemToGround(tablet, force = TRUE)
	TEST_ASSERT(!tablet.authenticated, "Dropping the terminal should clear authentication")
	TEST_ASSERT_EQUAL(tablet.authorize_name, null, "Dropping the terminal should erase the authorizer name")
	TEST_ASSERT_EQUAL(tablet.authorize_access, null, "Dropping the terminal should erase cached access")
	TEST_ASSERT(!tablet.ui_open, "Dropping the terminal should end its UI session")
	TEST_ASSERT_EQUAL(tablet.current_user, null, "Dropping the terminal should release its active user")

	holder.put_in_active_hand(tablet)
	TEST_ASSERT(tablet.ui_act("toggleAuthentication", list(), test_ui, null), "Logging in again should be handled after re-equipping the ID")
	TEST_ASSERT(tablet.authenticated, "The carrier should be able to log in again after retrieving the terminal")
	tablet.ui_open = TRUE
	tablet.current_user = holder
	tablet.ui_close(holder)
	TEST_ASSERT(!tablet.authenticated, "Closing the UI should clear authentication")
	TEST_ASSERT(!tablet.ui_open, "Closing the UI should clear the open flag")

	TEST_ASSERT(tablet.ui_act("toggleAuthentication", list(), test_ui, null), "Logging in for the power and battery checks should be handled")
	tablet.ui_open = TRUE
	tablet.current_user = holder
	var/charge_before_drain = tablet.power_cell.charge
	tablet.screen_drain_tick()
	TEST_ASSERT(tablet.power_cell.charge < charge_before_drain, "An open screen should drain standby power each second")
	tablet.ui_open = FALSE
	tablet.current_user = null

	tablet.power_cell.charge = tablet.power_cell.maxcharge * 0.05
	var/emergency_access_before = GLOB.emergency_access
	TEST_ASSERT(tablet.ui_act("toggleEmergencyAccess", list(), test_ui, null), "The low-battery emergency-access click should be handled safely")
	TEST_ASSERT_EQUAL(GLOB.emergency_access, emergency_access_before, "A high-privilege action must not execute without enough battery")
	tablet.power_cell.charge = tablet.power_cell.maxcharge

	var/obj/item/screwdriver/screwdriver = allocate(/obj/item/screwdriver)
	var/obj/item/stock_parts/power_store/cell/removed_cell = tablet.power_cell
	TEST_ASSERT(tablet.screwdriver_act(holder, screwdriver) == ITEM_INTERACT_SUCCESS, "A screwdriver should open the battery compartment and eject the cell")
	TEST_ASSERT_EQUAL(tablet.power_cell, null, "The ejected cell should no longer be installed")
	TEST_ASSERT(!tablet.authenticated, "Removing the battery should clear authentication")
	TEST_ASSERT(tablet.item_interaction(holder, removed_cell, list()) == ITEM_INTERACT_SUCCESS, "The removed cell should be insertable again")
	TEST_ASSERT_EQUAL(tablet.power_cell, removed_cell, "The reinserted cell should become the installed battery")
	TEST_ASSERT_EQUAL(removed_cell.charge, removed_cell.maxcharge, "The reinstalled cell should retain its charge")

	var/obj/item/command_platform/valid_receiver = allocate(/obj/item/command_platform, run_loc_floor_bottom_left)
	valid_receiver.tianguan_unit_test_uplink_override = TRUE
	var/obj/item/command_platform/orphan = allocate(/obj/item/command_platform)
	orphan.loc = null
	TEST_ASSERT_EQUAL(orphan.loc, null, "An unplaced terminal should be in nullspace for this test")
	var/list/valid_messages_before = islist(valid_receiver.messages) ? valid_receiver.messages.Copy() : list()
	TEST_ASSERT_EQUAL(orphan.messages, null, "A newly created nullspace terminal should have no received messages")
	var/datum/comm_message/test_message = new("Command platform test", "Message delivery test", list("OK"))
	GLOB.communications_controller.send_message(test_message, print = FALSE)
	TEST_ASSERT_EQUAL(orphan.messages, null, "A nullspace terminal must be skipped safely and receive no messages")
	TEST_ASSERT(islist(valid_receiver.messages) && length(valid_receiver.messages) == length(valid_messages_before) + 1, "A valid second terminal should still receive the message after a nullspace terminal is skipped")

	var/obj/item/command_platform/light_emp = allocate(/obj/item/command_platform, run_loc_floor_bottom_left)
	light_emp.tianguan_unit_test_uplink_override = TRUE
	light_emp.authenticated = TRUE
	light_emp.authorize_name = "test"
	var/light_emp_charge_before = light_emp.power_cell.charge
	light_emp.emp_act(EMP_LIGHT)
	TEST_ASSERT(!light_emp.authenticated, "A light EMP should clear the login")
	TEST_ASSERT(light_emp.disabled_until > world.time, "A light EMP should impose a temporary lockout")
	TEST_ASSERT(light_emp.power_cell.charge < light_emp_charge_before, "A light EMP should drain battery charge")

	var/obj/item/command_platform/heavy_emp = allocate(/obj/item/command_platform, run_loc_floor_bottom_left)
	heavy_emp.tianguan_unit_test_uplink_override = TRUE
	heavy_emp.emp_act(EMP_HEAVY)
	TEST_ASSERT_EQUAL(heavy_emp.power_cell.charge, 0, "A heavy EMP should empty the battery")
	TEST_ASSERT(heavy_emp.get_integrity() < heavy_emp.max_integrity, "A heavy EMP should damage the terminal chassis")

	var/obj/item/command_platform/emag_target = allocate(/obj/item/command_platform, run_loc_floor_bottom_left)
	emag_target.tianguan_unit_test_uplink_override = TRUE
	emag_target.authenticated = TRUE
	emag_target.authorize_name = "test"
	TEST_ASSERT(emag_target.emag_act(holder, null), "EMAG should still interact with the portable terminal")
	TEST_ASSERT(!emag_target.authenticated, "EMAG should clear the session")
	TEST_ASSERT(emag_target.disabled_until > world.time, "EMAG should lock the terminal out instead of granting captain access")
	TEST_ASSERT(emag_target.power_cell.charge < emag_target.power_cell.maxcharge, "EMAG should drain some battery")

	var/obj/structure/closet/secure_closet/captains/captain_locker = allocate(/obj/structure/closet/secure_closet/captains, get_step(run_loc_floor_bottom_left, EAST))
	captain_locker.PopulateContents()
	TEST_ASSERT_NOTNULL(locate(/obj/item/command_platform) in captain_locker, "The captain's locker should contain a command platform computer by default")
