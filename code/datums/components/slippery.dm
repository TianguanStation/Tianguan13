/**
 * # Slip behaviour component
 *
 * Add this component to an object to make it a slippery object, slippery objects make mobs that cross them fall over.
 * Items with this component that get picked up may give their parent mob the slip behaviour.
 *
 * Here is a simple example of adding the component behaviour to an object.area
 *
 *     AddComponent(/datum/component/slippery, 80, (NO_SLIP_WHEN_WALKING | SLIDE))
 *
 * This adds slippery behaviour to the parent atom, with a 80 decisecond (~8 seconds) knockdown
 * The lube flags control how the slip behaves, in this case, the mob wont slip if it's in walking mode (NO_SLIP_WHEN_WALKING)
 * and if they do slip, they will slide a few tiles (SLIDE)
 *
 *
 * This component has configurable behaviours, see the [Initialize proc for the argument listing][/datum/component/slippery/proc/Initialize].
 */
/datum/component/slippery
	dupe_mode = COMPONENT_DUPE_UNIQUE_PASSARGS
	/// If the slip forces the crossing mob to drop held items.
	var/force_drop_items = FALSE
	/// How long the slip keeps the crossing mob knocked over (they can still crawl and use weapons) for.
	var/knockdown_time = 0
	/// How long the slip paralyzes (prevents the crossing mob doing anything) for.
	var/paralyze_time = 0
	/// How long the slip dazes (makes the crossing mob vulnerable to shove stuns) for.
	var/daze_time = 3 SECONDS
	/// Flags for how slippery the parent is. See [__DEFINES/mobs.dm]
	var/lube_flags
	/// If we slip when we are attacked with
	var/slip_on_damage = FALSE
	/// Optional callback allowing you to define custom conditions for slipping
	var/datum/callback/can_slip_callback
	/// Optional call back that is called when a mob slips on this component
	var/datum/callback/on_slip_callback
	/// If parent is an item, this is the person currently holding/wearing the parent (or the parent if no one is holding it)
	var/mob/living/holder
	/// Whitelist bitfields of item slots bitflags the parent can be equipped in that make the holder slippery. If null or empty, it will always make the holder slippery.
	var/slot_whitelist = ITEM_SLOT_OCLOTHING | ITEM_SLOT_ICLOTHING | ITEM_SLOT_GLOVES | ITEM_SLOT_FEET | ITEM_SLOT_HEAD | ITEM_SLOT_MASK | ITEM_SLOT_BELT | ITEM_SLOT_NECK
	///what we give to connect_loc by default, makes slippable mobs moving over us slip
	var/static/list/default_connections = list(
		COMSIG_ATOM_ENTERED = PROC_REF(Slip),
	)

	///what we give to connect_loc if we're an item and get equipped by a mob, or if we're a mob. makes slippable mobs moving over the mob slip
	var/static/list/mob_connections = list(
		COMSIG_ATOM_ENTERED = PROC_REF(slip_on_mob),
	)
#ifdef DMRUN
	/// Weakrefs of living movers currently standing on the edge of a SLIPPERY_TURF awaiting >=40% coverage.
	var/tmp/list/dmrun_edge_watchers
#endif

/**
 * Initialize the slippery component behaviour
 *
 * When applied to any atom in the game this will apply slipping behaviours to that atom
 *
 * Arguments:
 * * knockdown - Length of time the knockdown applies (Deciseconds)
 * * lube_flags - Controls the slip behaviour, they are listed starting [here][SLIDE]
 * * datum/callback/on_slip_callback - Callback to define further custom controls on when slipping is applied
 * * paralyze - length of time to paralyze the crossing mob for (Deciseconds)
 * * daze - length of time to daze the crossing mob for (Deciseconds), default 3 seconds
 * * force_drop - should the crossing mob drop items in its hands or not
 * * slot_whitelist - flags controlling where on a mob this item can be equipped to make the parent mob slippery full list [here][ITEM_SLOT_OCLOTHING]
 * * datum/callback/on_slip_callback - Callback to add custom behaviours as the crossing mob is slipped
 * * slip_on_damage - whether the component should cause slipping when the parent attacks the target
 */
