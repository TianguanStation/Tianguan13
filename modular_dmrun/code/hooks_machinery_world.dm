// Modular DMRun pixel-movement hooks for anomalies, vehicles, grapple gun, mulebot, spells, disposals, turrets, pads, doors, scanner gate, gravity bolts, immovable rod, fishing rod, medbeam, and eggs.
#ifdef DMRUN

// ============================================================================
// code/game/objects/effects/anomalies/anomalies_gravity.dm
// ============================================================================

/// Runs pixel-space gravitational pull, hazard shock, and object launching for gravity anomalies.
/// Returns TRUE if handled in pixel mode, FALSE to fall back to grid logic.
/obj/effect/anomaly/grav/proc/dmrun_anomaly_effect()
	if(!dmrun_cell_movement_enabled())
		return FALSE
	var/is_oversized = dmrun_is_oversized_transform(src)
	var/shock_r = is_oversized ? 1 : 0
	var/scan_r = is_oversized ? 2 : 0
	var/sx = dmrun_pixel_x(src)
	var/sy = dmrun_pixel_y(src)
	for(var/obj/O in orange(4, src))
		if(!O.anchored)
			if(!isnull(sx) && !isnull(sy))
				if(dmrun_pixel_dist_tiles(src, O) > 4.5)
					continue
				if(O.dmrun_can_pixel_move())
					var/dx = sx - dmrun_pixel_x(O)
					var/dy = sy - dmrun_pixel_y(O)
					var/dist = sqrt(dx * dx + dy * dy)
					if(dist > 0)
						var/pull_px = min(ICON_SIZE_ALL, dist)
						O.dmrun_step_pixels(round(dx / dist * pull_px, 1), round(dy / dist * pull_px, 1), FALSE)
					continue
			step_towards(O, src)
	for(var/mob/living/M in range(shock_r, src))
		if(!M.mob_negates_gravity())
			var/list/hbox = dmrun_mover_hazard_box(M)
			if(hbox && dmrun_box_hits_hazard(hbox, src, 12))
				gravShock(M)
	for(var/mob/living/M in orange(4, src))
		if(!M.mob_negates_gravity())
			if(!isnull(sx) && !isnull(sy))
				if(dmrun_pixel_dist_tiles(src, M) > 4.5)
					continue
				if(M.dmrun_can_pixel_move())
					var/dx = sx - dmrun_pixel_x(M)
					var/dy = sy - dmrun_pixel_y(M)
					var/dist = sqrt(dx * dx + dy * dy)
					if(dist > 0)
						var/pull_px = min(ICON_SIZE_ALL, dist)
						M.dmrun_step_pixels(round(dx / dist * pull_px, 1), round(dy / dist * pull_px, 1), FALSE)
					continue
			step_towards(M, src)
	for(var/obj/O in range(scan_r, src))
		if(O.anchored || HAS_TRAIT(O, TRAIT_UNDERFLOOR))
			continue
		if(O.loc != loc)
			var/list/obox = dmrun_mover_hazard_box(O)
			if(!obox || !dmrun_box_hits_hazard(obox, src, 12))
				continue
		var/mob/living/target = locate() in view(4, src)
		if(target && !IS_UNCONSCIOUS_OR_CRIT(target) && prob(object_launch_prob))
			O.throw_at(target, 5, 10)
	return TRUE

// ============================================================================
// code/modules/vehicles/scooter.dm
// ============================================================================

/// Steps a skateboard backwards on non-crash bump using pixel steps when enabled.
/obj/vehicle/ridden/scooter/skateboard/proc/dmrun_bump_rebound(backdir)
	if(dmrun_cell_movement_enabled() && dmrun_can_pixel_move())
		dmrun_step_direction(backdir, ICON_SIZE_ALL, FALSE)
	else
		step(src, backdir)

/// Performs a 16px pixel-step skateboard grind tick, returning TRUE if handled in pixel mode.
/obj/vehicle/ridden/scooter/skateboard/proc/dmrun_grind()
	if(!dmrun_cell_movement_enabled() || !dmrun_can_pixel_move())
		return FALSE
	set_glide_size(ICON_SIZE_ALL)
	dmrun_step_direction(dir, ICON_SIZE_ALL / 2, FALSE)
	if(!has_buckled_mobs() || !(locate(/obj/structure/table) in loc.contents) && !(locate(/obj/structure/fluff/tram_rail) in loc.contents))
		obj_flags = CAN_BE_HIT
		grinding = FALSE
		icon_state = "[initial(icon_state)]"
		return TRUE

	var/mob/living/skater = buckled_mobs[1]
	skater.adjust_stamina_loss(instability * 0.15)
	if(skater.get_stamina_loss() >= 100)
		obj_flags = CAN_BE_HIT
		playsound(src, 'sound/effects/bang.ogg', 20, TRUE)
		unbuckle_mob(skater)
		var/atom/throw_target = get_edge_target_turf(src, pick(GLOB.cardinals))
		skater.throw_at(throw_target, 2, 2)
		visible_message(span_danger(LANG("obj.4e883dbb36fdbba7", list(skater, skater.p_their()))))
		skater.Paralyze(4 SECONDS)
		grinding = FALSE
		icon_state = "[initial(icon_state)]"
		return TRUE
	if(!dmrun_grind_step_toggle)
		playsound(src, 'sound/vehicles/skateboard_roll.ogg', 50, TRUE)
	dmrun_grind_step_toggle = !dmrun_grind_step_toggle
	var/turf/location = get_turf(src)

	if(location)
		if(prob(13))
			location.hotspot_expose(1000, 1000)
			sparks.start()
		var/list/board_box = dmrun_pixel_box(src)
		for(var/mob/living/carbon/victim in range(1, location))
			if(victim == skater || victim.body_position != LYING_DOWN)
				continue
			var/key = REF(victim)
			if(LAZYACCESS(dmrun_grind_hit_cd, key) > world.time)
				continue
			if(board_box && !dmrun_boxes_overlap(board_box, dmrun_body_box(victim)))
				continue
			LAZYSET(dmrun_grind_hit_cd, key, world.time + 0.4 SECONDS)
			playsound(location, 'sound/items/trayhit/trayhit2.ogg', 40)
			victim.apply_damage(damage = 25, damagetype = BRUTE, def_zone = victim.get_random_valid_zone(even_weights = TRUE), wound_bonus = 20)
			victim.Paralyze(1.5 SECONDS)
			skater.adjust_stamina_loss(instability)
			victim.visible_message(span_danger(LANG("obj.45792a2b9bcf04d8", list(victim, skater, src))))
	addtimer(CALLBACK(src, PROC_REF(grind)), world.tick_lag)
	return TRUE

// ============================================================================
// code/modules/vehicles/cars/speedwagon.dm
// ============================================================================

/// Throws a rammed target along the speedwagon's pixel travel angle (or grid dir fallback).
/obj/vehicle/sealed/car/speedwagon/proc/dmrun_ram_throw(atom/movable/target)
	if(dmrun_cell_movement_enabled())
		var/throw_ang = dmrun_speed_px > 0 ? dmrun_move_angle : ((dmrun_pixel_dist(src, target) > 0) ? dmrun_pixel_angle(src, target) : dir2angle(dir))
		dmrun_throw_along_vector(target, sin(throw_ang), cos(throw_ang), 4, 3)
	else
		target.throw_at(get_edge_target_turf(target, dir), 4, 3)

/obj/vehicle/sealed/car/speedwagon/proc/dmrun_check_roadkill()
	SIGNAL_HANDLER
	if(!dmrun_cell_movement_enabled() || occupant_amount() == 0 || !isturf(loc))
		return
	var/list/car_box = dmrun_pixel_box(src)
	if(!car_box)
		return
	for(var/atom/future_statistic in range(2, src))
		if(future_statistic == src || QDELETED(future_statistic) || LAZYACCESS(occupants, future_statistic))
			continue
		if(!future_statistic.density && !ishuman(future_statistic))
			continue
		var/key = REF(future_statistic)
		if(LAZYACCESS(dmrun_roadkill_cd, key) > world.time)
			continue
		if(!dmrun_boxes_overlap(car_box, dmrun_body_box(future_statistic)))
			continue
		LAZYSET(dmrun_roadkill_cd, key, world.time + 1 SECONDS)
		Bump(future_statistic)

// ============================================================================
// code/modules/vehicles/cars/clowncar.dm
// ============================================================================

