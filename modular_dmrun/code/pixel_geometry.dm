#ifdef DMRUN
/// Lazy probe state for DMRun v2 Rust native pixel ops: 0 = unprobed, 1 = available, -1 = unavailable (pure-DM fallback).
var/global/dmrun_native_pixel_ops_state = 0
/// Cached integer version from dmrun_pixel_movement_enabled("pixel_ops_version"): 0 = unprobed, -1 = unavailable, >= 1 = version.
var/global/dmrun_native_ops_ver = 0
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
/// Lazily built associative type -> base hazard radius table (cleared on DMRUN_COLLIDER_CACHE_VER change).
var/global/list/dmrun_hazard_radius_tc
/// Lazily built typecache of full-tile barrier/structural blockers (cleared on DMRUN_COLLIDER_CACHE_VER change).
var/global/list/dmrun_fulltile_tc
/// Lazily built associative type -> 2.5D ground-base footprint spec table (cleared on DMRUN_COLLIDER_CACHE_VER change).
var/global/list/dmrun_base_footprint_tc
/// Lazily built typecache of atoms with stateful CanPass/CanAllowThrough overrides (cleared on DMRUN_COLLIDER_CACHE_VER change).
var/global/list/dmrun_dynamic_canpass_tc

#define DMRUN_HAZ_FIRE         (1<<0)
#define DMRUN_HAZ_LAVA         (1<<1)
#define DMRUN_HAZ_CHASM        (1<<2)
#define DMRUN_HAZ_ACID         (1<<3)

/// Version guard for persistent __dmrun_* geometry caches inside dmrun_icon_cache (invalidated automatically on hot-reload).
#define DMRUN_COLLIDER_CACHE_VER      4
/// Fallback guards in case pixel_geometry.dm is parsed without code/__DEFINES/movement.dm.
#ifndef DMRUN_COLLIDER_NONE
#define DMRUN_COLLIDER_NONE           0
#define DMRUN_COLLIDER_FULL_TILE      1
#define DMRUN_COLLIDER_BORDER         2
#define DMRUN_COLLIDER_BASE_FOOTPRINT 3
#define DMRUN_COLLIDER_MOB            4
#define DMRUN_COLLIDER_FLOOR_TRIGGER  5
#endif

#ifndef DMRUN_CH_OPAQUE
#define DMRUN_CH_OPAQUE      (1<<0)
#define DMRUN_CH_IMPASSABLE  (1<<1)
#define DMRUN_CH_MID         (1<<2)
#define DMRUN_CH_HIGH        (1<<3)
#define DMRUN_CH_LOW         (1<<4)
#define DMRUN_CH_GHOST       (1<<5)
#define DMRUN_CH_BULLET      (1<<6)
#define DMRUN_CH_INTERACT    (1<<7)
#define DMRUN_CH_DOOR_PASS   (1<<8)
#define DMRUN_CH_DYNAMIC     (1<<9)
#endif

/// Ensures persistent __dmrun_* collider typecaches inside dmrun_icon_cache match DMRUN_COLLIDER_CACHE_VER.
/proc/dmrun_ensure_collider_cache_version()
	if(!dmrun_icon_cache)
		dmrun_icon_cache = list()
	if(dmrun_icon_cache["__dmrun_collider_ver"] != DMRUN_COLLIDER_CACHE_VER)
		dmrun_icon_cache -= "__dmrun_fulltile_tc"
		dmrun_icon_cache -= "__dmrun_non_colliding_tc"
		dmrun_icon_cache -= "__dmrun_base_footprint_tc"
		dmrun_icon_cache -= "__dmrun_tall_hurt_tc"
		dmrun_icon_cache -= "__dmrun_half_cache"
		dmrun_icon_cache -= "__dmrun_tall_sprite_cache"
		dmrun_icon_cache -= "__dmrun_hazard_radius_tc"
		dmrun_icon_cache -= "__dmrun_hazard_ignore_tc"
		dmrun_icon_cache -= "__dmrun_nat_scale"
		dmrun_icon_cache -= "__dmrun_ov_cache"
		dmrun_icon_cache -= "__dmrun_dynamic_canpass_tc"
		dmrun_icon_cache -= "__dmrun_ghost_static_tc"
		dmrun_icon_cache -= "__dmrun_subpx"
		dmrun_icon_cache -= "__dmrun_generic_hazard_rad_cache"
		dmrun_icon_cache -= "__dmrun_derived_spec_cache"
		dmrun_nondense_blocker_typecache = null
		dmrun_hazard_radius_tc = null
		dmrun_fulltile_tc = null
		dmrun_base_footprint_tc = null
		dmrun_dynamic_canpass_tc = null
		dmrun_icon_cache["__dmrun_collider_ver"] = DMRUN_COLLIDER_CACHE_VER

/// Lazily probes whether the running DMRun server binary exposes v2 native pixel ops.
/proc/dmrun_has_native_pixel_ops()
	if(!dmrun_native_ops_ver)
		var/ver = dmrun_pixel_movement_enabled("pixel_ops_version")
		dmrun_native_ops_ver = (isnum(ver) && ver > 0) ? ver : -1
		dmrun_native_pixel_ops_state = (dmrun_native_ops_ver >= 2) ? 1 : -1
	return dmrun_native_ops_ver >= 2

/// Lazily probes whether the running DMRun server binary exposes v3 native spatial AABB oversized queries.
/proc/dmrun_has_native_pixel_ops_v3()
	if(!dmrun_native_ops_ver)
		dmrun_has_native_pixel_ops()
	return dmrun_native_ops_ver >= 3

/// Lazily probes whether the running DMRun server binary exposes v4 native pixel ops.
/proc/dmrun_has_native_pixel_ops_v4()
	if(!dmrun_native_ops_ver)
		dmrun_has_native_pixel_ops()
	return dmrun_native_ops_ver >= 4

/// Lazily probes whether the running DMRun server binary exposes v5 native analytical geometry ops.
/proc/dmrun_has_native_pixel_ops_v5()
	if(!dmrun_native_ops_ver)
		dmrun_has_native_pixel_ops()
	return dmrun_native_ops_ver >= 5

/// Returns TRUE iff circle (cx, cy, r) strictly overlaps AABB [x1, y1, x2, y2].
/proc/dmrun_circle_overlaps_aabb(cx, cy, r, x1, y1, x2, y2)
	if(r <= 0)
		return FALSE
	var/qx = (cx < x1) ? x1 : ((cx > x2) ? x2 : cx)
	var/qy = (cy < y1) ? y1 : ((cy > y2) ? y2 : cy)
	var/ddx = cx - qx
	var/ddy = cy - qy
	return (ddx * ddx + ddy * ddy) < (r * r - 0.0001)

/// Analytical swept circle-vs-AABB intersection (Minkowski sum of 4 face slabs + 4 corner circles).
/// ghost_mask uses BYOND cardinal bits (NORTH=1, SOUTH=2, EAST=4, WEST=8) to suppress internal seams between adjacent tiles.
/// Returns null on miss or when escaping initial overlap, else list(toi, nx, ny, hit_kind) where hit_kind: 0=face, 1=corner, 2=initial overlap.
/proc/dmrun_sweep_circle_aabb(cx, cy, dx, dy, radius, x1, y1, x2, y2, ghost_mask = 0)
	if(dmrun_has_native_pixel_ops_v5())
		return dmrun_native_sweep_circle_aabb(cx, cy, dx, dy, radius, x1, y1, x2, y2, ghost_mask)
	if(radius <= 0)
		return null
	if(x1 > x2)
		var/tmp_x = x1
		x1 = x2
		x2 = tmp_x
	if(y1 > y2)
		var/tmp_y = y1
		y1 = y2
		y2 = tmp_y
	var/qx = (cx < x1) ? x1 : ((cx > x2) ? x2 : cx)
	var/qy = (cy < y1) ? y1 : ((cy > y2) ? y2 : cy)
	var/ox = cx - qx
	var/oy = cy - qy
	var/d2 = ox * ox + oy * oy
	var/r2 = radius * radius
	// Case 1: Initial overlap at t = 0
	if(d2 < r2 - 0.0001)
		var/nx = 0
		var/ny = 0
		if(d2 > 0.000001)
			var/d = sqrt(d2)
			nx = ox / d
			ny = oy / d
			if(ghost_mask)
				if(ox < 0 && (ghost_mask & WEST))
					nx = 0
				else if(ox > 0 && (ghost_mask & EAST))
					nx = 0
				if(oy < 0 && (ghost_mask & SOUTH))
					ny = 0
				else if(oy > 0 && (ghost_mask & NORTH))
					ny = 0
				var/nlen = sqrt(nx * nx + ny * ny)
				if(nlen <= 0.0001)
					return null
				nx /= nlen
				ny /= nlen
		else
			// Center lies strictly inside core AABB [x1, y1, x2, y2]: pick nearest non-ghosted face normal.
			var/dl = cx - x1
			var/dr = x2 - cx
			var/db = cy - y1
			var/dt = y2 - cy
			var/best_d = INFINITY
			if(!(ghost_mask & WEST) && dl < best_d)
				best_d = dl
				nx = -1
				ny = 0
			if(!(ghost_mask & EAST) && dr < best_d)
				best_d = dr
				nx = 1
				ny = 0
			if(!(ghost_mask & SOUTH) && db < best_d)
				best_d = db
				nx = 0
				ny = -1
			if(!(ghost_mask & NORTH) && dt < best_d)
				best_d = dt
				nx = 0
				ny = 1
			if(best_d >= INFINITY)
				var/m = min(dl, dr, db, dt)
				if(m == dl)
					nx = -1
					ny = 0
				else if(m == dr)
					nx = 1
					ny = 0
				else if(m == db)
					nx = 0
					ny = -1
				else
					nx = 0
					ny = 1
		if(dx * nx + dy * ny > 0.0001)
			return null
		return list(0, nx, ny, 2)
	// Case 2: Sweeping ray against Minkowski rounded-box boundary
	var/a = dx * dx + dy * dy
	if(a <= 0.00000001)
		return null
	var/best_t = 2
	var/best_nx = 0
	var/best_ny = 0
	var/best_kind = -1
	// 4 Face slabs
	if(!(ghost_mask & WEST) && dx > 0.000001)
		var/tw = (x1 - radius - cx) / dx
		if(tw < 0 && cx <= x1 - radius + 0.001)
			tw = 0
		if(tw >= 0 && tw <= 1 && tw < best_t)
			var/hy = cy + dy * tw
			if(hy >= y1 && hy <= y2)
				best_t = tw
				best_nx = -1
				best_ny = 0
				best_kind = 0
	if(!(ghost_mask & EAST) && dx < -0.000001)
		var/te = (x2 + radius - cx) / dx
		if(te < 0 && cx >= x2 + radius - 0.001)
			te = 0
		if(te >= 0 && te <= 1 && te < best_t)
			var/hy = cy + dy * te
			if(hy >= y1 && hy <= y2)
				best_t = te
				best_nx = 1
				best_ny = 0
				best_kind = 0
	if(!(ghost_mask & SOUTH) && dy > 0.000001)
		var/ts = (y1 - radius - cy) / dy
		if(ts < 0 && cy <= y1 - radius + 0.001)
			ts = 0
		if(ts >= 0 && ts <= 1 && ts < best_t)
			var/hx = cx + dx * ts
			if(hx >= x1 && hx <= x2)
				best_t = ts
				best_nx = 0
				best_ny = -1
				best_kind = 0
	if(!(ghost_mask & NORTH) && dy < -0.000001)
		var/tn = (y2 + radius - cy) / dy
		if(tn < 0 && cy >= y2 + radius - 0.001)
			tn = 0
		if(tn >= 0 && tn <= 1 && tn < best_t)
			var/hx = cx + dx * tn
			if(hx >= x1 && hx <= x2)
				best_t = tn
				best_nx = 0
				best_ny = 1
				best_kind = 0
	// 4 Corner quarter-circles (ci: 1=SW, 2=SE, 3=NW, 4=NE)
	for(var/ci = 1 to 4)
		var/sx = (ci & 1) ? -1 : 1
		var/sy = (ci <= 2) ? -1 : 1
		var/gx = (sx < 0) ? (ghost_mask & WEST) : (ghost_mask & EAST)
		var/gy = (sy < 0) ? (ghost_mask & SOUTH) : (ghost_mask & NORTH)
		if(gx && gy)
			continue
		var/kx = (sx < 0) ? x1 : x2
		var/ky = (sy < 0) ? y1 : y2
		var/fx = cx - kx
		var/fy = cy - ky
		var/b_half = fx * dx + fy * dy
		if(b_half >= 0)
			continue
		var/c = fx * fx + fy * fy - r2
		var/disc = b_half * b_half - a * c
		if(disc < 0)
			continue
		var/tc = (-b_half - sqrt(disc)) / a
		if(tc < 0)
			if(c <= 0.001)
				tc = 0
			else
				continue
		if(tc > 1 || (best_kind == 0 ? (tc >= best_t - 0.00001) : (tc >= best_t)))
			continue
		var/rx = cx + dx * tc - kx
		var/ry = cy + dy * tc - ky
		if(rx * sx < -0.0001 || ry * sy < -0.0001)
			continue
		var/cnx
		var/cny
		if(gx)
			cnx = 0
			cny = sy
		else if(gy)
			cnx = sx
			cny = 0
		else
			var/rlen = sqrt(rx * rx + ry * ry)
			if(rlen <= 0.000001)
				cnx = sx * 0.70710678
				cny = sy * 0.70710678
			else
				cnx = rx / rlen
				cny = ry / rlen
		if(dx * cnx + dy * cny >= -0.0001)
			continue
		best_t = tc
		best_nx = cnx
		best_ny = cny
		best_kind = 1
	if(best_kind < 0)
		return null
	return list(best_t, best_nx, best_ny, best_kind)

/// Analytical swept circle-vs-circle intersection of combined radius (r1 + r2).
/// Returns null on miss or when escaping initial overlap, else list(toi, nx, ny, hit_kind) where hit_kind: 1=circle hit, 2=initial overlap.
/proc/dmrun_sweep_circle_circle(cx, cy, dx, dy, r1, ox, oy, r2)
	if(dmrun_has_native_pixel_ops_v5())
		return dmrun_native_sweep_circle_circle(cx, cy, dx, dy, r1, ox, oy, r2)
	if(r1 < 0 || r2 < 0)
		return null
	var/r = r1 + r2
	if(r <= 0)
		return null
	var/fx = cx - ox
	var/fy = cy - oy
	var/dist_sq = fx * fx + fy * fy
	var/r_sq = r * r
	if(dist_sq < r_sq - 0.0001)
		if(dist_sq <= 0.000001)
			if(dx || dy)
				return null
			return list(0, 1, 0, 2)
		var/d = sqrt(dist_sq)
		var/nx = fx / d
		var/ny = fy / d
		if(dx * nx + dy * ny > 0.0001)
			return null
		return list(0, nx, ny, 2)
	var/a = dx * dx + dy * dy
	if(a <= 0.00000001)
		return null
	var/b_half = fx * dx + fy * dy
	if(b_half >= 0)
		return null
	var/c = dist_sq - r_sq
	var/disc = b_half * b_half - a * c
	if(disc < 0)
		return null
	var/t = (-b_half - sqrt(disc)) / a
	if(t < 0)
		if(c <= 0.001)
			t = 0
		else
			return null
	if(t > 1)
		return null
	var/hx = cx + dx * t - ox
	var/hy = cy + dy * t - oy
	var/hlen = sqrt(hx * hx + hy * hy)
	if(hlen <= 0.000001)
		return null
	var/nx = hx / hlen
	var/ny = hy / hlen
	if(dx * nx + dy * ny >= -0.0001)
		return null
	return list(t, nx, ny, 1)

/// Returns TRUE only when AM can physically extend beyond its own 1x1 turf.
/// Filters out standard 1-tile 32x48 sprites (railings, closets, crates, fancy tables, 32x48 mobs, etc.) with identity transform.
/proc/dmrun_is_truly_oversized(atom/movable/AM)
	if(!AM || QDELETED(AM))
		return FALSE
	if(AM.bound_width > ICON_SIZE_X || AM.bound_height > ICON_SIZE_Y)
		return TRUE
	if(dmrun_is_oversized_transform(AM))
		return TRUE
	if(istype(AM, /obj/vehicle/sealed/car/speedwagon) || istype(AM, /obj/energy_ball))
		return TRUE
	if(isliving(AM) && !ishuman(AM) && AM.icon && AM.icon_state)
		var/list/abox = dmrun_icon_alpha_box(AM.icon, AM.icon_state, AM.dir)
		if(abox && (abox[5] > ICON_SIZE_X || abox[6] >= ICON_SIZE_Y * 2))
			return TRUE
	return FALSE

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
	if(!A)
		return null
	if(isturf(A))
		return (A.x - 1) * ICON_SIZE_X
	var/turf/T = A.loc
	if(isturf(T) && ismovable(A))
		var/atom/movable/M = A
		return (T.x - 1) * ICON_SIZE_X + M.step_x
	T = get_turf(A)
	if(!T)
		return null
	var/atom/carrier = dmrun_pixel_carrier(A)
	if(ismovable(carrier))
		var/atom/movable/MC = carrier
		return (T.x - 1) * ICON_SIZE_X + MC.step_x
	return (T.x - 1) * ICON_SIZE_X

