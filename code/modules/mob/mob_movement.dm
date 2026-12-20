// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
/**
 * If your mob is conscious, drop the item in the active hand
 *
 * This is a hidden verb, likely for binding with winset for hotkeys
 */
GAME_VERB_HIDDEN(/client, drop_item, "drop item")
	if(!iscyborg(mob) && !IS_UNCONSCIOUS_OR_CRIT(mob))
		mob.dropItemToGround(mob.get_active_held_item())
	return
#ifdef DMRUN
/client
	/// Legacy slow-step tracking vars retained for hot-reload compatibility.
	var/tmp/mob/dmrun_slow_step_mob
	var/tmp/atom/dmrun_slow_step_loc
	var/tmp/dmrun_slow_step_dir = NONE
	var/tmp/dmrun_slow_step_x
	var/tmp/dmrun_slow_step_y
#endif

/**
 * Move a client in a direction
 *
 * Huge proc, has a lot of functionality
 *
 * Mostly it will despatch to the mob that you are the owner of to actually move
 * in the physical realm
 *
 * Things that stop you moving as a mob:
 * * world time being less than your next move_delay
 * * not being in a mob, or that mob not having a loc
 * * missing the n and direction parameters
 * * being in remote control of an object (calls Moveobject instead)
 * * being dead (it ghosts you instead)
 *
 * Things that stop you moving as a mob living (why even have OO if you're just shoving it all
 * in the parent proc with istype checks right?):
 * * having incorporeal_move set (calls Process_Incorpmove() instead)
 * * being grabbed
 * * being buckled (relaymove() is called to the buckled atom instead)
 * * having your loc be some other mob (relaymove() is called on that mob instead)
 * * Not having MOBILITY_MOVE
 * * Failing Process_Spacemove() call
 *
 * At this point, if the mob is is confused, then a random direction and target turf will be calculated for you to travel to instead
 *
 * Now the parent call is made (to the byond builtin move), which moves you
 *
 * Some final move delay calculations (doubling if you moved diagonally successfully)
 *
 * if mob throwing is set I believe it's unset at this point via a call to finalize
 *
 * Finally if you're pulling an object and it's dense, you are turned 180 after the move
 * (if you ask me, this should be at the top of the move so you don't dance around)
 *
 */
#ifdef DMRUN_CAP_EARLY_OBSERVER_VIEW
/client/var/tmp/mob/dead/observer/dmrun_observer_step_pending
/client/var/tmp/dmrun_observer_step_at
/client/var/tmp/dmrun_observer_step_dir
/client/var/tmp/dmrun_observer_release_at
#endif

#ifdef DMRUN
/client/var/tmp/mob/dead/observer/dmrun_previous_observer_step

/client/Move(new_loc, direct, dmrun_continued_hold = null)
#else
/client/Move(new_loc, direct)
#endif
#ifdef DMRUN_CAP_EARLY_OBSERVER_VIEW
	var/mob/dead/observer/early_observer = dmrun_observer_step_at == world.time && (direct & dmrun_observer_step_dir) ? dmrun_observer_step_pending : null
	dmrun_observer_step_pending = null
#endif
	if(world.time < move_delay) //do not move anything ahead of this check please
		return FALSE
	next_move_dir_add = NONE
	next_move_dir_sub = NONE
	var/old_move_delay = move_delay
	move_delay = world.time + world.tick_lag //this is here because Move() can now be called mutiple times per tick
	if(!direct || !new_loc)
		return FALSE
	if(!mob?.loc)
		return FALSE
#ifdef DMRUN
	var/pixel_motion = dmrun_cell_movement_enabled()
	var/can_incorp_pixel = pixel_motion && isliving(mob) && isturf(mob.loc) && !mob.anchored && !mob.throwing && !mob.currently_z_moving && (mob.incorporeal_move == INCORPOREAL_MOVE_BASIC || mob.incorporeal_move == INCORPOREAL_MOVE_JAUNT)
	if((mob.step_x || mob.step_y) && (!pixel_motion || (!mob.dmrun_can_pixel_move() && !mob.dmrun_has_riding_step() && !can_incorp_pixel)))
		dmrun_set_cell_step(mob, 0, 0)
#endif
	if(HAS_TRAIT(mob, TRAIT_NO_TRANSFORM))
		return FALSE //This is sorta the goto stop mobs from moving trait
	if(!isliving(mob))
		if(SEND_SIGNAL(mob, COMSIG_MOB_CLIENT_PRE_NON_LIVING_MOVE, new_loc, direct) & COMSIG_MOB_CLIENT_BLOCK_PRE_NON_LIVING_MOVE)
			return FALSE
