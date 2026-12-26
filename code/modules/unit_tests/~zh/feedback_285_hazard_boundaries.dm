#ifdef DMRUN
/// Regression tests for FB-285 (kept fixes), FB-290 (open airlocks with tiny fans/holobarriers &
/// diagonal doorway snag), FB-291 / FB-289 #1 (jungle tree footprint), FB-289 #3 (crate into
/// delivery chute), and FB-289 #5 (mounted machine gun Destroy weakref leak).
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

	// === 1. Fire SS14-aligned overlap (cardinal entry ignites immediately; 1px diagonal corner graze defers until > 0.30) ===
	var/turf/open/t_safe = locate(bx + 1, by + 1, bz)
	var/turf/open/t_safe_sw = locate(bx + 1, by, bz)
	var/turf/open/t_fire = locate(bx + 2, by + 1, bz)
	var/obj/effect/hotspot/HS1 = new(t_fire, 100, 1000)
	t_fire.active_hotspot = HS1
	HS1.update_color()

	// 1a. Shallow diagonal corner graze (0.25 overlap <= 0.30) defers, then stepping deeper ignites
	H.forceMove(t_safe_sw)
	H.step_x = 14
	H.step_y = 14
	H.dmrun_step_pixels(2, 2, update_direction = TRUE) // lands at t_fire (-16, -16): 0.25 overlap <= 0.30
	TEST_ASSERT_EQUAL(H.loc, t_fire, "SS14 fire: expected diagonal corner crossing onto t_fire")
	TEST_ASSERT(!H.on_fire, "SS14 fire: shallow diagonal corner graze (0.25 <= 0.30) must defer ignition")
	H.dmrun_step_pixels(4, 4, update_direction = TRUE) // deeper into t_fire (> 0.30 overlap)
	TEST_ASSERT(H.on_fire, "SS14 fire: stepping into fire (> 0.30 overlap) must ignite immediately")
	H.extinguish_mob()

	// 1b. Cardinal entry into fire (0.50 overlap > 0.30) ignites immediately with no artificial safe cushion
	H.forceMove(t_safe)
	H.step_x = 12
	H.step_y = 0
	H.dmrun_step_pixels(4, 0, update_direction = TRUE) // lands at t_fire (-16, 0): 0.50 overlap > 0.30
	TEST_ASSERT_EQUAL(H.loc, t_fire, "SS14 fire: expected cardinal crossing onto t_fire")
	TEST_ASSERT(H.on_fire, "SS14 fire: cardinal entry onto burning turf (0.50 > 0.30) must ignite immediately")
	H.extinguish_mob()
	qdel(HS1)

	// === 1c. Acid visual puddle ([-12,-11,+13,+10], 0.30 overlap) + neighbor-bridged seamless pool ===
	var/turf/open/t_acid1 = locate(bx + 2, by + 2, bz)
	var/turf/open/t_acid2 = locate(bx + 3, by + 2, bz)
	t_acid1.AddComponent(/datum/component/acid, ACID_POWER_MELT_TURF, 50)
	H.forceMove(t_acid1)
	H.step_x = -16
	H.step_y = 0
	var/acid_edge_ov = dmrun_acid_puddle_overlap(H, t_acid1)
	TEST_ASSERT(acid_edge_ov <= 0.30, "SS14 acid: bare outer tile edge outside visual puddle must have <= 0.30 overlap (got [acid_edge_ov])")
	H.step_x = -12
	var/acid_in_ov = dmrun_acid_puddle_overlap(H, t_acid1)
	TEST_ASSERT(acid_in_ov > 0.30, "SS14 acid: stepping onto visible puddle must exceed 0.30 overlap (got [acid_in_ov])")
	// Add adjacent acid turf East -> shared seam bridges to +-16 (zero cold seam)
	t_acid2.AddComponent(/datum/component/acid, ACID_POWER_MELT_TURF, 50)
	H.step_x = 15
	var/acid_seam_ov = dmrun_acid_puddle_overlap(H, t_acid1)
	TEST_ASSERT(acid_seam_ov > 0.30, "SS14 acid: shared seam between adjacent acid turfs must bridge cleanly (got [acid_seam_ov])")
	qdel(t_acid1.GetComponent(/datum/component/acid))
	qdel(t_acid2.GetComponent(/datum/component/acid))

	// === 2. Sideways corner-nudge safety: avoid lethal hazards ONLY (never block fans, holobarriers, or wet floors) ===
	var/turf/t_wall_blk = locate(bx + 2, by + 4, bz)
	t_wall_blk.ChangeTurf(/turf/closed/wall)
	var/turf/open/t_cn_origin = locate(bx + 1, by + 4, bz)
	var/turf/open/t_cn_adj = locate(bx + 2, by + 5, bz)
	H.forceMove(t_cn_origin)
	H.step_x = 8
	H.step_y = 15

	var/nudge_clear = H.dmrun_corner_nudge_delta(12, 0, locate(bx + 2, by + 4, bz), FALSE, FALSE)
	TEST_ASSERT(nudge_clear > 0, "FB-285: baseline sideways corner-nudge onto clear turf must be > 0 (got [nudge_clear])")

	var/obj/effect/hotspot/HS_cn = new(t_cn_adj, 100, 1000)
	t_cn_adj.active_hotspot = HS_cn
	var/nudge_fire = H.dmrun_corner_nudge_delta(12, 0, locate(bx + 2, by + 4, bz), FALSE, FALSE)
	TEST_ASSERT_EQUAL(nudge_fire, 0, "FB-285: sideways corner-nudge must not sidestep player into burning turf")
	qdel(HS_cn)

	var/obj/effect/mine/M_cn = new(t_cn_adj)
	var/nudge_mine = H.dmrun_corner_nudge_delta(12, 0, locate(bx + 2, by + 4, bz), FALSE, FALSE)
	TEST_ASSERT_EQUAL(nudge_mine, 0, "FB-285: sideways corner-nudge must not sidestep player into an armed floor mine")
	qdel(M_cn)

	var/obj/structure/fans/tiny/FAN_cn = new(t_cn_adj)
	var/nudge_fan = H.dmrun_corner_nudge_delta(12, 0, locate(bx + 2, by + 4, bz), FALSE, FALSE)
	TEST_ASSERT(nudge_fan > 0, "FB-290: sideways corner-nudge must NOT be blocked by /obj/structure/fans/tiny (got [nudge_fan])")
	qdel(FAN_cn)

	var/obj/structure/holosign/barrier/atmos/HF_cn = new(t_cn_adj)
	var/nudge_holo = H.dmrun_corner_nudge_delta(12, 0, locate(bx + 2, by + 4, bz), FALSE, FALSE)
	TEST_ASSERT(nudge_holo > 0, "FB-290: sideways corner-nudge must NOT be blocked by atmos holobarrier (got [nudge_holo])")
	qdel(HF_cn)

	t_cn_adj.MakeSlippery(TURF_WET_WATER, 10 SECONDS)
	var/nudge_wet = H.dmrun_corner_nudge_delta(12, 0, locate(bx + 2, by + 4, bz), FALSE, FALSE)
	TEST_ASSERT(nudge_wet > 0, "FB-290: sideways corner-nudge must NOT be blocked by wet/slippery turf (got [nudge_wet])")
	t_cn_adj.MakeDry(TURF_WET_WATER)

	var/turf/t_unwall = locate(bx + 2, by + 4, bz)
	t_unwall.ChangeTurf(/turf/open/floor/iron)

	// === 3. FB-290: Open airlocks with tiny fans / atmos holobarriers pass freely (cardinal & diagonal) ===
	var/turf/t_w_bot = locate(bx + 3, by + 3, bz)
	var/turf/open/t_door = locate(bx + 3, by + 4, bz)
	var/turf/t_w_top = locate(bx + 3, by + 5, bz)
	var/turf/open/t_door_w = locate(bx + 2, by + 4, bz)
	var/turf/open/t_door_e = locate(bx + 4, by + 4, bz)
	var/turf/open/t_door_sw = locate(bx + 2, by + 3, bz)
	t_w_bot.ChangeTurf(/turf/closed/wall)
	t_w_top.ChangeTurf(/turf/closed/wall)

	var/obj/machinery/door/airlock/AL = new(t_door)
	AL.set_density(FALSE)

	// 3a. Open airlock + /obj/structure/fans/tiny (cardinal & diagonal)
	var/obj/structure/fans/tiny/FAN_door = new(t_door)
	H.forceMove(t_door_w)
	H.step_x = 8
	H.step_y = 6
	for(var/i in 1 to 6)
		H.dmrun_step_pixels(8, 0, update_direction = TRUE)
	TEST_ASSERT_EQUAL(H.loc, t_door_e, "FB-290: cardinal walk through open airlock with tiny fan must pass cleanly (got [H.x],[H.y])")

	H.forceMove(t_door_sw)
	H.step_x = 4
	H.step_y = 10
	for(var/i in 1 to 6)
		H.dmrun_step_pixels(6, 6, update_direction = TRUE)
	TEST_ASSERT(H.x >= bx + 3, "FB-290: diagonal NE walk through open airlock with tiny fan must enter doorway cleanly (got [H.x],[H.y])")
	qdel(FAN_door)

	// 3b. Open airlock + /obj/structure/holosign/barrier/atmos (cardinal & diagonal)
	var/obj/structure/holosign/barrier/atmos/HF_door = new(t_door)
	H.forceMove(t_door_w)
	H.step_x = 8
	H.step_y = 6
	for(var/i in 1 to 6)
		H.dmrun_step_pixels(8, 0, update_direction = TRUE)
	TEST_ASSERT_EQUAL(H.loc, t_door_e, "FB-290: cardinal walk through open airlock with atmos holobarrier must pass cleanly (got [H.x],[H.y])")

	H.forceMove(t_door_sw)
	H.step_x = 4
	H.step_y = 10
	for(var/i in 1 to 6)
		H.dmrun_step_pixels(6, 6, update_direction = TRUE)
	TEST_ASSERT(H.x >= bx + 3, "FB-290: diagonal NE walk through open airlock with atmos holobarrier must enter doorway cleanly (got [H.x],[H.y])")
	qdel(HF_door)

	// 3c. Diagonal slide along wall-side table/closet into normal open doorway must nudge smoothly instead of dead-stopping
	var/turf/open/t_furn = locate(bx + 2, by + 5, bz)
	var/obj/structure/table/TB_snag = new(t_furn)
	H.forceMove(t_door_w)
	H.step_x = 8
	H.step_y = 6
	for(var/i in 1 to 4)
		H.dmrun_step_pixels(6, 6, update_direction = TRUE)
	TEST_ASSERT(H.x >= bx + 3, "FB-290: diagonal NE slide hitting doorframe + wall-side table must nudge into open doorway (got [H.x],[H.y] step=[H.step_x],[H.step_y])")
	qdel(TB_snag)

	var/obj/structure/closet/CL_snag = new(t_furn)
	CL_snag.anchored = TRUE
	H.forceMove(t_door_w)
	H.step_x = 8
	H.step_y = 7
	for(var/i in 1 to 4)
		H.dmrun_step_pixels(6, 6, update_direction = TRUE)
	TEST_ASSERT(H.x >= bx + 3, "FB-290: diagonal NE slide hitting doorframe + wall-side closet must nudge into open doorway (got [H.x],[H.y] step=[H.step_x],[H.step_y])")
	qdel(CL_snag)

	qdel(AL)
	var/turf/t_unwall_b = locate(bx + 3, by + 3, bz)
	var/turf/t_unwall_t = locate(bx + 3, by + 5, bz)
	t_unwall_b.ChangeTurf(/turf/open/floor/iron)
	t_unwall_t.ChangeTurf(/turf/open/floor/iron)

	// === 4. Zero 1x cross-turf floor hazard leakage ===
	var/turf/open/t_hz_safe = locate(bx + 4, by + 2, bz)
	var/turf/open/t_hz_trap = locate(bx + 5, by + 2, bz)
	var/obj/item/restraints/legcuffs/beartrap/BT = new(t_hz_trap)
	BT.armed = TRUE
	BT.pixel_x = 0
	BT.pixel_y = 0
	H.forceMove(t_hz_safe)
	H.step_x = 10
	H.step_y = 0
	H.dmrun_step_pixels(4, 0, update_direction = TRUE) // step_x = 14 on SAFE tile A!
	TEST_ASSERT_EQUAL(H.loc, t_hz_safe, "FB-285: stayed on safe tile A")
	TEST_ASSERT(BT.armed, "FB-285: unshifted 1x beartrap on adjacent tile B must NOT snap player standing on safe tile A")
	qdel(BT)

	// === 5. Supermatter Scheme A (unified +-13px base square, zero North 32x48 overhang kill, immediate 4-way bump dust) ===
	var/turf/open/t_sm = locate(bx + 5, by + 5, bz)
	var/turf/open/t_sm_n = locate(bx + 5, by + 6, bz)
	var/turf/open/t_sm_s = locate(bx + 5, by + 4, bz)
	var/turf/open/t_sm_w = locate(bx + 4, by + 5, bz)
	var/obj/machinery/power/supermatter_crystal/SM = new(t_sm)
	TEST_ASSERT_EQUAL(dmrun_base_half(SM), 13, "Scheme A SM: base collision half-extent must be 13px")
	var/list/sm_nbox = dmrun_nav_box(SM)
	var/sm_cx = dmrun_pixel_x(SM)
	var/sm_cy = dmrun_pixel_y(SM)
	TEST_ASSERT(sm_nbox[1] == sm_cx - 13 && sm_nbox[3] == sm_cx + 13 && sm_nbox[2] == sm_cy - 13 && sm_nbox[4] == sm_cy + 13, "Scheme A SM: nav_box must be exact +-13px square")
	// Walking East/West across North safe tile (behind 32x48 visual overhang) must stay 100% safe
	H.forceMove(t_sm_n)
	H.step_x = -8
	H.step_y = 0
	for(var/i in 1 to 4)
		H.dmrun_step_pixels(4, 0, update_direction = TRUE)
	TEST_ASSERT(!QDELETED(H) && H.stat != DEAD, "Scheme A SM: walking East across North tile behind 32x48 overhang must not dust player")
	// Tapping South 4px from North tile center stays outside +-13px crystal base (safe)
	H.forceMove(t_sm_n)
	H.step_x = 0
	H.step_y = 0
	H.dmrun_step_pixels(0, -4, update_direction = TRUE)
	TEST_ASSERT(!QDELETED(H) && H.stat != DEAD, "Scheme A SM: staying outside +-13px base on North tile must not dust player")
	// Diagonal corridor slide NE beside SM on West tile must NOT dust player
	H.forceMove(t_sm_w)
	H.step_x = 6
	H.step_y = 0
	H.dmrun_step_pixels(6, 8, update_direction = TRUE)
	TEST_ASSERT(!QDELETED(H) && H.stat != DEAD, "Scheme A SM: diagonal corridor slide beside SM must not dust player")
	// Intentionally walking straight into +-13px base from North, South, and West must dust immediately (zero artificial delay shield)
	var/mob/living/carbon/human/consistent/H_sm_n = EASY_ALLOCATE()
	H_sm_n.forceMove(t_sm_n)
	H_sm_n.step_x = 0
	H_sm_n.step_y = -4
	H_sm_n.dmrun_step_pixels(0, -4, update_direction = TRUE)
	TEST_ASSERT(QDELETED(H_sm_n) || H_sm_n.stat == DEAD, "Scheme A SM: walking straight South into +-13px base must dust immediately")
	var/mob/living/carbon/human/consistent/H_sm_s = EASY_ALLOCATE()
	H_sm_s.forceMove(t_sm_s)
	H_sm_s.step_x = 0
	H_sm_s.step_y = 6
	// SS14 2.5D ground footprint ([-8,-14,+8,+4]): upper body/head hovering visually near SM at step_y=+10 stays safe;
	// walking straight North until the ground footprint actually hits SM's +-13px base dusts immediately.
	H_sm_s.dmrun_step_pixels(0, 4, update_direction = TRUE)
	TEST_ASSERT(!QDELETED(H_sm_s) && H_sm_s.stat != DEAD, "SS14 2.5D SM: upper-body overhang south of SM (feet outside +-13px base) must stay safe")
	H_sm_s.step_y = 14
	H_sm_s.dmrun_step_pixels(0, 4, update_direction = TRUE)
	TEST_ASSERT(QDELETED(H_sm_s) || H_sm_s.stat == DEAD, "Scheme A SM: walking straight North into +-13px base must dust immediately")
	var/mob/living/carbon/human/consistent/H_sm_w = EASY_ALLOCATE()
	H_sm_w.forceMove(t_sm_w)
	H_sm_w.step_x = 10
	H_sm_w.step_y = 0
	H_sm_w.dmrun_step_pixels(4, 0, update_direction = TRUE)
	TEST_ASSERT(QDELETED(H_sm_w) || H_sm_w.stat == DEAD, "Scheme A SM: walking straight East into +-13px base must dust immediately")
	qdel(SM)

	// === 6. FB-291 / FB-289 #1: Oversized jungle trees stay within 1x1 tile; 1-tile gap is freely passable ===
	var/turf/open/t_tree_w = locate(bx + 1, by + 5, bz)
	var/turf/open/t_tree_e = locate(bx + 3, by + 5, bz)
	var/turf/open/t_tree_start = locate(bx + 2, by + 4, bz)
	var/turf/open/t_tree_end = locate(bx + 2, by + 6, bz)
	var/obj/structure/flora/tree/jungle/TR1 = new(t_tree_w)
	var/obj/structure/flora/tree/jungle/TR2 = new(t_tree_e)
	var/tree_half = dmrun_base_half(TR1)
	TEST_ASSERT(tree_half <= 13, "FB-291: /obj/structure/flora/tree/jungle base_half must be <= 13 (got [tree_half])")
	H.forceMove(t_tree_start)
	H.step_x = 0
	H.step_y = 0
	for(var/i in 1 to 8)
		H.dmrun_step_pixels(0, 8, update_direction = TRUE)
	TEST_ASSERT_EQUAL(H.loc, t_tree_end, "FB-291: 1-tile gap between two jungle trees must be freely passable (got [H.x],[H.y])")
	qdel(TR1)
	qdel(TR2)

	// === 7. FB-289 #3: Pushing unanchored crate into delivery_chute intake succeeds even with open floor beside it ===
	var/mob/living/carbon/human/consistent/H_chute = EASY_ALLOCATE()
	H_chute.move_intent = MOVE_INTENT_RUN
	var/turf/open/t_pusher = locate(bx + 3, by + 1, bz)
	var/turf/open/t_crate = locate(bx + 4, by + 1, bz)
	var/turf/open/t_chute = locate(bx + 5, by + 1, bz)
	var/obj/machinery/disposal/delivery_chute/DC = new(t_chute)
	DC.setDir(WEST)
	var/obj/structure/closet/crate/CR = new(t_crate)
	CR.anchored = FALSE
	H_chute.forceMove(t_pusher)
	H_chute.step_x = 0
	H_chute.step_y = 0
	for(var/i in 1 to 10)
		INVOKE_ASYNC(H_chute, TYPE_PROC_REF(/atom/movable, dmrun_step_pixels), 8, 0, TRUE)
		if(CR.loc == DC)
			break
	TEST_ASSERT_EQUAL(CR.loc, DC, "FB-289 #3: pushing unanchored crate into delivery_chute intake must succeed (loc=[CR.loc])")
	qdel(CR)
	qdel(DC)

	// === 8. FB-289 #5: Destroying mounted_machine_gun must NOT qdel last_target_atom target ===
	var/mob/living/carbon/human/consistent/target_mob = EASY_ALLOCATE()
	target_mob.forceMove(locate(bx + 6, by + 6, bz))
	var/obj/machinery/mounted_machine_gun/MMG = new(locate(bx + 6, by + 5, bz))
	MMG.last_target_atom = WEAKREF(target_mob)
	qdel(MMG)
	TEST_ASSERT(!QDELETED(target_mob), "FB-289 #5: destroying mounted_machine_gun must NOT qdel its weakref target")

	// === 9. FB-277: Upgraded sunglasses / HUDs (e.g. Captain's sunglasses) must NOT be consumed by HUD crafting ===
	var/datum/crafting_recipe/medsec_recipe = GLOB.crafting_recipes_by_typepath[/datum/crafting_recipe/hudsunguardmed]
	TEST_ASSERT_NOTNULL(medsec_recipe, "FB-277: /datum/crafting_recipe/hudsunguardmed must remain registered under its original path")
	var/datum/crafting_recipe/hudsunsec_recipe = GLOB.crafting_recipes_by_typepath[/datum/crafting_recipe/hudsunsec]
	var/datum/crafting_recipe/secpatch_recipe = GLOB.crafting_recipes_by_typepath[/datum/crafting_recipe/secpatch]
	var/datum/crafting_recipe/engi_recipe = GLOB.crafting_recipes_by_typepath[/datum/crafting_recipe/hudsunguardengi]
	TEST_ASSERT(/obj/item/clothing/glasses/hud/security/sunglasses/guard/command in medsec_recipe.blacklist, "FB-277: medsec recipe must blacklist Captain's sunglasses")
	TEST_ASSERT(/obj/item/clothing/glasses/hud/security/sunglasses/guard/command in hudsunsec_recipe.blacklist, "FB-277: hudsunsec recipe must blacklist Captain's sunglasses")
	TEST_ASSERT(/obj/item/clothing/glasses/hud/security/sunglasses/guard/command in secpatch_recipe.blacklist, "FB-277: secpatch recipe must blacklist Captain's sunglasses")
	TEST_ASSERT(/obj/item/clothing/glasses/meson/engine in engi_recipe.blacklist, "FB-277: hudsunguardengi recipe must blacklist engineering meson goggles")
	var/mob/living/carbon/human/consistent/H_craft = EASY_ALLOCATE()
	var/turf/open/t_craft = locate(bx + 6, by + 2, bz)
	H_craft.forceMove(t_craft)
	var/obj/item/clothing/glasses/hud/security/sunglasses/guard/command/cap_shades = new(t_craft)
	H_craft.equip_to_slot_or_del(cap_shades, ITEM_SLOT_EYES)
	var/obj/item/clothing/glasses/hud/health/med_hud = new(t_craft)
	var/obj/item/clothing/glasses/sunglasses/plain_shades = new(t_craft)
	var/obj/item/stack/cable_coil/cables = new(t_craft, 5)
	var/obj/item/screwdriver/driver = new(t_craft)
	var/obj/item/wirecutters/cutters = new(t_craft)
	var/datum/component/personal_crafting/crafting = H_craft.GetComponent(/datum/component/personal_crafting)
	TEST_ASSERT_NOTNULL(crafting, "FB-277: human must have personal_crafting component")
	var/list/surr_no_sec = crafting.get_surroundings(H_craft, medsec_recipe.blacklist)
	var/fail_no_sec = crafting.perform_all_checks(H_craft, medsec_recipe, surr_no_sec, check_tools_last = TRUE)
	TEST_ASSERT(fail_no_sec, "FB-277: crafting Medsec HUDsunglasses with only Captain's sunglasses must fail")
	var/obj/item/clothing/glasses/hud/security/plain_sec_hud = new(t_craft)
	var/list/surr_with_sec = crafting.get_surroundings(H_craft, medsec_recipe.blacklist)
	var/fail_with_sec = crafting.perform_all_checks(H_craft, medsec_recipe, surr_with_sec, check_tools_last = TRUE)
	TEST_ASSERT(!fail_with_sec, "FB-277: crafting Medsec HUDsunglasses with plain Security HUD must succeed (got [fail_with_sec])")
	var/list/env_with_sec = crafting.get_environment(H_craft, medsec_recipe.blacklist)
	TEST_ASSERT(!(cap_shades in env_with_sec), "FB-277: Captain's sunglasses must be excluded from crafting environment")
	TEST_ASSERT(plain_sec_hud in env_with_sec, "FB-277: plain Security HUD must be collected in crafting environment")
	qdel(plain_sec_hud)
	qdel(med_hud)
	qdel(plain_shades)
	qdel(cables)
	qdel(driver)
	qdel(cutters)
	qdel(cap_shades)

	log_world("VERIFY_285_ALL_OK")
#endif
