/turf/open/openspace
	name = "open space"
	desc = "Watch your step!"
	// We don't actually draw openspace, but it needs to have color
	// In its icon state so we can count it as a "non black" tile
	icon_state = MAP_SWITCH("pure_white", "invisible")
	baseturfs = /turf/open/openspace
	overfloor_placed = FALSE
	underfloor_accessibility = UNDERFLOOR_INTERACTABLE
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	pathing_pass_method = TURF_PATHING_PASS_PROC
	plane = TRANSPARENT_FLOOR_PLANE
	layer = SPACE_LAYER
	rust_resistance = RUST_RESISTANCE_ABSOLUTE
	turf_flags = NO_RUST
	var/can_cover_up = TRUE
	var/can_build_on = TRUE

/turf/open/openspace/airless
	initial_gas_mix = AIRLESS_ATMOS

/turf/open/openspace/airless/planetary
	planetary_atmos = TRUE

// Reminder, any behavior code written here needs to be duped to /turf/open/space/openspace
// I am so sorry
/turf/open/openspace/Initialize(mapload) // handle plane and layer here so that they don't cover other obs/turfs in Dream Maker
	. = ..()
	if(PERFORM_ALL_TESTS(maptest_log_mapping) && !GET_TURF_BELOW(src))
		log_mapping("[src] was inited as openspace with nothing below it at ([x], [y], [z])")
	RegisterSignal(src, COMSIG_ATOM_AFTER_SUCCESSFUL_INITIALIZED_ON, PROC_REF(on_atom_created))
	var/area/our_area = loc
	if(istype(our_area, /area/space))
		force_no_gravity = TRUE
	return INITIALIZE_HINT_LATELOAD

/turf/open/openspace/LateInitialize()
	ADD_TURF_TRANSPARENCY(src, INNATE_TRAIT)

/turf/open/openspace/ChangeTurf(path, list/new_baseturfs, flags)
	UnregisterSignal(src, COMSIG_ATOM_AFTER_SUCCESSFUL_INITIALIZED_ON)
#ifdef DMRUN
	for(var/atom/movable/AM in contents)
		UnregisterSignal(AM, COMSIG_DMRUN_PIXEL_STEP)
#endif
	return ..()

/**
 * Prepares a moving movable to be precipitated if Move() is successful.
 * This is done in Enter() and not Entered() because there's no easy way to tell
 * if the latter was called by Move() or forceMove() while the former is only called by Move().
 */
#ifdef DMRUN
/turf/open/openspace/Enter(atom/movable/movable, atom/oldloc, leading_edge = FALSE)
	. = ..()
	if(leading_edge)
		return
#else
/turf/open/openspace/Enter(atom/movable/movable, atom/oldloc)
	. = ..()
#endif
	if(.)
		//higher priority than CURRENTLY_Z_FALLING so the movable doesn't fall on Entered()
		movable.set_currently_z_moving(CURRENTLY_Z_FALLING_FROM_MOVE)

///Makes movables fall when forceMove()'d to this turf.
/turf/open/openspace/Entered(atom/movable/movable)
	. = ..()
	if(movable.set_currently_z_moving(CURRENTLY_Z_FALLING))
		zFall(movable, falling_from_move = TRUE)

/turf/open/openspace/initialize_occupant(atom/movable/occupant)
	. = ..()
	zfall_if_on_turf(occupant)

/**
 * Drops movables spawned on this turf after they are successfully initialized.
 * so that spawned movables that should fall to gravity, will fall.
 */
/turf/open/openspace/proc/on_atom_created(datum/source, atom/created_atom)
	SIGNAL_HANDLER
	if(ismovable(created_atom))
		zfall_if_on_turf(created_atom)

/turf/open/openspace/proc/zfall_if_on_turf(atom/movable/movable)
	if(QDELETED(movable) || movable.loc != src)
		return
	zFall(movable)