#ifdef DMRUN
		if(pixel_motion && isobserver(mob) && mob.dmrun_can_pixel_move())
			var/mob/dead/observer/observer = mob
			// Continuing keyboard input keeps a full stride across skipped subsystem ticks.
			// Direct Move() calls still use their original tick-based behavior.
			var/continued = isnull(dmrun_continued_hold) ? old_move_delay == world.time : dmrun_continued_hold && dmrun_previous_observer_step == observer
			var/stride = continued ? ICON_SIZE_ALL : ICON_SIZE_ALL / 2
			observer.set_glide_size(ICON_SIZE_ALL)
#ifdef DMRUN_CAP_EARLY_OBSERVER_VIEW
			var/publish_early = early_observer == observer && eye == observer && observer.focus == observer && !movement_locked && !observer.orbiting && !observer.following && !observer.observetarget
#endif
			. = !!observer.dmrun_step_direction(direct, stride)
			if(.)
				dmrun_previous_observer_step = observer
#ifdef DMRUN_CAP_INPUT_OBSERVER_VIEW
				if(!isnull(dmrun_continued_hold))
					dmrun_queue_input_observer_view(src, observer)
#endif
#ifdef DMRUN_CAP_EARLY_OBSERVER_VIEW
				if(publish_early && mob == observer && eye == observer && observer.focus == observer && !observer.orbiting && !observer.following && !observer.observetarget)
					dmrun_publish_observer_step(src, observer, direct)
#endif
			return
#endif
		return mob.Move(new_loc, direct)
	if(mob.stat == DEAD)
		mob.ghostize()
		return FALSE
	if(SEND_SIGNAL(mob, COMSIG_MOB_CLIENT_PRE_LIVING_MOVE, new_loc, direct) & COMSIG_MOB_CLIENT_BLOCK_PRE_LIVING_MOVE)
		return FALSE

	var/mob/living/L = mob //Already checked for isliving earlier
	if(L.incorporeal_move && !is_secret_level(mob.z)) //Move though walls
		Process_Incorpmove(direct)
		return FALSE

	if(mob.remote_control) //we're controlling something, our movement is relayed to it
		return mob.remote_control.relaymove(mob, direct)

	if(isAI(mob))
		var/mob/living/silicon/ai/smoovin_ai = mob
		return smoovin_ai.AIMove(direct)

	if(Process_Grab()) //are we restrained by someone's grip?
		return

	if(mob.buckled) //if we're buckled to something, tell it we moved.
		return mob.buckled.relaymove(mob, direct)

	if(!(L.mobility_flags & MOBILITY_MOVE))
		return FALSE

	if(ismovable(mob.loc)) //Inside an object, tell it we moved
		var/atom/loc_atom = mob.loc
		return loc_atom.relaymove(mob, direct)

	if(!mob.Process_Spacemove(direct))
		return FALSE

	if(SEND_SIGNAL(mob, COMSIG_MOB_CLIENT_PRE_MOVE, args) & COMSIG_MOB_CLIENT_BLOCK_PRE_MOVE)
		return FALSE

	//We are now going to move
	var/add_delay = mob.cached_multiplicative_slowdown
	var/glide_delay = add_delay
	if(NSCOMPONENT(direct) && EWCOMPONENT(direct))
		glide_delay = FLOOR(glide_delay * sqrt(2), world.tick_lag)
	mob.set_glide_size(DELAY_TO_GLIDE_SIZE(glide_delay)) // set it now in case of pulled objects
	//If the move was recent, count using old_move_delay
	//We want fractional behavior and all
	if(old_move_delay + world.tick_lag > world.time)
		//Yes this makes smooth movement stutter if add_delay is too fractional
		//Yes this is better then the alternative
		move_delay = old_move_delay
	else
		move_delay = world.time

	//Basically an optional override for our glide size
	//Sometimes you want to look like you're moving with a delay you don't actually have yet
	visual_delay = 0
	var/old_dir = mob.dir
	var/old_loc = mob.loc

