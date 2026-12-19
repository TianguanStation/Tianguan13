#ifdef DMRUN
/// Lazy probe state for DMRun v2 Rust native pixel ops: 0 = unprobed, 1 = available, -1 = unavailable (pure-DM fallback).
var/global/dmrun_native_pixel_ops_state = 0
/// Weakrefs of oversized transformed floor hazards keyed by REF(hazard) (retained for hot-reload compatibility).
var/global/list/dmrun_scaled_hazards
/// Unified weakref registry of ALL oversized transformed movables (hazards, dense obstacles, portals, mobs) keyed by REF(atom).
var/global/list/dmrun_scaled_atoms
/// Cached /icon handles keyed by "[icon_resource]" for fast O(1) GetPixel sprite alpha queries.
var/global/list/dmrun_icon_cache
/// Cached valid icon dir (dir or SOUTH) keyed by "[icon_resource]|[icon_state]|[dir]" for GetPixel lookups.
var/global/list/dmrun_icon_dir_cache
/// Pure-DM cache of tight non-transparent sprite alpha boxes list(min_x, min_y, max_x, max_y, w, h) (or FALSE) keyed by "[icon]|[state]|[dir]".
var/global/list/dmrun_alpha_bbox_cache
/// Lazily built typecache of non-dense movables whose CanPass/CanAllowThrough can still block movement.
var/global/list/dmrun_nondense_blocker_typecache

/// Lazily probes whether the running DMRun server binary exposes v2 native pixel ops.
/proc/dmrun_has_native_pixel_ops()
	if(!dmrun_native_pixel_ops_state)
		dmrun_native_pixel_ops_state = (dmrun_pixel_movement_enabled("pixel_ops_version") >= 2) ? 1 : -1
	return dmrun_native_pixel_ops_state == 1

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

/// Euclidean pixel distance between atoms A and B.
/// Uses edge-to-edge transformed visual bounds when either atom has an oversized transform or wall-mount pixel offset,
/// keeping the fast center/multi-tile path for normal 1x unscaled atoms.
/proc/dmrun_pixel_dist(atom/A, atom/B)
	if(!A || !B)
		return INFINITY
	if(A == B)
		return 0
	var/turf/TA = get_turf(A)
	var/turf/TB = get_turf(B)
	if(!TA || !TB || TA.z != TB.z)
		return INFINITY
	var/atom/CA = dmrun_pixel_carrier(A)
	var/atom/CB = dmrun_pixel_carrier(B)
	var/a_wall = (abs(A.pixel_x) > 16 || abs(A.pixel_y) > 16)
	var/b_wall = (abs(B.pixel_x) > 16 || abs(B.pixel_y) > 16)
	var/use_visual = a_wall || b_wall \
		|| (!isturf(CA) && dmrun_is_oversized_transform(CA)) \
		|| (!isturf(CB) && dmrun_is_oversized_transform(CB))
	if(use_visual)
		var/atom/VA = a_wall ? A : (CA || A)
		var/atom/VB = b_wall ? B : (CB || B)
		var/list/box_a = dmrun_visual_box(VA)
		var/list/box_b = dmrun_visual_box(VB)
		if(box_a && box_b)
			var/vdx = (box_b[1] > box_a[3]) ? (box_b[1] - box_a[3]) : (box_a[1] > box_b[3] ? (box_a[1] - box_b[3]) : 0)
			var/vdy = (box_b[2] > box_a[4]) ? (box_b[2] - box_a[4]) : (box_a[2] > box_b[4] ? (box_a[2] - box_b[4]) : 0)
			return sqrt(vdx * vdx + vdy * vdy)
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
	if(get_dist(TA, TB) > 2)
		var/ax = dmrun_pixel_x(A)
		var/ay = dmrun_pixel_y(A)
		var/bx = dmrun_pixel_x(B)
		var/by = dmrun_pixel_y(B)
		if(isnull(ax) || isnull(ay) || isnull(bx) || isnull(by))
			return FALSE
		return dmrun_pixel_ray_clear(ax, ay, bx, by, TA.z, target || B, mover || (ismovable(A) ? A : null), LETPASSTHROW | LETPASSCLICKS)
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

/// Returns TRUE if atom A is a non-dense movable whose CanPass/CanAllowThrough can still block movement.
/proc/dmrun_is_nondense_blocker(atom/A)
	if(!A)
		return FALSE
	if(!dmrun_nondense_blocker_typecache)
		dmrun_nondense_blocker_typecache = typecacheof(list(
			/obj/structure/plasticflaps,
			/obj/machinery/prisongate,
			/obj/effect/forcefield/cosmic_field,
			/obj/machinery/field/containment,
			/obj/structure/spider/stickyweb,
			/obj/effect/decal/cleanable/food/salt,
			/obj/structure/stairs,
			/obj/structure/spacevine,
			/obj/effect/oneway,
			/obj/effect/path_blocker,
			/obj/structure/puzzle_blockade/oneway,
		))
	return !!dmrun_nondense_blocker_typecache[A.type]

/// Returns TRUE if M is a non-identity /matrix transform.
/proc/dmrun_transform_is_non_identity(matrix/M)
	if(!istype(M))
		return FALSE
	return M.a != 1 || M.b != 0 || M.c != 0 || M.d != 0 || M.e != 1 || M.f != 0

/// Returns TRUE if atom A has a transform matrix that scales it past 1.25x or translates it past 8px.
/proc/dmrun_is_oversized_transform(atom/A)
	if(!A)
		return FALSE
	var/matrix/M = A.transform
	if(!istype(M))
		return FALSE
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
	if(istype(hazard, /obj/item/assembly/mousetrap))
		var/obj/item/assembly/mousetrap/MT = hazard
		return MT.armed ? 7 : 0
	if(istype(hazard, /obj/item/assembly_holder))
		var/obj/item/assembly_holder/AH = hazard
		for(var/obj/item/assembly/mousetrap/MT in AH.assemblies)
			if(MT.armed)
				return 7
		return 0
	if(istype(hazard, /obj/item/pressure_plate))
		return 11
	if(istype(hazard, /obj/machinery/power/supermatter_crystal))
		return 12
	if(istype(hazard, /obj/effect/anomaly/flux) || istype(hazard, /obj/effect/anomaly/grav))
		return 12
	if(istype(hazard, /obj/effect/portal))
		return 10
	if(istype(hazard, /obj/effect/decal/cleanable/fuel_pool))
		return 10
	if(hazard.GetComponent(/datum/component/caltrop))
		return 12
	if(hazard.GetComponent(/datum/component/slippery))
		return 10
	return 0

