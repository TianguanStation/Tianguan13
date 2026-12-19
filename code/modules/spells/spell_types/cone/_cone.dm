/**
 * ## Cone spells
 *
 * Cone spells shoot off as a cone from the caster.
 */
/datum/action/cooldown/spell/cone
	/// This controls how many levels the cone has. Increase this value to make a bigger cone.
	var/cone_levels = 3
	/// This value determines if the cone penetrates walls.
	var/respect_density = FALSE

/datum/action/cooldown/spell/cone/cast(atom/cast_on)
	. = ..()
	var/list/cone_turfs = get_cone_turfs(get_turf(cast_on), cast_on.dir, cone_levels)
	SEND_SIGNAL(src, COMSIG_SPELL_CONE_ON_CAST, cone_turfs, cast_on)
	make_cone(cone_turfs, cast_on)

/datum/action/cooldown/spell/cone/proc/make_cone(list/cone_turfs, atom/caster)
	for(var/list/turf_list in cone_turfs)
		do_cone_effects(turf_list, caster)

/// This proc does obj, mob and turf cone effects on all targets in the passed list.
/datum/action/cooldown/spell/cone/proc/do_cone_effects(list/target_turf_list, atom/caster, level = 1)
	SEND_SIGNAL(src, COMSIG_SPELL_CONE_ON_LAYER_EFFECT, target_turf_list, caster, level)
#ifdef DMRUN
	var/pixel_mode = dmrun_cell_movement_enabled() && caster && !QDELETED(caster)
	var/caster_px = pixel_mode ? dmrun_pixel_x(caster) : null
	var/caster_py = pixel_mode ? dmrun_pixel_y(caster) : null
	var/max_cone_px = (cone_levels + 0.6) * ICON_SIZE_ALL
	var/list/hit_movables = pixel_mode ? list() : null
#endif
	for(var/turf/target_turf as anything in target_turf_list)
		if(QDELETED(target_turf)) //if turf is no longer there
			continue

		do_turf_cone_effect(target_turf, caster, level)
		if(!isopenturf(target_turf))
			continue

		for(var/atom/movable/movable_content as anything in target_turf)
#ifdef DMRUN
			if(pixel_mode)
				if(hit_movables[movable_content])
					continue
				if(dmrun_pixel_dist(caster, movable_content) > max_cone_px)
					continue
				if(respect_density && isnum(caster_px) && isnum(caster_py))
					var/mx = dmrun_pixel_x(movable_content)
					var/my = dmrun_pixel_y(movable_content)
					if(isnum(mx) && isnum(my) && !dmrun_pixel_ray_clear(caster_px, caster_py, mx, my, target_turf.z, movable_content, ismovable(caster) ? caster : null, PASSTABLE))
						continue
				hit_movables[movable_content] = TRUE
#endif
			if(isobj(movable_content))
				do_obj_cone_effect(movable_content, caster, level)
			else if(isliving(movable_content))
				do_mob_cone_effect(movable_content, caster, level)

#ifdef DMRUN
	if(pixel_mode && length(target_turf_list))
		var/turf/sample_t = null
		var/min_tx = null
		var/min_ty = null
		var/max_tx = null
		var/max_ty = null
		for(var/turf/target_turf as anything in target_turf_list)
			if(!istype(target_turf))
				continue
			if(isnull(min_tx))
				sample_t = target_turf
				min_tx = target_turf.x
				min_ty = target_turf.y
				max_tx = target_turf.x
				max_ty = target_turf.y
			else
				if(target_turf.x < min_tx)
					min_tx = target_turf.x
				if(target_turf.y < min_ty)
					min_ty = target_turf.y
				if(target_turf.x > max_tx)
					max_tx = target_turf.x
				if(target_turf.y > max_ty)
					max_ty = target_turf.y
		var/list/atom/movable/oversized = (sample_t && isnum(min_tx)) ? dmrun_get_oversized_atoms(sample_t.z, min_tx, min_ty, max_tx, max_ty, 0) : null
		if(length(oversized))
			for(var/atom/movable/big_atom as anything in oversized)
				if(big_atom == caster || QDELETED(big_atom) || !isturf(big_atom.loc) || big_atom.z != sample_t.z || hit_movables[big_atom])
					continue
				var/list/bbox = dmrun_visual_box(big_atom)
				if(!bbox)
					continue
				var/overlaps = FALSE
				for(var/turf/target_turf as anything in target_turf_list)
					if(isopenturf(target_turf) && dmrun_boxes_overlap(bbox, dmrun_pixel_box(target_turf)))
						overlaps = TRUE
						break
				if(!overlaps)
					continue
				hit_movables[big_atom] = TRUE
				if(isobj(big_atom))
					do_obj_cone_effect(big_atom, caster, level)
				else if(isliving(big_atom))
					do_mob_cone_effect(big_atom, caster, level)
