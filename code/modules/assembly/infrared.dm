// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
/obj/item/assembly/infra
	name = "infrared emitter"
	desc = "Emits a visible or invisible beam and is triggered when the beam is interrupted."
	icon_state = "infrared"
	base_icon_state = "infrared"
	custom_materials = list(
		/datum/material/iron = HALF_SHEET_MATERIAL_AMOUNT,
		/datum/material/glass = SMALL_MATERIAL_AMOUNT * 5,
	)
	is_position_sensitive = TRUE
	drop_sound = 'sound/items/handling/component_drop.ogg'
	pickup_sound = 'sound/items/handling/component_pickup.ogg'
	set_dir_on_move = FALSE
	/// Whether the beam is beaming
	var/on = FALSE
	/// Whether the beam is visible
	var/visible = FALSE
	/// The length the beam can go
	var/max_beam_length = 8
	/// The radius of which people can hear triggers
	var/hearing_range = 3
	/// Pass flags the beam uses to determine what it can pass through
	var/beam_pass_flags = PASSTABLE|PASSGLASS|PASSGRILLE
	/// The current active beam datum
	VAR_FINAL/datum/beam/active_beam
	/// A reference to the turf at the END of our active beam
	VAR_FINAL/turf/buffer_turf
#ifdef DMRUN
	/// Movers currently on beam/buffer turfs watched for intra-tile pixel crossings.
	var/tmp/list/dmrun_watched_movers
#endif

/obj/item/assembly/infra/Initialize(mapload)
	. = ..()
	AddElement(/datum/element/simple_rotation)
#ifdef DMRUN
	RegisterSignal(src, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_emitter_pixel_step))
#endif

/obj/item/assembly/infra/Destroy()
#ifdef DMRUN
	dmrun_clear_watched_movers()
#endif
	QDEL_NULL(active_beam)
	buffer_turf = null
	return ..()


/obj/item/assembly/infra/examine(mob/user)
	. = ..()
	. += span_notice(LANG("obj.d58826b7e853246b", list(on ? "on" : "off")))

/// Checks if the passed movable can block the beam.
/obj/item/assembly/infra/proc/atom_blocks_beam(atom/movable/beam_atom)
	if(isnull(beam_atom))
		return FALSE
	if(beam_atom == src || beam_atom == holder)
		return FALSE
	// Blocks beams from triggering themselves, important to avoid infinite loops
	if(istype(beam_atom, /obj/effect/ebeam))
		return FALSE
	// Anti-revenant / anti-ghost guard
	if(beam_atom.invisibility)
		return FALSE
	// In general non-dense items should not block beams, but make special cases for things being thrown
	if(!beam_atom.density && !beam_atom.throwing)
		return FALSE
	// The actually important check. Ensures stuff like mobs trip it but stuff like laser projectiles don't
	if(beam_atom.pass_flags_self & beam_pass_flags)
		return FALSE
	if(isitem(beam_atom))
		var/obj/item/beam_item = beam_atom
		if(beam_item.item_flags & ABSTRACT)
			return FALSE

	return TRUE

#ifdef DMRUN
/obj/item/assembly/infra/proc/dmrun_atom_hits_beam(atom/movable/cand, turf/end_turf = null)
	if(!cand)
		return FALSE
	var/atom/start_loc = holder || src
	var/turf/start_turf = get_turf(start_loc)
	if(!isturf(start_turf))
		return FALSE
	var/turf/far_turf = end_turf || get_ranged_target_turf(start_turf, dir, max_beam_length + 1)
	if(!isturf(far_turf))
		return FALSE
	var/sx = dmrun_pixel_x(start_loc) + pixel_x
	var/sy = dmrun_pixel_y(start_loc) + pixel_y
	if(isnull(sx) || isnull(sy))
		return FALSE
	var/dir_dx = !!(dir & EAST) - !!(dir & WEST)
	var/dir_dy = !!(dir & NORTH) - !!(dir & SOUTH)
	var/ex = (far_turf.x - 1) * ICON_SIZE_X + pixel_x + dir_dx * (ICON_SIZE_X * 0.5)
	var/ey = (far_turf.y - 1) * ICON_SIZE_Y + pixel_y + dir_dy * (ICON_SIZE_Y * 0.5)
	return !!dmrun_ray_hits_atom(sx, sy, ex, ey, cand, 1)