/// Absolute pixel Y coordinate of an atom's tile-center origin plus its carrier's step_y offset.
/proc/dmrun_pixel_y(atom/A)
	if(!A)
		return null
	if(isturf(A))
		return (A.y - 1) * ICON_SIZE_Y
	var/turf/T = A.loc
	if(isturf(T) && ismovable(A))
		var/atom/movable/M = A
		return (T.y - 1) * ICON_SIZE_Y + M.step_y
	T = get_turf(A)
	if(!T)
		return null
	var/atom/carrier = dmrun_pixel_carrier(A)
	if(ismovable(carrier))
		var/atom/movable/MC = carrier
		return (T.y - 1) * ICON_SIZE_Y + MC.step_y
	return (T.y - 1) * ICON_SIZE_Y

/// Signed pixel X delta from atom A to atom B (0 if either has no turf or z-levels differ).
/proc/dmrun_pixel_dx(atom/A, atom/B)
	if(!A || !B)
		return 0
	var/turf/TA
	var/sa_x = 0
	if(isturf(A))
		TA = A
	else if(isturf(A.loc) && ismovable(A))
		TA = A.loc
		var/atom/movable/MA_fast = A
		sa_x = MA_fast.step_x
	else
		TA = get_turf(A)
		if(!TA)
			return 0
		var/atom/CA = dmrun_pixel_carrier(A)
		if(ismovable(CA))
			var/atom/movable/MA = CA
			sa_x = MA.step_x
	var/turf/TB
	var/sb_x = 0
	if(isturf(B))
		TB = B
	else if(isturf(B.loc) && ismovable(B))
		TB = B.loc
		var/atom/movable/MB_fast = B
		sb_x = MB_fast.step_x
	else
		TB = get_turf(B)
		if(!TB)
			return 0
		var/atom/CB = dmrun_pixel_carrier(B)
		if(ismovable(CB))
			var/atom/movable/MB = CB
			sb_x = MB.step_x
	if(TA.z != TB.z)
		return 0
	return (TB.x - TA.x) * ICON_SIZE_X + sb_x - sa_x

/// Signed pixel Y delta from atom A to atom B (0 if either has no turf or z-levels differ).
/proc/dmrun_pixel_dy(atom/A, atom/B)
	if(!A || !B)
		return 0
	var/turf/TA
	var/sa_y = 0
	if(isturf(A))
		TA = A
	else if(isturf(A.loc) && ismovable(A))
		TA = A.loc
		var/atom/movable/MA_fast = A
		sa_y = MA_fast.step_y
	else
		TA = get_turf(A)
		if(!TA)
			return 0
		var/atom/CA = dmrun_pixel_carrier(A)
		if(ismovable(CA))
			var/atom/movable/MA = CA
			sa_y = MA.step_y
	var/turf/TB
	var/sb_y = 0
	if(isturf(B))
		TB = B
	else if(isturf(B.loc) && ismovable(B))
		TB = B.loc
		var/atom/movable/MB_fast = B
		sb_y = MB_fast.step_y
	else
		TB = get_turf(B)
		if(!TB)
			return 0
		var/atom/CB = dmrun_pixel_carrier(B)
		if(ismovable(CB))
			var/atom/movable/MB = CB
			sb_y = MB.step_y
	if(TA.z != TB.z)
		return 0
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
	var/a_wall = !isturf(A) && (abs(A.pixel_x) >= 20 || abs(A.pixel_y) >= 20)
	var/b_wall = !isturf(B) && (abs(B.pixel_x) >= 20 || abs(B.pixel_y) >= 20)
	var/a_over = (!isturf(CA) && dmrun_is_oversized_transform(CA))
	var/b_over = (!isturf(CB) && dmrun_is_oversized_transform(CB))
	var/visual_dist = null
	if(a_wall || b_wall || a_over || b_over)
		var/atom/VA = a_wall ? A : (CA || A)
		var/atom/VB = b_wall ? B : (CB || B)
		var/list/box_a = dmrun_visual_box(VA)
		var/list/box_b = dmrun_visual_box(VB)
		if(box_a && box_b)
			var/vdx = (box_b[1] > box_a[3]) ? (box_b[1] - box_a[3]) : (box_a[1] > box_b[3] ? (box_a[1] - box_b[3]) : 0)
			var/vdy = (box_b[2] > box_a[4]) ? (box_b[2] - box_a[4]) : (box_a[2] > box_b[4] ? (box_a[2] - box_b[4]) : 0)
			visual_dist = sqrt(vdx * vdx + vdy * vdy)
			if(!a_wall && !b_wall)
				return visual_dist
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
	var/center_dist = sqrt(dx * dx + dy * dy)
	if(!isnull(visual_dist))
		return min(visual_dist, center_dist)
	return center_dist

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
	if(!isturf(B) && abs(B.pixel_x) >= 20)
		dx += B.pixel_x
	if(!isturf(B) && abs(B.pixel_y) >= 20)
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
	var/within_dist = (dmrun_pixel_dist(A, B) <= reach_px)
	if(!within_dist)
		var/edge_limit = (reach_px >= 38) ? max(18, reach_px - 24) : max(0, reach_px - 24)
		var/atom/CA = dmrun_pixel_carrier(A)
		var/atom/CB = dmrun_pixel_carrier(B)
		var/list/box_a = dmrun_visual_box(CA || A)
		var/list/box_b = dmrun_visual_box(CB || B)
		if(box_a && box_b)
			var/edx = (box_b[1] > box_a[3]) ? (box_b[1] - box_a[3]) : (box_a[1] > box_b[3] ? (box_a[1] - box_b[3]) : 0)
			var/edy = (box_b[2] > box_a[4]) ? (box_b[2] - box_a[4]) : (box_a[2] > box_b[4] ? (box_a[2] - box_b[4]) : 0)
			if(sqrt(edx * edx + edy * edy) <= edge_limit)
				within_dist = TRUE
	if(!within_dist)
		return FALSE
	if(TA == TB)
		return TRUE
	if(get_dist(TA, TB) > 2)
		var/ax = dmrun_pixel_x(A)
		var/ay = dmrun_pixel_y(A)
		var/list/bbox = dmrun_visual_box(B)
		var/bx = (bbox && isnum(ax)) ? clamp(ax, bbox[1], bbox[3]) : dmrun_pixel_x(B)
		var/by = (bbox && isnum(ay)) ? clamp(ay, bbox[2], bbox[4]) : dmrun_pixel_y(B)
		if(isnull(ax) || isnull(ay) || isnull(bx) || isnull(by))
			return FALSE
		return dmrun_pixel_ray_clear(ax, ay, bx, by, TA.z, target || B, mover || (ismovable(A) ? A : null), LETPASSTHROW | LETPASSCLICKS)
	return dmrun_pixel_path_clear(TA, TB, target, mover)

/// Returns TRUE if atom A is a directional edge/border obstacle (thin 2px slab along A.dir).
/proc/dmrun_is_directional_border(atom/A)
	if(!ismovable(A) || ismob(A))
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

/// Returns list(ox, oy) pixel offset from attacked_atom's tile center onto its thin directional border pane
/// (windoors, directional windows, railings, border firedoors, flipped tables), clamped along the pane toward attacker.
/proc/dmrun_attack_border_offset(atom/attacker, atom/attacked_atom)
	if(!attacked_atom || !dmrun_is_directional_border(attacked_atom))
		return null
	var/tangent_x = 0
	var/tangent_y = 0
	if(dmrun_cell_movement_enabled() && attacker && isturf(get_turf(attacker)) && isturf(get_turf(attacked_atom)))
		var/adx = dmrun_pixel_dx(attacked_atom, attacker)
		var/ady = dmrun_pixel_dy(attacked_atom, attacker)
		if(isnum(adx))
			tangent_x = clamp(round(adx, 1), -8, 8)
		if(isnum(ady))
			tangent_y = clamp(round(ady, 1), -8, 8)
	switch(attacked_atom.dir)
		if(NORTH)
			return list(tangent_x, 15)
		if(SOUTH)
			return list(tangent_x, -15)
		if(EAST)
			return list(15, tangent_y)
		if(WEST)
			return list(-15, tangent_y)
	return null

/// Lazily initializes and returns the non-dense blocker typecache for hot movement loops.
/proc/dmrun_get_nondense_blocker_typecache()
	dmrun_ensure_collider_cache_version()
	if(!dmrun_nondense_blocker_typecache)
		dmrun_nondense_blocker_typecache = typecacheof(list(
			/obj/structure/plasticflaps,
			/obj/machinery/prisongate,
			/obj/machinery/scanner_gate/luxury_shuttle,
			/obj/machinery/transformer,
			/obj/effect/forcefield/cosmic_field,
			/obj/machinery/field/containment,
			/obj/structure/spider/stickyweb,
			/obj/effect/decal/cleanable/food/salt,
			/obj/structure/stairs,
			/obj/structure/spacevine,
			/obj/structure/thing_boss_spike,
			/obj/effect/oneway,
			/obj/effect/path_blocker,
			/obj/effect/invisible_wall,
			/obj/effect/playeronly_barrier,
			/obj/effect/temp_visual/hierophant/wall,
			/obj/effect/temp_visual/elite_tumor_wall,
			/obj/effect/client_image_holder/hallucination/fake_door_lock,
			/obj/effect/freeman_blocker,
			/obj/item/boulder,
			/obj/structure/puzzle_blockade/oneway,
		))
	return dmrun_nondense_blocker_typecache

/// Returns TRUE if atom A is a non-dense movable whose CanPass/CanAllowThrough can still block movement.
/proc/dmrun_is_nondense_blocker(atom/A)
	if(!A)
		return FALSE
	var/list/tc = dmrun_nondense_blocker_typecache || dmrun_get_nondense_blocker_typecache()
	return !!tc[A.type]

/// Lazily builds and caches the typecache of atoms with custom stateful CanPass/CanAllowThrough overrides
/// beyond simple (!density || (mover.pass_flags & pass_flags_self)).
/proc/dmrun_get_dynamic_canpass_typecache()
	dmrun_ensure_collider_cache_version()
	if(!dmrun_dynamic_canpass_tc)
		dmrun_dynamic_canpass_tc = typecacheof(list(
			/obj/machinery/door,
			/obj/structure/mineral_door,
			/obj/structure/window,
			/obj/structure/table,
			/obj/structure/rack,
			/obj/structure/closet,
			/obj/structure/railing,
			/obj/structure/barricade,
			/obj/structure/deployable_barricade,
			/obj/structure/grille,
			/obj/structure/fence,
			/obj/structure/plasticflaps,
			/obj/structure/stairs,
			/obj/structure/spider/stickyweb,
			/obj/structure/spacevine,
			/obj/structure/puzzle_blockade,
			/obj/structure/wrestling_corner,
			/obj/structure/holosign,
			/obj/structure/frame,
			/obj/structure/girder,
			/obj/structure/windoor_assembly,
			/obj/structure/firelock_frame/border_only,
			/obj/structure/tripwire,
			/obj/structure/tank_holder,
			/obj/structure/tray/m_tray,
			/obj/structure/lattice/catwalk/boulder,
			/obj/structure/necropolis_gate,
			/obj/structure/thing_boss_spike,
			/obj/structure/fluff/airlock_filler,
			/obj/machinery/prisongate,
			/obj/machinery/field,
			/obj/machinery/disposal/delivery_chute,
			/obj/machinery/computer,
			/obj/machinery/shieldwall,
			/obj/machinery/recycler,
			/obj/machinery/transformer,
			/obj/machinery/scanner_gate/luxury_shuttle,
			/obj/machinery/plumbing/grinder_chemical,
			/obj/machinery/plumbing/fermenter,
			/obj/machinery/brm,
			/obj/machinery/bouldertech,
			/obj/effect/forcefield,
			/obj/effect/oneway,
			/obj/effect/path_blocker,
			/obj/effect/playeronly_barrier,
			/obj/effect/invisible_wall,
			/obj/effect/portal,
			/obj/effect/decal/cleanable/food/salt,
			/obj/effect/temp_visual/elite_tumor_wall,
			/obj/effect/temp_visual/hierophant/wall,
			/obj/effect/client_image_holder/hallucination/fake_door_lock,
			/obj/effect/gluttony,
			/obj/effect/freeman_blocker,
			/obj/golfcart_rear,
			/obj/item/boulder,
			/obj/vehicle,
			/mob/living,
			/turf/open/cliff,
			/turf/open/chasm,
			/turf/closed/indestructible/heretic_wall,
		))
	return dmrun_dynamic_canpass_tc

/// Lazily builds and caches the typecache of dynamic structural types whose blocking state can be
/// checked side-effect-free (by density/flags/scale alone) when computing neighbor ghost masks.
/proc/dmrun_get_ghost_static_typecache()
	dmrun_ensure_collider_cache_version()
	var/list/ghost_tc = dmrun_icon_cache["__dmrun_ghost_static_tc"]
	if(!islist(ghost_tc))
		ghost_tc = typecacheof(list(
			/obj/machinery/door,
			/obj/structure/mineral_door,
			/obj/structure/window,
			/obj/structure/railing,
			/obj/structure/grille,
			/obj/structure/fence,
			/obj/structure/barricade,
			/obj/structure/deployable_barricade,
			/obj/structure/girder,
			/obj/structure/frame,
			/obj/structure/table,
			/obj/structure/rack,
			/obj/structure/closet,
			/obj/machinery/computer,
		))
		dmrun_icon_cache["__dmrun_ghost_static_tc"] = ghost_tc
	return ghost_tc

/// Returns the SS14-modeled 10-bit DMRUN_CH_* collision layer bitmask for atom A.
/proc/dmrun_atom_collision_layer(atom/A)
	if(!A)
		return 0
	var/list/dyn_tc = dmrun_dynamic_canpass_tc || dmrun_get_dynamic_canpass_typecache()
	var/is_dyn = !!dyn_tc[A.type]
	if(isturf(A))
		if(!A.density)
			return is_dyn ? DMRUN_CH_DYNAMIC : 0
		var/t_layer = DMRUN_CH_IMPASSABLE | DMRUN_CH_BULLET | DMRUN_CH_INTERACT | DMRUN_CH_MID | DMRUN_CH_HIGH | DMRUN_CH_LOW
		if(A.opacity)
			t_layer |= DMRUN_CH_OPAQUE
		if(is_dyn)
			t_layer |= DMRUN_CH_DYNAMIC
		return t_layer
	if(isliving(A))
		var/mob/living/L = A
		var/m_layer = DMRUN_CH_BULLET | DMRUN_CH_INTERACT | DMRUN_CH_DYNAMIC
		if(L.density)
			m_layer |= DMRUN_CH_OPAQUE | DMRUN_CH_MID
			if(L.body_position == STANDING_UP)
				m_layer |= DMRUN_CH_HIGH
			else
				m_layer |= DMRUN_CH_LOW
		return m_layer
	if(!ismovable(A))
		return 0
	if(istype(A, /obj/machinery/door) || istype(A, /obj/structure/mineral_door))
		var/d_layer = DMRUN_CH_INTERACT | DMRUN_CH_DYNAMIC
		if(A.density)
			d_layer |= DMRUN_CH_IMPASSABLE | DMRUN_CH_BULLET | DMRUN_CH_HIGH | DMRUN_CH_MID | DMRUN_CH_LOW
			if(A.opacity)
				d_layer |= DMRUN_CH_OPAQUE
		else
			d_layer |= DMRUN_CH_DOOR_PASS
		return d_layer
	if(istype(A, /obj/structure/table) || istype(A, /obj/structure/rack) || istype(A, /obj/structure/railing))
		var/tb_layer = DMRUN_CH_INTERACT | DMRUN_CH_DYNAMIC
		if(A.density)
			tb_layer |= DMRUN_CH_MID | DMRUN_CH_LOW
		return tb_layer
	if(istype(A, /obj/structure/window))
		var/w_layer = DMRUN_CH_INTERACT | DMRUN_CH_DYNAMIC
		if(A.density)
			w_layer |= DMRUN_CH_IMPASSABLE | DMRUN_CH_BULLET | DMRUN_CH_MID | DMRUN_CH_HIGH | DMRUN_CH_LOW
			if(A.opacity)
				w_layer |= DMRUN_CH_OPAQUE
		return w_layer
	if(istype(A, /obj/structure/grille) || istype(A, /obj/structure/barricade) || istype(A, /obj/structure/deployable_barricade) || istype(A, /obj/structure/fence))
		var/g_layer = DMRUN_CH_INTERACT | DMRUN_CH_DYNAMIC
		if(A.density)
			g_layer |= DMRUN_CH_IMPASSABLE | DMRUN_CH_MID | DMRUN_CH_LOW
			if(!istype(A, /obj/structure/barricade) && !istype(A, /obj/structure/deployable_barricade))
				g_layer |= DMRUN_CH_HIGH | DMRUN_CH_BULLET
		return g_layer
	if(!A.density)
		return is_dyn ? DMRUN_CH_DYNAMIC : 0
	var/layer = DMRUN_CH_IMPASSABLE | DMRUN_CH_BULLET | DMRUN_CH_INTERACT | DMRUN_CH_MID | DMRUN_CH_HIGH | DMRUN_CH_LOW
	if(A.opacity)
		layer |= DMRUN_CH_OPAQUE
	if(is_dyn)
		layer |= DMRUN_CH_DYNAMIC
	return layer

