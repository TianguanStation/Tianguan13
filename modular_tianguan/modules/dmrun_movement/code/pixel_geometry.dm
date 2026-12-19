#ifdef DMRUN
/// Walk up an atom's containment chain (up to 8 hops) to find the top-level atom sitting on a turf.
/proc/dmrun_pixel_carrier(atom/A)
	if(!A || isturf(A))
		return A
	var/atom/cur = A
	var/hops = 0
	while(cur && !isturf(cur.loc) && hops < 8)
		cur = cur.loc
		hops++
	return cur

/// Absolute pixel X coordinate of an atom's tile-center origin plus its carrier's step_x offset.
/proc/dmrun_pixel_x(atom/A)
	var/turf/T = get_turf(A)
	if(!T)
		return null
	var/atom/carrier = dmrun_pixel_carrier(A)
	var/step_offset = 0
	if(ismovable(carrier))
		var/atom/movable/M = carrier
		step_offset = M.step_x
	return (T.x - 1) * ICON_SIZE_X + step_offset

/// Absolute pixel Y coordinate of an atom's tile-center origin plus its carrier's step_y offset.
/proc/dmrun_pixel_y(atom/A)
	var/turf/T = get_turf(A)
	if(!T)
		return null
	var/atom/carrier = dmrun_pixel_carrier(A)
	var/step_offset = 0
	if(ismovable(carrier))
		var/atom/movable/M = carrier
		step_offset = M.step_y
	return (T.y - 1) * ICON_SIZE_Y + step_offset

/// Signed pixel X delta from atom A to atom B (0 if either has no turf or z-levels differ).
/proc/dmrun_pixel_dx(atom/A, atom/B)
	var/turf/TA = get_turf(A)
	var/turf/TB = get_turf(B)
	if(!TA || !TB || TA.z != TB.z)
		return 0
	var/atom/CA = dmrun_pixel_carrier(A)
	var/atom/CB = dmrun_pixel_carrier(B)
	var/sa_x = 0
	var/sb_x = 0
	if(ismovable(CA))
		var/atom/movable/MA = CA
		sa_x = MA.step_x
	if(ismovable(CB))
		var/atom/movable/MB = CB
		sb_x = MB.step_x
	return (TB.x - TA.x) * ICON_SIZE_X + sb_x - sa_x

/// Signed pixel Y delta from atom A to atom B (0 if either has no turf or z-levels differ).
/proc/dmrun_pixel_dy(atom/A, atom/B)
	var/turf/TA = get_turf(A)
	var/turf/TB = get_turf(B)
	if(!TA || !TB || TA.z != TB.z)
		return 0
	var/atom/CA = dmrun_pixel_carrier(A)
	var/atom/CB = dmrun_pixel_carrier(B)
	var/sa_y = 0
	var/sb_y = 0
	if(ismovable(CA))
		var/atom/movable/MA = CA
		sa_y = MA.step_y
	if(ismovable(CB))
		var/atom/movable/MB = CB
		sb_y = MB.step_y
	return (TB.y - TA.y) * ICON_SIZE_Y + sb_y - sa_y

/// Euclidean pixel distance between atoms A and B, supporting multi-tile movable bounding boxes.
/proc/dmrun_pixel_dist(atom/A, atom/B)
	var/turf/TA = get_turf(A)
	var/turf/TB = get_turf(B)
	if(!TA || !TB || TA.z != TB.z)
		return INFINITY
	var/atom/CA = dmrun_pixel_carrier(A)
	var/atom/CB = dmrun_pixel_carrier(B)
	var/ax_min = (TA.x - 1) * ICON_SIZE_X
	var/ay_min = (TA.y - 1) * ICON_SIZE_Y
	var/ax_max = ax_min
	var/ay_max = ay_min
	if(ismovable(CA))
		var/atom/movable/MA = CA
		ax_min += MA.step_x
		ay_min += MA.step_y
		ax_max = ax_min + (MA.bound_width > ICON_SIZE_X ? (MA.bound_width - ICON_SIZE_X) : 0)
		ay_max = ay_min + (MA.bound_height > ICON_SIZE_Y ? (MA.bound_height - ICON_SIZE_Y) : 0)
	var/bx_min = (TB.x - 1) * ICON_SIZE_X
	var/by_min = (TB.y - 1) * ICON_SIZE_Y
	var/bx_max = bx_min
	var/by_max = by_min
	if(ismovable(CB))
		var/atom/movable/MB = CB
		bx_min += MB.step_x
		by_min += MB.step_y
		bx_max = bx_min + (MB.bound_width > ICON_SIZE_X ? (MB.bound_width - ICON_SIZE_X) : 0)
		by_max = by_min + (MB.bound_height > ICON_SIZE_Y ? (MB.bound_height - ICON_SIZE_Y) : 0)
	var/dx = (bx_min > ax_max) ? (bx_min - ax_max) : (ax_min > bx_max ? (bx_max - ax_min) : 0)
	var/dy = (by_min > ay_max) ? (by_min - ay_max) : (ay_min > by_max ? (by_max - ay_min) : 0)
	return sqrt(dx * dx + dy * dy)