/// Registers or removes ANY oversized transformed movable in the unified global weakref registry
/// (and mirrors floor hazards into dmrun_scaled_hazards for hot-reload compatibility).
/proc/dmrun_register_scaled_atom(atom/A)
	if(!ismovable(A) || QDELETED(A))
		return
	var/atom/movable/AM = A
	var/key = REF(AM)
	if(!isturf(AM.loc) || !dmrun_is_oversized_transform(AM))
		if(dmrun_scaled_atoms)
			dmrun_scaled_atoms -= key
		if(dmrun_scaled_hazards)
			dmrun_scaled_hazards -= key
		return
	if(!dmrun_scaled_atoms)
		dmrun_scaled_atoms = dmrun_scaled_hazards ? dmrun_scaled_hazards.Copy() : list()
	var/datum/weakref/wr = WEAKREF(AM)
	dmrun_scaled_atoms[key] = wr
	if(dmrun_hazard_radius(AM))
		if(!dmrun_scaled_hazards)
			dmrun_scaled_hazards = list()
		dmrun_scaled_hazards[key] = wr
	else if(dmrun_scaled_hazards)
		dmrun_scaled_hazards -= key

/// Registers or removes an oversized transformed floor hazard (backwards-compatible alias for dmrun_register_scaled_atom).
/proc/dmrun_register_scaled_hazard(atom/A)
	dmrun_register_scaled_atom(A)

/// Returns live oversized transformed /atom/movable instances on z-level z.
/// Delegates to Rust engine tracking in O(1) when v2 native ops are active, else resolves & prunes dmrun_scaled_atoms.
/proc/dmrun_get_oversized_atoms(z)
	if(!z)
		return list()
	if(dmrun_has_native_pixel_ops())
		return dmrun_native_oversized_atoms(z) || list()
	if(!dmrun_scaled_atoms && length(dmrun_scaled_hazards))
		dmrun_scaled_atoms = dmrun_scaled_hazards.Copy()
	var/list/result = list()
	if(!length(dmrun_scaled_atoms))
		return result
	var/list/stale_keys
	for(var/key in dmrun_scaled_atoms)
		var/datum/weakref/wr = dmrun_scaled_atoms[key]
		var/atom/movable/AM = wr?.resolve()
		if(!AM || QDELETED(AM) || !isturf(AM.loc) || !dmrun_is_oversized_transform(AM))
			LAZYADD(stale_keys, key)
			continue
		if(AM.z == z)
			result += AM
	if(stale_keys)
		dmrun_scaled_atoms -= stale_keys
		if(dmrun_scaled_hazards)
			dmrun_scaled_hazards -= stale_keys
	return result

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

/// Returns tight non-transparent sprite bounds list(min_x, min_y, max_x, max_y, w, h) in 1-based BYOND upward-Y coords, or null.
/proc/dmrun_icon_alpha_box(icon_file, state, dir = SOUTH)
	if(!icon_file || isnull(state))
		return null
	if(dmrun_has_native_pixel_ops())
		return dmrun_native_icon_alpha_box(icon_file, state, dir || SOUTH, 1)
	if(!dmrun_alpha_bbox_cache)
		dmrun_alpha_bbox_cache = list()
	var/use_dir = dir || SOUTH
	var/ckey = "[icon_file]|[state]|[use_dir]"
	var/cached = dmrun_alpha_bbox_cache[ckey]
	if(!isnull(cached))
		return islist(cached) ? cached : null
	if(length(dmrun_alpha_bbox_cache) >= 2048)
		dmrun_alpha_bbox_cache.Cut()
	if(!icon_exists(icon_file, state))
		dmrun_alpha_bbox_cache[ckey] = FALSE
		return null
	var/icon/I = dmrun_get_cached_icon(icon_file)
	if(!I)
		dmrun_alpha_bbox_cache[ckey] = FALSE
		return null
	var/iw = I.Width()
	var/ih = I.Height()
	if(iw <= 0 || ih <= 0)
		dmrun_alpha_bbox_cache[ckey] = FALSE
		return null
	var/check_dir = dmrun_get_icon_dir(icon_file, state, use_dir)
	var/step_px = (iw <= 64 && ih <= 64) ? 1 : max(1, round(max(iw, ih) / 32, 1))
	var/min_x = null
	var/min_y = null
	var/max_x = null
	var/max_y = null
	for(var/iy = 1; iy <= ih; iy += step_px)
		for(var/ix = 1; ix <= iw; ix += step_px)
			if(I.GetPixel(ix, iy, state, check_dir))
				if(isnull(min_x) || ix < min_x)
					min_x = ix
				if(isnull(max_x) || ix > max_x)
					max_x = ix
				if(isnull(min_y) || iy < min_y)
					min_y = iy
				if(isnull(max_y) || iy > max_y)
					max_y = iy
	if(isnull(min_x))
		dmrun_alpha_bbox_cache[ckey] = FALSE
		return null
	var/list/bbox = list(min_x, min_y, min(iw, max_x + step_px - 1), min(ih, max_y + step_px - 1), iw, ih)
	dmrun_alpha_bbox_cache[ckey] = bbox
	return bbox

