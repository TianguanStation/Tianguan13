// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
/datum/element/climbable
	element_flags = ELEMENT_BESPOKE | ELEMENT_DETACH_ON_HOST_DESTROY // Detach for turfs
	argument_hash_start_idx = 2
	///Time it takes to climb onto the object
	var/climb_time
	///Stun duration for when you get onto the object
	var/climb_stun
	///Assoc list of object being climbed on - climbers.  This allows us to check who needs to be shoved off a climbable object when its clicked on.
	var/list/current_climbers

/datum/element/climbable/Attach(
	datum/target,
	climb_time = 2 SECONDS,
	climb_stun = 2 SECONDS,
)
	. = ..()

	if(!isatom(target) || isarea(target))
		return ELEMENT_INCOMPATIBLE
	src.climb_time = climb_time
	src.climb_stun = climb_stun

	RegisterSignal(target, COMSIG_ATOM_ATTACK_HAND, PROC_REF(attack_hand))
	RegisterSignal(target, COMSIG_ATOM_EXAMINE_TAGS, PROC_REF(get_examine_tags))
	RegisterSignal(target, COMSIG_MOUSEDROPPED_ONTO, PROC_REF(mousedrop_receive))
	ADD_TRAIT(target, TRAIT_CLIMBABLE, ELEMENT_TRAIT(type))

/datum/element/climbable/Detach(datum/target)
	UnregisterSignal(target, list(COMSIG_ATOM_ATTACK_HAND, COMSIG_ATOM_EXAMINE_TAGS, COMSIG_MOUSEDROPPED_ONTO, COMSIG_ATOM_BUMPED))
	REMOVE_TRAIT(target, TRAIT_CLIMBABLE, ELEMENT_TRAIT(type))
	return ..()

///Someone inspected our embeddable item
/datum/element/climbable/proc/get_examine_tags(atom/source, mob/user, list/examine_list)
	SIGNAL_HANDLER

	examine_list["climbable"] = "It looks like it can be climbed on."

/datum/element/climbable/proc/can_climb(atom/source, mob/user)
	if (!source.IsReachableBy(user))
		return FALSE
	//To jump over a railing you have to be standing next to it, not far behind it.
	if(source.flags_1 & ON_BORDER_1 && user.loc != source.loc)
#ifdef DMRUN
		if(dmrun_cell_movement_enabled())
			var/ux = dmrun_pixel_x(user)
			var/uy = dmrun_pixel_y(user)
			var/sx = dmrun_pixel_x(source)
			var/sy = dmrun_pixel_y(source)
			if(isnum(ux) && isnum(uy) && isnum(sx) && isnum(sy))
				var/behind_dir = NONE
				if(ux < sx - ICON_SIZE_X * 0.5)
					behind_dir |= EAST
				else if(ux >= sx + ICON_SIZE_X * 0.5)
					behind_dir |= WEST
				if(uy < sy - ICON_SIZE_Y * 0.5)
					behind_dir |= NORTH
				else if(uy >= sy + ICON_SIZE_Y * 0.5)
					behind_dir |= SOUTH
				if((behind_dir & source.dir) == source.dir)
					return FALSE
				return TRUE
#endif
		var/dir_step = get_dir(user, source.loc)
		if((dir_step & source.dir) == source.dir)
			return FALSE
	return TRUE

/datum/element/climbable/proc/attack_hand(atom/climbed_thing, mob/user)
	SIGNAL_HANDLER
	var/list/climbers = LAZYACCESS(current_climbers, climbed_thing)
	for(var/i in climbers)
		var/mob/living/structure_climber = i
		if(structure_climber == user)
			return
		user.changeNext_move(CLICK_CD_MELEE)
		user.do_attack_animation(climbed_thing)
		structure_climber.Paralyze(40)
		structure_climber.visible_message(span_warning(LANG("datum.e1072e0852faee94", list(structure_climber, climbed_thing))), span_warning(LANG("datum.a148e446bebf8093", list(climbed_thing))), span_hear(LANG("datum.1a82c789ad4786da", list(structure_climber))))