/// Euclidean pixel distance between atoms A and B expressed in tiles.
/proc/dmrun_pixel_dist_tiles(atom/A, atom/B)
	var/d = dmrun_pixel_dist(A, B)
	return d >= INFINITY ? INFINITY : d / ICON_SIZE_ALL

/// 8-way BYOND direction from atom A to atom B in pixel space (using 22.5-degree octant boundaries).
/proc/dmrun_pixel_dir(atom/A, atom/B)
	var/dx = dmrun_pixel_dx(A, B)
	var/dy = dmrun_pixel_dy(A, B)
	if(!dx && !dy)
		return NONE
	var/adx = abs(dx)
	var/ady = abs(dy)
	if(adx > ady * 2.414)
		return dx > 0 ? EAST : WEST
	if(ady > adx * 2.414)
		return dy > 0 ? NORTH : SOUTH
	return (dx > 0 ? EAST : WEST) | (dy > 0 ? NORTH : SOUTH)

/// 4-way cardinal BYOND direction from atom A to atom B in pixel space, including wall-mount pixel offsets.
/proc/dmrun_pixel_cardinal_dir(atom/A, atom/B)
	if(!A || !B)
		return NONE
	var/dx = dmrun_pixel_dx(A, B)
	var/dy = dmrun_pixel_dy(A, B)
	if(abs(B.pixel_x) > 16)
		dx += B.pixel_x
	if(abs(B.pixel_y) > 16)
		dy += B.pixel_y
	if(!dx && !dy)
		return NONE
	if(abs(dx) < abs(dy))
		return dy > 0 ? NORTH : SOUTH
	if(dx == 0)
		return dy > 0 ? NORTH : SOUTH
	return dx > 0 ? EAST : WEST

/// Visual angle from atom A to atom B in pixel space (including both step_x/y and pixel_x/y).
/proc/dmrun_pixel_angle(atom/A, atom/B)
	var/turf/TA = get_turf(A)
	var/turf/TB = get_turf(B)
	if(!TA || !TB)
		return 0
	var/atom/CA = dmrun_pixel_carrier(A)
	var/atom/CB = dmrun_pixel_carrier(B)
	var/sa_x = 0
	var/sa_y = 0
	var/sb_x = 0
	var/sb_y = 0
	if(ismovable(CA))
		var/atom/movable/MA = CA
		sa_x = MA.step_x
		sa_y = MA.step_y
	if(ismovable(CB))
		var/atom/movable/MB = CB
		sb_x = MB.step_x
		sb_y = MB.step_y
	var/dx = (TB.x - TA.x) * ICON_SIZE_X + sb_x + B.pixel_x - (sa_x + A.pixel_x)
	var/dy = (TB.y - TA.y) * ICON_SIZE_Y + sb_y + B.pixel_y - (sa_y + A.pixel_y)
	return delta_to_angle(dx, dy)