/// Returns the unscaled base collision half-extent (in pixels) for atom A.
/proc/dmrun_base_half(atom/A)
	if(!A)
		return 10
	if(isturf(A))
		return 16
	if(isliving(A))
		var/mob/living/L = A
		if(L.mob_size <= MOB_SIZE_SMALL)
			return 5
		if(L.mob_size >= MOB_SIZE_LARGE)
			return 12
		return 8
	if(istype(A, /obj/vehicle/sealed/car/speedwagon))
		return 44
	if(istype(A, /obj/energy_ball))
		return 36
	if(istype(A, /obj/vehicle))
		return 13
	if(istype(A, /obj/machinery/door) \
		|| istype(A, /obj/structure/mineral_door) \
		|| istype(A, /obj/structure/window) \
		|| istype(A, /obj/structure/grille) \
		|| istype(A, /obj/machinery/vending) \
		|| istype(A, /obj/machinery/disposal) \
		|| istype(A, /obj/effect/forcefield) \
		|| istype(A, /obj/machinery/shieldwall) \
		|| istype(A, /obj/structure/holosign/barrier) \
		|| istype(A, /obj/structure/plasticflaps) \
		|| istype(A, /obj/machinery/prisongate) \
		|| istype(A, /obj/machinery/field/containment) \
		|| istype(A, /obj/structure/fluff/airlock_filler))
		return 16
	if(istype(A, /obj/structure/table))
		return 14
	if(istype(A, /obj/structure/closet/crate))
		return 12
	if(istype(A, /obj/structure/closet))
		return 13
	if(istype(A, /obj/structure/tripwire/post))
		return 5
	if(istype(A, /obj/effect/portal))
		return 10
	if(istype(A, /obj/machinery) || istype(A, /obj/structure))
		return 12
	return 10

/// Returns corridor/navigation collision AABB list(x1, y1, x2, y2) for atom A, or null.
/// Keeps living mobs clamped to [3..14] half-extent without M.f vertical shift so resized mobs never softlock in 32px corridors.
/proc/dmrun_nav_box(atom/A, cx_override = null, cy_override = null)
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
	var/half = dmrun_base_half(A)
	if(isliving(A))
		var/matrix/LM = A.transform
		if(dmrun_transform_is_non_identity(LM))
			// Scale mob physical collision box without 2.5D vertical height shift M.f and keep <= 28x28px
			// so resized/giant characters feel larger without softlocking in 32px standard corridors/airlocks.
			var/lhw = clamp(abs(LM.a) * half + abs(LM.b) * half, 3, 14)
			var/lhh = clamp(abs(LM.d) * half + abs(LM.e) * half, 3, 14)
			return list(cx - lhw, cy - lhh, cx + lhw, cy + lhh)
		return list(cx - half, cy - half, cx + half, cy + half)
	if(dmrun_has_native_pixel_ops())
		return dmrun_native_atom_transform_box(A, -half, -half, half, half, 0, 256, cx, cy)
	var/matrix/XM = A.transform
	if(dmrun_transform_is_non_identity(XM))
		return dmrun_transform_aabb(cx, cy, -half, -half, half, half, XM, 256)
	return list(cx - half, cy - half, cx + half, cy + half)

/// Returns list(x1, y1, x2, y2) world-pixel navigation AABB for atom A (backwards-compatible alias for dmrun_nav_box).
/proc/dmrun_pixel_box(atom/A, cx_override = null, cy_override = null)
	return dmrun_nav_box(A, cx_override, cy_override)

/// Returns full unclamped (up to 512px half-extent) transform + pixel_x/y/w/z visual body AABB list(x1, y1, x2, y2) for atom A.
/proc/dmrun_visual_box(atom/A, cx_override = null, cy_override = null)
	if(!A)
		return null
	var/cx = isnum(cx_override) ? cx_override : dmrun_pixel_x(A)
	var/cy = isnum(cy_override) ? cy_override : dmrun_pixel_y(A)
	if(isnull(cx) || isnull(cy))
		return null
	if(isturf(A))
		return list(cx - 16, cy - 16, cx + 16, cy + 16)
	if(ismovable(A) && dmrun_is_directional_border(A))
		return dmrun_nav_box(A, cx, cy)
	var/use_native = dmrun_has_native_pixel_ops()
	if(ishuman(A))
		if(use_native)
			return dmrun_native_atom_transform_box(A, -7, -14, 7, 12, 1, 512, cx, cy)
		var/hpx = A.pixel_x + A.pixel_w
		var/hpy = A.pixel_y + A.pixel_z
		var/matrix/HM = A.transform
		return dmrun_transform_aabb(cx + hpx, cy + hpy, -7, -14, 7, 12, istype(HM) ? HM : null, 512)
	if(ismovable(A))
		var/atom/movable/AM = A
		if(AM.bound_width > ICON_SIZE_X || AM.bound_height > ICON_SIZE_Y)
			var/lx1 = -16 + AM.bound_x
			var/ly1 = -16 + AM.bound_y
			var/lx2 = lx1 + AM.bound_width
			var/ly2 = ly1 + AM.bound_height
			if(use_native)
				return dmrun_native_atom_transform_box(A, lx1, ly1, lx2, ly2, 0, 512, cx, cy)
			var/matrix/BM = A.transform
			return dmrun_transform_aabb(cx, cy, lx1, ly1, lx2, ly2, istype(BM) ? BM : null, 512)
	if(A.icon && A.icon_state)
		var/list/abox = dmrun_icon_alpha_box(A.icon, A.icon_state, A.dir)
		if(abox)
			var/hw = abox[5] * 0.5
			var/hh = abox[6] * 0.5
			var/alx1 = (abox[1] - 1) - hw
			var/aly1 = (abox[2] - 1) - hh
			var/alx2 = abox[3] - hw
			var/aly2 = abox[4] - hh
			var/pivot_cx = cx + hw - 16
			var/pivot_cy = cy + hh - 16
			if(use_native)
				return dmrun_native_atom_transform_box(A, alx1, aly1, alx2, aly2, 1, 512, pivot_cx, pivot_cy)
			var/apx = A.pixel_x + A.pixel_w
			var/apy = A.pixel_y + A.pixel_z
			var/matrix/IM = A.transform
			return dmrun_transform_aabb(pivot_cx + apx, pivot_cy + apy, alx1, aly1, alx2, aly2, istype(IM) ? IM : null, 512)
	var/half = dmrun_base_half(A)
	var/inc_px = (istype(A, /obj/vehicle/sealed/car/speedwagon) || istype(A, /obj/energy_ball)) ? 0 : 1
	if(use_native)
		return dmrun_native_atom_transform_box(A, -half, -half, half, half, inc_px, 512, cx, cy)
	var/px = inc_px ? (A.pixel_x + A.pixel_w) : 0
	var/py = inc_px ? (A.pixel_y + A.pixel_z) : 0
	var/matrix/FM = A.transform
	return dmrun_transform_aabb(cx + px, cy + py, -half, -half, half, half, istype(FM) ? FM : null, 512)

