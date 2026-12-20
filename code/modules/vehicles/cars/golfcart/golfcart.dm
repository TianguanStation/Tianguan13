// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
#define ENGINE_UNWRENCHED 0
#define ENGINE_WRENCHED 1
#define ENGINE_WELDED 2
#define CARGO_HITBOX_LAYER (ABOVE_ALL_MOB_LAYER)
#define CART_ROOF_LAYER (CARGO_HITBOX_LAYER + 0.01)
#define CART_LOWER_LAYER (OBJ_LAYER)
#define FAKE_GLIDE_INITIAL_SOURCE "fake_glide_initial"
#define GOLFCART_RUN_OVER_DAMAGE (25)

/obj/vehicle/ridden/golfcart
	name = "golf cart"
	desc = "An all-purpose cargo hauling vehicle."
	icon = 'icons/obj/toys/golfcart_split.dmi'
	icon_state = "front"
	max_integrity = 100
	armor_type = /datum/armor/none
	pass_flags_self = parent_type::pass_flags_self | LETPASSCLICKS
	integrity_failure = 0.5
	layer = ABOVE_MOB_LAYER
	max_occupants = 1
	key_type = /obj/item/key/golfcart
	///Perform an extra step after movement finishes?
	var/perform_extra_step = FALSE
	///Base movespeed before any modifiers. Humans run at 1.5 movedelay.
	var/static/base_movedelay = 1.25
	///Base movespeed for the hotrod before any modifiers
	var/static/hotrod_base_movedelay = 0.65
	///Particle holder for low integrity smoking
	var/obj/effect/abstract/particle_holder/smoke = null
	///Seperate image for the cargo buckled to the rear
	var/image/cargo_image = null
	///The power source for the cart. Can be replaced with an engine.
	var/obj/item/stock_parts/power_store/cell/cell = null
	///A more powerful power source for the cart.
	var/obj/item/v8_engine/engine = null
	///Can be unwrenched, wrenched, or welded
	var/engine_state = null
	///An invisible sprite that exists as a hitbox
	var/obj/golfcart_rear/child = null
	///Objects that can be buckled to the cargo hitch
	var/static/list/allowed_cargo = typecacheof(list(
		/obj/structure/closet/crate,
		/obj/structure/reagent_dispensers,
		/obj/structure/flatpack_cart,
		/obj/machinery,
		/obj/item/kirbyplants,
	))
	///Each movement requires this much energy to be drawn from the internal cell
	var/charge_per_move = STANDARD_CELL_CHARGE / 300
	///Has the final say on whether something can be buckled.
	var/static/list/banned_cargo = typecacheof(list(
		/obj/structure/reagent_dispensers/wall,
		// i mean it's a fucking door
		/obj/machinery/door,
	))
	///Is the hood open?
	var/hood_open = FALSE
#ifdef DMRUN
	/// Per-victim cooldown timestamps (REF -> next world.time) for pixel-overlap roadkill checks.
	var/tmp/list/dmrun_roadkill_cd
#endif

/obj/item/key/golfcart
	name = "golfcart key"
	desc = "A small grey key for using the golf cart."
	icon = 'icons/obj/toys/golfcart_split.dmi'

/obj/item/golfcart_kit
	name = "golfcart parts kit"
	desc = "A box containing a golf cart. Some assembly required. Batteries not included."
	icon = 'icons/obj/toys/golfcart_split.dmi'
	icon_state = "parts_kit"
	w_class = WEIGHT_CLASS_HUGE
	throw_range = 2
	item_flags = SLOWS_WHILE_IN_HAND | IMMUTABLE_SLOW
	slowdown = 2.5
	drag_slowdown = 3.5

/obj/item/golfcart_kit/examine(mob/user)
	. = ..()
	. += span_notice(LANG("obj.649b25a427194502", list(EXAMINE_HINT("screwed"))))

/obj/item/golfcart_kit/proc/play_building_noises(mob/living/user, duration)
	duration = max(duration - (1 SECONDS), 0.5 SECONDS)
	playsound(src, 'sound/items/poster/poster_ripped.ogg', 50, TRUE)
	sleep(1 SECONDS)
	if (!DOING_INTERACTION_WITH_TARGET(user, src))
		return
	playsound(src, 'sound/items/tools/screwdriver_operating.ogg', 50, TRUE)
	sleep(duration / 2)
	if (!DOING_INTERACTION_WITH_TARGET(user, src))
		return
	playsound(src, 'sound/items/tools/ratchet.ogg', 50, TRUE)
	sleep(duration / 2)
	if (!DOING_INTERACTION_WITH_TARGET(user, src))
		return
	playsound(src, 'sound/items/tools/screwdriver.ogg', 50, TRUE)

/obj/item/golfcart_kit/screwdriver_act(mob/living/user, obj/item/tool)
	if (!isturf(loc))
		user.balloon_alert(user, LANG("obj.cac4dae3b3c8f95d", null))
		return ITEM_INTERACT_BLOCKING
	user.visible_message(span_notice(LANG("obj.0c813999361c6db3", list(user, src))), span_notice(LANG("obj.cdc2203e137d04f8", list(src))))
	var/unboxing_duration = 7 SECONDS
	INVOKE_ASYNC(src, PROC_REF(play_building_noises), user, unboxing_duration * tool.toolspeed)
	if(!tool.use_tool(src, user, unboxing_duration))
		return ITEM_INTERACT_BLOCKING
	if (!isturf(loc))
		return ITEM_INTERACT_BLOCKING
	var/obj/vehicle/ridden/golfcart/cart = new(get_turf(src))
	user.visible_message(span_notice(LANG("obj.284475c7afa87947", list(user, cart))), span_notice(LANG("obj.19d6614f3825c9a6", list(cart))))
	qdel(src)