#ifdef DMRUN
	var/cardinal_delay = add_delay
	var/stride = ICON_SIZE_ALL
	var/exact_stride = ICON_SIZE_ALL
	var/next_accum = 0
	var/use_pixel_step = FALSE
	if(pixel_motion && L == mob && L.dmrun_can_pixel_move())
		// Fractional Bresenham pixel accumulator keeps server steps landing on every
		// world.tick_lag tick at the exact target average tile velocity (fast mobs substep in <=16px chunks).
		use_pixel_step = TRUE
		var/tile_delay = max(glide_delay, world.tick_lag)
		if(world.time - L.dmrun_pixel_accum_time > 3 * world.tick_lag)
			L.dmrun_pixel_accum = 0
		L.dmrun_pixel_accum = clamp(L.dmrun_pixel_accum, 0, 1)
		exact_stride = ICON_SIZE_ALL * world.tick_lag / tile_delay
		L.dmrun_pixel_accum_time = world.time
		if(exact_stride < 1)
			stride = 1
			next_accum = 1
		else
			next_accum = L.dmrun_pixel_accum + exact_stride
			stride = clamp(floor(next_accum), 1, ICON_SIZE_ALL)
	var/pixel_step_direction = NONE
	if(use_pixel_step)
		pixel_step_direction = L.dmrun_step_direction(direct, stride)
		. = !!pixel_step_direction
		if(.)
			L.dmrun_pixel_accum = clamp(next_accum - stride, 0, 1)
		else
			L.dmrun_pixel_accum = 0
	else
		. = ..()
#else
	. = ..()
#endif

	if((direct & (direct - 1)) && mob.loc == new_loc) //moved diagonally successfully
		add_delay = FLOOR(add_delay * sqrt(2), world.tick_lag)
#ifdef DMRUN
	var/pixel_step_delay = ISDIAGONALDIR(pixel_step_direction) ? glide_delay : cardinal_delay
	if(pixel_step_direction)
		add_delay = (exact_stride < 1) ? max(world.tick_lag, max(pixel_step_delay, world.tick_lag) * stride / ICON_SIZE_ALL) : world.tick_lag
#endif

	var/after_glide = 0
	if(visual_delay)
		after_glide = visual_delay
	else
#ifdef DMRUN
		after_glide = DELAY_TO_GLIDE_SIZE(pixel_step_direction ? pixel_step_delay : add_delay)
#else
		after_glide = DELAY_TO_GLIDE_SIZE(add_delay)
#endif

	mob.set_glide_size(after_glide)

	move_delay += add_delay
	if(.) // If mob is null here, we deserve the runtime
		if(mob.throwing)
			mob.throwing.finalize(FALSE)

		// At this point we've moved the client's attached mob. This is one of the only ways to guess that a move was done
		// as a result of player input and not because they were pulled or any other magic.
#ifdef DMRUN
		if(!pixel_step_direction || mob.loc != old_loc)
			SEND_SIGNAL(mob, COMSIG_MOB_CLIENT_MOVED, direct, old_dir, old_loc)
#else
		SEND_SIGNAL(mob, COMSIG_MOB_CLIENT_MOVED, direct, old_dir, old_loc)
#endif

	var/atom/movable/P = mob.pulling
	if(P && !ismob(P) && P.density)
		mob.setDir(REVERSE_DIR(mob.dir))

/**
 * Checks to see if you're being grabbed and if so attempts to break it
 *
 * Called by client/Move()
 */
/client/proc/Process_Grab()
	if(!mob.pulledby)
		return FALSE
	if(mob.pulledby == mob.pulling && mob.pulledby.grab_state == GRAB_PASSIVE) //Don't autoresist passive grabs if we're grabbing them too.
		return FALSE
	if(HAS_TRAIT(mob, TRAIT_INCAPACITATED))
		COOLDOWN_START(src, move_delay, 1 SECONDS)
		return TRUE
	else if(HAS_TRAIT(mob, TRAIT_RESTRAINED))
		COOLDOWN_START(src, move_delay, 1 SECONDS)
		to_chat(src, span_warning(LANG("client.ef7e6e938e1bfcc0", null)))
		return TRUE
	return !mob.resist_grab(TRUE)


/**
 * Allows mobs to ignore density and phase through objects
 *
 * Called by client/Move()
 *
 * The behaviour depends on the incorporeal_move value of the mob
 *
 * * INCORPOREAL_MOVE_BASIC - forceMoved to the next tile with no stop
 * * INCORPOREAL_MOVE_SHADOW  - the same but leaves a cool effect path
 * * INCORPOREAL_MOVE_JAUNT - the same but blocked by holy tiles
 *
 * You'll note this is another mob living level proc living at the client level
 */
/client/proc/Process_Incorpmove(direct)
	var/turf/mobloc = get_turf(mob)
	if(!isliving(mob))
		return
	var/mob/living/L = mob
	switch(L.incorporeal_move)
		if(INCORPOREAL_MOVE_BASIC)
#ifdef DMRUN
			if(dmrun_incorporeal_pixel_step(L, direct, FALSE))
				return TRUE
