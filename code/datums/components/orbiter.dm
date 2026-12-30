// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md

/// Minimum scale multiplier applied to orbit radius when orbiting a resized living mob.
#define ORBIT_RADIUS_MIN_SCALE 0.75
/// Maximum scale multiplier applied to orbit radius when orbiting a resized living mob.
#define ORBIT_RADIUS_MAX_SCALE 3.0
/// Internal key inside orbiter_params storing the currently tracked visual anchor atom.
/// Kept inside existing orbiter_params so live hot-reload adds zero new instance vars.
#define ORBIT_ANCHOR_KEY "__orbit_visual_anchor"

/datum/component/orbiter
	can_transfer = TRUE
	dupe_mode = COMPONENT_DUPE_UNIQUE_PASSARGS
	/// Assoc list of all orbiters -> their initial matrix
	var/list/orbiter_list
	/// Assoc list of orbiters -> list(base_radius, clockwise, rotation_speed, rotation_segments, pre_rotation, applied_dx, applied_dy, effective_radius),
	/// plus ORBIT_ANCHOR_KEY -> current outermost visible anchor atom.
	var/list/orbiter_params
	/// Movement tracker used to check when our owner moves
	var/datum/movement_detector/tracker

//radius: range to orbit at, radius of the circle formed by orbiting (in pixels)
//clockwise: whether you orbit clockwise or anti clockwise
//rotation_speed: how fast to rotate (how many ds should it take for a rotation to complete)
//rotation_segments: the resolution of the orbit circle, less = a more block circle, this can be used to produce hexagons (6 segments) triangles (3 segments), and so on, 36 is the best default.
//pre_rotation: Chooses to rotate src 90 degress towards the orbit dir (clockwise/anticlockwise), useful for things to go "head first" like ghosts
/datum/component/orbiter/Initialize(atom/movable/orbiter, radius, clockwise, rotation_speed, rotation_segments, pre_rotation)
	if(!istype(orbiter) || !isatom(parent) || isarea(parent))
		return COMPONENT_INCOMPATIBLE

	orbiter_list = list()
	orbiter_params = list()

	begin_orbit(orbiter, radius, clockwise, rotation_speed, rotation_segments, pre_rotation)

/datum/component/orbiter/RegisterWithParent()
	var/atom/target = parent

	target.orbiters = src
	if(ismovable(target))
		tracker = new(target, CALLBACK(src, PROC_REF(move_react)))

	RegisterSignal(parent, COMSIG_MOVABLE_UPDATE_GLIDE_SIZE, PROC_REF(orbiter_glide_size_update))
	update_visual_anchor(sync_orbiters = FALSE)
	if(length(orbiter_list))
		var/turf/target_turf = get_turf(target)
		if(target_turf)
			for(var/atom/movable/movable_orbiter as anything in orbiter_list)
				if(!QDELETED(movable_orbiter) && movable_orbiter.loc != target_turf)
					movable_orbiter.abstract_move(target_turf)
		sync_all_orbiters(refresh_radius = TRUE)

/datum/component/orbiter/UnregisterFromParent()
	clear_visual_anchor()
	UnregisterSignal(parent, COMSIG_MOVABLE_UPDATE_GLIDE_SIZE)
	var/atom/target = parent
	target.orbiters = null
	QDEL_NULL(tracker)

/datum/component/orbiter/Destroy()
	clear_visual_anchor()
	var/atom/master = parent
	if(master?.orbiters == src)
		master.orbiters = null
	for(var/i in orbiter_list)
		end_orbit(i)
	orbiter_list = null
	orbiter_params = null
	return ..()