/// Checks unobstructed click/touch clearance between two directly adjacent turfs (get_dist(A, B) == 1).
/proc/dmrun_turf_adj_clear(turf/A, turf/B, atom/target, atom/movable/mover, check_a_body = FALSE, check_b_body = FALSE)
	if(!A || !B || A.z != B.z)
		return FALSE
	if(A == B)
		return TRUE
	if(get_dist(A, B) > 1)
		return FALSE
	if(A.x == B.x || A.y == B.y)
		return A.ClickCross(get_dir(A, B), !check_a_body, target, mover) && B.ClickCross(get_dir(B, A), !check_b_body, target, mover)
	var/in_dir = get_dir(A, B)
	var/d1 = in_dir & 3
	var/d2 = in_dir & 12
	for(var/d in list(d1, d2))
		if(!A.ClickCross(d, !check_a_body, target, mover))
			continue
		var/turf/T1 = get_step(A, d)
		if(!T1 || T1.density)
			continue
		if(!T1.ClickCross(get_dir(T1, B), FALSE, target, mover) || !T1.ClickCross(get_dir(T1, A), FALSE, target, mover))
			continue
		if(!B.ClickCross(get_dir(B, T1), !check_b_body, target, mover))
			continue
		return TRUE
	return FALSE

/// Checks unobstructed click/touch path between two turfs up to 2 grid tiles apart (for seam-straddling pixel reach).
/proc/dmrun_pixel_path_clear(turf/T0, turf/T1, atom/target, atom/movable/mover)
	if(!T0 || !T1 || T0.z != T1.z)
		return FALSE
	if(T0 == T1)
		return TRUE
	var/tile_dist = get_dist(T0, T1)
	if(tile_dist == 1)
		return dmrun_turf_adj_clear(T0, T1, target, mover, FALSE, FALSE)
	if(tile_dist > 2)
		return FALSE
	var/dx = T1.x - T0.x
	var/dy = T1.y - T0.y
	var/sx = sign(dx)
	var/sy = sign(dy)
	if(dx == 0 || dy == 0 || (abs(dx) == 2 && abs(dy) == 2))
		var/turf/M = locate(T0.x + sx, T0.y + sy, T0.z)
		if(M && !M.density && dmrun_turf_adj_clear(T0, M, target, mover, FALSE, TRUE) && dmrun_turf_adj_clear(M, T1, target, mover, TRUE, FALSE))
			return TRUE
		return FALSE
	var/turf/M1 = abs(dx) == 2 ? locate(T0.x + sx, T0.y, T0.z) : locate(T0.x, T0.y + sy, T0.z)
	var/turf/M2 = locate(T0.x + sx, T0.y + sy, T0.z)
	if(M1 && !M1.density && dmrun_turf_adj_clear(T0, M1, target, mover, FALSE, TRUE) && dmrun_turf_adj_clear(M1, T1, target, mover, TRUE, FALSE))
		return TRUE
	if(M2 && !M2.density && dmrun_turf_adj_clear(T0, M2, target, mover, FALSE, TRUE) && dmrun_turf_adj_clear(M2, T1, target, mover, TRUE, FALSE))
		return TRUE
	return FALSE

/// Checks whether atoms A and B are within reach_px Euclidean pixel distance with an unobstructed path.
/proc/dmrun_in_pixel_reach(atom/A, atom/B, reach_px = DMRUN_MELEE_REACH_PX, atom/target = null, atom/movable/mover = null)
	if(!A || !B)
		return FALSE
	var/turf/TA = get_turf(A)
	var/turf/TB = get_turf(B)
	if(!TA || !TB || TA.z != TB.z)
		return FALSE
	if(dmrun_pixel_dist(A, B) > reach_px)
		return FALSE
	if(TA == TB)
		return TRUE
	return dmrun_pixel_path_clear(TA, TB, target, mover)

/// Returns TRUE if atom A is a directional edge/border obstacle (thin 4px slab along A.dir).
/proc/dmrun_is_directional_border(atom/A)
	if(!ismovable(A))
		return FALSE
	if(istype(A, /obj/structure/window))
		var/obj/structure/window/W = A
		return !W.fulltile
	if(istype(A, /obj/structure/table))
		var/obj/structure/table/T = A
		return !!T.is_flipped
	if(istype(A, /obj/machinery/door/window) || istype(A, /obj/structure/railing) || istype(A, /obj/machinery/door/firedoor/border_only))
		return TRUE
	return !!(A.flags_1 & ON_BORDER_1)

/// Weakrefs of oversized transformed floor hazards keyed by REF(hazard) for cross-turf pixel detection.
var/global/list/dmrun_scaled_hazards
/// Cached /icon handles keyed by "[icon_resource]" for fast O(1) GetPixel sprite alpha queries.
var/global/list/dmrun_icon_cache
/// Cached valid icon dir (dir or SOUTH) keyed by "[icon_resource]|[icon_state]|[dir]" for GetPixel lookups.
var/global/list/dmrun_icon_dir_cache

