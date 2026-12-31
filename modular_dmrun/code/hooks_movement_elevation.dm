// Modular DMRun pixel-movement, reach, interaction, climb, stairs, elevation, and closet hook implementations.
// Extracted from the 14 Wave 2A-1 files in `code/` so those files contain only thin `// DMRUN HOOK` call sites.
#ifdef DMRUN

// ============================================================================
// 1. Mob Movement (`code/modules/mob/mob_movement.dm`)
// ============================================================================

/// Returns whether pixel cell movement is enabled and clears stale step offsets
/// when the client's mob cannot currently pixel-move.
/client/proc/dmrun_prepare_client_move()
	var/pixel_motion = dmrun_cell_movement_enabled()
	var/mob/living/living_mob = isliving(mob) ? mob : null
	var/can_incorp_pixel = pixel_motion && living_mob && isturf(living_mob.loc) && !living_mob.anchored && !living_mob.throwing && !living_mob.currently_z_moving && (living_mob.incorporeal_move == INCORPOREAL_MOVE_BASIC || living_mob.incorporeal_move == INCORPOREAL_MOVE_JAUNT)
	if((mob.step_x || mob.step_y) && (!pixel_motion || (!mob.dmrun_can_pixel_move() && !mob.dmrun_has_riding_step() && !can_incorp_pixel && !mob.orbiting)))
		dmrun_set_cell_step(mob, 0, 0)
	return pixel_motion

/// Executes a continuous pixel step for a dead observer under /client/Move.
/client/proc/dmrun_observer_pixel_move(direct, old_move_delay, dmrun_continued_hold)
	var/mob/dead/observer/observer = mob
	if(observer.orbiting)
		var/saved_sx = observer.step_x
		var/saved_sy = observer.step_y
		observer.orbiting.end_orbit(observer)
		if(!QDELETED(observer) && isturf(observer.loc) && (saved_sx || saved_sy))
			dmrun_set_cell_step(observer, saved_sx, saved_sy)
	// Continuing keyboard input keeps a full stride across skipped subsystem ticks.
	// Direct Move() calls still use their original tick-based behavior.
	var/continued = isnull(dmrun_continued_hold) ? old_move_delay == world.time : dmrun_continued_hold && dmrun_previous_observer_step == observer
	var/base_stride = continued ? ICON_SIZE_ALL : ICON_SIZE_ALL / 2
	var/is_diag = ISDIAGONALDIR(direct)
	var/stride = is_diag ? max(1, round(base_stride / sqrt(2), 1)) : base_stride
	observer.set_glide_size(is_diag ? round(ICON_SIZE_ALL / sqrt(2), 1) : ICON_SIZE_ALL)
	. = !!observer.dmrun_step_direction(direct, stride)
	if(.)
		dmrun_previous_observer_step = observer

/// Executes one Bresenham fractional pixel step for a living mob under /client/Move.
/// Returns list(pixel_step_direction, pixel_add_delay, pixel_step_delay) on movement, or null when blocked.
/mob/living/proc/dmrun_client_pixel_step(direct, glide_delay, cardinal_delay)
	// Fractional Bresenham pixel accumulator keeps server steps landing on every
	// world.tick_lag tick at the exact target average tile velocity (fast mobs substep in <=16px chunks).
	// Use the exact un-floored sqrt(2) diagonal tile delay so diagonal Euclidean speed matches cardinal speed.
	var/base_cardinal_delay = max(cardinal_delay, world.tick_lag)
	var/tile_delay = ISDIAGONALDIR(direct) ? (base_cardinal_delay * sqrt(2)) : base_cardinal_delay
	if(world.time - dmrun_pixel_accum_time > 3 * world.tick_lag)
		dmrun_pixel_accum = 0
	dmrun_pixel_accum = clamp(dmrun_pixel_accum, 0, 1)
	var/exact_stride = ICON_SIZE_ALL * world.tick_lag / tile_delay
	dmrun_pixel_accum_time = world.time
	var/stride = ICON_SIZE_ALL
	var/next_accum = 0
	if(exact_stride < 1)
		stride = 1
		next_accum = 1
	else
		next_accum = dmrun_pixel_accum + exact_stride
		stride = clamp(floor(next_accum), 1, ICON_SIZE_ALL)
	set_glide_size(DELAY_TO_GLIDE_SIZE(tile_delay))
	var/pixel_step_direction = dmrun_step_direction(direct, stride)
	if(pixel_step_direction)
		dmrun_pixel_accum = clamp(next_accum - stride, 0, 1)
		var/pixel_step_delay = tile_delay
		var/pixel_add_delay = (exact_stride < 1) ? max(world.tick_lag, tile_delay * stride / ICON_SIZE_ALL) : world.tick_lag
		return list(pixel_step_direction, pixel_add_delay, pixel_step_delay)
	dmrun_pixel_accum = 0
	return null

/// Smooth pixel gliding for incorporeal / jaunting mobs while respecting salt, NOJAUNT, and blessed turf barriers.
/client/proc/dmrun_incorporeal_pixel_step(mob/living/L, direct, check_jaunt_barriers = FALSE)
	if(!dmrun_cell_movement_enabled() || !L || !isturf(L.loc) || L.anchored || L.throwing || L.currently_z_moving || (direct & (UP|DOWN)))
		return FALSE
	var/turf/origin = L.loc
	var/continued = (world.time <= L.dmrun_pixel_accum_time + 2 * world.tick_lag)
	L.dmrun_pixel_accum_time = world.time
	var/base_stride = continued ? 24 : (ICON_SIZE_ALL / 2)
	var/stride = ISDIAGONALDIR(direct) ? max(1, round(base_stride / sqrt(2), 1)) : base_stride
	var/dx = stride * (!!(direct & EAST) - !!(direct & WEST))
	var/dy = stride * (!!(direct & NORTH) - !!(direct & SOUTH))
	if(!dx && !dy)
		return FALSE
	var/cur_x = dmrun_pixel_x(L)
	var/cur_y = dmrun_pixel_y(L)
	if(isnull(cur_x) || isnull(cur_y))
		return FALSE
	var/new_x = clamp(cur_x + dx, -16, (world.maxx - 1) * ICON_SIZE_X + 15)
	var/new_y = clamp(cur_y + dy, -16, (world.maxy - 1) * ICON_SIZE_Y + 15)
	if(new_x == cur_x && new_y == cur_y)
		L.setDir(direct)
		return TRUE
	var/dest_x = clamp(floor((new_x + 16) / ICON_SIZE_X) + 1, 1, world.maxx)
	var/dest_y = clamp(floor((new_y + 16) / ICON_SIZE_Y) + 1, 1, world.maxy)
	var/turf/dest = locate(dest_x, dest_y, origin.z)
	if(!dest)
		return FALSE
	if(check_jaunt_barriers)
		var/list/check_turfs = list()
		if(dest != origin)
			check_turfs += dest
		var/list/new_box = dmrun_nav_box(L, new_x, new_y)
		if(new_box)
			var/tx1 = clamp(floor((new_box[1] + 16) / ICON_SIZE_X) + 1, 1, world.maxx)
			var/ty1 = clamp(floor((new_box[2] + 16) / ICON_SIZE_Y) + 1, 1, world.maxy)
			var/tx2 = clamp(floor((new_box[3] + 15.99) / ICON_SIZE_X) + 1, 1, world.maxx)
			var/ty2 = clamp(floor((new_box[4] + 15.99) / ICON_SIZE_Y) + 1, 1, world.maxy)
			for(var/turf/T as anything in block(tx1, ty1, origin.z, tx2, ty2, origin.z))
				if(T != origin && !(T in check_turfs))
					check_turfs += T
		for(var/turf/check_turf as anything in check_turfs)
			var/obj/effect/decal/cleanable/food/salt/salt = locate() in check_turf
			if(salt)
				to_chat(L, span_warning(LANG("client.47d9676453cc2423", list(salt))))
				if(isrevenant(L))
					var/mob/living/basic/revenant/ghostie = L
					ghostie.apply_status_effect(/datum/status_effect/revenant/revealed, 2 SECONDS)
					ghostie.apply_status_effect(/datum/status_effect/incapacitating/paralyzed/revenant, 2 SECONDS)
				return FALSE
			if(check_turf.turf_flags & NOJAUNT)
				to_chat(L, span_warning(LANG("client.570f77d7c2b7eea1", null)))
				return FALSE
			if(HAS_TRAIT(check_turf, TRAIT_TURF_BLESSED))
				to_chat(L, span_warning(LANG("client.1fa443913aa8cb49", null)))
				return FALSE
	var/new_sx = new_x - (dest.x - 1) * ICON_SIZE_X
	var/new_sy = new_y - (dest.y - 1) * ICON_SIZE_Y
	L.set_glide_size(stride)
	if(dest == origin)
		var/old_sx = L.step_x
		var/old_sy = L.step_y
		if(dmrun_set_cell_step(L, new_sx, new_sy))
			L.dmrun_sync_attachments()
			if(LAZYACCESS(L._listen_lookup, COMSIG_DMRUN_PIXEL_STEP))
				SEND_SIGNAL(L, COMSIG_DMRUN_PIXEL_STEP, old_sx, old_sy, L.step_x, L.step_y)
	else
		L.forceMove(dest)
		if(!QDELETED(L) && L.loc == dest)
			dmrun_set_cell_step(L, new_sx, new_sy)
			L.dmrun_sync_attachments()
	if(!QDELETED(L))
		L.setDir(direct)
	return TRUE


// ============================================================================
// 2. Living Mobs (`code/modules/mob/living/living.dm`)
// ============================================================================

/// Emits mob-bump signals and fire spread, throttled during continuous pixel pushes.
/// Returns TRUE when contact signals were emitted (so disease contact spread should also run).
/mob/living/proc/dmrun_emit_mob_bump_contact(mob/M)
	if(dmrun_cell_movement_enabled() && world.time < dmrun_last_bump_time + 2)
		return FALSE
	SEND_SIGNAL(src, COMSIG_LIVING_MOB_BUMP, M)
	SEND_SIGNAL(M, COMSIG_LIVING_MOB_BUMPED, src)
	//Even if we don't push/swap places, we "touched" them, so spread fire
	spreadFire(M)
	return TRUE