/// Alias for dmrun_visual_box (full transformed visual body AABB for combat, AoE, and interactions).
/proc/dmrun_body_box(atom/A, cx_override = null, cy_override = null)
	return dmrun_visual_box(A, cx_override, cy_override)

/// Returns transformed sole/foot AABB list(x1, y1, x2, y2) for micro/macro trampling and floor sole contact.
/proc/dmrun_foot_box(mob/living/mover, cx_override = null, cy_override = null)
	if(!mover)
		return null
	var/cx = isnum(cx_override) ? cx_override : dmrun_pixel_x(mover)
	var/cy = isnum(cy_override) ? cy_override : dmrun_pixel_y(mover)
	if(isnull(cx) || isnull(cy))
		return null
	var/use_native = dmrun_has_native_pixel_ops()
	if(ishuman(mover))
		if(use_native)
			return dmrun_native_atom_transform_box(mover, -7, -14, 7, -6, 1, 512, cx, cy)
		var/hpx = mover.pixel_x + mover.pixel_w
		var/hpy = mover.pixel_y + mover.pixel_z
		var/matrix/HM = mover.transform
		return dmrun_transform_aabb(cx + hpx, cy + hpy, -7, -14, 7, -6, istype(HM) ? HM : null, 512)
	var/lx1
	var/ly1
	var/lx2
	var/ly2
	var/pivot_cx = cx
	var/pivot_cy = cy
	if(mover.icon && mover.icon_state)
		var/list/abox = dmrun_icon_alpha_box(mover.icon, mover.icon_state, mover.dir)
		if(abox)
			var/hw = abox[5] * 0.5
			var/hh = abox[6] * 0.5
			lx1 = (abox[1] - 1) - hw
			ly1 = (abox[2] - 1) - hh
			lx2 = abox[3] - hw
			ly2 = (ly1 + (abox[4] - hh)) * 0.5
			pivot_cx = cx + hw - 16
			pivot_cy = cy + hh - 16
	if(isnull(lx1))
		var/half = dmrun_base_half(mover)
		lx1 = -half
		ly1 = -half
		lx2 = half
		ly2 = 0
	if(use_native)
		return dmrun_native_atom_transform_box(mover, lx1, ly1, lx2, ly2, 1, 512, pivot_cx, pivot_cy)
	var/px = mover.pixel_x + mover.pixel_w
	var/py = mover.pixel_y + mover.pixel_z
	var/matrix/FM = mover.transform
	return dmrun_transform_aabb(pivot_cx + px, pivot_cy + py, lx1, ly1, lx2, ly2, istype(FM) ? FM : null, 512)

/// Returns user's melee/interaction reach in pixels, scaled by living mob size (clamped to [28, 112]).
/proc/dmrun_reach_px(atom/user)
	if(!isliving(user))
		return DMRUN_MELEE_REACH_PX
	var/mob/living/L = user
	var/size = ishuman(L) ? L.current_size : (L.current_size != RESIZE_DEFAULT_SIZE ? L.current_size : get_size(L))
	if(!isnum(size) || size <= 0)
		return DMRUN_MELEE_REACH_PX
	return clamp(round(DMRUN_MELEE_REACH_PX * clamp(size, 0.5, 2.5), 1), 28, 112)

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
	var/list/single = dmrun_nav_box(A, cx_override, cy_override)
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

/// Liang-Barsky 2D segment-vs-AABB intersection for t in [0, 1].
/// Returns list(t, hx, hy, nx, ny) on hit (with unit outward face normal), or null on miss.
/proc/dmrun_ray_aabb_hit_normal(x0, y0, x1, y1, x_min, y_min, x_max, y_max)
	var/dx = x1 - x0
	var/dy = y1 - y0
	if(!dx && !dy)
		if(x0 >= x_min && x0 <= x_max && y0 >= y_min && y0 <= y_max)
			var/dl = x0 - x_min
			var/dr = x_max - x0
			var/db = y0 - y_min
			var/dt = y_max - y0
			var/m = min(dl, dr, db, dt)
			if(m == dl)
				return list(0, x0, y0, -1, 0)
			if(m == dr)
				return list(0, x0, y0, 1, 0)
			if(m == db)
				return list(0, x0, y0, 0, -1)
			return list(0, x0, y0, 0, 1)
		return null
	var/t_min = 0
	var/t_max = 1
	var/nx = 0
	var/ny = 0
	if(!dx)
		if(x0 < x_min || x0 > x_max)
			return null
	else
		var/inv_dx = 1 / dx
		var/tx1 = (x_min - x0) * inv_dx
		var/tx2 = (x_max - x0) * inv_dx
		var/x_enter_n = -1
		if(tx1 > tx2)
			var/tmp_x = tx1
			tx1 = tx2
			tx2 = tmp_x
			x_enter_n = 1
		if(tx1 > t_min)
			t_min = tx1
			nx = x_enter_n
			ny = 0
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
		var/y_enter_n = -1
		if(ty1 > ty2)
			var/tmp_y = ty1
			ty1 = ty2
			ty2 = tmp_y
			y_enter_n = 1
		if(ty1 > t_min)
			t_min = ty1
			nx = 0
			ny = y_enter_n
		if(ty2 < t_max)
			t_max = ty2
		if(t_min > t_max)
			return null
	if(!nx && !ny)
		if(abs(dx) >= abs(dy))
			nx = dx > 0 ? -1 : 1
		else
			ny = dy > 0 ? -1 : 1
	return list(t_min, x0 + dx * t_min, y0 + dy * t_min, nx, ny)