/// Returns TRUE if M is a non-identity /matrix transform.
/proc/dmrun_transform_is_non_identity(matrix/M)
	if(!istype(M))
		return FALSE
	return M.a != 1 || M.b != 0 || M.c != 0 || M.d != 0 || M.e != 1 || M.f != 0

/// Returns TRUE if atom A has a transform matrix that scales it past 1.25x or translates it past 8px.
/proc/dmrun_is_oversized_transform(atom/A)
	if(!A || !istype(A.transform, /matrix))
		return FALSE
	var/matrix/M = A.transform
	return (abs(M.a) + abs(M.b) > 1.25) || (abs(M.d) + abs(M.e) > 1.25) || abs(M.c) > 8 || abs(M.f) > 8

/// Transforms a local box [lx1, ly1, lx2, ly2] centered around (cx, cy) through affine /matrix M into world-pixel AABB.
/proc/dmrun_transform_aabb(cx, cy, lx1, ly1, lx2, ly2, matrix/M, max_half = 512)
	var/lcx = (lx1 + lx2) * 0.5
	var/lcy = (ly1 + ly2) * 0.5
	var/lhw = (lx2 - lx1) * 0.5
	var/lhh = (ly2 - ly1) * 0.5
	if(!dmrun_transform_is_non_identity(M))
		return list(cx + lx1, cy + ly1, cx + lx2, cy + ly2)
	var/tcx = cx + M.a * lcx + M.b * lcy + M.c
	var/tcy = cy + M.d * lcx + M.e * lcy + M.f
	var/thw = min(max_half, max(1, abs(M.a) * lhw + abs(M.b) * lhh))
	var/thh = min(max_half, max(1, abs(M.d) * lhw + abs(M.e) * lhh))
	return list(tcx - thw, tcy - thh, tcx + thw, tcy + thh)

/// Returns the base localized hazard radius in pixels (> 0 if atom is a floor hazard, else 0).
/proc/dmrun_hazard_radius(atom/movable/hazard)
	if(!hazard)
		return 0
	if(istype(hazard, /obj/item/restraints/legcuffs/beartrap) || istype(hazard, /obj/structure/tripwire))
		return 10
	if(istype(hazard, /obj/effect/mine) || istype(hazard, /obj/structure/trap))
		return 11
	if(hazard.GetComponent(/datum/component/caltrop))
		return 12
	if(hazard.GetComponent(/datum/component/slippery))
		return 10
	return 0

/// Registers or removes an oversized transformed floor hazard in the global weakref registry.
/proc/dmrun_register_scaled_hazard(atom/A)
	if(!ismovable(A) || QDELETED(A))
		return
	var/atom/movable/AM = A
	var/key = REF(AM)
	if(!isturf(AM.loc) || !dmrun_is_oversized_transform(AM) || !dmrun_hazard_radius(AM))
		if(dmrun_scaled_hazards)
			dmrun_scaled_hazards -= key
		return
	if(!dmrun_scaled_hazards)
		dmrun_scaled_hazards = list()
	dmrun_scaled_hazards[key] = WEAKREF(AM)

/// Returns a cached /icon handle for icon_file so GetPixel queries avoid repeated /icon allocations.
/proc/dmrun_get_cached_icon(icon_file)
	if(!icon_file)
		return null
	if(!dmrun_icon_cache)
		dmrun_icon_cache = list()
	var/icon_key = "[icon_file]"
	if(!icon_key)
		return null
	var/icon/I = dmrun_icon_cache[icon_key]
	if(!istype(I))
		I = icon(icon_file)
		if(!istype(I))
			return null
		if(length(dmrun_icon_cache) >= 256)
			dmrun_icon_cache.Cut()
		dmrun_icon_cache[icon_key] = I
	return I