/obj/vehicle/ridden/golfcart/atom_break()
	. = ..()
	if (smoke)
		return
	smoke = new(src, /particles/smoke/ash)

/obj/vehicle/ridden/golfcart/atom_fix()
	. = ..()
	if (smoke)
		QDEL_NULL(smoke)

/obj/vehicle/ridden/golfcart/atom_destruction()
	explosion(src, devastation_range = -1, light_impact_range = 2, flame_range = 3, flash_range = 4)
	return ..()

///Jiggles the cargo_image up and down.
/obj/vehicle/ridden/golfcart/proc/shake_cargo(pixelshiftx = 2, pixelshifty = 2, duration)
	if (!cargo_image)
		return
	var/inital_pixel_x = cargo_image.pixel_x
	var/inital_pixel_y = cargo_image.pixel_y
	animate(cargo_image, pixel_x = inital_pixel_x + rand(-pixelshiftx, pixelshiftx), pixel_y = inital_pixel_y + rand(pixelshifty/2, pixelshifty), time=duration, flags=ANIMATION_PARALLEL)
	animate(pixel_x = inital_pixel_x, pixel_y = inital_pixel_y, time=duration)

/obj/vehicle/ridden/golfcart/proc/is_hotrod()
	return engine && engine_state == ENGINE_WELDED

///Called when something we crash into lands after being flinged
/obj/vehicle/ridden/golfcart/proc/thrown_mob_landed(atom/thrown_atom)
	if (!isliving(thrown_atom))
		UnregisterSignal(thrown_atom, COMSIG_MOVABLE_THROW_LANDED)
		return
	var/mob/living/thrown_mob = thrown_atom
	thrown_mob.Knockdown(3 SECONDS)
	UnregisterSignal(thrown_atom, COMSIG_MOVABLE_THROW_LANDED)

/obj/vehicle/ridden/golfcart/Bump(atom/bumped_atom)
	if (..())
		return
	if (!is_hotrod())
		return
	if(!isliving(bumped_atom))
		return
	var/mob/living/mob = bumped_atom
	if (mob in child.buckled_mobs)
		return
#ifdef DMRUN
	if(dmrun_cell_movement_enabled())
		var/throw_ang = dmrun_speed_px > 0 ? dmrun_move_angle : ((dmrun_pixel_dist(src, mob) > 0) ? dmrun_pixel_angle(src, mob) : dir2angle(dir))
		dmrun_throw_along_vector(mob, sin(throw_ang), cos(throw_ang), 2, 3)
	else
		mob.throw_at(get_edge_target_turf(mob, dir), 2, 3)
#else
	mob.throw_at(get_edge_target_turf(mob, dir), 2, 3)
#endif
	RegisterSignal(mob, COMSIG_MOVABLE_THROW_LANDED, PROC_REF(thrown_mob_landed))
	mob.visible_message(
		span_danger(LANG("obj.1395df01548a035a", list(src, mob))),
		span_userdanger(LANG("obj.95075ba06c9fcb79", list(src))),
	)

///Called when a resting victim is run over
/obj/vehicle/ridden/golfcart/proc/run_over(mob/living/victim)
	if (!has_gravity())
		victim.throw_at(get_edge_target_turf(victim, dir), 4, 3)
		RegisterSignal(victim, COMSIG_MOVABLE_THROW_LANDED, PROC_REF(thrown_mob_landed))
		return
	if (istype(victim, /mob/living/carbon))
		var/mob/living/carbon/person = victim
		if (person.body_position == LYING_DOWN)
			log_combat(src, victim, "run over", addition = "(DAMTYPE: [uppertext(BRUTE)])")
			playsound(src, 'sound/effects/pop_expl.ogg', 50, TRUE)
			playsound(src, 'sound/effects/splat.ogg', 50, TRUE)
			victim.visible_message(
				span_danger(LANG("obj.bb65eec42eebe72b", list(src, victim))),
				span_userdanger(LANG("obj.8300e9d1ec69d67c", list(src))),
			)

			var/damage = rand(GOLFCART_RUN_OVER_DAMAGE - GOLFCART_RUN_OVER_DAMAGE / 5, GOLFCART_RUN_OVER_DAMAGE + GOLFCART_RUN_OVER_DAMAGE / 5)
			//adds up to exactly 1
			person.apply_damage((1/3) * damage, BRUTE, BODY_ZONE_HEAD)
			person.apply_damage((1/3) * damage, BRUTE, BODY_ZONE_CHEST)
			person.apply_damage((1/12) * damage, BRUTE, BODY_ZONE_L_LEG)
			person.apply_damage((1/12) * damage, BRUTE, BODY_ZONE_R_LEG)
			person.apply_damage((1/12) * damage, BRUTE, BODY_ZONE_L_ARM)
			person.apply_damage((1/12) * damage, BRUTE, BODY_ZONE_R_ARM)

			add_mob_blood(person)
			var/turf/below_us = get_turf(src)
			below_us.add_mob_blood(person)

			AddComponent(/datum/component/blood_walk, \
				blood_type = /obj/effect/decal/cleanable/blood/tracks, \
				target_dir_change = TRUE, \
				transfer_blood_dna = TRUE, \
				max_blood = 4)

/obj/vehicle/ridden/golfcart/Moved(atom/old_loc, movement_dir, forced, list/old_locs, momentum_change = TRUE)
	. = ..()
	if (!is_hotrod())
		return