/// Liang-Barsky 2D segment-vs-AABB intersection for t in [0, 1]. Returns list(t, hx, hy) on hit, or null on miss.
/proc/dmrun_ray_aabb_hit(x0, y0, x1, y1, x_min, y_min, x_max, y_max)
	var/list/hit = dmrun_ray_aabb_hit_normal(x0, y0, x1, y1, x_min, y_min, x_max, y_max)
	return hit ? list(hit[1], hit[2], hit[3]) : null

/// Tests segment (x0, y0) -> (x1, y1) against target with exact face normal; returns list(t, hx, hy, nx, ny) or null.
/// Delegates to Rust sprite-alpha raycast when v2 natives are available (and runs a pure-DM inverse-matrix alpha march on oversized sprites).
/proc/dmrun_ray_hits_atom_normal(x0, y0, x1, y1, atom/target, pad = 2, use_visual = TRUE)
	if(!target)
		return null
	var/is_border = dmrun_is_directional_border(target)
	if(use_visual && !is_border && !isturf(target))
		if(dmrun_has_native_pixel_ops() && !ishuman(target) && target.icon && target.icon_state)
			return dmrun_native_sprite_ray_hit(target, x0, y0, x1, y1, pad, dmrun_base_half(target))
		var/list/vbox = dmrun_visual_box(target)
		if(!vbox)
			return null
		var/vx1 = vbox[1] - pad
		var/vy1 = vbox[2] - pad
		var/vx2 = vbox[3] + pad
		var/vy2 = vbox[4] + pad
		var/list/hit = dmrun_ray_aabb_hit_normal(x0, y0, x1, y1, vx1, vy1, vx2, vy2)
		if(!hit)
			return null
		// Pure-DM sprite-pixel march for oversized transformed sprites so rays miss transparent corners.
		if(!ishuman(target) && target.icon && target.icon_state && dmrun_is_oversized_transform(target) && icon_exists(target.icon, target.icon_state))
			var/icon/I = dmrun_get_cached_icon(target.icon)
			var/matrix/M = target.transform
			if(I && istype(M))
				var/iw = I.Width()
				var/ih = I.Height()
				var/det = M.a * M.e - M.b * M.d
				if(iw > 0 && ih > 0 && abs(det) >= 0.0001)
					var/hw = iw * 0.5
					var/hh = ih * 0.5
					var/tx = dmrun_pixel_x(target)
					var/ty = dmrun_pixel_y(target)
					if(isnum(tx) && isnum(ty))
						var/pivot_x = tx - 16 + hw + target.pixel_x + target.pixel_w
						var/pivot_y = ty - 16 + hh + target.pixel_y + target.pixel_z
						var/inv_det = 1 / det
						var/check_dir = dmrun_get_icon_dir(target.icon, target.icon_state, target.dir)
						var/dx = x1 - x0
						var/dy = y1 - y0
						var/t_enter = hit[1]
						var/t_exit = 1
						if(dx)
							var/ex1 = (vx1 - x0) / dx
							var/ex2 = (vx2 - x0) / dx
							t_exit = min(t_exit, max(ex1, ex2))
						if(dy)
							var/ey1 = (vy1 - y0) / dy
							var/ey2 = (vy2 - y0) / dy
							t_exit = min(t_exit, max(ey1, ey2))
						if(t_exit < t_enter)
							t_exit = t_enter
						var/seg_len = sqrt(dx * dx + dy * dy)
						var/sub_len = (t_exit - t_enter) * seg_len
						var/steps = sub_len > 0 ? clamp(ceil(sub_len / max(2, pad)), 1, 48) : 0
						var/found_t = null
						var/found_x = 0
						var/found_y = 0
						for(var/s = 0; s <= steps; s++)
							var/t = steps > 0 ? (t_enter + (t_exit - t_enter) * (s / steps)) : t_enter
							var/wx = x0 + dx * t
							var/wy = y0 + dy * t
							var/ux = wx - pivot_x - M.c
							var/uy = wy - pivot_y - M.f
							var/sx = (M.e * ux - M.b * uy) * inv_det + hw
							var/sy = (M.a * uy - M.d * ux) * inv_det + hh
							var/opaque = FALSE
							if(sx >= 0 && sx < iw && sy >= 0 && sy < ih)
								if(I.GetPixel(clamp(floor(sx) + 1, 1, iw), clamp(floor(sy) + 1, 1, ih), target.icon_state, check_dir))
									opaque = TRUE
							if(!opaque && pad > 0)
								for(var/list/off as anything in list(list(pad, 0), list(-pad, 0), list(0, pad), list(0, -pad)))
									var/pux = ux + off[1]
									var/puy = uy + off[2]
									var/psx = (M.e * pux - M.b * puy) * inv_det + hw
									var/psy = (M.a * puy - M.d * pux) * inv_det + hh
									if(psx >= 0 && psx < iw && psy >= 0 && psy < ih)
										if(I.GetPixel(clamp(floor(psx) + 1, 1, iw), clamp(floor(psy) + 1, 1, ih), target.icon_state, check_dir))
											opaque = TRUE
											break
							if(opaque)
								found_t = t
								found_x = wx
								found_y = wy
								break
						if(isnull(found_t))
							return null
						return list(found_t, found_x, found_y, hit[4], hit[5])
		return hit
	var/list/target_boxes = dmrun_pixel_boxes(target)
	if(!target_boxes)
		return null
	var/list/best_hit
	for(var/list/tbox as anything in target_boxes)
		var/list/bhit = dmrun_ray_aabb_hit_normal(x0, y0, x1, y1, tbox[1] - pad, tbox[2] - pad, tbox[3] + pad, tbox[4] + pad)
		if(bhit && (!best_hit || bhit[1] < best_hit[1]))
			best_hit = bhit
	return best_hit