/// Resolves whether (icon_file, state) supports dir (else falls back to SOUTH for 1-dir states), cached.
/proc/dmrun_get_icon_dir(icon_file, state, dir)
	if(!dir || dir == SOUTH)
		return SOUTH
	if(!dmrun_icon_dir_cache)
		dmrun_icon_dir_cache = list()
	var/dkey = "[icon_file]|[state]|[dir]"
	var/cached = dmrun_icon_dir_cache[dkey]
	if(cached)
		return cached
	var/resolved = SOUTH
	var/list/states = icon_states(icon(icon_file, state, dir))
	if(length(states) && (state in states))
		resolved = dir
	if(length(dmrun_icon_dir_cache) >= 1024)
		dmrun_icon_dir_cache.Cut()
	dmrun_icon_dir_cache[dkey] = resolved
	return resolved

/// Returns list(x1, y1, x2, y2) world-pixel AABB for atom A, or null if A has no turf and overrides aren't numeric.
/proc/dmrun_pixel_box(atom/A, cx_override = null, cy_override = null)
	if(!A)
		return null
	var/cx = isnum(cx_override) ? cx_override : dmrun_pixel_x(A)
	var/cy = isnum(cy_override) ? cy_override : dmrun_pixel_y(A)
	if(isnull(cx) || isnull(cy))
		return null
	if(isturf(A))
		return list(cx - 16, cy - 16, cx + 16, cy + 16)
	if(ismovable(A))
		var/atom/movable/M = A
		if(M.bound_width > ICON_SIZE_X || M.bound_height > ICON_SIZE_Y)
			var/bx0 = cx - 16 + M.bound_x
			var/by0 = cy - 16 + M.bound_y
			return list(bx0, by0, bx0 + M.bound_width, by0 + M.bound_height)
		if(dmrun_is_directional_border(M))
			switch(M.dir)
				if(NORTH)
					return list(cx - 16, cy + 12, cx + 16, cy + 16)
				if(SOUTH)
					return list(cx - 16, cy - 16, cx + 16, cy - 12)
				if(EAST)
					return list(cx + 12, cy - 16, cx + 16, cy + 16)
				if(WEST)
					return list(cx - 16, cy - 16, cx - 12, cy + 16)
				else
					return list(cx - 16, cy - 16, cx + 16, cy + 16)
	var/half = 10
	if(isliving(A))
		var/mob/living/L = A
		if(L.mob_size <= MOB_SIZE_SMALL)
			half = 5
		else if(L.mob_size >= MOB_SIZE_LARGE)
			half = 12
		else
			half = 8
		if(dmrun_transform_is_non_identity(L.transform))
			var/matrix/LM = L.transform
			// Scale mob physical collision box without 2.5D vertical height shift M.f and keep <= 28x28px
			// so resized/giant characters feel larger without softlocking in 32px standard corridors/airlocks.
			var/lhw = clamp(abs(LM.a) * half + abs(LM.b) * half, 3, 14)
			var/lhh = clamp(abs(LM.d) * half + abs(LM.e) * half, 3, 14)
			return list(cx - lhw, cy - lhh, cx + lhw, cy + lhh)
		return list(cx - half, cy - half, cx + half, cy + half)
	else if(istype(A, /obj/vehicle))
		half = 13
	else if(istype(A, /obj/machinery/door) || istype(A, /obj/structure/window) || istype(A, /obj/structure/grille) || istype(A, /obj/machinery/vending) || istype(A, /obj/machinery/disposal))
		half = 16
	else if(istype(A, /obj/structure/table))
		half = 14
	else if(istype(A, /obj/structure/closet/crate))
		half = 12
	else if(istype(A, /obj/structure/closet))
		half = 13
	else if(istype(A, /obj/structure/tripwire/post))
		half = 5
	else if(istype(A, /obj/effect/portal))
		half = 10
	else if(istype(A, /obj/machinery) || istype(A, /obj/structure))
		half = 12
	if(dmrun_transform_is_non_identity(A.transform))
		return dmrun_transform_aabb(cx, cy, -half, -half, half, half, A.transform, 256)
	return list(cx - half, cy - half, cx + half, cy + half)