/// Verifies pixel AABB overlap and cooldown before squishing a lying carbon under the clown car.
/obj/vehicle/sealed/car/clowncar/proc/dmrun_allow_roadkill(mob/living/carbon/target_pancake)
	if(!dmrun_cell_movement_enabled())
		return TRUE
	var/key = REF(target_pancake)
	if(LAZYACCESS(dmrun_roadkill_cd, key) > world.time)
		return FALSE
	if(!dmrun_boxes_overlap(dmrun_pixel_box(src), dmrun_body_box(target_pancake)))
		return FALSE
	LAZYSET(dmrun_roadkill_cd, key, world.time + 1.5 SECONDS)
	return TRUE

/obj/vehicle/sealed/car/clowncar/proc/dmrun_check_roadkill()
	SIGNAL_HANDLER
	if(!dmrun_cell_movement_enabled() || !has_gravity() || !isturf(loc))
		return
	var/list/car_box = dmrun_pixel_box(src)
	if(!car_box)
		return
	for(var/mob/living/carbon/victim in range(1, loc))
		if(QDELETED(victim) || victim.body_position != LYING_DOWN || HAS_TRAIT(victim, TRAIT_INCAPACITATED) || LAZYACCESS(occupants, victim))
			continue
		if(LAZYACCESS(dmrun_roadkill_cd, REF(victim)) > world.time)
			continue
		if(!dmrun_boxes_overlap(car_box, dmrun_body_box(victim)))
			continue
		check_crossed(src, victim)

// ============================================================================
// code/modules/vehicles/atv.dm
// ============================================================================

/// Syncs mounted ATV turret cell step offsets during grid Moved().
/obj/vehicle/ridden/atv/turret/proc/dmrun_sync_turret_step()
	if(dmrun_cell_movement_enabled())
		dmrun_set_cell_step(turret, step_x, step_y)

/// Keeps the mounted ATV turret aligned in pixel coordinates, glide, and layer during pixel moves.
/obj/vehicle/ridden/atv/turret/proc/dmrun_sync_turret()
	if(!dmrun_cell_movement_enabled() || !turret || QDELETED(turret) || !isturf(loc))
		return
	if(turret.loc != loc)
		turret.forceMove(loc)
	turret.set_glide_size(glide_size)
	dmrun_set_cell_step(turret, step_x, step_y)
	switch(dir)
		if(NORTH)
			turret.pixel_x = base_pixel_x
			turret.pixel_y = base_pixel_y + 4
			turret.layer = ABOVE_MOB_LAYER
		if(EAST)
			turret.pixel_x = base_pixel_x - 12
			turret.pixel_y = base_pixel_y + 4
			turret.layer = OBJ_LAYER
		if(SOUTH)
			turret.pixel_x = base_pixel_x
			turret.pixel_y = base_pixel_y + 4
			turret.layer = OBJ_LAYER
		if(WEST)
			turret.pixel_x = base_pixel_x + 12
			turret.pixel_y = base_pixel_y + 4
			turret.layer = OBJ_LAYER

// ============================================================================
// code/modules/mining/equipment/grapple_gun.dm
// ============================================================================

/// Fires the grapple hook projectile using pixel-aimed trajectory when cell movement is enabled.
/// Returns the fired projectile atom, or null if the target is already reachable and firing is blocked.
/obj/item/grapple_gun/proc/dmrun_fire_grapple_hook(atom/target, turf/attacked_atom, mob/living/user, list/modifiers)
	if(dmrun_cell_movement_enabled())
		if(target.IsReachableBy(user))
			return null
		var/turf/startloc = get_turf(user)
		var/obj/projectile/grapple_hook/hook_proj = new(startloc)
		hook_proj.starting = startloc
		hook_proj.firer = user
		hook_proj.fired_from = src
		hook_proj.original = target
		hook_proj.aim_projectile(target, user, modifiers)
		playsound(src, 'sound/items/weapons/zipline_fire.ogg', vol = 100, vary = TRUE)
		hook_proj.fire()
		return hook_proj
	var/list/turf_list = (get_line(user, attacked_atom) - get_turf(src))
	for(var/turf/singular_turf as anything in turf_list)
		if(ischasm(singular_turf))
			continue
		if(!singular_turf.is_blocked_turf())
			continue
		attacked_atom = singular_turf
		break
	if(attacked_atom.IsReachableBy(user))
		return null
	return fire_projectile(/obj/projectile/grapple_hook, attacked_atom, 'sound/items/weapons/zipline_fire.ogg')

/// Applies pixel-vector knockback when a ziplining user collides with a living target.
/// Returns TRUE if handled in pixel mode, FALSE to fall back to grid throw.
/obj/item/grapple_gun/proc/dmrun_strike_knockback(mob/living/source, mob/living/victim)
	if(!dmrun_cell_movement_enabled())
		return FALSE
	var/kb_dx = dmrun_pixel_dx(source, victim)
	var/kb_dy = dmrun_pixel_dy(source, victim)
	if(!kb_dx && !kb_dy)
		var/kb_ang = dir2angle(source.dir)
		kb_dx = sin(kb_ang)
		kb_dy = cos(kb_ang)
	dmrun_throw_along_vector(victim, kb_dx, kb_dy, 3, 1, source, spin = TRUE)
	return TRUE

// ============================================================================
// code/modules/mob/living/basic/bots/mulebot/mulebot_movement.dm
// ============================================================================

/// Registers pixel-step roadkill tracking and runs overlap check on mulebot movement.
/mob/living/basic/bot/mulebot/proc/dmrun_handle_movement_roadkill()
	if(dmrun_cell_movement_enabled())
		RegisterSignal(src, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_on_pixel_step_roadkill), override = TRUE)
		dmrun_check_pixel_roadkill()
	else
		for(var/mob/living/carbon/human/future_pancake in loc)
			if(future_pancake.body_position == LYING_DOWN)
				run_over(future_pancake)

/mob/living/basic/bot/mulebot/proc/dmrun_on_pixel_step_roadkill(datum/source, old_step_x, old_step_y, new_step_x, new_step_y)
	SIGNAL_HANDLER
	dmrun_check_pixel_roadkill()

/mob/living/basic/bot/mulebot/proc/dmrun_check_pixel_roadkill()
	if(!dmrun_cell_movement_enabled() || QDELETED(src) || !isturf(loc))
		dmrun_runover_refs = null
		return
	if(!isnull(buckled) || !isnull(pulledby) || !isnull(throwing) || !has_gravity())
		dmrun_runover_refs = null
		return
	var/list/mule_box = dmrun_pixel_box(src)
	if(!mule_box)
		dmrun_runover_refs = null
		return
	if(length(dmrun_runover_refs))
		var/list/stale_keys
		for(var/key in dmrun_runover_refs)
			var/datum/weakref/wr = dmrun_runover_refs[key]
			var/mob/living/carbon/human/prev = wr?.resolve()
			if(!prev || QDELETED(prev) || !isturf(prev.loc) || prev.z != z || prev.body_position != LYING_DOWN || !dmrun_boxes_overlap(mule_box, dmrun_body_box(prev)))
				LAZYADD(stale_keys, key)
		if(stale_keys)
			dmrun_runover_refs -= stale_keys
			if(!length(dmrun_runover_refs))
				dmrun_runover_refs = null
	var/turf/origin = loc
	var/min_tx = clamp(floor((mule_box[1] + 8) / ICON_SIZE_X) + 1, max(1, origin.x - 1), min(world.maxx, origin.x + 1))
	var/min_ty = clamp(floor((mule_box[2] + 8) / ICON_SIZE_Y) + 1, max(1, origin.y - 1), min(world.maxy, origin.y + 1))
	var/max_tx = clamp(floor((mule_box[3] + 24) / ICON_SIZE_X) + 1, max(1, origin.x - 1), min(world.maxx, origin.x + 1))
	var/max_ty = clamp(floor((mule_box[4] + 24) / ICON_SIZE_Y) + 1, max(1, origin.y - 1), min(world.maxy, origin.y + 1))
	var/list/scan_turfs = (min_tx == max_tx && min_ty == max_ty) ? list(locate(min_tx, min_ty, origin.z)) : block(min_tx, min_ty, origin.z, max_tx, max_ty, origin.z)
	for(var/turf/T as anything in scan_turfs)
		if(!T)
			continue
		for(var/mob/living/carbon/human/future_pancake in T.contents)
			if(QDELETED(future_pancake) || future_pancake.body_position != LYING_DOWN)
				continue
			var/key = REF(future_pancake)
			if(LAZYACCESS(dmrun_runover_refs, key))
				continue
			if(!dmrun_boxes_overlap(mule_box, dmrun_body_box(future_pancake)))
				continue
			LAZYSET(dmrun_runover_refs, key, WEAKREF(future_pancake))
			run_over(future_pancake)
			if(QDELETED(src) || loc != origin)
				return