/// Adjusts mobswap strength dominance based on explicit resize scale ratios (ignoring raw icon canvas size).
/mob/living/proc/dmrun_mobswap_scale_too_strong(mob/other, too_strong)
	if(!isliving(other))
		return too_strong
	var/mob/living/living_other = other
	var/my_s = dmrun_mob_resize_scale(src)
	var/other_s = dmrun_mob_resize_scale(living_other)
	if(HAS_TRAIT(src, TRAIT_OVERSIZED))
		my_s = max(my_s, 1.8)
	if(HAS_TRAIT(living_other, TRAIT_OVERSIZED))
		other_s = max(other_s, 1.8)
	if(other_s > my_s * 1.6)
		return TRUE
	if(my_s > other_s * 1.6)
		return FALSE
	return too_strong

/// Allows giant scaled mobs (>= 2.5x scale and >= 2x target scale) to smash fragile structures on bump.
/mob/living/proc/dmrun_giant_obj_bump(obj/O)
	if(!O || QDELETED(O) || incapacitated || (O.resistance_flags & INDESTRUCTIBLE))
		return FALSE
	if(!(combat_mode || move_intent == MOVE_INTENT_RUN) || HAS_TRAIT(src, TRAIT_PACIFISM))
		return FALSE
	var/my_scale = dmrun_mob_scale(src)
	if(my_scale < 2.5)
		return FALSE
	var/obj_scale = dmrun_effective_scale(O)
	if(my_scale < obj_scale * 2.0)
		return FALSE
	if(istype(O, /obj/structure/window) || istype(O, /obj/structure/grille) || istype(O, /obj/structure/table/wood) || istype(O, /obj/structure/table/glass) || istype(O, /obj/structure/barricade/wooden))
		if(TIMER_COOLDOWN_RUNNING(src, "dmrun_giant_bump"))
			return FALSE
		TIMER_COOLDOWN_START(src, "dmrun_giant_bump", combat_mode ? 0.6 SECONDS : 1.0 SECONDS)
		var/impact_dmg = clamp(round(12 * (my_scale / max(1, obj_scale)) * (combat_mode ? 1.5 : 1), 1), 15, 75)
		do_attack_animation(O, ATTACK_EFFECT_SMASH)
		visible_message(span_danger("[src] crashes into [O]!"), span_warning("You crash into [O]!"), vision_distance = COMBAT_MESSAGE_RANGE)
		O.take_damage(impact_dmg, BRUTE, MELEE, TRUE, get_dir(src, O))
		return TRUE
	return FALSE

/// Scales push force by relative explicit resize scale; returns null when AM is a much larger resized/oversized living mob.
/mob/living/proc/dmrun_scale_push_force(atom/movable/AM, force)
	var/pusher_scale = dmrun_mob_resize_scale(src)
	if(HAS_TRAIT(src, TRAIT_OVERSIZED))
		pusher_scale = max(pusher_scale, 1.8)
	var/target_scale = isliving(AM) ? dmrun_mob_resize_scale(AM) : dmrun_effective_scale(AM)
	if(HAS_TRAIT(AM, TRAIT_OVERSIZED))
		target_scale = max(target_scale, 1.8)
	if(isliving(AM) && target_scale > pusher_scale * 1.6)
		return null
	if(pusher_scale >= 1.8 || target_scale >= 1.8 || pusher_scale <= 0.6 || target_scale <= 0.6)
		var/max_ratio = (combat_mode && pusher_scale >= 2.5) ? 3.5 : 2.2
		var/scale_ratio = clamp(pusher_scale / max(0.25, target_scale), 0.25, max_ratio)
		return round(force * scale_ratio, 1)
	return force

/// Prevents diagonal or grazing pixel steps from breaking a pull and pushing the pulled atom.
/mob/living/proc/dmrun_block_pulled_push(atom/movable/AM)
	if(!dmrun_cell_movement_enabled())
		return FALSE
	var/g_dx = dmrun_pixel_dx(src, AM)
	var/g_dy = dmrun_pixel_dy(src, AM)
	var/p_dx = dmrun_active_step_dx
	var/p_dy = dmrun_active_step_dy
	return (p_dx && p_dy) || (p_dx && !p_dy && (g_dx * p_dx <= 0 || abs(g_dy) > abs(g_dx))) || (p_dy && !p_dx && (g_dy * p_dy <= 0 || abs(g_dx) > abs(g_dy)))

/// Returns TRUE if stepping AM across edge_dir from T immediately meets a solid wall, border, or anchored fulltile blocker.
/proc/dmrun_turf_edge_solid_for_push(turf/T, edge_dir, atom/movable/AM)
	if(!T || !edge_dir)
		return FALSE
	var/turf/N = get_step(T, edge_dir)
	if(!N || N.density)
		return TRUE
	var/rev_dir = REVERSE_DIR(edge_dir)
	var/list/fulltile_tc = dmrun_get_fulltile_typecache()
	for(var/atom/movable/M as anything in T.contents)
		if(M == AM)
			continue
		if(dmrun_is_directional_border(M) && (M.dir & edge_dir) && !M.CanPass(AM, edge_dir))
			return TRUE
	for(var/atom/movable/M as anything in N.contents)
		if(M == AM)
			continue
		if(dmrun_is_directional_border(M) && (M.dir & rev_dir) && !M.CanPass(AM, rev_dir))
			return TRUE
		if(M.density && M.anchored && fulltile_tc[M.type] && !M.CanPass(AM, rev_dir))
			if(istype(M, /obj/machinery/disposal/delivery_chute) && M.dir == rev_dir && AM && AM.CanEnterDisposals())
				continue
			return TRUE
	return FALSE

/// Performs continuous pixel pushing of AM and advances the pusher by the actual distance AM moved.
/mob/living/proc/dmrun_pixel_push_am(atom/movable/AM, dir_to_target)
	var/push_dx = dmrun_active_step_dx
	var/push_dy = dmrun_active_step_dy
	if(!push_dx && !push_dy)
		var/raw_dx = dmrun_pixel_dx(src, AM)
		var/raw_dy = dmrun_pixel_dy(src, AM)
		var/mag = sqrt(raw_dx * raw_dx + raw_dy * raw_dy)
		if(mag > 0)
			push_dx = round(raw_dx * 8 / mag, 1)
			push_dy = round(raw_dy * 8 / mag, 1)
		else
			push_dx = 8 * (!!(dir_to_target & EAST) - !!(dir_to_target & WEST))
			push_dy = 8 * (!!(dir_to_target & NORTH) - !!(dir_to_target & SOUTH))
	// Keep wall-backed unanchored objects (e.g. closets/crates) flush at tile center instead of
	// sliding 3-4px into the wall gap or corner-assisting sideways off their tile (FB-284).
	var/wall_backed = FALSE
	var/turf/am_turf = isturf(AM.loc) ? AM.loc : null
	if(am_turf && !isliving(AM))
		if(push_dx > 0 && dmrun_turf_edge_solid_for_push(am_turf, EAST, AM))
			wall_backed = TRUE
			if(AM.step_x <= 0)
				push_dx = min(push_dx, -AM.step_x)
			else
				push_dx = 0
		else if(push_dx < 0 && dmrun_turf_edge_solid_for_push(am_turf, WEST, AM))
			wall_backed = TRUE
			if(AM.step_x >= 0)
				push_dx = max(push_dx, -AM.step_x)
			else
				push_dx = 0
		if(push_dy > 0 && dmrun_turf_edge_solid_for_push(am_turf, NORTH, AM))
			wall_backed = TRUE
			if(AM.step_y <= 0)
				push_dy = min(push_dy, -AM.step_y)
			else
				push_dy = 0
		else if(push_dy < 0 && dmrun_turf_edge_solid_for_push(am_turf, SOUTH, AM))
			wall_backed = TRUE
			if(AM.step_y >= 0)
				push_dy = max(push_dy, -AM.step_y)
			else
				push_dy = 0
		if(!push_dx && !push_dy)
			now_pushing = FALSE
			return FALSE
	var/old_px = dmrun_pixel_x(AM)
	var/old_py = dmrun_pixel_y(AM)
	var/old_z = AM.z
	var/saved_dir
	if(isliving(AM))
		saved_dir = AM.dir
	AM.set_glide_size(glide_size)
	AM.dmrun_step_pixels(push_dx, push_dy, update_direction = FALSE, allow_corner_assist = !wall_backed)
	if(saved_dir && !QDELETED(AM))
		AM.setDir(saved_dir)
	var/moved_x = 0
	var/moved_y = 0
	if(!QDELETED(AM) && isturf(AM.loc) && AM.z == old_z && !isnull(old_px) && !isnull(old_py))
		var/dx_after = dmrun_pixel_x(AM) - old_px
		var/dy_after = dmrun_pixel_y(AM) - old_py
		if(abs(dx_after) <= max(abs(push_dx), ICON_SIZE_X) && abs(dy_after) <= max(abs(push_dy), ICON_SIZE_Y))
			moved_x = dx_after
			moved_y = dy_after
	if(moved_x || moved_y)
		AM.add_fingerprint(src)
		if(!QDELETED(src) && dmrun_can_pixel_move())
			dmrun_pixel_push_guard = TRUE
			dmrun_step_pixels(moved_x, moved_y, update_direction = FALSE)
			dmrun_pixel_push_guard = FALSE
		now_pushing = FALSE
		return TRUE
	now_pushing = FALSE
	return FALSE

/// Applies continuous pixel-vector grab offsets when cell movement is enabled.
/// Returns TRUE if handled in pixel mode, FALSE to fall through to cardinal tile offsets.
/mob/living/proc/dmrun_set_pull_offsets(mob/living/mob_to_set, offset, animate = TRUE)
	if(!dmrun_cell_movement_enabled())
		return FALSE
	var/dx = dmrun_pixel_dx(mob_to_set, src)
	var/dy = dmrun_pixel_dy(mob_to_set, src)
	var/pdir = dmrun_pixel_dir(mob_to_set, src) || get_dir(mob_to_set, src)
	if(pdir)
		mob_to_set.setDir(pdir)
	if(dx > 0 && mob_to_set.lying_angle == LYING_ANGLE_WEST)
		mob_to_set.set_lying_angle(LYING_ANGLE_EAST)
	else if(dx < 0 && mob_to_set.lying_angle == LYING_ANGLE_EAST)
		mob_to_set.set_lying_angle(LYING_ANGLE_WEST)
	var/mag = sqrt(dx * dx + dy * dy)
	if(mag > 0)
		mob_to_set.add_offsets(GRABBING_TRAIT, x_add = round(dx / mag * offset, 1), y_add = round(dy / mag * offset, 1), animate = animate)
	else
		mob_to_set.add_offsets(GRABBING_TRAIT, x_add = 0, y_add = 0, animate = animate)
	return TRUE