/// Returns a list of 1 AABB (or 2 cardinal edge slabs for diagonal ON_BORDER_1 objects) for true L-shape checks.
/proc/dmrun_pixel_boxes(atom/A, cx_override = null, cy_override = null)
	if(!A)
		return null
	if(ismovable(A) && dmrun_is_directional_border(A))
		var/atom/movable/M = A
		if((M.dir & (NORTH|SOUTH)) && (M.dir & (EAST|WEST)))
			var/cx = isnum(cx_override) ? cx_override : dmrun_pixel_x(M)
			var/cy = isnum(cy_override) ? cy_override : dmrun_pixel_y(M)
			if(isnull(cx) || isnull(cy))
				return null
			var/list/ns_slab = (M.dir & NORTH) ? list(cx - 16, cy + 12, cx + 16, cy + 16) : list(cx - 16, cy - 16, cx + 16, cy - 12)
			var/list/ew_slab = (M.dir & EAST) ? list(cx + 12, cy - 16, cx + 16, cy + 16) : list(cx - 16, cy - 16, cx - 12, cy + 16)
			return list(ns_slab, ew_slab)
	var/list/single = dmrun_pixel_box(A, cx_override, cy_override)
	return single ? list(single) : null

/// Strict AABB overlap test (touching edges are flush and do not overlap).
/proc/dmrun_boxes_overlap(list/box_a, list/box_b)
	return !!(box_a && box_b && box_a[1] < box_b[3] && box_a[3] > box_b[1] && box_a[2] < box_b[4] && box_a[4] > box_b[2])

/// Returns TRUE if box overlaps target's pixel AABB (or either slab of a diagonal ON_BORDER_1 object), expanded by pad px.
/proc/dmrun_box_hits_atom(list/box, atom/target, pad = 0)
	if(!box || !target)
		return FALSE
	var/list/target_boxes = dmrun_pixel_boxes(target)
	if(!target_boxes)
		return FALSE
	var/ax1 = box[1] - pad
	var/ay1 = box[2] - pad
	var/ax2 = box[3] + pad
	var/ay2 = box[4] + pad
	for(var/list/tbox as anything in target_boxes)
		if(ax1 < tbox[3] && ax2 > tbox[1] && ay1 < tbox[4] && ay2 > tbox[2])
			return TRUE
	return FALSE

/// Liang-Barsky 2D segment-vs-AABB intersection for t in [0, 1]. Returns list(t, hx, hy) on hit, or null on miss.
/proc/dmrun_ray_aabb_hit(x0, y0, x1, y1, x_min, y_min, x_max, y_max)
	var/dx = x1 - x0
	var/dy = y1 - y0
	if(!dx && !dy)
		if(x0 >= x_min && x0 <= x_max && y0 >= y_min && y0 <= y_max)
			return list(0, x0, y0)
		return null
	var/t_min = 0
	var/t_max = 1
	if(!dx)
		if(x0 < x_min || x0 > x_max)
			return null
	else
		var/inv_dx = 1 / dx
		var/tx1 = (x_min - x0) * inv_dx
		var/tx2 = (x_max - x0) * inv_dx
		if(tx1 > tx2)
			var/tmp_x = tx1
			tx1 = tx2
			tx2 = tmp_x
		if(tx1 > t_min)
			t_min = tx1
		if(tx2 < t_max)
			t_max = tx2
		if(t_min > t_max)
			return null
	if(!dy)
		if(y0 < y_min || y0 > y_max)
			return null
	else
		var/inv_dy = 1 / dy
		var/ty1 = (y_min - y0) * inv_dy
		var/ty2 = (y_max - y0) * inv_dy
		if(ty1 > ty2)
			var/tmp_y = ty1
			ty1 = ty2
			ty2 = tmp_y
		if(ty1 > t_min)
			t_min = ty1
		if(ty2 < t_max)
			t_max = ty2
		if(t_min > t_max)
			return null
	return list(t_min, x0 + dx * t_min, y0 + dy * t_min)

/// Tests segment (x0, y0) -> (x1, y1) against target's pixel box(es) expanded by pad px; returns earliest list(t, hx, hy) or null.
/proc/dmrun_ray_hits_atom(x0, y0, x1, y1, atom/target, pad = 2)
	if(!target)
		return null
	var/list/target_boxes = dmrun_pixel_boxes(target)
	if(!target_boxes)
		return null
	var/list/best_hit
	for(var/list/tbox as anything in target_boxes)
		var/list/hit = dmrun_ray_aabb_hit(x0, y0, x1, y1, tbox[1] - pad, tbox[2] - pad, tbox[3] + pad, tbox[4] + pad)
		if(hit && (!best_hit || hit[1] < best_hit[1]))
			best_hit = hit
	return best_hit

