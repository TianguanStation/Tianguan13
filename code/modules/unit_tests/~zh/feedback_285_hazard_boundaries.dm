#ifdef DMRUN
/// Regression tests for FB-285: clear 32x32 hazard boundaries, corner-nudge
/// hazard avoidance, and contiguous perimeter boundary overlays.
/datum/unit_test/feedback_285_hazard_boundaries
	normal_floor_required = TRUE

/datum/unit_test/feedback_285_hazard_boundaries/Run()
	if(!dmrun_cell_movement_enabled())
		return

	var/bx = run_loc_floor_bottom_left.x + 2
	var/by = run_loc_floor_bottom_left.y + 2
	var/bz = run_loc_floor_bottom_left.z

	// Prepare clean 8x8 iron floor test bay
	for(var/dx in 0 to 7)
		for(var/dy in 0 to 7)
			var/turf/FT = locate(bx + dx, by + dy, bz)
			FT.ChangeTurf(/turf/open/floor/iron)

	var/mob/living/carbon/human/consistent/H = EASY_ALLOCATE()
	H.move_intent = MOVE_INTENT_RUN

	// === 1. Contiguous fire boundary masks ===
	var/turf/open/t_fire = locate(bx + 2, by + 1, bz)
	var/turf/open/t_fire_n = locate(bx + 2, by + 2, bz)
	var/obj/effect/hotspot/HS1 = new(t_fire, 1000, 100)
	t_fire.active_hotspot = HS1
	HS1.update_color()
	var/obj/effect/hotspot/HS2 = new(t_fire_n, 1000, 100)
	t_fire_n.active_hotspot = HS2
	HS2.update_color()
	HS1.dmrun_notify_fire_neighbors(t_fire)

	// Verify contiguous fire boundary masks: HS1 & HS2 must drop their shared NORTH/SOUTH interior seam!
	var/m_hs1 = HS1.dmrun_fire_boundary_mask()
	var/m_hs2 = HS2.dmrun_fire_boundary_mask()
	TEST_ASSERT(!(m_hs1 & NORTH), "FB-285: adjacent hotspots must drop shared interior NORTH seam (mask=[m_hs1])")
	TEST_ASSERT(!(m_hs2 & SOUTH), "FB-285: adjacent hotspots must drop shared interior SOUTH seam (mask=[m_hs2])")
	TEST_ASSERT((m_hs1 & WEST), "FB-285: burning tile bordering open safe lane must draw WEST boundary (mask=[m_hs1])")

	// Cleanup hotspots & check neighbor mask restoration
	qdel(HS2)
	TEST_ASSERT((HS1.dmrun_fire_boundary_mask() & NORTH), "FB-285: deleting neighbor hotspot must restore NORTH boundary")
	qdel(HS1)

	// === 2. Corner-nudge must NEVER shove player into fire, holofirelock, or floor trap ===
	var/turf/open/t_wall_blk = locate(bx + 2, by + 4, bz)
	t_wall_blk.ChangeTurf(/turf/closed/wall)
	var/turf/open/t_cn_origin = locate(bx + 1, by + 4, bz)
	var/turf/open/t_cn_fire = locate(bx + 2, by + 5, bz)
	var/obj/effect/hotspot/HS_cn = new(t_cn_fire, 1000, 100)
	t_cn_fire.active_hotspot = HS_cn
	H.forceMove(t_cn_origin)
	H.step_x = 8
	H.step_y = 10
	var/nudge_fire = H.dmrun_corner_nudge_delta(12, 0, locate(bx + 2, by + 4, bz), FALSE, FALSE)
	TEST_ASSERT_EQUAL(nudge_fire, 0, "FB-285: corner-nudge must not sidestep player into burning turf")
	qdel(HS_cn)

	// Same check with a mine on the adjacent lane
	var/obj/effect/mine/M_cn = new(t_cn_fire)
	var/nudge_mine = H.dmrun_corner_nudge_delta(12, 0, locate(bx + 2, by + 4, bz), FALSE, FALSE)
	TEST_ASSERT_EQUAL(nudge_mine, 0, "FB-285: corner-nudge must not sidestep player into a floor mine")
	qdel(M_cn)

	// Same check with an atmos holofirelock on the adjacent lane
	var/obj/structure/holosign/barrier/atmos/HF_cn = new(t_cn_fire)
	var/nudge_holo = H.dmrun_corner_nudge_delta(12, 0, locate(bx + 2, by + 4, bz), FALSE, FALSE)
	TEST_ASSERT_EQUAL(nudge_holo, 0, "FB-285: corner-nudge must not sidestep player into a holofirelock")
	TEST_ASSERT(length(HF_cn.dmrun_atmos_boundary_overlays()) > 0, "FB-285: holofirelock must emit crisp boundary overlay")
	HF_cn.clearview_transparency()
	TEST_ASSERT(length(HF_cn.dmrun_atmos_boundary_overlays()) > 0, "FB-285: holofirelock boundary overlay must persist in clearview mode")
	qdel(HF_cn)
	var/turf/t_unwall = locate(bx + 2, by + 4, bz)
	t_unwall.ChangeTurf(/turf/open/floor/iron)

	// === 3. Supermatter 32x32 visual boundary ===
	var/turf/open/t_sm = locate(bx + 5, by + 5, bz)
	var/obj/machinery/power/supermatter_crystal/SM = new(t_sm)
	TEST_ASSERT(length(SM.dmrun_supermatter_boundary_overlays()) > 0, "FB-285: supermatter must emit 32x32 boundary overlay")
	qdel(SM)

	// === 4. Lava & Chasm boundary overlays ===
	var/turf/t_lava1 = locate(bx + 6, by + 1, bz)
	var/turf/t_chasm1 = locate(bx + 6, by + 2, bz)
	t_lava1.ChangeTurf(/turf/open/lava, flags = CHANGETURF_IGNORE_AIR)
	t_chasm1.ChangeTurf(/turf/open/chasm, flags = CHANGETURF_IGNORE_AIR)
	var/turf/open/lava/L1 = locate(bx + 6, by + 1, bz)
	var/turf/open/chasm/CH1 = locate(bx + 6, by + 2, bz)
	TEST_ASSERT(length(L1.dmrun_lava_boundary_overlays()) > 0, "FB-285: unprotected lava shore tile must emit boundary overlay")
	TEST_ASSERT(length(CH1.dmrun_chasm_boundary_overlays()) > 0, "FB-285: unprotected chasm edge tile must emit boundary overlay")
	L1.ChangeTurf(/turf/open/floor/iron, flags = CHANGETURF_IGNORE_AIR)
	CH1.ChangeTurf(/turf/open/floor/iron, flags = CHANGETURF_IGNORE_AIR)

	// === 5. Acid turf boundary overlay ===
	var/turf/open/t_acid = locate(bx + 6, by + 4, bz)
	var/datum/component/acid/AC = t_acid.AddComponent(/datum/component/acid, 10, 50)
	TEST_ASSERT(length(AC.dmrun_acid_boundary_overlays(t_acid)) > 0, "FB-285: acid turf must emit boundary overlay")
	qdel(AC)

	log_world("VERIFY_285_ALL_OK")
#endif