// ============================================================================
// code/modules/spells/spell_types/cone/_cone.dm
// ============================================================================

/// Applies cone spell effects with pixel distance, ray-clear density filtering, and oversized-atom hits.
/// Returns TRUE if handled in pixel mode, FALSE to fall back to grid logic.
/datum/action/cooldown/spell/cone/proc/dmrun_do_cone_effects(list/target_turf_list, atom/caster, level = 1)
	if(!dmrun_cell_movement_enabled() || !caster || QDELETED(caster))
		return FALSE
	var/caster_px = dmrun_pixel_x(caster)
	var/caster_py = dmrun_pixel_y(caster)
	var/max_cone_px = (cone_levels + 0.6) * ICON_SIZE_ALL
	var/list/hit_movables = list()
	for(var/turf/target_turf as anything in target_turf_list)
		if(QDELETED(target_turf))
			continue

		do_turf_cone_effect(target_turf, caster, level)
		if(!isopenturf(target_turf))
			continue

		for(var/atom/movable/movable_content as anything in target_turf)
			if(hit_movables[movable_content])
				continue
			if(dmrun_pixel_dist(caster, movable_content) > max_cone_px)
				continue
			if(respect_density && isnum(caster_px) && isnum(caster_py))
				var/mx = dmrun_pixel_x(movable_content)
				var/my = dmrun_pixel_y(movable_content)
				if(isnum(mx) && isnum(my) && !dmrun_pixel_ray_clear(caster_px, caster_py, mx, my, target_turf.z, movable_content, ismovable(caster) ? caster : null, PASSTABLE))
					continue
			hit_movables[movable_content] = TRUE
			if(isobj(movable_content))
				do_obj_cone_effect(movable_content, caster, level)
			else if(isliving(movable_content))
				do_mob_cone_effect(movable_content, caster, level)

	if(length(target_turf_list))
		var/turf/sample_t = null
		var/min_tx = null
		var/min_ty = null
		var/max_tx = null
		var/max_ty = null
		for(var/turf/target_turf as anything in target_turf_list)
			if(!istype(target_turf))
				continue
			if(isnull(min_tx))
				sample_t = target_turf
				min_tx = target_turf.x
				min_ty = target_turf.y
				max_tx = target_turf.x
				max_ty = target_turf.y
			else
				if(target_turf.x < min_tx)
					min_tx = target_turf.x
				if(target_turf.y < min_ty)
					min_ty = target_turf.y
				if(target_turf.x > max_tx)
					max_tx = target_turf.x
				if(target_turf.y > max_ty)
					max_ty = target_turf.y
		var/list/atom/movable/oversized = (sample_t && isnum(min_tx)) ? dmrun_get_oversized_atoms(sample_t.z, min_tx, min_ty, max_tx, max_ty, 0) : null
		if(length(oversized))
			for(var/atom/movable/big_atom as anything in oversized)
				if(big_atom == caster || QDELETED(big_atom) || !isturf(big_atom.loc) || big_atom.z != sample_t.z || hit_movables[big_atom])
					continue
				var/list/bbox = dmrun_visual_box(big_atom)
				if(!bbox)
					continue
				var/overlaps = FALSE
				for(var/turf/target_turf as anything in target_turf_list)
					if(isopenturf(target_turf) && dmrun_boxes_overlap(bbox, dmrun_pixel_box(target_turf)))
						overlaps = TRUE
						break
				if(!overlaps)
					continue
				hit_movables[big_atom] = TRUE
				if(isobj(big_atom))
					do_obj_cone_effect(big_atom, caster, level)
				else if(isliving(big_atom))
					do_mob_cone_effect(big_atom, caster, level)
	return TRUE

// ============================================================================
// code/modules/spells/spell_types/aoe_spell/repulse.dm
// ============================================================================

/// Applies pixel-distance epicenter check and continuous radial vector throw for Repulse spells.
/// Returns TRUE if handled in pixel mode, FALSE to fall back to grid logic.
/datum/action/cooldown/spell/aoe/repulse/proc/dmrun_cast_on_thing_in_aoe(atom/movable/victim, atom/caster)
	if(!dmrun_cell_movement_enabled())
		return FALSE
	var/dist_from_caster = dmrun_pixel_dist_tiles(victim, caster)
	if(dist_from_caster <= 0.35)
		if(isliving(victim))
			var/mob/living/victim_living = victim
			victim_living.Paralyze(10 SECONDS)
			victim_living.adjust_brute_loss(5)
			to_chat(victim, span_userdanger(LANG("datum.2f9d3559809d46c9", list(caster))))
	else
		if(sparkle_path)
			var/sparkle_dir = dmrun_pixel_dir(caster, victim) || get_dir(caster, victim)
			new sparkle_path(get_turf(victim), sparkle_dir)

		if(isliving(victim))
			var/mob/living/victim_living = victim
			victim_living.Paralyze(4 SECONDS)
			to_chat(victim, span_userdanger(LANG("datum.89c0ade9edf9d367", list(caster))))

		var/throw_range = clamp((max_throw - (clamp(dist_from_caster - 2, 0, dist_from_caster))), 3, max_throw)
		var/vx = dmrun_pixel_dx(caster, victim)
		var/vy = dmrun_pixel_dy(caster, victim)
		if(!vx && !vy)
			var/rand_ang = rand(0, 359)
			vx = sin(rand_ang)
			vy = cos(rand_ang)
		dmrun_throw_along_vector(victim, vx, vy, round(throw_range, 1), 1, ismob(caster) ? caster : null, force = repulse_force)
	return TRUE

// ============================================================================
// code/modules/recycling/disposal/bin.dm
// ============================================================================

/// Checks if an item/object is scaled too large to enter this disposal unit, notifying user if given.
/obj/machinery/disposal/proc/dmrun_reject_item(atom/movable/AM, mob/user = null)
	if(dmrun_effective_scale(AM) > dmrun_effective_scale(src) * 1.8)
		if(user)
			to_chat(user, span_warning(LANG("obj.704f939835cbf775", list(AM, src))))
		return TRUE
	return FALSE

/// Checks if a mob is scaled too large to be shoved into this disposal unit.
/obj/machinery/disposal/proc/dmrun_mob_too_big(mob/living/target)
	return dmrun_mob_scale(target) > dmrun_effective_scale(src) * 1.5

/// Checks if a mob is too large (by pixel scale or mob_size relative to scaled bin) to be stuffed in.
/obj/machinery/disposal/proc/dmrun_mob_too_big_for_stuff(mob/living/target)
	var/mob_scale = dmrun_mob_scale(target)
	var/bin_scale = dmrun_effective_scale(src)
	return mob_scale > bin_scale * 1.5 || (target.mob_size > MOB_SIZE_HUMAN && !(bin_scale > 1.25 && mob_scale <= bin_scale * 1.5))

/// Validates atom scale and pixel/grid entry direction alignment for delivery chutes.
/obj/machinery/disposal/delivery_chute/proc/dmrun_can_enter_chute(atom/movable/AM)
	if(isliving(AM) && dmrun_mob_scale(AM) > dmrun_effective_scale(src) * 1.5)
		to_chat(AM, span_warning(LANG("obj.704f939835cbf775", list(AM, src))))
		return FALSE
	if(!isliving(AM) && dmrun_effective_scale(AM) > dmrun_effective_scale(src) * 1.8)
		return FALSE
	if(dmrun_cell_movement_enabled())
		if(dmrun_pixel_cardinal_dir(src, AM) != dir)
			return FALSE
		var/perp_off = (dir & (NORTH | SOUTH)) ? abs(dmrun_pixel_dx(src, AM)) : abs(dmrun_pixel_dy(src, AM))
		if(perp_off > 16)
			return FALSE
		return TRUE
	switch(dir)
		if(NORTH)
			if(AM.loc.y != loc.y + 1)
				return FALSE
		if(EAST)
			if(AM.loc.x != loc.x + 1)
				return FALSE
		if(SOUTH)
			if(AM.loc.y != loc.y - 1)
				return FALSE
		if(WEST)
			if(AM.loc.x != loc.x - 1)
				return FALSE
	return TRUE

// ============================================================================
// code/game/machinery/porta_turret/portable_turret.dm
// ============================================================================

// Matches TURRET_STUN in code/game/machinery/porta_turret/portable_turret.dm.
#define DMRUN_TURRET_STUN 0