#endif

///This proc deterimines how the spell will affect turfs.
/datum/action/cooldown/spell/cone/proc/do_turf_cone_effect(turf/target_turf, atom/caster, level)
	return

///This proc deterimines how the spell will affect objects.
/datum/action/cooldown/spell/cone/proc/do_obj_cone_effect(obj/target_obj, atom/caster, level)
	return

///This proc deterimines how the spell will affect mobs.
/datum/action/cooldown/spell/cone/proc/do_mob_cone_effect(mob/living/target_mob, atom/caster, level)
	return

///This proc creates a list of turfs that are hit by the cone.
/datum/action/cooldown/spell/cone/proc/get_cone_turfs(turf/starter_turf, dir_to_use, cone_levels = 3)
	var/list/turfs_to_return = list()
	var/turf/turf_to_use = starter_turf
	var/turf/left_turf
	var/turf/right_turf
	var/right_dir
	var/left_dir
	switch(dir_to_use)
		if(NORTH)
			left_dir = WEST
			right_dir = EAST
		if(SOUTH)
			left_dir = EAST
			right_dir = WEST
		if(EAST)
			left_dir = NORTH
			right_dir = SOUTH
		if(WEST)
			left_dir = SOUTH
			right_dir = NORTH

	// Go though every level of the cone levels and generate the cone.
	for(var/level in 1 to cone_levels)
		var/list/level_turfs = list()
		// Our center turf always exists, it's straight ahead of the caster.
		turf_to_use = get_step(turf_to_use, dir_to_use)
		level_turfs += turf_to_use
		// Level 1 only ever has 1 turf, it's a cone.
		if(level != 1)
			var/level_width_in_each_direction = round((calculate_cone_shape(level) - 1) / 2)
			left_turf = turf_to_use
			right_turf = turf_to_use
			// Check turfs to the left...
			for(var/left_of_center in 1 to level_width_in_each_direction)
				if(respect_density && left_turf.density)
					break
				left_turf = get_step(left_turf, left_dir)
				level_turfs += left_turf
			// And turfs to the right.
			for(var/right_of_enter in 1 to level_width_in_each_direction)
				if(respect_density && right_turf.density)
					break
				right_turf = get_step(right_turf, right_dir)
				level_turfs += right_turf
		// Add the list of all turfs on this level to the turfs to return
		turfs_to_return += list(level_turfs)

		// If we're at the last level, we're done
		if(level == cone_levels)
			break
		// But if we're not at the last level, we should check that we can keep going
		if(respect_density && turf_to_use.density)
			break

	return turfs_to_return

/**
 * Adjusts the width of the cone at the passed level.
 * This is never called on the first level of the cone (level 1 is always 1 width)
 *
 * Return a number - the TOTAL width of the cone at the passed level.
 */
/datum/action/cooldown/spell/cone/proc/calculate_cone_shape(current_level)
	// Default formula: (1 (innate) -> 3 -> 5 -> 5 -> 7 -> 7 -> 9 -> 9 -> ...)
	return current_level + (current_level % 2) + 1

/**
 * ### Staggered Cone
 *
 * Staggered Cone spells will reach each cone level
 * gradually / with a delay, instead of affecting the entire
 * cone area at once.
 */
/datum/action/cooldown/spell/cone/staggered

	/// The delay between each cone level triggering.
	var/delay_between_level = 0.2 SECONDS

/datum/action/cooldown/spell/cone/staggered/make_cone(list/cone_turfs, atom/caster)
	var/level_counter = 0
	for(var/list/turf_list in cone_turfs)
		level_counter++
		addtimer(CALLBACK(src, PROC_REF(do_cone_effects), turf_list, caster, level_counter), delay_between_level * level_counter)