/// Returns the SS14-modeled 10-bit DMRUN_CH_* collision mask for movable M.
/proc/dmrun_mover_collision_mask(atom/movable/M)
	if(!M || (M.movement_type & PHASING) || isobserver(M))
		return 0
	var/mask
	if(M.movement_type & FLYING)
		mask = DMRUN_CH_IMPASSABLE | DMRUN_CH_HIGH
	else if(isliving(M))
		var/mob/living/L = M
		if(L.mob_size <= MOB_SIZE_SMALL)
			mask = DMRUN_CH_IMPASSABLE | DMRUN_CH_LOW
		else if(L.body_position == LYING_DOWN)
			mask = DMRUN_CH_IMPASSABLE | DMRUN_CH_LOW | DMRUN_CH_HIGH
		else
			mask = DMRUN_CH_IMPASSABLE | DMRUN_CH_MID | DMRUN_CH_HIGH | DMRUN_CH_LOW
	else if(isprojectile(M))
		mask = DMRUN_CH_IMPASSABLE | DMRUN_CH_BULLET
	else
		mask = DMRUN_CH_IMPASSABLE | DMRUN_CH_MID | DMRUN_CH_HIGH | DMRUN_CH_LOW
	if(M.pass_flags & PASSTABLE)
		mask &= ~DMRUN_CH_MID
	return mask

/// Hybrid O(1) fast-path + exact CanPass() Stage 2 fallback.
/// Avoids virtual CanPass/CanAllowThrough/SEND_SIGNAL dispatch for static walls, open floors, clutter, and non-dynamic machinery/structures.
/proc/dmrun_can_pass_fast(atom/target, atom/movable/mover, check_dir)
	if(!target)
		return TRUE
	if(!mover)
		return FALSE
	if(mover.generic_canpass && !LAZYACCESS(target._listen_lookup, COMSIG_ATOM_TRIED_PASS))
		var/list/dyn_tc = dmrun_dynamic_canpass_tc || dmrun_get_dynamic_canpass_typecache()
		if(!dyn_tc[target.type])
			if(isturf(target))
				var/turf/T = target
				if(!T.density)
					if(isliving(mover) && !(mover.movement_type & (FLYING | FLOATING)))
						var/turf/cur_t = isturf(mover.loc) ? mover.loc : get_turf(mover)
						if(cur_t && cur_t.turf_height - T.turf_height <= -TURF_HEIGHT_BLOCK_THRESHOLD)
							return FALSE
					return TRUE
				if(mover.movement_type & PHASING)
					return TRUE
				if(mover.pass_flags & T.pass_flags_self)
					return TRUE
				if(mover.throwing && (T.pass_flags_self & LETPASSTHROW))
					return TRUE
				return FALSE
			if(mover.movement_type & PHASING)
				return TRUE
			if(!target.density)
				return TRUE
			if(mover.pass_flags & target.pass_flags_self)
				return TRUE
			if(mover.throwing && (target.pass_flags_self & LETPASSTHROW))
				return TRUE
			if(ismovable(target))
				var/atom/movable/TM = target
				if(length(TM.buckled_mobs) && (mover in TM.buckled_mobs))
					return TRUE
			return isobserver(mover)
	return target.CanPass(mover, check_dir)

/// Returns TRUE if M is a non-identity /matrix transform.
/proc/dmrun_transform_is_non_identity(matrix/M)
	if(!M || !istype(M))
		return FALSE
	return M.a != 1 || M.b != 0 || M.c != 0 || M.d != 0 || M.e != 1 || M.f != 0

/// Returns TRUE if atom A has a transform matrix that scales it past 1.25x (L2 column norm, matching Rust mat_is_oversized) or translates it past 8px.
/proc/dmrun_is_oversized_transform(atom/A)
	if(!A)
		return FALSE
	var/matrix/M = A.transform
	if(!M || !istype(M))
		return FALSE
	return (M.a * M.a + M.d * M.d > 1.5625) || (M.b * M.b + M.e * M.e > 1.5625) || abs(M.c) > 8 || abs(M.f) > 8

/// Returns the rotation-invariant affine transform scale factor of atom A (1 for identity/null transform).
/proc/dmrun_effective_scale(atom/A)
	if(!A || isturf(A))
		return 1
	var/matrix/M = A.transform
	if(!M || !dmrun_transform_is_non_identity(M))
		return 1
	var/sx = sqrt(M.a * M.a + M.d * M.d)
	var/sy = sqrt(M.b * M.b + M.e * M.e)
	var/s = max(sx, sy)
	return s > 0.01 ? s : 1

/// Returns TRUE when L is an active NPC/AI-controlled mob (not player-controlled).
/proc/dmrun_is_ai_mob(mob/living/L)
	if(!isliving(L) || L.client)
		return FALSE
	return !!(L.ai_controller || isbasicmob(L) || isanimal(L))

/// Returns the explicit resize/transform scale of a living mob (ignoring natural multi-tile icon canvas dimensions).
/proc/dmrun_mob_resize_scale(mob/living/L)
	if(!L)
		return 1
	if(!isliving(L))
		return dmrun_effective_scale(L)
	var/xf_scale = dmrun_effective_scale(L)
	var/logical_size = ishuman(L) ? L.current_size : (L.current_size != RESIZE_DEFAULT_SIZE ? L.current_size : L.size_multiplier)
	if(!isnum(logical_size) || logical_size <= 0)
		logical_size = 1
	var/scale = (abs(xf_scale - 1) > 0.01) ? xf_scale : logical_size
	return scale > 0.01 ? scale : 1

/// Returns effective physical scale of a living mob, combining transform scale, logical resize size,
/// and natural icon size for 64x64 / 96x96 non-human mobs (1.0 for normal humans, 0.5 for 0.5x micro, 4.0 for 4x giant).
/proc/dmrun_mob_scale(mob/living/L)
	if(!L)
		return 1
	if(!isliving(L))
		return dmrun_effective_scale(L)
	var/xf_scale = dmrun_effective_scale(L)
	var/logical_size = ishuman(L) ? L.current_size : (L.current_size != RESIZE_DEFAULT_SIZE ? L.current_size : L.size_multiplier)
	if(!isnum(logical_size) || logical_size <= 0)
		logical_size = 1
	var/scale = (abs(xf_scale - 1) > 0.01) ? xf_scale : logical_size
	if(!ishuman(L) && L.icon && L.icon_state)
		dmrun_ensure_collider_cache_version()
		var/list/nat_cache = dmrun_icon_cache["__dmrun_nat_scale"]
		if(!islist(nat_cache))
			nat_cache = list()
			dmrun_icon_cache["__dmrun_nat_scale"] = nat_cache
		var/nkey = (L.icon == initial(L.icon) && L.icon_state == initial(L.icon_state)) ? L.type : "[L.icon]|[L.icon_state]"
		var/nat_scale = nat_cache[nkey]
		if(!isnum(nat_scale))
			nat_scale = 1
			var/list/abox = dmrun_icon_alpha_box(L.icon, L.icon_state, SOUTH)
			if(abox && (abox[5] > ICON_SIZE_X || abox[6] >= ICON_SIZE_Y * 2))
				var/opaque_span = max(abox[3] - abox[1] + 1, abox[4] - abox[2] + 1)
				nat_scale = max(1, opaque_span / ICON_SIZE_ALL)
				if(initial(L.mob_size) >= MOB_SIZE_LARGE)
					nat_scale = max(nat_scale, min(max(abox[5], abox[6]) / ICON_SIZE_ALL, 4))
			if(length(nat_cache) >= 1024)
				nat_cache.Cut()
			nat_cache[nkey] = nat_scale
		scale *= nat_scale
	return scale > 0.01 ? scale : 1

/// Transforms a local box [lx1, ly1, lx2, ly2] centered around (cx, cy) through affine /matrix M into world-pixel AABB.
/proc/dmrun_transform_aabb(cx, cy, lx1, ly1, lx2, ly2, matrix/M, max_half = 512)
	if(!M || !dmrun_transform_is_non_identity(M))
		return list(cx + lx1, cy + ly1, cx + lx2, cy + ly2)
	var/lcx = (lx1 + lx2) * 0.5
	var/lcy = (ly1 + ly2) * 0.5
	var/lhw = (lx2 - lx1) * 0.5
	var/lhh = (ly2 - ly1) * 0.5
	var/tcx = cx + M.a * lcx + M.b * lcy + M.c
	var/tcy = cy + M.d * lcx + M.e * lcy + M.f
	var/thw = min(max_half, max(1, abs(M.a) * lhw + abs(M.b) * lhh))
	var/thh = min(max_half, max(1, abs(M.d) * lhw + abs(M.e) * lhh))
	return list(tcx - thw, tcy - thh, tcx + thw, tcy + thh)

/// Lazily builds and caches the typecache of non-hazard scenery/conduits/decals/dedicated-handler atoms
/// excluded from generic floor-trigger auto-discovery (stored in dmrun_icon_cache for hot-reload safety).
/proc/dmrun_get_hazard_ignore_typecache()
	if(!dmrun_icon_cache || dmrun_icon_cache["__dmrun_collider_ver"] != DMRUN_COLLIDER_CACHE_VER)
		dmrun_ensure_collider_cache_version()
	var/list/ignore_tc = dmrun_icon_cache["__dmrun_hazard_ignore_tc"]
	if(!islist(ignore_tc))
		ignore_tc = typecacheof(list(
			/obj/effect/overlay,
			/obj/effect/abstract,
			/obj/effect/decal/cleanable,
			/obj/effect/ebeam,
			/obj/effect/hotspot,
			/obj/effect/particle_effect/fluid/smoke,
			/obj/projectile,
			/obj/structure/cable,
			/obj/machinery/atmospherics,
			/obj/structure/disposalpipe,
			/obj/structure/lattice,
			/obj/structure/stairs,
			/obj/structure/steps,
			/obj/structure/hololadder,
			/obj/machinery/conveyor,
			/obj/machinery/scanner_gate,
			/obj/machinery/shower,
			/obj/machinery/power/manufacturing,
		))
		dmrun_icon_cache["__dmrun_hazard_ignore_tc"] = ignore_tc
	return ignore_tc

/// Returns TRUE if component C attached to AM is an eligible generic step-on trigger component
/// (skips slippery/caltrop already handled by the fast path, and passive non-hazard components).
/proc/dmrun_is_generic_trigger_component(datum/component/C, atom/movable/AM)
	if(!istype(C) || C.parent != AM)
		return FALSE
	if(istype(C, /datum/component/slippery) \
		|| istype(C, /datum/component/caltrop) \
		|| istype(C, /datum/component/rot) \
		|| istype(C, /datum/component/soapbox) \
		|| istype(C, /datum/component/squeak) \
		|| istype(C, /datum/component/holographic_nature) \
		|| istype(C, /datum/component/butchering))
		return FALSE
	if(istype(C, /datum/component/edible) && !LAZYACCESS(AM._listen_lookup, COMSIG_FOOD_CROSSED))
		return FALSE
	return TRUE

/// Returns TRUE if AM is a non-dense visible floor movable that registered a one-shot COMSIG_ATOM_ENTERED
/// step-on listener on its current turf (via connect_loc, RegisterSignal, or a connect_loc_behalf component).
/// Skips scenery/conduits/decals, stateful enter+exit turf trackers, and dedicated-handler atoms.
/proc/dmrun_is_generic_floor_trigger(atom/movable/AM)
	if(!AM || QDELETED(AM) || AM.density || (!AM._signal_procs && !length(AM._datum_components)) || isliving(AM) || !isturf(AM.loc))
		return FALSE
	if((AM.flags_1 & ON_BORDER_1) || AM.invisibility > SEE_INVISIBLE_LIVING)
		return FALSE
	if(isitem(AM))
		var/obj/item/I = AM
		if(I.item_flags & ABSTRACT)
			return FALSE
	var/turf/T = AM.loc
	var/listeners = LAZYACCESS(T._listen_lookup, COMSIG_ATOM_ENTERED)
	if(!listeners)
		return FALSE
	var/list/ignore_tc = dmrun_icon_cache?["__dmrun_hazard_ignore_tc"]
	if(!islist(ignore_tc) || dmrun_icon_cache["__dmrun_collider_ver"] != DMRUN_COLLIDER_CACHE_VER)
		ignore_tc = dmrun_get_hazard_ignore_typecache()
	if(ignore_tc[AM.type])
		return FALSE
	var/list/am_sigs = LAZYACCESS(AM._signal_procs, T)
	if(am_sigs && am_sigs[COMSIG_ATOM_ENTERED] && !am_sigs[COMSIG_ATOM_EXITED])
		return TRUE
	if(length(AM._datum_components))
		if(!islist(listeners))
			if(istype(listeners, /datum/component))
				var/datum/component/C = listeners
				if(C.parent == AM && dmrun_is_generic_trigger_component(C, AM))
					var/list/c_sigs = LAZYACCESS(C._signal_procs, T)
					if(c_sigs && c_sigs[COMSIG_ATOM_ENTERED] && !c_sigs[COMSIG_ATOM_EXITED])
						return TRUE
		else
			for(var/datum/L as anything in listeners)
				if(!istype(L, /datum/component))
					continue
				var/datum/component/C = L
				if(C.parent != AM || !dmrun_is_generic_trigger_component(C, AM))
					continue
				var/list/c_sigs = LAZYACCESS(C._signal_procs, T)
				if(c_sigs && c_sigs[COMSIG_ATOM_ENTERED] && !c_sigs[COMSIG_ATOM_EXITED])
					return TRUE
	return FALSE

/// Lazily builds and caches the associative type -> base hazard radius table for O(1) lookup on pixel steps.
/// Special sentinel values: -1 = /obj/item/assembly/mousetrap (armed check), -2 = /obj/item/assembly_holder.
/proc/dmrun_get_hazard_radius_typecache()
	dmrun_ensure_collider_cache_version()
	if(!dmrun_hazard_radius_tc)
		var/list/radius_tc = list()
		var/list/base_radii = list(
			/obj/item/restraints/legcuffs/beartrap = 10,
			/obj/structure/tripwire = 10,
			/obj/effect/mine = 11,
			/obj/structure/trap = 11,
			/obj/item/assembly/mousetrap = -1,
			/obj/item/assembly_holder = -2,
			/obj/item/pressure_plate = 11,
			/obj/effect/anomaly/flux = 12,
			/obj/effect/anomaly/grav = 12,
			/obj/effect/portal = 10,
			/obj/effect/decal/cleanable/fuel_pool = 10,
		)
		for(var/base_type in base_radii)
			var/r = base_radii[base_type]
			for(var/T in typesof(base_type))
				radius_tc[T] = r
		dmrun_hazard_radius_tc = radius_tc
	return dmrun_hazard_radius_tc