/// Pixel-aware replacement for in_range(source, user).
/proc/dmrun_in_range(atom/source, atom/user)
	if(!source || !user)
		return FALSE
	var/turf/T1 = get_turf(source)
	var/turf/T2 = get_turf(user)
	if(!T1 || !T2 || T1.z != T2.z)
		return FALSE
	if(dmrun_cell_movement_enabled())
		return dmrun_pixel_dist(source, user) <= DMRUN_MELEE_REACH_PX
	return get_dist(T1, T2) <= 1

/// Returns mover's visual footprint AABB for floor hazard checks (full transform-aware feet/body box).
/proc/dmrun_mover_hazard_box(atom/movable/mover, cx_override = null, cy_override = null)
	if(!mover)
		return null
	var/cx = isnum(cx_override) ? cx_override : dmrun_pixel_x(mover)
	var/cy = isnum(cy_override) ? cy_override : dmrun_pixel_y(mover)
	if(isnull(cx) || isnull(cy))
		return null
	var/px = clamp(mover.pixel_x + mover.pixel_w, -16, 16)
	var/py = clamp(mover.pixel_y + mover.pixel_z, -16, 16)
	if(ishuman(mover))
		// Standing human sprite spans [-7..+7] x [-14..+8] (feet to shoulders); full transform rotates
		// lying humans automatically and preserves anchored feet when resized via update_transform().
		return dmrun_transform_aabb(cx + px, cy + py, -7, -14, 7, 8, mover.transform, 512)
	var/half = 10
	if(isliving(mover))
		var/mob/living/L = mover
		if(L.mob_size <= MOB_SIZE_SMALL)
			half = 5
		else if(L.mob_size >= MOB_SIZE_LARGE)
			half = 12
		else
			half = 8
	else if(istype(mover, /obj/vehicle))
		half = 13
	return dmrun_transform_aabb(cx + px, cy + py, -half, -half, half, half, mover.transform, 512)

