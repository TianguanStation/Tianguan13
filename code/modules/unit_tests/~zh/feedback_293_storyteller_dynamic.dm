/// Regression unit tests for Feedback Center fb-293:
/// - Storyteller executes admin-forced (force_next) and admin-scheduled roundstart events
///   even in Extended (disable_distribution) or halted mode, without rolling automatic events.
/// - Dynamic Panel disables roundstart ruleset listing/queuing and tier selection while
///   preserving midround/latejoin tools.

/datum/unit_test/feedback_293_storyteller_roundstart_and_dynamic_panel

/datum/unit_test/feedback_293_storyteller_roundstart_and_dynamic_panel/Run()
	var/datum/storyteller/orig_storyteller = SSgamemode.storyteller
	var/orig_halted = SSgamemode.storyteller_halted
	var/list/orig_points = SSgamemode.event_track_points.Copy()
	var/list/orig_forced = SSgamemode.forced_next_events.Copy()
	var/list/orig_scheduled = SSgamemode.scheduled_events.Copy()
	var/list/orig_running = SSevents.running.Copy()
	var/list/orig_queued = SSdynamic.queued_rulesets.Copy()
	var/datum/dynamic_tier/orig_tier = SSdynamic.current_tier

	var/datum/round_event_control/traitor_ctrl = SSgamemode.get_event_by_track_and_type(EVENT_TRACK_CREWSET, "/datum/round_event_control/antagonist/solo/traitor")
	var/datum/round_event_control/ling_ctrl = SSgamemode.get_event_by_track_and_type(EVENT_TRACK_CREWSET, "/datum/round_event_control/antagonist/solo/changeling")
	TEST_ASSERT_NOTNULL(traitor_ctrl, "Expected roundstart Traitor storyteller event control.")
	TEST_ASSERT_NOTNULL(ling_ctrl, "Expected roundstart Changeling storyteller event control.")

	var/datum/round_event_control/non_roundstart_ctrl
	for(var/datum/round_event_control/cand as anything in SSgamemode.event_pools[EVENT_TRACK_MUNDANE])
		if(!cand.roundstart)
			non_roundstart_ctrl = cand
			break
	TEST_ASSERT_NOTNULL(non_roundstart_ctrl, "Expected at least one non-roundstart mundane event control.")

	var/orig_traitor_occ = traitor_ctrl.occurrences
	var/orig_ling_occ = ling_ctrl.occurrences

	// 1. Extended storyteller: admin force_next + admin schedule roundstart events both run,
	//    non-roundstart forced event stays untouched, and automatic points remain 0.
	SSgamemode.set_storyteller(/datum/storyteller/extended, TRUE, "unit_test")
	SSgamemode.storyteller_halted = FALSE
	SSgamemode.forced_next_events.Cut()
	SSgamemode.scheduled_events.Cut()
	for(var/track in SSgamemode.event_tracks)
		SSgamemode.event_track_points[track] = 0

	SSgamemode.force_event(traitor_ctrl)
	SSgamemode.force_event(non_roundstart_ctrl)
	SSgamemode.schedule_event(ling_ctrl, 3 MINUTES, 0, passed_ignore = TRUE)

	SSgamemode.roll_pre_setup_points()
	SSgamemode.handle_pre_setup_roundstart_events()

	TEST_ASSERT_EQUAL(traitor_ctrl.occurrences, orig_traitor_occ + 1, "Extended mode must execute admin-forced roundstart event (fb-293).")
	TEST_ASSERT_EQUAL(ling_ctrl.occurrences, orig_ling_occ + 1, "Extended mode must execute admin-scheduled roundstart event (fb-293).")
	TEST_ASSERT_NULL(SSgamemode.forced_next_events[EVENT_TRACK_CREWSET], "Forced roundstart crewset event must be consumed after pre_setup.")
	TEST_ASSERT_EQUAL(SSgamemode.forced_next_events[EVENT_TRACK_MUNDANE], non_roundstart_ctrl, "Non-roundstart forced event must remain queued during pre_setup.")
	TEST_ASSERT_EQUAL(length(SSgamemode.scheduled_events), 0, "Scheduled roundstart event must be consumed during pre_setup.")
	TEST_ASSERT_EQUAL(SSgamemode.event_track_points[EVENT_TRACK_MAJOR], 0, "Extended mode must not distribute automatic track points.")

	// 2. Halted non-Extended storyteller (High Chaos): admin force_next roundstart event runs
	//    while automatic distribution remains suppressed.
	SSgamemode.set_storyteller(/datum/storyteller/high, TRUE, "unit_test")
	SSgamemode.storyteller_halted = TRUE
	SSgamemode.forced_next_events.Cut()
	for(var/track in SSgamemode.event_tracks)
		SSgamemode.event_track_points[track] = 0

	SSgamemode.force_event(traitor_ctrl)
	SSgamemode.roll_pre_setup_points()
	SSgamemode.handle_pre_setup_roundstart_events()

	TEST_ASSERT_EQUAL(traitor_ctrl.occurrences, orig_traitor_occ + 2, "Halted storyteller must still execute admin-forced roundstart event (fb-293).")
	TEST_ASSERT_NULL(SSgamemode.forced_next_events[EVENT_TRACK_CREWSET], "Forced roundstart event must be cleared when halted storyteller consumes it.")
	TEST_ASSERT_EQUAL(SSgamemode.event_track_points[EVENT_TRACK_MAJOR], 0, "Halted storyteller must not distribute automatic track points.")

	// 3. Empty Nuclear Operatives setup_minds guard must not runtime.
	var/datum/round_event/antagonist/team/nukie/empty_nukie = new(FALSE, null)
	SSevents.running -= empty_nukie
	TEST_ASSERT_EQUAL(empty_nukie.start(), FALSE, "Nukie start() with no setup_minds must safely return FALSE.")
	qdel(empty_nukie)

	// 4. Dynamic Panel omits ROUNDSTART rulesets and blocks roundstart queuing / set_tier,
	//    while preserving latejoin queuing.
	var/datum/dynamic_panel/panel = new()
	var/list/panel_data = panel.ui_data(null)
	var/list/all_rulesets = panel_data["all_rulesets"]
	TEST_ASSERT_NULL(all_rulesets[ROUNDSTART], "Dynamic Panel must not list ROUNDSTART rulesets (fb-293).")
	TEST_ASSERT_NOTNULL(all_rulesets[HEAVY_MIDROUND], "Dynamic Panel must still list HEAVY_MIDROUND rulesets.")
	TEST_ASSERT_NOTNULL(all_rulesets[LIGHT_MIDROUND], "Dynamic Panel must still list LIGHT_MIDROUND rulesets.")
	TEST_ASSERT_NOTNULL(all_rulesets[LATEJOIN], "Dynamic Panel must still list LATEJOIN rulesets.")

	var/datum/tgui/fake_ui = new(null, panel, "DynamicAdmin")
	var/queued_before = length(SSdynamic.queued_rulesets)
	panel.ui_act("add_queued_ruleset", list("ruleset_type" = "/datum/dynamic_ruleset/roundstart/traitor"), fake_ui, null)
	TEST_ASSERT_EQUAL(length(SSdynamic.queued_rulesets), queued_before, "Dynamic Panel must reject queueing ROUNDSTART rulesets (fb-293).")

	panel.ui_act("set_tier", list(), fake_ui, null)
	TEST_ASSERT_EQUAL(SSdynamic.current_tier, orig_tier, "Dynamic Panel set_tier must be disabled under Storyteller (fb-293).")

	panel.ui_act("add_queued_ruleset", list("ruleset_type" = "/datum/dynamic_ruleset/latejoin/traitor"), fake_ui, null)
	TEST_ASSERT_EQUAL(length(SSdynamic.queued_rulesets), queued_before + 1, "Dynamic Panel must still allow queueing LATEJOIN rulesets.")
	var/datum/dynamic_ruleset/added_latejoin = SSdynamic.queued_rulesets[length(SSdynamic.queued_rulesets)]
	SSdynamic.unqueue_ruleset(added_latejoin)
	qdel(added_latejoin)
	qdel(fake_ui)
	qdel(panel)

	// Clean up spawned test round_events & restore subsystem state
	for(var/datum/round_event/ev in SSevents.running - orig_running)
		ev.kill()
		qdel(ev)
	traitor_ctrl.occurrences = orig_traitor_occ
	ling_ctrl.occurrences = orig_ling_occ
	SSgamemode.storyteller = orig_storyteller
	SSgamemode.storyteller_halted = orig_halted
	SSgamemode.event_track_points = orig_points
	SSgamemode.forced_next_events = orig_forced
	SSgamemode.scheduled_events = orig_scheduled
	SSdynamic.queued_rulesets = orig_queued
	SSdynamic.current_tier = orig_tier
