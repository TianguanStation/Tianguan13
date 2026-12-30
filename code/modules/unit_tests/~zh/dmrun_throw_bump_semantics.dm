#ifdef DMRUN
/// Regression tests verifying DMRun pixel-throw hits preserve vanilla BYOND
/// Bump()/Bumped() semantics for blocking obstacles (supermatter consumption,
/// airlock bumping) while keeping non-blocking targets on direct HITBY/finalize.
/datum/unit_test/dmrun_throw_bump_semantics
	normal_floor_required = TRUE

/datum/unit_test/dmrun_throw_bump_semantics/proc/advance_throw(atom/movable/thrown, max_ticks = 25)
	for(var/i in 1 to max_ticks)
		if(QDELETED(thrown) || !thrown.throwing)
			return TRUE
		var/datum/thrownthing/tt = thrown.throwing
		tt.last_move = world.time - world.tick_lag
		tt.tick()
	return QDELETED(thrown) || !thrown.throwing

/datum/unit_test/dmrun_throw_bump_semantics/proc/on_door_bumped(datum/source, atom/movable/bumped_atom)
	SIGNAL_HANDLER
	door_bumped_fired = TRUE

/datum/unit_test/dmrun_throw_bump_semantics/proc/on_nondense_hitby(datum/source, atom/movable/hitting_atom)
	SIGNAL_HANDLER
	nondense_hitby_fired = TRUE

/datum/unit_test/dmrun_throw_bump_semantics/proc/on_nondense_bumped(datum/source, atom/movable/bumped_atom)
	SIGNAL_HANDLER
	nondense_bumped_fired = TRUE

/datum/unit_test/dmrun_throw_bump_semantics/proc/on_thrown_impact(datum/source, atom/hit_atom)
	SIGNAL_HANDLER
	last_impact_atom = hit_atom

/datum/unit_test/dmrun_throw_bump_semantics
	var/door_bumped_fired = FALSE
	var/nondense_hitby_fired = FALSE
	var/nondense_bumped_fired = FALSE
	var/atom/last_impact_atom = null