/// Computes the scale-based grab resist bonus/penalty relative to pulledby.
/mob/living/proc/dmrun_grab_resist_scale_delta()
	var/src_scale = dmrun_mob_scale(src)
	var/puller_scale = isliving(pulledby) ? dmrun_mob_scale(pulledby) : dmrun_effective_scale(pulledby)
	if(HAS_TRAIT(src, TRAIT_OVERSIZED))
		src_scale = max(src_scale, 1.8)
	if(HAS_TRAIT(pulledby, TRAIT_OVERSIZED))
		puller_scale = max(puller_scale, 1.8)
	if(src_scale > puller_scale * 1.6 || (src_scale >= 1.8 && puller_scale < 1.8))
		return OVERSIZED_GRAB_RESIST_BONUS
	if(puller_scale > src_scale * 1.6 || (puller_scale >= 1.8 && src_scale < 1.8))
		return -OVERSIZED_GRAB_RESIST_BONUS
	return 0

/// Pulls a living mob toward a singularity along the pixel vector when pixel movement is active.
/// Returns TRUE if pixel mode handled the pull, FALSE to fall back to step_towards().
/mob/living/proc/dmrun_singularity_pixel_pull(atom/singularity)
	if(!dmrun_cell_movement_enabled() || !dmrun_can_pixel_move())
		return FALSE
	var/dx = dmrun_pixel_dx(src, singularity)
	var/dy = dmrun_pixel_dy(src, singularity)
	var/dist = sqrt(dx * dx + dy * dy)
	if(dist > 0)
		var/pull_px = min(ICON_SIZE_ALL, dist)
		dmrun_step_pixels(round(dx / dist * pull_px, 1), round(dy / dist * pull_px, 1), FALSE)
	return TRUE


// ============================================================================
// 3. Living Item Handling (`code/modules/mob/living/living_item_handling.dm`)
// ============================================================================

/// Returns the power_throw delta (+1 / -1 / 0) based on thrower and thrown atom scales.
/mob/living/proc/dmrun_throw_scale_power_delta(atom/movable/thrown_thing)
	var/delta = 0
	var/thrower_scale = dmrun_mob_scale(src)
	if(HAS_TRAIT(src, TRAIT_OVERSIZED))
		thrower_scale = max(thrower_scale, 1.8)
	var/thrown_scale = isliving(thrown_thing) ? dmrun_mob_scale(thrown_thing) : dmrun_effective_scale(thrown_thing)
	if(HAS_TRAIT(thrown_thing, TRAIT_OVERSIZED))
		thrown_scale = max(thrown_scale, 1.8)
	if(thrower_scale >= 1.8)
		delta++
	if(thrown_scale >= 1.8)
		delta--
	return delta

/// Returns TRUE when another living mob is within pixel reach (or tile orange(1) when disabled) to receive an offered item.
/mob/living/proc/dmrun_has_nearby_give_target()
	if(dmrun_cell_movement_enabled())
		for(var/mob/living/nearby in range(2, src))
			if(nearby != src && dmrun_in_pixel_reach(src, nearby, DMRUN_MELEE_REACH_PX, nearby, src))
				return TRUE
		return FALSE
	return !!(locate(/mob/living) in orange(1, src))

/// Blocks taking an offered item when its effective scale is far too large for the taker.
/mob/living/proc/dmrun_offered_item_too_large(obj/item/offered_item, bypass)
	if(bypass || (offered_item.item_flags & (ABSTRACT|HAND_ITEM)) || HAS_TRAIT(offered_item, TRAIT_TELEKINESIS_CONTROLLED))
		return FALSE
	var/datum/dna/taker_dna = has_dna()
	if(taker_dna?.check_mutation(/datum/mutation/telekinesis))
		return FALSE
	var/offered_scale = dmrun_effective_scale(offered_item)
	if(offered_scale > 1.25 && offered_scale > dmrun_mob_scale(src) * 2.0)
		to_chat(src, span_warning(LANG("manual.dmrun_item_too_large_hold", list(offered_item)))) // ZH EDIT CHANGE - I18N
		return TRUE
	return FALSE


// ============================================================================
// 4. Living Update Icons (`code/modules/mob/living/living_update_icons.dm`)
// ============================================================================

/// Registers updated scale, depenetrates growth overlap on turfs, and syncs vertical camera shift.
/mob/living/proc/dmrun_post_update_transform(animate_time)
	dmrun_register_scaled_atom(src)
	if(isturf(loc))
		dmrun_resolve_growth_overlap(src, FALSE, FALSE)
	dmrun_sync_scale_camera(animate_time)

/// Smoothly centers the player's camera vertically via client.pixel_z when update_transform shifts
/// a standing scaled mob upward (M.f > 8), without colliding with peering/scope/shake on client.pixel_y.
/mob/living/proc/dmrun_sync_scale_camera(animate_time = UPDATE_TRANSFORM_ANIMATION_TIME)
	if(!dmrun_cell_movement_enabled())
		return
	var/matrix/M = transform
	var/has_vertical_shift = istype(M) && M.f > 8 && (!lying_angle || !rotate_on_lying)
	if(has_vertical_shift)
		RegisterSignal(src, COMSIG_MOB_LOGOUT, PROC_REF(dmrun_on_scale_camera_logout), override = TRUE)
		RegisterSignal(src, COMSIG_MOB_RESET_PERSPECTIVE, PROC_REF(dmrun_on_scale_camera_perspective), override = TRUE)
		RegisterSignal(src, COMSIG_MOB_LOGIN, PROC_REF(dmrun_on_scale_camera_login), override = TRUE)
	if(!client)
		return
	var/target_pz = 0
	if(has_vertical_shift && client.perspective == MOB_PERSPECTIVE && client.eye == src)
		var/datum/action/oversized_self_view/self_view = locate(/datum/action/oversized_self_view) in actions
		if(!self_view?.active)
			target_pz = clamp(round(M.f, 1), 0, 96)
	if(client.pixel_z != target_pz)
		animate(client, pixel_z = target_pz, time = max(0, animate_time), easing = SINE_EASING, flags = ANIMATION_PARALLEL)

/mob/living/proc/dmrun_on_scale_camera_logout(datum/source)
	SIGNAL_HANDLER
	if(client && client.pixel_z)
		animate(client, pixel_z = 0, time = 0, flags = ANIMATION_PARALLEL)

/mob/living/proc/dmrun_on_scale_camera_perspective(datum/source)
	SIGNAL_HANDLER
	dmrun_sync_scale_camera(0.2 SECONDS)

/mob/living/proc/dmrun_on_scale_camera_login(datum/source)
	SIGNAL_HANDLER
	dmrun_sync_scale_camera(0)


// ============================================================================
// 4B. Orbiter Pixel-Step Synchronization (`code/datums/components/orbiter.dm`)
// ============================================================================

/// Registers COMSIG_DMRUN_PIXEL_STEP on the movable visual anchor for sub-tile step_x/step_y updates.
/datum/component/orbiter/proc/dmrun_bind_orbit_anchor(atom/anchor)
	if(!ismovable(anchor))
		return
	RegisterSignal(anchor, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_on_anchor_pixel_step), override = TRUE)

/// Unregisters COMSIG_DMRUN_PIXEL_STEP from the movable visual anchor.
/datum/component/orbiter/proc/dmrun_unbind_orbit_anchor(atom/anchor)
	if(!ismovable(anchor))
		return
	UnregisterSignal(anchor, COMSIG_DMRUN_PIXEL_STEP)

/datum/component/orbiter/proc/dmrun_on_anchor_pixel_step(atom/movable/source, old_sx, old_sy, new_sx, new_sy)
	SIGNAL_HANDLER
	dmrun_sync_all_orbit_steps()

/// Synchronizes a single orbiter's step_x/step_y with the current visual anchor on the same turf.
/datum/component/orbiter/proc/dmrun_sync_orbit_step(atom/movable/orbiter)
	if(QDELETED(orbiter))
		return
	if(!dmrun_cell_movement_enabled())
		if(orbiter.step_x || orbiter.step_y)
			dmrun_set_cell_step(orbiter, 0, 0)
		return
	var/atom/anchor = get_tracked_visual_anchor() || get_visual_anchor()
	var/atom/movable/movable_anchor = ismovable(anchor) ? anchor : null
	if(movable_anchor && isturf(movable_anchor.loc) && orbiter.loc == movable_anchor.loc)
		if(orbiter.step_x != movable_anchor.step_x || orbiter.step_y != movable_anchor.step_y)
			dmrun_set_cell_step(orbiter, movable_anchor.step_x, movable_anchor.step_y)
	else if(orbiter.step_x || orbiter.step_y)
		dmrun_set_cell_step(orbiter, 0, 0)

/// Synchronizes step_x/step_y for all orbiters tracked by this component.
/datum/component/orbiter/proc/dmrun_sync_all_orbit_steps()
	for(var/atom/movable/movable_orbiter as anything in orbiter_list)
		dmrun_sync_orbit_step(movable_orbiter)

/// Resets an orbiter's sub-tile step offset when leaving orbit (not during temporary refreshes).
/datum/component/orbiter/proc/dmrun_reset_orbit_step(atom/movable/orbiter, refreshing = FALSE)
	if(refreshing || QDELETED(orbiter))
		return
	if(orbiter.step_x || orbiter.step_y)
		dmrun_set_cell_step(orbiter, 0, 0)


// ============================================================================
// 5. Movable Atoms (`code/game/atoms_movable.dm`)
// ============================================================================

