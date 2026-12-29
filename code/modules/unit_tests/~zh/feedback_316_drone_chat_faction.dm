/// Regression tests for fb-316:
/// Upstream faction refactor (#94490) broke exact-match faction checks (`faction_check_atom(..., TRUE)`),
/// causing `:b` drone chat (`_alert_drones`) to deliver only to the speaking drone itself and ghosts,
/// while excluding all other same-faction drones. Also verifies `has_faction` / `has_ally` / `has_faction_or_allies`
/// with `match_all = TRUE`.

/datum/unit_test/feedback_316_drone_chat_faction

/datum/unit_test/feedback_316_drone_chat_faction/Run()
	var/mob/living/basic/drone/drone_a = allocate(/mob/living/basic/drone)
	var/mob/living/basic/drone/drone_b = allocate(/mob/living/basic/drone)
	var/mob/living/basic/drone/drone_syndi = allocate(/mob/living/basic/drone/syndrone)

	// Two normal station drones share the same cached faction list and each holds only its own REF in allies.
	// Exact faction match must succeed both with self and with another same-faction drone!
	TEST_ASSERT(drone_a.faction_check_atom(drone_a, exact_match = TRUE), "Drone must exact-match itself.")
	TEST_ASSERT(drone_a.faction_check_atom(drone_b, exact_match = TRUE), "Two normal drones must exact-match each other for drone_chat().")
	TEST_ASSERT(drone_b.faction_check_atom(drone_a, exact_match = TRUE), "Exact drone faction match must be symmetric.")

	// Syndicate drone must NOT exact-match a station drone.
	TEST_ASSERT(!drone_a.faction_check_atom(drone_syndi, exact_match = TRUE), "Station drone must not exact-match syndicate drone.")
	TEST_ASSERT(!drone_syndi.faction_check_atom(drone_a, exact_match = TRUE), "Syndicate drone must not exact-match station drone.")

	// Superset faction list must NOT exact-match in either direction.
	var/mob/living/basic/drone/drone_extra = allocate(/mob/living/basic/drone)
	drone_extra.add_faction(ROLE_SYNDICATE)
	TEST_ASSERT(!drone_a.faction_check_atom(drone_extra, exact_match = TRUE), "Subset faction must not exact-match superset faction.")
	TEST_ASSERT(!drone_extra.faction_check_atom(drone_a, exact_match = TRUE), "Superset faction must not exact-match subset faction.")

	// Extra non-self ally must break exact match in both directions.
	var/mob/living/basic/drone/drone_allied = allocate(/mob/living/basic/drone)
	drone_allied.add_ally("special_master")
	TEST_ASSERT(!drone_a.faction_check_atom(drone_allied, exact_match = TRUE), "Drone without extra ally must not exact-match drone with extra ally.")
	TEST_ASSERT(!drone_allied.faction_check_atom(drone_a, exact_match = TRUE), "Drone with extra ally must not exact-match drone without extra ally.")

	// Two factionless mobs with only their own self-REF ally must NOT exact-match.
	var/mob/living/carbon/human/consistent/h1 = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/h2 = allocate(/mob/living/carbon/human/consistent)
	h1.set_faction(null)
	h2.set_faction(null)
	TEST_ASSERT(!h1.faction_check_atom(h2, exact_match = TRUE), "Two factionless mobs with no shared allies must not exact-match.")

	// Verify has_faction / has_ally / has_faction_or_allies with match_all = TRUE.
	h1.set_faction(list(FACTION_NEUTRAL, FACTION_SILICON, FACTION_TURRET))
	h1.set_allies(list("ally_one", "ally_two"))
	TEST_ASSERT(h1.has_faction(list(FACTION_NEUTRAL, FACTION_SILICON), match_all = TRUE), "has_faction(match_all = TRUE) must match a subset of factions.")
	TEST_ASSERT(!h1.has_faction(list(FACTION_NEUTRAL, ROLE_SYNDICATE), match_all = TRUE), "has_faction(match_all = TRUE) must reject missing faction.")
	TEST_ASSERT(h1.has_ally(list("ally_one", "ally_two"), match_all = TRUE), "has_ally(match_all = TRUE) must match all listed allies.")
	TEST_ASSERT(!h1.has_ally(list("ally_one", "ally_three"), match_all = TRUE), "has_ally(match_all = TRUE) must reject missing ally.")
	TEST_ASSERT(h1.has_faction_or_allies(list(FACTION_NEUTRAL, FACTION_SILICON), list("ally_one"), match_all = TRUE), "has_faction_or_allies(match_all = TRUE) must succeed when all factions and allies are present.")
	TEST_ASSERT(!h1.has_faction_or_allies(list(FACTION_NEUTRAL, FACTION_SILICON), list("ally_missing"), match_all = TRUE), "has_faction_or_allies(match_all = TRUE) must fail when a required ally is missing.")
