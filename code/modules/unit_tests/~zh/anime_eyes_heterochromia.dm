/datum/unit_test/anime_eyes_heterochromia/Run()
	var/mob/living/carbon/human/subject = allocate(/mob/living/carbon/human/consistent)
	var/obj/item/bodypart/head/head = subject.get_bodypart(BODY_ZONE_HEAD)
	var/obj/item/organ/eyes/eyes = subject.get_organ_slot(ORGAN_SLOT_EYES)
	TEST_ASSERT_NOTNULL(head, "Consistent human should have a head.")
	TEST_ASSERT_NOTNULL(eyes, "Consistent human should have eyes.")

	var/marking_name = /datum/body_marking/bubber/anime_inner::name
	LAZYINITLIST(subject.dna.species.body_markings)
	LAZYINITLIST(subject.dna.species.body_markings[BODY_ZONE_HEAD])
	subject.dna.species.body_markings[BODY_ZONE_HEAD][marking_name] = list("#abcdef", FALSE)

	subject.eye_color_heterochromatic = FALSE
	subject.eye_color_left = "#112233"
	subject.eye_color_right = "#445566"
	eyes.eye_color_left = "#112233"
	eyes.eye_color_right = "#445566"
	eyes.refresh(subject, call_update = FALSE)
	subject.update_body_parts(TRUE)

	var/non_hetero_key = head.get_cache_key()
	var/found_unsplit_before = FALSE
	for(var/mutable_appearance/overlay as anything in head.get_limb_icon(dropped = FALSE))
		if(overlay.icon_state == "eyesinner_head" && overlay.plane == FLOAT_PLANE)
			found_unsplit_before = TRUE
			break
	TEST_ASSERT(found_unsplit_before, "Non-heterochromatic anime eyes should draw the unsplit eyesinner_head marking on the head limb.")

	var/found_anime_overlay_before = FALSE
	for(var/mutable_appearance/overlay as anything in head.get_eye_overlays())
		if(overlay.icon_state == "eyesinner_head_l" || overlay.icon_state == "eyesinner_head_r")
			found_anime_overlay_before = TRUE
			break
	TEST_ASSERT(!found_anime_overlay_before, "Non-heterochromatic anime eyes should not emit split anime eye overlays.")

	subject.eye_color_heterochromatic = TRUE
	eyes.refresh(subject, call_update = TRUE)
	subject.update_eyes(refresh = FALSE)

	var/hetero_key = head.get_cache_key()
	TEST_ASSERT_NOTEQUAL(hetero_key, non_hetero_key, "Toggling heterochromia with Anime Eyes (Inner) must change the head limb icon cache key.")

	var/found_unsplit_after = FALSE
	for(var/mutable_appearance/overlay as anything in head.get_limb_icon(dropped = FALSE))
		if(overlay.icon_state == "eyesinner_head")
			found_unsplit_after = TRUE
			break
	TEST_ASSERT(!found_unsplit_after, "Heterochromatic anime eyes must suppress the unsplit eyesinner_head body marking.")

	var/mutable_appearance/upper_left
	var/mutable_appearance/upper_right
	var/mutable_appearance/anime_left
	var/mutable_appearance/anime_right
	for(var/mutable_appearance/overlay as anything in head.get_eye_overlays())
		if(overlay.plane != FLOAT_PLANE)
			continue
		if(overlay.icon_state == "[eyes.eye_icon_state]_l" && overlay.icon == eyes.eye_icon)
			upper_left = overlay
		else if(overlay.icon_state == "[eyes.eye_icon_state]_r" && overlay.icon == eyes.eye_icon)
			upper_right = overlay
		else if(overlay.icon_state == "eyesinner_head_l" && overlay.icon == 'modular_zubbers/icons/customization/body_markings/markings.dmi')
			anime_left = overlay
		else if(overlay.icon_state == "eyesinner_head_r" && overlay.icon == 'modular_zubbers/icons/customization/body_markings/markings.dmi')
			anime_right = overlay

	TEST_ASSERT_NOTNULL(upper_left, "Heterochromatic anime eyes must keep the upper left eye overlay (eyes_l).")
	TEST_ASSERT_NOTNULL(upper_right, "Heterochromatic anime eyes must keep the upper right eye overlay (eyes_r).")
	TEST_ASSERT_NOTNULL(anime_left, "Heterochromatic anime eyes must emit the lower left anime overlay (eyesinner_head_l).")
	TEST_ASSERT_NOTNULL(anime_right, "Heterochromatic anime eyes must emit the lower right anime overlay (eyesinner_head_r).")
	TEST_ASSERT_EQUAL(upper_left.color, "#112233", "Upper left eye overlay should use the left eye color.")
	TEST_ASSERT_EQUAL(upper_right.color, "#445566", "Upper right eye overlay should use the right eye color.")
	TEST_ASSERT_EQUAL(anime_left.color, "#112233", "Lower left anime eye overlay should use the left eye color.")
	TEST_ASSERT_EQUAL(anime_right.color, "#445566", "Lower right anime eye overlay should use the right eye color.")

	ADD_TRAIT(subject, TRAIT_KNOCKEDOUT, "anime_eyes_test")
	var/mutable_appearance/ko_upper_left
	var/mutable_appearance/ko_upper_right
	var/mutable_appearance/ko_anime_left
	var/mutable_appearance/ko_anime_right
	for(var/mutable_appearance/overlay as anything in head.get_eye_overlays())
		if(overlay.plane != FLOAT_PLANE)
			continue
		if(overlay.icon_state == "[eyes.eye_icon_state]_l" && overlay.icon == eyes.eye_icon)
			ko_upper_left = overlay
		else if(overlay.icon_state == "[eyes.eye_icon_state]_r" && overlay.icon == eyes.eye_icon)
			ko_upper_right = overlay
		else if(overlay.icon_state == "eyesinner_head_l")
			ko_anime_left = overlay
		else if(overlay.icon_state == "eyesinner_head_r")
			ko_anime_right = overlay

	TEST_ASSERT_NOTNULL(ko_upper_left, "Unconscious eye overlays must keep eyes_l.")
	TEST_ASSERT_NOTNULL(ko_anime_left, "Unconscious eye overlays must keep eyesinner_head_l.")
	TEST_ASSERT_EQUAL(ko_anime_left.color, ko_upper_left.color, "Unconscious lower left anime iris should match closed eyelid color.")
	TEST_ASSERT_EQUAL(ko_anime_right.color, ko_upper_right.color, "Unconscious lower right anime iris should match closed eyelid color.")
	TEST_ASSERT_NOTEQUAL(ko_anime_left.color, "#112233", "Unconscious anime eye color should switch to the eyelid tint.")