/obj/machinery/porta_turret/proc/dmrun_shot_clear(atom/movable/target, turf/fire_turf = null)
	if(!target)
		return FALSE
	var/turf/T = fire_turf || get_turf(src)
	if(!istype(T))
		return FALSE
	if(!fire_turf && T.density)
		if(wall_turret_direction)
			var/turf/closer = get_step(T, wall_turret_direction)
			if(istype(closer) && !closer.is_blocked_turf() && T.Adjacent(closer))
				T = closer
		else
			var/target_dir = dmrun_pixel_dir(T, target) || get_dir(T, target)
			for(var/d in list(0, -45, 45))
				var/turf/closer = get_step(T, turn(target_dir, d))
				if(istype(closer) && !closer.is_blocked_turf() && T.Adjacent(closer))
					T = closer
					break
	var/atom/origin = (T == loc) ? src : T
	var/sx = dmrun_pixel_x(origin)
	var/sy = dmrun_pixel_y(origin)
	var/tx = dmrun_pixel_x(target)
	var/ty = dmrun_pixel_y(target)
	if(isnull(sx) || isnull(sy) || isnull(tx) || isnull(ty))
		return FALSE
	var/obj/projectile/proj_type = (mode == DMRUN_TURRET_STUN) ? stun_projectile : lethal_projectile
	var/proj_pass = ispath(proj_type, /obj/projectile) ? (initial(proj_type.pass_flags) | initial(proj_type.projectile_phasing)) : PASSTABLE
	return dmrun_pixel_ray_clear(sx, sy, tx, ty, T.z, target, src, proj_pass)

#undef DMRUN_TURRET_STUN

// ============================================================================
// code/game/machinery/launch_pad.dm & code/game/machinery/quantum_pad.dm
// ============================================================================

/// Computes the world-pixel center of a launchpad teleport source, or null if grid mode.
/obj/machinery/launchpad/proc/dmrun_get_pad_origin(turf/source, sending)
	if(!dmrun_cell_movement_enabled() || !isturf(source))
		return null
	var/src_px = (source.x - 1) * ICON_SIZE_X + (sending ? step_x : 0)
	var/src_py = (source.y - 1) * ICON_SIZE_Y + (sending ? step_y : 0)
	return list(src_px, src_py)

/// Computes the world-pixel center of a quantum pad, or null if grid mode or off-turf.
/obj/machinery/quantumpad/proc/dmrun_get_pad_origin()
	if(!dmrun_cell_movement_enabled())
		return null
	var/turf/src_turf = get_turf(src)
	var/src_px = dmrun_pixel_x(src)
	var/src_py = dmrun_pixel_y(src)
	if(!isturf(src_turf) || isnull(src_px) || isnull(src_py))
		return null
	return list(src_px, src_py)

/// Collects movable candidates overlapping the 24x24 pixel pad box around source (or source.contents in grid mode).
/proc/dmrun_pad_collect_candidates(atom/movable/pad, turf/source, list/pad_origin)
	if(!pad_origin || !isturf(source))
		return source ? source.contents : list()
	var/list/pad_candidates = list()
	var/src_px = pad_origin[1]
	var/src_py = pad_origin[2]
	var/list/pad_box = list(src_px - 12, src_py - 12, src_px + 12, src_py + 12)
	var/list/scan_turfs = block(
		max(1, source.x - 1), max(1, source.y - 1), source.z,
		min(world.maxx, source.x + 1), min(world.maxy, source.y + 1), source.z,
	)
	for(var/turf/T as anything in scan_turfs)
		for(var/atom/movable/M as anything in T.contents)
			if(M == pad || QDELETED(M))
				continue
			if(T == source)
				if(dmrun_boxes_overlap(pad_box, dmrun_nav_box(M)))
					pad_candidates += M
			else if(dmrun_boxes_overlap(pad_box, dmrun_nav_box(M)) && dmrun_turf_adj_clear(source, T, M, M))
				pad_candidates += M
	return pad_candidates

/// Captures a teleported atom's clamped relative pixel offset from the source pad center.
/proc/dmrun_pad_capture_offset(atom/movable/ROI, list/pad_origin)
	if(!pad_origin)
		return null
	var/rx = dmrun_pixel_x(ROI)
	var/ry = dmrun_pixel_y(ROI)
	if(isnull(rx) || isnull(ry))
		return null
	return list(clamp(round(rx - pad_origin[1], 1), -12, 12), clamp(round(ry - pad_origin[2], 1), -12, 12))

/// Restores a teleported atom's relative pixel offset on the destination turf, clamped away from dense walls.
/proc/dmrun_pad_apply_offset(atom/movable/ROI, turf/dest, list/rel_offset)
	if(!rel_offset || !dmrun_cell_movement_enabled() || QDELETED(ROI) || ROI.loc != dest || !isturf(dest) || ROI.anchored)
		return
	var/rel_x = rel_offset[1]
	var/rel_y = rel_offset[2]
	if(!rel_x && !rel_y)
		return
	var/half = dmrun_base_half(ROI)
	var/max_off = max(0, 16 - half)
	if(rel_x > 0 && get_step(dest, EAST)?.density)
		rel_x = min(rel_x, max_off)
	else if(rel_x < 0 && get_step(dest, WEST)?.density)
		rel_x = max(rel_x, -max_off)
	if(rel_y > 0 && get_step(dest, NORTH)?.density)
		rel_y = min(rel_y, max_off)
	else if(rel_y < 0 && get_step(dest, SOUTH)?.density)
		rel_y = max(rel_y, -max_off)
	if(rel_x || rel_y)
		dmrun_set_cell_step(ROI, rel_x, rel_y)

// ============================================================================
// code/game/machinery/doors/door.dm
// ============================================================================

/// Returns TRUE if any dense atom or living mob is blocking safe door closure.
/obj/machinery/door/proc/dmrun_safe_close_blocked()
	var/close_pad = dmrun_is_directional_border(src) ? -1 : -2
	var/turf/T = get_turf(src)
	var/list/check_atoms = dmrun_cell_movement_enabled() ? dmrun_atoms_overlapping_door(src, close_pad, TRUE) : T?.contents
	for(var/atom/movable/M in check_atoms)
		if((M.density || isliving(M)) && M != src && M != filler)
			return TRUE
	return FALSE

/// Pushes out living mobs grazing the doorway seam after a door becomes dense.
/obj/machinery/door/proc/dmrun_push_closing_grazers()
	if(!QDELETED(src) && density && dmrun_cell_movement_enabled())
		var/is_border_door = dmrun_is_directional_border(src)
		for(var/mob/living/grazer in dmrun_atoms_overlapping_door(src, 0, FALSE))
			if(is_border_door || (grazer.loc != loc && (!filler || grazer.loc != filler.loc)))
				dmrun_resolve_growth_overlap(grazer, FALSE, FALSE)

/// Checks pixel-overlapping mobs after closing and reopens if any are trapped.
/// Returns TRUE if handled in pixel mode, FALSE to fall back to grid logic.
/obj/machinery/door/proc/dmrun_check_for_mobs()
	if(!dmrun_cell_movement_enabled())
		return FALSE
	var/check_pad = dmrun_is_directional_border(src) ? -1 : -2
	if(locate(/mob/living) in dmrun_atoms_overlapping_door(src, check_pad, TRUE))
		sleep(0.1 SECONDS)
		open()
	return TRUE

/// Populates crush_mobs and crush_mechs using pixel door overlap (or grid locs fallback).
/obj/machinery/door/proc/dmrun_collect_crush_targets(list/mob/living/crush_mobs, list/obj/vehicle/sealed/mecha/crush_mechs)
	if(dmrun_cell_movement_enabled())
		var/list/overlapping = dmrun_atoms_overlapping_door(src, -4, TRUE)
		for(var/mob/living/future_pancake in overlapping)
			crush_mobs |= future_pancake
		for(var/obj/vehicle/sealed/mecha/mech in overlapping)
			crush_mechs |= mech
		return
	for(var/turf/checked_turf in locs)
		for(var/mob/living/future_pancake in checked_turf)
			crush_mobs |= future_pancake
		for(var/obj/vehicle/sealed/mecha/mech in checked_turf)
			crush_mechs |= mech

// ============================================================================
// code/game/machinery/doors/windowdoor.dm
// ============================================================================