#ifdef DMRUN
	if(dmrun_cell_movement_enabled())
		dmrun_check_roadkill()
		return
#endif
	for(var/mob/living/future_pancake in loc)
		if (!(future_pancake in child.buckled_mobs))
			run_over(future_pancake)

#ifdef DMRUN
/obj/vehicle/ridden/golfcart/proc/dmrun_check_roadkill()
	SIGNAL_HANDLER
	if(!is_hotrod() || !dmrun_cell_movement_enabled() || !isturf(loc))
		return
	var/list/cart_box = dmrun_pixel_box(src)
	if(!cart_box)
		return
	for(var/mob/living/victim in range(1, loc))
		if(QDELETED(victim) || (victim in buckled_mobs) || (child && (victim in child.buckled_mobs)))
			continue
		var/key = REF(victim)
		if(LAZYACCESS(dmrun_roadkill_cd, key) > world.time)
			continue
		if(!dmrun_boxes_overlap(cart_box, dmrun_body_box(victim)))
			continue
		LAZYSET(dmrun_roadkill_cd, key, world.time + 1 SECONDS)
		run_over(victim)

/// Side-effect-free pixel-box clearance check for the golfcart rear bed at (target_turf, cand_sx, cand_sy).
/obj/vehicle/ridden/golfcart/proc/dmrun_child_pos_clear(turf/target_turf, cand_sx = 0, cand_sy = 0)
	if(!isturf(target_turf) || !child || QDELETED(child) || target_turf.density)
		return FALSE
	if(!target_turf.CanPass(child, get_dir(target_turf, child.loc || loc)))
		return FALSE
	var/cx = (target_turf.x - 1) * ICON_SIZE_X + cand_sx
	var/cy = (target_turf.y - 1) * ICON_SIZE_Y + cand_sy
	var/list/cbox = isturf(child.loc) ? dmrun_composite_nav_box(child, cx, cy) : dmrun_nav_box(child, cx, cy)
	if(!cbox)
		return TRUE
	var/list/near_turfs = block(
		max(1, target_turf.x - 1), max(1, target_turf.y - 1), target_turf.z,
		min(world.maxx, target_turf.x + 1), min(world.maxy, target_turf.y + 1), target_turf.z,
	)
	for(var/turf/NT as anything in near_turfs)
		if(NT != target_turf && NT.density)
			var/ncx = (NT.x - 1) * ICON_SIZE_X
			var/ncy = (NT.y - 1) * ICON_SIZE_Y
			if(dmrun_boxes_overlap(cbox, list(ncx - 16, ncy - 16, ncx + 16, ncy + 16)) && !NT.CanPass(child, get_dir(NT, target_turf)))
				return FALSE
		for(var/atom/movable/obs as anything in NT.contents)
			if(obs == child || obs == src || QDELETED(obs))
				continue
			if((buckled_mobs && (obs in buckled_mobs)) || (child.buckled_mobs && (obs in child.buckled_mobs)))
				continue
			if(!obs.density && !(obs.flags_1 & ON_BORDER_1) && !dmrun_is_nondense_blocker(obs))
				continue
			var/obs_border = dmrun_is_directional_border(obs)
			var/obs_dir = obs_border ? obs.dir : get_dir(obs, child)
			if(obs.CanPass(child, obs_dir))
				continue
			if(dmrun_box_hits_atom(cbox, obs))
				return FALSE
	return TRUE