/datum/component/slippery/Initialize(
	knockdown,
	lube_flags = NONE,
	datum/callback/on_slip_callback,
	paralyze,
	daze = 3 SECONDS,
	force_drop = FALSE,
	slot_whitelist,
	datum/callback/can_slip_callback,
	slip_on_damage = FALSE,
)
	src.knockdown_time = max(knockdown, 0)
	src.paralyze_time = max(paralyze, 0)
	src.daze_time = max(daze, 0)
	src.force_drop_items = force_drop
	src.lube_flags = lube_flags
	src.can_slip_callback = can_slip_callback
	src.on_slip_callback = on_slip_callback
	src.slip_on_damage = slip_on_damage
	if(slot_whitelist)
		src.slot_whitelist = slot_whitelist

	add_connect_loc_behalf_to_parent()
	if(!ismovable(parent))
		RegisterSignal(parent, COMSIG_ATOM_ENTERED, PROC_REF(Slip))
	else if(isitem(parent))
		src.lube_flags |= SLIPPERY_WHEN_LYING_DOWN
		RegisterSignal(parent, COMSIG_ITEM_EQUIPPED, PROC_REF(on_equip))
		RegisterSignal(parent, COMSIG_ITEM_DROPPED, PROC_REF(on_drop))
		RegisterSignal(parent, COMSIG_ITEM_APPLY_FANTASY_BONUSES, PROC_REF(apply_fantasy_bonuses))
		RegisterSignal(parent, COMSIG_ITEM_REMOVE_FANTASY_BONUSES, PROC_REF(remove_fantasy_bonuses))
		RegisterSignal(parent, COMSIG_ITEM_AFTERATTACK, PROC_REF(slip_on_afterattack))
		RegisterSignal(parent, COMSIG_MOVABLE_IMPACT, PROC_REF(slip_on_throw_impact))
#ifdef DMRUN
	dmrun_register_scaled_hazard(parent)
#endif

/datum/component/slippery/Destroy(force)
#ifdef DMRUN
	dmrun_clear_edge_watchers()
#endif
	can_slip_callback = null
	on_slip_callback = null
	holder = null
	return ..()

/datum/component/slippery/proc/apply_fantasy_bonuses(obj/item/source, bonus)
	SIGNAL_HANDLER
	knockdown_time = source.modify_fantasy_variable("knockdown_time", knockdown_time, bonus)
	if(bonus >= 5)
		paralyze_time = source.modify_fantasy_variable("paralyze_time", paralyze_time, bonus)
		LAZYSET(source.fantasy_modifications, "lube_flags", lube_flags)
		lube_flags |= SLIDE
	if(bonus >= 10)
		lube_flags |= GALOSHES_DONT_HELP|SLIP_WHEN_CRAWLING

/datum/component/slippery/proc/remove_fantasy_bonuses(obj/item/source, bonus)
	SIGNAL_HANDLER
	knockdown_time = source.reset_fantasy_variable("knockdown_time", knockdown_time)
	paralyze_time = source.reset_fantasy_variable("paralyze_time", paralyze_time)
	var/previous_lube_flags = LAZYACCESS(source.fantasy_modifications, "lube_flags")
	LAZYREMOVE(source.fantasy_modifications, "lube_flags")
	if(!isnull(previous_lube_flags))
		lube_flags = previous_lube_flags

/datum/component/slippery/proc/add_connect_loc_behalf_to_parent()
	var/list/connections_to_use
	if(isliving(parent))
		connections_to_use = mob_connections
	else if(ismovable(parent))
		connections_to_use = default_connections
	if(connections_to_use)
		AddComponent(/datum/component/connect_loc_behalf, parent, connections_to_use)

/datum/component/slippery/InheritComponent(
	datum/component/slippery/component,
	i_am_original,
	knockdown,
	lube_flags = NONE,
	datum/callback/on_slip_callback,
	paralyze,
	daze,
	force_drop = FALSE,
	slot_whitelist,
	datum/callback/can_slip_callback,
	slip_on_damage = FALSE,
)
	if(component)
		knockdown = component.knockdown_time
		lube_flags = component.lube_flags
		on_slip_callback = component.on_slip_callback
		can_slip_callback = component.can_slip_callback
		paralyze = component.paralyze_time
		daze = component.daze_time
		force_drop = component.force_drop_items
		slot_whitelist = component.slot_whitelist

	src.knockdown_time = max(knockdown, 0)
	src.paralyze_time = max(paralyze, 0)
	src.daze_time = max(daze, 0)
	src.force_drop_items = force_drop
	src.lube_flags = lube_flags
	src.on_slip_callback = on_slip_callback
	src.can_slip_callback = can_slip_callback
	src.slip_on_damage = slip_on_damage
	if(slot_whitelist)
		src.slot_whitelist = slot_whitelist
/**
 * The proc that does the sliping. Invokes the slip callback we have set.
 *
 * Arguments
 * * source - the source of the signal
 * * arrived - the atom/movable that is being slipped.
 */
/datum/component/slippery/proc/Slip(datum/source, atom/movable/arrived, atom/old_loc, list/atom/old_locs)
	SIGNAL_HANDLER
	if(!isliving(arrived))
		return
	if(lube_flags & SLIPPERY_TURF)
		var/turf/turf = get_turf(source)
		if(HAS_TRAIT(turf, TRAIT_TURF_IGNORE_SLIPPERY))
			return
