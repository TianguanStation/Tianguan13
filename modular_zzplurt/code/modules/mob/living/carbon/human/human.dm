/mob/living/carbon/human
	/// Are we currently in combat focus?
	var/combat_focus = FALSE
#ifdef DMRUN
	/// Weakrefs of micros currently overlapping our foot box so pixel-step trampling triggers once per contact.
	var/tmp/list/dmrun_trampled_refs
#endif

/mob/living/carbon/human/Initialize(mapload)
	. = ..()
	AddElement(/datum/element/mob_holder/micro)
	RegisterSignal(src, COMSIG_HUMAN_PREFS_APPLIED, PROC_REF(on_preference_applied))
#ifdef DMRUN
	RegisterSignal(src, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_on_pixel_step_trample))
	RegisterSignal(src, COMSIG_MOVABLE_MOVED, PROC_REF(dmrun_on_moved_trample))
#endif

/mob/living/carbon/human/wash(clean_types)
	. = ..()
	for(var/obj/item/bodypart/body_part as anything in bodyparts)
		if(body_part.written_text)
			body_part.written_text = ""

/mob/living/carbon/human/on_entered(datum/source, mob/living/carbon/human/moving)
	. = ..()
#ifdef DMRUN
	if(dmrun_cell_movement_enabled())
		if(!istype(moving) || moving == src || QDELETED(moving) || QDELETED(src))
			return
		if(moving.stat == DEAD || moving.buckled || !(moving.mobility_flags & MOBILITY_MOVE) || (moving.movement_type & MOVETYPES_NOT_TOUCHING_GROUND))
			return
		var/list/foot_box = dmrun_foot_box(moving)
		var/list/body_box = dmrun_body_box(src)
		if(!dmrun_boxes_overlap(foot_box, body_box))
			return
		if(COMPARE_SIZES(moving, src) < 2)
			return
		var/key = REF(src)
		if(LAZYACCESS(moving.dmrun_trampled_refs, key))
			return
		LAZYSET(moving.dmrun_trampled_refs, key, WEAKREF(src))
		if(resolve_intent_name(moving) == "help")
			moving.handle_micro_bump_helping(src)
		else
			moving.handle_micro_bump_other(src)
		return
#endif
	if(istype(moving) && resting && resolve_intent_name(moving) != "help")
		moving.handle_micro_bump_other(src)

#ifdef DMRUN
/mob/living/carbon/human/proc/dmrun_on_pixel_step_trample(datum/source, old_step_x, old_step_y, new_step_x, new_step_y)
	SIGNAL_HANDLER
	dmrun_check_foot_trample()

/mob/living/carbon/human/proc/dmrun_on_moved_trample(datum/source, atom/old_loc, movement_dir, forced)
	SIGNAL_HANDLER
	if(!dmrun_cell_movement_enabled() || !isturf(loc))
		dmrun_trampled_refs = null
		return
	if(forced)
		dmrun_prune_trampled_refs(dmrun_foot_box(src))
		return
	dmrun_check_foot_trample()

/// Removes micros whose body box is no longer overlapped by our foot box.
/mob/living/carbon/human/proc/dmrun_prune_trampled_refs(list/foot_box)
	if(!length(dmrun_trampled_refs))
		return
	if(!foot_box || !isturf(loc))
		dmrun_trampled_refs = null
		return
	var/list/stale_keys
	for(var/key in dmrun_trampled_refs)
		var/datum/weakref/wr = dmrun_trampled_refs[key]
		var/mob/living/carbon/human/prev = wr?.resolve()
		if(!prev || QDELETED(prev) || !isturf(prev.loc) || prev.z != z || !dmrun_boxes_overlap(foot_box, dmrun_body_box(prev)))
			LAZYADD(stale_keys, key)
	if(stale_keys)
		dmrun_trampled_refs -= stale_keys
		if(!length(dmrun_trampled_refs))
			dmrun_trampled_refs = null

/// Probes turfs under src's transformed foot box so help-intent pixel walking and multi-tile giants trample micros on exact sole contact.
/mob/living/carbon/human/proc/dmrun_check_foot_trample()
	if(!dmrun_cell_movement_enabled() || QDELETED(src) || !isturf(loc))
		dmrun_trampled_refs = null
		return
	if(stat == DEAD || buckled || !(mobility_flags & MOBILITY_MOVE) || (movement_type & MOVETYPES_NOT_TOUCHING_GROUND))
		dmrun_trampled_refs = null
		return
	var/list/foot_box = dmrun_foot_box(src)
	if(!foot_box)
		dmrun_trampled_refs = null
		return
	dmrun_prune_trampled_refs(foot_box)

	var/turf/origin = loc
	var/min_tx = clamp(floor((foot_box[1] + 8) / ICON_SIZE_X) + 1, max(1, origin.x - 8), min(world.maxx, origin.x + 8))
	var/min_ty = clamp(floor((foot_box[2] + 8) / ICON_SIZE_Y) + 1, max(1, origin.y - 8), min(world.maxy, origin.y + 8))
	var/max_tx = clamp(floor((foot_box[3] + 24) / ICON_SIZE_X) + 1, max(1, origin.x - 8), min(world.maxx, origin.x + 8))
	var/max_ty = clamp(floor((foot_box[4] + 24) / ICON_SIZE_Y) + 1, max(1, origin.y - 8), min(world.maxy, origin.y + 8))

	var/src_cx = dmrun_pixel_x(src)
	var/src_cy = dmrun_pixel_y(src)
	var/list/scan_turfs = (min_tx == max_tx && min_ty == max_ty) ? list(locate(min_tx, min_ty, origin.z)) : block(min_tx, min_ty, origin.z, max_tx, max_ty, origin.z)
	for(var/turf/T as anything in scan_turfs)
		if(!T)
			continue
		for(var/mob/living/carbon/human/target in T.contents)
			if(target == src || QDELETED(target) || target.buckled)
				continue
			if(COMPARE_SIZES(src, target) < 2)
				continue
			var/key = REF(target)
			if(LAZYACCESS(dmrun_trampled_refs, key))
				continue
			var/list/target_body = dmrun_body_box(target)
			if(!dmrun_boxes_overlap(foot_box, target_body))
				continue
			if(T != origin && isnum(src_cx) && isnum(src_cy))
				var/tx = dmrun_pixel_x(target)
				var/ty = dmrun_pixel_y(target)
				if(!isnum(tx) || !isnum(ty) || !dmrun_pixel_ray_clear(src_cx, src_cy, tx, ty, origin.z, target, src, LETPASSTHROW | LETPASSCLICKS))
					continue
			LAZYSET(dmrun_trampled_refs, key, WEAKREF(target))
			if(resolve_intent_name(src) == "help")
				handle_micro_bump_helping(target)
			else
				handle_micro_bump_other(target)
			if(QDELETED(src) || loc != origin)
				return
#endif
