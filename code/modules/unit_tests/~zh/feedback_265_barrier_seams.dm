#ifdef DMRUN
/// Verifies Feedback #265: adjacent fences, grilles, barricades, and inset anchored structures
/// must seamlessly close pixel seams across shared turf boundaries so neither normal nor micro
/// humans can squeeze between them, while walking around free open ends still works cleanly.
/datum/unit_test/feedback_265_barrier_seams/Run()
	if(!dmrun_cell_movement_enabled())
		return

	var/turf/origin = run_loc_floor_bottom_left
	var/turf/t_a = locate(origin.x + 2, origin.y + 3, origin.z)
	var/turf/t_b = locate(origin.x + 3, origin.y + 3, origin.z)
	var/turf/t_c = locate(origin.x + 2, origin.y + 4, origin.z)
	var/turf/t_south_a = locate(origin.x + 2, origin.y + 2, origin.z)
	var/turf/t_west_a = locate(origin.x + 1, origin.y + 3, origin.z)
	var/turf/t_east_end = locate(origin.x + 3, origin.y + 2, origin.z)

	var/mob/living/carbon/human/consistent/walker = allocate(/mob/living/carbon/human/consistent, t_south_a)

	// 1. Two horizontally adjacent chainlink fences (the exact Feedback #265 repro):
	// both EAST-facing (horizontal sprite) and SOUTH-facing (vertical sprite) must have zero seam gap.
	var/obj/structure/fence/f1 = allocate(/obj/structure/fence, t_a)
	var/obj/structure/fence/f2 = allocate(/obj/structure/fence, t_b)
	f1.setDir(EAST)
	f2.setDir(EAST)
	TEST_ASSERT_EQUAL(dmrun_base_half(f1), 16, "Chainlink fence must use full-tile 16px half-extent.")
	var/list/f1_box = dmrun_nav_box(f1)
	var/list/f2_box = dmrun_nav_box(f2)
	TEST_ASSERT_EQUAL(f1_box[3], f2_box[1], "Adjacent horizontal fences must meet flush with zero pixel gap.")

	walker.forceMove(t_south_a)
	dmrun_set_cell_step(walker, 15, 0) // aligned directly at seam (t_a.x + 15px, straddling t_a/t_b boundary)
	for(var/step_i in 1 to 10)
		walker.dmrun_step_pixels(0, 8)
	TEST_ASSERT(walker.y < t_a.y, "Human must NOT squeeze north through the seam between two horizontal fences (ended at y=[walker.y], step_y=[walker.step_y]).")

	// Also verify micro human (scaled 0.4x -> 6px min hitbox) cannot squeeze through the fence seam.
	var/matrix/saved_xf = walker.transform
	walker.transform = matrix().Scale(0.4)
	walker.forceMove(t_south_a)
	dmrun_set_cell_step(walker, 15, 0)
	for(var/step_i in 1 to 10)
		walker.dmrun_step_pixels(0, 8)
	TEST_ASSERT(walker.y < t_a.y, "Micro human must NOT squeeze north through the seam between two horizontal fences.")
	walker.transform = saved_xf

	// 2. Fence + closed fence door seam must be blocked; opening the fence door must allow walking through.
	qdel(f2)
	var/obj/structure/fence/door/fdoor = allocate(/obj/structure/fence/door, t_b)
	walker.forceMove(t_south_a)
	dmrun_set_cell_step(walker, 15, 0)
	for(var/step_i in 1 to 10)
		walker.dmrun_step_pixels(0, 8)
	TEST_ASSERT(walker.y < t_a.y, "Human must NOT squeeze through the seam between a fence and a closed fence door.")

	fdoor.toggle(walker)
	TEST_ASSERT(!fdoor.density, "Toggling fence door should open it.")
	walker.forceMove(t_east_end)
	dmrun_set_cell_step(walker, 0, 0)
	for(var/step_i in 1 to 10)
		walker.dmrun_step_pixels(0, 8)
	TEST_ASSERT(walker.y > t_b.y, "Human must be able to walk cleanly through an opened fence door (ended at y=[walker.y]).")
	qdel(fdoor)

	// 3. Two vertically adjacent fences: walking east straight through the seam must be blocked.
	f1.setDir(SOUTH)
	var/obj/structure/fence/f3 = allocate(/obj/structure/fence, t_c)
	f3.setDir(SOUTH)
	walker.forceMove(t_west_a)
	dmrun_set_cell_step(walker, 0, 15)
	for(var/step_i in 1 to 10)
		walker.dmrun_step_pixels(8, 0)
	TEST_ASSERT(walker.x < t_a.x, "Human must NOT squeeze east through the seam between two vertical fences (ended at x=[walker.x], step_x=[walker.step_x]).")
	qdel(f3)

	// 4. Single standalone fence: walking around the open east end (including corner-assist graze) must succeed cleanly.
	walker.forceMove(t_south_a)
	dmrun_set_cell_step(walker, 15, 0) // grazing the free east corner of standalone f1 with open t_b ahead
	for(var/step_i in 1 to 12)
		walker.dmrun_step_pixels(0, 8)
	TEST_ASSERT(walker.y > t_a.y, "Human must smoothly slide around the open end of a single standalone fence (ended at x=[walker.x], y=[walker.y]).")
	qdel(f1)

	// 5. Two horizontally & vertically adjacent grilles: seam blocked, standalone open end passable.
	var/obj/structure/grille/g1 = allocate(/obj/structure/grille, t_a)
	var/obj/structure/grille/g2 = allocate(/obj/structure/grille, t_b)
	TEST_ASSERT_EQUAL(dmrun_base_half(g1), 16, "Grille must use full-tile 16px half-extent.")
	walker.forceMove(t_south_a)
	dmrun_set_cell_step(walker, 15, 0)
	for(var/step_i in 1 to 10)
		walker.dmrun_step_pixels(0, 8)
	TEST_ASSERT(walker.y < t_a.y, "Human must NOT squeeze north through the seam between two horizontal grilles.")
	qdel(g2)

	var/obj/structure/grille/g3 = allocate(/obj/structure/grille, t_c)
	walker.forceMove(t_west_a)
	dmrun_set_cell_step(walker, 0, 15)
	for(var/step_i in 1 to 10)
		walker.dmrun_step_pixels(8, 0)
	TEST_ASSERT(walker.x < t_a.x, "Human must NOT squeeze east through the seam between two vertical grilles.")
	qdel(g3)

	walker.forceMove(t_south_a)
	dmrun_set_cell_step(walker, 15, 0)
	for(var/step_i in 1 to 12)
		walker.dmrun_step_pixels(0, 8)
	TEST_ASSERT(walker.y > t_a.y, "Human must smoothly walk around the open end of a single standalone grille.")
	qdel(g1)

	// 6. Two adjacent sandbag barricades (previously derived_half=7 -> 18px gap!): seam must be blocked.
	var/obj/structure/barricade/sandbags/sb1 = allocate(/obj/structure/barricade/sandbags, t_a)
	var/obj/structure/barricade/sandbags/sb2 = allocate(/obj/structure/barricade/sandbags, t_b)
	TEST_ASSERT_EQUAL(dmrun_base_half(sb1), 16, "Sandbag barricade must use full-tile 16px half-extent.")
	walker.forceMove(t_south_a)
	dmrun_set_cell_step(walker, 15, 0)
	for(var/step_i in 1 to 10)
		walker.dmrun_step_pixels(0, 8)
	TEST_ASSERT(walker.y < t_a.y, "Human must NOT squeeze through the seam between two adjacent sandbag barricades.")
	qdel(sb1)
	qdel(sb2)

	// 7. Two adjacent inset anchored structures (displaycases, previously derived_half=8 -> 16px gap!):
	// shared seam must bridge seamlessly to block passage while free ends stay inset.
	var/obj/structure/displaycase/dc1 = allocate(/obj/structure/displaycase, t_a)
	var/obj/structure/displaycase/dc2 = allocate(/obj/structure/displaycase, t_b)
	var/list/dc1_box = dmrun_nav_box(dc1)
	var/list/dc2_box = dmrun_nav_box(dc2)
	var/dc1_cx = dmrun_pixel_x(dc1)
	var/dc2_cx = dmrun_pixel_x(dc2)
	TEST_ASSERT_EQUAL(dc1_box[3], dc2_box[1], "Adjacent anchored displaycases must bridge their shared seam with zero pixel gap.")
	TEST_ASSERT(dc1_box[1] > dc1_cx - 16, "Left displaycase free west edge must stay inset (got [dc1_box[1]] vs [dc1_cx - 16]).")
	TEST_ASSERT(dc2_box[3] < dc2_cx + 16, "Right displaycase free east edge must stay inset (got [dc2_box[3]] vs [dc2_cx + 16]).")

	walker.forceMove(t_south_a)
	dmrun_set_cell_step(walker, 15, 0)
	for(var/step_i in 1 to 10)
		walker.dmrun_step_pixels(0, 8)
	var/list/walker_dc_box = dmrun_nav_box(walker)
	TEST_ASSERT(walker.y <= t_a.y && walker_dc_box[4] <= dc1_box[2], "Human must NOT squeeze through the seam between two adjacent displaycases (ended at y=[walker.y], step_y=[walker.step_y], top=[walker_dc_box[4]] vs dc_south=[dc1_box[2]]).")
	qdel(dc1)
	qdel(dc2)
#endif