#ifdef DMRUN
		if(dmrun_cell_movement_enabled() && arrived.dmrun_can_pixel_move() && !dmrun_turf_coverage_ok(turf, arrived))
			dmrun_watch_edge_mover(arrived)
			return
#endif
#ifdef DMRUN
	else if(isturf(source) && dmrun_cell_movement_enabled() && ismovable(parent))
		if(arrived.dmrun_can_pixel_move() && !dmrun_pixel_hazard_touching(arrived, parent, 10))
			return
		// Proportional item slip resistance: a giant >= 3x larger than a loose slippery floor item
		// (e.g. 4x giant vs 1x banana peel) steps right over it, whereas a scaled peel still slips them.
		if(isitem(parent) && !holder && dmrun_mob_scale(arrived) >= dmrun_effective_scale(parent) * 3)
			return
#endif
	var/mob/living/victim = arrived
	if((victim.movement_type & MOVETYPES_NOT_TOUCHING_GROUND) && !(lube_flags & SLIP_IN_NOGRAV))
		return
	if(can_slip_callback && !can_slip_callback.Invoke(holder, victim))
		return
	if(victim.slip(knockdown_time, parent, lube_flags, paralyze_time, daze_time, force_drop_items))
		on_slip_callback?.Invoke(victim)

/**
 * Gets called when COMSIG_ITEM_EQUIPPED is sent to parent.
 * This proc register slip signals to the equipper.
 * If we have a slot whitelist, we only register the signals if the slot is valid (ex: clown PDA only slips in ID or belt slot).
 *
 * Arguments
 * * source - the source of the signal
 * * equipper - the mob we're equipping the slippery thing to
 * * slot - the slot we're equipping the slippery thing to on the equipper.
 */
/datum/component/slippery/proc/on_equip(datum/source, mob/equipper, slot)
	SIGNAL_HANDLER

	if((!slot || (slot & slot_whitelist)) && isliving(equipper))
		holder = equipper
		qdel(GetComponent(/datum/component/connect_loc_behalf))
		AddComponent(/datum/component/connect_loc_behalf, holder, mob_connections)
		RegisterSignal(holder, COMSIG_QDELETING, PROC_REF(holder_deleted))

/**
 * Detects if the holder mob is deleted.
 * If our holder mob is the holder set in this component, we null it.
 *
 * Arguments:
 * * source - the source of the signal
 * * possible_holder - the mob being deleted.
 */
/datum/component/slippery/proc/holder_deleted(datum/source, datum/possible_holder)
	SIGNAL_HANDLER

	if(possible_holder == holder)
		holder = null

/**
 * Gets called when COMSIG_ITEM_DROPPED is sent to parent.
 * Makes our holder mob un-slippery.
 *
 * Arguments:
 * * source - the source of the signal
 * * user - the mob that was formerly wearing our slippery item.
 */
/datum/component/slippery/proc/on_drop(datum/source, mob/user)
	SIGNAL_HANDLER

	UnregisterSignal(user, COMSIG_QDELETING)

	qdel(GetComponent(/datum/component/connect_loc_behalf))
	add_connect_loc_behalf_to_parent()

	holder = null
#ifdef DMRUN
	dmrun_register_scaled_hazard(parent)
#endif

/**
 * The slip proc, but for equipped items.
 * Slips the person who crossed us if we're lying down and unbuckled.
 *
 * Arguments:
 * * source - the source of the signal
 * * arrived - the atom/movable that slipped on us.
 */
/datum/component/slippery/proc/slip_on_mob(datum/source, atom/movable/arrived, atom/old_loc, list/atom/old_locs)
	SIGNAL_HANDLER

	var/mob/living/living = holder || parent
	if(!(lube_flags & SLIPPERY_WHEN_LYING_DOWN) || (living.body_position == LYING_DOWN && !living.buckled))
		Slip(source, arrived)

/datum/component/slippery/UnregisterFromParent()
	. = ..()
#ifdef DMRUN
	dmrun_clear_edge_watchers()
#endif
	qdel(GetComponent(/datum/component/connect_loc_behalf))