/datum/unit_test/super_conduct_map_edge/Run()
	var/turf/edge_turf = locate(1, 2, run_loc_floor_bottom_left.z)
	TEST_ASSERT_NOTNULL(edge_turf, "Test z-level should have a west border turf.")
	TEST_ASSERT_NULL(get_step(edge_turf, WEST), "West border turf should have no west neighbor.")

	var/old_type = edge_turf.type
	var/list/saved_conductivity = list()
	for(var/dir in GLOB.cardinals)
		var/turf/neighbor = get_step(edge_turf, dir)
		if(neighbor)
			saved_conductivity[neighbor] = neighbor.thermal_conductivity
			neighbor.thermal_conductivity = 0

	var/turf/open/floor/plating/open_edge = edge_turf.ChangeTurf(/turf/open/floor/plating)
	TEST_ASSERT(!(open_edge.conductivity_directions() & WEST), "Open border turf must not report an off-map conductivity direction.")

	open_edge.blocks_air = TRUE
	open_edge.temperature = T20C
	SSair.active_super_conductivity |= open_edge
	open_edge.super_conduct()
	TEST_ASSERT(!(open_edge in SSair.active_super_conductivity), "super_conduct() on a map-edge turf must reach finish_superconduction() without runtiming.")

	open_edge.ChangeTurf(old_type)
	for(var/turf/neighbor as anything in saved_conductivity)
		neighbor.thermal_conductivity = saved_conductivity[neighbor]