/// Returns the base localized hazard radius in pixels (> 0 if atom is a floor hazard, else 0).
/proc/dmrun_hazard_radius(atom/movable/hazard)
	if(!hazard)
		return 0
	var/list/radius_tc = dmrun_hazard_radius_tc || dmrun_get_hazard_radius_typecache()
	var/base_rad = radius_tc[hazard.type]
	if(base_rad)
		if(base_rad > 0)
			return base_rad
		if(base_rad == -1)
			var/obj/item/assembly/mousetrap/MT = hazard
			return MT.armed ? 7 : 0
		var/obj/item/assembly_holder/AH = hazard
		for(var/obj/item/assembly/mousetrap/MT in AH.assemblies)
			if(MT.armed)
				return 7
		return 0
	var/list/dc = hazard._datum_components
	if(dc)
		if(dc[/datum/component/caltrop])
			return 12
		if(dc[/datum/component/slippery])
			return 10
	if(!hazard.density && (hazard._signal_procs || length(dc)))
		var/turf/T = hazard.loc
		if(isturf(T) && LAZYACCESS(T._listen_lookup, COMSIG_ATOM_ENTERED) && dmrun_is_generic_floor_trigger(hazard))
			if(!dmrun_icon_cache)
				dmrun_icon_cache = list()
			var/list/gcache = dmrun_icon_cache["__dmrun_generic_hazard_rad_cache"]
			if(!islist(gcache))
				gcache = list()
				dmrun_icon_cache["__dmrun_generic_hazard_rad_cache"] = gcache
			var/cached_rad = gcache[hazard.type]
			if(isnum(cached_rad))
				return cached_rad
			var/rad = 10
			var/init_icon = initial(hazard.icon) || hazard.icon
			var/init_state = initial(hazard.icon_state)
			if(isnull(init_state) || init_state == "")
				init_state = hazard.icon_state
			if(init_icon && !isnull(init_state) && init_state != "")
				var/list/abox = dmrun_icon_alpha_box(init_icon, init_state, SOUTH)
				if(abox)
					var/ow = abox[3] - abox[1] + 1
					var/oh = abox[4] - abox[2] + 1
					rad = clamp(round(min(ow, oh) * 0.4, 1), 6, 13)
			if(length(gcache) >= 1024)
				gcache.Cut()
			gcache[hazard.type] = rad
			return rad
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
		var/list/ov_cache_rm = dmrun_icon_cache?["__dmrun_ov_cache"]
		if(islist(ov_cache_rm))
			if(AM.z)
				ov_cache_rm -= "[AM.z]"
			else
				ov_cache_rm.Cut()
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
	var/list/ov_cache_add = dmrun_icon_cache?["__dmrun_ov_cache"]
	if(islist(ov_cache_add))
		if(AM.z)
			ov_cache_add -= "[AM.z]"
		else
			ov_cache_add.Cut()

/// Registers or removes an oversized transformed floor hazard (backwards-compatible alias for dmrun_register_scaled_atom).
/proc/dmrun_register_scaled_hazard(atom/A)
	dmrun_register_scaled_atom(A)

/// Returns live truly-oversized /atom/movable instances on z-level z overlapping tile AABB [min_tx..max_tx, min_ty..max_ty].
/// filter_mode: 0 = all oversized atoms, 1 = solid/blocking oversized atoms, 2 = floor hazards.
/// Uses Rust v3 spatial AABB query when available, otherwise a 0.2s per-Z 16x16 spatial chunk cache over v2/pure-DM tracking.
/proc/dmrun_get_oversized_atoms(z, min_tx = null, min_ty = null, max_tx = null, max_ty = null, filter_mode = 0)
	if(!z)
		return null
	var/has_aabb = isnum(min_tx) && isnum(min_ty) && isnum(max_tx) && isnum(max_ty)
	if(has_aabb)
		if(min_tx > max_tx)
			var/swap_x = min_tx
			min_tx = max_tx
			max_tx = swap_x
		if(min_ty > max_ty)
			var/swap_y = min_ty
			min_ty = max_ty
			max_ty = swap_y
		if(max_tx < 1 || min_tx > world.maxx || max_ty < 1 || min_ty > world.maxy)
			return null

	// Path A: Rust v3 spatial AABB query directly returns only local candidates.
	// For filter_mode == 2 (hazards), returns an associative list (hazard -> radius) so callers skip a second dmrun_hazard_radius() call.
	if(has_aabb && dmrun_has_native_pixel_ops_v3())
		var/list/raw_v3 = dmrun_native_oversized_atoms(z, min_tx, min_ty, max_tx, max_ty)
		if(!length(raw_v3))
			return null
		var/list/filtered
		var/list/nondense_tc = (filter_mode == 1) ? (dmrun_nondense_blocker_typecache || dmrun_get_nondense_blocker_typecache()) : null
		var/list/radius_tc = (filter_mode == 2) ? (dmrun_hazard_radius_tc || dmrun_get_hazard_radius_typecache()) : null
		for(var/atom/movable/AM as anything in raw_v3)
			if(!AM || QDELETED(AM) || !isturf(AM.loc) || AM.z != z)
				continue
			if(filter_mode == 1)
				if(!AM.density && !(AM.flags_1 & ON_BORDER_1) && !nondense_tc[AM.type])
					continue
			else if(filter_mode == 2)
				var/turf/AM_loc = AM.loc
				var/list/am_dc = AM._datum_components
				if(!radius_tc[AM.type] && !(am_dc && (am_dc[/datum/component/caltrop] || am_dc[/datum/component/slippery])) && (AM.density || (!AM._signal_procs && !length(am_dc)) || !LAZYACCESS(AM_loc._listen_lookup, COMSIG_ATOM_ENTERED)))
					continue
			if(!dmrun_is_truly_oversized(AM))
				continue
			if(filter_mode == 2)
				var/hrad = dmrun_hazard_radius(AM)
				if(hrad <= 0)
					continue
				LAZYSET(filtered, AM, hrad)
			else
				LAZYADD(filtered, AM)
		return filtered

	// Path B: Per-Z 16x16 spatial chunk cache (0.2s TTL) for v2 native engine, 1-arg callers, or pure-DM fallback.
	dmrun_ensure_collider_cache_version()
	var/list/ov_cache = dmrun_icon_cache["__dmrun_ov_cache"]
	if(!islist(ov_cache))
		ov_cache = list()
		dmrun_icon_cache["__dmrun_ov_cache"] = ov_cache
	var/zkey = "[z]"
	var/list/entry = ov_cache[zkey]
	if(!entry || world.time >= entry[1])
		var/list/raw
		if(dmrun_has_native_pixel_ops())
			raw = dmrun_native_oversized_atoms(z)
		else
			if(!dmrun_scaled_atoms && length(dmrun_scaled_hazards))
				dmrun_scaled_atoms = dmrun_scaled_hazards.Copy()
			if(length(dmrun_scaled_atoms))
				raw = list()
				var/list/stale_keys
				for(var/key in dmrun_scaled_atoms)
					var/datum/weakref/wr = dmrun_scaled_atoms[key]
					var/atom/movable/cand = wr?.resolve()
					if(!cand || QDELETED(cand) || !isturf(cand.loc) || !dmrun_is_oversized_transform(cand))
						LAZYADD(stale_keys, key)
						continue
					if(cand.z == z)
						raw += cand
				if(stale_keys)
					dmrun_scaled_atoms -= stale_keys
					if(dmrun_scaled_hazards)
						dmrun_scaled_hazards -= stale_keys
		var/list/all_list = list()
		var/list/all_chunks = list()
		var/list/blocker_chunks = list()
		var/list/hazard_chunks = list()
		if(length(raw))
			for(var/atom/movable/AM as anything in raw)
				if(!AM || QDELETED(AM) || !isturf(AM.loc) || AM.z != z)
					continue
				if(!dmrun_is_truly_oversized(AM))
					continue
				all_list += AM
				var/base_px = 16
				var/pivot_shift = 0
				if(AM.bound_width > ICON_SIZE_X || AM.bound_height > ICON_SIZE_Y)
					base_px = max(base_px, AM.bound_width + abs(AM.bound_x), AM.bound_height + abs(AM.bound_y))
				if(istype(AM, /obj/vehicle/sealed/car/speedwagon))
					base_px = max(base_px, 48)
				else if(istype(AM, /obj/energy_ball))
					base_px = max(base_px, 40)
				if(!ishuman(AM) && AM.icon && AM.icon_state)
					var/list/abox = dmrun_icon_alpha_box(AM.icon, AM.icon_state, AM.dir)
					if(abox)
						var/icon_half = max(abox[5], abox[6]) * 0.5
						if(icon_half > base_px)
							base_px = icon_half
						if(icon_half > 16)
							pivot_shift = icon_half - 16
				var/reach_px = base_px
				var/matrix/M = AM.transform
				if(istype(M))
					var/mscale = max(1, abs(M.a) + abs(M.b), abs(M.d) + abs(M.e))
					var/mshift = max(abs(M.c), abs(M.f))
					reach_px = reach_px * mscale + mshift
				reach_px += pivot_shift + max(abs(AM.pixel_x + AM.pixel_w), abs(AM.pixel_y + AM.pixel_z))
				var/reach_tiles = clamp(ceil(reach_px / ICON_SIZE_ALL) + 2, 1, 16)
				var/is_blocker = (AM.density || (AM.flags_1 & ON_BORDER_1) || dmrun_is_nondense_blocker(AM))
				var/is_hazard = (dmrun_hazard_radius(AM) > 0)
				var/c_min_x = floor(max(1, AM.x - reach_tiles) / 16)
				var/c_max_x = floor(min(world.maxx, AM.x + reach_tiles) / 16)
				var/c_min_y = floor(max(1, AM.y - reach_tiles) / 16)
				var/c_max_y = floor(min(world.maxy, AM.y + reach_tiles) / 16)
				for(var/cx = c_min_x to c_max_x)
					for(var/cy = c_min_y to c_max_y)
						var/ckey = "[cx],[cy]"
						var/list/abucket = all_chunks[ckey]
						if(!abucket)
							abucket = list()
							all_chunks[ckey] = abucket
						abucket += AM
						if(is_blocker)
							var/list/bbucket = blocker_chunks[ckey]
							if(!bbucket)
								bbucket = list()
								blocker_chunks[ckey] = bbucket
							bbucket += AM
						if(is_hazard)
							var/list/hbucket = hazard_chunks[ckey]
							if(!hbucket)
								hbucket = list()
								hazard_chunks[ckey] = hbucket
							hbucket += AM
		entry = list(world.time + 2, all_list, all_chunks, blocker_chunks, hazard_chunks)
		ov_cache[zkey] = entry

	if(!has_aabb)
		return entry[2]
	var/list/target_chunks = (filter_mode == 2) ? entry[5] : ((filter_mode == 1) ? entry[4] : entry[3])
	if(!length(target_chunks))
		return null
	var/q_min_cx = floor(max(1, min_tx) / 16)
	var/q_max_cx = floor(min(world.maxx, max_tx) / 16)
	var/q_min_cy = floor(max(1, min_ty) / 16)
	var/q_max_cy = floor(min(world.maxy, max_ty) / 16)
	if(q_min_cx == q_max_cx && q_min_cy == q_max_cy)
		return target_chunks["[q_min_cx],[q_min_cy]"]
	var/list/first_bucket
	var/list/result
	var/list/seen
	for(var/cx = q_min_cx to q_max_cx)
		for(var/cy = q_min_cy to q_max_cy)
			var/list/bucket = target_chunks["[cx],[cy]"]
			if(!bucket)
				continue
			if(!first_bucket)
				first_bucket = bucket
				continue
			if(!result)
				result = first_bucket.Copy()
				seen = list()
				for(var/atom/movable/prev as anything in result)
					seen[prev] = TRUE
			for(var/atom/movable/AM as anything in bucket)
				if(!seen[AM])
					seen[AM] = TRUE
					result += AM
	return result || first_bucket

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
			var/list/preserved = list()
			for(var/k in dmrun_icon_cache)
				if(istext(k) && copytext(k, 1, 9) == "__dmrun_")
					preserved[k] = dmrun_icon_cache[k]
			dmrun_icon_cache.Cut()
			for(var/k in preserved)
				dmrun_icon_cache[k] = preserved[k]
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
	if(!dmrun_alpha_bbox_cache)
		dmrun_alpha_bbox_cache = list()
	var/use_dir = dir || SOUTH
	var/ckey = "[icon_file]|[state]|[use_dir]"
	var/cached = dmrun_alpha_bbox_cache[ckey]
	if(!isnull(cached))
		return islist(cached) ? cached : null
	if(length(dmrun_alpha_bbox_cache) >= 8192)
		dmrun_alpha_bbox_cache.Cut()
	if(dmrun_has_native_pixel_ops())
		var/list/native_box = dmrun_native_icon_alpha_box(icon_file, state, use_dir, 1)
		dmrun_alpha_bbox_cache[ckey] = native_box || FALSE
		return native_box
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

/// Derives and caches a type-stable unscaled collision half-extent (in pixels) from atom A's initial sprite alpha bounds.
/// Uses initial(A.icon) + initial(A.icon_state) + SOUTH whenever available so dynamic icon_state/dir changes never
/// jitter a structure, machine, or mob's hitbox mid-round.
/proc/dmrun_derive_alpha_half(atom/A, min_half, max_half, is_mob = FALSE, fallback = 10)
	if(!A)
		return fallback
	if(!dmrun_icon_cache || dmrun_icon_cache["__dmrun_collider_ver"] != DMRUN_COLLIDER_CACHE_VER)
		dmrun_ensure_collider_cache_version()
	var/list/half_cache = dmrun_icon_cache["__dmrun_half_cache"]
	if(!islist(half_cache))
		half_cache = list()
		dmrun_icon_cache["__dmrun_half_cache"] = half_cache
	var/init_icon = initial(A.icon)
	var/init_state = initial(A.icon_state)
	var/use_icon = init_icon || A.icon
	var/use_state = !isnull(init_state) && init_state != "" ? init_state : A.icon_state
	if(!use_icon || isnull(use_state) || use_state == "")
		return fallback
	var/hkey = (use_icon == init_icon && use_state == init_state) ? "[A.type]|[min_half]|[max_half]" : "[A.type]|[use_icon]|[use_state]|[min_half]|[max_half]"
	var/cached = half_cache[hkey]
	if(isnum(cached))
		return cached
	var/derived = fallback
	var/list/abox = dmrun_icon_alpha_box(use_icon, use_state, SOUTH)
	if(abox)
		var/ow = abox[3] - abox[1] + 1
		var/oh = abox[4] - abox[2] + 1
		if(abox[5] > ICON_SIZE_X || abox[6] >= ICON_SIZE_Y * 2)
			derived = clamp(round(min(ow, oh) * 0.32, 1), max(min_half, 8), max_half)
		else if(abox[6] > ICON_SIZE_Y)
			derived = clamp(round(ow * 0.44, 1), min_half, max_half)
		else
			derived = clamp(round(min(ow, oh) * 0.44, 1), min_half, max_half)
	if(length(half_cache) >= 2048)
		half_cache.Cut()
	half_cache[hkey] = derived
	return derived

/// Lazily builds and caches the typecache of non-colliding floor clutter / overlays (DMRUN_COLLIDER_NONE).
/proc/dmrun_get_non_colliding_typecache()
	dmrun_ensure_collider_cache_version()
	var/list/non_tc = dmrun_icon_cache["__dmrun_non_colliding_tc"]
	if(!islist(non_tc))
		non_tc = typecacheof(list(
			/obj/structure/cable,
			/obj/machinery/atmospherics/pipe,
			/obj/structure/disposalpipe,
			/obj/structure/lattice,
			/obj/effect/overlay,
			/obj/effect/abstract,
			/obj/effect/ebeam,
			/obj/effect/particle_effect,
		))
		dmrun_icon_cache["__dmrun_non_colliding_tc"] = non_tc
	return non_tc

/// Lazily builds and caches the typecache of full-tile barrier/structural blockers (DMRUN_COLLIDER_FULL_TILE, +-16px)
/// so adjacent barriers form continuous, zero-seam walls across shared turf boundaries for movement, bullets, and throws.
/proc/dmrun_get_fulltile_typecache()
	dmrun_ensure_collider_cache_version()
	if(!dmrun_fulltile_tc)
		dmrun_fulltile_tc = typecacheof(list(
			/obj/machinery/door,
			/obj/structure/mineral_door,
			/obj/structure/window,
			/obj/structure/grille,
			/obj/structure/fence,
			/obj/structure/barricade,
			/obj/structure/hedge,
			/obj/structure/falsewall,
			/obj/structure/girder,
			/obj/structure/inflatable,
			/obj/structure/emergency_shield,
			/obj/structure/projected_forcefield,
			/obj/structure/foamedmetal,
			/obj/structure/alien/resin,
			/obj/structure/fans,
			/obj/structure/blob,
			/obj/structure/platform,
			/obj/structure/tram,
			/obj/structure/door_assembly,
			/obj/structure/firelock_frame,
			/obj/structure/puzzle_blockade,
			/obj/structure/puzzgrid_effect,
			/obj/structure/dungeon,
			/obj/structure/filler,
			/obj/structure/fleshmind/structure/wireweed_wall,
			/obj/machinery/vending,
			/obj/machinery/disposal,
			/obj/effect/forcefield,
			/obj/machinery/shieldwall,
			/obj/machinery/nebula_shielding,
			/obj/structure/holosign/barrier,
			/obj/structure/plasticflaps,
			/obj/machinery/prisongate,
			/obj/machinery/scanner_gate/luxury_shuttle,
			/obj/machinery/field/containment,
			/obj/structure/fluff/airlock_filler,
			/obj/structure/thing_boss_spike,
			/obj/effect/invisible_wall,
			/obj/effect/playeronly_barrier,
			/obj/effect/temp_visual/hierophant/wall,
			/obj/effect/temp_visual/elite_tumor_wall,
			/obj/effect/client_image_holder/hallucination/fake_door_lock,
			/obj/effect/freeman_blocker,
		))
	return dmrun_fulltile_tc