/// Tests segment (x0, y0) -> (x1, y1) against target's pixel box(es) expanded by pad px; returns earliest list(t, hx, hy) or null.
/proc/dmrun_ray_hits_atom(x0, y0, x1, y1, atom/target, pad = 2)
	var/list/hit = dmrun_ray_hits_atom_normal(x0, y0, x1, y1, target, pad, TRUE)
	return hit ? list(hit[1], hit[2], hit[3]) : null

/// Fast 2D pixel DDA raycast from (x0, y0) to (x1, y1) on z-level z.
/// Checks dense turfs, 4px ON_BORDER_1 slabs, and dense /obj obstacles (respecting pass_flags).
/proc/dmrun_pixel_ray_clear(x0, y0, x1, y1, z, atom/target = null, atom/movable/mover = null, pass_flags = NONE)
	if(isnull(x0) || isnull(y0) || isnull(x1) || isnull(y1) || !z || z < 1 || z > world.maxz)
		return FALSE
	var/turf/target_turf = target ? get_turf(target) : null
	var/turf/mover_turf = mover ? get_turf(mover) : null
	var/target_wall_mounted = target && (abs(target.pixel_x) > 16 || abs(target.pixel_y) > 16)
	var/mover_phasing = mover && (mover.movement_type & PHASING)
	var/dx = x1 - x0
	var/dy = y1 - y0
	var/cur_x = clamp(floor((x0 + 16) / ICON_SIZE_X) + 1, 1, world.maxx)
	var/cur_y = clamp(floor((y0 + 16) / ICON_SIZE_Y) + 1, 1, world.maxy)
	var/end_x = clamp(floor((x1 + 16) / ICON_SIZE_X) + 1, 1, world.maxx)
	var/end_y = clamp(floor((y1 + 16) / ICON_SIZE_Y) + 1, 1, world.maxy)
	var/step_x_dir = dx > 0 ? 1 : (dx < 0 ? -1 : 0)
	var/step_y_dir = dy > 0 ? 1 : (dy < 0 ? -1 : 0)
	var/t_delta_x = dx ? abs(ICON_SIZE_X / dx) : INFINITY
	var/t_delta_y = dy ? abs(ICON_SIZE_Y / dy) : INFINITY
	var/t_max_x = dx > 0 ? ((cur_x * ICON_SIZE_X - 16 - x0) / dx) : (dx < 0 ? (((cur_x - 1) * ICON_SIZE_X - 16 - x0) / dx) : INFINITY)
	var/t_max_y = dy > 0 ? ((cur_y * ICON_SIZE_Y - 16 - y0) / dy) : (dy < 0 ? (((cur_y - 1) * ICON_SIZE_Y - 16 - y0) / dy) : INFINITY)
	var/max_steps = min(64, abs(end_x - cur_x) + abs(end_y - cur_y) + 2)

	for(var/iter = 0; iter < max_steps; iter++)
		var/turf/T = locate(cur_x, cur_y, z)
		if(!T)
			return FALSE
		var/at_end = (cur_x == end_x && cur_y == end_y)
		if(!mover_phasing)
			if(T.density && T != target && T != target_turf && T != mover_turf && !(at_end && target_wall_mounted))
				return FALSE
			var/is_endpoint_turf = (T == mover_turf || T == target_turf)
			for(var/obj/O in T.contents)
				if(O == target || O == mover || !O.density)
					continue
				if(pass_flags && (O.pass_flags_self & pass_flags))
					continue
				var/is_border = dmrun_is_directional_border(O)
				var/list/oboxes = dmrun_pixel_boxes(O)
				if(!oboxes)
					continue
				for(var/list/obox as anything in oboxes)
					if(!is_border && is_endpoint_turf)
						if(T == mover_turf && x0 >= obox[1] && x0 <= obox[3] && y0 >= obox[2] && y0 <= obox[4])
							continue
						if(T == target_turf && x1 >= obox[1] && x1 <= obox[3] && y1 >= obox[2] && y1 <= obox[4])
							continue
					if(dmrun_ray_aabb_hit_normal(x0, y0, x1, y1, obox[1], obox[2], obox[3], obox[4]))
						return FALSE
		if(at_end)
			break
		if(abs(t_max_x - t_max_y) < 0.0001 && t_max_x <= 1)
			// Diagonal corner seam: block if both flanking corner turfs are solid walls.
			if(!mover_phasing && step_x_dir && step_y_dir)
				var/turf/CX = locate(clamp(cur_x + step_x_dir, 1, world.maxx), cur_y, z)
				var/turf/CY = locate(cur_x, clamp(cur_y + step_y_dir, 1, world.maxy), z)
				if(CX?.density && CY?.density && CX != target && CY != target && CX != target_turf && CY != target_turf)
					return FALSE
			cur_x += step_x_dir
			cur_y += step_y_dir
			t_max_x += t_delta_x
			t_max_y += t_delta_y
		else if(t_max_x < t_max_y)
			if(t_max_x > 1)
				break
			cur_x += step_x_dir
			t_max_x += t_delta_x
		else
			if(t_max_y > 1)
				break
			cur_y += step_y_dir
			t_max_y += t_delta_y
		if(cur_x < 1 || cur_x > world.maxx || cur_y < 1 || cur_y > world.maxy)
			return FALSE
	return TRUE