/obj/item/assembly/infra/proc/dmrun_watch_mover(atom/movable/mover)
	if(!mover || QDELETED(mover))
		return
	if(!dmrun_watched_movers)
		dmrun_watched_movers = list()
	if(dmrun_watched_movers[mover])
		return
	dmrun_watched_movers[mover] = TRUE
	RegisterSignal(mover, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_watched_step))
	RegisterSignal(mover, COMSIG_MOVABLE_MOVED, PROC_REF(dmrun_watched_moved))
	RegisterSignal(mover, COMSIG_QDELETING, PROC_REF(dmrun_unwatch_mover))

/obj/item/assembly/infra/proc/dmrun_unwatch_mover(atom/movable/mover)
	SIGNAL_HANDLER
	if(!mover || !dmrun_watched_movers || !dmrun_watched_movers[mover])
		return
	dmrun_watched_movers -= mover
	UnregisterSignal(mover, list(COMSIG_DMRUN_PIXEL_STEP, COMSIG_MOVABLE_MOVED, COMSIG_QDELETING))

/obj/item/assembly/infra/proc/dmrun_clear_watched_movers()
	if(!length(dmrun_watched_movers))
		return
	var/list/to_clear = dmrun_watched_movers.Copy()
	dmrun_watched_movers = null
	for(var/atom/movable/mover as anything in to_clear)
		if(!QDELETED(mover))
			UnregisterSignal(mover, list(COMSIG_DMRUN_PIXEL_STEP, COMSIG_MOVABLE_MOVED, COMSIG_QDELETING))

/obj/item/assembly/infra/proc/dmrun_watched_moved(atom/movable/mover)
	SIGNAL_HANDLER
	if(!active_beam)
		dmrun_unwatch_mover(mover)
		return
	if(mover.loc == buffer_turf)
		return
	for(var/i in 2 to length(active_beam.elements))
		var/obj/effect/ebeam/elem = active_beam.elements[i]
		if(elem?.loc == mover.loc)
			return
	dmrun_unwatch_mover(mover)

/obj/item/assembly/infra/proc/dmrun_watched_step(atom/movable/mover)
	SIGNAL_HANDLER
	if(QDELETED(src) || !active_beam || !dmrun_cell_movement_enabled())
		dmrun_unwatch_mover(mover)
		return
	if(mover.loc == buffer_turf)
		if(!atom_blocks_beam(mover) || !dmrun_atom_hits_beam(mover, buffer_turf))
			dmrun_unwatch_mover(mover)
			make_beam()
		return
	var/obj/effect/ebeam/hit_elem
	for(var/i in 2 to length(active_beam.elements))
		var/obj/effect/ebeam/elem = active_beam.elements[i]
		if(elem?.loc == mover.loc)
			hit_elem = elem
			break
	if(!hit_elem)
		dmrun_unwatch_mover(mover)
		return
	if(!atom_blocks_beam(mover))
		return
	if(dmrun_atom_hits_beam(mover, mover.loc))
		dmrun_unwatch_mover(mover)
		beam_trigger(hit_elem, mover)

/obj/item/assembly/infra/proc/dmrun_emitter_pixel_step(atom/movable/source)
	SIGNAL_HANDLER
	if(on && secured)
		make_beam()
#endif

/// Checks if the passed turf (or something on it) can block the beam.
/obj/item/assembly/infra/proc/turf_blocks_beam(turf/beam_turf)
	if(beam_turf.density)
		return TRUE
	for(var/atom/movable/blocker as anything in beam_turf)
		if(atom_blocks_beam(blocker))
#ifdef DMRUN
			if(dmrun_cell_movement_enabled() && !dmrun_atom_hits_beam(blocker, beam_turf))
				continue
#endif
			return TRUE
	return FALSE

/// Used to refresh the beam in whatever context.
/// glide_seed/glide_time (from a predecessor beam's get_last_geometry) make the rebuilt beam glide
/// from the old position instead of snapping; left as defaults for non-movement refreshes.
/obj/item/assembly/infra/proc/make_beam(list/glide_seed = null, glide_time = 0)
	SHOULD_NOT_SLEEP(TRUE)

#ifdef DMRUN
	dmrun_clear_watched_movers()
