/// Regression coverage for the pure-item portable command platform computer.
/datum/unit_test/tianguan_command_platform

/datum/unit_test/tianguan_command_platform/Run()
	var/mob/living/carbon/human/consistent/holder = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	var/obj/item/command_platform/tablet = allocate(/obj/item/command_platform, run_loc_floor_bottom_left)

	TEST_ASSERT(istype(tablet, /obj/item), "The command platform computer should be a pure item")
	TEST_ASSERT(!istype(tablet, /obj/machinery), "The command platform computer must not be machinery")
	TEST_ASSERT_EQUAL(tablet.w_class, WEIGHT_CLASS_NORMAL, "The command platform computer should be normal-sized and cannot fit a regular pocket")
	TEST_ASSERT(tablet.slot_flags & ITEM_SLOT_BELT, "The command platform computer should clip to a belt")
	TEST_ASSERT(tablet.obj_flags & CAN_BE_HIT, "The command platform computer should be damageable by melee attacks and mobs")
	TEST_ASSERT_EQUAL(tablet.max_integrity, 90, "The command platform computer should have repairable integrity")
	TEST_ASSERT_EQUAL(tablet.worn_icon_state, "tablet", "The command platform computer should use an existing belt worn-icon state")
	TEST_ASSERT("tablet" in icon_states('icons/mob/clothing/belt.dmi'), "The tablet worn-icon state should exist in belt.dmi")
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
	TEST_ASSERT(data["batteryInstalled"], "A fresh terminal should report its installed battery")
	TEST_ASSERT(!data["canBuyShuttles"], "Portable terminals must not be able to buy replacement shuttles")
	TEST_ASSERT(!data["canRecallShuttles"], "Portable terminals must not call or recall the emergency shuttle")
	TEST_ASSERT(!data["canRequestNuke"], "Portable terminals must not request nuclear codes")
	TEST_ASSERT(!data["canSendToSectors"], "Portable terminals must not send cross-server messages")
	TEST_ASSERT_EQUAL(data["canSetAlertLevel"], "NO_SWIPE_NEEDED", "A carried captain ID should unlock direct alert-level changes without a swipe confirmation")
	TEST_ASSERT(istext(data["shuttleCanEvacOrFailReason"]) && findtext(data["shuttleCanEvacOrFailReason"], "固定通讯台"), "The portable shuttle button should explain that the bridge console is required")

	// Invalid alert-level values must be rejected before do_after/set_level rather than crashing the server.
	var/security_before = SSsecurity_level.get_current_level_as_number()
	TEST_ASSERT(tablet.ui_act("changeSecurityLevel", list("newSecurityLevel" = "definitely-not-a-level"), test_ui, null), "An invalid alert-level request should be handled safely")
	TEST_ASSERT_EQUAL(SSsecurity_level.get_current_level_as_number(), security_before, "An invalid alert-level request must not change the alert level")

	// Portable terminals must not call or recall the shuttle even with a valid-looking reason string.
	var/shuttle_mode_before = SSshuttle.emergency.mode
	var/shuttle_calls_before = SSshuttle.emergencyCallAmount
	TEST_ASSERT(tablet.ui_act("callShuttle", list("reason" = "A valid length shuttle reason"), test_ui, null), "Portable shuttle-call actions should be explicitly rejected")
	TEST_ASSERT_EQUAL(SSshuttle.emergency.mode, shuttle_mode_before, "A rejected portable shuttle call must not start an evacuation")
	TEST_ASSERT_EQUAL(SSshuttle.emergencyCallAmount, shuttle_calls_before, "A rejected portable shuttle call must not register an emergency call")
	TEST_ASSERT(tablet.ui_act("recallShuttle", list(), test_ui, null), "Portable shuttle-recall actions should be explicitly rejected")
	TEST_ASSERT_EQUAL(SSshuttle.emergency.mode, shuttle_mode_before, "A rejected portable shuttle recall must not change the emergency shuttle")

	TEST_ASSERT(tablet.ui_act("setState", list("state" = "messages"), test_ui, null), "Changing to the messages page should be handled")
	TEST_ASSERT_EQUAL(tablet.current_page, "messages", "The messages page should become active")
	tablet.messages = list(new /datum/comm_message("Test message", "Test content"))
	TEST_ASSERT(tablet.ui_act("deleteMessage", list("message" = 1), test_ui, null), "Deleting a message should be handled")
	TEST_ASSERT_EQUAL(length(tablet.messages), 0, "The selected message should be removed")

	// Replying without a possible answer in range or without a callback must fail safely.
	var/datum/comm_message/reply_message = new /datum/comm_message("Reply test", "Test content", list("Yes", "No"))
	tablet.messages = list(reply_message)
	TEST_ASSERT(tablet.ui_act("answerMessage", list("answer" = 3, "message" = 1), test_ui, null), "An out-of-range answer should be handled safely")
	TEST_ASSERT(!reply_message.answered, "An out-of-range answer must not mark the message answered")
	TEST_ASSERT(tablet.ui_act("answerMessage", list("answer" = 1, "message" = 99), test_ui, null), "An out-of-range message index should be handled safely")
	TEST_ASSERT(tablet.ui_act("answerMessage", list("answer" = 0, "message" = 1), test_ui, null), "A zero answer index should be handled safely")
	TEST_ASSERT(!reply_message.answered, "Invalid answer indices must leave the message unanswered")
	TEST_ASSERT(tablet.ui_act("answerMessage", list("answer" = 1, "message" = 1), test_ui, null), "A valid answer with a null callback should be handled safely")
	TEST_ASSERT_EQUAL(reply_message.answered, 1, "A valid answer should mark the message answered even when no callback was supplied")
	TEST_ASSERT(tablet.ui_act("setState", list("state" = "main"), test_ui, null), "Returning to the main page should be handled")
	TEST_ASSERT_EQUAL(tablet.current_page, "main", "The main page should become active again")

	// A held ID is valid, but an ID swallowed into the stomach must not be found by the slot-only lookup.
	var/mob/living/carbon/human/consistent/held_holder = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	var/obj/item/card/id/advanced/gold/captains_spare/held_id = allocate(/obj/item/card/id/advanced/gold/captains_spare)
	held_holder.put_in_hands(held_id)
	TEST_ASSERT(held_holder.is_holding(held_id), "The test ID should be held in a hand")
	TEST_ASSERT_EQUAL(tablet.get_carried_id(held_holder, ACCESS_CAPTAIN), held_id, "A held captain ID should satisfy the carried-ID check")
	var/mob/living/carbon/human/consistent/stomach_holder = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	var/obj/item/card/id/advanced/gold/captains_spare/stomach_id = allocate(/obj/item/card/id/advanced/gold/captains_spare)
	var/obj/item/organ/stomach/stomach = stomach_holder.get_organ_slot(ORGAN_SLOT_STOMACH)
	TEST_ASSERT_NOTNULL(stomach, "The test human should have a stomach")
	stomach_id.forceMove(stomach_holder)
	stomach.stomach_contents += stomach_id
	TEST_ASSERT_NULL(tablet.get_carried_id(stomach_holder, ACCESS_CAPTAIN), "An ID card swallowed into the stomach must not satisfy the carried-ID check")
	TEST_ASSERT(stomach_id in stomach_holder.get_all_contents_type(/obj/item/card/id), "The swallowed card should still be visible to the old full-content scan, proving the regression case")

	tablet.ui_open = TRUE
	tablet.current_user = holder
	tablet.start_screen_drain()
	holder.dropItemToGround(tablet, force = TRUE)
	TEST_ASSERT(!tablet.authenticated, "Dropping the terminal should clear authentication")
	TEST_ASSERT_EQUAL(tablet.authorize_name, null, "Dropping the terminal should erase the authorizer name")
	TEST_ASSERT_EQUAL(tablet.authorize_access, null, "Dropping the terminal should erase cached access")
	TEST_ASSERT(!tablet.ui_open, "Dropping the terminal should end its UI session")
	TEST_ASSERT_EQUAL(tablet.current_user, null, "Dropping the terminal should release its active user")
	TEST_ASSERT_NULL(tablet.screen_drain_timer, "Dropping the terminal should stop its standby power drain")

	holder.put_in_active_hand(tablet)
	TEST_ASSERT(tablet.ui_act("toggleAuthentication", list(), test_ui, null), "Logging in again should be handled after re-equipping the ID")
	TEST_ASSERT(tablet.authenticated, "The carrier should be able to log in again after retrieving the terminal")
	tablet.ui_open = TRUE
	tablet.current_user = holder
	tablet.start_screen_drain()
	tablet.ui_close(holder)
	TEST_ASSERT(!tablet.authenticated, "Closing the UI should clear authentication")
	TEST_ASSERT(!tablet.ui_open, "Closing the UI should clear the open flag")
	TEST_ASSERT_NULL(tablet.screen_drain_timer, "Closing the UI should stop its standby power drain")

	TEST_ASSERT(tablet.ui_act("toggleAuthentication", list(), test_ui, null), "Logging in for the power and battery checks should be handled")
	tablet.ui_open = TRUE
	tablet.current_user = holder
	var/obj/item/stock_parts/power_store/cell/main_cell = tablet.get_cell()
	var/charge_before_drain = main_cell.charge
	tablet.screen_drain_tick()
	TEST_ASSERT_EQUAL(round(charge_before_drain - main_cell.charge), round(STANDARD_CELL_CHARGE * 0.002), "An open screen should drain the fixed standby power each second")
	tablet.ui_open = FALSE
	tablet.current_user = null

	// A low charge must still gate actions, and a small 1.2 kJ cell must not be able to pay a fixed 1.5 kJ cost just by being full.
	main_cell.charge = STANDARD_CELL_CHARGE * 0.05
	var/emergency_access_before = GLOB.emergency_access
	TEST_ASSERT(tablet.ui_act("toggleEmergencyAccess", list(), test_ui, null), "The low-battery emergency-access click should be handled safely")
	TEST_ASSERT_EQUAL(GLOB.emergency_access, emergency_access_before, "A high-privilege action must not execute without enough battery")
	main_cell.charge = main_cell.maxcharge

	var/obj/item/command_platform/small_tablet = allocate(/obj/item/command_platform, run_loc_floor_bottom_left)
	qdel(small_tablet.power_cell)
	small_tablet.power_cell = null
	var/obj/item/stock_parts/power_store/cell/emergency_light/small_cell = new /obj/item/stock_parts/power_store/cell/emergency_light(small_tablet)
	small_tablet.power_cell = small_cell
	small_cell.charge = small_cell.maxcharge
	TEST_ASSERT_EQUAL(round(small_cell.maxcharge), round(STANDARD_CELL_CHARGE * 0.12), "The miniature emergency-light cell should have its expected 1.2 kJ capacity")
	TEST_ASSERT(!small_tablet.can_afford_energy(STANDARD_CELL_CHARGE * 0.15), "A full 1.2 kJ cell must not afford a fixed 1.5 kJ command")
	TEST_ASSERT(!small_tablet.spend_energy(STANDARD_CELL_CHARGE * 0.15), "Spending a fixed command cost must fail on insufficient charge")
	TEST_ASSERT_EQUAL(small_cell.charge, small_cell.maxcharge, "A failed fixed-cost payment must not partially drain the cell")
	TEST_ASSERT(tablet.can_afford_energy(STANDARD_CELL_CHARGE * 0.15), "The installed high-capacity cell should still afford a fixed 1.5 kJ command")

	// Infinite cells should report 100% and never produce NaN arithmetic.
	var/obj/item/command_platform/infinite_tablet = allocate(/obj/item/command_platform, run_loc_floor_bottom_left)
	qdel(infinite_tablet.power_cell)
	infinite_tablet.power_cell = null
	var/obj/item/stock_parts/power_store/cell/infinite/infinite_cell = new /obj/item/stock_parts/power_store/cell/infinite(infinite_tablet)
	infinite_tablet.power_cell = infinite_cell
	TEST_ASSERT_EQUAL(infinite_tablet.get_battery_percent(), 100, "An infinite-capacity cell should display 100% battery")
	TEST_ASSERT(infinite_tablet.can_afford_energy(STANDARD_CELL_CHARGE * 0.15), "An infinite-capacity cell should afford fixed command costs")
	TEST_ASSERT(infinite_tablet.spend_energy(STANDARD_CELL_CHARGE * 0.15), "Spending a fixed cost from an infinite-capacity cell should succeed")
	TEST_ASSERT(infinite_cell.charge >= INFINITY, "Using an infinite-capacity cell must keep its large INFINITY charge rather than draining it")
	TEST_ASSERT(!isnan(infinite_cell.charge), "Using an infinite-capacity cell must not produce NaN arithmetic")

	// Destroying the installed cell must clear the slot instead of leaving a dead reference behind.
	var/obj/item/command_platform/qdel_tablet = allocate(/obj/item/command_platform, run_loc_floor_bottom_left)
	var/obj/item/stock_parts/power_store/cell/qdel_cell = qdel_tablet.get_cell()
	qdel(qdel_cell)
	TEST_ASSERT_NULL(qdel_tablet.power_cell, "Deleting the installed cell should clear the terminal's battery slot reference")
	TEST_ASSERT_NULL(qdel_tablet.get_cell(), "The terminal should no longer report a deleted cell as installed")

	// A cell that self-destructs while supplying power must not let the action continue or lock the battery compartment.
	var/obj/item/command_platform/exploding_tablet = allocate(/obj/item/command_platform, run_loc_floor_bottom_left)
	qdel(exploding_tablet.power_cell)
	exploding_tablet.power_cell = null
	var/obj/item/stock_parts/power_store/cell/tianguan_test_exploding/exploding_cell = new /obj/item/stock_parts/power_store/cell/tianguan_test_exploding(exploding_tablet)
	exploding_tablet.power_cell = exploding_cell
	exploding_tablet.authenticated = TRUE
	exploding_tablet.ui_open = TRUE
	exploding_tablet.current_user = holder
	exploding_tablet.start_screen_drain()
	TEST_ASSERT_NOTNULL(exploding_tablet.screen_drain_timer, "The self-destruct check should start with an active standby timer")
	TEST_ASSERT(!exploding_tablet.spend_energy(STANDARD_CELL_CHARGE * 0.15), "A cell that returns zero used charge must not pay for an action")
	TEST_ASSERT_NULL(exploding_tablet.power_cell, "A self-destructing cell should clear its slot reference")
	TEST_ASSERT_NULL(exploding_tablet.get_cell(), "The terminal should report an empty slot after its cell self-destructs")
	TEST_ASSERT(!exploding_tablet.authenticated, "A self-destructing cell should end the authenticated session")
	TEST_ASSERT(!exploding_tablet.ui_open, "A self-destructing cell should close the UI session")
	TEST_ASSERT_NULL(exploding_tablet.current_user, "A self-destructing cell should release the active user")
	TEST_ASSERT_NULL(exploding_tablet.screen_drain_timer, "A self-destructing cell should stop the standby drain")
	var/obj/item/stock_parts/power_store/cell/high/replacement_cell = allocate(/obj/item/stock_parts/power_store/cell/high)
	TEST_ASSERT(exploding_tablet.item_interaction(holder, replacement_cell, list()) == ITEM_INTERACT_SUCCESS, "The emptied battery compartment should accept a new cell")
	TEST_ASSERT_EQUAL(exploding_tablet.get_cell(), replacement_cell, "The replacement cell should become the installed battery")

	var/obj/item/screwdriver/screwdriver = allocate(/obj/item/screwdriver)
	var/obj/item/stock_parts/power_store/cell/removed_cell = tablet.get_cell()
	TEST_ASSERT(tablet.screwdriver_act(holder, screwdriver) == ITEM_INTERACT_SUCCESS, "A screwdriver should open the battery compartment and eject the cell")
	TEST_ASSERT_NULL(tablet.get_cell(), "The ejected cell should no longer be installed")
	TEST_ASSERT_NULL(tablet.power_cell, "The ejected cell slot should be cleared")
	TEST_ASSERT(!tablet.authenticated, "Removing the battery should clear authentication")
	TEST_ASSERT(tablet.item_interaction(holder, removed_cell, list()) == ITEM_INTERACT_SUCCESS, "The removed cell should be insertable again")
	TEST_ASSERT_EQUAL(tablet.get_cell(), removed_cell, "The reinserted cell should become the installed battery")
	TEST_ASSERT_EQUAL(removed_cell.charge, removed_cell.maxcharge, "The reinstalled cell should retain its charge")

	var/obj/item/command_platform/valid_receiver = allocate(/obj/item/command_platform, run_loc_floor_bottom_left)
	valid_receiver.tianguan_unit_test_uplink_override = TRUE
	var/obj/item/command_platform/no_uplink_receiver = allocate(/obj/item/command_platform, run_loc_floor_bottom_left)
	TEST_ASSERT(!no_uplink_receiver.can_receive_comm_message(), "A terminal on the runtime test map without a station uplink must not receive messages")
	var/obj/item/command_platform/orphan = allocate(/obj/item/command_platform)
	orphan.loc = null
	TEST_ASSERT_EQUAL(orphan.loc, null, "An unplaced terminal should be in nullspace for this test")
	var/list/valid_messages_before = islist(valid_receiver.messages) ? valid_receiver.messages.Copy() : list()
	TEST_ASSERT_EQUAL(orphan.messages, null, "A newly created nullspace terminal should have no received messages")
	var/datum/comm_message/test_message = new("Command platform test", "Message delivery test", list("OK"))
	GLOB.communications_controller.send_message(test_message, print = FALSE)
	TEST_ASSERT_EQUAL(orphan.messages, null, "A nullspace terminal must be skipped safely and receive no messages")
	TEST_ASSERT_EQUAL(no_uplink_receiver.messages, null, "A terminal without a valid station uplink must be skipped by message delivery")
	TEST_ASSERT(islist(valid_receiver.messages) && length(valid_receiver.messages) == length(valid_messages_before) + 1, "A valid second terminal should still receive the message after a nullspace terminal is skipped")

	// EMP/EMAG interference must also prevent incoming messages, matching the station uplink gate.
	valid_receiver.disabled_until = world.time + 60 SECONDS
	var/messages_before_locked_send = length(valid_receiver.messages)
	var/datum/comm_message/locked_message = new("Locked test", "This message should not arrive", list("OK"))
	GLOB.communications_controller.send_message(locked_message, print = FALSE)
	TEST_ASSERT_EQUAL(length(valid_receiver.messages), messages_before_locked_send, "An EMP/EMAG-locked terminal must not receive messages")
	valid_receiver.disabled_until = 0

	// TGUI session lifecycle: a mob transfer must close the window, clear the session and stop the drain.
	holder.equip_to_slot(captain_id, ITEM_SLOT_ID)
	TEST_ASSERT(tablet.ui_act("toggleAuthentication", list(), test_ui, null), "Logging in for the TGUI transfer checks should be handled")
	TEST_ASSERT(tablet.authenticated, "The carrier should be logged in before the transfer check")
	var/mob/living/carbon/human/consistent/new_holder = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	var/datum/tgui/ui_to_transfer = new /datum/tgui(holder, tablet, "CommunicationsConsole")
	tablet.ui_open = TRUE
	tablet.current_user = holder
	tablet.start_screen_drain()
	TEST_ASSERT_NOTNULL(tablet.screen_drain_timer, "The transfer check should start with an active standby timer")
	TEST_ASSERT(tablet.ui_user_transferred(holder, new_holder, ui_to_transfer), "A mob transfer should be handled by closing the portable UI")
	TEST_ASSERT(!tablet.authenticated, "A mob transfer should clear authentication")
	TEST_ASSERT(!tablet.ui_open, "A mob transfer should clear the open flag")
	TEST_ASSERT_NULL(tablet.current_user, "A mob transfer should release the active user")
	TEST_ASSERT_NULL(tablet.screen_drain_timer, "A mob transfer should stop the standby drain")
	var/datum/tgui/clientless_ui = new /datum/tgui(holder, tablet, "CommunicationsConsole")
	tablet.ui_interact(holder, clientless_ui)
	TEST_ASSERT(clientless_ui.closing, "ui_interact must close the UI instead of returning early when its holder has no client")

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

/// Test cell that deletes itself while supplying power, like a rigged/corrupted cell exploding on use().
/obj/item/stock_parts/power_store/cell/tianguan_test_exploding

/obj/item/stock_parts/power_store/cell/tianguan_test_exploding/use(used, force = FALSE)
	qdel(src)
	return 0