#ifdef DMRUN
/// Computes the fraction [0..1] of AM's foot footprint box that lies over unprotected chasm/openspace turfs (or unprotected lava turfs when hazard_turf is lava).
/proc/dmrun_pit_overlap_fraction(atom/movable/AM, turf/hazard_turf = null)
	if(!AM || QDELETED(AM))
		return 1
	var/turf/T0 = get_turf(AM)
	if(!T0)
		return 1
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
	var/check_lava = islava(hazard_turf)
	var/min_tx = clamp(floor((x1 + ICON_SIZE_X * 0.5) / ICON_SIZE_X) + 1, 1, world.maxx)
	var/max_tx = clamp(floor((x2 - 0.0001 + ICON_SIZE_X * 0.5) / ICON_SIZE_X) + 1, 1, world.maxx)
	var/min_ty = clamp(floor((y1 + ICON_SIZE_Y * 0.5) / ICON_SIZE_Y) + 1, 1, world.maxy)
	var/max_ty = clamp(floor((y2 - 0.0001 + ICON_SIZE_Y * 0.5) / ICON_SIZE_Y) + 1, 1, world.maxy)
	if(min_tx == max_tx && min_ty == max_ty)
		var/turf/only_t = locate(min_tx, min_ty, T0.z)
		if(!only_t)
			return 0
		if(check_lava)
			if(islava(only_t))
				var/turf/open/lava/only_lava = only_t
				return !only_lava.is_safe()
			return 0
		if(ischasm(only_t))
			if(HAS_TRAIT(only_t, TRAIT_CHASM_STOPPED))
				return 0
			for(var/atom/thing as anything in only_t)
				if(HAS_TRAIT(thing, TRAIT_CHASM_STOPPER))
					return 0
			return 1
		if(isopenspaceturf(only_t) && only_t.zPassOut(DOWN))
			return 1
		return 0
	var/pit_area = 0
	for(var/ty in min_ty to max_ty)
		var/t_y1 = (ty - 1) * ICON_SIZE_Y - ICON_SIZE_Y * 0.5
		var/oy = min(y2, t_y1 + ICON_SIZE_Y) - max(y1, t_y1)
		if(oy <= 0)
			continue
		for(var/tx in min_tx to max_tx)
			var/t_x1 = (tx - 1) * ICON_SIZE_X - ICON_SIZE_X * 0.5
			var/ox = min(x2, t_x1 + ICON_SIZE_X) - max(x1, t_x1)
			if(ox <= 0)
				continue
			var/turf/T = locate(tx, ty, T0.z)
			if(!T)
				continue
			var/is_pit = FALSE
			if(check_lava)
				if(islava(T))
					var/turf/open/lava/L_turf = T
					if(!L_turf.is_safe())
						is_pit = TRUE
			else if(ischasm(T) && !HAS_TRAIT(T, TRAIT_CHASM_STOPPED))
				is_pit = TRUE
				for(var/atom/thing as anything in T)
					if(HAS_TRAIT(thing, TRAIT_CHASM_STOPPER))
						is_pit = FALSE
						break
			else if(isopenspaceturf(T) && T.zPassOut(DOWN))
				is_pit = TRUE
			if(is_pit)
				pit_area += ox * oy
	return pit_area / total_area

/turf/open/openspace/Exited(atom/movable/gone, direction)
	. = ..()
	UnregisterSignal(gone, COMSIG_DMRUN_PIXEL_STEP)

/turf/open/openspace/proc/dmrun_on_pixel_step(atom/movable/mover, old_sx, old_sy, new_sx, new_sy)
	SIGNAL_HANDLER
	if(QDELETED(mover) || mover.loc != src)
		UnregisterSignal(mover, COMSIG_DMRUN_PIXEL_STEP)
		return
	if(dmrun_pit_overlap_fraction(mover) > 0.65)
		UnregisterSignal(mover, COMSIG_DMRUN_PIXEL_STEP)
		INVOKE_ASYNC(src, PROC_REF(zfall_if_on_turf), mover)