/// Lazily builds and caches the SS14-modeled declarative 2.5D ground-base footprint registry.
/// Maps type -> list(lx1, ly1, lx2, ly2, bridge_allowed, hurt_ly2) in centered tile-pixel coordinates (1 tile = 32px).
/// Order: parent types before more specific subtypes so subtype specs override cleanly.
/proc/dmrun_get_base_footprint_typecache()
	dmrun_ensure_collider_cache_version()
	if(!dmrun_base_footprint_tc)
		var/list/base_tc = list()
		var/list/spec_defs = list(
			// SS14 SupermatterCrystal: +-0.40m -> exact +-13px base square, no bridging, no 32x48 north glow overhang.
			/obj/machinery/power/supermatter_crystal = list(-13, -13, 13, 13, FALSE, 13),
			// SS14 TableBase: +-0.45m -> +-14px square, bridges seamlessly with adjacent tables/walls.
			/obj/structure/table = list(-14, -14, 14, 14, TRUE, 14),
			// Tall lockers (32x48 sprite): grounded base [-11,-14,+11,+10], combat hurtbox reaches +14 inside tile.
			/obj/structure/closet = list(-11, -14, 11, 10, TRUE, 14),
			// Body bags: compact low non-bridging footprint overriding /obj/structure/closet.
			/obj/structure/closet/body_bag = list(-8, -8, 8, 8, FALSE, 8),
			// SS14 CrateGeneric ([-0.4,-0.4,0.4,0.29], matching crates.dmi y=[-15..+8]): grounded [-12,-13,+12,+9].
			/obj/structure/closet/crate = list(-12, -13, 12, 9, TRUE, 10),
			// Tall flora/trees: trunk ground footprint only (canopy in the air does not block movement).
			/obj/structure/flora/tree = list(-10, -13, 10, 8, FALSE, 13),
			// Tall consoles & medical pods: grounded base footprint, monitor/canopy top stays inside combat hurtbox.
			/obj/machinery/computer = list(-12, -14, 12, 10, TRUE, 14),
			/obj/machinery/sleeper = list(-12, -14, 12, 10, TRUE, 14),
			/obj/machinery/cryo_cell = list(-12, -14, 12, 10, TRUE, 14),
			/obj/machinery/dna_scannernew = list(-12, -14, 12, 10, TRUE, 14),
			// Compact posts, portals, ridden vehicles, and sealed mechs (SS14 Mech r~0.40-0.45m -> +-12px).
			/obj/structure/tripwire/post = list(-5, -5, 5, 5, FALSE, 6),
			/obj/effect/portal = list(-10, -10, 10, 10, FALSE, 10),
			/obj/vehicle/ridden/scooter = list(-10, -10, 10, 10, FALSE, 10),
			/obj/vehicle/ridden/wheelchair = list(-10, -10, 10, 10, FALSE, 10),
			/obj/vehicle/ridden/bicycle = list(-10, -10, 10, 10, FALSE, 10),
			/obj/vehicle/ridden/secway = list(-10, -10, 10, 10, FALSE, 10),
			/obj/vehicle/sealed/mecha = list(-12, -12, 12, 12, FALSE, 14),
			// Iconic multi-tile entities.
			/obj/vehicle/sealed/car/speedwagon = list(-44, -44, 44, 44, FALSE, 44),
			/obj/energy_ball = list(-36, -36, 36, 36, FALSE, 36),
		)
		for(var/base_type in spec_defs)
			var/list/spec = spec_defs[base_type]
			for(var/T in typesof(base_type))
				base_tc[T] = spec
		dmrun_base_footprint_tc = base_tc
	return dmrun_base_footprint_tc

/// Returns TRUE if atom A's initial sprite is a tall 1-tile (>32px tall, <=32px wide) 2.5D structure/machinery
/// whose upper pixels project into the north tile above the ground plane.
/proc/dmrun_is_tall_1tile_sprite(atom/A)
	if(!A || isturf(A))
		return FALSE
	if(!dmrun_icon_cache || dmrun_icon_cache["__dmrun_collider_ver"] != DMRUN_COLLIDER_CACHE_VER)
		dmrun_ensure_collider_cache_version()
	var/list/tall_cache = dmrun_icon_cache["__dmrun_tall_sprite_cache"]
	if(!islist(tall_cache))
		tall_cache = list()
		dmrun_icon_cache["__dmrun_tall_sprite_cache"] = tall_cache
	var/cached = tall_cache[A.type]
	if(!isnull(cached))
		return !!cached
	var/is_tall = FALSE
	var/init_icon = initial(A.icon) || A.icon
	var/init_state = initial(A.icon_state)
	if(isnull(init_state) || init_state == "")
		init_state = A.icon_state
	if(init_icon && !isnull(init_state) && init_state != "")
		var/list/abox = dmrun_icon_alpha_box(init_icon, init_state, SOUTH)
		if(abox && abox[5] <= ICON_SIZE_X && abox[6] > ICON_SIZE_Y)
			is_tall = TRUE
	if(length(tall_cache) >= 2048)
		tall_cache.Cut()
	tall_cache[A.type] = is_tall
	return is_tall

/// Classifies atom A into one of the 6 SS14-modeled 2.5D collision archetypes:
/// DMRUN_COLLIDER_FULL_TILE, DMRUN_COLLIDER_BORDER, DMRUN_COLLIDER_MOB,
/// DMRUN_COLLIDER_BASE_FOOTPRINT, DMRUN_COLLIDER_FLOOR_TRIGGER, or DMRUN_COLLIDER_NONE.
/proc/dmrun_collider_archetype(atom/A)
	if(!A)
		return DMRUN_COLLIDER_NONE
	if(isturf(A))
		return A.density ? DMRUN_COLLIDER_FULL_TILE : DMRUN_COLLIDER_NONE
	if(isliving(A))
		return DMRUN_COLLIDER_MOB
	if(!ismovable(A))
		return DMRUN_COLLIDER_NONE
	if(dmrun_is_directional_border(A))
		return DMRUN_COLLIDER_BORDER
	var/list/fulltile_tc = dmrun_fulltile_tc || dmrun_get_fulltile_typecache()
	if(fulltile_tc[A.type])
		if(A.density || dmrun_is_nondense_blocker(A))
			return DMRUN_COLLIDER_FULL_TILE
		if(dmrun_hazard_radius(A) > 0 && !istype(A, /obj/machinery/power/supermatter_crystal))
			return DMRUN_COLLIDER_FLOOR_TRIGGER
		return DMRUN_COLLIDER_NONE
	var/list/non_tc = dmrun_get_non_colliding_typecache()
	if(!A.density && non_tc[A.type])
		return DMRUN_COLLIDER_NONE
	if(dmrun_hazard_radius(A) > 0 && !istype(A, /obj/machinery/power/supermatter_crystal))
		return DMRUN_COLLIDER_FLOOR_TRIGGER
	var/list/base_tc = dmrun_base_footprint_tc || dmrun_get_base_footprint_typecache()
	if(base_tc[A.type])
		return DMRUN_COLLIDER_BASE_FOOTPRINT
	if(A.density || istype(A, /obj/machinery) || istype(A, /obj/structure) || istype(A, /obj/vehicle))
		return DMRUN_COLLIDER_BASE_FOOTPRINT
	return DMRUN_COLLIDER_NONE

/// Resolves the 2.5D local base footprint spec list(lx1, ly1, lx2, ly2, bridge_allowed, hurt_ly2) for non-mob atom A.
/proc/dmrun_get_base_footprint_spec(atom/A, is_border_override = null)
	if(!A)
		return list(-10, -10, 10, 10, FALSE, 10)
	if(isturf(A))
		return list(-16, -16, 16, 16, FALSE, 16)
	if(isnull(is_border_override) ? dmrun_is_directional_border(A) : is_border_override)
		switch(A.dir)
			if(NORTH)
				return list(-16, 14, 16, 16, FALSE, 16)
			if(SOUTH)
				return list(-16, -16, 16, -14, FALSE, -14)
			if(EAST)
				return list(14, -16, 16, 16, FALSE, 16)
			if(WEST)
				return list(-16, -16, -14, 16, FALSE, 16)
		return list(-2, -2, 2, 2, FALSE, 2)
	var/list/fulltile_tc = dmrun_fulltile_tc || dmrun_get_fulltile_typecache()
	if(fulltile_tc[A.type])
		return list(-16, -16, 16, 16, FALSE, 16)
	var/list/base_tc = dmrun_base_footprint_tc || dmrun_get_base_footprint_typecache()
	var/list/explicit = base_tc[A.type]
	if(explicit)
		return explicit
	var/list/derived_cache = dmrun_icon_cache?["__dmrun_derived_spec_cache"]
	var/list/derived_cached = derived_cache?[A.type]
	if(derived_cached)
		return derived_cached
	var/init_icon = initial(A.icon)
	var/init_state = initial(A.icon_state)
	var/can_cache_type = (init_icon && !isnull(init_state) && init_state != "")
	if(istype(A, /obj/vehicle))
		var/vh = dmrun_derive_alpha_half(A, 9, 13, FALSE, 12)
		var/list/vspec = list(-vh, -vh, vh, vh, FALSE, vh)
		if(can_cache_type)
			if(!dmrun_icon_cache)
				dmrun_icon_cache = list()
			if(!islist(derived_cache))
				derived_cache = list()
				dmrun_icon_cache["__dmrun_derived_spec_cache"] = derived_cache
			if(length(derived_cache) < 2048)
				derived_cache[A.type] = vspec
		return vspec
	if(istype(A, /obj/machinery) || istype(A, /obj/structure))
		var/mh = dmrun_derive_alpha_half(A, 8, 13, FALSE, 12)
		var/is_tall = dmrun_is_tall_1tile_sprite(A)
		var/top_y = is_tall ? min(mh, 10) : mh
		var/hurt_y = is_tall ? min(14, max(mh, 12)) : mh
		var/list/mspec = list(-mh, -mh, mh, top_y, TRUE, hurt_y)
		if(can_cache_type)
			if(!dmrun_icon_cache)
				dmrun_icon_cache = list()
			if(!islist(derived_cache))
				derived_cache = list()
				dmrun_icon_cache["__dmrun_derived_spec_cache"] = derived_cache
			if(length(derived_cache) < 2048)
				derived_cache[A.type] = mspec
		return mspec
	return list(-8, -8, 8, 8, FALSE, 8)

/// Returns TRUE if neighbor turf T holds a stationary solid blocker flush against the shared edge_dir boundary
/// (dense turf, anchored tile-aligned dense structure/machinery with bridge_allowed or fulltile, or directional border facing REVERSE_DIR(edge_dir)).
/// When optional per-substep bridge_cache is supplied, caches a 4-direction bitmask per turf to avoid redundant content scans.
/proc/dmrun_turf_has_solid_bridge_neighbor(turf/T, edge_dir, list/bridge_cache = null)
	if(!T)
		return FALSE
	if(T.density)
		return TRUE
	if(!length(T.contents))
		return FALSE
	var/facing_dir = REVERSE_DIR(edge_dir)
	if(bridge_cache)
		var/cached = bridge_cache[T]
		if(cached)
			return !!(cached & (16 | facing_dir))
		var/bits = 32
		var/list/fulltile_tc = dmrun_fulltile_tc || dmrun_get_fulltile_typecache()
		for(var/atom/movable/AM as anything in T.contents)
			if(!AM.density || !AM.anchored || AM.step_x || AM.step_y)
				continue
			if(!istype(AM, /obj/structure) && !istype(AM, /obj/machinery))
				continue
			if(dmrun_is_directional_border(AM))
				bits |= (AM.dir & (NORTH|SOUTH|EAST|WEST))
				continue
			if(istype(AM, /obj/machinery/power/supermatter_crystal) || (AM._datum_components && AM._datum_components[/datum/component/supermatter_crystal]))
				continue
			if(fulltile_tc[AM.type])
				bits |= 16
				break
			var/list/spec = dmrun_get_base_footprint_spec(AM, FALSE)
			if(spec && spec[5])
				bits |= 16
				break
		bridge_cache[T] = bits
		return !!(bits & (16 | facing_dir))
	var/list/fulltile_tc = dmrun_fulltile_tc || dmrun_get_fulltile_typecache()
	for(var/atom/movable/AM as anything in T.contents)
		if(!AM.density || !AM.anchored || AM.step_x || AM.step_y)
			continue
		if(!istype(AM, /obj/structure) && !istype(AM, /obj/machinery))
			continue
		if(dmrun_is_directional_border(AM))
			if(AM.dir & facing_dir)
				return TRUE
			continue
		if(istype(AM, /obj/machinery/power/supermatter_crystal) || (AM._datum_components && AM._datum_components[/datum/component/supermatter_crystal]))
			continue
		if(fulltile_tc[AM.type])
			return TRUE
		var/list/spec = dmrun_get_base_footprint_spec(AM, FALSE)
		if(spec && spec[5])
			return TRUE
	return FALSE

/// Returns the unscaled base collision half-extent (in pixels) for atom A.
/proc/dmrun_base_half(atom/A)
	if(!A)
		return 10
	if(isturf(A))
		return 16
	if(isliving(A))
		var/mob/living/L = A
		if(L.bound_width > ICON_SIZE_X || L.bound_height > ICON_SIZE_Y)
			return round(max(L.bound_width, L.bound_height) * 0.5, 1)
		var/base_mob_size = initial(L.mob_size)
		var/mob_fallback = (base_mob_size <= MOB_SIZE_SMALL) ? 6 : ((base_mob_size >= MOB_SIZE_LARGE) ? 12 : 8)
		if(!ishuman(L))
			var/min_h = (base_mob_size <= MOB_SIZE_SMALL) ? 5 : ((base_mob_size >= MOB_SIZE_LARGE) ? 10 : 7)
			var/max_h = (base_mob_size <= MOB_SIZE_SMALL) ? 7 : ((base_mob_size >= MOB_SIZE_LARGE) ? 13 : 10)
			return dmrun_derive_alpha_half(L, min_h, max_h, TRUE, mob_fallback)
		return mob_fallback
	if(dmrun_is_directional_border(A))
		return 2
	var/list/fulltile_tc = dmrun_fulltile_tc || dmrun_get_fulltile_typecache()
	if(fulltile_tc[A.type])
		return 16
	var/list/base_tc = dmrun_base_footprint_tc || dmrun_get_base_footprint_typecache()
	var/list/spec = base_tc[A.type]
	if(spec)
		return round(((spec[3] - spec[1]) + (spec[4] - spec[2])) * 0.25, 1)
	if(istype(A, /obj/vehicle))
		return dmrun_derive_alpha_half(A, 9, 13, FALSE, 12)
	if(istype(A, /obj/machinery) || istype(A, /obj/structure))
		return dmrun_derive_alpha_half(A, 8, 13, FALSE, 12)
	return 10