/// Returns a clamped list(safe_sx, safe_sy) for child on behind without clipping adjacent walls/blockers, or null if behind is blocked.
/obj/vehicle/ridden/golfcart/proc/dmrun_clamp_child_step(turf/behind, want_sx, want_sy)
	if(!isturf(behind) || !child || QDELETED(child) || behind.density)
		return null
	if(dmrun_child_pos_clear(behind, want_sx, want_sy))
		return list(want_sx, want_sy)
	if(!dmrun_child_pos_clear(behind, 0, 0))
		return null
	var/cx0 = (behind.x - 1) * ICON_SIZE_X
	var/cy0 = (behind.y - 1) * ICON_SIZE_Y
	var/list/cbox0 = isturf(child.loc) ? dmrun_composite_nav_box(child, cx0, cy0) : dmrun_nav_box(child, cx0, cy0)
	var/x_left = cbox0 ? max(0, cx0 - cbox0[1]) : dmrun_base_half(child)
	var/x_right = cbox0 ? max(0, cbox0[3] - cx0) : dmrun_base_half(child)
	var/y_bot = cbox0 ? max(0, cy0 - cbox0[2]) : dmrun_base_half(child)
	var/y_top = cbox0 ? max(0, cbox0[4] - cy0) : dmrun_base_half(child)
	var/min_sx = -(ICON_SIZE_X * 0.5)
	var/max_sx = ICON_SIZE_X * 0.5 - 1
	var/min_sy = -(ICON_SIZE_Y * 0.5)
	var/max_sy = ICON_SIZE_Y * 0.5 - 1
	var/list/near_turfs = block(
		max(1, behind.x - 1), max(1, behind.y - 1), behind.z,
		min(world.maxx, behind.x + 1), min(world.maxy, behind.y + 1), behind.z,
	)
	for(var/turf/NT as anything in near_turfs)
		if(NT != behind && NT.density && !NT.CanPass(child, get_dir(NT, behind)))
			var/tx1 = (NT.x - 1) * ICON_SIZE_X - 16
			var/ty1 = (NT.y - 1) * ICON_SIZE_Y - 16
			var/tx2 = tx1 + ICON_SIZE_X
			var/ty2 = ty1 + ICON_SIZE_Y
			if(cy0 - y_bot < ty2 && cy0 + y_top > ty1)
				if(tx1 >= cx0)
					max_sx = min(max_sx, max(0, floor(tx1 - cx0 - x_right)))
				else if(tx2 <= cx0)
					min_sx = max(min_sx, -max(0, floor(cx0 - tx2 - x_left)))
			if(cx0 - x_left < tx2 && cx0 + x_right > tx1)
				if(ty1 >= cy0)
					max_sy = min(max_sy, max(0, floor(ty1 - cy0 - y_top)))
				else if(ty2 <= cy0)
					min_sy = max(min_sy, -max(0, floor(cy0 - ty2 - y_bot)))
		for(var/atom/movable/obs as anything in NT.contents)
			if(obs == child || obs == src || QDELETED(obs))
				continue
			if((buckled_mobs && (obs in buckled_mobs)) || (child.buckled_mobs && (obs in child.buckled_mobs)))
				continue
			if(!obs.density && !(obs.flags_1 & ON_BORDER_1) && !dmrun_is_nondense_blocker(obs))
				continue
			var/obs_border = dmrun_is_directional_border(obs)
			var/obs_dir = obs_border ? obs.dir : get_dir(obs, child)
			if(obs.CanPass(child, obs_dir))
				continue
			var/list/oboxes = dmrun_pixel_boxes(obs)
			if(!oboxes)
				continue
			for(var/list/obox as anything in oboxes)
				if(cy0 - y_bot < obox[4] && cy0 + y_top > obox[2])
					if(obox[1] >= cx0)
						max_sx = min(max_sx, max(0, floor(obox[1] - cx0 - x_right)))
					else if(obox[3] <= cx0)
						min_sx = max(min_sx, -max(0, floor(cx0 - obox[3] - x_left)))
				if(cx0 - x_left < obox[3] && cx0 + x_right > obox[1])
					if(obox[2] >= cy0)
						max_sy = min(max_sy, max(0, floor(obox[2] - cy0 - y_top)))
					else if(obox[4] <= cy0)
						min_sy = max(min_sy, -max(0, floor(cy0 - obox[4] - y_bot)))
	var/safe_sx = clamp(want_sx, min_sx, max_sx)
	var/safe_sy = clamp(want_sy, min_sy, max_sy)
	if(dmrun_child_pos_clear(behind, safe_sx, safe_sy))
		return list(safe_sx, safe_sy)
	if(safe_sx && dmrun_child_pos_clear(behind, safe_sx, 0))
		return list(safe_sx, 0)
	if(safe_sy && dmrun_child_pos_clear(behind, 0, safe_sy))
		return list(0, safe_sy)
	return list(0, 0)

/obj/vehicle/ridden/golfcart/dmrun_face_step(direction)
	if(child && isturf(loc) && isturf(child.loc))
		var/ddx = !!(direction & EAST) - !!(direction & WEST)
		var/ddy = !!(direction & NORTH) - !!(direction & SOUTH)
		if(ddx * dmrun_pixel_dx(src, child) + ddy * dmrun_pixel_dy(src, child) > 0)
			direction = turn(direction, 180)
	var/old_dir = dir
	. = ..(direction)
	if(dir != old_dir)
		var/turf/behind = get_step(loc, turn(dir, 180))
		var/list/safe_step = (behind && behind != get_turf(src)) ? dmrun_clamp_child_step(behind, step_x, step_y) : null
		if(!behind || (!safe_step && behind != get_turf(src)))
			setDir(old_dir)
		else
			if(safe_step && (safe_step[1] != step_x || safe_step[2] != step_y))
				dmrun_set_cell_step(src, safe_step[1], safe_step[2])
				for(var/mob/driver as anything in buckled_mobs)
					if(driver.loc == loc)
						dmrun_set_cell_step(driver, safe_step[1], safe_step[2])
			update_appearance(UPDATE_ICON)

/obj/vehicle/ridden/golfcart/dmrun_sync_attachments()
	. = ..()
	if(!dmrun_cell_movement_enabled() || !child || QDELETED(child) || !isturf(loc))
		return
	var/turf/behind = get_step(loc, turn(dir, 180))
	if(!behind)
		return
	child.set_glide_size(glide_size)
	if(child.dir != dir)
		child.setDir(dir)
	if(child.loc != behind)
		child.move_from_parent(behind)
	if(!QDELETED(child) && child.loc == behind)
		var/list/safe_step = dmrun_clamp_child_step(behind, step_x, step_y)
		var/sync_sx = safe_step ? safe_step[1] : 0
		var/sync_sy = safe_step ? safe_step[2] : 0
		if(sync_sx != step_x || sync_sy != step_y)
			dmrun_set_cell_step(src, sync_sx, sync_sy)
			for(var/mob/driver as anything in buckled_mobs)
				if(driver.loc == loc)
					dmrun_set_cell_step(driver, sync_sx, sync_sy)
		dmrun_set_cell_step(child, sync_sx, sync_sy)
		for(var/mob/rear_passenger as anything in child.buckled_mobs)
			if(rear_passenger.loc == child.loc)
				rear_passenger.set_glide_size(glide_size)
				dmrun_set_cell_step(rear_passenger, child.step_x, child.step_y)
#endif

/obj/vehicle/ridden/golfcart/mouse_drop_receive(atom/dropped, mob/user, params)
	if (child.can_load(dropped))
		return child.mouse_drop_receive(dropped, user, params)
	return ..()