#endif
			var/T = get_step(L,direct)
			if(T)
				L.forceMove(T)
			L.setDir(direct)
		if(INCORPOREAL_MOVE_SHADOW)
			if(prob(50))
				var/locx
				var/locy
				switch(direct)
					if(NORTH)
						locx = mobloc.x
						locy = (mobloc.y+2)
						if(locy>world.maxy)
							return
					if(SOUTH)
						locx = mobloc.x
						locy = (mobloc.y-2)
						if(locy<1)
							return
					if(EAST)
						locy = mobloc.y
						locx = (mobloc.x+2)
						if(locx>world.maxx)
							return
					if(WEST)
						locy = mobloc.y
						locx = (mobloc.x-2)
						if(locx<1)
							return
					else
						return
				var/target = locate(locx,locy,mobloc.z)
				if(target)
					L.forceMove(target)
					var/limit = 2//For only two trailing shadows.
					for(var/turf/T in get_line(mobloc, L.loc))
						new /obj/effect/temp_visual/dir_setting/ninja/shadow(T, L.dir)
						limit--
						if(limit <= 0)
							break
			else
				new /obj/effect/temp_visual/dir_setting/ninja/shadow(mobloc, L.dir)
				var/T = get_step(L,direct)
				if(T)
					L.forceMove(T)
			L.setDir(direct)
		if(INCORPOREAL_MOVE_JAUNT) //Incorporeal move, but blocked by holy-watered tiles and salt piles.
#ifdef DMRUN
			if(dmrun_cell_movement_enabled() && isturf(L.loc) && !L.anchored && !L.throwing && !L.currently_z_moving && !(direct & (UP|DOWN)))
				dmrun_incorporeal_pixel_step(L, direct, TRUE)
				return TRUE
#endif
			var/turf/open/floor/stepTurf = get_step(L, direct)
			if(stepTurf)
				var/obj/effect/decal/cleanable/food/salt/salt = locate() in stepTurf
				if(salt)
					to_chat(L, span_warning(LANG("client.47d9676453cc2423", list(salt))))
					if(isrevenant(L))
						var/mob/living/basic/revenant/ghostie = L
						ghostie.apply_status_effect(/datum/status_effect/revenant/revealed, 2 SECONDS)
						ghostie.apply_status_effect(/datum/status_effect/incapacitating/paralyzed/revenant, 2 SECONDS)
					return
				if(stepTurf.turf_flags & NOJAUNT)
					to_chat(L, span_warning(LANG("client.570f77d7c2b7eea1", null)))
					return
				if(HAS_TRAIT(stepTurf, TRAIT_TURF_BLESSED))
					to_chat(L, span_warning(LANG("client.1fa443913aa8cb49", null)))
					return

				L.forceMove(stepTurf)
			L.setDir(direct)
	return TRUE