/datum/element/climbable/proc/climb_structure(atom/climbed_thing, mob/living/user, params)
	if(!can_climb(climbed_thing, user))
		return
	climbed_thing.add_fingerprint(user)
	user.visible_message(span_warning(LANG("datum.9ee22a17c977fc6e", list(user, climbed_thing))), \
								span_notice(LANG("datum.865c668b04fe63f2", list(climbed_thing))))
	// Time in deciseoncds it takes to complete the climb do_after()
	var/adjusted_climb_time = climb_time
	// Time in deciseonds that the mob is stunned after climbing successfully.
	var/adjusted_climb_stun = climb_stun
	// Our climbers fitness level, which removes some climb time and speeds up our climbing do_after, assuming they worked out
	var/fitness_level = user.mind?.get_skill_level(/datum/skill/athletics) - 1
	adjusted_climb_time = clamp(adjusted_climb_time - fitness_level, 1, climb_time) //Here we adjust the number of deciseconds we shave off per level of fitness, with a minimum of 1 decisecond and a maximum of climb_time (just in case)

	var/obj/item/organ/cyberimp/chest/spine/potential_spine = user.get_organ_slot(ORGAN_SLOT_SPINE)
	if(istype(potential_spine))
		adjusted_climb_time *= potential_spine.athletics_boost_multiplier
		adjusted_climb_stun *= potential_spine.athletics_boost_multiplier

	if(HAS_TRAIT(user, TRAIT_HANDS_BLOCKED)) //climbing takes twice as long without help from the hands.
		adjusted_climb_time *= 2
	if(isalien(user))
		adjusted_climb_time *= 0.25 //aliens are terrifyingly fast
	if(HAS_TRAIT(user, TRAIT_FREERUNNING)) //do you have any idea how fast I am???
		adjusted_climb_time *= 0.8
		adjusted_climb_stun *= 0.8
	if(HAS_TRAIT(user, TRAIT_STUBBY_BODY)) //hold on, gimme a moment, my tiny legs can't get over the goshdamn table
		adjusted_climb_time *= 1.5
		adjusted_climb_stun *= 1.5
#ifdef DMRUN
	var/climber_scale = dmrun_mob_scale(user)
	var/thing_scale = dmrun_effective_scale(climbed_thing)
	if(climber_scale >= thing_scale * 2.5)
		adjusted_climb_time = 0
		adjusted_climb_stun = 0
	else if(climber_scale <= thing_scale * 0.55)
		adjusted_climb_time *= 1.5
#endif
	LAZYADDASSOCLIST(current_climbers, climbed_thing, user)
	if(do_after(user, adjusted_climb_time, climbed_thing))
		if(QDELETED(climbed_thing)) //Checking if structure has been destroyed
			return
		if(do_climb(climbed_thing, user, params))
			user.visible_message(span_warning(LANG("datum.574fa0b20f9cf3f5", list(user, climbed_thing))), \
								span_notice(LANG("datum.a92461a5b9a965cd", list(climbed_thing))))
			log_combat(user, climbed_thing, "climbed onto")
			if(adjusted_climb_stun)
				user.Stun(adjusted_climb_stun)
			var/atom/movable/buckle_target = climbed_thing
			if(istype(buckle_target))
#ifdef DMRUN
				var/is_giant_on_table = istype(buckle_target, /obj/structure/table) && (HAS_TRAIT(user, TRAIT_OVERSIZED) || dmrun_mob_scale(user) >= dmrun_effective_scale(buckle_target) * 1.75)
				if(buckle_target.is_buckle_possible(user) && !is_giant_on_table)
#else
				if(buckle_target.is_buckle_possible(user) && !(istype(buckle_target, /obj/structure/table) && HAS_TRAIT(user, TRAIT_OVERSIZED))) // BUBBER EDIT CHANGE - Skip buckling if this is an Oversized player on a table (they should use Alt+drag to sit) - Original: if(buckle_target.is_buckle_possible(user))
