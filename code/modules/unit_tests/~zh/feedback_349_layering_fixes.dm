/// Regression unit tests for Feedback Center #349 (贴图渲染层级错误):
/// 1. /obj/structure/railing & corner/end/wooden_fence/wooden_fencing must stay on GAME_PLANE
///    (not ABOVE_GAME_PLANE) so SIDE_MAP sorts south-standing mobs in front of railings, while
///    north-edge railing orientations sort below mobs on the same tile and south/side orientations
///    sort above mobs on the same tile.
/// 2. Placing/dropping/map-loading items with positive Y offsets must use visual-only `pixel_z`
///    (keeping `pixel_y == base_pixel_y`) so tabletop/floor items do not physically overlap
///    higher-layer atoms (windows, doors, mobs) on the tile to the north under SIDE_MAP, while
///    negative Y offsets stay on `pixel_y` to preserve southern table-seam overhangs (#299) and
///    picking up / equipping / storing resets pixel_x/y/w/z cleanly.

/datum/unit_test/feedback_349_railing_and_item_layering

/datum/unit_test/feedback_349_railing_and_item_layering/Run()
	// 1. Standard railings on GAME_PLANE with directional layer adjustment
	var/obj/structure/railing/rail = allocate(/obj/structure/railing, run_loc_floor_bottom_left)
	TEST_ASSERT_EQUAL(rail.plane, GAME_PLANE, "/obj/structure/railing must use GAME_PLANE so south mobs sort in front under SIDE_MAP (#349).")

	rail.setDir(SOUTH)
	TEST_ASSERT_EQUAL(rail.layer, ABOVE_MOB_LAYER, "SOUTH railing must layer above mobs on its own tile (#349).")
	rail.setDir(NORTH)
	TEST_ASSERT_EQUAL(rail.layer, BELOW_MOB_LAYER, "NORTH railing must layer below mobs on its own tile (#349).")
	rail.setDir(EAST)
	TEST_ASSERT_EQUAL(rail.layer, ABOVE_MOB_LAYER, "EAST railing must keep ABOVE_MOB_LAYER (#349).")
	rail.setDir(WEST)
	TEST_ASSERT_EQUAL(rail.layer, ABOVE_MOB_LAYER, "WEST railing must keep ABOVE_MOB_LAYER (#349).")
	rail.setDir(NORTHEAST)
	TEST_ASSERT_EQUAL(rail.layer, BELOW_MOB_LAYER, "NORTHEAST railing has a north bar and must layer below mobs on its own tile (#349).")
	rail.setDir(NORTHWEST)
	TEST_ASSERT_EQUAL(rail.layer, BELOW_MOB_LAYER, "NORTHWEST railing has a north bar and must layer below mobs on its own tile (#349).")
	rail.setDir(SOUTHEAST)
	TEST_ASSERT_EQUAL(rail.layer, ABOVE_MOB_LAYER, "SOUTHEAST railing has a south bar and must layer above mobs on its own tile (#349).")
	rail.setDir(SOUTHWEST)
	TEST_ASSERT_EQUAL(rail.layer, ABOVE_MOB_LAYER, "SOUTHWEST railing has a south bar and must layer above mobs on its own tile (#349).")

	// Corner / end / flip pieces match icons/obj/railings.dmi pixel bounds
	var/obj/structure/railing/corner/rc = allocate(/obj/structure/railing/corner, run_loc_floor_bottom_left)
	TEST_ASSERT_EQUAL(rc.plane, GAME_PLANE, "railing/corner must use GAME_PLANE (#349).")
	rc.setDir(NORTH)
	TEST_ASSERT_EQUAL(rc.layer, BELOW_MOB_LAYER, "railing/corner NORTH (NW post) must be BELOW_MOB_LAYER (#349).")
	rc.setDir(EAST)
	TEST_ASSERT_EQUAL(rc.layer, BELOW_MOB_LAYER, "railing/corner EAST (NE post) must be BELOW_MOB_LAYER (#349).")
	rc.setDir(SOUTH)
	TEST_ASSERT_EQUAL(rc.layer, ABOVE_MOB_LAYER, "railing/corner SOUTH (SE post) must be ABOVE_MOB_LAYER (#349).")
	rc.setDir(WEST)
	TEST_ASSERT_EQUAL(rc.layer, ABOVE_MOB_LAYER, "railing/corner WEST (SW post) must be ABOVE_MOB_LAYER (#349).")

	var/obj/structure/railing/corner/end/re = allocate(/obj/structure/railing/corner/end, run_loc_floor_bottom_left)
	re.setDir(NORTH)
	TEST_ASSERT_EQUAL(re.layer, BELOW_MOB_LAYER, "railing/corner/end NORTH must be BELOW_MOB_LAYER (#349).")
	re.setDir(WEST)
	TEST_ASSERT_EQUAL(re.layer, BELOW_MOB_LAYER, "railing/corner/end WEST (NW end) must be BELOW_MOB_LAYER (#349).")
	re.setDir(SOUTH)
	TEST_ASSERT_EQUAL(re.layer, ABOVE_MOB_LAYER, "railing/corner/end SOUTH must be ABOVE_MOB_LAYER (#349).")
	re.setDir(EAST)
	TEST_ASSERT_EQUAL(re.layer, ABOVE_MOB_LAYER, "railing/corner/end EAST (SE end) must be ABOVE_MOB_LAYER (#349).")

	var/obj/structure/railing/corner/end/flip/ref = allocate(/obj/structure/railing/corner/end/flip, run_loc_floor_bottom_left)
	ref.setDir(NORTH)
	TEST_ASSERT_EQUAL(ref.layer, BELOW_MOB_LAYER, "railing/corner/end/flip NORTH must be BELOW_MOB_LAYER (#349).")
	ref.setDir(EAST)
	TEST_ASSERT_EQUAL(ref.layer, BELOW_MOB_LAYER, "railing/corner/end/flip EAST (NE end) must be BELOW_MOB_LAYER (#349).")
	ref.setDir(SOUTH)
	TEST_ASSERT_EQUAL(ref.layer, ABOVE_MOB_LAYER, "railing/corner/end/flip SOUTH must be ABOVE_MOB_LAYER (#349).")
	ref.setDir(WEST)
	TEST_ASSERT_EQUAL(ref.layer, ABOVE_MOB_LAYER, "railing/corner/end/flip WEST (SW end) must be ABOVE_MOB_LAYER (#349).")

	var/obj/structure/railing/wooden_fence/wf = allocate(/obj/structure/railing/wooden_fence, run_loc_floor_bottom_left)
	TEST_ASSERT_EQUAL(wf.plane, GAME_PLANE, "wooden_fence must stay on GAME_PLANE (#349).")
	wf.setDir(NORTH)
	TEST_ASSERT_EQUAL(wf.layer, BELOW_MOB_LAYER, "wooden_fence NORTH must layer below mobs (#349).")
	wf.setDir(SOUTH)
	TEST_ASSERT_EQUAL(wf.layer, ABOVE_MOB_LAYER, "wooden_fence SOUTH must layer above mobs (#349).")

	var/obj/structure/railing/wooden_fencing/wf2 = allocate(/obj/structure/railing/wooden_fencing, run_loc_floor_bottom_left)
	TEST_ASSERT_EQUAL(wf2.plane, GAME_PLANE, "wooden_fencing must inherit GAME_PLANE (#349).")
	wf2.setDir(NORTH)
	TEST_ASSERT_EQUAL(wf2.layer, BELOW_OBJ_LAYER, "wooden_fencing NORTH must not raise above its BELOW_OBJ_LAYER default (#349).")

	// 2. Tabletop / turf item positive Y offset -> pixel_z, negative Y offset -> pixel_y
	var/mob/living/carbon/human/consistent/placer = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	var/turf/table_turf = get_step(run_loc_floor_bottom_left, EAST)
	allocate(/obj/structure/table/wood/fancy/green, table_turf)
	var/obj/item/reagent_containers/cup/glass/trophy/gold_cup/cup = allocate(/obj/item/reagent_containers/cup/glass/trophy/gold_cup, run_loc_floor_bottom_left)

	TEST_ASSERT(placer.put_in_active_hand(cup, forced = TRUE), "Precondition: placer holds gold_cup.")
	TEST_ASSERT(placer.transfer_item_to_turf(cup, table_turf, x_offset = 3, y_offset = 10, force = TRUE, silent = TRUE), "Precondition: transfer_item_to_turf succeeds.")
	TEST_ASSERT_EQUAL(cup.pixel_x, cup.base_pixel_x + 3, "Positive Y tabletop placement preserves pixel_x (#349).")
	TEST_ASSERT_EQUAL(cup.pixel_y, cup.base_pixel_y, "Positive Y tabletop placement must keep pixel_y at base_pixel_y so north windows/doors/mobs do not overlap it (#349).")
	TEST_ASSERT_EQUAL(cup.pixel_z, cup.base_pixel_z + 10, "Positive Y tabletop placement must apply lift via visual-only pixel_z (#349).")

	// Picking back up resets pixel_z too
	TEST_ASSERT(placer.put_in_active_hand(cup, forced = TRUE), "Precondition: pick up cup from table.")
	TEST_ASSERT_EQUAL(cup.pixel_x, cup.base_pixel_x, "put_in_hand must reset pixel_x (#349).")
	TEST_ASSERT_EQUAL(cup.pixel_y, cup.base_pixel_y, "put_in_hand must reset pixel_y (#349).")
	TEST_ASSERT_EQUAL(cup.pixel_w, cup.base_pixel_w, "put_in_hand must reset pixel_w (#349).")
	TEST_ASSERT_EQUAL(cup.pixel_z, cup.base_pixel_z, "put_in_hand must reset pixel_z (#349).")

	// Negative Y tabletop placement keeps pixel_y for south table-seam overhang (#299)
	TEST_ASSERT(placer.transfer_item_to_turf(cup, table_turf, x_offset = -4, y_offset = -12, force = TRUE, silent = TRUE), "Precondition: negative Y placement succeeds.")
	TEST_ASSERT_EQUAL(cup.pixel_x, cup.base_pixel_x - 4, "Negative Y placement preserves pixel_x (#349).")
	TEST_ASSERT_EQUAL(cup.pixel_y, cup.base_pixel_y - 12, "Negative Y placement must stay on pixel_y so southern table-seam overhang sorts above lower table (#299/#349).")
	TEST_ASSERT_EQUAL(cup.pixel_z, cup.base_pixel_z, "Negative Y placement must reset pixel_z to base_pixel_z (#349).")

	// Map-loaded item positive pixel_y in (0, 16] normalizes to pixel_z, while wallmount (> 16) stays on pixel_y
	var/obj/item/reagent_containers/cup/glass/trophy/gold_cup/map_cup = allocate(/obj/item/reagent_containers/cup/glass/trophy/gold_cup, table_turf)
	map_cup.pixel_y = map_cup.base_pixel_y + 11
	map_cup.pixel_z = map_cup.base_pixel_z
	map_cup.normalize_mapload_pixel_offset()
	TEST_ASSERT_EQUAL(map_cup.pixel_y, map_cup.base_pixel_y, "Map-loaded tabletop item pixel_y=11 must normalize pixel_y to base_pixel_y (#349).")
	TEST_ASSERT_EQUAL(map_cup.pixel_z, map_cup.base_pixel_z + 11, "Map-loaded tabletop item pixel_y=11 must shift to pixel_z=11 (#349).")

	var/obj/item/reagent_containers/cup/glass/trophy/gold_cup/wall_item = allocate(/obj/item/reagent_containers/cup/glass/trophy/gold_cup, table_turf)
	wall_item.pixel_y = wall_item.base_pixel_y + 24
	wall_item.pixel_z = wall_item.base_pixel_z
	wall_item.normalize_mapload_pixel_offset()
	TEST_ASSERT_EQUAL(wall_item.pixel_y, wall_item.base_pixel_y + 24, "Wall-mount range pixel_y=24 must not be altered by tabletop normalization (#349).")
	TEST_ASSERT_EQUAL(wall_item.pixel_z, wall_item.base_pixel_z, "Wall-mount range pixel_y=24 must keep pixel_z untouched (#349).")