/// Moves our pulled atom toward moving_atom in pixel coordinates when cell movement is active.
/atom/movable/proc/dmrun_move_pulled_pixel(atom/moving_atom)
	var/dx = dmrun_pixel_dx(pulling, moving_atom)
	var/dy = dmrun_pixel_dy(pulling, moving_atom)
	var/move_dir = dmrun_pixel_dir(pulling, moving_atom) || get_dir(pulling.loc, moving_atom)
	if(!dx && !dy)
		return FALSE
	if(density && pulling.density)
		var/list/puller_box = dmrun_pixel_box(src)
		var/tx = dmrun_pixel_x(moving_atom)
		var/ty = dmrun_pixel_y(moving_atom)
		if(puller_box && dmrun_boxes_overlap(puller_box, dmrun_pixel_box(pulling, tx, ty)))
			return FALSE
	if(!Process_Spacemove(move_dir))
		return FALSE
	if(pulling.dmrun_can_pixel_move())
		var/step_dx = clamp(dx, -ICON_SIZE_X, ICON_SIZE_X)
		var/step_dy = clamp(dy, -ICON_SIZE_Y, ICON_SIZE_Y)
		var/atom/movable/pulled = pulling
		pulled.moving_from_pull = src
		pulled.set_glide_size(glide_size)
		pulled.dmrun_step_pull_pixels(src, step_dx, step_dy, density && pulled.density)
		if(!QDELETED(pulled))
			pulled.moving_from_pull = null
		return TRUE
	pulling.Move(get_step(pulling.loc, move_dir), move_dir, glide_size)
	return TRUE

/// Returns TRUE when a spacevine/lattice spacemove handhold of `handhold_type` is within pixel reach (or range 1).
/atom/movable/proc/dmrun_has_spacemove_handhold(handhold_type)
	if(dmrun_cell_movement_enabled())
		for(var/obj/structure/handhold in range(1, get_turf(src)))
			if(istype(handhold, handhold_type) && dmrun_in_pixel_reach(src, handhold, 36))
				return TRUE
		return FALSE
	return !!(locate(handhold_type) in range(1, get_turf(src)))

/// Pushes an atom hit by a thrown object along its pixel trajectory when cell movement is active.
/// Returns TRUE if handled in pixel mode, FALSE to fall back to step(src, hitting_atom.dir).
/atom/movable/proc/dmrun_hitby_pixel_push(atom/movable/hitting_atom, datum/thrownthing/throwingdatum)
	if(!dmrun_cell_movement_enabled() || !dmrun_can_pixel_move())
		return FALSE
	var/push_dx = 0
	var/push_dy = 0
	if(throwingdatum?.dmrun_pixel_active && (throwingdatum.dmrun_vx || throwingdatum.dmrun_vy))
		push_dx = round(throwingdatum.dmrun_vx * ICON_SIZE_ALL, 1)
		push_dy = round(throwingdatum.dmrun_vy * ICON_SIZE_ALL, 1)
	else
		var/push_ang = (hitting_atom && hitting_atom != src && dmrun_pixel_dist(hitting_atom, src) > 0) ? dmrun_pixel_angle(hitting_atom, src) : dir2angle(hitting_atom ? hitting_atom.dir : dir)
		push_dx = round(sin(push_ang) * ICON_SIZE_ALL, 1)
		push_dy = round(cos(push_ang) * ICON_SIZE_ALL, 1)
	if(push_dx || push_dy)
		dmrun_step_pixels(push_dx, push_dy, FALSE)
	return TRUE

/// Determines signed throw momentum adjustment using pixel direction toward/away from target.
/atom/movable/proc/dmrun_throw_momentum_adjust(mob/thrower_mob, atom/target, user_momentum)
	var/toward_dir = dmrun_cell_movement_enabled() ? (dmrun_pixel_dir(thrower_mob, target) || get_dir(thrower_mob, target)) : get_dir(thrower_mob, target)
	var/away_dir = dmrun_cell_movement_enabled() ? (dmrun_pixel_dir(target, thrower_mob) || get_dir(target, thrower_mob)) : get_dir(target, thrower_mob)
	if(toward_dir & last_move)
		return user_momentum
	if(away_dir & last_move)
		return -user_momentum
	return 0

/// Overrides thrown_thing Bresenham axes with fractional pixel deltas when cell movement is active.
/atom/movable/proc/dmrun_apply_pixel_throw_axes(datum/thrownthing/thrown_thing, atom/target)
	if(!dmrun_cell_movement_enabled())
		return
	var/px_dx = dmrun_pixel_dx(src, target)
	var/px_dy = dmrun_pixel_dy(src, target)
	if(!isnum(px_dx) || !isnum(px_dy) || (!px_dx && !px_dy))
		return
	var/dist_x = abs(px_dx) / ICON_SIZE_X
	var/dist_y = abs(px_dy) / ICON_SIZE_Y
	var/dx = (px_dx >= 0) ? EAST : WEST
	var/dy = (px_dy >= 0) ? NORTH : SOUTH
	if(dist_x == dist_y || abs(dist_x - dist_y) < min(0.05, 0.05 * max(dist_x, dist_y)))
		thrown_thing.pure_diagonal = 1
	else
		thrown_thing.pure_diagonal = null
		if(dist_x <= dist_y)
			var/olddist_x = dist_x
			var/olddx = dx
			dist_x = dist_y
			dist_y = olddist_x
			dx = dy
			dy = olddx
	thrown_thing.dist_x = dist_x
	thrown_thing.dist_y = dist_y
	thrown_thing.dx = dx
	thrown_thing.dy = dy
	thrown_thing.diagonal_error = dist_x / 2 - dist_y

/// Propagates verified pixel step context to buckled mobs during carrier turf moves, restoring state on completion or rollback.
/atom/movable/proc/dmrun_handle_buckled_mob_movement(newloc, direct, glide_size_override)
	for(var/mob/living/buckled_mob as anything in buckled_mobs)
		var/saved_verified = buckled_mob.dmrun_pixel_step_verified
		var/turf/saved_dest = buckled_mob.dmrun_step_destination
		var/turf/saved_orig = buckled_mob.dmrun_step_origin
		var/saved_sx = buckled_mob.dmrun_step_x
		var/saved_sy = buckled_mob.dmrun_step_y
		buckled_mob.dmrun_pixel_step_verified = TRUE
		buckled_mob.dmrun_step_destination = newloc
		buckled_mob.dmrun_step_origin = isturf(buckled_mob.loc) ? buckled_mob.loc : null
		buckled_mob.dmrun_step_x = step_x
		buckled_mob.dmrun_step_y = step_y
		var/rider_moved = buckled_mob.Move(newloc, direct, glide_size_override)
		if(!QDELETED(buckled_mob))
			buckled_mob.dmrun_pixel_step_verified = saved_verified
			buckled_mob.dmrun_step_destination = saved_dest
			buckled_mob.dmrun_step_origin = saved_orig
			buckled_mob.dmrun_step_x = saved_sx
			buckled_mob.dmrun_step_y = saved_sy
		if(!rider_moved) //If a mob buckled to us can't make the same move as us
			if(isturf(buckled_mob.loc))
				dmrun_step_destination = buckled_mob.loc
				dmrun_step_origin = isturf(loc) ? loc : null
				dmrun_step_x = dmrun_previous_step_x
				dmrun_step_y = dmrun_previous_step_y
			Move(buckled_mob.loc, direct) //Move back to its location
			last_move = buckled_mob.last_move
			return FALSE
	return TRUE

/// Computes continuous pixel attack-lunge offset list(pixel_x_diff, pixel_y_diff, turn_dir), or null to use tile dir.
/atom/movable/proc/dmrun_attack_anim_offset(atom/attacked_atom)
	if(!dmrun_cell_movement_enabled())
		return null
	var/pdx = dmrun_pixel_dx(src, attacked_atom)
	var/pdy = dmrun_pixel_dy(src, attacked_atom)
	if(!isnum(pdx) || !isnum(pdy))
		return null
	var/list/border_off = dmrun_attack_border_offset(src, attacked_atom)
	if(border_off)
		pdx += border_off[1]
		pdy += border_off[2]
	if(!pdx && !pdy)
		return null
	var/plen = sqrt(pdx * pdx + pdy * pdy)
	var/pixel_x_diff = round(8 * pdx / plen, 1)
	var/pixel_y_diff = round(8 * pdy / plen, 1)
	var/turn_dir = (pdx < 0) ? -1 : ((pdx == 0 && prob(50)) ? -1 : 1)
	return list(pixel_x_diff, pixel_y_diff, turn_dir)


// ============================================================================
// 6. Turfs (`code/game/turfs/turf.dm`)
// ============================================================================

/// Builds pixel-collision sweep context for /turf/Enter when mover is pixel-stepping or pixel-thrown.
/// Returns null when neither pixel-step verification nor pixel-throwing applies.
/turf/proc/dmrun_enter_pixel_context(atom/movable/mover)
	var/is_pixel_thrown = !!(mover.throwing?.dmrun_pixel_active)
	var/verified = mover.dmrun_pixel_step_verified && mover.dmrun_step_destination == src
	if(!is_pixel_thrown && !verified)
		return null
	var/list/mover_dest_box
	var/list/mover_orig_box
	var/orig_cx
	var/orig_cy
	var/dest_cx
	var/dest_cy
	if(verified)
		dest_cx = (x - 1) * ICON_SIZE_X + mover.dmrun_step_x
		dest_cy = (y - 1) * ICON_SIZE_Y + mover.dmrun_step_y
		if(is_pixel_thrown)
			var/thrown_half = 2
			var/list/mv_vbox = dmrun_visual_box(mover)
			if(mv_vbox)
				var/mv_span = max((mv_vbox[3] - mv_vbox[1]) * 0.5, (mv_vbox[4] - mv_vbox[2]) * 0.5)
				var/mv_scale = isliving(mover) ? dmrun_mob_scale(mover) : dmrun_effective_scale(mover)
				if(mv_scale > 1.25 || mv_span > 18)
					thrown_half = clamp(round(mv_span, 1), 2, 128)
			mover_dest_box = list(dest_cx - thrown_half, dest_cy - thrown_half, dest_cx + thrown_half, dest_cy + thrown_half)
		else
			mover_dest_box = dmrun_composite_nav_box(mover, dest_cx, dest_cy)
		orig_cx = dmrun_pixel_x(mover)
		orig_cy = dmrun_pixel_y(mover)
		mover_orig_box = is_pixel_thrown ? null : dmrun_composite_nav_box(mover)
	return list(is_pixel_thrown, mover_dest_box, mover_orig_box, orig_cx, orig_cy, dest_cx, dest_cy)

