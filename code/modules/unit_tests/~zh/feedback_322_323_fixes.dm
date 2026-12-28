/// Regression unit tests for Feedback Center fixes:
/// - #322: Widescreen / pixel-offset autofire range check (automatic_fire & ranged_mob_full_auto)
/// - #323: Per-button overlay tracking in action_item_overlay for multi-viewer action buttons

/datum/unit_test/feedback_322_autofire_widescreen_view

/datum/unit_test/feedback_322_autofire_widescreen_view/Run()
	var/turf/bl = run_loc_floor_bottom_left
	var/cx = clamp(bl.x + 2, 13, world.maxx - 13)
	var/cy = clamp(bl.y + 2, 10, world.maxy - 10)
	var/turf/center = locate(cx, cy, bl.z)
	TEST_ASSERT_NOTNULL(center, "Expected valid center turf.")

	var/mob/living/carbon/human/consistent/shooter = allocate(/mob/living/carbon/human/consistent, center)
	var/datum/client_interface/mock_client = new()
	mock_client.mob = shooter
	mock_client.view = WIDESCREEN_VIEWPORT_SIZE
	shooter.mock_client = mock_client

	var/turf/right_8 = locate(cx + 8, cy, bl.z)
	var/turf/right_10 = locate(cx + 10, cy, bl.z)
	var/turf/right_11 = locate(cx + 11, cy, bl.z)
	var/turf/right_12 = locate(cx + 12, cy, bl.z)
	var/turf/left_10 = locate(cx - 10, cy, bl.z)
	var/turf/left_11 = locate(cx - 11, cy, bl.z)
	var/turf/up_7 = locate(cx, cy + 7, bl.z)
	var/turf/up_8 = locate(cx, cy + 8, bl.z)

	// 1. Widescreen 21x15 (+/-10 horizontal, +/-7 vertical)
	TEST_ASSERT(in_client_view_range(shooter, right_8, mock_client), "dx=+8 must be in 21x15 view range (#322).")
	TEST_ASSERT(in_client_view_range(shooter, right_10, mock_client), "dx=+10 must be in 21x15 view range (#322).")
	TEST_ASSERT(in_client_view_range(shooter, left_10, mock_client), "dx=-10 must be in 21x15 view range (#322).")
	TEST_ASSERT(in_client_view_range(shooter, up_7, mock_client), "dy=+7 must be in 21x15 view range (#322).")
	TEST_ASSERT(!in_client_view_range(shooter, right_11, mock_client), "dx=+11 must be out of unshifted 21x15 view range.")
	TEST_ASSERT(!in_client_view_range(shooter, left_11, mock_client), "dx=-11 must be out of unshifted 21x15 view range.")
	TEST_ASSERT(!in_client_view_range(shooter, up_8, mock_client), "dy=+8 must be out of unshifted 21x15 view range.")

	// 2. Sub-tile step_x/step_y camera shift expands the shifted edge by 1 tile
	shooter.step_x = 15
	TEST_ASSERT(in_client_view_range(shooter, right_11, mock_client), "dx=+11 must be reachable when step_x=+15 (#322).")
	TEST_ASSERT(!in_client_view_range(shooter, left_11, mock_client), "dx=-11 must remain outside when step_x=+15.")
	shooter.step_x = -16
	TEST_ASSERT(in_client_view_range(shooter, left_11, mock_client), "dx=-11 must be reachable when step_x=-16 (#322).")
	shooter.step_x = 0
	shooter.step_y = 15
	TEST_ASSERT(in_client_view_range(shooter, up_8, mock_client), "dy=+8 must be reachable when step_y=+15 (#322).")
	shooter.step_y = 0

	// 3. Square 15x15 viewport (+/-7)
	mock_client.view = SQUARE_VIEWPORT_SIZE
	TEST_ASSERT(!in_client_view_range(shooter, right_8, mock_client), "dx=+8 must be outside 15x15 view range.")
	TEST_ASSERT(in_client_view_range(shooter, up_7, mock_client), "dy=+7 must be inside 15x15 view range.")
	mock_client.view = WIDESCREEN_VIEWPORT_SIZE

	// 4. L6 SAW automatic_fire component firing at dx=+10 and dx=-10 on 21x15
	var/obj/item/gun/ballistic/automatic/l6_saw/unrestricted/saw = allocate(/obj/item/gun/ballistic/automatic/l6_saw/unrestricted, center)
	var/datum/component/gun_safety/safety = saw.GetComponent(/datum/component/gun_safety)
	if(safety)
		safety.safety_currently_on = FALSE
	TEST_ASSERT(shooter.put_in_active_hand(saw), "Shooter must be able to hold the L6 SAW.")

	var/datum/component/automatic_fire/autofire = saw.GetComponent(/datum/component/automatic_fire)
	TEST_ASSERT_NOTNULL(autofire, "L6 SAW must carry /datum/component/automatic_fire.")

	autofire.shooter = shooter
	autofire.autofire_stat = AUTOFIRE_STAT_FIRING
	saw.RegisterSignal(saw, COMSIG_AUTOFIRE_SHOT, TYPE_PROC_REF(/obj/item/gun, do_autofire), override = TRUE)

	autofire.target = right_10
	autofire.target_loc = right_10
	COOLDOWN_RESET(autofire, next_shot_cd)
	TEST_ASSERT(autofire.process_shot(), "L6 SAW autofire must fire at far right target dx=+10 on 21x15 (#322).")
	TEST_ASSERT_EQUAL(autofire.autofire_stat, AUTOFIRE_STAT_FIRING, "L6 SAW must stay firing after dx=+10 shot (#322).")

	autofire.target = left_10
	autofire.target_loc = left_10
	COOLDOWN_RESET(autofire, next_shot_cd)
	saw.fire_cd = FALSE
	TEST_ASSERT(autofire.process_shot(), "L6 SAW autofire must fire at far left target dx=-10 on 21x15 (#322).")

	// Blind shooter should still be able to autofire within their viewport, matching manual gun firing
	shooter.sight |= BLIND
	autofire.target = right_10
	autofire.target_loc = right_10
	COOLDOWN_RESET(autofire, next_shot_cd)
	saw.fire_cd = FALSE
	TEST_ASSERT(autofire.process_shot(), "Blind shooter must still be able to autofire within viewport (#322).")
	shooter.sight &= ~BLIND

	// Out-of-viewport target stops autofiring cleanly
	autofire.target = right_12
	autofire.target_loc = right_12
	COOLDOWN_RESET(autofire, next_shot_cd)
	saw.fire_cd = FALSE
	TEST_ASSERT(!autofire.process_shot(), "Target outside viewport (dx=+12) must stop autofiring.")
	TEST_ASSERT_EQUAL(autofire.autofire_stat, AUTOFIRE_STAT_ALERT, "Stopped autofire must transition back to AUTOFIRE_STAT_ALERT.")

	// Entering a container stops autofiring cleanly
	var/obj/structure/closet/locker = allocate(/obj/structure/closet, center)
	shooter.forceMove(locker)
	autofire.autofire_stat = AUTOFIRE_STAT_FIRING
	autofire.target = right_8
	autofire.target_loc = right_8
	COOLDOWN_RESET(autofire, next_shot_cd)
	saw.fire_cd = FALSE
	TEST_ASSERT(!autofire.process_shot(), "Shooter inside a container must stop autofiring.")
	TEST_ASSERT_EQUAL(autofire.autofire_stat, AUTOFIRE_STAT_ALERT, "Container check must stop autofire.")
	shooter.forceMove(center)

	saw.UnregisterSignal(saw, COMSIG_AUTOFIRE_SHOT)
	autofire.autofire_off()

	// 5. ranged_mob_full_auto component also respects 21x15 widescreen view range
	var/datum/component/ranged_mob_full_auto/mob_autofire = shooter.AddComponent(/datum/component/ranged_mob_full_auto)
	mob_autofire.is_firing = TRUE
	mob_autofire.set_target(right_10)
	mob_autofire.target_loc = right_10
	COOLDOWN_RESET(mob_autofire, next_shot_cooldown)
	TEST_ASSERT(mob_autofire.try_shooting(), "ranged_mob_full_auto must fire at dx=+10 on 21x15 (#322).")
	mob_autofire.set_target(right_12)
	mob_autofire.target_loc = right_12
	COOLDOWN_RESET(mob_autofire, next_shot_cooldown)
	TEST_ASSERT(!mob_autofire.try_shooting(), "ranged_mob_full_auto must stop firing at dx=+12 outside 21x15.")
	qdel(mob_autofire)

	mock_client.mob = null
	shooter.mock_client = null
	qdel(mock_client)