/datum/component/orbiter/InheritComponent(datum/component/orbiter/newcomp, original, atom/movable/orbiter, radius, clockwise, rotation_speed, rotation_segments, pre_rotation)
	if(!newcomp)
		begin_orbit(arglist(args.Copy(3)))
		return
	LAZYINITLIST(orbiter_params)
	// The following only happens on component transfers
	for(var/o in newcomp.orbiter_list)
		var/atom/movable/incoming_orbiter = o
		incoming_orbiter.orbiting = src
		// It is important to transfer the signals so we don't get locked to the new orbiter component for all time
		newcomp.UnregisterSignal(incoming_orbiter, list(COMSIG_MOVABLE_MOVED, COMSIG_ATOM_BEFORE_SHUTTLE_MOVE, COMSIG_ATOM_AFTER_SHUTTLE_MOVE))
		RegisterSignal(incoming_orbiter, COMSIG_MOVABLE_MOVED, PROC_REF(orbiter_move_react))
		RegisterSignal(incoming_orbiter, COMSIG_ATOM_BEFORE_SHUTTLE_MOVE, PROC_REF(orbiter_before_shuttle_move))
		if(newcomp.orbiter_params && newcomp.orbiter_params[incoming_orbiter])
			orbiter_params[incoming_orbiter] = newcomp.orbiter_params[incoming_orbiter]

	orbiter_list += newcomp.orbiter_list
	newcomp.orbiter_list = null
	newcomp.orbiter_params = null
	sync_all_orbiters(refresh_radius = TRUE)

/datum/component/orbiter/PostTransfer(datum/new_parent)
	if(!isatom(new_parent) || isarea(new_parent) || !get_turf(new_parent))
		return COMPONENT_INCOMPATIBLE

/// Returns the currently tracked visual anchor (or null if unbound).
/datum/component/orbiter/proc/get_tracked_visual_anchor()
	return LAZYACCESS(orbiter_params, ORBIT_ANCHOR_KEY)

/// Returns the outermost visible atom on the target's turf (the target itself on a turf, or its outermost container).
/datum/component/orbiter/proc/get_visual_anchor()
	var/atom/anchor = parent
	while(ismovable(anchor) && ismovable(anchor.loc))
		anchor = anchor.loc
	return anchor

/// Returns the effective radius currently applied to orbiter (or null if not orbiting).
/datum/component/orbiter/proc/get_orbiter_effective_radius(atom/movable/orbiter)
	var/list/params = LAZYACCESS(orbiter_params, orbiter)
	if(!length(params))
		return null
	if(length(params) >= 8)
		return params[8]
	return params[1]

/// Ensures orbiter's param list has slots for (base_radius, cw, speed, segs, pre_rot, dx, dy, eff_radius).
/datum/component/orbiter/proc/ensure_orbiter_params(atom/movable/orbiter)
	var/list/params = LAZYACCESS(orbiter_params, orbiter)
	if(!length(params))
		return null
	while(length(params) < 5)
		params += null
	if(length(params) < 6)
		params += 0
	if(length(params) < 7)
		params += 0
	if(length(params) < 8)
		params += params[1]
	return params

/// Unregisters transform/offset/pixel-step tracking from the current visual anchor.
/datum/component/orbiter/proc/clear_visual_anchor()
	var/atom/anchor = get_tracked_visual_anchor()
	if(!anchor)
		return
#ifdef DMRUN
	// DMRUN HOOK
	dmrun_unbind_orbit_anchor(anchor)
#endif
	UnregisterSignal(anchor, list(
		COMSIG_ATOM_VV_MODIFY_TRANSFORM,
		COMSIG_LIVING_POST_UPDATE_TRANSFORM,
		COMSIG_LIVING_UPDATE_OFFSETS,
		COMSIG_QDELETING,
	))
	LAZYREMOVE(orbiter_params, ORBIT_ANCHOR_KEY)

/// Updates visual anchor to the outermost visible atom on the target's turf. Returns TRUE if the anchor changed.
/datum/component/orbiter/proc/update_visual_anchor(sync_orbiters = TRUE)
	var/atom/new_anchor = get_visual_anchor()
	var/atom/cur_anchor = get_tracked_visual_anchor()
	if(new_anchor == cur_anchor)
		return FALSE
	clear_visual_anchor()
	if(!new_anchor || QDELETED(new_anchor))
		return TRUE
	LAZYSET(orbiter_params, ORBIT_ANCHOR_KEY, new_anchor)
	RegisterSignal(new_anchor, COMSIG_ATOM_VV_MODIFY_TRANSFORM, PROC_REF(on_anchor_vv_transform), override = TRUE)
	if(isliving(new_anchor))
		RegisterSignal(new_anchor, COMSIG_LIVING_POST_UPDATE_TRANSFORM, PROC_REF(on_anchor_living_transform), override = TRUE)
		RegisterSignal(new_anchor, COMSIG_LIVING_UPDATE_OFFSETS, PROC_REF(on_anchor_living_offsets), override = TRUE)
	if(new_anchor != parent)
		RegisterSignal(new_anchor, COMSIG_QDELETING, PROC_REF(on_anchor_qdeleting), override = TRUE)