#endif
					buckle_target.buckle_mob(user)
			user.mind?.adjust_experience(/datum/skill/athletics, round(ATHLETICS_SKILL_MISC_EXP/(fitness_level || 1), 1)) //Get a bit fitter with every climb. But it has diminishing returns at a certain point.
		else
			to_chat(user, span_warning(LANG("datum.ce56a1d916327ed9", list(climbed_thing))))
	LAZYREMOVEASSOC(current_climbers, climbed_thing, user)


/datum/element/climbable/proc/do_climb(atom/climbed_thing, mob/living/user, params)
	if(!can_climb(climbed_thing, user))
		return
	climbed_thing.set_density(FALSE)
	var/dir_step = get_dir(user, climbed_thing.loc)
#ifdef DMRUN
	var/pixel_mode = dmrun_cell_movement_enabled()
	var/turf/target_turf = get_turf(climbed_thing)
#endif
	var/same_loc = climbed_thing.loc == user.loc
	// on-border objects can be vaulted over and into the next turf.
	// The reverse dir check is for when normal behavior should apply instead (e.g. John Doe hops east of a railing facing west, ending on the same turf as it).
#ifdef DMRUN
	var/on_border_front = FALSE
	if(pixel_mode && (climbed_thing.flags_1 & ON_BORDER_1) && !same_loc)
		var/ux = dmrun_pixel_x(user)
		var/uy = dmrun_pixel_y(user)
		var/sx = dmrun_pixel_x(climbed_thing)
		var/sy = dmrun_pixel_y(climbed_thing)
		if(isnum(ux) && isnum(uy) && isnum(sx) && isnum(sy))
			if((climbed_thing.dir & EAST) && ux >= sx + 12)
				on_border_front = TRUE
			else if((climbed_thing.dir & WEST) && ux <= sx - 12)
				on_border_front = TRUE
			if((climbed_thing.dir & NORTH) && uy >= sy + 12)
				on_border_front = TRUE
			else if((climbed_thing.dir & SOUTH) && uy <= sy - 12)
				on_border_front = TRUE
		else if(dir_step & REVERSE_DIR(climbed_thing.dir))
			on_border_front = TRUE
	if((climbed_thing.flags_1 & ON_BORDER_1) && (same_loc || (pixel_mode ? !on_border_front : !(dir_step & REVERSE_DIR(climbed_thing.dir)))))
#else
	if(climbed_thing.flags_1 & ON_BORDER_1 && (same_loc || !(dir_step & REVERSE_DIR(climbed_thing.dir))))
#endif
		//it can be vaulted over in two different cardinal directions. we choose one.
		if(ISDIAGONALDIR(climbed_thing.dir) && same_loc)
			if(params) //we check the icon x and y parameters of the click-drag to determine step_dir.
				var/list/modifiers = params2list(params)
				var/x_dist = (text2num(LAZYACCESS(modifiers, ICON_X)) - ICON_SIZE_X/2) * (climbed_thing.dir & WEST ? -1 : 1)
				var/y_dist = (text2num(LAZYACCESS(modifiers, ICON_Y)) - ICON_SIZE_Y/2) * (climbed_thing.dir & SOUTH ? -1 : 1)
				dir_step = (x_dist >= y_dist ? (EAST|WEST) : (NORTH|SOUTH)) & climbed_thing.dir
#ifdef DMRUN
			target_turf = get_step(user, dir_step)
#endif
		else
#ifdef DMRUN
			target_turf = get_step(climbed_thing, climbed_thing.dir)
			dir_step = get_dir(user, target_turf)
#else
			dir_step = get_dir(user, get_step(climbed_thing, climbed_thing.dir))