#ifdef DMRUN
/// Smooth pixel gliding for incorporeal / jaunting mobs while respecting salt, NOJAUNT, and blessed turf barriers.
/client/proc/dmrun_incorporeal_pixel_step(mob/living/L, direct, check_jaunt_barriers = FALSE)
	if(!dmrun_cell_movement_enabled() || !L || !isturf(L.loc) || L.anchored || L.throwing || L.currently_z_moving || (direct & (UP|DOWN)))
		return FALSE
	var/turf/origin = L.loc
	var/continued = (world.time <= L.dmrun_pixel_accum_time + 2 * world.tick_lag)
	L.dmrun_pixel_accum_time = world.time
	var/stride = continued ? 24 : (ICON_SIZE_ALL / 2)
	var/dx = stride * (!!(direct & EAST) - !!(direct & WEST))
	var/dy = stride * (!!(direct & NORTH) - !!(direct & SOUTH))
	if(!dx && !dy)
		return FALSE
	var/cur_x = dmrun_pixel_x(L)
	var/cur_y = dmrun_pixel_y(L)
	if(isnull(cur_x) || isnull(cur_y))
		return FALSE
	var/new_x = clamp(cur_x + dx, -16, (world.maxx - 1) * ICON_SIZE_X + 15)
	var/new_y = clamp(cur_y + dy, -16, (world.maxy - 1) * ICON_SIZE_Y + 15)
	if(new_x == cur_x && new_y == cur_y)
		L.setDir(direct)
		return TRUE
	var/dest_x = clamp(floor((new_x + 16) / ICON_SIZE_X) + 1, 1, world.maxx)
	var/dest_y = clamp(floor((new_y + 16) / ICON_SIZE_Y) + 1, 1, world.maxy)
	var/turf/dest = locate(dest_x, dest_y, origin.z)
	if(!dest)
		return FALSE
	if(check_jaunt_barriers)
		var/list/check_turfs = list()
		if(dest != origin)
			check_turfs += dest
		var/list/new_box = dmrun_nav_box(L, new_x, new_y)
		if(new_box)
			var/tx1 = clamp(floor((new_box[1] + 16) / ICON_SIZE_X) + 1, 1, world.maxx)
			var/ty1 = clamp(floor((new_box[2] + 16) / ICON_SIZE_Y) + 1, 1, world.maxy)
			var/tx2 = clamp(floor((new_box[3] + 15.99) / ICON_SIZE_X) + 1, 1, world.maxx)
			var/ty2 = clamp(floor((new_box[4] + 15.99) / ICON_SIZE_Y) + 1, 1, world.maxy)
			for(var/turf/T as anything in block(tx1, ty1, origin.z, tx2, ty2, origin.z))
				if(T != origin && !(T in check_turfs))
					check_turfs += T
		for(var/turf/check_turf as anything in check_turfs)
			var/obj/effect/decal/cleanable/food/salt/salt = locate() in check_turf
			if(salt)
				to_chat(L, span_warning(LANG("client.47d9676453cc2423", list(salt))))
				if(isrevenant(L))
					var/mob/living/basic/revenant/ghostie = L
					ghostie.apply_status_effect(/datum/status_effect/revenant/revealed, 2 SECONDS)
					ghostie.apply_status_effect(/datum/status_effect/incapacitating/paralyzed/revenant, 2 SECONDS)
				return FALSE
			if(check_turf.turf_flags & NOJAUNT)
				to_chat(L, span_warning(LANG("client.570f77d7c2b7eea1", null)))
				return FALSE
			if(HAS_TRAIT(check_turf, TRAIT_TURF_BLESSED))
				to_chat(L, span_warning(LANG("client.1fa443913aa8cb49", null)))
				return FALSE
	var/new_sx = new_x - (dest.x - 1) * ICON_SIZE_X
	var/new_sy = new_y - (dest.y - 1) * ICON_SIZE_Y
	L.set_glide_size(stride)
	if(dest == origin)
		var/old_sx = L.step_x
		var/old_sy = L.step_y
		if(dmrun_set_cell_step(L, new_sx, new_sy))
			L.dmrun_sync_attachments()
			if(LAZYACCESS(L._listen_lookup, COMSIG_DMRUN_PIXEL_STEP))
				SEND_SIGNAL(L, COMSIG_DMRUN_PIXEL_STEP, old_sx, old_sy, L.step_x, L.step_y)
	else
		L.forceMove(dest)
		if(!QDELETED(L) && L.loc == dest)
			dmrun_set_cell_step(L, new_sx, new_sy)
			L.dmrun_sync_attachments()
	if(!QDELETED(L))
		L.setDir(direct)
	return TRUE
#endif

/**
 * Handles mob/living movement in space (or no gravity)
 *
 * Called by /client/Move()
 *
 * return TRUE for movement or FALSE for none
 *
 * You can move in space if you have a spacewalk ability
 */
/mob/Process_Spacemove(movement_dir = 0, continuous_move = FALSE)
	. = ..()
	if(. || HAS_TRAIT(src, TRAIT_SPACEWALK))
		return TRUE

	if(buckled)
		return TRUE

	if(movement_type & FLYING || HAS_TRAIT(src, TRAIT_FREE_FLOAT_MOVEMENT))
		return TRUE

	if (HAS_TRAIT(src, TRAIT_NOGRAV_ALWAYS_DRIFT))
		return FALSE

	var/atom/movable/backup = get_spacemove_backup(movement_dir, continuous_move)
	if(!backup)
		return FALSE

	if (SEND_SIGNAL(src, COMSIG_MOB_ATTEMPT_HALT_SPACEMOVE, movement_dir, continuous_move, backup) & COMPONENT_PREVENT_SPACEMOVE_HALT)
		return FALSE

	if(continuous_move || !istype(backup) || !movement_dir || backup.anchored)
		return TRUE

	// last pushoff exists for one reason
	// to ensure pushing a mob doesn't just lead to it considering us as backup, and failing
	last_pushoff = world.time
	if(backup.newtonian_move(dir2angle(REVERSE_DIR(movement_dir)), instant = TRUE)) //You're pushing off something movable, so it moves
		// We set it down here so future calls to Process_Spacemove by the same pair in the same tick don't lead to fucky
		backup.last_pushoff = world.time
		to_chat(src, span_info(LANG("mob.f1cba3d1aa426479", list(backup))))
	return TRUE