/obj/vehicle/ridden/golfcart/item_interaction(mob/living/user, obj/item/attacking_item, list/modifiers)
	if (!hood_open)
		return ..()
	if (istype(attacking_item, /obj/item/v8_engine))
		if (engine || cell)
			balloon_alert(user, LANG("obj.f8f50f2f9c443901", null))
			return ITEM_INTERACT_BLOCKING
		user.transferItemToLoc(attacking_item, src)
		engine = attacking_item
		engine_state = ENGINE_UNWRENCHED
		balloon_alert(user, LANG("obj.ddc17aca2d2c2c29", list(engine)))
		return ITEM_INTERACT_SUCCESS
	if (istype(attacking_item, /obj/item/stock_parts/power_store/cell))
		if (cell || engine)
			balloon_alert(user, LANG("obj.f8f50f2f9c443901", null))
			return ITEM_INTERACT_BLOCKING
		user.transferItemToLoc(attacking_item, src)
		cell = attacking_item
		balloon_alert(user, LANG("obj.ddc17aca2d2c2c29", list(cell)))
		return ITEM_INTERACT_SUCCESS
	return ..()

/obj/vehicle/ridden/golfcart/attack_hand(mob/living/user, list/modifiers)
	if (!hood_open)
		return ..()
	if (engine && engine_state == ENGINE_UNWRENCHED)
		. = TRUE
		var/obj/item/engine_item = engine
		engine_state = null
		engine = null
		if (user.put_in_hands(engine_item))
			return
		engine_item.forceMove(drop_location())
		return
	if (isnull(cell))
		return ..()
	var/obj/item/stock_parts/power_store/cell/cell_to_take = cell
	cell = null
	. = TRUE
	if (user.put_in_hands(cell_to_take))
		return
	cell_to_take.forceMove(drop_location())

/obj/vehicle/ridden/golfcart/proc/can_wrench_engine()
	return hood_open && engine && (engine_state == ENGINE_UNWRENCHED || engine_state == ENGINE_WRENCHED)

/obj/vehicle/ridden/golfcart/proc/can_weld_engine()
	return hood_open && engine && (engine_state == ENGINE_WRENCHED || engine_state == ENGINE_WELDED)

/obj/vehicle/ridden/golfcart/proc/set_engine_state(state)
	engine_state = state
	if (engine_state == ENGINE_WELDED && icon != 'icons/obj/toys/golfcart_hotrod_split.dmi')
		icon = 'icons/obj/toys/golfcart_hotrod_split.dmi'
		update_appearance(UPDATE_ICON)
	else if (engine_state != ENGINE_WELDED && icon != initial(icon))
		icon = initial(icon)

/obj/vehicle/ridden/golfcart/wrench_act(mob/living/user, obj/item/tool)
	if (!can_wrench_engine())
		return ..()
	tool.play_tool_sound(src, 50)
	if (!tool.use_tool(src, user, 3 SECONDS, extra_checks = CALLBACK(src, PROC_REF(can_wrench_engine))))
		return ITEM_INTERACT_BLOCKING
	if (engine_state == ENGINE_WRENCHED)
		set_engine_state(ENGINE_UNWRENCHED)
	else if (engine_state == ENGINE_UNWRENCHED)
		set_engine_state(ENGINE_WRENCHED)
	playsound(src, 'sound/items/deconstruct.ogg', 50, TRUE)
	return ITEM_INTERACT_SUCCESS

/obj/vehicle/ridden/golfcart/welder_act(mob/living/user, obj/item/tool)
	if (user.combat_mode)
		return
	if(!tool.tool_start_check(user, heat_required = HIGH_TEMPERATURE_REQUIRED, amount = 1))
		return ITEM_INTERACT_BLOCKING
	. = ITEM_INTERACT_SUCCESS
	if (hood_open)
		if(!tool.use_tool(src, user, 3 SECONDS, amount = 1, volume = 50, extra_checks = CALLBACK(src, PROC_REF(can_weld_engine))))
			return ITEM_INTERACT_BLOCKING
		if (engine_state == ENGINE_WRENCHED)
			set_engine_state(ENGINE_WELDED)
		else if (engine_state == ENGINE_WELDED)
			set_engine_state(ENGINE_WRENCHED)
	else
		if(DOING_INTERACTION(user, src))
			balloon_alert(user, LANG("obj.35cf07e31eef1659", null))
			return
		if(atom_integrity >= max_integrity)
			balloon_alert(user, LANG("obj.9e4cb9c48761232b", null))
			return
		// takes 10 seconds to repair from full
		balloon_alert(user, LANG("obj.14e41daaf26561ee", null))
		if (!tool.use_tool(src, user, ((max_integrity - atom_integrity) / max_integrity * 10) SECONDS, volume = 50))
			balloon_alert(user, LANG("obj.afa6ab5da74631e1", null))
			return
		repair_damage(max_integrity - atom_integrity)
		balloon_alert(user, LANG("obj.65ced1e8b5b56733", null))
	return

/obj/vehicle/ridden/golfcart/proc/toggle_hood()
	hood_open = !hood_open
	update_appearance(UPDATE_ICON)

/obj/vehicle/ridden/golfcart/click_alt(mob/user)
	if (user in buckled_mobs)
		return ..()
	else
		to_chat(user, span_warning(LANG("obj.18543ba820f8a381", null)))
	. = CLICK_ACTION_SUCCESS
	toggle_hood()
	if (hood_open)
		to_chat(user, span_notice(LANG("obj.e5ddda5b5af8c74c", list(src))))
	else
		to_chat(user, span_notice(LANG("obj.75666cf164d2c959", list(src))))

