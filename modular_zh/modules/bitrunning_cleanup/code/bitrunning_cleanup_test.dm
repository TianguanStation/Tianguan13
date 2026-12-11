/// The cleanup must release the reservation owned by this server on every reset.
/datum/unit_test/bitrunner_domain_reservation_cleanup/Run()
	var/obj/machinery/quantum_server/server = allocate(/obj/machinery/quantum_server)
	var/datum/lazy_template/virtual_domain/domain = locate(/datum/lazy_template/virtual_domain/test_only) in SSbitrunning.all_domains
	TEST_ASSERT_NOTNULL(domain, "The test domain is missing")
	var/datum/turf_reservation/other_reservation = allocate(/datum/turf_reservation)
	domain.reservations += other_reservation

	for(var/run_number in 1 to 2)
		var/datum/turf_reservation/reservation = SSmapping.request_turf_block_reservation(2, 2)
		TEST_ASSERT_NOTNULL(reservation, "Could not reserve the domain area on run [run_number]")
		var/turf/reserved_tile = reservation.reserved_turfs[1]
		domain.reservations += reservation
		server.generated_domain = domain
		server.domain_reservation = reservation

		server.scrub_vdom()

		TEST_ASSERT(QDELETED(reservation), "Run [run_number] left its reservation active")
		TEST_ASSERT(!(reserved_tile in SSmapping.used_turfs), "Run [run_number] left its tiles reserved")
		TEST_ASSERT(!(reservation in domain.reservations), "Run [run_number] kept a stale template reservation")
		TEST_ASSERT(!QDELETED(other_reservation) && (other_reservation in domain.reservations), "Cleanup released a different server's reservation")

	domain.reservations -= other_reservation

/// Small virtual domains (whose safehouses load via async modular_map_root) must wait for
/// the safehouse before load_map_items() runs and release goal signals cleanly across reuses.
/datum/unit_test/bitrunner_small_domain_safehouse_boot/Run()
	var/obj/machinery/quantum_server/server = allocate(/obj/machinery/quantum_server)
	server.points = 100

	for(var/domain_key in list("breeze_bay", "psyker_shuffle", "heretic_hunt", "test_only", "test_only"))
		TEST_ASSERT(server.load_domain(domain_key), "load_domain('[domain_key]') failed")
		TEST_ASSERT(!QDELETED(server.domain_reservation), "load_domain('[domain_key]') left a deleted reservation")
		TEST_ASSERT(!length(server.domain_reservation.pending_modular_roots), "load_domain('[domain_key]') returned before pending modular roots finished")
		TEST_ASSERT(server.load_map_items(), "load_map_items() failed for '[domain_key]'")
		TEST_ASSERT(server.load_mob_segments(), "load_mob_segments() failed for '[domain_key]'")
		TEST_ASSERT(length(server.exit_turfs) > 0, "load_map_items() found no exit turfs for '[domain_key]'")
		TEST_ASSERT(length(server.domain_goal_turfs) > 0, "load_map_items() found no goal turfs for '[domain_key]'")

		for(var/turf/tile as anything in server.exit_turfs)
			TEST_ASSERT_EQUAL(SSmapping.used_turfs[tile], server.domain_reservation, "Exit turf for '[domain_key]' was outside its reservation")
		for(var/turf/tile as anything in server.domain_goal_turfs)
			TEST_ASSERT_EQUAL(SSmapping.used_turfs[tile], server.domain_reservation, "Goal turf for '[domain_key]' was outside its reservation")

		for(var/obj/effect/landmark/bitrunning/landmark in GLOB.landmarks_list)
			if(istype(landmark, /obj/effect/landmark/bitrunning/crate_replacer) || istype(landmark, /obj/effect/landmark/bitrunning/permanent_exit))
				continue
			var/turf/landmark_turf = get_turf(landmark)
			TEST_ASSERT(!(landmark_turf && SSmapping.used_turfs[landmark_turf] == server.domain_reservation), "Leftover bitrunning landmark [landmark.type] inside '[domain_key]' reservation")

		var/datum/turf_reservation/previous_reservation = server.domain_reservation
		var/list/turf/reserved_copy = previous_reservation.reserved_turfs.Copy()
		server.scrub_vdom()
		TEST_ASSERT(QDELETED(previous_reservation), "scrub_vdom() did not delete reservation for '[domain_key]'")
		TEST_ASSERT(!length(server.domain_goal_turfs), "scrub_vdom() did not clear domain_goal_turfs for '[domain_key]'")
		for(var/obj/effect/landmark/bitrunning/landmark in GLOB.landmarks_list)
			TEST_ASSERT(!(get_turf(landmark) in reserved_copy), "scrub_vdom() left bitrunning landmark [landmark.type] on released '[domain_key]' turfs")