/// We handle lattices via backups
/mob/handle_spacemove_grabbing()
	return

/**
 * Finds a target near a mob that is viable for pushing off when moving.
 * Takes the intended movement direction as input, alongside if the context is checking if we're allowed to continue drifting
 * If include_floors is TRUE, includes floors *with gravity*
 */
/mob/get_spacemove_backup(moving_direction, continuous_move, include_floors = FALSE)
	var/atom/secondary_backup
	var/list/priority_dirs = (moving_direction in GLOB.cardinals) ? GLOB.cardinals : GLOB.diagonals
#ifdef DMRUN
	var/pixel_mode = dmrun_cell_movement_enabled()
	var/list/candidates = pixel_mode ? range(2, get_turf(src)) : range(1, get_turf(src))
	for(var/atom/pushover as anything in candidates)
#else
	for(var/atom/pushover as anything in range(1, get_turf(src)))
#endif
		if(pushover == src)
			continue
		if(isarea(pushover))
			continue
#ifdef DMRUN
		if(pixel_mode && dmrun_pixel_dist(src, pushover) > DMRUN_MELEE_REACH_PX)
			continue
		var/push_dir = pixel_mode ? (dmrun_pixel_dir(src, pushover) || get_dir(src, pushover)) : get_dir(src, pushover)
		var/is_priority = pushover.loc == loc || (push_dir in priority_dirs)
#else
		var/is_priority = pushover.loc == loc || (get_dir(src, pushover) in priority_dirs)
#endif
		if(isturf(pushover))
			var/turf/turf = pushover
			if(isspaceturf(turf))
				continue
			if(!turf.density && !mob_negates_gravity())
				if (!include_floors || !turf.has_gravity())
					continue
			if (is_priority)
				return pushover
			secondary_backup = pushover
			continue

		var/atom/movable/rebound = pushover
		if(rebound == buckled)
			continue
		if(ismob(rebound))
			var/mob/lover = rebound
			if(lover.buckled)
				continue

#ifdef DMRUN
		var/pass_allowed = rebound.CanPass(src, pixel_mode ? (dmrun_pixel_dir(rebound, src) || get_dir(rebound, src)) : get_dir(rebound, src))
#else
		var/pass_allowed = rebound.CanPass(src, get_dir(rebound, src))
#endif
		if(!rebound.density && pass_allowed && !istype(rebound, /obj/structure/lattice))
			continue
		//Sometime this tick, this pushed off something. Doesn't count as a valid pushoff target
		if(rebound.last_pushoff == world.time)
			continue
		if(continuous_move && !pass_allowed)
			var/datum/move_loop/smooth_move/rebound_engine = GLOB.move_manager.processing_on(rebound, SSnewtonian_movement)
			// If you're moving toward it and you're both going the same direction, stop
#ifdef DMRUN
			if(moving_direction == push_dir && rebound_engine && moving_direction == angle2dir(rebound_engine.angle))
#else
			if(moving_direction == get_dir(src, pushover) && rebound_engine && moving_direction == angle2dir(rebound_engine.angle))
#endif
				continue
		else if(!pass_allowed)
#ifdef DMRUN
			if(moving_direction == push_dir) // Can't push "off" of something that you're walking into
#else
			if(moving_direction == get_dir(src, pushover)) // Can't push "off" of something that you're walking into
#endif
				continue
		if(rebound.anchored)
			if (is_priority)
				return rebound
			secondary_backup = rebound
			continue
		if(pulling == rebound)
			continue
		if (is_priority)
			return rebound
		secondary_backup = rebound
	return secondary_backup

/mob/has_gravity(turf/gravity_turf)
	return mob_negates_gravity() || ..()

/**
 * Does this mob ignore gravity
 */
/mob/proc/mob_negates_gravity()
	return FALSE

/**
 * Called when this mob slips over, override as needed
 *
 * knockdown_amount - time (in deciseconds) the slip leaves them on the ground
 * slipped_on - optional, what'd we slip on? if not set, we assume they just fell over
 * lube - bitflag of "lube flags", see [mobs.dm] for more information
 * paralyze - time (in deciseconds) the slip leaves them paralyzed / unable to move
 * daze - time (in deciseconds) the slip leaves them vulnerable to shove stuns
 * force_drop = the slip forces them to drop held items
 */