/// Returns TRUE if a verified pixel step exits without hitting this windoor's border box.
/obj/machinery/door/window/proc/dmrun_allow_pixel_exit(atom/movable/leaving)
	if(leaving.dmrun_pixel_step_verified && leaving.dmrun_step_destination)
		var/dest_cx = (leaving.dmrun_step_destination.x - 1) * ICON_SIZE_X + leaving.dmrun_step_x
		var/dest_cy = (leaving.dmrun_step_destination.y - 1) * ICON_SIZE_Y + leaving.dmrun_step_y
		if(!dmrun_box_hits_atom(dmrun_pixel_box(leaving, dest_cx, dest_cy), src))
			return TRUE
	return FALSE

/// Checks whether a safe windoor is blocked by pixel-overlapping atoms before closing.
/obj/machinery/door/window/proc/dmrun_window_close_blocked()
	if(safe && dmrun_cell_movement_enabled())
		for(var/atom/movable/M as anything in dmrun_atoms_overlapping_door(src, -1, TRUE))
			if((M.density || isliving(M)) && M != src && !(M.pass_flags & pass_flags_self) && (!M.anchored || isliving(M)))
				if(autoclose)
					autoclose_in(60)
				return TRUE
	return FALSE

/// Reopens a safe windoor if a living mob overlaps it after close, or nudges grazing mobs clear.
/// Returns FALSE if reopened (aborting close), TRUE otherwise.
/obj/machinery/door/window/proc/dmrun_window_post_close()
	if(safe && dmrun_cell_movement_enabled())
		for(var/mob/living/L in dmrun_atoms_overlapping_door(src, -1, TRUE))
			if(!(L.pass_flags & pass_flags_self))
				sleep(0.1 SECONDS)
				open()
				return FALSE
	if(!QDELETED(src) && density && dmrun_cell_movement_enabled())
		for(var/mob/living/grazer in dmrun_atoms_overlapping_door(src, 0, FALSE))
			if(!(grazer.pass_flags & pass_flags_self))
				dmrun_resolve_growth_overlap(grazer, FALSE, FALSE)
	return TRUE

/// Determines which side of a border windoor an opener is on using world-pixel coordinates.
/// Returns a numeric bitmask result, or null to fall back to grid logic.
/obj/machinery/door/window/proc/dmrun_window_unrestricted_side(mob/opener)
	if(!dmrun_cell_movement_enabled() || !opener)
		return null
	var/turf/T = get_turf(src)
	var/turf/OT = get_turf(opener)
	if(!T || !OT || T.z != OT.z)
		return FALSE
	var/cx = dmrun_pixel_x(src)
	var/cy = dmrun_pixel_y(src)
	var/ox = dmrun_pixel_x(opener)
	var/oy = dmrun_pixel_y(opener)
	if(!isnull(cx) && !isnull(cy) && !isnull(ox) && !isnull(oy))
		switch(dir)
			if(NORTH)
				return (oy >= cy + 14 ? NORTH : SOUTH) & unres_sides
			if(SOUTH)
				return (oy <= cy - 14 ? SOUTH : NORTH) & unres_sides
			if(EAST)
				return (ox >= cx + 14 ? EAST : WEST) & unres_sides
			if(WEST)
				return (ox <= cx - 14 ? WEST : EAST) & unres_sides
	return null

// ============================================================================
// code/game/machinery/doors/airlock.dm
// ============================================================================

/// Checks airlock doorway blockers using pixel overlap (or multi-tile grid fallback).
/// Returns null if closing is blocked, TRUE if AIRLOCK_BLOCK_FORCE_CRUSH was triggered, FALSE otherwise.
/obj/machinery/door/airlock/proc/dmrun_check_close_blockers(forced, force_crush)
	var/list/blocking_candidates
	if(dmrun_cell_movement_enabled())
		blocking_candidates = dmrun_atoms_overlapping_door(src, -2, TRUE)
	else
		blocking_candidates = list()
		for(var/turf/checked_turf in locs)
			blocking_candidates += checked_turf.contents
		var/turf/filler_turf = filler?.loc
		if(multi_tile && istype(filler_turf) && !(filler_turf in locs))
			blocking_candidates += filler_turf.contents
	var/force_crush_triggered = FALSE
	for(var/atom/movable/blocking as anything in blocking_candidates)
		if(blocking == src || blocking == filler)
			continue
		var/sigreturn = SEND_SIGNAL(blocking, COMSIG_MOVABLE_BLOCKING_AIRLOCK, src, forced, force_crush)
		if(sigreturn & AIRLOCK_BLOCK_FORCE_CRUSH)
			force_crush_triggered = TRUE
			continue

		if(blocking.density || isliving(blocking) || (length(blocking.buckled_mobs) && (locate(/mob/living) in blocking.buckled_mobs)))
			return null
	return force_crush_triggered

// ============================================================================
// code/game/machinery/scanner_gate.dm
// ============================================================================

/// Unregisters all pending pixel-step scanline watchers when the scanner gate is destroyed.
/obj/machinery/scanner_gate/proc/dmrun_clear_pending_scans()
	if(length(dmrun_pending_scans))
		for(var/atom/movable/mover as anything in dmrun_pending_scans)
			if(!QDELETED(mover))
				UnregisterSignal(mover, list(COMSIG_DMRUN_PIXEL_STEP, COMSIG_MOVABLE_MOVED, COMSIG_QDELETING))
		dmrun_pending_scans = null

/obj/machinery/scanner_gate/proc/dmrun_overlaps_scanline(atom/movable/thing)
	var/cx = dmrun_pixel_x(src)
	var/cy = dmrun_pixel_y(src)
	var/list/tbox = dmrun_nav_box(thing)
	if(isnull(cx) || isnull(cy) || !tbox)
		return FALSE
	var/list/scan_box = (dir & (EAST | WEST)) ? list(cx - 3, cy - 16, cx + 3, cy + 16) : list(cx - 16, cy - 3, cx + 16, cy + 3)
	return dmrun_boxes_overlap(scan_box, tbox)

/obj/machinery/scanner_gate/proc/dmrun_unwatch_scan(atom/movable/mover)
	SIGNAL_HANDLER
	if(!mover || !dmrun_pending_scans || !dmrun_pending_scans[mover])
		return
	dmrun_pending_scans -= mover
	UnregisterSignal(mover, list(COMSIG_DMRUN_PIXEL_STEP, COMSIG_MOVABLE_MOVED, COMSIG_QDELETING))

/obj/machinery/scanner_gate/proc/dmrun_scan_pixel_step(atom/movable/mover)
	SIGNAL_HANDLER
	if(QDELETED(src) || mover.loc != loc)
		dmrun_unwatch_scan(mover)
		return
	if(dmrun_overlaps_scanline(mover))
		dmrun_unwatch_scan(mover)
		INVOKE_ASYNC(src, PROC_REF(auto_scan), mover)

/// Defers auto-scan until an entering mover reaches the 6px center scanline plane.
/// Returns TRUE if deferred, FALSE to scan immediately.
/obj/machinery/scanner_gate/proc/dmrun_defer_scan_on_enter(atom/movable/thing)
	if(dmrun_cell_movement_enabled() && !dmrun_overlaps_scanline(thing))
		if(!dmrun_pending_scans)
			dmrun_pending_scans = list()
		if(!dmrun_pending_scans[thing])
			dmrun_pending_scans[thing] = TRUE
			RegisterSignal(thing, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_scan_pixel_step), override = TRUE)
			RegisterSignal(thing, COMSIG_MOVABLE_MOVED, PROC_REF(dmrun_unwatch_scan), override = TRUE)
			RegisterSignal(thing, COMSIG_QDELETING, PROC_REF(dmrun_unwatch_scan), override = TRUE)
		return TRUE
	return FALSE

// ============================================================================
// code/modules/projectiles/projectile/special/gravity.dm
// ============================================================================