#ifdef DMRUN
	// DMRUN HOOK
	dmrun_bind_orbit_anchor(new_anchor)
#endif
	if(sync_orbiters)
		sync_all_orbiters(refresh_radius = TRUE)
	return TRUE

/datum/component/orbiter/proc/on_anchor_qdeleting(datum/source, force)
	SIGNAL_HANDLER
	clear_visual_anchor()

/datum/component/orbiter/proc/on_anchor_vv_transform(atom/source)
	SIGNAL_HANDLER
	sync_all_orbiters(refresh_radius = FALSE, animate_time = 0)

/datum/component/orbiter/proc/on_anchor_living_transform(mob/living/source, resize, new_lying_angle, is_opposite_angle)
	SIGNAL_HANDLER
	var/animate_time = is_opposite_angle ? 0 : UPDATE_TRANSFORM_ANIMATION_TIME
	sync_all_orbiters(refresh_radius = (resize != RESIZE_DEFAULT_SIZE), animate_time = animate_time)

/datum/component/orbiter/proc/on_anchor_living_offsets(mob/living/source, new_x, new_y, new_w, new_z, do_animate)
	SIGNAL_HANDLER
	var/animate_time = do_animate ? UPDATE_TRANSFORM_ANIMATION_TIME : 0
	sync_all_orbiters(
		refresh_radius = FALSE,
		animate_time = animate_time,
		override_px = new_x,
		override_py = new_y,
		override_pw = new_w,
		override_pz = new_z,
	)

/// Returns the cached icon dimensions for target, falling back to ICON_SIZE_X x ICON_SIZE_Y.
/datum/component/orbiter/proc/get_atom_icon_size(atom/target)
	if(!target?.icon)
		return list("width" = ICON_SIZE_X, "height" = ICON_SIZE_Y)
	var/list/dims = get_icon_dimensions(target.icon)
	if(!islist(dims) || !isnum(dims["width"]) || !isnum(dims["height"]))
		return list("width" = ICON_SIZE_X, "height" = ICON_SIZE_Y)
	return dims

/// Computes the effective orbit radius, scaling with a living anchor's current_size.
/datum/component/orbiter/proc/get_effective_radius(base_radius)
	if(!isnum(base_radius) || base_radius <= 0)
		return base_radius
	var/atom/anchor = get_tracked_visual_anchor() || get_visual_anchor()
	if(isliving(anchor))
		var/mob/living/living_anchor = anchor
		if(living_anchor.current_size > 0 && living_anchor.current_size != RESIZE_DEFAULT_SIZE)
			return round(base_radius * clamp(living_anchor.current_size, ORBIT_RADIUS_MIN_SCALE, ORBIT_RADIUS_MAX_SCALE), 1)
	return base_radius