/mob/proc/slip(knockdown_amount, obj/slipped_on, lube_flags, paralyze, daze, force_drop = FALSE)
	SEND_SIGNAL(src, COMSIG_MOB_SLIPPED, knockdown_amount, slipped_on, lube_flags, paralyze, daze, force_drop)
	return TRUE

/mob/living/slip(knockdown_amount, obj/slipped_on, lube_flags, paralyze, daze, force_drop = FALSE)
	add_mob_memory(/datum/memory/was_slipped, antagonist = slipped_on)
	add_mood_event("slipped", /datum/mood_event/slipped)
	add_personality_mood_to_viewers(src, "slip_observed", list(/datum/personality/whimsical = /datum/mood_event/whimsical_slip), range = 5)
	return ..()

//bodypart selection verbs - Cyberboss
//8: repeated presses toggles through head - eyes - mouth
//7: mouth 8: head  9: eyes
//4: r-arm 5: chest 6: l-arm
//1: r-leg 2: groin 3: l-leg

///Validate the client's mob has a valid zone selected
/client/proc/check_has_body_select()
	return istype(mob?.hud_used?.screen_objects[HUD_MOB_ZONE_SELECTOR], /atom/movable/screen/zone_sel)

/**
 * Hidden verbs to set desired body target zone
 *
 * Uses numpad keys 1-9
 */

///Hidden verb to cycle through head zone with repeated presses, head - eyes - mouth. Bound to 8
GAME_VERB_HIDDEN(/client, body_toggle_head, "body-toggle-head")

	if(!check_has_body_select())
		return

	var/next_in_line
	switch(mob.zone_selected)
		if(BODY_ZONE_HEAD)
			next_in_line = BODY_ZONE_PRECISE_EYES
		if(BODY_ZONE_PRECISE_EYES)
			next_in_line = BODY_ZONE_PRECISE_MOUTH
		else
			next_in_line = BODY_ZONE_HEAD

	var/atom/movable/screen/zone_sel/selector = mob.hud_used.screen_objects[HUD_MOB_ZONE_SELECTOR]
	selector.set_selected_zone(next_in_line, mob)

///Hidden verb to target the head, unbound by default.
GAME_VERB_HIDDEN(/client, body_head, "body-head")

	if(!check_has_body_select())
		return

	var/atom/movable/screen/zone_sel/selector = mob.hud_used.screen_objects[HUD_MOB_ZONE_SELECTOR]
	selector.set_selected_zone(BODY_ZONE_HEAD, mob)

///Hidden verb to target the eyes, bound to 7
GAME_VERB_HIDDEN(/client, body_eyes, "body-eyes")

	if(!check_has_body_select())
		return

	var/atom/movable/screen/zone_sel/selector = mob.hud_used.screen_objects[HUD_MOB_ZONE_SELECTOR]
	selector.set_selected_zone(BODY_ZONE_PRECISE_EYES, mob)

///Hidden verb to target the mouth, bound to 9
GAME_VERB_HIDDEN(/client, body_mouth, "body-mouth")

	if(!check_has_body_select())
		return

	var/atom/movable/screen/zone_sel/selector = mob.hud_used.screen_objects[HUD_MOB_ZONE_SELECTOR]
	selector.set_selected_zone(BODY_ZONE_PRECISE_MOUTH, mob)

///Hidden verb to target the right arm, bound to 4
GAME_VERB_HIDDEN(/client, body_r_arm, "body-r-arm")

	if(!check_has_body_select())
		return

	var/atom/movable/screen/zone_sel/selector = mob.hud_used.screen_objects[HUD_MOB_ZONE_SELECTOR]
	selector.set_selected_zone(BODY_ZONE_R_ARM, mob)

///Hidden verb to target the chest, bound to 5
GAME_VERB_HIDDEN(/client, body_chest, "body-chest")

	if(!check_has_body_select())
		return

	var/atom/movable/screen/zone_sel/selector = mob.hud_used.screen_objects[HUD_MOB_ZONE_SELECTOR]
	selector.set_selected_zone(BODY_ZONE_CHEST, mob)

///Hidden verb to target the left arm, bound to 6
GAME_VERB_HIDDEN(/client, body_l_arm, "body-l-arm")

	if(!check_has_body_select())
		return

	var/atom/movable/screen/zone_sel/selector = mob.hud_used.screen_objects[HUD_MOB_ZONE_SELECTOR]
	selector.set_selected_zone(BODY_ZONE_L_ARM, mob)

///Hidden verb to target the right leg, bound to 1
GAME_VERB_HIDDEN(/client, body_r_leg, "body-r-leg")

	if(!check_has_body_select())
		return

	var/atom/movable/screen/zone_sel/selector = mob.hud_used.screen_objects[HUD_MOB_ZONE_SELECTOR]
	selector.set_selected_zone(BODY_ZONE_R_LEG, mob)