/// Returns TRUE when /turf/Enter should ignore `thing` during pixel-step or leading-edge probing.
/turf/proc/dmrun_enter_should_skip_thing(atom/movable/mover, atom/movable/thing, leading_edge, list/ctx)
	// The leader already moved by the very displacement now being
	// copied to its follower. Other occupants still block this edge.
	if(leading_edge && thing == mover.moving_from_pull && thing.pulling == mover)
		return TRUE
	if(!ctx)
		return FALSE
	var/is_pixel_thrown = ctx[1]
	if(is_pixel_thrown && !dmrun_is_directional_border(thing) && !dmrun_is_nondense_blocker(thing))
		var/list/fulltile_tc = dmrun_get_fulltile_typecache()
		if(!(thing.density && fulltile_tc[thing.type]))
			return TRUE
	var/list/mover_dest_box = ctx[2]
	if(mover_dest_box)
		if(thing.density || (thing.flags_1 & ON_BORDER_1) || dmrun_is_nondense_blocker(thing))
			var/dest_hits = dmrun_box_hits_atom(mover_dest_box, thing)
			if(dest_hits && !is_pixel_thrown)
				var/list/m_circ = dmrun_mob_circle(mover, ctx[6], ctx[7])
				if(m_circ)
					var/eff_rad = m_circ[3]
					if(isliving(mover))
						var/mob/living/L_squeeze = mover
						if(L_squeeze.body_position == LYING_DOWN && !length(L_squeeze.buckled_mobs) && eff_rad > 14 && eff_rad <= 34 && dmrun_mob_scale(L_squeeze) <= 3.05)
							eff_rad = 14
					var/list/t_boxes = dmrun_pixel_boxes(thing)
					if(t_boxes)
						dest_hits = FALSE
						for(var/list/tbox_c as anything in t_boxes)
							if(dmrun_circle_overlaps_aabb(m_circ[1], m_circ[2], eff_rad, tbox_c[1], tbox_c[2], tbox_c[3], tbox_c[4]))
								dest_hits = TRUE
								break
			if(!dest_hits)
				return TRUE
		if(isliving(mover) && isliving(thing))
			var/mob/living/L_mover = mover
			var/mob/living/L_thing = thing
			if(L_mover.move_intent != MOVE_INTENT_WALK && !L_thing.buckled && !L_thing.has_buckled_mobs() && L_mover.can_mobswap_with(L_thing))
				return TRUE
		var/list/mover_orig_box = ctx[3]
		if(!dmrun_is_directional_border(thing) && mover_orig_box && dmrun_box_hits_atom(mover_orig_box, thing))
			var/list/tbox = dmrun_nav_box(thing)
			var/orig_cx = ctx[4]
			var/orig_cy = ctx[5]
			var/dest_cx = ctx[6]
			var/dest_cy = ctx[7]
			if(tbox && !isnull(orig_cx) && !isnull(orig_cy) && !isnull(dest_cx) && !isnull(dest_cy))
				var/mbx = (mover_orig_box[1] + mover_orig_box[3]) * 0.5
				var/mby = (mover_orig_box[2] + mover_orig_box[4]) * 0.5
				var/tbx = (tbox[1] + tbox[3]) * 0.5
				var/tby = (tbox[2] + tbox[4]) * 0.5
				if((mbx - tbx) * (dest_cx - orig_cx) + (mby - tby) * (dest_cy - orig_cy) >= 0)
					return TRUE
	return FALSE


// ============================================================================
// 7. Click & Ranged Reach (`code/_onclick/click.dm`)
// ============================================================================

/// Shared pixel-ray ranged reach check used by both RangedReachCheck() and CheckToolReach().
/proc/dmrun_ranged_pixel_reach(atom/movable/here, atom/movable/there, reach)
	if(dmrun_pixel_dist(here, there) > reach * ICON_SIZE_ALL + 16)
		return FALSE
	var/turf/start_turf = get_turf(here)
	var/turf/target_turf = get_turf(there)
	if(!start_turf || !target_turf || start_turf.z != target_turf.z)
		return FALSE
	var/atom/reach_target = there
	if(!isturf(reach_target) && !isturf(reach_target.loc))
		var/hops = 0
		while(reach_target && !isturf(reach_target) && !isturf(reach_target.loc) && hops < 8)
			if(!reach_target.loc || isarea(reach_target.loc))
				return FALSE
			if(!HAS_TRAIT(reach_target, TRAIT_SKIP_BASIC_REACH_CHECK) && !reach_target.loc.IsContainedAtomAccessible(reach_target, here))
				return FALSE
			reach_target = reach_target.loc
			hops++
		if(!reach_target || (!isturf(reach_target) && !isturf(reach_target.loc)))
			return FALSE
	var/hx = dmrun_pixel_x(here)
	var/hy = dmrun_pixel_y(here)
	var/tx = dmrun_pixel_x(reach_target)
	var/ty = dmrun_pixel_y(reach_target)
	if(isnull(hx) || isnull(hy) || isnull(tx) || isnull(ty))
		return FALSE
	return dmrun_pixel_ray_clear(hx, hy, tx, ty, start_turf.z, reach_target, here, PASSTABLE | LETPASSTHROW | LETPASSCLICKS)

/// Faces the mob toward atom_to_face using pixel cardinal direction when cell movement is enabled.
/// Returns TRUE when cell movement handled facing, FALSE to fall through to grid facing.
/mob/proc/dmrun_face_atom(atom/atom_to_face)
	if(!dmrun_cell_movement_enabled())
		return FALSE
	var/face_dir = dmrun_pixel_cardinal_dir(src, atom_to_face)
	if(face_dir)
		setDir(face_dir)
	return TRUE


// ============================================================================
// 8. Adjacency (`code/_onclick/adjacent.dm`)
// ============================================================================

/// Pixel-aware turf adjacency check supporting wall offsets, oversized reach, and pixel ray clearance.
/turf/proc/dmrun_turf_pixel_adjacent(turf/T0, atom/neighbor, atom/target, atom/movable/mover)
	if(!T0 || z != T0.z)
		return FALSE
	var/atom/atom_a = (mover && get_turf(mover) == src) ? mover : ((target && get_turf(target) == src) ? target : src)
	var/atom/atom_b = neighbor
	var/reach_px = isliving(mover) ? dmrun_reach_px(mover) : (isliving(neighbor) ? dmrun_reach_px(neighbor) : DMRUN_MELEE_REACH_PX)
	var/tile_dist = get_dist(src, T0)
	var/oversized_ext = reach_px > DMRUN_MELEE_REACH_PX \
		|| dmrun_is_oversized_transform(target) || dmrun_is_oversized_transform(mover) \
		|| dmrun_is_oversized_transform(atom_a) || dmrun_is_oversized_transform(atom_b)
	var/extended = oversized_ext \
		|| (!isturf(atom_a) && (abs(atom_a.pixel_x) >= 20 || abs(atom_a.pixel_y) >= 20)) \
		|| (!isturf(atom_b) && (abs(atom_b.pixel_x) >= 20 || abs(atom_b.pixel_y) >= 20))
	if(tile_dist > 2)
		if(tile_dist > 8 || !extended)
			return FALSE
		if(dmrun_pixel_dist(atom_a, atom_b) > reach_px)
			return FALSE
		var/atom/ray_origin = mover || neighbor
		var/atom/ray_goal = (target && target != ray_origin) ? target : (ray_origin == atom_a ? atom_b : atom_a)
		var/ox = dmrun_pixel_x(ray_origin)
		var/oy = dmrun_pixel_y(ray_origin)
		if(isnull(ox) || isnull(oy))
			return FALSE
		var/goal_wall = !isturf(ray_goal) && (abs(ray_goal.pixel_x) >= 20 || abs(ray_goal.pixel_y) >= 20)
		var/list/gbox = goal_wall ? null : dmrun_visual_box(ray_goal)
		var/gx = gbox ? clamp(ox, gbox[1], gbox[3]) : dmrun_pixel_x(ray_goal)
		var/gy = gbox ? clamp(oy, gbox[2], gbox[4]) : dmrun_pixel_y(ray_goal)
		if(isnull(gx) || isnull(gy))
			return FALSE
		return dmrun_pixel_ray_clear(ox, oy, gx, gy, z, ray_goal, ismovable(ray_origin) ? ray_origin : mover, LETPASSTHROW | LETPASSCLICKS)
	if(dmrun_in_pixel_reach(atom_a, atom_b, reach_px, target, mover))
		return TRUE
	if(oversized_ext && dmrun_pixel_dist(atom_a, atom_b) <= reach_px)
		var/atom/ray_origin2 = mover || neighbor
		var/atom/ray_goal2 = (target && target != ray_origin2) ? target : (ray_origin2 == atom_a ? atom_b : atom_a)
		var/ox2 = dmrun_pixel_x(ray_origin2)
		var/oy2 = dmrun_pixel_y(ray_origin2)
		var/goal2_wall = !isturf(ray_goal2) && (abs(ray_goal2.pixel_x) >= 20 || abs(ray_goal2.pixel_y) >= 20)
		var/list/gbox2 = goal2_wall ? null : dmrun_visual_box(ray_goal2)
		var/gx2 = (gbox2 && isnum(ox2)) ? clamp(ox2, gbox2[1], gbox2[3]) : dmrun_pixel_x(ray_goal2)
		var/gy2 = (gbox2 && isnum(oy2)) ? clamp(oy2, gbox2[2], gbox2[4]) : dmrun_pixel_y(ray_goal2)
		if(isnum(ox2) && isnum(oy2) && isnum(gx2) && isnum(gy2))
			return dmrun_pixel_ray_clear(ox2, oy2, gx2, gy2, z, ray_goal2, ismovable(ray_origin2) ? ray_origin2 : mover, LETPASSTHROW | LETPASSCLICKS)
	return FALSE


// ============================================================================
// 9. Tables & Racks (`code/game/objects/structures/tables_racks.dm`)
// ============================================================================

/// Returns TRUE when a leaving atom bypasses a flipped table's exit block (giant scale or pixel box misses table).
/obj/structure/table/proc/dmrun_can_bypass_table_exit(atom/movable/leaving)
	if(isliving(leaving) && dmrun_mob_scale(leaving) >= dmrun_effective_scale(src) * 2.5)
		return TRUE
	return dmrun_border_exit_clear(leaving, src)

