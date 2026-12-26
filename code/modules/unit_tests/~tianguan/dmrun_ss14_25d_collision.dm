#ifdef DMRUN
/// Regression tests for SS14-modeled 2.5D collision architecture in modular_dmrun/:
/// 1. 6-archetype classification (FULL_TILE, BORDER, BASE_FOOTPRINT, MOB, FLOOR_TRIGGER, NONE), including open vs closed airlocks.
/// 2. Unified circle-derived ground channel for standing humans (circle (cx, cy-4.5, r=9) -> nav_box == foot_box (-9,-14,+9,+5), lying (-9,-9,+9,+9)) vs full upright hurtbox (-7,-14,+7,+12).
/// 3. Upper body/head non-blocking against north walls (step_y=+11) & south-of-airlock foot alignment while boots stay flush on south walls (step_y=-2), plus Voronoi circle doorway sliding.
/// 4. Windoor 2px slab overlap (pad=-1), turret/ray clearance over railings with PASSTABLE, and full-tile geometric sealing in raycasts.
/// 5. Deterministic type-stable base footprints immune to live icon_state/dir changes and 32x48 north overhangs (crates, closets, trees, SM).
/datum/unit_test/dmrun_ss14_25d_collision
	normal_floor_required = TRUE

/datum/unit_test/dmrun_ss14_25d_collision/Run()
	if(!dmrun_cell_movement_enabled())
		return

	var/bx = run_loc_floor_bottom_left.x + 1
	var/by = run_loc_floor_bottom_left.y + 1
	var/bz = run_loc_floor_bottom_left.z

	for(var/dx in 0 to 7)
		for(var/dy in 0 to 7)
			var/turf/FT = locate(bx + dx, by + dy, bz)
			FT.ChangeTurf(/turf/open/floor/iron)

	var/turf/t_mid = locate(bx + 3, by + 3, bz)
	var/turf/t_north = locate(bx + 3, by + 4, bz)
	var/turf/t_south = locate(bx + 3, by + 2, bz)
	var/turf/t_east = locate(bx + 4, by + 3, bz)
	var/turf/t_west = locate(bx + 2, by + 3, bz)

	// === 1. Archetype classification (including open vs closed airlock) ===
	var/mob/living/carbon/human/consistent/H = allocate(/mob/living/carbon/human/consistent, t_mid)
	var/obj/machinery/door/airlock/AL = allocate(/obj/machinery/door/airlock, t_east)
	var/obj/structure/railing/RL = allocate(/obj/structure/railing, t_west)
	var/obj/structure/table/TB = allocate(/obj/structure/table, t_south)
	var/obj/structure/cable/CB = allocate(/obj/structure/cable, t_mid)
	var/obj/effect/mine/MN = allocate(/obj/effect/mine, t_west)

	TEST_ASSERT_EQUAL(dmrun_collider_archetype(H), DMRUN_COLLIDER_MOB, "Human must classify as DMRUN_COLLIDER_MOB")
	TEST_ASSERT_EQUAL(dmrun_collider_archetype(AL), DMRUN_COLLIDER_FULL_TILE, "Closed airlock must classify as DMRUN_COLLIDER_FULL_TILE")
	AL.set_density(FALSE)
	TEST_ASSERT_EQUAL(dmrun_collider_archetype(AL), DMRUN_COLLIDER_NONE, "Open airlock (density=FALSE) must classify as DMRUN_COLLIDER_NONE")
	TEST_ASSERT_EQUAL(dmrun_collider_archetype(RL), DMRUN_COLLIDER_BORDER, "Railing must classify as DMRUN_COLLIDER_BORDER")
	TEST_ASSERT_EQUAL(dmrun_collider_archetype(TB), DMRUN_COLLIDER_BASE_FOOTPRINT, "Unflipped table must classify as DMRUN_COLLIDER_BASE_FOOTPRINT")
	TEST_ASSERT_EQUAL(dmrun_collider_archetype(CB), DMRUN_COLLIDER_NONE, "Cable clutter must classify as DMRUN_COLLIDER_NONE")
	TEST_ASSERT_EQUAL(dmrun_collider_archetype(MN), DMRUN_COLLIDER_FLOOR_TRIGGER, "Mine must classify as DMRUN_COLLIDER_FLOOR_TRIGGER")

	qdel(AL)
	qdel(RL)
	qdel(TB)
	qdel(CB)
	qdel(MN)

	// === 2. Standing human unified circle-derived ground channel vs full-body combat hurtbox ===
	H.forceMove(t_mid)
	dmrun_set_cell_step(H, 0, 0)
	var/h_cx = dmrun_pixel_x(H)
	var/h_cy = dmrun_pixel_y(H)
	var/list/h_circle = dmrun_mob_circle(H)
	var/list/h_nav = dmrun_nav_box(H)
	var/list/h_foot = dmrun_foot_box(H)
	var/list/h_hurt = dmrun_visual_box(H)
	TEST_ASSERT(h_circle && h_circle[1] == h_cx && h_circle[2] == h_cy - 4.5 && h_circle[3] == 9, "Standing 1x human circle must be (cx, cy-4.5, r=9)")
	TEST_ASSERT(h_nav[1] == h_cx - 9 && h_nav[2] == h_cy - 14 && h_nav[3] == h_cx + 9 && h_nav[4] == h_cy + 5, "Standing 1x human nav_box must be unified circle-derived (-9,-14,+9,+5) (got [h_nav[1] - h_cx],[h_nav[2] - h_cy],[h_nav[3] - h_cx],[h_nav[4] - h_cy])")
	TEST_ASSERT(h_foot[1] == h_cx - 9 && h_foot[2] == h_cy - 14 && h_foot[3] == h_cx + 9 && h_foot[4] == h_cy + 5, "Standing 1x human foot_box must match unified nav_box (-9,-14,+9,+5) (got [h_foot[1] - h_cx],[h_foot[2] - h_cy],[h_foot[3] - h_cx],[h_foot[4] - h_cy])")
	TEST_ASSERT(h_hurt[1] == h_cx - 7 && h_hurt[2] == h_cy - 14 && h_hurt[3] == h_cx + 7 && h_hurt[4] == h_cy + 12, "Standing 1x human hurtbox must preserve full upright body (-7,-14,+7,+12) (got [h_hurt[1] - h_cx],[h_hurt[2] - h_cy],[h_hurt[3] - h_cx],[h_hurt[4] - h_cy])")

	// Ray aimed at standing human's head (cy + 10) must still hit hurtbox!
	var/list/head_hit = dmrun_ray_hits_atom_normal(h_cx - 20, h_cy + 10, h_cx + 20, h_cy + 10, H, 0, TRUE)
	TEST_ASSERT_NOTNULL(head_hit, "Projectile ray at head height (+10px) must hit standing human hurtbox")
	// Same ray at head height (+10px) must NOT intersect lower-body nav box (use_visual = FALSE).
	var/list/head_nav_hit = dmrun_ray_hits_atom_normal(h_cx - 20, h_cy + 10, h_cx + 20, h_cy + 10, H, 0, FALSE)
	TEST_ASSERT_NULL(head_nav_hit, "Head height (+10px) must lie outside standing human's ground nav box")

	// Walking north against a solid wall: upper body/head in 2.5D air space overlaps wall facade cleanly up to step_y=+11.
	t_north.ChangeTurf(/turf/closed/wall)
	t_south.ChangeTurf(/turf/closed/wall)
	H.forceMove(t_mid)
	dmrun_set_cell_step(H, 0, 0)
	for(var/i in 1 to 6)
		H.dmrun_step_pixels(0, 4, update_direction = TRUE)
	TEST_ASSERT_EQUAL(H.loc, t_mid, "Human must stay cleanly on open floor turf against north wall")
	TEST_ASSERT_EQUAL(H.step_y, 11, "Standing human must reach step_y=+11 against north wall (head overlaps 2.5D wall facade, got [H.step_y])")

	// Walking south against a solid wall: boots at -14 must stop flush at step_y=-2 with zero boot clipping.
	for(var/i in 1 to 8)
		H.dmrun_step_pixels(0, -4, update_direction = TRUE)
	TEST_ASSERT_EQUAL(H.loc, t_mid, "Human must stay cleanly on open floor turf against south wall")
	TEST_ASSERT_EQUAL(H.step_y, -2, "Standing human feet must stop flush at step_y=-2 against south wall (got [H.step_y])")

	// Lying human (body_position = LYING_DOWN) keeps centered circle (r=9, oy=0) -> (-9,-9,+9,+9) even WITHOUT lying_angle rotation.
	H.forceMove(t_mid)
	dmrun_set_cell_step(H, 0, 0)
	H.body_position = LYING_DOWN
	H.lying_angle = 0
	H.transform = matrix()
	var/list/prone_circle = dmrun_mob_circle(H)
	var/list/prone_nav = dmrun_nav_box(H)
	TEST_ASSERT(prone_circle && prone_circle[1] == h_cx && prone_circle[2] == h_cy && prone_circle[3] == 9, "Lying unrotated human must use centered circle (cx, cy, r=9)")
	TEST_ASSERT(prone_nav[1] == h_cx - 9 && prone_nav[2] == h_cy - 9 && prone_nav[3] == h_cx + 9 && prone_nav[4] == h_cy + 9, "Lying unrotated human nav_box must be centered (-9,-9,+9,+9) (got [prone_nav[1] - h_cx],[prone_nav[2] - h_cy],[prone_nav[3] - h_cx],[prone_nav[4] - h_cy])")
	H.body_position = STANDING_UP
	H.lying_angle = 0
	H.transform = matrix()

	t_north.ChangeTurf(/turf/open/floor/iron)
	t_south.ChangeTurf(/turf/open/floor/iron)

	// === 2b. Circle doorway slide via Voronoi corner normal (without cardinal corner-assist fallback) ===
	var/turf/t_jamb_ne = locate(bx + 4, by + 4, bz)
	var/turf/t_jamb_se = locate(bx + 4, by + 2, bz)
	t_jamb_ne.ChangeTurf(/turf/closed/wall)
	t_jamb_se.ChangeTurf(/turf/closed/wall)
	// Off-center north (step_y=+14 -> circle top +18.5 overlaps north jamb, center +9.5 inside opening) walking EAST slides smoothly into t_east.
	H.forceMove(t_mid)
	dmrun_set_cell_step(H, 0, 14)
	for(var/i in 1 to 12)
		H.dmrun_step_pixels(4, 0, update_direction = TRUE, allow_corner_assist = FALSE)
	TEST_ASSERT(H.x >= t_east.x && H.y == t_east.y, "Off-center north human walking EAST into 1-tile doorway must slide smoothly into doorway via Voronoi corner normal (got x=[H.x], y=[H.y], step_y=[H.step_y])")
	// Off-center south (step_y=-6 -> circle bottom -19.5 overlaps south jamb, center -10.5 inside opening) walking EAST slides smoothly into t_east.
	H.forceMove(t_mid)
	dmrun_set_cell_step(H, 0, -6)
	for(var/i in 1 to 12)
		H.dmrun_step_pixels(4, 0, update_direction = TRUE, allow_corner_assist = FALSE)
	TEST_ASSERT(H.x >= t_east.x && H.y == t_east.y, "Off-center south human walking EAST into 1-tile doorway must slide smoothly into doorway via Voronoi corner normal (got x=[H.x], y=[H.y], step_y=[H.step_y])")
	t_jamb_ne.ChangeTurf(/turf/open/floor/iron)
	t_jamb_se.ChangeTurf(/turf/open/floor/iron)

	// === 2c. P0-3 regression: windoor 2px slab overlap detection with pad=-1 ===
	var/obj/machinery/door/window/WD = allocate(/obj/machinery/door/window, t_east, WEST)
	WD.set_density(FALSE)
	H.forceMove(t_east)
	dmrun_set_cell_step(H, -15, 0)
	TEST_ASSERT(H in dmrun_atoms_overlapping_door(WD, -1, TRUE), "P0-3: dmrun_atoms_overlapping_door(windoor, -1, TRUE) must detect human overlapping 2px windoor slab")
	dmrun_set_cell_step(H, 4, 0)
	TEST_ASSERT(!(H in dmrun_atoms_overlapping_door(WD, -1, TRUE)), "P0-3: dmrun_atoms_overlapping_door(windoor, -1, TRUE) must not flag human clear of windoor slab")
	qdel(WD)

	// === 2d. P0-5 regression: standing flush south of a closed airlock keeps foot_box strictly outside airlock ===
	var/obj/machinery/door/airlock/AL_s = allocate(/obj/machinery/door/airlock, t_north)
	H.forceMove(t_mid)
	dmrun_set_cell_step(H, 0, 0)
	for(var/i in 1 to 6)
		H.dmrun_step_pixels(0, 4, update_direction = TRUE)
	TEST_ASSERT_EQUAL(H.loc, t_mid, "P0-5: Human walking north against closed airlock must stay on south turf")
	TEST_ASSERT_EQUAL(H.step_y, 11, "P0-5: Human walking north against closed airlock must stop flush at step_y=+11 (got [H.step_y])")
	TEST_ASSERT(!dmrun_boxes_overlap(dmrun_foot_box(H), dmrun_nav_box(AL_s)), "P0-5: Human flush south of closed airlock must have foot_box strictly outside airlock")
	TEST_ASSERT(!(H in dmrun_atoms_overlapping_door(AL_s, -2, TRUE)), "P0-5: Human flush south of closed airlock must not appear in dmrun_atoms_overlapping_door(AL_s, -2, TRUE)")
	qdel(AL_s)

	// === 2e. P2-2 regression: turret/ray with PASSTABLE passes cleanly over a railing ===
	var/obj/structure/railing/RL_ray = allocate(/obj/structure/railing, t_mid)
	RL_ray.setDir(EAST)
	H.forceMove(t_east)
	dmrun_set_cell_step(H, 0, 0)
	var/ray_wx = dmrun_pixel_x(t_west)
	var/ray_wy = dmrun_pixel_y(t_west)
	var/ray_ex = dmrun_pixel_x(H)
	var/ray_ey = dmrun_pixel_y(H)
	TEST_ASSERT(dmrun_pixel_ray_clear(ray_wx, ray_wy, ray_ex, ray_ey, bz, H, null, PASSTABLE), "P2-2: dmrun_pixel_ray_clear with PASSTABLE must pass cleanly over a railing")
	qdel(RL_ray)

	// === 3. Full-tile barriers seal entire 32x32 tile in raycasts (zero transparent edge leaks) ===
	var/obj/machinery/door/airlock/closed_al = allocate(/obj/machinery/door/airlock, t_east)
	var/al_cx = dmrun_pixel_x(closed_al)
	var/al_cy = dmrun_pixel_y(closed_al)
	var/list/al_vbox = dmrun_visual_box(closed_al)
	TEST_ASSERT(al_vbox[1] == al_cx - 16 && al_vbox[2] == al_cy - 16 && al_vbox[3] == al_cx + 16 && al_vbox[4] == al_cy + 16, "Closed airlock hurtbox must be exact sealed +-16px")
	// Ray grazing the very outer edge (+15px north of center) with pad=0 must STILL hit closed airlock.
	var/list/edge_hit = dmrun_ray_hits_atom_normal(al_cx - 24, al_cy + 15, al_cx + 24, al_cy + 15, closed_al, 0, TRUE)
	TEST_ASSERT_NOTNULL(edge_hit, "Projectile grazing closed airlock outer edge (+15px) must be blocked with zero transparent-seam leak")
	qdel(closed_al)

	var/obj/structure/fence/FN = allocate(/obj/structure/fence, t_east)
	var/fn_cx = dmrun_pixel_x(FN)
	var/fn_cy = dmrun_pixel_y(FN)
	var/list/fn_edge_hit = dmrun_ray_hits_atom_normal(fn_cx - 24, fn_cy + 15, fn_cx + 24, fn_cy + 15, FN, 0, TRUE)
	TEST_ASSERT_NOTNULL(fn_edge_hit, "Full-tile fence must seal entire +-16px tile in raycasts")
	qdel(FN)

	// === 4. Supermatter crystal 2.5D consistency (no 32x48 north glow air wall in nav OR raycast) ===
	var/obj/machinery/power/supermatter_crystal/SM = allocate(/obj/machinery/power/supermatter_crystal, t_east)
	var/sm_cx = dmrun_pixel_x(SM)
	var/sm_cy = dmrun_pixel_y(SM)
	var/list/sm_nav = dmrun_nav_box(SM)
	var/list/sm_hurt = dmrun_visual_box(SM)
	TEST_ASSERT(sm_nav[1] == sm_cx - 13 && sm_nav[2] == sm_cy - 13 && sm_nav[3] == sm_cx + 13 && sm_nav[4] == sm_cy + 13, "SM nav_box must be exact +-13px")
	TEST_ASSERT(sm_hurt[1] == sm_cx - 13 && sm_hurt[2] == sm_cy - 13 && sm_hurt[3] == sm_cx + 13 && sm_hurt[4] == sm_cy + 13, "SM hurtbox must be exact +-13px with zero north glow halo")
	// Ray passing through the north overhang zone (+15px..+28px above SM center) must NOT hit SM glow air wall.
	var/list/sm_overhang_hit = dmrun_ray_hits_atom_normal(sm_cx - 24, sm_cy + 20, sm_cx + 24, sm_cy + 20, SM, 2, TRUE)
	TEST_ASSERT_NULL(sm_overhang_hit, "Ray passing through SM 32x48 north visual overhang (+20px) must NOT hit SM")
	// Ray passing through SM solid crystal core (y = sm_cy) MUST hit SM.
	var/list/sm_core_hit = dmrun_ray_hits_atom_normal(sm_cx - 24, sm_cy, sm_cx + 24, sm_cy, SM, 2, TRUE)
	TEST_ASSERT_NOTNULL(sm_core_hit, "Ray passing through SM core must hit SM")
	qdel(SM)

	// === 5. Grounded 2.5D base footprints (crates, closets, trees) & icon_state invariance ===
	var/obj/structure/closet/crate/CR = allocate(/obj/structure/closet/crate, t_east)
	var/cr_cy = dmrun_pixel_y(CR)
	var/list/cr_nav = dmrun_nav_box(CR)
	TEST_ASSERT(cr_nav[4] == cr_cy + 9, "Crate nav_box top must match SS14 grounded height +9px (got [cr_nav[4] - cr_cy])")
	qdel(CR)

	var/obj/structure/closet/CL = allocate(/obj/structure/closet, t_east)
	var/cl_cx = dmrun_pixel_x(CL)
	var/cl_cy = dmrun_pixel_y(CL)
	var/list/cl_nav = dmrun_nav_box(CL)
	var/list/cl_hurt = dmrun_visual_box(CL)
	TEST_ASSERT(cl_nav[1] == cl_cx - 11 && cl_nav[2] == cl_cy - 14 && cl_nav[3] == cl_cx + 11 && cl_nav[4] == cl_cy + 10, "Closet nav_box must be grounded (-11,-14,+11,+10)")
	TEST_ASSERT(cl_hurt[4] == cl_cy + 14, "Closet combat hurtbox must cover upper locker body (+14px) without leaking north of tile")
	qdel(CL)

	// Unlisted structure/machinery must keep identical nav_box & visual_box across dynamic icon_state & dir changes.
	var/obj/structure/displaycase/DC = allocate(/obj/structure/displaycase, t_east)
	var/list/dc_nav_before = dmrun_nav_box(DC)
	var/list/dc_vis_before = dmrun_visual_box(DC)
	DC.icon_state = "glassbox_broken"
	DC.setDir(EAST)
	var/list/dc_nav_after = dmrun_nav_box(DC)
	var/list/dc_vis_after = dmrun_visual_box(DC)
	TEST_ASSERT(dc_nav_before[1] == dc_nav_after[1] && dc_nav_before[2] == dc_nav_after[2] && dc_nav_before[3] == dc_nav_after[3] && dc_nav_before[4] == dc_nav_after[4], "Structure nav_box must remain invariant across live icon_state/dir changes")
	TEST_ASSERT(dc_vis_before[1] == dc_vis_after[1] && dc_vis_before[2] == dc_vis_after[2] && dc_vis_before[3] == dc_vis_after[3] && dc_vis_before[4] == dc_vis_after[4], "Structure visual_box must remain invariant across live icon_state/dir changes")
	qdel(DC)

	log_world("VERIFY_SS14_25D_COLLISION_ALL_OK")
#endif