/obj/vehicle/ridden/golfcart/examine_more(mob/user)
	. = ..()
	if (!child.cargo)
		return
	. += span_slightly_larger(LANG("obj.6c6073952cdb6d30", list(child.cargo)))
	. += child.cargo.examine(user)

/obj/vehicle/ridden/golfcart/examine(mob/user)
	. = ..()
	. += span_notice(LANG("obj.17cf29ff8498e753", null))
	if (child.cargo)
		. += span_info(LANG("obj.fe06eb834b97a046", list(child.cargo)))
	if(!in_range(user, src) && !issilicon(user) && !isobserver(user))
		. += span_warning(LANG("obj.7cb3bc2e7b3b9d8e", list(src)))
		return
	if (!engine)
		var/power = 0
		if (cell)
			power = floor(cell.charge / cell.maxcharge * 100)
		. += span_info(LANG("obj.223eda6dc8484ed3", list(power)))
	if (hood_open)
		. += span_warning(LANG("obj.bdee87bb7834ff53", null))
		if (engine)
			. += span_info(LANG("obj.18a86ba518eb3cb4", list(engine)))
			if (engine_state == ENGINE_UNWRENCHED)
				. += span_notice(LANG("obj.896ad0eee7eb618a", list(EXAMINE_HINT("wrenched"))))
			else if (engine_state == ENGINE_WRENCHED)
				. += span_notice(LANG("obj.fd57b260e13e4d28", list(EXAMINE_HINT("welded"))))
			// last state is ENGINE_WELDED
		else if (cell)
			. += span_info(LANG("obj.18a86ba518eb3cb4", list(cell)))
			. += span_smallnotice(LANG("obj.05c5ae7f4647f685", null))
		else
			. += span_info(LANG("obj.b21d2f5d4c232681", null))

///Called when something tries to pass us. Returns TRUE if it is trying to crawl past us.
/obj/vehicle/ridden/golfcart/proc/allow_crawler_through(atom/crawler)
	if (!isliving(crawler))
		return FALSE
	var/mob/living/living_crawler = crawler
	return living_crawler.body_position == LYING_DOWN

/obj/vehicle/ridden/golfcart/CanAllowThrough(atom/movable/mover, border_dir)
	. = ..()
	if (mover == child)
		return TRUE
	if (mover in child.buckled_mobs)
		return TRUE
	if (allow_crawler_through(mover))
		return TRUE

///Called for COMSIG_MOVABLE_PRE_MOVE on the golfcart front. If the rear of the cart doesn't fit where we want to go, block movement.
/obj/vehicle/ridden/golfcart/proc/pre_move(atom/source, atom/new_loc)
	SIGNAL_HANDLER

	// see if space behind new loc is free
	var/atom/behind = get_step(new_loc, turn(dir, 180))
	if ((!behind.Enter(child, child.loc)) && behind != get_step(src, 0))
		return COMPONENT_MOVABLE_BLOCK_PRE_MOVE
	// otherwise permit move
	return

///Makes movedelay a factor of base_movedelay
/obj/vehicle/ridden/golfcart/proc/set_movedelay_effect(modification)
	var/base_movedelay_effect = base_movedelay
	if (is_hotrod())
		base_movedelay_effect = hotrod_base_movedelay
	movedelay = base_movedelay_effect * modification
	child.set_glide_size(DELAY_TO_GLIDE_SIZE(movedelay))

///Sets perform_extra_step to TRUE if we are going up stairs.
/obj/vehicle/ridden/golfcart/zMove(dir, turf/target, z_move_flags)
	var/can_do_extra_step = FALSE
	if (currently_z_moving == CURRENTLY_Z_ASCENDING)
		can_do_extra_step = TRUE
	. = ..()
	if (!.)
		return
	perform_extra_step = perform_extra_step || can_do_extra_step

///Creates a fake glide effect on the golfcart and anything buckled to it. Called when moving up stairs as moving up stairs creates a two-tile move.
/obj/vehicle/ridden/golfcart/proc/fake_glide(direct)
	var/px = 0
	var/py = 0
	if (direct & NORTH)
		py -= 32
	else if (direct & SOUTH)
		py += 32
	if (direct & EAST)
		px -= 32
	else if (direct & WEST)
		px += 32
	pixel_x += px
	pixel_y += py
	child.pixel_x += px
	child.pixel_y += py
	animate(src, movedelay, pixel_x=0, pixel_y=0)
	animate(child, movedelay, pixel_x=0, pixel_y=0)
	for (var/mob/buckled in (buckled_mobs + child.buckled_mobs))
		var/inital_pixel_x = buckled.pixel_x
		var/inital_pixel_y = buckled.pixel_y
		buckled.pixel_x += px
		buckled.pixel_y += py
		animate(buckled, movedelay, pixel_x=inital_pixel_x, pixel_y=inital_pixel_y)
		if (buckled.client)
			var/client/client = buckled.client
			var/initial_client_pixel_x = client.pixel_x
			var/initial_client_pixel_y = client.pixel_y
			client.pixel_x += px
			client.pixel_y += py
			animate(client, movedelay, pixel_x=initial_client_pixel_x, pixel_y=initial_client_pixel_y)

/obj/vehicle/ridden/golfcart/Move(atom/newloc, direct, glide_size_override = 0, update_dir = TRUE)
	perform_extra_step = FALSE
	var/atom/old_loc = get_turf(src)
	var/old_dir = dir