/// Returns TRUE when mover's relative scale lets them step over or crawl under a table.
/obj/structure/table/proc/dmrun_table_scale_allows_through(atom/movable/mover)
	if(!isliving(mover))
		return FALSE
	var/mob/living/living_mover = mover
	var/mob_scale = dmrun_mob_scale(living_mover)
	var/table_scale = dmrun_effective_scale(src)
	if(mob_scale >= table_scale * 2.5)
		return TRUE
	if(!is_flipped && mob_scale <= table_scale * 0.5 && !(living_mover.movement_type & MOVETYPES_NOT_TOUCHING_GROUND))
		return TRUE
	return FALSE

/// Computes clamped pixel placement offset list(x_offset, y_offset) for placing items on tables.
/obj/structure/table/proc/dmrun_table_place_offset(list/modifiers)
	var/x_offset = 0
	var/y_offset = 0
	var/list/click_off = dmrun_cell_movement_enabled() ? dmrun_click_pixel_offset(src, modifiers) : null
	if(click_off)
		var/cx_off = click_off[1]
		var/cy_off = click_off[2]
		if(istype(src, /obj/structure/table/rolling))
			cx_off -= step_x
			cy_off -= step_y
		x_offset = clamp(cx_off, -(ICON_SIZE_X * 0.5), ICON_SIZE_X * 0.5)
		y_offset = clamp(cy_off, -(ICON_SIZE_Y * 0.5), ICON_SIZE_Y * 0.5)
	else if(LAZYACCESS(modifiers, ICON_X) && LAZYACCESS(modifiers, ICON_Y))
		// Clamp it so that the icon never moves more than 16 pixels in either direction (thus leaving the table turf)
		x_offset = clamp(text2num(LAZYACCESS(modifiers, ICON_X)) - 16, -(ICON_SIZE_X * 0.5), ICON_SIZE_X * 0.5)
		y_offset = clamp(text2num(LAZYACCESS(modifiers, ICON_Y)) - 16, -(ICON_SIZE_Y * 0.5), ICON_SIZE_Y * 0.5)
	return list(x_offset, y_offset)

/// Copies the rolling table's pixel step offset (and optionally glide size) onto a carried rider/item.
/obj/structure/table/rolling/proc/dmrun_sync_rolling_step(atom/movable/rider, sync_glide = FALSE)
	if(dmrun_cell_movement_enabled() && isturf(loc) && rider.loc == loc && (step_x || step_y))
		if(sync_glide)
			rider.set_glide_size(glide_size)
		dmrun_set_cell_step(rider, step_x, step_y)

/// Implementation for /obj/structure/table/rolling/dmrun_sync_attachments() keeping riders and items aligned.
/obj/structure/table/rolling/proc/dmrun_hook_sync_attachments()
	if(!isturf(loc))
		return
	for(var/atom/movable/attached_movable as anything in attached_items)
		if(!QDELETED(attached_movable) && attached_movable.loc == loc)
			attached_movable.set_glide_size(glide_size)
			dmrun_set_cell_step(attached_movable, step_x, step_y)
			attached_movable.dmrun_sync_orbiters()
	var/list/tbox = dmrun_pixel_box(src)
	for(var/mob/living/living_mob in loc.contents)
		if(living_mob == pulledby || living_mob.anchored || living_mob.buckled)
			continue
		if(living_mob.body_position == LYING_DOWN || (tbox && dmrun_boxes_overlap(tbox, dmrun_nav_box(living_mob))))
			living_mob.set_glide_size(glide_size)
			dmrun_set_cell_step(living_mob, step_x, step_y)
			living_mob.dmrun_sync_orbiters()
	dmrun_sync_orbiters()

/// Evaluates scale-based glass table shattering; returns FALSE (tiny, safe), TRUE (giant, shattered), or null (normal check).
/obj/structure/table/glass/proc/dmrun_check_scale_break(mob/living/M)
	var/mob_scale = dmrun_mob_scale(M)
	var/table_scale = dmrun_effective_scale(src)
	if(mob_scale <= table_scale * 0.5)
		return FALSE
	if(M.has_gravity() && !(M.movement_type & MOVETYPES_NOT_TOUCHING_GROUND) && mob_scale >= table_scale * 2.5)
		table_shatter(M)
		return TRUE
	return null

/// Returns TRUE when target's body box overlaps table_box (or when pixel box filtering is inactive).
/obj/structure/table/optable/proc/dmrun_mob_on_optable(mob/living/target, list/table_box)
	if(!table_box)
		return TRUE
	var/list/mbox = dmrun_body_box(target)
	return !mbox || dmrun_boxes_overlap(table_box, mbox)


// ============================================================================
// 10. Climbable Element (`code/datums/elements/climbable.dm`)
// ============================================================================

/// Pixel-aware behind-border check for climbing ON_BORDER_1 railings/structures.
/datum/element/climbable/proc/dmrun_can_climb_border(atom/source, mob/user)
	var/ux = dmrun_pixel_x(user)
	var/uy = dmrun_pixel_y(user)
	var/sx = dmrun_pixel_x(source)
	var/sy = dmrun_pixel_y(source)
	if(isnum(ux) && isnum(uy) && isnum(sx) && isnum(sy))
		var/behind_dir = NONE
		if(ux < sx - ICON_SIZE_X * 0.5)
			behind_dir |= EAST
		else if(ux >= sx + ICON_SIZE_X * 0.5)
			behind_dir |= WEST
		if(uy < sy - ICON_SIZE_Y * 0.5)
			behind_dir |= NORTH
		else if(uy >= sy + ICON_SIZE_Y * 0.5)
			behind_dir |= SOUTH
		return (behind_dir & source.dir) != source.dir
	var/dir_step = get_dir(user, source.loc)
	return (dir_step & source.dir) != source.dir

/// Adjusts climb duration and post-climb stun based on relative climber vs structure scale.
/datum/element/climbable/proc/dmrun_adjust_climb_timings(atom/climbed_thing, mob/living/user, adjusted_climb_time, adjusted_climb_stun)
	var/climber_scale = dmrun_mob_scale(user)
	var/thing_scale = dmrun_effective_scale(climbed_thing)
	if(climber_scale >= thing_scale * 2.5)
		adjusted_climb_time = 0
		adjusted_climb_stun = 0
	else if(climber_scale <= thing_scale * 0.55)
		adjusted_climb_time *= 1.5
	return list(adjusted_climb_time, adjusted_climb_stun)

/// Pixel-aware climb execution handling border vaults, same-turf non-overlapping climbs, multi-step climbs, and step alignment.
/datum/element/climbable/proc/dmrun_do_pixel_climb(atom/climbed_thing, mob/living/user, params)
	climbed_thing.set_density(FALSE)
	var/dir_step = get_dir(user, climbed_thing.loc)
	var/turf/target_turf = get_turf(climbed_thing)
	var/same_loc = climbed_thing.loc == user.loc
	var/on_border_front = FALSE
	if((climbed_thing.flags_1 & ON_BORDER_1) && !same_loc)
		var/ux = dmrun_pixel_x(user)
		var/uy = dmrun_pixel_y(user)
		var/sx = dmrun_pixel_x(climbed_thing)
		var/sy = dmrun_pixel_y(climbed_thing)
		if(isnum(ux) && isnum(uy) && isnum(sx) && isnum(sy))
			if((climbed_thing.dir & EAST) && ux >= sx + 14)
				on_border_front = TRUE
			else if((climbed_thing.dir & WEST) && ux <= sx - 14)
				on_border_front = TRUE
			if((climbed_thing.dir & NORTH) && uy >= sy + 14)
				on_border_front = TRUE
			else if((climbed_thing.dir & SOUTH) && uy <= sy - 14)
				on_border_front = TRUE
		else if(dir_step & REVERSE_DIR(climbed_thing.dir))
			on_border_front = TRUE
	if((climbed_thing.flags_1 & ON_BORDER_1) && (same_loc || !on_border_front))
		//it can be vaulted over in two different cardinal directions. we choose one.
		if(ISDIAGONALDIR(climbed_thing.dir) && same_loc)
			if(params) //we check the icon x and y parameters of the click-drag to determine step_dir.
				var/list/modifiers = params2list(params)
				var/x_dist = (text2num(LAZYACCESS(modifiers, ICON_X)) - ICON_SIZE_X / 2) * (climbed_thing.dir & WEST ? -1 : 1)
				var/y_dist = (text2num(LAZYACCESS(modifiers, ICON_Y)) - ICON_SIZE_Y / 2) * (climbed_thing.dir & SOUTH ? -1 : 1)
				dir_step = (x_dist >= y_dist ? (EAST|WEST) : (NORTH|SOUTH)) & climbed_thing.dir
			target_turf = get_step(user, dir_step)
		else
			target_turf = get_step(climbed_thing, climbed_thing.dir)
			dir_step = get_dir(user, target_turf)
	if(same_loc && !(climbed_thing.flags_1 & ON_BORDER_1))
		// Under pixel movement, a small mob standing flush beside a crate/table can already share
		// climbed_thing.loc without overlapping it. Climb onto climbed_thing's pixel center directly.
		var/list/u_box = dmrun_nav_box(user)
		var/list/c_box = dmrun_nav_box(climbed_thing)
		if(u_box && c_box && !dmrun_boxes_overlap(u_box, c_box))
			var/atom/movable/same_climbed_movable = ismovable(climbed_thing) ? climbed_thing : null
			var/target_sx = same_climbed_movable ? same_climbed_movable.step_x : 0
			var/target_sy = same_climbed_movable ? same_climbed_movable.step_y : 0
			var/old_sx = user.step_x
			var/old_sy = user.step_y
			dmrun_set_cell_step(user, target_sx, target_sy)
			user.dmrun_sync_attachments()
			if(LAZYACCESS(user._listen_lookup, COMSIG_DMRUN_PIXEL_STEP))
				SEND_SIGNAL(user, COMSIG_DMRUN_PIXEL_STEP, old_sx, old_sy, user.step_x, user.step_y)
			. = TRUE
		else
			. = step(user, dir_step)
	else if(target_turf && get_dist(user, target_turf) > 1)
		if(step(user, get_dir(user, target_turf)) && !QDELETED(user) && !QDELETED(climbed_thing) && user.loc != target_turf)
			. = step(user, get_dir(user, target_turf))
		else
			. = (!QDELETED(user) && user.loc == target_turf)
	else
		. = step(user, dir_step)
	if(. && !QDELETED(user) && !QDELETED(climbed_thing) && !(climbed_thing.flags_1 & ON_BORDER_1) && user.loc == climbed_thing.loc && ismovable(climbed_thing))
		var/atom/movable/climbed_movable = climbed_thing
		if(user.step_x != climbed_movable.step_x || user.step_y != climbed_movable.step_y)
			var/old_sx2 = user.step_x
			var/old_sy2 = user.step_y
			dmrun_set_cell_step(user, climbed_movable.step_x, climbed_movable.step_y)
			user.dmrun_sync_attachments()
			if(LAZYACCESS(user._listen_lookup, COMSIG_DMRUN_PIXEL_STEP))
				SEND_SIGNAL(user, COMSIG_DMRUN_PIXEL_STEP, old_sx2, old_sy2, user.step_x, user.step_y)
	if(!QDELETED(climbed_thing))
		climbed_thing.set_density(TRUE)