/turf/open/openspace/zFall(atom/movable/falling, levels = 1, force = FALSE, falling_from_move = FALSE)
	var/atom/movable/actual_falling = falling
	if(isliving(falling))
		var/mob/living/falling_living = falling
		if(falling_living.buckled)
			actual_falling = falling_living.buckled
	if(!force && dmrun_cell_movement_enabled() && actual_falling && dmrun_pit_overlap_fraction(actual_falling) <= 0.65)
		actual_falling.set_currently_z_moving(FALSE, TRUE)
		RegisterSignal(actual_falling, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_on_pixel_step), override = TRUE)
		return FALSE
	var/saved_sx = actual_falling ? actual_falling.step_x : 0
	var/saved_sy = actual_falling ? actual_falling.step_y : 0
	. = ..()
	if(. && dmrun_cell_movement_enabled() && (saved_sx || saved_sy) && !QDELETED(actual_falling) && isturf(actual_falling.loc) && actual_falling.loc != src && !actual_falling.anchored)
		var/turf/below_turf = actual_falling.loc
		var/obj/structure/stairs/landed_stairs = locate(/obj/structure/stairs) in below_turf
		if(landed_stairs)
			if(landed_stairs.dir & (NORTH | SOUTH))
				saved_sy = 0
			else if(landed_stairs.dir & (EAST | WEST))
				saved_sx = 0
		if(saved_sx || saved_sy)
			var/bx = (below_turf.x - 1) * ICON_SIZE_X + saved_sx
			var/by = (below_turf.y - 1) * ICON_SIZE_Y + saved_sy
			var/list/dest_box = dmrun_nav_box(actual_falling, bx, by)
			if(dest_box)
				var/clear = TRUE
				var/list/near_turfs = block(
					max(1, below_turf.x - 1), max(1, below_turf.y - 1), below_turf.z,
					min(world.maxx, below_turf.x + 1), min(world.maxy, below_turf.y + 1), below_turf.z,
				)
				for(var/turf/NT as anything in near_turfs)
					if(NT != below_turf && NT.density)
						var/ncx = (NT.x - 1) * ICON_SIZE_X
						var/ncy = (NT.y - 1) * ICON_SIZE_Y
						if(dmrun_boxes_overlap(dest_box, list(ncx - 16, ncy - 16, ncx + 16, ncy + 16)))
							clear = FALSE
							break
					for(var/atom/movable/obs as anything in NT.contents)
						if(obs == actual_falling || !obs.density || (actual_falling.buckled_mobs && (obs in actual_falling.buckled_mobs)))
							continue
						if(dmrun_box_hits_atom(dest_box, obs))
							clear = FALSE
							break
					if(!clear)
						break
				if(clear)
					dmrun_set_cell_step(actual_falling, saved_sx, saved_sy)
					actual_falling.dmrun_sync_attachments()
#endif

/turf/open/openspace/can_have_cabling()
	if(locate(/obj/structure/lattice/catwalk, src))
		return TRUE
	return FALSE

/turf/open/openspace/zAirIn()
	return TRUE

/turf/open/openspace/zAirOut()
	return TRUE

/turf/open/openspace/zPassIn(direction)
	if(direction == DOWN)
		for(var/obj/contained_object in contents)
			if(contained_object.obj_flags & BLOCK_Z_IN_DOWN)
				return FALSE
		return TRUE
	if(direction == UP)
		for(var/obj/contained_object in contents)
			if(contained_object.obj_flags & BLOCK_Z_IN_UP)
				return FALSE
		return TRUE
	return FALSE

/turf/open/openspace/zPassOut(direction)
	if(direction == DOWN)
		for(var/obj/contained_object in contents)
			if(contained_object.obj_flags & BLOCK_Z_OUT_DOWN)
				return FALSE
		return TRUE
	if(direction == UP)
		for(var/obj/contained_object in contents)
			if(contained_object.obj_flags & BLOCK_Z_OUT_UP)
				return FALSE
		return TRUE
	return FALSE

/turf/open/openspace/proc/CanCoverUp()
	return can_cover_up

/turf/open/openspace/CanBuildHere()
	return can_build_on

/turf/open/openspace/item_interaction(mob/living/user, obj/item/tool, list/modifiers)
	. = ..()
	if(ITEM_INTERACT_ANY_BLOCKER & .)
		return .

	if(!CanBuildHere())
		return .

	if(istype(tool, /obj/item/stack/rods))
		build_with_rods(tool, user)
		return ITEM_INTERACT_SUCCESS

	if(ismetaltile(tool))
		build_with_floor_tiles(tool, user)
		return ITEM_INTERACT_SUCCESS

	if(istype(tool, /obj/item/stack/thermoplastic))
		build_with_transport_tiles(tool, user)
		return ITEM_INTERACT_SUCCESS

	if(istype(tool, /obj/item/stack/sheet/mineral/titanium))
		build_with_titanium(tool, user)
		return ITEM_INTERACT_SUCCESS