/// Returns corridor/navigation collision AABB list(x1, y1, x2, y2) for atom A, or null.
/// Follows SS14 2.5D channel separation: living mobs use their lower-body ground footprint via dmrun_living_nav_box,
/// full-tile barriers use exact +-16px, directional borders use 2px edge slabs, and structures/machinery use
/// deterministic ground-base footprints (bridging shared seams when anchored next to solid neighbors).
/proc/dmrun_nav_box(atom/A, cx_override = null, cy_override = null, list/bridge_cache = null, is_border_override = null)
	if(!A)
		return null
	var/cx = isnum(cx_override) ? cx_override : dmrun_pixel_x(A)
	var/cy = isnum(cy_override) ? cy_override : dmrun_pixel_y(A)
	if(isnull(cx) || isnull(cy))
		return null
	if(isturf(A))
		return list(cx - 16, cy - 16, cx + 16, cy + 16)
	var/is_border = FALSE
	if(ismovable(A))
		var/atom/movable/M = A
		if(M.bound_width > ICON_SIZE_X || M.bound_height > ICON_SIZE_Y)
			var/bx0 = cx - 16 + M.bound_x
			var/by0 = cy - 16 + M.bound_y
			return list(bx0, by0, bx0 + M.bound_width, by0 + M.bound_height)
		is_border = isnull(is_border_override) ? dmrun_is_directional_border(M) : !!is_border_override
		if(is_border)
			// Thin 2px border slabs (14..16) leave a 28px clear passage inside 1-tile dual-railing
			// corridors (NORTH+SOUTH or EAST+WEST) so standing humans pass without proning while
			// swept AABB / ray checks still block crossing through the border from either side.
			switch(M.dir)
				if(NORTH)
					return list(cx - 16, cy + 14, cx + 16, cy + 16)
				if(SOUTH)
					return list(cx - 16, cy - 16, cx + 16, cy - 14)
				if(EAST)
					return list(cx + 14, cy - 16, cx + 16, cy + 16)
				if(WEST)
					return list(cx - 16, cy - 16, cx - 14, cy + 16)
				else
					// Match dmrun_pixel_boxes: diagonal decorative windows/windoors/flipped tables are non-colliding.
					if(!istype(M, /obj/structure/railing) && !istype(M, /obj/structure/firelock_frame/border_only))
						return null
					return list(cx - 16, cy - 16, cx + 16, cy + 16)
	if(isliving(A))
		return dmrun_living_nav_box(A, cx, cy)
	var/list/spec = dmrun_get_base_footprint_spec(A, FALSE)
	var/lx1 = spec[1]
	var/ly1 = spec[2]
	var/lx2 = spec[3]
	var/ly2 = spec[4]
	var/bridge_allowed = spec[5]
	var/matrix/XM = A.transform
	var/has_xf = XM && dmrun_transform_is_non_identity(XM)
	if(!has_xf && bridge_allowed && isnull(cx_override) && isnull(cy_override) && ismovable(A))
		var/atom/movable/AM_b = A
		if(AM_b.density && AM_b.anchored && !AM_b.step_x && !AM_b.step_y && isturf(AM_b.loc))
			var/turf/T_b = AM_b.loc
			if(T_b.x > 1 && dmrun_turf_has_solid_bridge_neighbor(locate(T_b.x - 1, T_b.y, T_b.z), WEST, bridge_cache))
				lx1 = -16
			if(T_b.x < world.maxx && dmrun_turf_has_solid_bridge_neighbor(locate(T_b.x + 1, T_b.y, T_b.z), EAST, bridge_cache))
				lx2 = 16
			if(T_b.y > 1 && dmrun_turf_has_solid_bridge_neighbor(locate(T_b.x, T_b.y - 1, T_b.z), SOUTH, bridge_cache))
				ly1 = -16
			if(T_b.y < world.maxy && dmrun_turf_has_solid_bridge_neighbor(locate(T_b.x, T_b.y + 1, T_b.z), NORTH, bridge_cache))
				ly2 = 16
	if(!has_xf)
		return list(cx + lx1, cy + ly1, cx + lx2, cy + ly2)
	var/list/raw_box
	if(dmrun_has_native_pixel_ops())
		raw_box = dmrun_native_atom_transform_box(A, lx1, ly1, lx2, ly2, 0, 256, cx, cy)
	else
		raw_box = dmrun_transform_aabb(cx, cy, lx1, ly1, lx2, ly2, XM, 256)
	if(!raw_box)
		return null
	return list(floor(raw_box[1]), floor(raw_box[2]), ceil(raw_box[3]), ceil(raw_box[4]))

/// Returns SS14-modeled unified ground-contact circle list(ccx, ccy, radius) for living mobs and sealed mechs,
/// or null for non-circular movables, multi-tile bound atoms, and buckled multi-rider composites (which use AABB sweep).
/// Standing 1x humans use list(cx, cy - 4.5, 9) (boots flush at south wall, head non-blocking in air, 14px corridor clearance).
/// Lying/prone 1x humans use centered list(cx, cy, 9) so knockdown/standup never embeds into walls.
/proc/dmrun_mob_circle(atom/A, cx_override = null, cy_override = null, ignore_buckled = FALSE)
	if(!A || (!isliving(A) && !istype(A, /obj/vehicle/sealed/mecha)))
		return null
	var/atom/movable/AM = A
	if(AM.bound_width > ICON_SIZE_X || AM.bound_height > ICON_SIZE_Y)
		return null
	if(!ignore_buckled && length(AM.buckled_mobs))
		return null
	var/cx = isnum(cx_override) ? cx_override : dmrun_pixel_x(AM)
	var/cy = isnum(cy_override) ? cy_override : dmrun_pixel_y(AM)
	if(isnull(cx) || isnull(cy))
		return null
	if(ishuman(AM))
		var/mob/living/carbon/human/H = AM
		var/matrix/HM = H.transform
		var/has_xf = HM && dmrun_transform_is_non_identity(HM)
		var/standing = (H.body_position == STANDING_UP && !H.lying_angle)
		if(!has_xf)
			return standing ? list(cx, cy - 4.5, 9, FALSE) : list(cx, cy, 9, FALSE)
		var/sx2 = HM.a * HM.a + HM.d * HM.d
		var/sy2 = HM.b * HM.b + HM.e * HM.e
		var/is_over = (sx2 > 1.5625) || (sy2 > 1.5625) || abs(HM.c) > 8 || abs(HM.f) > 8
		var/sx = sqrt(sx2)
		var/sy = sqrt(sy2)
		var/s = max(sx, sy)
		if(s <= 0.01)
			s = 1
		if(standing && abs(HM.b) < 0.01 && abs(HM.d) < 0.01)
			if(s <= 1)
				var/r_micro = clamp(9 * s, 3, 9)
				var/lim_m = max(0, r_micro - 1.5)
				var/oy_micro = clamp(-4.5 * s + max(HM.f * 0.25, -lim_m), -lim_m, lim_m)
				return list(cx + HM.c, cy + oy_micro, r_micro, is_over)
			if(HM.f > 0)
				// Bottom-anchored update_transform(): smoothly grow radius to 13.5px at 2.0x (clears 28px dual railings),
				// and scale giant footprints uncapped above 2.0x.
				var/r_mac = (s <= 2) ? clamp(9 + 4.5 * (s - 1), 9, 13.5) : clamp(13.5 + 7 * (s - 2), 13.5, 256)
				var/bot = -13.5 * s + HM.f
				var/oy_mac = bot + r_mac
				if(s <= 2)
					var/oy_lim = min(max(0, 14 - r_mac), max(0, r_mac - 2))
					oy_mac = clamp(oy_mac, -oy_lim, oy_lim)
				else
					oy_mac = clamp(oy_mac, -256, 256)
				return list(cx + HM.c, cy + oy_mac, r_mac, is_over)
			// Raw centered VV scale (s > 1 && HM.f <= 0)
			var/r_vv = clamp(9 * s, 3, 256)
			var/oy_vv = -4.5 * s + HM.f
			if(s <= 2 && abs(HM.f) < 1)
				var/lim_vv = max(0, r_vv - 2)
				oy_vv = clamp(oy_vv, -lim_vv, lim_vv)
			else
				oy_vv = clamp(oy_vv, -256, 256)
			return list(cx + HM.c, cy + oy_vv, r_vv, is_over)
		// Lying/prone or rotated human with transform: centered circle (zero wall-embedding on knockdown/standup).
		var/r_prone = clamp(9 * s, 3, 256)
		return list(cx + HM.c, cy + clamp(HM.f, -256, 256), r_prone, is_over)
	if(isliving(AM))
		var/mob/living/L = AM
		var/base_r = dmrun_base_half(L)
		var/matrix/LM = L.transform
		if(!LM || !dmrun_transform_is_non_identity(LM))
			return list(cx, cy, clamp(base_r, 3, 256), FALSE)
		var/lsx2 = LM.a * LM.a + LM.d * LM.d
		var/lsy2 = LM.b * LM.b + LM.e * LM.e
		var/l_over = (lsx2 > 1.5625) || (lsy2 > 1.5625) || abs(LM.c) > 8 || abs(LM.f) > 8
		var/lsx = sqrt(lsx2)
		var/lsy = sqrt(lsy2)
		var/ls = max(lsx, lsy)
		if(ls <= 0.01)
			ls = 1
		var/lr = clamp(base_r * ls, 3, 256)
		var/l_standing = (L.body_position == STANDING_UP && !L.lying_angle)
		var/l_oy = LM.f
		if(l_standing && LM.f > 0 && abs(LM.b) < 0.01 && abs(LM.d) < 0.01)
			l_oy = clamp(-base_r * ls + LM.f + lr, -256, 256)
		else if(l_standing && ls <= 1 && abs(LM.b) < 0.01 && abs(LM.d) < 0.01)
			l_oy = LM.f * 0.25
		else
			l_oy = clamp(LM.f, -256, 256)
		if(l_standing && ls <= 2)
			var/l_lim = max(0, lr - ((lr >= 4) ? 2 : 1.5))
			l_oy = clamp(l_oy, -l_lim, l_lim)
		return list(cx + LM.c, cy + l_oy, lr, l_over)
	if(istype(AM, /obj/vehicle/sealed/mecha))
		var/matrix/MM = AM.transform
		if(!MM || !dmrun_transform_is_non_identity(MM))
			return list(cx, cy, 12, FALSE)
		var/msx2 = MM.a * MM.a + MM.d * MM.d
		var/msy2 = MM.b * MM.b + MM.e * MM.e
		var/m_over = (msx2 > 1.5625) || (msy2 > 1.5625) || abs(MM.c) > 8 || abs(MM.f) > 8
		var/msx = sqrt(msx2)
		var/msy = sqrt(msy2)
		var/ms = max(msx, msy)
		if(ms <= 0.01)
			ms = 1
		var/mr = clamp(12 * ms, 4, 256)
		return list(cx + MM.c, cy + clamp(MM.f, -256, 256), mr, m_over)
	return null

/// Returns SS14-style 2.5D ground-contact navigation AABB list(x1, y1, x2, y2) for a /mob/living (integer-quantized outward),
/// derived directly from the unified dmrun_mob_circle() ground channel ([-9,-14,+9,+5] standing 1x, [-9,-9,+9,+9] lying 1x).
/proc/dmrun_living_nav_box(mob/living/L, cx_override = null, cy_override = null)
	if(!L)
		return null
	var/cx = isnum(cx_override) ? cx_override : dmrun_pixel_x(L)
	var/cy = isnum(cy_override) ? cy_override : dmrun_pixel_y(L)
	if(isnull(cx) || isnull(cy))
		return null
	if(L.bound_width > ICON_SIZE_X || L.bound_height > ICON_SIZE_Y)
		var/bx0 = cx - 16 + L.bound_x
		var/by0 = cy - 16 + L.bound_y
		return list(bx0, by0, bx0 + L.bound_width, by0 + L.bound_height)
	var/list/C = dmrun_mob_circle(L, cx, cy, TRUE)
	if(!C)
		return null
	return list(floor(C[1] - C[3]), floor(C[2] - C[3]), ceil(C[1] + C[3]), ceil(C[2] + C[3]))

/// Returns list(x1, y1, x2, y2) world-pixel navigation AABB for atom A (backwards-compatible alias for dmrun_nav_box).
/proc/dmrun_pixel_box(atom/A, cx_override = null, cy_override = null)
	return dmrun_nav_box(A, cx_override, cy_override)

/// Returns navigation AABB of AM unioned with the dmrun_nav_box of every buckled mob on AM
/// (shifted by candidate displacement when cx_override/cy_override are supplied).
/proc/dmrun_composite_nav_box(atom/movable/AM, cx_override = null, cy_override = null)
	if(!AM)
		return null
	var/list/base_box = dmrun_nav_box(AM, cx_override, cy_override)
	if(!base_box || !ismovable(AM) || !length(AM.buckled_mobs))
		return base_box
	var/cur_cx = dmrun_pixel_x(AM)
	var/cur_cy = dmrun_pixel_y(AM)
	if(isnull(cur_cx) || isnull(cur_cy))
		return base_box
	var/shift_x = isnum(cx_override) ? (cx_override - cur_cx) : 0
	var/shift_y = isnum(cy_override) ? (cy_override - cur_cy) : 0
	var/x1 = base_box[1]
	var/y1 = base_box[2]
	var/x2 = base_box[3]
	var/y2 = base_box[4]
	for(var/mob/rider as anything in AM.buckled_mobs)
		if(!rider || QDELETED(rider))
			continue
		var/rcx = dmrun_pixel_x(rider)
		var/rcy = dmrun_pixel_y(rider)
		if(isnull(rcx) || isnull(rcy))
			continue
		var/list/rbox = dmrun_nav_box(rider, rcx + shift_x, rcy + shift_y)
		if(!rbox)
			continue
		if(rbox[1] < x1)
			x1 = rbox[1]
		if(rbox[2] < y1)
			y1 = rbox[2]
		if(rbox[3] > x2)
			x2 = rbox[3]
		if(rbox[4] > y2)
			y2 = rbox[4]
	return list(x1, y1, x2, y2)

/// Returns TRUE if mover (using its true 2.5D circle collider for living mobs/mechs, or nav AABB for non-circular movables,
/// plus every buckled rider's circle/nav box) shifted by (shift_x, shift_y) and expanded by pad overlaps target_box.
/proc/dmrun_mover_contacts_aabb(atom/movable/mover, list/target_box, shift_x = 0, shift_y = 0, pad = 0)
	if(!mover || !target_box)
		return FALSE
	var/cx = dmrun_pixel_x(mover)
	var/cy = dmrun_pixel_y(mover)
	if(isnull(cx) || isnull(cy))
		return FALSE
	var/tx1 = target_box[1]
	var/ty1 = target_box[2]
	var/tx2 = target_box[3]
	var/ty2 = target_box[4]
	var/list/mc = dmrun_mob_circle(mover, cx + shift_x, cy + shift_y, TRUE)
	if(mc)
		if(dmrun_circle_overlaps_aabb(mc[1], mc[2], mc[3] + pad, tx1, ty1, tx2, ty2))
			return TRUE
	else
		var/list/mbox = dmrun_nav_box(mover, cx + shift_x, cy + shift_y)
		if(mbox && (mbox[1] - pad < tx2 && mbox[3] + pad > tx1 && mbox[2] - pad < ty2 && mbox[4] + pad > ty1))
			return TRUE
	if(length(mover.buckled_mobs))
		for(var/mob/rider as anything in mover.buckled_mobs)
			if(!rider || QDELETED(rider))
				continue
			var/rcx = dmrun_pixel_x(rider)
			var/rcy = dmrun_pixel_y(rider)
			if(isnull(rcx) || isnull(rcy))
				continue
			var/list/rc = dmrun_mob_circle(rider, rcx + shift_x, rcy + shift_y, TRUE)
			if(rc)
				if(dmrun_circle_overlaps_aabb(rc[1], rc[2], rc[3] + pad, tx1, ty1, tx2, ty2))
					return TRUE
			else
				var/list/rbox = dmrun_nav_box(rider, rcx + shift_x, rcy + shift_y)
				if(rbox && (rbox[1] - pad < tx2 && rbox[3] + pad > tx1 && rbox[2] - pad < ty2 && rbox[4] + pad > ty1))
					return TRUE
	return FALSE

/// Returns combat hurtbox / visual interaction AABB list(x1, y1, x2, y2) for atom A (up to 512px half-extent).
/// SS14-modeled 2.5D separation:
/// - Full-tile barriers (walls, doors, fulltile windows, grilles, fences, forcefields) ALWAYS use sealed +-16px.
/// - Directional borders use their exact 2px edge slab.
/// - Humans keep their full upright/rotated body [-7,-14,+7,+12] (head+chest+legs) for shots, throws, and zone bias.
/// - Normal 1-tile structures/machinery/mobs use deterministic geometric hurtboxes (immune to icon_state flicker and glow halos).
/// - Truly oversized / multi-tile irregular sprites (64x64/96x96 bosses, scaled giants) keep tight sprite-alpha visual bounds.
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
	var/list/fulltile_tc = dmrun_fulltile_tc || dmrun_get_fulltile_typecache()
	if(fulltile_tc[A.type])
		var/matrix/FTM = A.transform
		if(!FTM || !dmrun_transform_is_non_identity(FTM))
			return list(cx - 16, cy - 16, cx + 16, cy + 16)
		if(use_native)
			return dmrun_native_atom_transform_box(A, -16, -16, 16, 16, 0, 512, cx, cy)
		return dmrun_transform_aabb(cx, cy, -16, -16, 16, 16, FTM, 512)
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
	// Truly oversized / multi-tile irregular sprites (64x64/96x96 bosses, >1.25x transformed giants) use tight alpha bounds,
	// excluding deterministic base_footprint_tc specs (supermatter, tables, closets, crates, vehicles, etc.) even when scaled.
	var/list/base_tc = dmrun_base_footprint_tc || dmrun_get_base_footprint_typecache()
	if(ismovable(A) && dmrun_is_truly_oversized(A) && !base_tc[A.type] && !istype(A, /obj/machinery/power/supermatter_crystal) && !istype(A, /obj/vehicle/sealed/car/speedwagon) && !istype(A, /obj/energy_ball) && A.icon && A.icon_state)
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
	// Normal 1-tile non-human living mobs: deterministic type-cached geometric body box.
	if(isliving(A))
		var/mhalf = dmrun_base_half(A)
		var/mly1 = (mhalf > 14) ? -14 : -mhalf
		if(use_native)
			return dmrun_native_atom_transform_box(A, -mhalf, mly1, mhalf, mhalf, 1, 512, cx, cy)
		var/mpx = A.pixel_x + A.pixel_w
		var/mpy = A.pixel_y + A.pixel_z
		var/matrix/MM = A.transform
		return dmrun_transform_aabb(cx + mpx, cy + mpy, -mhalf, mly1, mhalf, mhalf, istype(MM) ? MM : null, 512)
	// Normal 1-tile structures, machinery, supermatter, vehicles, and items: deterministic geometric hurtbox.
	var/list/spec = dmrun_get_base_footprint_spec(A)
	var/hx1 = spec[1]
	var/hy1 = spec[2]
	var/hx2 = spec[3]
	var/hy2 = spec[6]
	var/inc_px = (istype(A, /obj/vehicle/sealed/car/speedwagon) || istype(A, /obj/energy_ball)) ? 0 : 1
	if(use_native)
		return dmrun_native_atom_transform_box(A, hx1, hy1, hx2, hy2, inc_px, 512, cx, cy)
	var/px = inc_px ? (A.pixel_x + A.pixel_w) : 0
	var/py = inc_px ? (A.pixel_y + A.pixel_z) : 0
	var/matrix/FM = A.transform
	return dmrun_transform_aabb(cx + px, cy + py, hx1, hy1, hx2, hy2, istype(FM) ? FM : null, 512)

