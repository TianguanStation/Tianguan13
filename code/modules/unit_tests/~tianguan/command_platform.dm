/// Regression coverage for the handheld command platform computer and its embedded communications console.
/datum/unit_test/tianguan_command_platform

/datum/unit_test/tianguan_command_platform/Run()
	var/mob/living/carbon/human/consistent/holder = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	var/obj/item/command_platform/tablet = allocate(/obj/item/command_platform, run_loc_floor_bottom_left)

	TEST_ASSERT(istype(tablet, /obj/item), "The command platform computer should be an item")
	TEST_ASSERT_EQUAL(tablet.w_class, WEIGHT_CLASS_SMALL, "The command platform computer should be a small item")
	TEST_ASSERT(tablet.slot_flags & ITEM_SLOT_BELT, "The command platform computer should be small enough to clip to a belt")
	TEST_ASSERT_NOTNULL(tablet.internal_console, "The item should create an embedded communications console core")
	TEST_ASSERT(istype(tablet.internal_console, /obj/machinery/computer/communications), "The embedded core should reuse the communications console implementation")
	TEST_ASSERT("Cotablet" in icon_states(tablet.icon), "The supplied cotablet icon should expose its Cotablet state")

	TEST_ASSERT_EQUAL(get_turf(tablet.internal_console), get_turf(tablet), "The embedded console should resolve to the same turf as the carried item")
	TEST_ASSERT(!(tablet.internal_console in GLOB.shuttle_caller_list), "The embedded core must not count as a station communications console for auto-evac")
	TEST_ASSERT(tablet.internal_console in GLOB.tianguan_command_platform_consoles, "The embedded core should be registered for portable message delivery")

	holder.put_in_active_hand(tablet)
	TEST_ASSERT_EQUAL(holder.get_active_held_item(), tablet, "The command platform computer should be held in the active hand")
	TEST_ASSERT(holder.contains(tablet.internal_console), "The carrier should recursively contain the embedded console")
	var/obj/machinery/computer/communications/reference_console = allocate(/obj/machinery/computer/communications, run_loc_floor_bottom_left)
	TEST_ASSERT_EQUAL(tablet.internal_console.has_communication(), reference_console.has_communication(), "The portable core should follow the same station/centcom connection rule as a regular communications console")
	qdel(reference_console)

	var/list/static_data = tablet.internal_console.ui_static_data(holder)
	TEST_ASSERT("callShuttleReasonMinLength" in static_data, "The embedded console should expose the communications console static TGUI data")
	var/list/data = tablet.internal_console.ui_data(holder)
	TEST_ASSERT(!!data["hasConnection"] == !!tablet.internal_console.has_communication(), "The embedded console should report the same connection state as the regular console rule")

	// The unit-test map is not on a station/centcom z-level, so use the console’s legitimate syndicate bypass for the delivery test.
	tablet.internal_console.syndicate = TRUE
	var/list/messages_before = islist(tablet.internal_console.messages) ? tablet.internal_console.messages.Copy() : list()
	var/datum/comm_message/test_message = new("Command platform test", "Message delivery test", list("OK"))
	GLOB.communications_controller.send_message(test_message, print = FALSE)
	TEST_ASSERT(islist(tablet.internal_console.messages) && length(tablet.internal_console.messages) == length(messages_before) + 1, "Incoming communications messages should also be delivered to the portable console")

	var/obj/structure/closet/secure_closet/captains/captain_locker = allocate(/obj/structure/closet/secure_closet/captains, get_step(run_loc_floor_bottom_left, EAST))
	captain_locker.PopulateContents()
	TEST_ASSERT_NOTNULL(locate(/obj/item/command_platform) in captain_locker, "The captain's locker should contain a command platform computer by default")