#endif
#ifdef DMRUN
	if(pixel_mode && same_loc && !(climbed_thing.flags_1 & ON_BORDER_1))
		// Under pixel movement, a small mob standing flush beside a crate/table can already share
		// climbed_thing.loc without overlapping it. Climb onto climbed_thing's pixel center directly.
		var/list/u_box = dmrun_nav_box(user)
		var/list/c_box = dmrun_nav_box(climbed_thing)
		if(u_box && c_box && !dmrun_boxes_overlap(u_box, c_box))
			var/atom/movable/same_climbed_movable = ismovable(climbed_thing) ? climbed_thing : null
			var/target_sx = same_climbed_movable ? same_climbed_movable.step_x : 0
			var/target_sy = same_climbed_movable ? same_climbed_movable.step_y : 0
			var/old_sx = user.step_x
			var/old_sy = user.step_y
			dmrun_set_cell_step(user, target_sx, target_sy)
			user.dmrun_sync_attachments()
			if(LAZYACCESS(user._listen_lookup, COMSIG_DMRUN_PIXEL_STEP))
				SEND_SIGNAL(user, COMSIG_DMRUN_PIXEL_STEP, old_sx, old_sy, user.step_x, user.step_y)
			. = TRUE
		else
			. = step(user, dir_step)
	else if(pixel_mode && target_turf && get_dist(user, target_turf) > 1)
		if(step(user, get_dir(user, target_turf)) && !QDELETED(user) && !QDELETED(climbed_thing) && user.loc != target_turf)
			. = step(user, get_dir(user, target_turf))
		else
			. = (!QDELETED(user) && user.loc == target_turf)
	else
		. = step(user, dir_step)
	if(. && pixel_mode && !QDELETED(user) && !QDELETED(climbed_thing) && !(climbed_thing.flags_1 & ON_BORDER_1) && user.loc == climbed_thing.loc && ismovable(climbed_thing))
		var/atom/movable/climbed_movable = climbed_thing
		if(user.step_x != climbed_movable.step_x || user.step_y != climbed_movable.step_y)
			var/old_sx2 = user.step_x
			var/old_sy2 = user.step_y
			dmrun_set_cell_step(user, climbed_movable.step_x, climbed_movable.step_y)
			user.dmrun_sync_attachments()
			if(LAZYACCESS(user._listen_lookup, COMSIG_DMRUN_PIXEL_STEP))
				SEND_SIGNAL(user, COMSIG_DMRUN_PIXEL_STEP, old_sx2, old_sy2, user.step_x, user.step_y)
#else
	. = step(user, dir_step)
#endif
	if(!QDELETED(climbed_thing))
		climbed_thing.set_density(TRUE)

///Handles climbing onto the atom when you click-drag
/datum/element/climbable/proc/mousedrop_receive(atom/climbed_thing, atom/movable/dropped_atom, mob/user, params)
	SIGNAL_HANDLER

	if(user != dropped_atom || !isliving(dropped_atom))
		return
	if(!HAS_TRAIT(dropped_atom, TRAIT_FENCE_CLIMBER) && !HAS_TRAIT(dropped_atom, TRAIT_CAN_HOLD_ITEMS)) // If you can hold items you can probably climb a fence
		return
	var/mob/living/living_target = dropped_atom

	// BUBBER EDIT ADDITION BEGIN - OVERSIZED QUIRK
	// Check if this is an Oversized player trying to sit on a table with Alt held
	var/list/modifiers = params2list(params)
#ifdef DMRUN
	if(istype(climbed_thing, /obj/structure/table) && (HAS_TRAIT(living_target, TRAIT_OVERSIZED) || dmrun_mob_scale(living_target) >= dmrun_effective_scale(climbed_thing) * 1.75) && LAZYACCESS(modifiers, ALT_CLICK))
#else
	if(istype(climbed_thing, /obj/structure/table) && HAS_TRAIT(living_target, TRAIT_OVERSIZED) && LAZYACCESS(modifiers, ALT_CLICK))
#endif
		if(living_target.mobility_flags & MOBILITY_MOVE)
			INVOKE_ASYNC(src, PROC_REF(sit_on_table), climbed_thing, living_target)
		return COMPONENT_CANCEL_MOUSEDROPPED_ONTO
	// BUBBER EDIT ADDITION END - OVERSIZED QUIRK

	if(living_target.mobility_flags & MOBILITY_MOVE)
		INVOKE_ASYNC(src, PROC_REF(climb_structure), climbed_thing, living_target, params)
	return COMPONENT_CANCEL_MOUSEDROPPED_ONTO