/datum/unit_test/dmrun_throw_bump_semantics/Run()
	if(!dmrun_cell_movement_enabled())
		return

	var/bx = run_loc_floor_bottom_left.x + 2
	var/by = run_loc_floor_bottom_left.y + 2
	var/bz = run_loc_floor_bottom_left.z

	for(var/dx in 0 to 6)
		for(var/dy in 0 to 6)
			var/turf/FT = locate(bx + dx, by + dy, bz)
			FT.ChangeTurf(/turf/open/floor/iron)

	// 1. Throwing an item at a supermatter crystal must consume it via Bump() -> Bumped().
	var/turf/sm_start = locate(bx + 1, by + 1, bz)
	var/turf/sm_turf = locate(bx + 3, by + 1, bz)
	var/obj/machinery/power/supermatter_crystal/sm = new(sm_turf)
	var/obj/item/crowbar/sm_item = new(sm_start)
	sm_item.throw_at(sm, 5, 2)
	TEST_ASSERT(advance_throw(sm_item), "throw at supermatter must terminate within max ticks")
	TEST_ASSERT(QDELETED(sm_item), "item thrown at supermatter crystal must be consumed under DMRun pixel throwing")
	TEST_ASSERT(!QDELETED(sm), "supermatter crystal should remain intact after consuming thrown crowbar")
	qdel(sm)

	// 2. Throwing a heavy item (w_class >= WEIGHT_CLASS_NORMAL) at a closed unrestricted airlock must bump it open.
	door_bumped_fired = FALSE
	var/turf/door_start = locate(bx + 1, by + 3, bz)
	var/turf/door_turf = locate(bx + 3, by + 3, bz)
	var/obj/machinery/door/airlock/door = new(door_turf)
	door.req_access = list()
	door.req_one_access = list()
	door.unres_sides = NORTH | SOUTH | EAST | WEST
	RegisterSignal(door, COMSIG_ATOM_BUMPED, PROC_REF(on_door_bumped))
	var/obj/item/crowbar/door_item = new(door_start)
	door_item.w_class = WEIGHT_CLASS_NORMAL
	TEST_ASSERT(door.density, "airlock should start closed and dense")
	door_item.throw_at(door, 5, 2)
	TEST_ASSERT(advance_throw(door_item), "throw at airlock must terminate within max ticks")
	TEST_ASSERT(door_bumped_fired, "heavy item thrown at closed airlock must fire COMSIG_ATOM_BUMPED")
	if(door.hasPower())
		TEST_ASSERT(door.operating || !door.density, "heavy item thrown at powered unrestricted airlock must trigger opening")
	UnregisterSignal(door, COMSIG_ATOM_BUMPED)
	qdel(door)
	if(!QDELETED(door_item))
		qdel(door_item)

	// 3. Throwing an item at a non-dense floor item must fire COMSIG_ATOM_HITBY without COMSIG_ATOM_BUMPED.
	nondense_hitby_fired = FALSE
	nondense_bumped_fired = FALSE
	var/turf/nd_start = locate(bx + 1, by + 5, bz)
	var/turf/nd_turf = locate(bx + 3, by + 5, bz)
	var/obj/item/crowbar/nd_target = new(nd_turf)
	RegisterSignal(nd_target, COMSIG_ATOM_HITBY, PROC_REF(on_nondense_hitby))
	RegisterSignal(nd_target, COMSIG_ATOM_BUMPED, PROC_REF(on_nondense_bumped))
	var/obj/item/crowbar/nd_item = new(nd_start)
	nd_item.throw_at(nd_target, 5, 2)
	TEST_ASSERT(advance_throw(nd_item), "throw at non-dense item must terminate within max ticks")
	TEST_ASSERT(nondense_hitby_fired, "non-dense target must receive COMSIG_ATOM_HITBY when hit by thrown item")
	TEST_ASSERT(!nondense_bumped_fired, "non-dense target must NOT receive COMSIG_ATOM_BUMPED when hit by thrown item")
	UnregisterSignal(nd_target, list(COMSIG_ATOM_HITBY, COMSIG_ATOM_BUMPED))
	qdel(nd_target)
	if(!QDELETED(nd_item))
		qdel(nd_item)

	// 4. Throwing a small item without access at a closed airlock must stay outside the door turf.
	var/obj/machinery/door/airlock/closed_door = new(door_turf)
	closed_door.req_access = list()
	closed_door.req_one_access = list()
	closed_door.unres_sides = NORTH | SOUTH | EAST | WEST
	var/obj/item/crowbar/small_item = new(door_start)
	TEST_ASSERT(closed_door.density, "closed_door should start closed and dense")
	small_item.throw_at(closed_door, 5, 2)
	TEST_ASSERT(advance_throw(small_item), "small item throw at closed door must terminate within max ticks")
	TEST_ASSERT(closed_door.density, "small item without access must not open closed door")
	TEST_ASSERT(small_item.loc != door_turf, "small item thrown at closed door must not enter the door turf")
	qdel(closed_door)
	if(!QDELETED(small_item))
		qdel(small_item)

	// 5. Throwing an extinguisher at a closed locked airlock must stay outside and unobscured.
	var/obj/machinery/door/airlock/ext_door = new(door_turf)
	ext_door.req_access = list(ACCESS_CAPTAIN)
	ext_door.req_one_access = list()
	ext_door.unres_sides = NONE
	var/obj/item/extinguisher/ext = new(door_start)
	TEST_ASSERT(ext_door.density, "ext_door should start closed and dense")
	ext.throw_at(ext_door, 5, 2)
	TEST_ASSERT(advance_throw(ext), "extinguisher throw at closed locked door must terminate within max ticks")
	TEST_ASSERT(ext_door.density, "extinguisher without access must not open closed locked door")
	TEST_ASSERT(ext.loc != door_turf, "extinguisher thrown at closed locked door must not enter the door turf")
	TEST_ASSERT(!ext.IsObscured(), "extinguisher stopped outside closed locked door must not be obscured by the door")
	qdel(ext_door)
	if(!QDELETED(ext))
		qdel(ext)

	// 6. Throwing an item past a fulltile window + co-located grille (grille spawned first) must hit the window, not the grille.
	last_impact_atom = null
	var/turf/wg_west = locate(bx + 1, by + 2, bz)
	var/turf/wg_mid = locate(bx + 3, by + 2, bz)
	var/turf/wg_east = locate(bx + 5, by + 2, bz)
	var/obj/structure/grille/ft_grille = new(wg_mid)
	var/obj/structure/window/reinforced/fulltile/ft_window = new(wg_mid)
	var/obj/item/crowbar/ft_item = new(wg_west)
	RegisterSignal(ft_item, COMSIG_MOVABLE_IMPACT, PROC_REF(on_thrown_impact))
	ft_item.throw_at(wg_east, 6, 2)
	TEST_ASSERT(advance_throw(ft_item), "throw at fulltile window + grille must terminate within max ticks")
	TEST_ASSERT_EQUAL(last_impact_atom, ft_window, "item thrown past fulltile window + grille must impact the window, not the grille")
	UnregisterSignal(ft_item, COMSIG_MOVABLE_IMPACT)
	qdel(ft_window)
	qdel(ft_grille)
	if(!QDELETED(ft_item))
		qdel(ft_item)

	// 7. Directional window (WEST) + co-located grille (grille spawned first):
	//    - throwing from the West (glass-covered side) hits the directional window, not the grille;
	//    - throwing from the East (exposed grille side) hits the grille.
	last_impact_atom = null
	var/obj/structure/grille/dir_grille = new(wg_mid)
	var/obj/structure/window/reinforced/dir_window = new(wg_mid, WEST)
	var/obj/item/crowbar/dir_item_w = new(wg_west)
	RegisterSignal(dir_item_w, COMSIG_MOVABLE_IMPACT, PROC_REF(on_thrown_impact))
	dir_item_w.throw_at(wg_east, 6, 2)
	TEST_ASSERT(advance_throw(dir_item_w), "throw from West at WEST directional window + grille must terminate within max ticks")
	TEST_ASSERT_EQUAL(last_impact_atom, dir_window, "item thrown from West at WEST directional window + grille must impact the window, not the grille")
	UnregisterSignal(dir_item_w, COMSIG_MOVABLE_IMPACT)
	if(!QDELETED(dir_item_w))
		qdel(dir_item_w)

	last_impact_atom = null
	var/obj/item/crowbar/dir_item_e = new(wg_east)
	RegisterSignal(dir_item_e, COMSIG_MOVABLE_IMPACT, PROC_REF(on_thrown_impact))
	dir_item_e.throw_at(wg_west, 6, 2)
	TEST_ASSERT(advance_throw(dir_item_e), "throw from East at WEST directional window + grille must terminate within max ticks")
	TEST_ASSERT_EQUAL(last_impact_atom, dir_grille, "item thrown from uncovered East side at WEST directional window + grille must impact the grille")
	UnregisterSignal(dir_item_e, COMSIG_MOVABLE_IMPACT)
	qdel(dir_window)
	qdel(dir_grille)
	if(!QDELETED(dir_item_e))
		qdel(dir_item_e)

	// 8. Projectile raycast into fulltile window + grille and WEST directional window + grille (grille spawned first)
	//    must hit the window before the grille when aimed past the tile.
	var/obj/structure/grille/p_ft_grille = new(wg_mid)
	var/obj/structure/window/reinforced/fulltile/p_ft_window = new(wg_mid)
	var/obj/projectile/bullet/p_ft = new(wg_mid)
	p_ft.uses_ballistic_rules = FALSE // Synthetic raycast probe: isolate DMRun collision semantics from ballistic ricochet/penetration rolls.
	p_ft.original = wg_east
	p_ft.setDir(EAST)
	var/mid_cx = (wg_mid.x - 1) * ICON_SIZE_X
	var/mid_cy = (wg_mid.y - 1) * ICON_SIZE_Y
	p_ft.dmrun_check_ray_hits(mid_cx - 20, mid_cy, mid_cx + 4, mid_cy, wg_mid, FALSE)
	TEST_ASSERT(p_ft.impacted[p_ft_window.weak_reference], "bullet raycast into fulltile window + grille must impact the window")
	TEST_ASSERT(!p_ft.impacted[p_ft_grille.weak_reference], "bullet raycast into fulltile window + grille must NOT impact the grille")
	qdel(p_ft)
	qdel(p_ft_window)
	qdel(p_ft_grille)

	var/obj/structure/grille/p_dir_grille = new(wg_mid)
	var/obj/structure/window/reinforced/p_dir_window = new(wg_mid, WEST)
	var/obj/projectile/bullet/p_dir = new(wg_mid)
	p_dir.uses_ballistic_rules = FALSE // Synthetic raycast probe: isolate DMRun collision semantics from ballistic ricochet/penetration rolls.
	p_dir.original = wg_east
	p_dir.setDir(EAST)
	p_dir.dmrun_check_ray_hits(mid_cx - 20, mid_cy, mid_cx + 4, mid_cy, wg_mid, FALSE)
	TEST_ASSERT(p_dir.impacted[p_dir_window.weak_reference], "bullet raycast from West into WEST directional window + grille must impact the window")
	TEST_ASSERT(!p_dir.impacted[p_dir_grille.weak_reference], "bullet raycast from West into WEST directional window + grille must NOT impact the grille")
	qdel(p_dir)
	qdel(p_dir_window)
	qdel(p_dir_grille)

	// 9. Edge cases for normal-padded directional borders + co-located grilles in dmrun_find_segment_hit():
	//    - idle_hit (pad=3, x0==x1) and diagonal entry on an is_extra tile must still hit the WEST window, not the grille;
	//    - parallel and receding throws just outside or inside the padded band must NOT snag on the window or grille.
	var/turf/wg_adj_w = locate(bx + 2, by + 2, bz)
	var/obj/structure/grille/edge_grille = new(wg_mid)
	var/obj/structure/window/reinforced/edge_window = new(wg_mid, WEST)
	var/obj/item/crowbar/edge_item = new(wg_adj_w)
	var/datum/thrownthing/edge_tt = new(edge_item, wg_east, EAST, 6, 2)
	edge_tt.dmrun_vx = 1
	edge_tt.dmrun_vy = 0
	var/list/idle_hit = edge_tt.dmrun_find_segment_hit(edge_item, mid_cx - 18.5, mid_cy, mid_cx - 18.5, mid_cy, wg_east, null)
	TEST_ASSERT_NOTNULL(idle_hit, "idle_hit approaching WEST directional window + grille from West must register a hit")
	TEST_ASSERT_EQUAL(idle_hit?[1], edge_window, "idle_hit on is_extra tile with WEST directional window + grille must hit the window, not the grille")

	var/list/diag_hit = edge_tt.dmrun_find_segment_hit(edge_item, mid_cx - 17, mid_cy + 12, mid_cx - 14, mid_cy + 24, wg_east, null)
	TEST_ASSERT_NOTNULL(diag_hit, "diagonal throw entering WEST directional window + grille on is_extra tile must register a hit")
	TEST_ASSERT_EQUAL(diag_hit?[1], edge_window, "diagonal throw into WEST directional window + grille on is_extra tile must hit the window, not the grille")

	edge_tt.init_dir = NORTH
	edge_tt.dmrun_vx = 0
	edge_tt.dmrun_vy = 1
	var/list/par_out = edge_tt.dmrun_find_segment_hit(edge_item, mid_cx - 17, mid_cy, mid_cx - 17, mid_cy + 15, null, null)
	TEST_ASSERT_NULL(par_out, "parallel throw outside WEST directional window + grille must not snag on either obstacle")

	edge_tt.init_dir = WEST
	edge_tt.dmrun_vx = -1
	edge_tt.dmrun_vy = 0
	var/list/recede_out = edge_tt.dmrun_find_segment_hit(edge_item, mid_cx - 17, mid_cy, mid_cx - 32, mid_cy, null, null)
	TEST_ASSERT_NULL(recede_out, "throw receding away from WEST directional window + grille must not hit either obstacle")

	qdel(edge_grille)
	edge_item.forceMove(wg_mid)
	edge_tt.init_dir = NORTH
	edge_tt.dmrun_vx = 0
	edge_tt.dmrun_vy = 1
	var/list/par_in = edge_tt.dmrun_find_segment_hit(edge_item, mid_cx - 13, mid_cy, mid_cx - 13, mid_cy + 15, null, null)
	TEST_ASSERT_NULL(par_in, "parallel throw along inner face of WEST directional window must not snag")
	var/list/par_in_idle = edge_tt.dmrun_find_segment_hit(edge_item, mid_cx - 13, mid_cy + 15, mid_cx - 13, mid_cy + 15, null, null)
	TEST_ASSERT_NULL(par_in_idle, "idle_hit during parallel throw along inner face of WEST directional window must not snag")

	qdel(edge_tt)
	qdel(edge_window)
	if(!QDELETED(edge_item))
		qdel(edge_item)
#endif