#ifdef DMRUN
/// Returns TRUE if mover's foot footprint covers >= 40% of min(foot_area, turf_area) or its foot center lies strictly inside the wet turf.
/datum/component/slippery/proc/dmrun_turf_coverage_ok(turf/T, atom/movable/arrived)
	if(!T || !arrived)
		return TRUE
	var/ax = dmrun_pixel_x(arrived)
	var/ay = dmrun_pixel_y(arrived)
	if(isnull(ax) || isnull(ay))
		return TRUE
	var/tx1 = (T.x - 1) * ICON_SIZE_X - 16
	var/ty1 = (T.y - 1) * ICON_SIZE_Y - 16
	var/tx2 = tx1 + ICON_SIZE_X
	var/ty2 = ty1 + ICON_SIZE_Y
	var/list/fbox = dmrun_foot_box(arrived)
	if(fbox)
		var/fw = max(1, fbox[3] - fbox[1])
		var/fh = max(1, fbox[4] - fbox[2])
		var/ix1 = max(fbox[1], tx1)
		var/iy1 = max(fbox[2], ty1)
		var/ix2 = min(fbox[3], tx2)
		var/iy2 = min(fbox[4], ty2)
		var/inter_area = (ix2 > ix1 && iy2 > iy1) ? ((ix2 - ix1) * (iy2 - iy1)) : 0
		var/ref_area = min(fw * fh, ICON_SIZE_X * ICON_SIZE_Y)
		if(inter_area >= 0.4 * ref_area)
			return TRUE
		var/fcx = (fbox[1] + fbox[3]) * 0.5
		var/fcy = (fbox[2] + fbox[4]) * 0.5
		return (fcx > tx1 + 2 && fcx < tx2 - 2 && fcy > ty1 + 2 && fcy < ty2 - 2)
	return (ax > tx1 + 2 && ax < tx2 - 2 && ay > ty1 + 2 && ay < ty2 - 2)

/datum/component/slippery/proc/dmrun_watch_edge_mover(atom/movable/arrived)
	if(!arrived || QDELETED(arrived))
		return
	var/key = REF(arrived)
	if(LAZYACCESS(dmrun_edge_watchers, key))
		return
	LAZYSET(dmrun_edge_watchers, key, WEAKREF(arrived))
	RegisterSignal(arrived, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_on_edge_pixel_step), override = TRUE)
	RegisterSignal(arrived, COMSIG_MOVABLE_MOVED, PROC_REF(dmrun_on_edge_moved), override = TRUE)
	RegisterSignal(arrived, COMSIG_QDELETING, PROC_REF(dmrun_on_edge_qdel), override = TRUE)

/datum/component/slippery/proc/dmrun_unwatch_edge_mover(atom/movable/arrived)
	if(!arrived)
		return
	LAZYREMOVE(dmrun_edge_watchers, REF(arrived))
	UnregisterSignal(arrived, list(COMSIG_DMRUN_PIXEL_STEP, COMSIG_MOVABLE_MOVED, COMSIG_QDELETING))

/datum/component/slippery/proc/dmrun_clear_edge_watchers()
	if(!length(dmrun_edge_watchers))
		return
	for(var/key in dmrun_edge_watchers)
		var/datum/weakref/wr = dmrun_edge_watchers[key]
		var/atom/movable/AM = wr?.resolve()
		if(AM)
			UnregisterSignal(AM, list(COMSIG_DMRUN_PIXEL_STEP, COMSIG_MOVABLE_MOVED, COMSIG_QDELETING))
	dmrun_edge_watchers = null

/datum/component/slippery/proc/dmrun_on_edge_pixel_step(atom/movable/arrived, old_sx, old_sy, new_sx, new_sy)
	SIGNAL_HANDLER
	var/turf/T = get_turf(parent)
	if(QDELETED(src) || !T || arrived.loc != T)
		dmrun_unwatch_edge_mover(arrived)
		return
	if(dmrun_turf_coverage_ok(T, arrived))
		dmrun_unwatch_edge_mover(arrived)
		Slip(T, arrived, T, null)

/datum/component/slippery/proc/dmrun_on_edge_moved(atom/movable/arrived, atom/old_loc)
	SIGNAL_HANDLER
	var/turf/T = get_turf(parent)
	if(QDELETED(src) || !T || arrived.loc != T)
		dmrun_unwatch_edge_mover(arrived)

/datum/component/slippery/proc/dmrun_on_edge_qdel(atom/movable/arrived)
	SIGNAL_HANDLER
	dmrun_unwatch_edge_mover(arrived)
#endif

/datum/component/slippery/proc/slip_on_afterattack(datum/source, atom/target, mob/user, ...)
	SIGNAL_HANDLER

	if(!slip_on_damage || !isliving(target))
		return

	Slip(source, target)

/datum/component/slippery/proc/slip_on_throw_impact(datum/source, atom/hit_atom, datum/thrownthing/throwing_datum, caught)
	SIGNAL_HANDLER

	if(!slip_on_damage || !isliving(hit_atom) || caught)
		return

	Slip(source, hit_atom)