/datum/unit_test/feedback_323_action_item_overlay_multi_viewer

/datum/unit_test/feedback_323_action_item_overlay_multi_viewer/Run()
	var/mob/living/carbon/human/consistent/owner = allocate(/mob/living/carbon/human/consistent)
	var/datum/client_interface/owner_client = new()
	owner_client.mob = owner
	owner.mock_client = owner_client
	owner.set_hud_used(new owner.hud_type(owner))

	var/mob/dead/observer/ghost = allocate(/mob/dead/observer)
	var/datum/client_interface/ghost_client = new()
	ghost_client.mob = ghost
	ghost.mock_client = ghost_client
	ghost.set_hud_used(new ghost.hud_type(ghost))

	var/obj/item/clothing/mask/breath/mask = allocate(/obj/item/clothing/mask/breath)
	TEST_ASSERT(owner.equip_to_slot_if_possible(mask, ITEM_SLOT_MASK, disable_warning = TRUE), "Owner must equip breath mask.")

	var/datum/action/item_action/adjust/adjust_action = locate(/datum/action/item_action/adjust) in mask.actions
	TEST_ASSERT_NOTNULL(adjust_action, "Breath mask must have an adjust item action.")

	var/datum/component/action_item_overlay/overlay_comp = adjust_action.GetComponent(/datum/component/action_item_overlay)
	TEST_ASSERT_NOTNULL(overlay_comp, "Adjust item action must carry /datum/component/action_item_overlay.")

	// Show action to a second viewer (simulating an observing ghost) so viewers has 2 buttons
	adjust_action.GiveAction(ghost)
	var/atom/movable/screen/movable/action_button/owner_button = adjust_action.viewers[owner.hud_used]
	var/atom/movable/screen/movable/action_button/ghost_button = adjust_action.viewers[ghost.hud_used]
	TEST_ASSERT_NOTNULL(owner_button, "Owner must have an action_button.")
	TEST_ASSERT_NOTNULL(ghost_button, "Observer must have an action_button.")
	TEST_ASSERT_NOTEQUAL(owner_button, ghost_button, "Owner and observer must have distinct action_button instances.")
	TEST_ASSERT_EQUAL(length(overlay_comp.applied_appearances), 2, "Component must track applied overlays for both buttons (#323).")

	// Verify initial state ("breath"): exactly 1 mask overlay on each button
	TEST_ASSERT_EQUAL(length(owner_button.overlays), 1, "Owner button must start with exactly 1 overlay.")
	TEST_ASSERT_EQUAL(length(ghost_button.overlays), 1, "Observer button must start with exactly 1 overlay.")
	var/mutable_appearance/owner_ov = owner_button.overlays[1]
	var/mutable_appearance/ghost_ov = ghost_button.overlays[1]
	TEST_ASSERT_EQUAL(owner_ov.icon_state, "breath", "Owner button overlay must initially be breath.")
	TEST_ASSERT_EQUAL(ghost_ov.icon_state, "breath", "Observer button overlay must initially be breath.")

	// Toggle mask up ("breath" -> "breath_up"): neither button may accumulate stacked overlays
	TEST_ASSERT(mask.adjust_visor(owner), "adjust_visor must succeed.")
	TEST_ASSERT_EQUAL(mask.icon_state, "breath_up", "Mask icon_state must toggle to breath_up.")
	TEST_ASSERT_EQUAL(length(owner_button.overlays), 1, "Owner button must still have exactly 1 overlay after toggling up (#323).")
	TEST_ASSERT_EQUAL(length(ghost_button.overlays), 1, "Observer button must still have exactly 1 overlay after toggling up (#323).")
	owner_ov = owner_button.overlays[1]
	ghost_ov = ghost_button.overlays[1]
	TEST_ASSERT_EQUAL(owner_ov.icon_state, "breath_up", "Owner button overlay must update to breath_up (#323).")
	TEST_ASSERT_EQUAL(ghost_ov.icon_state, "breath_up", "Observer button overlay must update to breath_up (#323).")

	// Toggle mask back down ("breath_up" -> "breath")
	TEST_ASSERT(mask.adjust_visor(owner), "Second adjust_visor must succeed.")
	TEST_ASSERT_EQUAL(mask.icon_state, "breath", "Mask icon_state must toggle back to breath.")
	TEST_ASSERT_EQUAL(length(owner_button.overlays), 1, "Owner button must have exactly 1 overlay after toggling down (#323).")
	TEST_ASSERT_EQUAL(length(ghost_button.overlays), 1, "Observer button must have exactly 1 overlay after toggling down (#323).")
	owner_ov = owner_button.overlays[1]
	ghost_ov = ghost_button.overlays[1]
	TEST_ASSERT_EQUAL(owner_ov.icon_state, "breath", "Owner button overlay must update back to breath (#323).")
	TEST_ASSERT_EQUAL(ghost_ov.icon_state, "breath", "Observer button overlay must update back to breath (#323).")

	// Icon-state-only updates (update_icon(UPDATE_ICON_STATE)) must also refresh action_item_overlay on all buttons
	mask.up = TRUE
	mask.update_icon(UPDATE_ICON_STATE)
	TEST_ASSERT_EQUAL(length(owner_button.overlays), 1, "Owner button must keep 1 overlay on UPDATE_ICON_STATE-only refresh (#323).")
	TEST_ASSERT_EQUAL(length(ghost_button.overlays), 1, "Observer button must keep 1 overlay on UPDATE_ICON_STATE-only refresh (#323).")
	owner_ov = owner_button.overlays[1]
	ghost_ov = ghost_button.overlays[1]
	TEST_ASSERT_EQUAL(owner_ov.icon_state, "breath_up", "Owner button overlay must refresh to breath_up on UPDATE_ICON_STATE.")
	TEST_ASSERT_EQUAL(ghost_ov.icon_state, "breath_up", "Observer button overlay must refresh to breath_up on UPDATE_ICON_STATE.")

	// Hiding observer's button must remove its entry from applied_appearances (no dangling ref)
	adjust_action.HideFrom(ghost)
	TEST_ASSERT_EQUAL(length(overlay_comp.applied_appearances), 1, "Deleting observer button must clear its applied_appearances entry (#323).")

	// Deleting the overlay component while the action stays alive must strip the remaining button's overlay
	qdel(overlay_comp)
	TEST_ASSERT_EQUAL(length(owner_button.overlays), 0, "Deleting action_item_overlay must cut its overlay from remaining buttons (#323).")

	owner_client.mob = null
	owner.mock_client = null
	qdel(owner_client)
	ghost_client.mob = null
	ghost.mock_client = null
	qdel(ghost_client)