/// Tests whether mover_box overlaps hazard's actual transformed non-transparent sprite pixels
/// (falling back to transformed radius_px AABB when icon metadata is unavailable or for thin tripwires).
/proc/dmrun_box_hits_hazard(list/mover_box, atom/hazard, radius_px = 10)
	if(!mover_box || !hazard)
		return FALSE
	var/hx = dmrun_pixel_x(hazard)
	var/hy = dmrun_pixel_y(hazard)
	if(isnull(hx) || isnull(hy))
		return FALSE
	if(isturf(hazard))
		return dmrun_boxes_overlap(mover_box, list(hx - 16, hy - 16, hx + 16, hy + 16))
	var/px = hazard.pixel_x + hazard.pixel_w
	var/py = hazard.pixel_y + hazard.pixel_z
	var/matrix/M = istype(hazard.transform, /matrix) ? hazard.transform : null
	var/has_xf = dmrun_transform_is_non_identity(M)

	var/use_sprite = FALSE
	var/icon/I = null
	var/iw = ICON_SIZE_X
	var/ih = ICON_SIZE_Y
	if(hazard.icon && !istype(hazard, /obj/structure/tripwire) && icon_exists(hazard.icon, hazard.icon_state))
		I = dmrun_get_cached_icon(hazard.icon)
		if(I)
			iw = I.Width()
			ih = I.Height()
			if(iw > 0 && ih > 0)
				use_sprite = TRUE

	if(!use_sprite)
		var/list/hbox = has_xf ? dmrun_transform_aabb(hx + px, hy + py, -radius_px, -radius_px, radius_px, radius_px, M, 2048) : list(hx + px - radius_px, hy + py - radius_px, hx + px + radius_px, hy + py + radius_px)
		return dmrun_boxes_overlap(mover_box, hbox)

	var/hw = iw * 0.5
	var/hh = ih * 0.5
	var/pivot_x = hx - 16 + hw + px
	var/pivot_y = hy - 16 + hh + py
	var/list/broad_box = has_xf ? dmrun_transform_aabb(pivot_x, pivot_y, -hw, -hh, hw, hh, M, 2048) : list(pivot_x - hw, pivot_y - hh, pivot_x + hw, pivot_y + hh)
	if(!dmrun_boxes_overlap(mover_box, broad_box))
		return FALSE

	var/ox1 = max(mover_box[1], broad_box[1])
	var/oy1 = max(mover_box[2], broad_box[2])
	var/ox2 = min(mover_box[3], broad_box[3])
	var/oy2 = min(mover_box[4], broad_box[4])
	if(ox1 >= ox2 || oy1 >= oy2)
		return FALSE

	var/check_dir = dmrun_get_icon_dir(hazard.icon, hazard.icon_state, hazard.dir)
	var/ma = has_xf ? M.a : 1
	var/mb = has_xf ? M.b : 0
	var/mc = has_xf ? M.c : 0
	var/md = has_xf ? M.d : 0
	var/me = has_xf ? M.e : 1
	var/mf = has_xf ? M.f : 0
	var/det = ma * me - mb * md
	if(abs(det) < 0.0001)
		return FALSE
	var/inv_det = 1 / det

	var/ux1 = ox1 - pivot_x - mc
	var/uy1 = oy1 - pivot_y - mf
	var/ux2 = ox2 - pivot_x - mc
	var/uy2 = oy2 - pivot_y - mf

	var/c1x = (me * ux1 - mb * uy1) * inv_det + hw
	var/c1y = (ma * uy1 - md * ux1) * inv_det + hh
	var/c2x = (me * ux2 - mb * uy1) * inv_det + hw
	var/c2y = (ma * uy1 - md * ux2) * inv_det + hh
	var/c3x = (me * ux1 - mb * uy2) * inv_det + hw
	var/c3y = (ma * uy2 - md * ux1) * inv_det + hh
	var/c4x = (me * ux2 - mb * uy2) * inv_det + hw
	var/c4y = (ma * uy2 - md * ux2) * inv_det + hh

	var/min_x = min(c1x, c2x, c3x, c4x)
	var/max_x = max(c1x, c2x, c3x, c4x)
	var/min_y = min(c1y, c2y, c3y, c4y)
	var/max_y = max(c1y, c2y, c3y, c4y)
	if(max_x <= 0 || min_x >= iw || max_y <= 0 || min_y >= ih)
		return FALSE

	var/ix_min = clamp(floor(min_x) + 1, 1, iw)
	var/ix_max = clamp(floor(max_x - 0.0001) + 1, ix_min, iw)
	var/iy_min = clamp(floor(min_y) + 1, 1, ih)
	var/iy_max = clamp(floor(max_y - 0.0001) + 1, iy_min, ih)

	var/span_x = ix_max - ix_min
	var/span_y = iy_max - iy_min
	var/step_x_px = span_x > 10 ? max(1, round(span_x / 8, 1)) : 1
	var/step_y_px = span_y > 10 ? max(1, round(span_y / 8, 1)) : 1
	var/is_rotated = (mb != 0 || md != 0)
	var/cell_hx = is_rotated ? (abs(ma) + abs(mb)) * 0.5 : 0
	var/cell_hy = is_rotated ? (abs(md) + abs(me)) * 0.5 : 0

	for(var/iy = iy_min; iy <= iy_max; iy += step_y_px)
		var/ly = iy - 0.5 - hh
		for(var/ix = ix_min; ix <= ix_max; ix += step_x_px)
			if(is_rotated)
				var/lx = ix - 0.5 - hw
				var/wx = pivot_x + ma * lx + mb * ly + mc
				var/wy = pivot_y + md * lx + me * ly + mf
				if(wx + cell_hx < ox1 || wx - cell_hx > ox2 || wy + cell_hy < oy1 || wy - cell_hy > oy2)
					continue
			if(I.GetPixel(ix, iy, hazard.icon_state, check_dir))
				return TRUE
	return FALSE

/// Returns TRUE if mover's visual footprint overlaps a localized floor hazard's transformed sprite pixels.
/proc/dmrun_pixel_hazard_touching(atom/movable/mover, atom/hazard, radius_px = 10)
	if(!mover || !hazard)
		return FALSE
	var/list/mover_box = dmrun_mover_hazard_box(mover)
	if(!mover_box)
		return FALSE
	return dmrun_box_hits_hazard(mover_box, hazard, radius_px)
#endif