/turf/open/openspace/build_with_floor_tiles(obj/item/stack/tile/iron/used_tiles)
	if(!CanCoverUp())
		return
	return ..()

/turf/open/openspace/rcd_vals(mob/user, obj/item/construction/rcd/the_rcd)
	if(the_rcd.mode == RCD_TURF && the_rcd.rcd_design_path == /turf/open/floor/plating/rcd)
		var/obj/structure/lattice/L = locate(/obj/structure/lattice, src)
		if(L)
			return list("delay" = 0, "cost" = 1)
		else
			return list("delay" = 0, "cost" = 3)

	return FALSE

/turf/open/openspace/rcd_act(mob/user, obj/item/construction/rcd/the_rcd, list/rcd_data)
	if(rcd_data[RCD_DESIGN_MODE] == RCD_TURF && rcd_data[RCD_DESIGN_PATH] == /turf/open/floor/plating/rcd)
		place_on_top(/turf/open/floor/plating, flags = CHANGETURF_INHERIT_AIR)
		return TRUE
	return FALSE

/turf/open/openspace/CanAStarPass(to_dir, datum/can_pass_info/pass_info)
	var/atom/movable/our_movable = pass_info.requester_ref?.resolve()
	if(our_movable && !our_movable.can_z_move(DOWN, src, null, ZMOVE_FALL_FLAGS)) //If we can't fall here (flying/lattice), it's fine to path through
		return TRUE
	return FALSE

/turf/open/openspace/replace_floor(turf/open/new_floor_path, flags)
	if (!initial(new_floor_path.overfloor_placed))
		ChangeTurf(new_floor_path, flags = flags)
		return
	// Create plating under tiled floor we try to create directly onto the air
	place_on_top(/turf/open/floor/plating, flags = flags)
	place_on_top(new_floor_path, flags = flags)

/turf/open/openspace/can_cross_safely(atom/movable/crossing)
	return HAS_TRAIT(crossing, TRAIT_MOVE_FLYING) || !crossing.can_z_move(DOWN, src, z_move_flags = ZMOVE_FALL_FLAGS)

/turf/open/openspace/icemoon
	name = "ice chasm"
	baseturfs = /turf/open/openspace/icemoon
	initial_gas_mix = ICEMOON_DEFAULT_ATMOS
	planetary_atmos = TRUE
	/// Replaces itself with replacement_turf if the turf has the no ruins allowed flag (usually ruins themselves)
	var/protect_ruin = TRUE
	/// The turf that will replace this one if the turf below has the no ruins allowed flag. we use this one so we don't get any potential double whammies
	var/replacement_turf = /turf/open/misc/asteroid/snow/icemoon/do_not_chasm
	/// If true mineral turfs below this openspace turf will be mined automatically
	var/drill_below = TRUE

/turf/open/openspace/icemoon/Initialize(mapload)
	. = ..()
	var/turf/T = GET_TURF_BELOW(src)
	//I wonder if I should error here
	if(!T)
		return
	if(T.turf_flags & NO_RUINS && protect_ruin)
		var/turf/newturf = ChangeTurf(replacement_turf, null, CHANGETURF_IGNORE_AIR)
		if(!isopenspaceturf(newturf)) // only openspace turfs should be returning INITIALIZE_HINT_LATELOAD
			return INITIALIZE_HINT_NORMAL
		return
	if(!ismineralturf(T) || !drill_below)
		return
	var/turf/closed/mineral/M = T
	M.mineral_amt = 0
	M.gets_drilled()
	baseturfs = /turf/open/openspace/icemoon //This is to ensure that IF random turf generation produces a openturf, there won't be other turfs assigned other than openspace.

/turf/open/openspace/icemoon/keep_below
	drill_below = FALSE

/turf/open/openspace/xenobio
	name = "xenobio bz air"
	initial_gas_mix = XENOBIO_BZ

/turf/open/openspace/icemoon/ruins
	protect_ruin = FALSE
	drill_below = FALSE

/turf/open/openspace/telecomms
	initial_gas_mix = TCOMMS_ATMOS

/turf/open/openspace/coldroom
	initial_gas_mix = KITCHEN_COLDROOM_ATMOS