/// Orphan bitrunning landmarks outside the active domain reservation must never be consumed or deleted.
/datum/unit_test/bitrunner_orphan_landmark_isolation/Run()
	var/obj/effect/landmark/bitrunning/hololadder_spawn/orphan_exit = allocate(/obj/effect/landmark/bitrunning/hololadder_spawn)
	var/obj/effect/landmark/bitrunning/cache_goal_turf/orphan_goal = allocate(/obj/effect/landmark/bitrunning/cache_goal_turf)
	var/obj/effect/landmark/bitrunning/mob_segment/orphan_mob = allocate(/obj/effect/landmark/bitrunning/mob_segment)
	var/obj/machinery/quantum_server/server = allocate(/obj/machinery/quantum_server)
	server.points = 100

	TEST_ASSERT(server.load_domain("test_only"), "load_domain('test_only') failed with orphan landmarks present")
	TEST_ASSERT(server.load_map_items(), "load_map_items() failed with orphan landmarks present")
	TEST_ASSERT(server.load_mob_segments(), "load_mob_segments() failed with orphan landmarks present")
	TEST_ASSERT(!QDELETED(orphan_exit), "load_map_items() consumed an orphan hololadder_spawn")
	TEST_ASSERT(!QDELETED(orphan_goal), "load_map_items() consumed an orphan cache_goal_turf")
	TEST_ASSERT(!QDELETED(orphan_mob), "load_mob_segments() consumed an orphan mob_segment")
	TEST_ASSERT(!(run_loc_floor_bottom_left in server.exit_turfs), "Orphan exit turf leaked into server.exit_turfs")
	TEST_ASSERT(!(run_loc_floor_bottom_left in server.domain_goal_turfs), "Orphan goal turf leaked into server.domain_goal_turfs")

	var/datum/turf_reservation/reservation = server.domain_reservation
	server.scrub_vdom()
	TEST_ASSERT(QDELETED(reservation), "scrub_vdom() failed to release reservation")
	TEST_ASSERT(!QDELETED(orphan_exit) && !QDELETED(orphan_goal) && !QDELETED(orphan_mob), "scrub_vdom() deleted orphan landmarks outside its reservation")

/// Releasing a turf reservation while a modular_map_root is waiting on Master.map_loading
/// must cancel the root so it never loads onto released turfs after waking up.
/datum/unit_test/modular_map_root_cancelled_on_reservation_release/Run()
	var/datum/turf_reservation/reservation = SSmapping.request_turf_block_reservation(5, 5)
	TEST_ASSERT_NOTNULL(reservation, "Could not reserve 5x5 block")
	var/list/turf/reserved_copy = reservation.reserved_turfs.Copy()
	var/turf/spawn_turf = reservation.bottom_left_turfs[1]

	var/prev_map_loading = Master.map_loading
	Master.map_loading = TRUE
	world.preloader_setup(list("key" = "test_only"), /obj/modular_map_root/safehouse)
	var/obj/modular_map_root/safehouse/root = new /obj/modular_map_root/safehouse(spawn_turf)

	TEST_ASSERT(root in reservation.pending_modular_roots, "modular_map_root did not register into reservation.pending_modular_roots")

	qdel(reservation)
	TEST_ASSERT(QDELETED(root), "Releasing reservation did not cancel pending modular_map_root")

	Master.map_loading = prev_map_loading
	stoplag()
	stoplag()

	for(var/obj/effect/landmark/bitrunning/landmark in GLOB.landmarks_list)
		TEST_ASSERT(!(get_turf(landmark) in reserved_copy), "Cancelled modular_map_root still spawned [landmark.type] onto released reservation turfs")