// ============================================================================
// 11. Stairs (`code/game/objects/structures/stairs.dm`)
// ============================================================================

/// Handles terminator stair exit under pixel movement, capturing perpendicular step offset before async ascent.
/obj/structure/stairs/proc/dmrun_handle_stair_exit(atom/movable/leaving)
	if(leaving.dmrun_pixel_step_verified && leaving.dmrun_step_destination && leaving.dmrun_step_destination != get_step(loc, dir))
		return
	if(leaving.currently_z_moving)
		return COMPONENT_ATOM_BLOCK_EXIT
	var/perp_step = (dir & (NORTH | SOUTH)) ? (leaving.dmrun_pixel_step_verified ? leaving.dmrun_step_x : leaving.step_x) : (leaving.dmrun_pixel_step_verified ? leaving.dmrun_step_y : leaving.step_y)
	leaving.set_currently_z_moving(CURRENTLY_Z_ASCENDING)
	INVOKE_ASYNC(src, PROC_REF(stair_ascend), leaving, perp_step)
	leaving.Bump(src)
	return COMPONENT_ATOM_BLOCK_EXIT

/// Restores and clamps a stair climber's perpendicular pixel offset on the landing turf without penetrating adjacent walls/obstacles.
/obj/structure/stairs/proc/dmrun_post_stair_ascend(atom/movable/climber, turf/target, saved_perp)
	if(!dmrun_cell_movement_enabled() || QDELETED(climber) || climber.loc != target || climber.anchored)
		return
	if(saved_perp)
		var/cx0 = (target.x - 1) * ICON_SIZE_X
		var/cy0 = (target.y - 1) * ICON_SIZE_Y
		var/list/cbox = dmrun_composite_nav_box(climber, cx0, cy0)
		var/x_left = cbox ? max(0, cx0 - cbox[1]) : dmrun_base_half(climber)
		var/x_right = cbox ? max(0, cbox[3] - cx0) : dmrun_base_half(climber)
		var/y_bot = cbox ? max(0, cy0 - cbox[2]) : dmrun_base_half(climber)
		var/y_top = cbox ? max(0, cbox[4] - cy0) : dmrun_base_half(climber)
		var/new_sx = (dir & (NORTH | SOUTH)) ? clamp(saved_perp, -(ICON_SIZE_X * 0.5), ICON_SIZE_X * 0.5 - 1) : 0
		var/new_sy = (dir & (EAST | WEST)) ? clamp(saved_perp, -(ICON_SIZE_Y * 0.5), ICON_SIZE_Y * 0.5 - 1) : 0
		var/min_sx = -(ICON_SIZE_X * 0.5)
		var/max_sx = ICON_SIZE_X * 0.5 - 1
		var/min_sy = -(ICON_SIZE_Y * 0.5)
		var/max_sy = ICON_SIZE_Y * 0.5 - 1
		if(new_sx)
			var/turf/t_east = get_step(target, EAST)
			if(!t_east || t_east.density || !t_east.CanPass(climber, WEST))
				max_sx = min(max_sx, max(0, floor(16 - x_right)))
			var/turf/t_west = get_step(target, WEST)
			if(!t_west || t_west.density || !t_west.CanPass(climber, EAST))
				min_sx = max(min_sx, -max(0, floor(16 - x_left)))
			for(var/turf/check_t as anything in list(target, t_east, t_west))
				if(!check_t)
					continue
				for(var/atom/movable/obs as anything in check_t.contents)
					if(obs == climber || QDELETED(obs))
						continue
					if(!obs.density && !(obs.flags_1 & ON_BORDER_1) && !dmrun_is_nondense_blocker(obs))
						continue
					if(climber.buckled_mobs && (obs in climber.buckled_mobs))
						continue
					var/obs_border = dmrun_is_directional_border(obs)
					var/obs_dir = obs_border ? obs.dir : get_dir(obs, climber)
					if(obs.CanPass(climber, obs_dir))
						continue
					var/list/oboxes = dmrun_pixel_boxes(obs)
					if(!oboxes)
						continue
					for(var/list/obox as anything in oboxes)
						if(cy0 - y_bot >= obox[4] || cy0 + y_top <= obox[2])
							continue
						if(obox[1] >= cx0)
							max_sx = min(max_sx, max(0, floor(obox[1] - cx0 - x_right)))
						else if(obox[3] <= cx0)
							min_sx = max(min_sx, -max(0, floor(cx0 - obox[3] - x_left)))
			new_sx = clamp(new_sx, min_sx, max_sx)
		if(new_sy)
			var/turf/t_north = get_step(target, NORTH)
			if(!t_north || t_north.density || !t_north.CanPass(climber, SOUTH))
				max_sy = min(max_sy, max(0, floor(16 - y_top)))
			var/turf/t_south = get_step(target, SOUTH)
			if(!t_south || t_south.density || !t_south.CanPass(climber, NORTH))
				min_sy = max(min_sy, -max(0, floor(16 - y_bot)))
			for(var/turf/check_t as anything in list(target, t_north, t_south))
				if(!check_t)
					continue
				for(var/atom/movable/obs as anything in check_t.contents)
					if(obs == climber || QDELETED(obs))
						continue
					if(!obs.density && !(obs.flags_1 & ON_BORDER_1) && !dmrun_is_nondense_blocker(obs))
						continue
					if(climber.buckled_mobs && (obs in climber.buckled_mobs))
						continue
					var/obs_border = dmrun_is_directional_border(obs)
					var/obs_dir = obs_border ? obs.dir : get_dir(obs, climber)
					if(obs.CanPass(climber, obs_dir))
						continue
					var/list/oboxes = dmrun_pixel_boxes(obs)
					if(!oboxes)
						continue
					for(var/list/obox as anything in oboxes)
						if(cx0 - x_left >= obox[3] || cx0 + x_right <= obox[1])
							continue
						if(obox[2] >= cy0)
							max_sy = min(max_sy, max(0, floor(obox[2] - cy0 - y_top)))
						else if(obox[4] <= cy0)
							min_sy = max(min_sy, -max(0, floor(cy0 - obox[4] - y_bot)))
			new_sy = clamp(new_sy, min_sy, max_sy)
		if(new_sx || new_sy)
			dmrun_set_cell_step(climber, new_sx, new_sy)
			climber.dmrun_sync_attachments()
	dmrun_resolve_growth_overlap(climber, FALSE, FALSE)


// ============================================================================
// 12. Elevation Element (`code/datums/elements/elevation.dm`)
// ============================================================================

#define ELEVATE_TIME 0.2 SECONDS
#define ELEVATION_SOURCE(datum) "elevation_[REF(datum)]"

/// Registers pixel-step elevation tracking for target on source when cell movement is enabled.
/// Returns TRUE when target does NOT currently overlap an elevating object (caller should skip immediate elevation).
/datum/element/elevation_core/proc/dmrun_track_elevated_mob(turf/source, mob/living/target, atom/old_loc = null)
	if(!dmrun_cell_movement_enabled())
		return FALSE
	RegisterSignal(target, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(on_mob_pixel_step), override = TRUE)
	return !mob_overlaps_elevated(source, target, old_loc)

/// Returns TRUE when target's pixel navigation box actually overlaps an elevating object on turf source
/// (or bridges the narrow seam between two adjacent elevated turfs when already elevated).
/datum/element/elevation_core/proc/mob_overlaps_elevated(turf/source, mob/living/target, atom/old_loc = null)
	if(!isturf(source) || !target || QDELETED(target))
		return FALSE
	var/list/m_box = dmrun_nav_box(target)
	if(!m_box)
		return TRUE
	var/pad = 0
	if(HAS_TRAIT(target, TRAIT_MOB_ELEVATED))
		if(isturf(old_loc) && HAS_TRAIT(old_loc, TRAIT_ELEVATED_TURF))
			pad = 4
		else
			for(var/card in list(NORTH, SOUTH, EAST, WEST))
				var/turf/T_adj = get_step(source, card)
				if(T_adj && HAS_TRAIT(T_adj, TRAIT_ELEVATED_TURF))
					pad = 4
					break
	var/list/check_box = pad ? list(m_box[1] - pad, m_box[2] - pad, m_box[3] + pad, m_box[4] + pad) : m_box
	var/found_elevating = FALSE
	for(var/atom/movable/AM as anything in source.contents)
		if(AM == target || QDELETED(AM) || !HAS_TRAIT(AM, TRAIT_ELEVATING_OBJECT))
			continue
		found_elevating = TRUE
		var/list/o_box = dmrun_nav_box(AM)
		if(!o_box || dmrun_boxes_overlap(check_box, o_box))
			return TRUE
	return !found_elevating

/datum/element/elevation_core/proc/on_mob_pixel_step(mob/living/source_mob, old_sx, old_sy, new_sx, new_sy)
	SIGNAL_HANDLER
	if(QDELETED(source_mob) || !isturf(source_mob.loc) || !HAS_TRAIT_FROM(source_mob.loc, TRAIT_ELEVATED_TURF, ELEVATION_SOURCE(src)))
		UnregisterSignal(source_mob, COMSIG_DMRUN_PIXEL_STEP)
		return
	var/overlaps = mob_overlaps_elevated(source_mob.loc, source_mob)
	var/currently_elevated = source_mob.has_offset(source = ELEVATION_SOURCE(src)) || HAS_TRAIT_FROM(source_mob, TRAIT_MOB_ELEVATED, ELEVATION_SOURCE(src))
	if(overlaps && !currently_elevated)
		register_new_mob(source_mob, elevate_time = ELEVATE_TIME)
	else if(!overlaps && currently_elevated)
		UnregisterSignal(source_mob, list(COMSIG_LIVING_SET_BUCKLED, SIGNAL_ADDTRAIT(TRAIT_IGNORE_ELEVATION), SIGNAL_REMOVETRAIT(TRAIT_IGNORE_ELEVATION)))
		deelevate_mob(source_mob, ELEVATE_TIME)