/// Computes the list(dx, dy) pixel_x/pixel_y delta needed so orbiter's spin pivot aligns with the visual anchor's center.
/datum/component/orbiter/proc/compute_orbit_center_offset(atom/movable/orbiter, override_px, override_py, override_pw, override_pz)
	var/atom/anchor = get_tracked_visual_anchor() || get_visual_anchor()
	if(!anchor || QDELETED(anchor))
		return list(0, 0)

	var/tx = isnull(override_px) ? anchor.pixel_x : override_px
	var/ty = isnull(override_py) ? anchor.pixel_y : override_py
	var/tw_off = isnull(override_pw) ? anchor.pixel_w : override_pw
	var/tz_off = isnull(override_pz) ? anchor.pixel_z : override_pz
	var/list/anchor_dims = get_atom_icon_size(anchor)
	var/anchor_cx = tx + tw_off + anchor_dims["width"] * 0.5
	var/anchor_cy = ty + tz_off + anchor_dims["height"] * 0.5

	var/matrix/anchor_matrix = anchor.transform
	var/atom/movable/movable_anchor = ismovable(anchor) ? anchor : null
	if(istype(anchor_matrix) && (!movable_anchor || !movable_anchor.orbiting))
		anchor_cx += anchor_matrix.c
		anchor_cy += anchor_matrix.f

	var/list/params = ensure_orbiter_params(orbiter)
	var/prev_x = params ? params[6] : 0
	var/prev_y = params ? params[7] : 0
	var/orbiter_base_px = orbiter.pixel_x - prev_x
	var/orbiter_base_py = orbiter.pixel_y - prev_y
	var/list/orbiter_dims = get_atom_icon_size(orbiter)
	var/orbiter_cx = orbiter_base_px + orbiter.pixel_w + orbiter_dims["width"] * 0.5
	var/orbiter_cy = orbiter_base_py + orbiter.pixel_z + orbiter_dims["height"] * 0.5

	return list(round(anchor_cx - orbiter_cx, 1), round(anchor_cy - orbiter_cy, 1))

/// Applies (or smoothly animates) the visual center offset onto orbiter without disturbing SpinAnimation.
/datum/component/orbiter/proc/sync_orbiter_center(atom/movable/orbiter, animate_time = 0, override_px, override_py, override_pw, override_pz)
	if(QDELETED(orbiter))
		return
	var/list/params = ensure_orbiter_params(orbiter)
	if(!params)
		return
	var/list/new_offset = compute_orbit_center_offset(orbiter, override_px, override_py, override_pw, override_pz)
	var/new_dx = new_offset[1]
	var/new_dy = new_offset[2]
	var/prev_x = params[6]
	var/prev_y = params[7]
	if(new_dx == prev_x && new_dy == prev_y)
		return
	var/target_px = orbiter.pixel_x + (new_dx - prev_x)
	var/target_py = orbiter.pixel_y + (new_dy - prev_y)
	params[6] = new_dx
	params[7] = new_dy
	if(animate_time > 0)
		animate(orbiter, pixel_x = target_px, pixel_y = target_py, time = animate_time, easing = SINE_EASING, flags = ANIMATION_PARALLEL)
	else
		orbiter.pixel_x = target_px
		orbiter.pixel_y = target_py

/// Applies the orbital transform and looping SpinAnimation for orbiter at effective_radius.
/datum/component/orbiter/proc/apply_orbit_spin(atom/movable/orbiter, effective_radius)
	var/list/params = ensure_orbiter_params(orbiter)
	if(!params)
		return
	var/clockwise = params[2]
	var/rotation_speed = params[3]
	var/rotation_segments = params[4]
	var/pre_rotation = params[5]

	var/matrix/initial_transform = orbiter_list[orbiter]
	var/matrix/shift = istype(initial_transform) ? matrix(initial_transform) : matrix()
	// Head first!
	if(pre_rotation)
		shift.Turn(clockwise ? 90 : -90)
	shift.Translate(0, effective_radius)
	orbiter.transform = shift
	params[8] = effective_radius
	orbiter.SpinAnimation(rotation_speed, -1, clockwise, rotation_segments, parallel = FALSE)

/// Synchronizes all active orbiters' center offsets, pixel steps, and optionally radii.
/datum/component/orbiter/proc/sync_all_orbiters(refresh_radius = FALSE, animate_time = 0, override_px, override_py, override_pw, override_pz)
	for(var/atom/movable/movable_orbiter as anything in orbiter_list)
		if(QDELETED(movable_orbiter))
			continue
		if(refresh_radius)
			var/list/params = ensure_orbiter_params(movable_orbiter)
			if(params)
				var/new_radius = get_effective_radius(params[1])
				if(new_radius != params[8])
					apply_orbit_spin(movable_orbiter, new_radius)
		sync_orbiter_center(movable_orbiter, animate_time, override_px, override_py, override_pw, override_pz)