///Hidden verb to target the groin, bound to 2
GAME_VERB_HIDDEN(/client, body_groin, "body-groin")

	if(!check_has_body_select())
		return

	var/atom/movable/screen/zone_sel/selector = mob.hud_used.screen_objects[HUD_MOB_ZONE_SELECTOR]
	selector.set_selected_zone(BODY_ZONE_PRECISE_GROIN, mob)

///Hidden verb to target the left leg, bound to 3
GAME_VERB_HIDDEN(/client, body_l_leg, "body-l-leg")

	if(!check_has_body_select())
		return

	var/atom/movable/screen/zone_sel/selector = mob.hud_used.screen_objects[HUD_MOB_ZONE_SELECTOR]
	selector.set_selected_zone(BODY_ZONE_L_LEG, mob)

///Verb to toggle the walk or run status
GAME_VERB_HIDDEN_INSTANT(/client, toggle_walk_run, "toggle-walk-run")
	if(isliving(mob))
		var/mob/living/user_mob = mob
		user_mob.toggle_move_intent()

/**
 * Toggle the move intent of the mob
 *
 * triggers an update the move intent hud as well
 */
/mob/living/proc/toggle_move_intent()
	if(move_intent == MOVE_INTENT_RUN)
		move_intent = MOVE_INTENT_WALK
	else
		//SKYRAT EDIT ADDITION BEGIN - GUNPOINT
		if (HAS_TRAIT(src,TRAIT_NORUNNING))
			to_chat(src, LANG("mob.ccc751ef89f09dc8", null))
			return FALSE
		//SKYRAT EDIT ADDITION END
		move_intent = MOVE_INTENT_RUN

	hud_used?.screen_objects[HUD_MOB_MOVE_INTENT]?.update_appearance()
	update_move_intent_slowdown()
	SEND_SIGNAL(src, COMSIG_MOVE_INTENT_TOGGLED)

///Moves a mob upwards in z level
/mob/proc/up()
	if(remote_control)
		return remote_control.relaymove(src, UP)

	var/turf/current_turf = get_turf(src)

	if(ismovable(loc)) //Inside an object, tell it we moved
		var/atom/loc_atom = loc
		return loc_atom.relaymove(src, UP)

	var/obj/structure/ladder/current_ladder = locate() in current_turf
	if(current_ladder)
		current_ladder.use(src, TRUE)
		return

	if(!can_z_move(UP, current_turf, null, ZMOVE_CAN_FLY_CHECKS|ZMOVE_FEEDBACK))
		return
	balloon_alert(src, LANG("mob.614fbd1f4388e81f", null))
	if(!do_after(src, 1 SECONDS, cog_icon = null))
		return
	if(zMove(UP, z_move_flags = ZMOVE_FLIGHT_FLAGS|ZMOVE_FEEDBACK))
		to_chat(src, span_notice(LANG("mob.424904218786fa94", null)))

///Moves a mob down a z level
/mob/proc/down()
	if(remote_control)
		return remote_control.relaymove(src, DOWN)

	var/turf/current_turf = get_turf(src)

	if(ismovable(loc)) //Inside an object, tell it we moved
		var/atom/loc_atom = loc
		return loc_atom.relaymove(src, DOWN)

	var/obj/structure/ladder/current_ladder = locate() in current_turf
	if(current_ladder)
		current_ladder.use(src, FALSE)
		return

	if(!can_z_move(DOWN, current_turf, null, ZMOVE_CAN_FLY_CHECKS|ZMOVE_FEEDBACK))
		return
	balloon_alert(src, LANG("mob.8e342f148f4fccf7", null))
	if(!do_after(src, 1 SECONDS, cog_icon = null))
		return
	if(zMove(DOWN, z_move_flags = ZMOVE_FLIGHT_FLAGS|ZMOVE_FEEDBACK))
		to_chat(src, span_notice(LANG("mob.323655c6bc26fa03", null)))
	return FALSE

/mob/abstract_move(atom/destination)
	var/turf/new_turf = get_turf(destination)
	if(new_turf && (istype(new_turf, /turf/cordon/secret) || is_secret_level(new_turf.z)) && !client?.holder)
		return
	return ..()

/mob/Moved(atom/old_loc, movement_dir, forced, list/old_locs, momentum_change)
	. = ..()
	if(client && LAZYLEN(sound_tokens))
		SSsound_tokens.clients_needing_update[client] = TRUE