/// Executes pixel-distance, continuous-vector gravity bolt pulses ("repulse", "attract", "chaos").
/// Returns TRUE if handled in pixel mode, FALSE to fall back to grid logic.
/proc/dmrun_gravity_bolt_hit(obj/projectile/bolt, turf/center, power, list/thrown_items, mode)
	if(!dmrun_cell_movement_enabled())
		return FALSE
	for(var/atom/movable/A in range(center, power))
		if(A == bolt || (bolt.firer && A == bolt.firer) || A.anchored || thrown_items[A])
			continue
		if(dmrun_pixel_dist_tiles(bolt, A) > power + 0.25)
			continue
		if(ismob(A))
			var/mob/M = A
			if(M.mob_negates_gravity())
				continue
		switch(mode)
			if("repulse")
				var/vx = dmrun_pixel_dx(bolt, A)
				var/vy = dmrun_pixel_dy(bolt, A)
				if(!vx && !vy)
					var/rand_ang = rand(0, 359)
					vx = sin(rand_ang)
					vy = cos(rand_ang)
				dmrun_throw_along_vector(A, vx, vy, power + 1, 1, force = MOVE_FORCE_EXTREMELY_STRONG)
			if("attract")
				var/vx = dmrun_pixel_dx(A, bolt)
				var/vy = dmrun_pixel_dy(A, bolt)
				var/dist_tiles = dmrun_pixel_dist_tiles(A, bolt)
				if(vx || vy)
					dmrun_throw_along_vector(A, vx, vy, min(power + 1, max(round(dist_tiles, 1), 1)), 1, force = MOVE_FORCE_EXTREMELY_STRONG)
			if("chaos")
				var/rand_ang = rand() * 360
				dmrun_throw_along_vector(A, sin(rand_ang), cos(rand_ang), power + 1, 1, force = MOVE_FORCE_EXTREMELY_STRONG)
		thrown_items[A] = A
	for(var/turf/F as anything in RANGE_TURFS(power, center))
		new /obj/effect/temp_visual/gravpush(F)
	return TRUE

// ============================================================================
// code/modules/events/immovable_rod/immovable_rod.dm
// ============================================================================

/// Bumps dense turfs, movables, and oversized atoms overlapping a scaled immovable rod's visual AABB.
/// Returns TRUE if the rod was qdeleted during Bump().
/obj/effect/immovablerod/proc/dmrun_bump_overlapping_atoms()
	if(!dmrun_cell_movement_enabled() || !isturf(loc))
		return FALSE
	var/list/rod_box = dmrun_visual_box(src)
	if(!rod_box)
		return FALSE
	var/min_tx = clamp(floor((rod_box[1] + ICON_SIZE_X * 0.5) / ICON_SIZE_X) + 1, 1, world.maxx)
	var/min_ty = clamp(floor((rod_box[2] + ICON_SIZE_Y * 0.5) / ICON_SIZE_Y) + 1, 1, world.maxy)
	var/max_tx = clamp(floor((rod_box[3] + ICON_SIZE_X * 0.5) / ICON_SIZE_X) + 1, 1, world.maxx)
	var/max_ty = clamp(floor((rod_box[4] + ICON_SIZE_Y * 0.5) / ICON_SIZE_Y) + 1, 1, world.maxy)
	if(min_tx < x || max_tx > x || min_ty < y || max_ty > y)
		var/scan_min_tx = max(min_tx, x - 6)
		var/scan_max_tx = min(max_tx, x + 6)
		var/scan_min_ty = max(min_ty, y - 6)
		var/scan_max_ty = min(max_ty, y + 6)
		for(var/turf/T as anything in block(scan_min_tx, scan_min_ty, z, scan_max_tx, scan_max_ty, z))
			if(T == loc)
				continue
			if(T.density && dmrun_boxes_overlap(rod_box, dmrun_pixel_box(T)))
				Bump(T)
				if(QDELETED(src))
					return TRUE
			for(var/atom/movable/to_bump as anything in T)
				if(to_bump == src || QDELETED(to_bump) || (!to_bump.density && !isliving(to_bump)))
					continue
				if(dmrun_boxes_overlap(rod_box, dmrun_visual_box(to_bump)))
					Bump(to_bump)
					if(QDELETED(src))
						return TRUE
	var/list/atom/movable/oversized_atoms = dmrun_get_oversized_atoms(z, min_tx, min_ty, max_tx, max_ty, 0)
	if(length(oversized_atoms))
		for(var/atom/movable/to_bump as anything in oversized_atoms)
			if(to_bump == src || QDELETED(to_bump) || !isturf(to_bump.loc) || to_bump.z != z || to_bump.loc == loc || (!to_bump.density && !isliving(to_bump)))
				continue
			if(dmrun_boxes_overlap(rod_box, dmrun_visual_box(to_bump)))
				Bump(to_bump)
				if(QDELETED(src))
					return TRUE
	return FALSE

// ============================================================================
// code/modules/fishing/fishing_rod.dm
// ============================================================================

/// Reels the currently hooked target toward user in pixel coordinates.
/// Returns TRUE if handled in pixel mode, FALSE to fall back to grid logic.
/obj/item/fishing_rod/proc/dmrun_reel(mob/user)
	if(!dmrun_cell_movement_enabled())
		return FALSE
	if(!isitem(currently_hooked) && dmrun_pixel_dist(currently_hooked, user) <= 20)
		QDEL_NULL(fishing_line)
		return TRUE
	var/rdx = dmrun_pixel_dx(currently_hooked, user)
	var/rdy = dmrun_pixel_dy(currently_hooked, user)
	var/rdist = sqrt(rdx * rdx + rdy * rdy)
	if(line?.fishing_line_traits & FISHING_LINE_PHASE)
		currently_hooked.forceMove(get_step_towards(currently_hooked, get_turf(src)))
	else if(rdist > 0 && currently_hooked.dmrun_can_pixel_move())
		var/step_len = min(ICON_SIZE_ALL, rdist)
		var/step_dx = round(rdx * step_len / rdist, 1)
		var/step_dy = round(rdy * step_len / rdist, 1)
		if(!step_dx && !step_dy)
			step_dx = sign(rdx)
			step_dy = sign(rdy)
		currently_hooked.dmrun_step_pixels(step_dx, step_dy, FALSE)
	else
		step_towards(currently_hooked, get_turf(src))
	if(!isitem(currently_hooked))
		if(dmrun_pixel_dist(currently_hooked, user) <= DMRUN_MELEE_REACH_PX)
			QDEL_NULL(fishing_line)
		return TRUE
	var/obj/item/item = currently_hooked
	if(dmrun_pixel_dist(item, user) <= 20 && (item.interaction_flags_item & INTERACT_ITEM_ATTACK_HAND_PICKUP))
		user.put_in_inactive_hand(item)
		QDEL_NULL(fishing_line)
	return TRUE

// ============================================================================
// code/modules/projectiles/guns/special/medbeam.dm
// ============================================================================

/// Tests exact 2D pixel segment intersection (plus 6px collinear proximity) between two medical beams.
/// Returns TRUE if they cross (or if pixel mode is disabled / coordinates unavailable).
/obj/item/gun/medbeam/proc/dmrun_beams_cross(datum/beam/other_beam)
	if(!dmrun_cell_movement_enabled())
		return TRUE
	var/ax1 = dmrun_pixel_x(current_beam.origin)
	var/ay1 = dmrun_pixel_y(current_beam.origin)
	var/ax2 = dmrun_pixel_x(current_beam.target)
	var/ay2 = dmrun_pixel_y(current_beam.target)
	var/bx1 = dmrun_pixel_x(other_beam.origin)
	var/by1 = dmrun_pixel_y(other_beam.origin)
	var/bx2 = dmrun_pixel_x(other_beam.target)
	var/by2 = dmrun_pixel_y(other_beam.target)
	if(!isnum(ax1) || !isnum(ay1) || !isnum(ax2) || !isnum(ay2) || !isnum(bx1) || !isnum(by1) || !isnum(bx2) || !isnum(by2))
		return TRUE
	var/rdx = ax2 - ax1
	var/rdy = ay2 - ay1
	var/sdx = bx2 - bx1
	var/sdy = by2 - by1
	var/denom = rdx * sdy - rdy * sdx
	var/qpx = bx1 - ax1
	var/qpy = by1 - ay1
	if(abs(denom) > 0.0001)
		var/t_param = (qpx * sdy - qpy * sdx) / denom
		var/u_param = (qpx * rdy - qpy * rdx) / denom
		if(t_param >= 0 && t_param <= 1 && u_param >= 0 && u_param <= 1)
			return TRUE
		return FALSE
	var/rlen = sqrt(rdx * rdx + rdy * rdy)
	if(rlen > 0.0001 && abs(qpx * rdy - qpy * rdx) / rlen <= 6)
		var/t0 = (qpx * rdx + qpy * rdy) / (rlen * rlen)
		var/t1 = ((bx2 - ax1) * rdx + (by2 - ay1) * rdy) / (rlen * rlen)
		if(max(t0, t1) >= 0 && min(t0, t1) <= 1)
			return TRUE
	return FALSE

// ============================================================================
// code/modules/food_and_drinks/food/egg.dm
// ============================================================================

/// Registers turf-entry squash signals for an egg during Initialize().
/obj/item/food/egg/proc/dmrun_init_squash()
	RegisterSignal(src, COMSIG_MOVABLE_MOVED, PROC_REF(dmrun_update_egg_loc))
	if(isturf(loc))
		RegisterSignal(loc, COMSIG_ATOM_ENTERED, PROC_REF(dmrun_on_entered), override = TRUE)

