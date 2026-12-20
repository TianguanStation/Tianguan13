/// Allows objects that entered parent's tile to move freely through other objects with this component regardless of density
/datum/element/climb_walkable
	var/static/list/turf_connections = list(
		COMSIG_ATOM_ENTERED = TYPE_PROC_REF(/obj/structure, on_climb_enter),
		COMSIG_ATOM_AFTER_SUCCESSFUL_INITIALIZED_ON = TYPE_PROC_REF(/obj/structure, on_climb_enter),
		COMSIG_ATOM_EXITED = TYPE_PROC_REF(/obj/structure, on_climb_exit),
	)

/datum/element/climb_walkable/Attach(datum/target)
	. = ..()
	target.AddElement(/datum/element/connect_loc, turf_connections)
	RegisterSignal(target, COMSIG_ATOM_TRIED_PASS, PROC_REF(can_allow_through))
	RegisterSignal(target, COMSIG_MOVABLE_MOVED, PROC_REF(on_climbable_moved))

/datum/element/climb_walkable/Detach(datum/source, ...)
	. = ..()
	UnregisterSignal(source, list(COMSIG_ATOM_TRIED_PASS, COMSIG_MOVABLE_MOVED))
	for (var/atom/movable/climber in get_turf(source))
#ifdef DMRUN
		if(istype(source, /obj/structure))
			var/obj/structure/climb_struct = source
			climb_struct.UnregisterSignal(climber, COMSIG_DMRUN_PIXEL_STEP)
#endif
		if(HAS_TRAIT(climber, TRAIT_ON_CLIMBABLE))
			REMOVE_TRAIT(climber, TRAIT_ON_CLIMBABLE, ELEMENT_TRAIT(type))
	source.RemoveElement(/datum/element/connect_loc, turf_connections)

/datum/element/climb_walkable/proc/can_allow_through(datum/source, atom/movable/mover, border_dir)
	SIGNAL_HANDLER
	if(HAS_TRAIT(mover, TRAIT_ON_CLIMBABLE))
		return COMSIG_COMPONENT_PERMIT_PASSAGE

// Removes the climbable trait if the crate or whatever it is gets pushed away.
/datum/element/climb_walkable/proc/on_climbable_moved(datum/source, atom/old_loc)
	SIGNAL_HANDLER
	for (var/atom/movable/climber in get_turf(old_loc))
#ifdef DMRUN
		if(istype(source, /obj/structure))
			var/obj/structure/climb_struct = source
			climb_struct.UnregisterSignal(climber, COMSIG_DMRUN_PIXEL_STEP)
#endif
		if(HAS_TRAIT(climber, TRAIT_ON_CLIMBABLE))
			REMOVE_TRAIT(climber, TRAIT_ON_CLIMBABLE, ELEMENT_TRAIT(type))

/obj/structure/proc/on_climb_enter(datum/source, atom/movable/arrived, atom/old_loc)
	SIGNAL_HANDLER
	if(arrived == src) //You can't climb onto yourself
		return
	if(arrived.density || isliving(arrived))
#ifdef DMRUN
		if(dmrun_cell_movement_enabled())
			RegisterSignal(arrived, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(on_climb_pixel_step), override = TRUE)
			dmrun_sync_climb_walkable(arrived, old_loc)
			return
#endif
		ADD_TRAIT(arrived, TRAIT_ON_CLIMBABLE, ELEMENT_TRAIT(/datum/element/climb_walkable))

/obj/structure/proc/on_climb_exit(datum/source, atom/movable/gone, direction)
	SIGNAL_HANDLER
#ifdef DMRUN
	UnregisterSignal(gone, COMSIG_DMRUN_PIXEL_STEP)
#endif
	if(HAS_TRAIT(gone, TRAIT_ON_CLIMBABLE))
		REMOVE_TRAIT(gone, TRAIT_ON_CLIMBABLE, ELEMENT_TRAIT(/datum/element/climb_walkable))

#ifdef DMRUN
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
#endif