#undef ELEVATE_TIME
#undef ELEVATION_SOURCE


// ============================================================================
// 13. Climb Walkable Element (`code/datums/elements/climb_walkable.dm`)
// ============================================================================

/// Unregisters pixel-step climb tracking on climber from a climb_walkable structure host.
/datum/element/climb_walkable/proc/dmrun_unregister_climber_step(datum/source, atom/movable/climber)
	if(istype(source, /obj/structure))
		var/obj/structure/climb_struct = source
		climb_struct.UnregisterSignal(climber, COMSIG_DMRUN_PIXEL_STEP)

/// Registers pixel-step climb tracking on arrived and synchronizes TRAIT_ON_CLIMBABLE when cell movement is enabled.
/// Returns TRUE when pixel mode handled the entry, FALSE to fall back to unconditional trait add.
/obj/structure/proc/dmrun_on_climb_enter(atom/movable/arrived, atom/old_loc)
	if(!dmrun_cell_movement_enabled())
		return FALSE
	RegisterSignal(arrived, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(on_climb_pixel_step), override = TRUE)
	dmrun_sync_climb_walkable(arrived, old_loc)
	return TRUE

/obj/structure/proc/on_climb_pixel_step(atom/movable/mover, old_sx, old_sy, new_sx, new_sy)
	SIGNAL_HANDLER
	if(QDELETED(mover) || !isturf(loc) || mover.loc != loc)
		UnregisterSignal(mover, COMSIG_DMRUN_PIXEL_STEP)
		return
	dmrun_sync_climb_walkable(mover)

/obj/structure/proc/dmrun_sync_climb_walkable(atom/movable/mover, atom/old_loc = null)
	if(!mover || QDELETED(mover) || mover == src || !isturf(loc) || mover.loc != loc)
		return
	var/list/m_box = dmrun_nav_box(mover)
	var/list/s_box = dmrun_nav_box(src)
	var/on_top = TRUE
	if(m_box && s_box)
		on_top = dmrun_boxes_overlap(m_box, s_box)
		// Bridge the small seam gap between two adjacent elevated/climbable turfs (e.g. walking from one crate onto an adjacent crate while short).
		if(!on_top && (HAS_TRAIT(mover, TRAIT_ON_CLIMBABLE) || HAS_TRAIT(mover, TRAIT_MOB_ELEVATED)))
			var/bridging = isturf(old_loc) && HAS_TRAIT(old_loc, TRAIT_ELEVATED_TURF)
			if(!bridging && HAS_TRAIT(loc, TRAIT_ELEVATED_TURF))
				var/turf/T_cur = loc
				for(var/card in list(NORTH, SOUTH, EAST, WEST))
					var/turf/T_adj = get_step(T_cur, card)
					if(T_adj && HAS_TRAIT(T_adj, TRAIT_ELEVATED_TURF))
						bridging = TRUE
						break
			if(bridging && dmrun_boxes_overlap(list(m_box[1] - 4, m_box[2] - 4, m_box[3] + 4, m_box[4] + 4), s_box))
				on_top = TRUE
	if(on_top)
		ADD_TRAIT(mover, TRAIT_ON_CLIMBABLE, ELEMENT_TRAIT(/datum/element/climb_walkable))
	else if(HAS_TRAIT(mover, TRAIT_ON_CLIMBABLE))
		REMOVE_TRAIT(mover, TRAIT_ON_CLIMBABLE, ELEMENT_TRAIT(/datum/element/climb_walkable))


// ============================================================================
// 14. Closets & Lockers (`code/game/objects/structures/crates_lockers/closets.dm`)
// ============================================================================

#define LOCKER_FULL -1

/// Captures the closet's current pixel step offset list(step_x, step_y) before dumping contents, or null if not needed.
/obj/structure/closet/proc/dmrun_capture_dump_step(atom/L)
	if(dmrun_cell_movement_enabled() && isturf(L) && L == loc && (step_x || step_y))
		return list(step_x, step_y)
	return null

/// Returns TRUE when another closet sharing the same turf physically overlaps `src` enough to block closing.
/// Adjacent side-by-side or barely grazing (<= 2px) crates under DMRun pixel movement should not falsely block closing.
/obj/structure/closet/proc/dmrun_closet_blocks_close(obj/structure/closet/other)
	if(!dmrun_cell_movement_enabled())
		return TRUE
	var/list/my_box = dmrun_nav_box(src, dmrun_pixel_x(src), dmrun_pixel_y(src))
	var/list/other_box = dmrun_nav_box(other, dmrun_pixel_x(other), dmrun_pixel_y(other))
	if(!my_box || !other_box)
		return TRUE
	var/overlap_x = min(my_box[3], other_box[3]) - max(my_box[1], other_box[1])
	var/overlap_y = min(my_box[4], other_box[4]) - max(my_box[2], other_box[2])
	return overlap_x > 2 && overlap_y > 2

/// Returns TRUE when a living mob sharing the same turf physically overlaps `src` enough to block opening/closing.
/obj/structure/closet/proc/dmrun_closet_mob_blocks(mob/living/L)
	if(!dmrun_cell_movement_enabled())
		return TRUE
	var/list/my_box = dmrun_nav_box(src, dmrun_pixel_x(src), dmrun_pixel_y(src))
	var/list/mob_box = dmrun_foot_box(L)
	if(!my_box || !mob_box)
		return TRUE
	var/overlap_x = min(my_box[3], mob_box[3]) - max(my_box[1], mob_box[1])
	var/overlap_y = min(my_box[4], mob_box[4]) - max(my_box[2], mob_box[2])
	return overlap_x > 2 && overlap_y > 2

/// Applies a captured dump step offset onto a newly dumped movable atom.
/obj/structure/closet/proc/dmrun_apply_dump_step(atom/movable/AM, atom/L, list/saved_step)
	if(!QDELETED(AM) && AM.loc == L && !AM.anchored)
		dmrun_set_cell_step(AM, saved_step[1], saved_step[2])

/// Multi-turf pixel-overlap content sweep when closing an oversized or pixel-offset closet.
/// Returns TRUE when handled (caller should return early), FALSE to run default single-turf take_contents().
/obj/structure/closet/proc/dmrun_take_contents_pixel(atom/location, mapload = FALSE)
	if(mapload || !dmrun_cell_movement_enabled() || !isturf(location) || (dmrun_effective_scale(src) <= 1.25 && !step_x && !step_y))
		return FALSE
	var/list/cbox = dmrun_nav_box(src)
	if(!cbox)
		return FALSE
	var/turf/center_t = location
	var/min_tx = clamp(floor((cbox[1] - 16 + ICON_SIZE_X * 0.5) / ICON_SIZE_X) + 1, 1, world.maxx)
	var/min_ty = clamp(floor((cbox[2] - 16 + ICON_SIZE_Y * 0.5) / ICON_SIZE_Y) + 1, 1, world.maxy)
	var/max_tx = clamp(floor((cbox[3] + 16 + ICON_SIZE_X * 0.5) / ICON_SIZE_X) + 1, 1, world.maxx)
	var/max_ty = clamp(floor((cbox[4] + 16 + ICON_SIZE_Y * 0.5) / ICON_SIZE_Y) + 1, 1, world.maxy)
	var/list/seen = list()
	var/full = FALSE
	for(var/turf/T as anything in block(min_tx, min_ty, center_t.z, max_tx, max_ty, center_t.z))
		for(var/atom/movable/AM in T)
			if(AM == src || seen[AM])
				continue
			seen[AM] = TRUE
			var/list/am_box = isliving(AM) ? dmrun_foot_box(AM) : dmrun_nav_box(AM)
			if(!am_box || !dmrun_boxes_overlap(cbox, am_box))
				continue
			if(insert(AM, mapload) == LOCKER_FULL)
				full = TRUE
				break
		if(full)
			break
	for(var/i in reverse_range(location.get_all_contents()))
		var/atom/movable/thing = i
		thing.atom_storage?.close_all()
	return TRUE

/// Validates scale-adjusted mob size and mob storage capacity for closet insertion.
/obj/structure/closet/proc/dmrun_mob_insertion_allowed(mob/living/L)
	var/mob_scale = dmrun_mob_scale(L)
	var/closet_scale = dmrun_effective_scale(src)
	if(mob_scale > closet_scale * 1.5)
		return FALSE
	if(L.mob_size > MOB_SIZE_TINY) // Tiny mobs are treated as items.
		if(horizontal && L.density)
			return FALSE
		if(L.mob_size > max_mob_size && !(closet_scale > 1.25 && mob_scale <= closet_scale * 1.5))
			return FALSE
		var/mobs_stored = 0
		for(var/mob/living/M in contents)
			mobs_stored++
			if(mobs_stored >= mob_storage_capacity)
				return FALSE
	return TRUE

/// Blocks drag-stuffing an oversized mob or item into a closet with a warning to user.
/obj/structure/closet/proc/dmrun_stuff_target_too_large(atom/movable/O, mob/living/user)
	if(isliving(O))
		var/mob/living/L = O
		if(dmrun_mob_scale(L) > dmrun_effective_scale(src) * 1.5)
			to_chat(user, span_warning(LANG("obj.704f939835cbf775", list(O, src))))
			return TRUE
	else if(dmrun_effective_scale(O) > dmrun_effective_scale(src) * 1.8)
		to_chat(user, span_warning(LANG("obj.704f939835cbf775", list(O, src))))
		return TRUE
	return FALSE

/// Inserts a shoved target into a just-closed closet when sharing the turf or overlapping its pixel box.
/obj/structure/closet/proc/dmrun_locker_shove_insert(mob/living/target)
	if(target.loc == src)
		return TRUE
	if(target.loc != loc && !(dmrun_cell_movement_enabled() && dmrun_box_hits_atom(dmrun_pixel_box(target), src)))
		return FALSE
	target.forceMove(src)
	return TRUE

#undef LOCKER_FULL

#endif
