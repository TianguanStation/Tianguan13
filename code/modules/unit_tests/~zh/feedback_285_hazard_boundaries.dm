#ifdef DMRUN
/// Regression tests for FB-285: clear 32x32 hazard boundaries, safe-lane edge
/// cushion & push-through hysteresis, corner-nudge hazard avoidance, zero 1x
/// cross-turf floor hazard leakage, supermatter footprint/graze safety, and
/// contiguous perimeter boundary overlays.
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

	// === 1. 2-tile burning corridor: diagonal slide stays safely on safe lane; cardinal push breaks through ===
	var/turf/open/t_safe = locate(bx + 1, by + 1, bz)
	var/turf/open/t_safe_n = locate(bx + 1, by + 2, bz)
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

	H.forceMove(t_safe)
	H.step_x = 0
	H.step_y = 0
	// Diagonal NE steps along burning corridor must slide North cleanly without crossing into t_fire or t_fire_n
	for(var/i in 1 to 4)
		H.dmrun_step_pixels(8, 8, update_direction = TRUE)
	TEST_ASSERT(H.loc == t_safe || H.loc == t_safe_n, "FB-285: diagonal corridor slide beside fire must stay on safe lane, got loc=[H.x],[H.y]")
	TEST_ASSERT(H.step_x <= 8, "FB-285: diagonal corridor slide must clamp at foot-edge stop (step_x<=8), got [H.step_x]")
	TEST_ASSERT(!H.on_fire, "FB-285: diagonal corridor slide beside fire must not ignite player")

	// Intentional sustained cardinal push East into fire must break through
	H.forceMove(t_safe)
	H.step_x = 8
	H.step_y = 0
	for(var/i in 1 to 6)
		H.dmrun_step_pixels(8, 0, update_direction = TRUE)
	TEST_ASSERT_EQUAL(H.loc, t_fire, "FB-285: sustained intentional cardinal push must enter burning tile")

	// Escaping fire -> fire (matching hazard) or fire -> safe must have zero cushion resistance
	H.forceMove(t_fire)
	H.step_x = 0
	H.step_y = 6
	H.dmrun_step_pixels(0, 12, update_direction = TRUE)
	TEST_ASSERT_EQUAL(H.loc, t_fire_n, "FB-285: moving fire -> fire must have zero cushion resistance")
	H.forceMove(t_fire)
	H.step_x = -6
	H.step_y = 0
	H.dmrun_step_pixels(-12, 0, update_direction = TRUE)
	TEST_ASSERT_EQUAL(H.loc, t_safe, "FB-285: escaping fire -> safe must have zero cushion resistance")
	H.extinguish_mob()

	// === 2. Forced movement (shove/suppress_bump) bypasses edge cushion ===
	H.forceMove(t_safe)
	H.step_x = 8
	H.step_y = 0
	H.dmrun_step_pixels(12, 0, update_direction = FALSE, suppress_bump = TRUE)
	TEST_ASSERT_EQUAL(H.loc, t_fire, "FB-285: forced shove/movement must bypass edge cushion")
	H.extinguish_mob()

	// Cleanup hotspots & check neighbor mask restoration
	qdel(HS2)
	TEST_ASSERT((HS1.dmrun_fire_boundary_mask() & NORTH), "FB-285: deleting neighbor hotspot must restore NORTH boundary")
	qdel(HS1)

	// === 3. Corner-nudge must NEVER shove player into fire, holofirelock, or floor trap ===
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

	// === 4. Zero 1x cross-turf floor hazard leakage ===
	var/turf/open/t_hz_safe = locate(bx + 4, by + 2, bz)
	var/turf/open/t_hz_trap = locate(bx + 5, by + 2, bz)
	var/obj/item/restraints/legcuffs/beartrap/BT = new(t_hz_trap)
	BT.armed = TRUE
	H.forceMove(t_hz_safe)
	H.step_x = 10
	H.step_y = 0
	H.dmrun_step_pixels(4, 0, update_direction = TRUE) // step_x = 14 on SAFE tile A!
	TEST_ASSERT_EQUAL(H.loc, t_hz_safe, "FB-285: stayed on safe tile A")
	TEST_ASSERT(BT.armed, "FB-285: 1x beartrap on adjacent tile B must NOT snap player standing on safe tile A")
	qdel(BT)

	// === 5. Supermatter North-tile safe clearance + diagonal graze protection + visual boundary ===
	var/turf/open/t_sm = locate(bx + 5, by + 5, bz)
	var/turf/open/t_sm_n = locate(bx + 5, by + 6, bz)
	var/turf/open/t_sm_w = locate(bx + 4, by + 5, bz)
	var/obj/machinery/power/supermatter_crystal/SM = new(t_sm)
	TEST_ASSERT(length(SM.dmrun_supermatter_boundary_overlays()) > 0, "FB-285: supermatter must emit 32x32 boundary overlay")
	// Standing on North safe tile and tapping South 1 tick must NOT instantly dust from 32x48 sprite alpha leak
	H.forceMove(t_sm_n)
	H.step_x = 0
	H.step_y = 0
	H.dmrun_step_pixels(0, -4, update_direction = TRUE)
	TEST_ASSERT(!QDELETED(H), "FB-285: 1-tick tap South on North safe tile beside SM must not dust player")
	// Diagonal corridor slide NE beside SM on West tile must NOT dust player
	H.forceMove(t_sm_w)
	H.step_x = 6
	H.step_y = 0
	H.dmrun_step_pixels(6, 8, update_direction = TRUE)
	TEST_ASSERT(!QDELETED(H), "FB-285: diagonal corridor slide beside SM must not dust player")
	qdel(SM)

	// === 6. Lava & Chasm boundary overlays ===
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

	// === 7. Acid turf boundary overlay ===
	var/turf/open/t_acid = locate(bx + 6, by + 4, bz)
	var/datum/component/acid/AC = t_acid.AddComponent(/datum/component/acid, 10, 50)
	TEST_ASSERT(length(AC.dmrun_acid_boundary_overlays(t_acid)) > 0, "FB-285: acid turf must emit boundary overlay")
	qdel(AC)

	log_world("VERIFY_285_ALL_OK")
#endif