#endif
	if(!isnull(buffer_turf))
		UnregisterSignal(buffer_turf, list(COMSIG_ATOM_EXITED, COMSIG_TURF_CHANGE))
		buffer_turf = null

	QDEL_NULL(active_beam)
	if(!on || !secured)
		return

	var/atom/start_loc = holder || src
	var/turf/start_turf = start_loc.loc
	if(!istype(start_turf))
		return
	// One extra turf is added to max length to get an extra buffer
	var/list/turf/potential_turfs = get_line(start_turf, get_ranged_target_turf(start_turf, dir, max_beam_length + 1))
	if(!length(potential_turfs))
		return

	var/list/turf/final_turfs = list()
	for(var/turf/target_turf as anything in potential_turfs)
		if(target_turf != start_turf && turf_blocks_beam(target_turf))
			break
		final_turfs += target_turf

	if(!length(final_turfs))
		return

	var/turf/last_turf = final_turfs[length(final_turfs)]
	buffer_turf = get_step(last_turf, dir)

	active_beam = start_loc.Beam(
		BeamTarget = last_turf,
		beam_type = /obj/effect/ebeam/reacting/infrared,
		icon = 'icons/effects/beam.dmi',
		icon_state = "infrared",
		emissive = TRUE,
		override_target_pixel_x = pixel_x,
		override_target_pixel_y = pixel_y,
		glide_seed = glide_seed,
		glide_time = glide_time,
	)
	RegisterSignal(active_beam, COMSIG_BEAM_ENTERED, PROC_REF(beam_entered))
	RegisterSignal(active_beam, COMSIG_BEAM_TURFS_CHANGED, PROC_REF(beam_turfs_changed))
	update_visible()
	// Buffer can be null (if we're at map edge for an example) but this fine
	if(!isnull(buffer_turf))
		// We need to check the state of the turf at the end of the beam, to determine when we need to re-grow (if blocked)
		RegisterSignal(buffer_turf, COMSIG_ATOM_EXITED, PROC_REF(buffer_exited))
		RegisterSignal(buffer_turf, COMSIG_TURF_CHANGE, PROC_REF(buffer_changed))
#ifdef DMRUN
	if(dmrun_cell_movement_enabled())
		for(var/turf/beam_tile as anything in final_turfs)
			if(beam_tile == start_turf)
				continue
			for(var/atom/movable/cand as anything in beam_tile)
				if(atom_blocks_beam(cand))
					dmrun_watch_mover(cand)
		if(!isnull(buffer_turf))
			for(var/atom/movable/blocker as anything in buffer_turf)
				if(atom_blocks_beam(blocker) && dmrun_atom_hits_beam(blocker, buffer_turf))
					dmrun_watch_mover(blocker)
#endif

/obj/item/assembly/infra/proc/beam_entered(datum/beam/source, obj/effect/ebeam/hit, atom/movable/entered)
	SIGNAL_HANDLER

	// First doesn't count
	if(hit == active_beam.elements[1])
		return
	if(!atom_blocks_beam(entered))
		return
#ifdef DMRUN
	if(dmrun_cell_movement_enabled() && !dmrun_atom_hits_beam(entered, hit.loc))
		dmrun_watch_mover(entered)
		return
#endif

	beam_trigger(hit, entered)

/obj/item/assembly/infra/proc/beam_turfs_changed(datum/beam/source, list/datum/callback/post_change_callbacks)
	SIGNAL_HANDLER
	// If the turfs changed it's possible something is now blocking it, remake when done
	post_change_callbacks += CALLBACK(src, PROC_REF(make_beam))

/obj/item/assembly/infra/proc/buffer_exited(turf/source, atom/movable/exited, ...)
	SIGNAL_HANDLER

	if(!atom_blocks_beam(exited))
		return

	make_beam()

/obj/item/assembly/infra/proc/buffer_changed(turf/source, path, list/new_baseturfs, flags, list/datum/callback/post_change_callbacks)
	SIGNAL_HANDLER

	post_change_callbacks += CALLBACK(src, PROC_REF(make_beam))