#ifdef DMRUN
		// DMRUN HOOK
		dmrun_sync_orbit_step(movable_orbiter)
#endif

/datum/component/orbiter/proc/begin_orbit(atom/movable/orbiter, radius, clockwise, rotation_speed, rotation_segments, pre_rotation)
	if(orbiter.orbiting)
		if(orbiter.orbiting == src)
			orbiter.orbiting.end_orbit(orbiter, TRUE)
		else
			orbiter.orbiting.end_orbit(orbiter)

	LAZYINITLIST(orbiter_params)
	orbiter_params[orbiter] = list(radius, clockwise, rotation_speed, rotation_segments, pre_rotation, 0, 0, radius)
	orbiter_list[orbiter] = TRUE
	orbiter.orbiting = src

	ADD_TRAIT(orbiter, TRAIT_NO_FLOATING_ANIM, ORBITING_TRAIT)
	RegisterSignal(orbiter, COMSIG_MOVABLE_MOVED, PROC_REF(orbiter_move_react))
	RegisterSignal(orbiter, COMSIG_ATOM_BEFORE_SHUTTLE_MOVE, PROC_REF(orbiter_before_shuttle_move))

	SEND_SIGNAL(parent, COMSIG_ATOM_ORBIT_BEGIN, orbiter)

	var/matrix/initial_transform = matrix(orbiter.transform)
	orbiter_list[orbiter] = initial_transform

	var/effective_radius = get_effective_radius(radius)
	apply_orbit_spin(orbiter, effective_radius)

	if(ismob(orbiter))
		var/mob/orbiter_mob = orbiter
		orbiter_mob.updating_glide_size = FALSE
	if(ismovable(parent))
		var/atom/movable/movable_parent = parent
		orbiter.glide_size = movable_parent.glide_size

	orbiter.abstract_move(get_turf(parent))
	sync_orbiter_center(orbiter, animate_time = 0)
#ifdef DMRUN
	// DMRUN HOOK
	dmrun_sync_orbit_step(orbiter)
#endif
	to_chat(orbiter, span_notice(LANG("datum.5631e3ffd21fb024", list(parent))))

/datum/component/orbiter/proc/orbiter_before_shuttle_move(atom/source)
	SIGNAL_HANDLER
	// We need to detach ourselves before the shuttle moves and reattach afterwards
	end_orbit(source, TRUE)
	RegisterSignal(source, COMSIG_ATOM_AFTER_SHUTTLE_MOVE, PROC_REF(orbiter_after_shuttle_move))

/datum/component/orbiter/proc/orbiter_after_shuttle_move(atom/source)
	SIGNAL_HANDLER
	UnregisterSignal(source, COMSIG_ATOM_AFTER_SHUTTLE_MOVE)
	var/list/params = LAZYACCESS(orbiter_params, source)
	if(length(params))
		begin_orbit(arglist(list(source) + params.Copy(1, min(length(params) + 1, 6))))

/datum/component/orbiter/proc/end_orbit(atom/movable/orbiter, refreshing = FALSE)
	if(!LAZYACCESS(orbiter_list, orbiter))
		if(orbiter?.orbiting == src)
			orbiter.orbiting = null
			orbiter.orbit_target = null
		return
	UnregisterSignal(orbiter, list(COMSIG_MOVABLE_MOVED, COMSIG_ATOM_BEFORE_SHUTTLE_MOVE, COMSIG_ATOM_AFTER_SHUTTLE_MOVE))
	if(parent)
		SEND_SIGNAL(parent, COMSIG_ATOM_ORBIT_STOP, orbiter)
	orbiter.SpinAnimation(0, 0)
	if(istype(orbiter_list[orbiter],/matrix)) //This is ugly.
		orbiter.transform = orbiter_list[orbiter]
	var/list/params = LAZYACCESS(orbiter_params, orbiter)
	if(length(params) >= 7)
		if(params[6])
			orbiter.pixel_x -= params[6]
			params[6] = 0
		if(params[7])
			orbiter.pixel_y -= params[7]
			params[7] = 0
	orbiter_list -= orbiter
	if(!refreshing)
		LAZYREMOVE(orbiter_params, orbiter)
	orbiter.stop_orbit(src, refreshing)
	orbiter.orbiting = null