/obj/item/food/egg/proc/dmrun_update_egg_loc(datum/source, atom/old_loc)
	SIGNAL_HANDLER
	if(isturf(old_loc))
		UnregisterSignal(old_loc, COMSIG_ATOM_ENTERED)
	if(isturf(loc))
		RegisterSignal(loc, COMSIG_ATOM_ENTERED, PROC_REF(dmrun_on_entered), override = TRUE)

/obj/item/food/egg/proc/dmrun_on_entered(datum/source, atom/movable/AM)
	SIGNAL_HANDLER
	if(!isliving(AM) || QDELETED(src) || !isturf(loc))
		return
	var/mob/living/L = AM
	if(L.movement_type & MOVETYPES_NOT_TOUCHING_GROUND)
		return
	if(dmrun_mob_scale(L) < dmrun_effective_scale(src) * 3.0)
		return
	if(dmrun_cell_movement_enabled())
		var/list/contact_box = (L.body_position == LYING_DOWN) ? dmrun_body_box(L) : dmrun_foot_box(L)
		if(!contact_box || !dmrun_box_hits_hazard(contact_box, src, 8))
			return
	var/turf/hit_turf = get_turf(src)
	L.visible_message(span_warning("[L] squashes [src] underfoot!"), span_notice("You squash [src] underfoot."))
	playsound(hit_turf, 'sound/effects/splat.ogg', 50, TRUE)
	new /obj/effect/decal/cleanable/food/egg_smudge(hit_turf)
	reagents?.expose(hit_turf, TOUCH)
	qdel(src)

// ============================================================================
// Hazard Boundary Overlays, Neighbor Sync, and Fire/Acid Seam Deferral
// ============================================================================

/// Returns cardinal edge mask for a contiguous fire perimeter (omits closed walls and adjacent hotspots).
/obj/effect/hotspot/proc/dmrun_fire_boundary_mask()
	var/turf/T = loc
	if(!isturf(T))
		return 0
	var/mask = 0
	for(var/d in list(NORTH, SOUTH, EAST, WEST))
		var/turf/N = get_step(T, d)
		if(!N || N == T || isclosedturf(N))
			continue
		if(isopenturf(N))
			var/turf/open/NO = N
			if(NO.active_hotspot && !QDELETED(NO.active_hotspot))
				continue
		mask |= d
	return mask

/// Applies cached fire boundary + emissive overlays and tracks them in dmrun_icon_cache["__dmrun_hotspot_ov"].
/obj/effect/hotspot/proc/dmrun_apply_fire_boundary_overlay()
	if(!dmrun_icon_cache)
		dmrun_icon_cache = list()
	var/list/ov_map = dmrun_icon_cache["__dmrun_hotspot_ov"]
	var/key = REF(src)
	if(!dmrun_cell_movement_enabled() || QDELETED(src) || !isturf(loc))
		if(islist(ov_map))
			var/list/prev_off = ov_map[key]
			if(islist(prev_off))
				var/list/to_cut_off = list()
				if(prev_off[2])
					to_cut_off += prev_off[2]
				if(length(prev_off) >= 3 && prev_off[3])
					to_cut_off += prev_off[3]
				if(length(to_cut_off))
					cut_overlay(to_cut_off)
			ov_map -= key
		return
	if(!islist(ov_map))
		ov_map = list()
		dmrun_icon_cache["__dmrun_hotspot_ov"] = ov_map
	var/list/prev = ov_map[key]
	if(islist(prev))
		var/list/to_cut = list()
		if(prev[2])
			to_cut += prev[2]
		if(length(prev) >= 3 && prev[3])
			to_cut += prev[3]
		if(length(to_cut))
			cut_overlay(to_cut)
	if(length(ov_map) >= 4096)
		var/list/dead_keys
		for(var/hk in ov_map)
			var/obj/effect/hotspot/H_ref = locate(hk)
			if(!istype(H_ref) || QDELETED(H_ref))
				LAZYADD(dead_keys, hk)
		if(dead_keys)
			ov_map -= dead_keys
		if(length(ov_map) >= 4096)
			ov_map.Cut()
	var/mask = dmrun_fire_boundary_mask()
	if(!mask)
		ov_map[key] = list(0, null, null)
		return
	var/style = cold_fire ? "fire_cold" : "fire_hot"
	var/list/new_ov = dmrun_get_danger_border_overlays(style, mask, src)
	if(!length(new_ov))
		ov_map[key] = list(0, null, null)
		return
	add_overlay(new_ov)
	ov_map[key] = list(mask, new_ov[1], length(new_ov) >= 2 ? new_ov[2] : null)

/// Recomputes fire perimeter mask and swaps only old boundary overlays (without cut_overlays()) if changed.
/obj/effect/hotspot/proc/dmrun_sync_fire_boundary()
	if(!dmrun_cell_movement_enabled() || QDELETED(src) || !isturf(loc))
		return
	var/list/ov_map = dmrun_icon_cache?["__dmrun_hotspot_ov"]
	var/list/prev = islist(ov_map) ? ov_map[REF(src)] : null
	var/mask = dmrun_fire_boundary_mask()
	if(islist(prev) && prev[1] == mask)
		return
	dmrun_apply_fire_boundary_overlay()

/// Syncs fire perimeter overlays on cardinal neighbor hotspots around origin_turf.
/obj/effect/hotspot/proc/dmrun_notify_fire_neighbors(turf/origin_turf)
	if(!dmrun_cell_movement_enabled())
		return
	var/turf/T = isturf(origin_turf) ? origin_turf : get_turf(src)
	if(!T)
		return
	for(var/d in list(NORTH, SOUTH, EAST, WEST))
		var/turf/N = get_step(T, d)
		if(!N || N == T || !isopenturf(N))
			continue
		var/turf/open/NO = N
		if(NO.active_hotspot && !QDELETED(NO.active_hotspot) && NO.active_hotspot != src)
			NO.active_hotspot.dmrun_sync_fire_boundary()

/// Removes this hotspot's tracked boundary entry and notifies cardinal neighbor hotspots.
/obj/effect/hotspot/proc/dmrun_cleanup_fire_boundary(turf/origin_turf)
	var/list/ov_map = dmrun_icon_cache?["__dmrun_hotspot_ov"]
	if(islist(ov_map))
		ov_map -= REF(src)
	dmrun_notify_fire_neighbors(origin_turf)

/// Defers fire ignition when a pixel-moving living mob enters a hotspot turf with <= 0.55 foot overlap.
/obj/effect/hotspot/proc/dmrun_should_defer_fire(atom/movable/arrived)
	if(dmrun_cell_movement_enabled() && isliving(arrived) && arrived.dmrun_can_pixel_move() && !cold_fire && isturf(loc) && dmrun_turf_overlap_fraction(arrived, loc) <= 0.55)
		RegisterSignal(arrived, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_on_fire_pixel_step), override = TRUE)
		return TRUE
	return FALSE

/obj/effect/hotspot/proc/dmrun_on_fire_pixel_step(atom/movable/mover, old_sx, old_sy, new_sx, new_sy)
	SIGNAL_HANDLER
	if(QDELETED(src) || QDELETED(mover) || !isturf(loc) || mover.loc != loc)
		if(mover)
			UnregisterSignal(mover, COMSIG_DMRUN_PIXEL_STEP)
		return
	if(cold_fire)
		UnregisterSignal(mover, COMSIG_DMRUN_PIXEL_STEP)
		return
	if(dmrun_turf_overlap_fraction(mover, loc) > 0.55)
		UnregisterSignal(mover, COMSIG_DMRUN_PIXEL_STEP)
		if(isliving(mover))
			var/mob/living/immolated = mover
			immolated.fire_act(temperature, volume)

/// Returns TRUE if turf T contains a live atmos holobarrier or atmos shield.
/proc/dmrun_turf_has_live_atmos_barrier(turf/T)
	if(!isturf(T))
		return FALSE
	for(var/atom/movable/AM as anything in T.contents)
		if(!QDELETED(AM) && (istype(AM, /obj/structure/holosign/barrier/atmos) || istype(AM, /obj/effect/atmos_shield)))
			return TRUE
	return FALSE