/// Alias for dmrun_visual_box (full transformed visual body AABB for combat, AoE, and interactions).
/proc/dmrun_body_box(atom/A, cx_override = null, cy_override = null)
	return dmrun_visual_box(A, cx_override, cy_override)

/// Returns unified 2.5D ground-contact / foot footprint AABB list(x1, y1, x2, y2) for atom A.
/// Living mobs share a single unified ground channel with dmrun_living_nav_box() (zero Y-inversion across doors, fire, acid, chasms, and traps).
/proc/dmrun_foot_box(atom/A, cx_override = null, cy_override = null)
	if(!A)
		return null
	if(isliving(A))
		return dmrun_living_nav_box(A, cx_override, cy_override)
	return dmrun_nav_box(A, cx_override, cy_override)

/// Returns user's melee/interaction reach in pixels, scaled by explicit living mob resize/transform size.
/// Non-player AI mobs use a tighter 46px base reach (1.44 tiles, covering 32px cardinal and 45.25px diagonal
/// 1-tile centers) without inflating for natural multi-tile/wide sprites (54x32 goliaths, 64x64/96x96 megafauna),
/// while players keep 56px ergonomic reach and explicit macro/micro resize scaling.
/proc/dmrun_reach_px(atom/user)
	if(!isliving(user))
		return DMRUN_MELEE_REACH_PX
	var/base_reach = dmrun_is_ai_mob(user) ? 46 : DMRUN_MELEE_REACH_PX
	var/size = dmrun_mob_resize_scale(user)
	if(!isnum(size) || size <= 0)
		return base_reach
	if(size < 1)
		return clamp(round(base_reach * (0.5 + 0.5 * clamp(size, 0.25, 1)), 1), 36, base_reach)
	return clamp(round(base_reach * min(size, 2.5), 1), base_reach, 112)

/// Pixel-aware backstab / behind check generalizing vanilla's 3-tile rear cone across sub-tile seams.
/proc/dmrun_check_behind(atom/source, atom/target)
	if(!source || !target)
		return FALSE
	var/turf/source_turf = get_turf(source)
	var/turf/target_turf = get_turf(target)
	if(!source_turf || !target_turf || source_turf.z != target_turf.z)
		return FALSE
	var/dx = dmrun_pixel_dx(target, source)
	var/dy = dmrun_pixel_dy(target, source)
	if(isnull(dx) || isnull(dy))
		return FALSE
	if(abs(dx) <= 4 && abs(dy) <= 4)
		return TRUE
	var/tdir = target.dir
	if((tdir & EAST) && dx <= -4)
		return TRUE
	if((tdir & WEST) && dx >= 4)
		return TRUE
	if((tdir & NORTH) && dy <= -4)
		return TRUE
	if((tdir & SOUTH) && dy >= 4)
		return TRUE
	return FALSE

/// Returns a list of 1 AABB (or 2 cardinal edge slabs for diagonal ON_BORDER_1 objects) for true L-shape checks.
/proc/dmrun_pixel_boxes(atom/A, cx_override = null, cy_override = null, list/bridge_cache = null, is_border_override = null)
	if(!A)
		return null
	var/is_border = isnull(is_border_override) ? (ismovable(A) && dmrun_is_directional_border(A)) : !!is_border_override
	if(is_border)
		var/atom/movable/M = A
		if(M.bound_width <= ICON_SIZE_X && M.bound_height <= ICON_SIZE_Y)
			var/cx = isnum(cx_override) ? cx_override : dmrun_pixel_x(M)
			var/cy = isnum(cy_override) ? cy_override : dmrun_pixel_y(M)
			if(isnull(cx) || isnull(cy))
				return null
			switch(M.dir)
				if(NORTH)
					return list(list(cx - 16, cy + 14, cx + 16, cy + 16))
				if(SOUTH)
					return list(list(cx - 16, cy - 16, cx + 16, cy - 14))
				if(EAST)
					return list(list(cx + 14, cy - 16, cx + 16, cy + 16))
				if(WEST)
					return list(list(cx - 16, cy - 16, cx - 14, cy + 16))
			if((M.dir & (NORTH|SOUTH)) && (M.dir & (EAST|WEST)))
				// Only bitmask corner borders (railings, corner border-only firedoors) block cardinal movement on diagonal dirs;
				// exact-match directional windows/windoors/flipped tables with diagonal dir (5/6/9/10) are non-colliding decorative corner posts in SS13.
				if(!istype(M, /obj/structure/railing) && !istype(M, /obj/structure/firelock_frame/border_only))
					return null
				var/list/ns_slab = (M.dir & NORTH) ? list(cx - 16, cy + 14, cx + 16, cy + 16) : list(cx - 16, cy - 16, cx + 16, cy - 14)
				var/list/ew_slab = (M.dir & EAST) ? list(cx + 14, cy - 16, cx + 16, cy + 16) : list(cx - 16, cy - 16, cx - 14, cy + 16)
				return list(ns_slab, ew_slab)
			if(!istype(M, /obj/structure/railing) && !istype(M, /obj/structure/firelock_frame/border_only))
				return null
			return list(list(cx - 16, cy - 16, cx + 16, cy + 16))
	var/list/single = dmrun_nav_box(A, cx_override, cy_override, bridge_cache, is_border)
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
	if(dmrun_has_native_pixel_ops_v5())
		return dmrun_native_ray_aabb(x0, y0, x1, y1, x_min, y_min, x_max, y_max)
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
		var/dl2 = x0 - x_min
		var/dr2 = x_max - x0
		var/db2 = y0 - y_min
		var/dt2 = y_max - y0
		var/m2 = min(dl2, dr2, db2, dt2)
		if(m2 == dl2)
			nx = -1
		else if(m2 == dr2)
			nx = 1
		else if(m2 == db2)
			ny = -1
		else
			ny = 1
	return list(t_min, x0 + dx * t_min, y0 + dy * t_min, nx, ny)

/// Liang-Barsky 2D segment-vs-AABB intersection for t in [0, 1]. Returns list(t, hx, hy) on hit, or null on miss.
/proc/dmrun_ray_aabb_hit(x0, y0, x1, y1, x_min, y_min, x_max, y_max)
	var/list/hit = dmrun_ray_aabb_hit_normal(x0, y0, x1, y1, x_min, y_min, x_max, y_max)
	return hit ? list(hit[1], hit[2], hit[3]) : null

/// Tests segment (x0, y0) -> (x1, y1) against target with exact face normal; returns list(t, hx, hy, nx, ny) or null.
/// SS14-modeled 2.5D raycast:
/// - Directional borders & full-tile barriers ALWAYS intersect exact geometric AABBs (zero sprite-alpha seam leaks).
/// - Normal 1-tile structures, machinery, supermatter, humans, and standard mobs intersect deterministic geometric hurtboxes.
/// - Per-pixel sprite-alpha raycasting (dmrun_native_sprite_ray_hit / pure-DM march) is restricted strictly to truly
///   oversized/irregular sprites (64x64/96x96 megafauna/bosses, >1.25x transformed giants) so rays miss transparent corners.
/proc/dmrun_ray_hits_atom_normal(x0, y0, x1, y1, atom/target, pad = 2, use_visual = TRUE)
	if(!target)
		return null
	var/is_border = dmrun_is_directional_border(target)
	var/list/fulltile_tc = dmrun_fulltile_tc || dmrun_get_fulltile_typecache()
	var/is_fulltile = !is_border && (isturf(target) || fulltile_tc[target.type])
	if(use_visual && !is_border && !is_fulltile)
		var/list/base_tc = dmrun_base_footprint_tc || dmrun_get_base_footprint_typecache()
		var/truly_oversized = ismovable(target) && !ishuman(target) && dmrun_is_truly_oversized(target) \
			&& !base_tc[target.type] \
			&& !istype(target, /obj/machinery/power/supermatter_crystal) \
			&& !istype(target, /obj/vehicle/sealed/car/speedwagon) \
			&& !istype(target, /obj/energy_ball)
		if(truly_oversized && dmrun_has_native_pixel_ops() && target.icon && target.icon_state)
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
		if(truly_oversized && target.icon && target.icon_state && dmrun_is_oversized_transform(target) && icon_exists(target.icon, target.icon_state))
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
/// Checks dense turfs, 2px ON_BORDER_1 slabs, and dense /obj obstacles (respecting pass_flags).
/proc/dmrun_pixel_ray_clear(x0, y0, x1, y1, z, atom/target = null, atom/movable/mover = null, pass_flags = NONE)
	if(isnull(x0) || isnull(y0) || isnull(x1) || isnull(y1) || !z || z < 1 || z > world.maxz)
		return FALSE
	var/turf/target_turf = target ? get_turf(target) : null
	var/turf/mover_turf = mover ? get_turf(mover) : null
	var/target_wall_mounted = target && !isturf(target) && (abs(target.pixel_x) >= 20 || abs(target.pixel_y) >= 20)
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
	var/list/nondense_tc = dmrun_get_nondense_blocker_typecache()
	var/list/oversized_atoms = !mover_phasing ? dmrun_get_oversized_atoms(z, min(cur_x, end_x), min(cur_y, end_y), max(cur_x, end_x), max(cur_y, end_y), 1) : null
	var/list/visited_turfs = length(oversized_atoms) ? list() : null
	var/ray_approach_dir = (abs(dx) >= abs(dy)) ? (dx > 0 ? WEST : EAST) : (dy > 0 ? SOUTH : NORTH)

	for(var/iter = 0; iter < max_steps; iter++)
		var/turf/T = locate(cur_x, cur_y, z)
		if(!T)
			return FALSE
		if(visited_turfs)
			visited_turfs[T] = TRUE
		var/at_end = (cur_x == end_x && cur_y == end_y)
		if(!mover_phasing)
			if(T.density && T != target && T != target_turf && T != mover_turf && !(at_end && target_wall_mounted))
				return FALSE
			var/is_endpoint_turf = (T == mover_turf || T == target_turf)
			var/t_cx = (T.x - 1) * ICON_SIZE_X
			var/t_cy = (T.y - 1) * ICON_SIZE_Y
			for(var/obj/O in T.contents)
				if(O == target || O == mover)
					continue
				var/is_nondense_blk = (!O.density && nondense_tc[O.type])
				if(!O.density && !is_nondense_blk)
					continue
				if(pass_flags && (O.pass_flags_self & pass_flags))
					continue
				if((pass_flags & PASSTABLE) && istype(O, /obj/structure/railing))
					continue
				if((pass_flags & PASSGLASS) && !O.opacity && (istype(O, /obj/machinery/door) || istype(O, /obj/structure/window)))
					continue
				var/is_border = dmrun_is_directional_border(O)
				if(mover)
					var/check_dir = is_border ? O.dir : (get_dir(O, mover) || ray_approach_dir)
					if(dmrun_can_pass_fast(O, mover, check_dir))
						continue
				else if(is_nondense_blk && istype(O, /obj/structure/stairs))
					var/obj/structure/stairs/ST = O
					if(!ST.isTerminator())
						continue
				var/list/oboxes = dmrun_pixel_boxes(O)
				if(!oboxes)
					continue
				for(var/list/obox as anything in oboxes)
					if(is_endpoint_turf)
						if(!is_border)
							if(T == mover_turf && x0 >= obox[1] && x0 <= obox[3] && y0 >= obox[2] && y0 <= obox[4])
								continue
							if(T == target_turf && x1 >= obox[1] && x1 <= obox[3] && y1 >= obox[2] && y1 <= obox[4])
								continue
						else
							var/is_h_slab = (obox[4] - obox[2]) <= 4
							if(T == target_turf && x1 >= obox[1] && x1 <= obox[3] && y1 >= obox[2] && y1 <= obox[4])
								if(is_h_slab ? ((obox[2] > t_cy) ? (y0 <= obox[4]) : (y0 >= obox[2])) : ((obox[1] > t_cx) ? (x0 <= obox[3]) : (x0 >= obox[1])))
									continue
							if(T == mover_turf && x0 >= obox[1] && x0 <= obox[3] && y0 >= obox[2] && y0 <= obox[4])
								if(is_h_slab ? ((obox[2] > t_cy) ? (y1 <= obox[4]) : (y1 >= obox[2])) : ((obox[1] > t_cx) ? (x1 <= obox[3]) : (x1 >= obox[1])))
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
	// Check oversized transformed dense / non-dense /obj blockers whose center turf was outside the traversed DDA cells.
	if(length(oversized_atoms))
		var/ray_x1 = min(x0, x1)
		var/ray_y1 = min(y0, y1)
		var/ray_x2 = max(x0, x1)
		var/ray_y2 = max(y0, y1)
		for(var/atom/movable/OM as anything in oversized_atoms)
			if(!isobj(OM) || OM == target || OM == mover || QDELETED(OM) || !isturf(OM.loc) || OM.z != z)
				continue
			var/om_nondense = (!OM.density && nondense_tc[OM.type])
			if(!OM.density && !om_nondense)
				continue
			if(visited_turfs && visited_turfs[OM.loc])
				continue
			if(pass_flags && (OM.pass_flags_self & pass_flags))
				continue
			if((pass_flags & PASSTABLE) && istype(OM, /obj/structure/railing))
				continue
			if((pass_flags & PASSGLASS) && !OM.opacity && (istype(OM, /obj/machinery/door) || istype(OM, /obj/structure/window)))
				continue
			var/om_is_border = dmrun_is_directional_border(OM)
			if(mover)
				var/om_dir = om_is_border ? OM.dir : (get_dir(OM, mover) || ray_approach_dir)
				if(dmrun_can_pass_fast(OM, mover, om_dir))
					continue
			var/list/om_boxes = dmrun_pixel_boxes(OM)
			if(!om_boxes)
				continue
			for(var/list/obox as anything in om_boxes)
				if(ray_x2 < obox[1] || ray_x1 > obox[3] || ray_y2 < obox[2] || ray_y1 > obox[4])
					continue
				if(!om_is_border)
					if(x0 >= obox[1] && x0 <= obox[3] && y0 >= obox[2] && y0 <= obox[4])
						continue
					if(x1 >= obox[1] && x1 <= obox[3] && y1 >= obox[2] && y1 <= obox[4])
						continue
				if(dmrun_ray_aabb_hit_normal(x0, y0, x1, y1, obox[1], obox[2], obox[3], obox[4]))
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
	var/min_tx = max(1, T0.x - tile_rad)
	var/min_ty = max(1, T0.y - tile_rad)
	var/max_tx = min(world.maxx, T0.x + tile_rad)
	var/max_ty = min(world.maxy, T0.y + tile_rad)
	var/list/scan_turfs = block(min_tx, min_ty, T0.z, max_tx, max_ty, T0.z)
	var/list/candidates = list()
	for(var/turf/T as anything in scan_turfs)
		for(var/mob/living/L in T.contents)
			if(L == origin || QDELETED(L) || seen[L])
				continue
			seen[L] = TRUE
			candidates += L
	var/ov_min_tx = min_tx
	var/ov_min_ty = min_ty
	var/ov_max_tx = max_tx
	var/ov_max_ty = max_ty
	if(!isturf(origin) && dmrun_is_oversized_transform(origin))
		var/list/obox = dmrun_visual_box(origin)
		if(obox)
			ov_min_tx = min(ov_min_tx, max(1, floor((obox[1] - radius_px + 16) / ICON_SIZE_X) + 1))
			ov_min_ty = min(ov_min_ty, max(1, floor((obox[2] - radius_px + 16) / ICON_SIZE_Y) + 1))
			ov_max_tx = max(ov_max_tx, min(world.maxx, floor((obox[3] + radius_px + 16) / ICON_SIZE_X) + 1))
			ov_max_ty = max(ov_max_ty, min(world.maxy, floor((obox[4] + radius_px + 16) / ICON_SIZE_Y) + 1))
	var/list/oversized = dmrun_get_oversized_atoms(T0.z, ov_min_tx, ov_min_ty, ov_max_tx, ov_max_ty, 0)
	if(length(oversized))
		for(var/atom/movable/AM as anything in oversized)
			if(!isliving(AM) || AM == origin || QDELETED(AM) || !isturf(AM.loc) || AM.z != T0.z || seen[AM])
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
/// Returns TRUE if leaving is executing a pixel-sweep-verified step whose composite destination box clears border_obj.
/proc/dmrun_border_exit_clear(atom/movable/leaving, atom/border_obj)
	if(!leaving || !border_obj || !leaving.dmrun_pixel_step_verified || !leaving.dmrun_step_destination)
		return FALSE
	var/dest_cx = (leaving.dmrun_step_destination.x - 1) * ICON_SIZE_X + leaving.dmrun_step_x
	var/dest_cy = (leaving.dmrun_step_destination.y - 1) * ICON_SIZE_Y + leaving.dmrun_step_y
	var/list/dest_box = dmrun_composite_nav_box(leaving, dest_cx, dest_cy)
	return !!(dest_box && !dmrun_box_hits_atom(dest_box, border_obj))