/// Returns list of /mob/living within circular radius_px and <= half_arc_deg of aim_angle (BYOND degrees: 0=N, 90=E).
/proc/dmrun_find_arc_targets(atom/origin, aim_angle, radius_px, half_arc_deg = 180, check_los = TRUE)
	var/list/results = list()
	if(!origin || radius_px <= 0)
		return results
	var/turf/T0 = get_turf(origin)
	if(!T0)
		return results
	var/ox = dmrun_pixel_x(origin)
	var/oy = dmrun_pixel_y(origin)
	if(isnull(ox) || isnull(oy))
		return results
	var/tile_rad = clamp(ceil((radius_px + ICON_SIZE_ALL) / ICON_SIZE_ALL), 1, 12)
	var/list/seen = list()
	var/list/scan_turfs = block(
		max(1, T0.x - tile_rad), max(1, T0.y - tile_rad), T0.z,
		min(world.maxx, T0.x + tile_rad), min(world.maxy, T0.y + tile_rad), T0.z,
	)
	var/list/candidates = list()
	for(var/turf/T as anything in scan_turfs)
		for(var/mob/living/L in T.contents)
			if(L == origin || QDELETED(L) || seen[L])
				continue
			seen[L] = TRUE
			candidates += L
	var/list/oversized = dmrun_get_oversized_atoms(T0.z)
	for(var/atom/movable/AM as anything in oversized)
		if(!isliving(AM) || AM == origin || QDELETED(AM) || seen[AM])
			continue
		seen[AM] = TRUE
		candidates += AM
	var/atom/movable/origin_mover = ismovable(origin) ? origin : null
	for(var/mob/living/L as anything in candidates)
		if(dmrun_pixel_dist(origin, L) > radius_px)
			continue
		var/tx = dmrun_pixel_x(L)
		var/ty = dmrun_pixel_y(L)
		if(isnull(tx) || isnull(ty))
			continue
		if(half_arc_deg < 180 && (tx != ox || ty != oy))
			var/ang = delta_to_angle(tx - ox, ty - oy)
			if(abs(closer_angle_difference(aim_angle, ang)) > half_arc_deg)
				continue
		if(check_los && !dmrun_pixel_ray_clear(ox, oy, tx, ty, T0.z, L, origin_mover, LETPASSTHROW | LETPASSCLICKS))
			continue
		results += L
	return results

/// Computes a distant target turf along exact pixel vector (vx, vy) and launches a pixel-accurate throw_at.
/proc/dmrun_throw_along_vector(atom/movable/victim, vx, vy, range_tiles = 4, speed = 3, atom/thrower = null, spin = TRUE, diagonals_first = FALSE, datum/callback/callback = null, force = MOVE_FORCE_DEFAULT, gentle = FALSE)
	if(!victim || QDELETED(victim) || (!vx && !vy))
		return FALSE
	var/turf/T0 = get_turf(victim)
	if(!T0)
		return FALSE
	var/vlen = sqrt(vx * vx + vy * vy)
	if(vlen <= 0)
		return FALSE
	var/nx = vx / vlen
	var/ny = vy / vlen
	var/sx = dmrun_pixel_x(victim)
	var/sy = dmrun_pixel_y(victim)
	if(isnull(sx) || isnull(sy))
		return FALSE
	var/max_px = (world.maxx - 1) * ICON_SIZE_X
	var/max_py = (world.maxy - 1) * ICON_SIZE_Y
	var/s = max(range_tiles * ICON_SIZE_ALL, 24 * ICON_SIZE_ALL)
	if(nx > 0.0001)
		s = min(s, (max_px - sx) / nx)
	else if(nx < -0.0001)
		s = min(s, -sx / nx)
	if(ny > 0.0001)
		s = min(s, (max_py - sy) / ny)
	else if(ny < -0.0001)
		s = min(s, -sy / ny)
	if(s < ICON_SIZE_ALL)
		s = ICON_SIZE_ALL
	var/tx = clamp(round((sx + nx * s) / ICON_SIZE_X, 1) + 1, 1, world.maxx)
	var/ty = clamp(round((sy + ny * s) / ICON_SIZE_Y, 1) + 1, 1, world.maxy)
	if(tx == T0.x && ty == T0.y)
		if(abs(nx) >= abs(ny))
			tx = clamp(T0.x + (nx > 0 ? 1 : -1), 1, world.maxx)
		else
			ty = clamp(T0.y + (ny > 0 ? 1 : -1), 1, world.maxy)
	var/turf/target_turf = locate(tx, ty, T0.z)
	if(!target_turf)
		return FALSE
	var/do_quickstart = !(victim.throwing || SSthrowing.state == SS_RUNNING)
	. = victim.throw_at(target_turf, range_tiles, speed, thrower, spin, diagonals_first, callback, force, gentle, quickstart = FALSE)
	if(. && !QDELETED(victim) && victim.throwing)
		if(victim.throwing.dmrun_pixel_active)
			var/target_dist = max(range_tiles * ICON_SIZE_ALL, ICON_SIZE_ALL)
			victim.throwing.dmrun_vx = nx
			victim.throwing.dmrun_vy = ny
			victim.throwing.dmrun_target_dist = target_dist
			victim.throwing.dmrun_target_px = sx + nx * target_dist
			victim.throwing.dmrun_target_py = sy + ny * target_dist
		if(do_quickstart)
			victim.throwing.tick()

/// Computes turf-relative visual click pixel offset list(px, py) from ICON_X/ICON_Y modifiers,
/// accounting for surface step_x/step_y and affine transform. Returns null if ICON_X/ICON_Y are absent.
/proc/dmrun_click_pixel_offset(atom/surface, list/modifiers)
	if(!surface || !modifiers)
		return null
	var/raw_x = text2num(LAZYACCESS(modifiers, ICON_X))
	var/raw_y = text2num(LAZYACCESS(modifiers, ICON_Y))
	if(isnull(raw_x) || isnull(raw_y))
		return null
	var/lx = raw_x - (ICON_SIZE_X * 0.5)
	var/ly = raw_y - (ICON_SIZE_Y * 0.5)
	var/matrix/M = surface.transform
	if(dmrun_transform_is_non_identity(M))
		var/tx = M.a * lx + M.b * ly + M.c
		var/ty = M.d * lx + M.e * ly + M.f
		lx = tx
		ly = ty
	var/px = lx + surface.pixel_x + surface.pixel_w
	var/py = ly + surface.pixel_y + surface.pixel_z
	if(ismovable(surface))
		var/atom/movable/AM = surface
		px += AM.step_x
		py += AM.step_y
	return list(clamp(round(px, 1), -256, 256), clamp(round(py, 1), -256, 256))