/// Triggers UPDATE_OVERLAYS on cardinal neighbor atmos holobarriers and atmos shields.
/proc/dmrun_notify_atmos_barrier_neighbors(turf/origin_turf, atom/exclude = null)
	if(!dmrun_cell_movement_enabled() || !isturf(origin_turf))
		return
	for(var/d in list(NORTH, SOUTH, EAST, WEST))
		var/turf/N = get_step(origin_turf, d)
		if(!N || N == origin_turf)
			continue
		for(var/obj/structure/holosign/barrier/atmos/B in N.contents)
			if(B != exclude && !QDELETED(B))
				B.update_appearance(UPDATE_OVERLAYS)
		for(var/obj/effect/atmos_shield/S in N.contents)
			if(S != exclude && !QDELETED(S))
				S.update_appearance(UPDATE_OVERLAYS)

/// Returns perimeter boundary overlays for an atmos holofirelock (omitting walls and adjacent atmos barriers/shields).
/obj/structure/holosign/barrier/atmos/proc/dmrun_atmos_boundary_overlays()
	if(!dmrun_cell_movement_enabled() || QDELETED(src) || !isturf(loc))
		return list()
	var/turf/T = loc
	var/mask = 0
	for(var/d in list(NORTH, SOUTH, EAST, WEST))
		var/turf/N = get_step(T, d)
		if(!N || N == T || isclosedturf(N) || dmrun_turf_has_live_atmos_barrier(N))
			continue
		mask |= d
	if(!mask)
		return list()
	return dmrun_get_danger_border_overlays("holobarrier", mask, src) || list()

/obj/structure/holosign/barrier/atmos/proc/dmrun_notify_atmos_neighbors(turf/origin_turf)
	dmrun_notify_atmos_barrier_neighbors(isturf(origin_turf) ? origin_turf : get_turf(src), src)

/// Returns perimeter boundary overlays for an atmospheric shield field (omitting walls and adjacent atmos barriers/shields).
/obj/effect/atmos_shield/proc/dmrun_atmos_shield_boundary_overlays()
	if(!dmrun_cell_movement_enabled() || QDELETED(src) || !isturf(loc))
		return list()
	var/turf/T = loc
	var/mask = 0
	for(var/d in list(NORTH, SOUTH, EAST, WEST))
		var/turf/N = get_step(T, d)
		if(!N || N == T || isclosedturf(N) || dmrun_turf_has_live_atmos_barrier(N))
			continue
		mask |= d
	if(!mask)
		return list()
	return dmrun_get_danger_border_overlays("holobarrier", mask, src) || list()

/obj/effect/atmos_shield/proc/dmrun_notify_atmos_shield_neighbors(turf/origin_turf)
	dmrun_notify_atmos_barrier_neighbors(isturf(origin_turf) ? origin_turf : get_turf(src), src)

/// Returns perimeter boundary overlays for a supermatter crystal (omitting closed walls).
/obj/machinery/power/supermatter_crystal/proc/dmrun_supermatter_boundary_overlays()
	if(!dmrun_cell_movement_enabled() || QDELETED(src) || !isturf(loc))
		return list()
	var/turf/T = loc
	var/mask = 0
	for(var/d in list(NORTH, SOUTH, EAST, WEST))
		var/turf/N = get_step(T, d)
		if(!N || N == T || isclosedturf(N))
			continue
		mask |= d
	if(!mask)
		return list()
	return dmrun_get_danger_border_overlays("supermatter", mask, src) || list()

/// Returns perimeter boundary overlays for an unprotected lava turf (omitting walls and adjacent unprotected lava).
/turf/open/lava/proc/dmrun_lava_boundary_overlays()
	if(!dmrun_cell_movement_enabled() || is_safe())
		return list()
	var/mask = 0
	for(var/d in list(NORTH, SOUTH, EAST, WEST))
		var/turf/N = get_step(src, d)
		if(!N || N == src || isclosedturf(N))
			continue
		if(islava(N))
			var/turf/open/lava/NL = N
			if(!NL.is_safe())
				continue
		mask |= d
	if(!mask)
		return list()
	return dmrun_get_danger_border_overlays("lava", mask, src) || list()

/turf/open/lava/proc/dmrun_notify_lava_neighbors()
	if(!dmrun_cell_movement_enabled())
		return
	for(var/d in list(NORTH, SOUTH, EAST, WEST))
		var/turf/N = get_step(src, d)
		if(N && N != src && islava(N))
			N.update_appearance(UPDATE_OVERLAYS)

/// Returns TRUE if chasm turf T is stopped via TRAIT_CHASM_STOPPED or a live TRAIT_CHASM_STOPPER atom.
/proc/dmrun_chasm_is_stopped(turf/T)
	if(!isturf(T))
		return TRUE
	if(HAS_TRAIT(T, TRAIT_CHASM_STOPPED))
		return TRUE
	for(var/atom/thing as anything in T.contents)
		if(!QDELETED(thing) && HAS_TRAIT(thing, TRAIT_CHASM_STOPPER))
			return TRUE
	return FALSE

/// Returns perimeter boundary overlays for an unprotected chasm turf (omitting walls and adjacent unprotected chasms).
/turf/open/chasm/proc/dmrun_chasm_boundary_overlays()
	if(!dmrun_cell_movement_enabled() || dmrun_chasm_is_stopped(src))
		return list()
	var/mask = 0
	for(var/d in list(NORTH, SOUTH, EAST, WEST))
		var/turf/N = get_step(src, d)
		if(!N || N == src || isclosedturf(N))
			continue
		if(ischasm(N) && !dmrun_chasm_is_stopped(N))
			continue
		mask |= d
	if(!mask)
		return list()
	return dmrun_get_danger_border_overlays("chasm", mask, src) || list()

/turf/open/chasm/proc/dmrun_notify_chasm_neighbors()
	if(!dmrun_cell_movement_enabled())
		return
	for(var/d in list(NORTH, SOUTH, EAST, WEST))
		var/turf/N = get_step(src, d)
		if(N && N != src && ischasm(N))
			N.update_appearance(UPDATE_OVERLAYS)

/// Returns perimeter boundary overlays for an acid-coated open turf (omitting walls and adjacent acid turfs).
/datum/component/acid/proc/dmrun_acid_boundary_overlays(turf/T)
	var/turf/target_turf = isturf(T) ? T : (isturf(parent) ? parent : null)
	if(!dmrun_cell_movement_enabled() || QDELETED(src) || !isopenturf(target_turf))
		return list()
	var/mask = 0
	for(var/d in list(NORTH, SOUTH, EAST, WEST))
		var/turf/N = get_step(target_turf, d)
		if(!N || N == target_turf || isclosedturf(N))
			continue
		var/datum/component/acid/neighbor_acid = N.GetComponent(/datum/component/acid)
		if(neighbor_acid && !QDELETED(neighbor_acid) && neighbor_acid != src)
			continue
		mask |= d
	if(!mask)
		return list()
	return dmrun_get_danger_border_overlays("acid", mask, target_turf) || list()

/datum/component/acid/proc/dmrun_notify_acid_neighbors(turf/T)
	if(!dmrun_cell_movement_enabled())
		return
	var/turf/origin = isturf(T) ? T : (isturf(parent) ? parent : null)
	if(!origin)
		return
	for(var/d in list(NORTH, SOUTH, EAST, WEST))
		var/turf/N = get_step(origin, d)
		if(!N || N == origin)
			continue
		var/datum/component/acid/neighbor_acid = N.GetComponent(/datum/component/acid)
		if(neighbor_acid && !QDELETED(neighbor_acid) && neighbor_acid != src)
			N.update_appearance(UPDATE_OVERLAYS)

/// Defers acid foot-sear when a pixel-moving living mob enters an acid turf with <= 0.55 foot overlap.
/datum/component/acid/proc/dmrun_should_defer_acid(atom/movable/arrived)
	if(dmrun_cell_movement_enabled() && isturf(parent) && !turf_acid_ignores_mobs && isliving(arrived) && arrived.dmrun_can_pixel_move() && dmrun_turf_overlap_fraction(arrived, parent) <= 0.55)
		RegisterSignal(arrived, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_on_acid_pixel_step), override = TRUE)
		return TRUE
	return FALSE

/datum/component/acid/proc/dmrun_on_acid_pixel_step(atom/movable/mover, old_sx, old_sy, new_sx, new_sy)
	SIGNAL_HANDLER
	if(QDELETED(src) || QDELETED(mover) || !isturf(parent) || mover.loc != parent)
		if(mover)
			UnregisterSignal(mover, COMSIG_DMRUN_PIXEL_STEP)
		return
	if(dmrun_turf_overlap_fraction(mover, parent) > 0.55)
		UnregisterSignal(mover, COMSIG_DMRUN_PIXEL_STEP)
		on_entered(parent, mover, null, null)

#endif