/obj/item/assembly/infra/proc/beam_trigger(obj/effect/ebeam/hit, atom/movable/entered)
	make_beam()
	if(!COOLDOWN_FINISHED(src, next_activate))
		return

	pulse()
	audible_message(
		message = span_infoplain(LANG("obj.a31e23785cc68a0a", list(icon2html(src, hearers(holder || src))))),
		hearing_distance = hearing_range,
	)
	playsound(src, 'sound/machines/beep/triple_beep.ogg', ASSEMBLY_BEEP_VOLUME, TRUE, extrarange = hearing_range - SOUND_RANGE + 1, falloff_distance = hearing_range)
	COOLDOWN_START(src, next_activate, 3 SECONDS)

/obj/item/assembly/infra/activate()
	. = ..()
	if(!.)
		return

	toggle_on()

/obj/item/assembly/infra/toggle_secure()
	. = ..()
	make_beam()

/// Toggles the beam on or off.
/obj/item/assembly/infra/proc/toggle_on()
	on = !on
	make_beam()
	update_appearance()

/// Toggles the visibility of the beam.
/obj/item/assembly/infra/proc/toggle_visible()
	visible = !visible
	update_visible()
	update_appearance()

/// Updates the visibility of the beam (if active).
/obj/item/assembly/infra/proc/update_visible()
	if(visible)
		for(var/obj/effect/ebeam/beam as anything in active_beam?.elements)
			beam.RemoveInvisibility(REF(src))
	else
		for(var/obj/effect/ebeam/beam as anything in active_beam?.elements)
			beam.SetInvisibility(INVISIBILITY_ABSTRACT, REF(src))

/obj/item/assembly/infra/vv_edit_var(var_name, var_value)
	. = ..()
	if(!.)
		return
	switch(var_name)
		if(NAMEOF(src, visible))
			update_visible()
			update_appearance()

		if(NAMEOF(src, on), NAMEOF(src, max_beam_length), NAMEOF(src, beam_pass_flags))
			make_beam()
			update_appearance()

/obj/item/assembly/infra/update_appearance(updates)
	. = ..()
	holder?.update_appearance(updates)

/obj/item/assembly/infra/update_overlays()
	. = ..()
	attached_overlays = list()
	if(on)
		attached_overlays += "[base_icon_state]_on"

	. += attached_overlays

/obj/item/assembly/infra/dropped()
	. = ..()
	if(holder)
		holder_movement() //sync the dir of the device as well if it's contained in a TTV or an assembly holder
	else
		make_beam()

/obj/item/assembly/infra/on_attach()
	. = ..()
#ifdef DMRUN
	if(holder)
		RegisterSignal(holder, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_emitter_pixel_step), override = TRUE)
#endif
	make_beam()
	holder.set_dir_on_move = set_dir_on_move

/obj/item/assembly/infra/on_detach()
#ifdef DMRUN
	if(holder)
		UnregisterSignal(holder, COMSIG_DMRUN_PIXEL_STEP)
#endif
	holder.set_dir_on_move = initial(holder.set_dir_on_move)
	. = ..()
	if(!.)
		return
	make_beam()

/obj/item/assembly/infra/Moved(atom/old_loc, movement_dir, forced, list/old_locs, momentum_change)
	var/list/glide_seed = active_beam?.get_last_geometry()
	. = ..()
	if(loc == old_loc)
		return
	if(!visible || forced || !movement_dir || !Adjacent(old_loc))
		make_beam()
		return
	var/glide_time = ICON_SIZE_ALL / max(glide_size, MIN_GLIDE_SIZE) * world.tick_lag * GLOB.glide_size_multiplier
	make_beam(glide_seed, glide_time)

/obj/item/assembly/infra/setDir(newdir)
	var/prev_dir = dir
	. = ..()
	if(dir == prev_dir)
		return
	make_beam()

/obj/item/assembly/infra/ui_status(mob/user, datum/ui_state/state)
	return is_secured(user) ? ..() : UI_CLOSE

/obj/item/assembly/infra/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "InfraredEmitter", name)
		ui.open()

/obj/item/assembly/infra/ui_data(mob/user)
	var/list/data = list()
	data["on"] = on
	data["visible"] = visible
	return data

/obj/item/assembly/infra/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return .

	switch(action)
		if("power")
			toggle_on()
			return TRUE
		if("visibility")
			toggle_visible()
			return TRUE

// Beam subtype for the infrared emitter
/obj/effect/ebeam/reacting/infrared
	name = "infrared beam"
	alpha = 175