#ifdef DMRUN
	var/reversing = FALSE
	if(dmrun_cell_movement_enabled() && child && isturf(child.loc) && isturf(loc))
		var/ddx = !!(direct & EAST) - !!(direct & WEST)
		var/ddy = !!(direct & NORTH) - !!(direct & SOUTH)
		reversing = (ddx * dmrun_pixel_dx(src, child) + ddy * dmrun_pixel_dy(src, child)) > 0
	else
		reversing = (get_turf(child) == newloc)
	if(reversing)
#else
	if (get_turf(child) == newloc)
#endif
		set_movedelay_effect(2)
		. = ..(newloc, turn(direct, 180))
	else
		set_movedelay_effect(1)
		. = ..()
	var/atom/behind = get_step(src, turn(dir, 180))
	if (old_dir != dir && get_turf(src) == old_loc)
#ifdef DMRUN
		var/turn_blocked = dmrun_cell_movement_enabled() ? isnull(dmrun_clamp_child_step(behind, step_x, step_y)) : !behind.Enter(child, child.loc)
		if (turn_blocked)
#else
		if (!behind.Enter(child, child.loc))
#endif
			setDir(old_dir)
			behind = get_step(src, turn(dir, 180))
	update_appearance(UPDATE_ICON)
	child.move_from_parent(behind)
#ifdef DMRUN
	if(dmrun_cell_movement_enabled())
		dmrun_sync_attachments()
#endif
	// working theory is that somehow the cart can't move onto stairs -> perform_extra_step is true but loc is never set to newloc
	if ((perform_extra_step && loc.z != old_loc.z) || loc.z < old_loc.z)
		// this should be called when descending Z levels, or when going up stairs
		if (!Move(get_step(src, dir), dir, glide_size_override, update_dir))
			return
		fake_glide(dir)

///Called for COMSIG_ATOM_TRIED_PASS on the golfcart front. Allows mobs buckled to the rear of the cart to not get blocked by the front of the cart.
/obj/vehicle/ridden/golfcart/proc/allow_movement_between_passengers(atom/source, atom/mover)
	SIGNAL_HANDLER

	if (mover in child.buckled_mobs)
		return COMSIG_COMPONENT_PERMIT_PASSAGE

/obj/vehicle/ridden/golfcart/Initialize(mapload, direction = null)
	. = ..()
	AddElement(/datum/element/ridable, /datum/component/riding/vehicle/golfcart)
	RegisterSignal(src, COMSIG_MOVABLE_PRE_MOVE, PROC_REF(pre_move))
#ifdef DMRUN
	RegisterSignal(src, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_check_roadkill))
#endif
	child = new /obj/golfcart_rear(null, src)
	if (isnull(direction))
		if (get_step(src, NORTH).Enter(child))
			direction = NORTH
		else if (get_step(src, EAST).Enter(child))
			direction = EAST
		else if (get_step(src, WEST).Enter(child))
			direction = WEST
		else if (get_step(src, SOUTH).Enter(child))
			direction = SOUTH
		else
			direction = SOUTH
		direction = turn(direction, 180)
	setDir(direction)
	child.loc = get_step(src, turn(dir, 180))
	update_appearance()

/obj/vehicle/ridden/golfcart/loaded/Initialize(mapload)
	. = ..()
	cell = new /obj/item/stock_parts/power_store/cell/lead(src)

/obj/vehicle/ridden/golfcart/hotrod/Initialize(mapload)
	. = ..()
	engine = new /obj/item/v8_engine(src)
	set_engine_state(ENGINE_WELDED)

/obj/vehicle/ridden/golfcart/update_appearance(updates=ALL)
	. = ..()
	child.setDir(dir)
	child.update_appearance(updates)

/obj/vehicle/ridden/golfcart/proc/get_cargo_offsets()
	var/crate_x_offset = 0
	var/crate_y_offset = 0
	if (dir & NORTH)
		crate_y_offset += -30
	else if (dir & SOUTH)
		crate_y_offset += 30
	else if (dir & EAST)
		crate_x_offset += -32
	else if (dir & WEST)
		crate_x_offset += 32
	return vector(crate_x_offset, crate_y_offset)

///Flattens the attached cargo into a list of mutable_appearances with proper layering to fit between layer and max_layer
/obj/vehicle/ridden/golfcart/proc/generate_cargo_overlay(crate_x_offset = 0, crate_y_offset = 0, layer=null, max_layer=null, shift_all=TRUE)
	if (!child.cargo)
		return
	var/obj/cargo = child.cargo
	if (!layer)
		layer = src.layer
	if (!max_layer)
		max_layer = ABOVE_ALL_MOB_LAYER
	var/vector/offsets = get_cargo_offsets()
	offsets.x += crate_x_offset
	offsets.y += crate_y_offset
	var/crate_layer_offset = 0
	if (dir & NORTH)
		crate_layer_offset = 0.01
	else if (dir & SOUTH)
		crate_layer_offset = -0.01
	var/list/overlays = list()
	if (cargo.icon)
		overlays += mutable_appearance(cargo.icon, cargo.icon_state, cargo.layer)
	overlays += cargo.update_overlays()
	var/base_cargo_layer = layer + crate_layer_offset
	for(var/i in 1 to overlays.len)
		var/entry = overlays[i]
		var/mutable_appearance/overlay = entry
		if(istext(entry))
			overlay = mutable_appearance(cargo.icon, entry, base_cargo_layer)
			overlays[i] = overlay
		// nested lists may exist and i can't be asked to flatten them
		if (!isnull(overlay))
			// preserves relative offsets
			if (overlay.layer > 0)
				overlay.layer = min(base_cargo_layer + (overlay.layer - cargo.layer), max_layer)
			else
				overlay.layer = min(base_cargo_layer + (overlay.layer * -0.01) - 0.01, max_layer)
			if (shift_all || i == 1)
				overlay.pixel_x += offsets.x
				overlay.pixel_y += offsets.y
				overlay.pixel_z += 11
	return overlays