/// Scans dynamically around door_atom's nav box (including multi-tile filler & scaled doors) plus oversized atoms on z,
/// returning movables whose nav box (or dmrun_foot_box for living mobs when foot_only is TRUE) overlaps the door box(es) adjusted by pad.
/proc/dmrun_atoms_overlapping_door(atom/door_atom, pad = -1, foot_only = FALSE)
	var/list/results = list()
	if(!door_atom || QDELETED(door_atom))
		return results
	var/turf/door_turf = get_turf(door_atom)
	if(!door_turf)
		return results
	var/list/door_boxes = dmrun_pixel_boxes(door_atom)
	if(!door_boxes)
		return results
	door_boxes = door_boxes.Copy()
	var/atom/filler_obj = null
	if(istype(door_atom, /obj/machinery/door))
		var/obj/machinery/door/D = door_atom
		if(D.filler && !QDELETED(D.filler) && isturf(D.filler.loc))
			filler_obj = D.filler
			var/list/fboxes = dmrun_pixel_boxes(filler_obj)
			if(fboxes)
				door_boxes += fboxes
	var/env_x1 = door_boxes[1][1]
	var/env_y1 = door_boxes[1][2]
	var/env_x2 = door_boxes[1][3]
	var/env_y2 = door_boxes[1][4]
	for(var/list/dbox as anything in door_boxes)
		if(dbox[1] < env_x1)
			env_x1 = dbox[1]
		if(dbox[2] < env_y1)
			env_y1 = dbox[2]
		if(dbox[3] > env_x2)
			env_x2 = dbox[3]
		if(dbox[4] > env_y2)
			env_y2 = dbox[4]
	var/extra_pad = max(0, pad) + 48
	var/min_tx = clamp(floor((env_x1 - extra_pad + 16) / ICON_SIZE_X) + 1, max(1, door_turf.x - 10), min(world.maxx, door_turf.x + 10))
	var/min_ty = clamp(floor((env_y1 - extra_pad + 16) / ICON_SIZE_Y) + 1, max(1, door_turf.y - 10), min(world.maxy, door_turf.y + 10))
	var/max_tx = clamp(floor((env_x2 + extra_pad + 16) / ICON_SIZE_X) + 1, max(1, door_turf.x - 10), min(world.maxx, door_turf.x + 10))
	var/max_ty = clamp(floor((env_y2 + extra_pad + 16) / ICON_SIZE_Y) + 1, max(1, door_turf.y - 10), min(world.maxy, door_turf.y + 10))
	var/list/seen_movables = list()
	var/list/scan_turfs = block(min_tx, min_ty, door_turf.z, max_tx, max_ty, door_turf.z)
	for(var/turf/T as anything in scan_turfs)
		for(var/atom/movable/M as anything in T.contents)
			if(M == door_atom || M == filler_obj || QDELETED(M) || seen_movables[M])
				continue
			seen_movables[M] = TRUE
			var/list/mbox = (foot_only && isliving(M)) ? dmrun_foot_box(M) : dmrun_composite_nav_box(M)
			if(!mbox)
				continue
			for(var/list/dbox as anything in door_boxes)
				var/span_x = dbox[3] - dbox[1]
				var/span_y = dbox[4] - dbox[2]
				var/pad_x = (pad < 0) ? ((span_x <= 4) ? 0 : max(pad, -max(0, (span_x - 2) * 0.5))) : pad
				var/pad_y = (pad < 0) ? ((span_y <= 4) ? 0 : max(pad, -max(0, (span_y - 2) * 0.5))) : pad
				var/dx1 = dbox[1] - pad_x
				var/dy1 = dbox[2] - pad_y
				var/dx2 = dbox[3] + pad_x
				var/dy2 = dbox[4] + pad_y
				if(dx1 < dx2 && dy1 < dy2 && dx1 < mbox[3] && dx2 > mbox[1] && dy1 < mbox[4] && dy2 > mbox[2])
					results += M
					break
	var/list/oversized = dmrun_get_oversized_atoms(door_turf.z, min_tx, min_ty, max_tx, max_ty, 0)
	if(length(oversized))
		for(var/atom/movable/OM as anything in oversized)
			if(OM == door_atom || OM == filler_obj || QDELETED(OM) || seen_movables[OM] || !isturf(OM.loc) || OM.z != door_turf.z)
				continue
			seen_movables[OM] = TRUE
			var/list/ombox = (foot_only && isliving(OM)) ? dmrun_foot_box(OM) : dmrun_composite_nav_box(OM)
			if(!ombox)
				continue
			for(var/list/dbox as anything in door_boxes)
				var/ospan_x = dbox[3] - dbox[1]
				var/ospan_y = dbox[4] - dbox[2]
				var/opad_x = (pad < 0) ? ((ospan_x <= 4) ? 0 : max(pad, -max(0, (ospan_x - 2) * 0.5))) : pad
				var/opad_y = (pad < 0) ? ((ospan_y <= 4) ? 0 : max(pad, -max(0, (ospan_y - 2) * 0.5))) : pad
				var/dx1 = dbox[1] - opad_x
				var/dy1 = dbox[2] - opad_y
				var/dx2 = dbox[3] + opad_x
				var/dy2 = dbox[4] + opad_y
				if(dx1 < dx2 && dy1 < dy2 && dx1 < ombox[3] && dx2 > ombox[1] && dy1 < ombox[4] && dy2 > ombox[2])
					results += OM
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
		var/reach_px = DMRUN_MELEE_REACH_PX
		if(isliving(user))
			reach_px = max(reach_px, dmrun_reach_px(user))
		if(isliving(source))
			reach_px = max(reach_px, dmrun_reach_px(source))
		return dmrun_pixel_dist(source, user) <= reach_px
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
		if(given_range == 1)
			var/reach_px = DMRUN_MELEE_REACH_PX
			if(isliving(source))
				reach_px = max(reach_px, dmrun_reach_px(source))
			if(isliving(other))
				reach_px = max(reach_px, dmrun_reach_px(other))
			return dmrun_pixel_dist(source, other) <= reach_px
		return dmrun_pixel_dist_tiles(source, other) <= given_range + 0.5
	return get_dist(T1, T2) <= given_range

/// Returns mover's ground-contact footprint AABB for floor hazard checks
/// (dmrun_foot_box inset 1px when span >= 14 for standing living mobs, dmrun_body_box for lying living mobs, transformed nav box for non-living).
/proc/dmrun_mover_hazard_box(atom/movable/mover, cx_override = null, cy_override = null)
	if(!mover)
		return null
	if(isliving(mover))
		var/mob/living/L = mover
		if(L.body_position == LYING_DOWN || L.lying_angle)
			return dmrun_body_box(L, cx_override, cy_override)
		var/list/fbox = dmrun_foot_box(L, cx_override, cy_override)
		if(fbox && (fbox[3] - fbox[1]) >= 14 && (fbox[4] - fbox[2]) >= 14)
			return list(fbox[1] + 1, fbox[2] + 1, fbox[3] - 1, fbox[4] - 1)
		return fbox
	var/cx = isnum(cx_override) ? cx_override : dmrun_pixel_x(mover)
	var/cy = isnum(cy_override) ? cy_override : dmrun_pixel_y(mover)
	if(isnull(cx) || isnull(cy))
		return null
	var/raw_px = mover.pixel_x + mover.pixel_w
	var/raw_py = mover.pixel_y + mover.pixel_z
	var/px = clamp(raw_px, -16, 16)
	var/py = clamp(raw_py, -16, 16)
	var/use_native = dmrun_has_native_pixel_ops() && (px == raw_px && py == raw_py)
	var/half = dmrun_base_half(mover)
	if(use_native)
		return dmrun_native_atom_transform_box(mover, -half, -half, half, half, 1, 512, cx, cy)
	var/matrix/MM = mover.transform
	return dmrun_transform_aabb(cx + px, cy + py, -half, -half, half, half, istype(MM) ? MM : null, 512)

/// Tests whether mover_box contacts a floor hazard.
/// Normal 1x floor hazards use deterministic geometric AABB + SS14 StepTrigger minimum-overlap area (immune to sprite-alpha flicker/grazes).
/// Per-pixel sprite-alpha overlap (dmrun_native_sprite_box_overlap / pure-DM GetPixel) is reserved strictly for truly oversized transformed hazards.
/proc/dmrun_box_hits_hazard(list/mover_box, atom/hazard, radius_px = 10)
	if(!mover_box || !hazard)
		return FALSE
	var/hx = dmrun_pixel_x(hazard)
	var/hy = dmrun_pixel_y(hazard)
	if(isnull(hx) || isnull(hy))
		return FALSE
	if(isturf(hazard))
		return dmrun_boxes_overlap(mover_box, list(hx - 16, hy - 16, hx + 16, hy + 16))
	var/is_oversized = ismovable(hazard) && dmrun_is_truly_oversized(hazard)
	if(!is_oversized || istype(hazard, /obj/structure/tripwire))
		var/gpx = hazard.pixel_x + hazard.pixel_w
		var/gpy = hazard.pixel_y + hazard.pixel_z
		var/matrix/GM = hazard.transform
		var/list/hbox = (GM && dmrun_transform_is_non_identity(GM)) \
			? dmrun_transform_aabb(hx + gpx, hy + gpy, -radius_px, -radius_px, radius_px, radius_px, GM, 2048) \
			: list(hx + gpx - radius_px, hy + gpy - radius_px, hx + gpx + radius_px, hy + gpy + radius_px)
		var/ovx = min(mover_box[3], hbox[3]) - max(mover_box[1], hbox[1])
		var/ovy = min(mover_box[4], hbox[4]) - max(mover_box[2], hbox[2])
		if(ovx <= 0 || ovy <= 0)
			return FALSE
		var/area_m = max(1, (mover_box[3] - mover_box[1]) * (mover_box[4] - mover_box[2]))
		var/area_h = max(1, (hbox[3] - hbox[1]) * (hbox[4] - hbox[2]))
		var/min_ov = min(25, 0.15 * min(area_m, area_h))
		return (ovx * ovy) >= min_ov
	if(dmrun_has_native_pixel_ops())
		return !!dmrun_native_sprite_box_overlap(hazard, mover_box[1], mover_box[2], mover_box[3], mover_box[4], radius_px)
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
	if(hazard.icon && icon_exists(hazard.icon, hazard.icon_state))
		I = dmrun_get_cached_icon(hazard.icon)
		if(I)
			iw = I.Width()
			ih = I.Height()
			if(iw > 0 && ih > 0)
				use_sprite = TRUE

	if(!use_sprite)
		var/list/fbox = has_xf ? dmrun_transform_aabb(hx + px, hy + py, -radius_px, -radius_px, radius_px, radius_px, M, 2048) : list(hx + px - radius_px, hy + py - radius_px, hx + px + radius_px, hy + py + radius_px)
		return dmrun_boxes_overlap(mover_box, fbox)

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

/// Returns TRUE if mover's ground-contact footprint contacts a localized floor hazard.
/proc/dmrun_pixel_hazard_touching(atom/movable/mover, atom/hazard, radius_px = 10)
	if(!mover || !hazard)
		return FALSE
	var/list/mover_box = dmrun_mover_hazard_box(mover)
	if(!mover_box)
		return FALSE
	return dmrun_box_hits_hazard(mover_box, hazard, radius_px)

/// Unified floor-hazard contact entry point for all traps, mines, caltrops, glass shards, anomalies, and puddles.
/proc/dmrun_floor_hazard_contact(atom/movable/mover, atom/hazard, radius_px = 10)
	return dmrun_pixel_hazard_touching(mover, hazard, radius_px)

/// Computes the fraction [0..1] of AM's foot box (or nav box for non-living) overlapping turf T's 32x32 tile box.
/// Returns 1 on null/invalid input.
/proc/dmrun_turf_overlap_fraction(atom/movable/AM, turf/T)
	if(!AM || QDELETED(AM) || !isturf(T))
		return 1
	var/turf/T0 = get_turf(AM)
	if(!T0)
		return 1
	if(T0.z != T.z)
		return 0
	var/list/fbox = isliving(AM) ? dmrun_foot_box(AM) : dmrun_nav_box(AM)
	if(!fbox)
		return 1
	var/x1 = fbox[1]
	var/y1 = fbox[2]
	var/x2 = fbox[3]
	var/y2 = fbox[4]
	var/total_area = (x2 - x1) * (y2 - y1)
	if(total_area <= 0)
		return 1
	var/tx1 = (T.x - 1) * ICON_SIZE_X - ICON_SIZE_X * 0.5
	var/ty1 = (T.y - 1) * ICON_SIZE_Y - ICON_SIZE_Y * 0.5
	var/ox = min(x2, tx1 + ICON_SIZE_X) - max(x1, tx1)
	var/oy = min(y2, ty1 + ICON_SIZE_Y) - max(y1, ty1)
	if(ox <= 0 || oy <= 0)
		return 0
	return clamp((ox * oy) / total_area, 0, 1)

/// Computes a bitmask of unambiguous lethal DMRUN_HAZ_* turf hazards on T relevant to living mover
/// (active fire, unprotected lava, unprotected chasm/openspace, turf acid; 0 if safe, non-living, or phasing).
/proc/dmrun_turf_hazard_mask(turf/T, atom/movable/mover)
	if(!isturf(T) || !mover || QDELETED(mover) || !isliving(mover) || (mover.movement_type & PHASING))
		return 0
	var/mob/living/L = mover
	var/mask = 0
	var/ground_contact = !(L.movement_type & MOVETYPES_NOT_TOUCHING_GROUND)

	if(isopenturf(T))
		var/turf/open/T_open = T
		if(T_open.active_hotspot && !QDELETED(T_open.active_hotspot))
			mask |= DMRUN_HAZ_FIRE

	if(ground_contact)
		if(islava(T))
			var/turf/open/lava/L_turf = T
			if(!L_turf.is_safe() && !HAS_TRAIT(L, L_turf.immunity_trait))
				var/lava_protected = FALSE
				if(iscarbon(L))
					var/mob/living/carbon/C = L
					var/obj/item/clothing/suit = C.get_item_by_slot(ITEM_SLOT_OCLOTHING)
					var/obj/item/clothing/helmet = C.get_item_by_slot(ITEM_SLOT_HEAD)
					if((suit?.clothing_flags & LAVAPROTECT) && (helmet?.clothing_flags & LAVAPROTECT))
						lava_protected = TRUE
				if(!lava_protected)
					mask |= DMRUN_HAZ_LAVA

		if(ischasm(T) && !HAS_TRAIT(T, TRAIT_CHASM_STOPPED))
			var/chasm_stopped = FALSE
			for(var/atom/thing as anything in T.contents)
				if(!QDELETED(thing) && HAS_TRAIT(thing, TRAIT_CHASM_STOPPER))
					chasm_stopped = TRUE
					break
			if(!chasm_stopped)
				mask |= DMRUN_HAZ_CHASM
		else if(isopenspaceturf(T) && T.zPassOut(DOWN))
			mask |= DMRUN_HAZ_CHASM

		if(isopenturf(T) && !(L.resistance_flags & ACID_PROOF))
			var/datum/component/acid/acid_comp = T.GetComponent(/datum/component/acid)
			if(acid_comp && !QDELETED(acid_comp) && !acid_comp.turf_acid_ignores_mobs)
				mask |= DMRUN_HAZ_ACID

	return mask
#endif
