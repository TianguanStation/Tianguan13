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

/// Returns TRUE if mover's pixel AABB overlaps a localized floor hazard's visual footprint (radius_px half-size).
/proc/dmrun_pixel_hazard_touching(atom/movable/mover, atom/hazard, radius_px = 10)
	if(!mover || !hazard)
		return FALSE
	var/list/mover_box = dmrun_pixel_box(mover)
	if(!mover_box)
		return FALSE
	var/hx = dmrun_pixel_x(hazard)
	var/hy = dmrun_pixel_y(hazard)
	if(isnull(hx) || isnull(hy))
		return FALSE
	if(!isturf(hazard))
		hx += clamp(hazard.pixel_x, -16, 16)
		hy += clamp(hazard.pixel_y, -16, 16)
	return dmrun_boxes_overlap(mover_box, list(hx - radius_px, hy - radius_px, hx + radius_px, hy + radius_px))
#endif