///Gets the pixel offsets of the rear part of the golf cart
/obj/vehicle/ridden/golfcart/proc/get_rear_offset()
	var/x = 0
	var/y = 0
	if (dir & NORTH)
		y = -32
	else if (dir & SOUTH)
		y = 32
	else if (dir & EAST)
		x = -32
	else if (dir & WEST)
		x = 32
	return vector(x, y)

/obj/vehicle/ridden/golfcart/update_overlays()
	. = ..()
	// the overlays for the cart are fairly complicated.
	// the main three are the front, rear, and lower overlays
	// the front/rear overlay are the same layer
	// but the lower overlay is always below buckled mobs and the cargo

	var/mutable_appearance/lower_overlay = mutable_appearance(icon, "lower", CART_LOWER_LAYER)
	var/mutable_appearance/roof_overlay = null
	var/mutable_appearance/rear_overlay = mutable_appearance(icon, "rear", layer)
	var/vector/rear_offsets = get_rear_offset()
	rear_overlay.pixel_x = rear_offsets.x
	rear_overlay.pixel_y = rear_offsets.y
	if (dir & SOUTH)
		// however, specifically when facing south, we require another overlay.
		// it is effectively an extension of the lower overlay, but it has to be on a different tile so it has to be a different overlay
		var/mutable_appearance/floor_overlay = mutable_appearance(icon, "floor", CART_LOWER_LAYER)
		floor_overlay.pixel_y += 25
		. += floor_overlay

		lower_overlay.pixel_y = 32

		roof_overlay = mutable_appearance(icon, "roof", CART_ROOF_LAYER)
		roof_overlay.pixel_y = 32
	else if (dir & EAST)
		lower_overlay.pixel_x = -32
		lower_overlay.layer -= 0.02

		roof_overlay = mutable_appearance(icon, "roof", CART_ROOF_LAYER)
		roof_overlay.pixel_y = 31
		roof_overlay.pixel_x = -10
	else if (dir & WEST)
		lower_overlay.pixel_x = 32
		lower_overlay.layer -= 0.02

		roof_overlay = mutable_appearance(icon, "roof", CART_ROOF_LAYER)
		roof_overlay.pixel_y = 31
		roof_overlay.pixel_x = 10
	. += lower_overlay
	. += rear_overlay
	if (hood_open)
		. += mutable_appearance(icon, "hood", layer + 0.01)
	if (roof_overlay)
		. += roof_overlay

	if (child.cargo)
		// the cargo is a seperate vis_overlay so that it can be animate()d
		vis_contents -= cargo_image
		cargo_image = null
		var/vector/offsets = get_cargo_offsets()
		var/list/overlays = generate_cargo_overlay(max_layer=CARGO_HITBOX_LAYER, shift_all=FALSE)
		if (overlays.len)
			var/mutable_appearance/base_overlay = overlays[1]
			overlays.Remove(base_overlay)
			cargo_image = SSvis_overlays.add_vis_overlay(src, base_overlay.icon, base_overlay.icon_state, base_overlay.layer, plane, dir)
			cargo_image.overlays = overlays
			cargo_image.pixel_x = offsets.x
			cargo_image.pixel_y = offsets.y
			cargo_image.pixel_z = 11
			cargo_image.layer = base_overlay.layer
			vis_contents += cargo_image
	else
		cargo_image = null

///Allows mobs sitting in the rear of the cart to not shoot either the front of the cart or the driver of the cart.
/obj/vehicle/ridden/golfcart/proc/dodge_friendly_fire(mob/source, obj/projectile/projectile)
	SIGNAL_HANDLER

	if (!projectile.firer)
		return
	if (QDELETED(projectile.firer))
		return
	// so that you don't murder your driver when shooting off the back
	if (projectile.firer in child.buckled_mobs)
		return PROJECTILE_INTERRUPT_HIT_PHASE

/obj/vehicle/ridden/golfcart/post_buckle_mob(mob/living/M)
	if (M.pulling)
		M.stop_pulling()
	RegisterSignal(M, COMSIG_PROJECTILE_PREHIT, PROC_REF(dodge_friendly_fire))
	RegisterSignal(M, COMSIG_ATOM_TRIED_PASS, PROC_REF(allow_movement_between_passengers))
	return ..()

/obj/vehicle/ridden/golfcart/post_unbuckle_mob(mob/living/M)
	update_appearance(UPDATE_ICON) // because for some reason the overlays aren't properly redrawn
	UnregisterSignal(M, COMSIG_ATOM_TRIED_PASS)
	UnregisterSignal(M, COMSIG_PROJECTILE_PREHIT)
	return ..()

/obj/vehicle/ridden/golfcart/Destroy()
	UnregisterSignal(src, COMSIG_MOVABLE_PRE_MOVE)
	if (!QDELETED(child))
		qdel(child)
	child = null
	return ..()

#undef ENGINE_UNWRENCHED
#undef ENGINE_WRENCHED
#undef ENGINE_WELDED
#undef CARGO_HITBOX_LAYER
#undef CART_ROOF_LAYER
#undef CART_LOWER_LAYER
#undef FAKE_GLIDE_INITIAL_SOURCE
#undef GOLFCART_RUN_OVER_DAMAGE