/// Centralized guard for ON_BORDER_1 on_exit handlers.
/// Returns TRUE if leaving is executing a pixel-sweep-verified step whose destination box clears border_obj.
/proc/dmrun_border_exit_clear(atom/movable/leaving, atom/border_obj)
	if(!leaving || !border_obj || !leaving.dmrun_pixel_step_verified || !leaving.dmrun_step_destination)
		return FALSE
	var/dest_cx = (leaving.dmrun_step_destination.x - 1) * ICON_SIZE_X + leaving.dmrun_step_x
	var/dest_cy = (leaving.dmrun_step_destination.y - 1) * ICON_SIZE_Y + leaving.dmrun_step_y
	var/list/dest_box = dmrun_nav_box(leaving, dest_cx, dest_cy)
	return !!(dest_box && !dmrun_box_hits_atom(dest_box, border_obj))

/// Scans 3x3 around door_obj.locs and returns movables whose dmrun_pixel_box overlaps dmrun_pixel_boxes(door_obj) adjusted by pad.
/proc/dmrun_atoms_overlapping_door(obj/door_obj, pad = -1)
	var/list/results = list()
	if(!door_obj || QDELETED(door_obj))
		return results
	var/list/door_boxes = dmrun_pixel_boxes(door_obj)
	if(!door_boxes)
		return results
	var/list/turf/seed_turfs = length(door_obj.locs) ? door_obj.locs : list(get_turf(door_obj))
	var/list/seen_turfs = list()
	var/list/seen_movables = list()
	for(var/turf/DT in seed_turfs)
		if(!DT)
			continue
		var/list/scan_turfs = block(
			max(1, DT.x - 1), max(1, DT.y - 1), DT.z,
			min(world.maxx, DT.x + 1), min(world.maxy, DT.y + 1), DT.z,
		)
		for(var/turf/T as anything in scan_turfs)
			if(seen_turfs[T])
				continue
			seen_turfs[T] = TRUE
			for(var/atom/movable/M as anything in T.contents)
				if(M == door_obj || QDELETED(M) || seen_movables[M])
					continue
				seen_movables[M] = TRUE
				var/list/mbox = dmrun_nav_box(M)
				if(!mbox)
					continue
				for(var/list/dbox as anything in door_boxes)
					var/dx1 = dbox[1] - pad
					var/dy1 = dbox[2] - pad
					var/dx2 = dbox[3] + pad
					var/dy2 = dbox[4] + pad
					if(dx1 < dx2 && dy1 < dy2 && dx1 < mbox[3] && dx2 > mbox[1] && dy1 < mbox[4] && dy2 > mbox[2])
						results += M
						break
	return results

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

/// Pixel-aware replacement for IN_GIVEN_RANGE(source, other, given_range).
/proc/dmrun_in_given_range(atom/source, atom/other, given_range)
	if(!source || !other)
		return FALSE
	var/turf/T1 = get_turf(source)
	var/turf/T2 = get_turf(other)
	if(!T1 || !T2 || T1.z != T2.z)
		return FALSE
	if(dmrun_cell_movement_enabled())
		return dmrun_pixel_dist_tiles(source, other) <= given_range + 0.5
	return get_dist(T1, T2) <= given_range

/// Returns mover's visual footprint AABB for floor hazard checks (full transform-aware feet/body box).
/proc/dmrun_mover_hazard_box(atom/movable/mover, cx_override = null, cy_override = null)
	if(!mover)
		return null
	var/cx = isnum(cx_override) ? cx_override : dmrun_pixel_x(mover)
	var/cy = isnum(cy_override) ? cy_override : dmrun_pixel_y(mover)
	if(isnull(cx) || isnull(cy))
		return null
	var/raw_px = mover.pixel_x + mover.pixel_w
	var/raw_py = mover.pixel_y + mover.pixel_z
	var/px = clamp(raw_px, -16, 16)
	var/py = clamp(raw_py, -16, 16)
	var/use_native = dmrun_has_native_pixel_ops() && (px == raw_px && py == raw_py)
	if(ishuman(mover))
		// Standing human sprite spans [-7..+7] x [-14..+8] (feet to shoulders); full transform rotates
		// lying humans automatically and preserves anchored feet when resized via update_transform().
		if(use_native)
			return dmrun_native_atom_transform_box(mover, -7, -14, 7, 8, 1, 512, cx, cy)
		var/matrix/HM = mover.transform
		return dmrun_transform_aabb(cx + px, cy + py, -7, -14, 7, 8, istype(HM) ? HM : null, 512)
	var/half = dmrun_base_half(mover)
	if(use_native)
		return dmrun_native_atom_transform_box(mover, -half, -half, half, half, 1, 512, cx, cy)
	var/matrix/MM = mover.transform
	return dmrun_transform_aabb(cx + px, cy + py, -half, -half, half, half, istype(MM) ? MM : null, 512)

/// Tests whether mover_box overlaps hazard's actual transformed non-transparent sprite pixels
/// (delegating to Rust native sprite overlap when available, else pure-DM GetPixel / radius_px fallback).
/proc/dmrun_box_hits_hazard(list/mover_box, atom/hazard, radius_px = 10)
	if(!mover_box || !hazard)
		return FALSE
	if(dmrun_has_native_pixel_ops() && !isturf(hazard) && !istype(hazard, /obj/structure/tripwire))
		return !!dmrun_native_sprite_box_overlap(hazard, mover_box[1], mover_box[2], mover_box[3], mover_box[4], radius_px)
	var/hx = dmrun_pixel_x(hazard)
	var/hy = dmrun_pixel_y(hazard)
	if(isnull(hx) || isnull(hy))
		return FALSE
	if(isturf(hazard))
		return dmrun_boxes_overlap(mover_box, list(hx - 16, hy - 16, hx + 16, hy + 16))
	var/px = hazard.pixel_x + hazard.pixel_w
	var/py = hazard.pixel_y + hazard.pixel_z
	var/matrix/M = hazard.transform
	if(!istype(M))
		M = null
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