#ifdef DMRUN
	// DMRUN HOOK
	dmrun_reset_orbit_step(orbiter, refreshing)
#endif

	if(ismob(orbiter))
		var/mob/orbiter_mob = orbiter
		orbiter_mob.updating_glide_size = TRUE
		orbiter_mob.glide_size = 8

		if(isobserver(orbiter))
			var/mob/dead/observer/ghostie = orbiter
			ghostie.orbiting_ref = null

	REMOVE_TRAIT(orbiter, TRAIT_NO_FLOATING_ANIM, ORBITING_TRAIT)

	if(!refreshing && !length(orbiter_list) && !QDELING(src))
		qdel(src)

// This proc can receive signals by either the thing being directly orbited or anything holding it
/datum/component/orbiter/proc/move_react(atom/movable/master, atom/mover, atom/oldloc, direction)
	set waitfor = FALSE // Transfer calls this directly and it doesnt care if the ghosts arent done moving

	if(master.loc == oldloc)
		return

	var/turf/newturf = get_turf(master)
	if(!newturf)
		qdel(src)
		return

	var/anchor_changed = update_visual_anchor(sync_orbiters = FALSE)

	var/atom/curloc = master.loc
	for(var/atom/movable/movable_orbiter as anything in orbiter_list)
		if(QDELETED(movable_orbiter))
			continue
		if(movable_orbiter.loc != newturf)
			movable_orbiter.abstract_move(newturf)
		if(anchor_changed)
			var/list/params = ensure_orbiter_params(movable_orbiter)
			if(params)
				var/new_radius = get_effective_radius(params[1])
				if(new_radius != params[8])
					apply_orbit_spin(movable_orbiter, new_radius)
			sync_orbiter_center(movable_orbiter, animate_time = 0)
#ifdef DMRUN
		// DMRUN HOOK
		dmrun_sync_orbit_step(movable_orbiter)
#endif
		if(CHECK_TICK && master.loc != curloc)
			// We moved again during the checktick, cancel current operation
			break


/datum/component/orbiter/proc/orbiter_move_react(atom/movable/orbiter, atom/oldloc, direction)
	SIGNAL_HANDLER

	if(!parent || orbiter.loc == get_turf(parent))
		return
	end_orbit(orbiter)

/datum/component/orbiter/proc/orbiter_glide_size_update(datum/source, target)
	SIGNAL_HANDLER
	for(var/orbiter in orbiter_list)
		var/atom/movable/movable_orbiter = orbiter
		movable_orbiter.glide_size = target

#undef ORBIT_RADIUS_MIN_SCALE
#undef ORBIT_RADIUS_MAX_SCALE
#undef ORBIT_ANCHOR_KEY

/////////////////////

/atom/movable/proc/orbit(atom/A, radius = 10, clockwise = FALSE, rotation_speed = 20, rotation_segments = 36, pre_rotation = TRUE)
	if(!istype(A) || !get_turf(A) || A == src)
		return
	if (HAS_TRAIT(A, TRAIT_ORBITING_FORBIDDEN))
		// Stealth-mins have an empty name, don't want "You cannot orbit   at this time."
		to_chat(src, span_notice(LANG("atom.f794179375ec51ad", list("[A]" || "them"))))
		return
	orbit_target = A
	return A.AddComponent(/datum/component/orbiter, src, radius, clockwise, rotation_speed, rotation_segments, pre_rotation)

/atom/movable/proc/stop_orbit(datum/component/orbiter/orbits, refreshing = FALSE)
	if(refreshing)
		return //Only null the target if we're actually stopping the orbit for real, not if we're merely shuttle moving(or orbiting the same thing again). We will never get it back unless the orbit is fully deleted and reinstated.
	orbit_target = null


/atom/proc/transfer_observers_to(atom/target)
	if(!orbiters || !istype(target) || !get_turf(target) || target == src)
		return
	target.TakeComponent(orbiters)
