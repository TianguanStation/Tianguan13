// Ballistic enhancements for TianGuan: white trails, probabilistic cover penetration,
// natural ricochets, overpenetration through living targets, and projectile impact audio.

/// How long each white trail segment remains in the world.
#define BALLISTIC_TRAIL_DURATION 0.4 SECONDS
/// Minimum penetration score needed to have a chance to overpenetrate a living target.
#define BALLISTIC_OVERPENETRATION_THRESHOLD 45
/// Percentage-point chance gained per penetration score above the overpenetration threshold.
#define BALLISTIC_OVERPENETRATION_SCALE 1.5
/// Maximum chance to overpenetrate a living target.
#define BALLISTIC_OVERPENETRATION_MAX 100
/// Percentage-point chance gained per structural penetration score above the cover difficulty.
#define BALLISTIC_COVER_PENETRATION_SCALE 2
/// Maximum number of targets one ballistic round may pass through before it is stopped by the next target.
#define BALLISTIC_MAX_PIERCES 2
/// Multiplier applied to damage and penetration after each target the round passes through.
#define BALLISTIC_PIERCE_DECAY 0.65
/// How close, in pixels, a projectile path must pass a living target's body box to count as a near miss.
#define NEAR_MISS_CLEARANCE 24
/// Maximum length, in pixels, of one chunk queried from the spatial grid while scanning a long projectile path.
#define NEAR_MISS_SCAN_CHUNK (ICON_SIZE_ALL * 8)
/// Volume for the near-miss cue, which is played privately to the character the projectile passed by (60 base + 20%).
#define NEAR_MISS_VOLUME 72
/// Minimum delay between near-miss cues for one listener, so shotgun pellets and bursts do not stack into one blast.
#define NEAR_MISS_COOLDOWN 0.2 SECONDS
/// Bullet protection strictly above level 6 (60) on worn armor triggers heavy-armor ricochet audio.
#define ARMOR_RICOCHET_BULLET_THRESHOLD 60
/// Volume for bullets striking reinforced walls, mechs, or heavy armor (60 base + 20%).
#define ARMOR_RICOCHET_VOLUME 72
/// Explosive resistance at which a non-reinforced wall family is considered a strong wall for impact audio.
#define ARMOR_RICOCHET_WALL_RESISTANCE 3
/// Volume for the new metal impact cue when a ballistic bullet ricochets off ordinary metal structures (60 base + 20%).
#define METAL_IMPACT_RICOCHET_VOLUME 72
/// Extra volume applied to the new metal impact hit sounds over the standard damage-based impact volume.
#define METAL_IMPACT_VOLUME_MULTIPLIER 1.2

GLOBAL_LIST_INIT(bullet_near_miss_sounds, list(
	'sound/items/weapons/bullet_miss1.mp3',
	'sound/items/weapons/bullet_miss2.mp3',
	'sound/items/weapons/bullet_miss3.mp3',
	'sound/items/weapons/bullet_miss4.mp3',
))
GLOBAL_LIST_INIT(energy_near_miss_sounds, list(
	'sound/items/weapons/energy_miss1.mp3',
))
GLOBAL_LIST_INIT(ballistic_armor_ricochet_sounds, list(
	'sound/items/weapons/ricochet1_1.mp3',
	'sound/items/weapons/ricochet2_2.mp3',
	'sound/items/weapons/ricochet3_3.mp3',
	'sound/items/weapons/ricochet4_4.mp3',
))
GLOBAL_LIST_INIT(ballistic_metal_impact_sounds, list(
	'sound/items/weapons/effects/ric1.ogg',
	'sound/items/weapons/effects/ric2.ogg',
	'sound/items/weapons/effects/ric3.ogg',
	'sound/items/weapons/effects/ric4.ogg',
	'sound/items/weapons/effects/ric5.ogg',
))

/mob/living
	/// World time at which this mob can next receive a near-miss audio cue.
	var/tmp/next_near_miss_sound = 0

/// Shortest distance, in pixels, from a point to a line segment.
/proc/near_miss_point_segment_distance(px, py, ax, ay, bx, by)
	var/dx = bx - ax
	var/dy = by - ay
	var/length_squared = dx * dx + dy * dy
	if(length_squared <= 0)
		return sqrt((px - ax) ** 2 + (py - ay) ** 2)
	var/projection = clamp(((px - ax) * dx + (py - ay) * dy) / length_squared, 0, 1)
	return sqrt((px - (ax + dx * projection)) ** 2 + (py - (ay + dy * projection)) ** 2)

/// Shortest distance, in pixels, from a point to an axis-aligned box.
/proc/near_miss_point_box_distance(px, py, x_min, y_min, x_max, y_max)
	var/dx = 0
	if(px < x_min)
		dx = x_min - px
	else if(px > x_max)
		dx = px - x_max
	var/dy = 0
	if(py < y_min)
		dy = y_min - py
	else if(py > y_max)
		dy = py - y_max
	return sqrt(dx * dx + dy * dy)

/// Whether a line segment intersects or lies inside an axis-aligned box.
/proc/near_miss_segment_intersects_box(ax, ay, bx, by, x_min, y_min, x_max, y_max)
	var/dx = bx - ax
	var/dy = by - ay
	var/t_min = 0
	var/t_max = 1
	if(dx == 0)
		if(ax < x_min || ax > x_max)
			return FALSE
	else
		var/x_t1 = (x_min - ax) / dx
		var/x_t2 = (x_max - ax) / dx
		t_min = max(t_min, min(x_t1, x_t2))
		t_max = min(t_max, max(x_t1, x_t2))
		if(t_min > t_max)
			return FALSE
	if(dy == 0)
		if(ay < y_min || ay > y_max)
			return FALSE
	else
		var/y_t1 = (y_min - ay) / dy
		var/y_t2 = (y_max - ay) / dy
		t_min = max(t_min, min(y_t1, y_t2))
		t_max = min(t_max, max(y_t1, y_t2))
		if(t_min > t_max)
			return FALSE
	return TRUE

/// Shortest distance, in pixels, between a line segment and an axis-aligned box.
/proc/near_miss_segment_box_distance(ax, ay, bx, by, x_min, y_min, x_max, y_max)
	if(near_miss_segment_intersects_box(ax, ay, bx, by, x_min, y_min, x_max, y_max))
		return 0
	var/distance = near_miss_point_box_distance(ax, ay, x_min, y_min, x_max, y_max)
	distance = min(distance, near_miss_point_box_distance(bx, by, x_min, y_min, x_max, y_max))
	distance = min(distance, near_miss_point_segment_distance(x_min, y_min, ax, ay, bx, by))
	distance = min(distance, near_miss_point_segment_distance(x_max, y_min, ax, ay, bx, by))
	distance = min(distance, near_miss_point_segment_distance(x_min, y_max, ax, ay, bx, by))
	distance = min(distance, near_miss_point_segment_distance(x_max, y_max, ax, ay, bx, by))
	return distance

/// Converts a world-pixel position (tile centers at (x - 1) * ICON_SIZE) into its turf.
/proc/near_miss_world_to_turf(world_x, world_y, world_z)
	var/turf_x = clamp(floor((world_x + ICON_SIZE_X / 2) / ICON_SIZE_X) + 1, 1, world.maxx)
	var/turf_y = clamp(floor((world_y + ICON_SIZE_Y / 2) / ICON_SIZE_Y) + 1, 1, world.maxy)
	return locate(turf_x, turf_y, world_z)

/// Whether a turf contains enough air for sound to travel through it.
/proc/near_miss_turf_has_atmosphere(turf/check_turf)
	if(!istype(check_turf))
		return FALSE
	var/datum/gas_mixture/env = check_turf.return_air()
	return env && env.return_pressure() > SOUND_MINIMUM_PRESSURE

/// Whether a near-miss cue can travel from the projectile's closest point to the listener without vacuum or walls in the way.
/proc/near_miss_can_hear(turf/sound_turf, turf/listener_turf)
	if(!istype(sound_turf) || !istype(listener_turf) || sound_turf.z != listener_turf.z)
		return FALSE
	if(!near_miss_turf_has_atmosphere(sound_turf) || !near_miss_turf_has_atmosphere(listener_turf))
		return FALSE
	// If the projectile is inside an opaque wall at the sound point, that wall also shields the listener.
	if(sound_turf != listener_turf && IS_OPAQUE_TURF(sound_turf))
		return FALSE
	return is_in_sight(listener_turf, sound_turf)

/obj/effect/projectile/tracer/bullet
	name = "bullet trail"
	icon = 'icons/obj/weapons/guns/projectiles.dmi'
	icon_state = "ka_tracer"
	alpha = 90

/obj/projectile/bullet
	/// Whether this projectile uses the probabilistic ballistics rules added by this module.
	var/uses_ballistic_rules = TRUE
	/// Whether this projectile leaves a white trail while it travels.
	var/leaves_white_trail = TRUE
	/// Bullet caliber in millimeters, used to weight penetration and overpenetration.
	var/caliber_mm = 0
	/// Whether this round may punch through valid cover (windows, airlocks, walls).
	var/ballistic_cover_penetration = TRUE
	/// Whether this round may pass through a living target it hits.
	var/ballistic_overpenetration = TRUE
	/// How many targets this round has passed through using the ballistic rules.
	var/ballistic_pierces = 0
	/// Maximum number of ballistic pierces before later targets stop the round.
	var/ballistic_max_pierces = BALLISTIC_MAX_PIERCES
	/// Decay applied to damage and penetration per ballistic pierce.
	var/ballistic_pierce_decay = BALLISTIC_PIERCE_DECAY
	/// Set while prehit_pierce has granted a pierce that has not resolved yet.
	var/tmp/ballistic_pierce_pending = FALSE
	/// Ordinary bullets can ricochet once off hard cover unless a subtype overrides this.
	ricochets_max = 1
	/// Persistent white-trail atom shared by every tick of the current straight flight leg.
	var/obj/effect/projectile/tracer/bullet/ballistic_trail
	/// Reused transform matrix for the trail, updated in place instead of allocating per tick.
	var/matrix/ballistic_trail_matrix
	var/tmp/ballistic_trail_active = FALSE
	var/tmp/ballistic_trail_start_wx = 0
	var/tmp/ballistic_trail_start_wy = 0
	var/tmp/ballistic_trail_end_wx = 0
	var/tmp/ballistic_trail_end_wy = 0
	var/tmp/ballistic_trail_z = 0
	var/tmp/ballistic_trail_angle = 0
	var/tmp/ballistic_trail_scale = 1
	var/tmp/ballistic_trail_base_a = 1
	var/tmp/ballistic_trail_base_b = 0
	var/tmp/ballistic_trail_base_d = 0
	var/tmp/ballistic_trail_base_e = 1

/obj/projectile/bullet/proc/get_ballistic_caliber_mm()
	if(caliber_mm > 0)
		return caliber_mm
	return clamp(round(max(0, damage) / 4), 5, 20)

/// A single score combining projectile power (damage), armor penetration and caliber.
/obj/projectile/bullet/proc/get_ballistic_penetration_score()
	var/score = max(0, damage) * 0.55 + max(0, armour_penetration) * 0.45 + get_ballistic_caliber_mm() * 2
	if(weak_against_armour)
		score *= 0.65
	return score

/// Returns how hard the given cover is to penetrate, or null if this isn't penetrable cover.
/obj/projectile/bullet/proc/get_ballistic_cover_difficulty(atom/target)
	if(target.resistance_flags & INDESTRUCTIBLE)
		return null
	if(iswallturf(target))
		// Reinforced, titanium, plastitanium, hexacrete and other hardened walls share the high difficulty.
		return is_hard_ballistic_wall(target) ? 100 : 70
	if(istype(target, /obj/structure/window))
		var/obj/structure/window/window_target = target
		if(window_target.explosion_block >= 2)
			return 100
	if(istype(target, /obj/machinery/door/window) || istype(target, /obj/structure/window/reinforced) || istype(target, /obj/structure/window/plasma))
		return 40
	if(istype(target, /obj/structure/window))
		return 25
	if(istype(target, /obj/machinery/door))
		// Poddoors, shutters, vault/high-security airlocks and other blast-rated doors are much stronger than ordinary airlocks.
		var/obj/machinery/door/door_target = target
		if(istype(door_target, /obj/machinery/door/poddoor) || door_target.explosion_block >= 2)
			return 100
		return 50
	return null

/obj/projectile/bullet/proc/get_ballistic_cover_penetration_chance(atom/target)
	if(!uses_ballistic_rules || !ballistic_cover_penetration || armor_flag != BULLET || damage <= 0)
		return 0
	var/difficulty = get_ballistic_cover_difficulty(target)
	if(isnull(difficulty))
		return 0
	return clamp((get_ballistic_penetration_score() - difficulty) * BALLISTIC_COVER_PENETRATION_SCALE, 0, 100)

/obj/projectile/bullet/proc/get_ballistic_overpenetration_chance(mob/living/target)
	if(!uses_ballistic_rules || !ballistic_overpenetration || armor_flag != BULLET || damage <= 0)
		return 0
	var/chance = clamp((get_ballistic_penetration_score() - BALLISTIC_OVERPENETRATION_THRESHOLD) * BALLISTIC_OVERPENETRATION_SCALE, 0, BALLISTIC_OVERPENETRATION_MAX)
	// Armor that actually stops the round also stops it from passing through the body.
	if(isliving(target))
		var/armor_block = clamp(target.check_projectile_armor(def_zone, src, TRUE), 0, 100)
		chance *= (100 - armor_block) * 0.01
	return chance

/obj/projectile/bullet/proc/get_ballistic_ricochet_chance()
	if(!uses_ballistic_rules || armor_flag != BULLET || damage <= 0)
		return 0
	// Less-lethal and pellet rounds do not gain an implicit natural ricochet; explicit ricochet ammo still works.
	if(!ballistic_cover_penetration && !ballistic_overpenetration)
		return 0
	// Fixed-piercing or phasing rounds have their own trajectory rule and should not gain an implicit bounce.
	if(projectile_piercing || projectile_phasing)
		return 0
	var/chance = 40 - damage * 0.25 - max(0, armour_penetration) * 0.2 + get_ballistic_caliber_mm() * 0.5
	return clamp(chance, 0, 60)

/// Decide whether the projectile penetrates cover or a living target before damage is resolved.
/obj/projectile/bullet/prehit_pierce(atom/target)
	mark_near_miss_hit(target)
	ballistic_pierce_pending = FALSE
	. = ..()
	if(. != PROJECTILE_PIERCE_NONE)
		return .

	if(!uses_ballistic_rules || armor_flag != BULLET || ballistic_pierces >= ballistic_max_pierces)
		return PROJECTILE_PIERCE_NONE

	if(isliving(target))
		if(prob(get_ballistic_overpenetration_chance(target)))
			ballistic_pierce_pending = TRUE
			return PROJECTILE_PIERCE_HIT
		return PROJECTILE_PIERCE_NONE

	if(prob(get_ballistic_cover_penetration_chance(target)))
		ballistic_pierce_pending = TRUE
		return PROJECTILE_PIERCE_HIT
	return PROJECTILE_PIERCE_NONE

/// Decay the round after each target it actually passes through so it cannot cross the whole map.
/obj/projectile/bullet/on_projectile_pierce(atom/target)
	if(!ballistic_pierce_pending)
		return
	ballistic_pierce_pending = FALSE
	ballistic_pierces += 1
	damage *= ballistic_pierce_decay
	armour_penetration *= ballistic_pierce_decay

/// Use a stat-derived ricochet chance when a bullet does not already define an explicit one.
/obj/projectile/bullet/check_ricochet(atom/target)
	var/chance = ricochet_chance
	if(uses_ballistic_rules && armor_flag == BULLET && chance <= 0)
		chance = get_ballistic_ricochet_chance()
	chance *= target.receive_ricochet_chance_mod
	if(firer && HAS_TRAIT(firer, TRAIT_NICE_SHOT))
		chance += NICE_SHOT_RICOCHET_BONUS
	if(ricochets < min_ricochets || prob(chance))
		return TRUE
	return FALSE

/// Whether the struck turf is a reinforced, titanium/plastitanium, or otherwise stronger wall.
/obj/projectile/bullet/proc/is_hard_ballistic_wall(turf/target)
	if(!istype(target))
		return FALSE
	if(istype(target, /turf/closed/wall/r_wall))
		return TRUE
	if(iswallturf(target))
		var/turf/closed/wall/wall_target = target
		return wall_target.explosive_resistance >= ARMOR_RICOCHET_WALL_RESISTANCE
	return FALSE

/// Whether the target is wearing, or itself has, bullet protection strictly above level 6 (60).
/obj/projectile/bullet/proc/has_heavy_ballistic_armor(atom/target)
	if(isliving(target))
		var/mob/living/living_target = target
		if(living_target.get_armor_rating(BULLET) > ARMOR_RICOCHET_BULLET_THRESHOLD)
			return TRUE
		if(living_target.inner_armor && living_target.inner_armor.get_rating(BULLET) > ARMOR_RICOCHET_BULLET_THRESHOLD)
			return TRUE
		for(var/obj/item/equipped as anything in living_target.get_equipped_items())
			if(equipped.get_armor_rating(BULLET) > ARMOR_RICOCHET_BULLET_THRESHOLD)
				return TRUE
		return FALSE
	if(istype(target, /obj/item/clothing))
		return target.get_armor_rating(BULLET) > ARMOR_RICOCHET_BULLET_THRESHOLD
	return FALSE

/// Whether a ballistic bullet striking this target should play the heavy-impact armor ricochet audio.
/obj/projectile/bullet/proc/should_play_armor_ricochet_sound(atom/target)
	if(!target || !uses_ballistic_rules || armor_flag != BULLET)
		return FALSE
	if(istype(target, /obj/vehicle/sealed/mecha))
		return TRUE
	if(isturf(target))
		return is_hard_ballistic_wall(target)
	return has_heavy_ballistic_armor(target)

/// Whether this bullet should use the new metal impact cue instead of the legacy metal impact sound for this target.
/obj/projectile/bullet/proc/uses_ballistic_metal_impact_sound(atom/target)
	return uses_ballistic_rules && armor_flag == BULLET && target && target.impact_sound == SFX_BULLET_IMPACT_METAL

/// Hard walls and metal mechs already play the armor ricochet cue, so skip the vanilla impact layers there.
/obj/projectile/bullet/should_suppress_default_impact_sounds(atom/target)
	if(!should_play_armor_ricochet_sound(target))
		return FALSE
	return is_hard_ballistic_wall(target) || (istype(target, /obj/vehicle/sealed/mecha) && uses_ballistic_metal_impact_sound(target))

/// Ordinary metal walls and structures use the new metal impact cue instead of the legacy metal impact sound.
/obj/projectile/bullet/get_impact_sound(atom/target)
	if(uses_ballistic_metal_impact_sound(target))
		return pick(GLOB.ballistic_metal_impact_sounds)
	return ..()

/// New metal impact hit feedback is played 20% louder than the standard damage-based impact volume.
/obj/projectile/bullet/get_impact_sound_volume(atom/target)
	. = ..()
	if(!hitsound && uses_ballistic_metal_impact_sound(target))
		. = min(100, . * METAL_IMPACT_VOLUME_MULTIPLIER)

/// The new metal impact cue already supplies the wall hit sound, so skip the extra legacy ricochet layer there.
/obj/projectile/bullet/should_suppress_default_wall_hitsound(atom/target)
	return uses_ballistic_metal_impact_sound(target)

/// Play armor ricochet audio once when a ballistic bullet first impacts a hard target.
/obj/projectile/bullet/impact(atom/target)
	if(target && !deletion_queued && (!impacted || !impacted[target.weak_reference]) && should_play_armor_ricochet_sound(target))
		playsound(src, pick(GLOB.ballistic_armor_ricochet_sounds), ARMOR_RICOCHET_VOLUME, TRUE)
	return ..()

/// Ballistic ricochets produce a silent impact puff and a ricochet cue (heavy targets already played their armor cue on impact).
/obj/projectile/bullet/on_ricochet(atom/target)
	. = ..()
	if(!uses_ballistic_rules || armor_flag != BULLET)
		return
	if(isobj(target) || isturf(target))
		if(!should_play_armor_ricochet_sound(target))
			if(uses_ballistic_metal_impact_sound(target))
				playsound(src, pick(GLOB.ballistic_metal_impact_sounds), METAL_IMPACT_RICOCHET_VOLUME, TRUE)
			else
				playsound(src, SFX_RICOCHET, 60, TRUE)
		// Pure visual feedback; never use do_sparks here because it adds a 1000K heat source and loud SFX_SPARKS.
		new /obj/effect/temp_visual/impact_effect(get_turf(target), 0, 0)

/obj/projectile
	/// Weakrefs of living targets this projectile actually reached, so they do not also receive a near-miss cue.
	var/tmp/list/near_miss_hit_mobs
	/// Weakrefs of living targets that have already received this projectile's near-miss cue.
	var/tmp/list/near_miss_heard

/// Which near-miss sound set this projectile uses, or null when it should stay silent.
/obj/projectile/proc/get_near_miss_sounds()
	if(istype(src, /obj/projectile/beam) || istype(src, /obj/projectile/energy))
		return GLOB.energy_near_miss_sounds
	if(istype(src, /obj/projectile/bullet))
		var/obj/projectile/bullet/bullet_projectile = src
		if(bullet_projectile.uses_ballistic_rules && armor_flag == BULLET)
			return GLOB.bullet_near_miss_sounds
		if(armor_flag == LASER || armor_flag == ENERGY || istype(src, /obj/projectile/bullet/pulse))
			return GLOB.energy_near_miss_sounds
	return null

/// Records a living target this projectile actually reached, so it does not also hear a near-miss cue.
/obj/projectile/proc/mark_near_miss_hit(atom/target)
	if(!isliving(target))
		return
	LAZYINITLIST(near_miss_hit_mobs)
	near_miss_hit_mobs[WEAKREF(target)] = TRUE

/// Returns a living target's body box in the same world-pixel space as projectile rays.
/obj/projectile/proc/get_near_miss_box(mob/living/near_mob)
#ifdef DMRUN
	if(dmrun_cell_movement_enabled())
		return dmrun_visual_box(near_mob)
#endif
	var/center_x = (near_mob.x - 1) * ICON_SIZE_X + near_mob.pixel_x
	var/center_y = (near_mob.y - 1) * ICON_SIZE_Y + near_mob.pixel_y
	return list(center_x - 8, center_y - 12, center_x + 8, center_y + 12)

/// Whether the candidate is the shooter, a passenger, or riding the same vehicle/mech as the shooter.
/obj/projectile/proc/is_near_miss_firing_source(mob/living/near_mob)
	if(near_mob == firer || near_mob == fired_from)
		return TRUE
	for(var/atom/source as anything in list(firer, fired_from))
		if(!source)
			continue
		if(near_mob == source || near_mob.loc == source || near_mob.buckled == source)
			return TRUE
		if(!ismob(source))
			continue
		var/mob/source_mob = source
		if(near_mob == source_mob.buckled)
			return TRUE
		if(LAZYLEN(source_mob.buckled_mobs) && (near_mob in source_mob.buckled_mobs))
			return TRUE
		if(near_mob.buckled && source_mob.buckled && near_mob.buckled == source_mob.buckled)
			return TRUE
	return FALSE

/// Whether this living target may still receive a near-miss cue from the current projectile segment.
/obj/projectile/proc/can_receive_near_miss(mob/living/near_mob, segment_z)
	if(QDELETED(near_mob) || !isturf(near_mob.loc) || near_mob.stat == DEAD)
		return FALSE
	if(near_mob.z != segment_z)
		return FALSE
	if(is_near_miss_firing_source(near_mob))
		return FALSE
	if(near_mob.next_near_miss_sound > world.time)
		return FALSE
	if(near_miss_hit_mobs && near_miss_hit_mobs[WEAKREF(near_mob)])
		return FALSE
	if(near_miss_heard && near_miss_heard[WEAKREF(near_mob)])
		return FALSE
	return TRUE

/// Collects logged-in client mobs near a long world-pixel segment in bounded spatial-grid chunks.
/obj/projectile/proc/get_near_miss_candidates(start_wx, start_wy, end_wx, end_wy, segment_z)
	var/list/candidates = list()
	if(!SSspatial_grid || !length(SSspatial_grid.grids_by_z_level))
		return candidates
	var/segment_dx = end_wx - start_wx
	var/segment_dy = end_wy - start_wy
	var/segment_length = sqrt(segment_dx * segment_dx + segment_dy * segment_dy)
	var/chunks = max(1, ceil(segment_length / NEAR_MISS_SCAN_CHUNK))
	var/chunk_length = segment_length / chunks
	var/search_range = round(ceil((chunk_length * 0.5 + NEAR_MISS_CLEARANCE) / ICON_SIZE_ALL)) + 1
	for(var/chunk in 1 to chunks)
		var/chunk_t = (chunk - 0.5) / chunks
		var/turf/chunk_turf = near_miss_world_to_turf(start_wx + segment_dx * chunk_t, start_wy + segment_dy * chunk_t, segment_z)
		if(!chunk_turf)
			continue
		var/list/nearby = SSspatial_grid.orthogonal_range_search(chunk_turf, SPATIAL_GRID_CONTENTS_TYPE_CLIENTS, search_range)
		if(!length(nearby))
			continue
		for(var/atom/movable/candidate as anything in nearby)
			if(isliving(candidate))
				candidates[candidate] = TRUE
	return candidates

/// Plays a private near-miss cue to every living target the given world-pixel segment passes closely by.
/// Returns the mobs that received this projectile's cue for the segment.
/obj/projectile/proc/handle_projectile_near_miss(start_wx, start_wy, end_wx, end_wy, segment_z = z)
	var/list/notified = list()
	var/list/near_miss_sounds = get_near_miss_sounds()
	if(!length(near_miss_sounds))
		return notified
	if(!isnum(start_wx) || !isnum(start_wy) || !isnum(end_wx) || !isnum(end_wy))
		return notified
	if(!isnum(segment_z) || segment_z < 1 || segment_z > world.maxz)
		return notified

	var/segment_dx = end_wx - start_wx
	var/segment_dy = end_wy - start_wy
	var/segment_length = sqrt(segment_dx * segment_dx + segment_dy * segment_dy)
	if(segment_length <= 0)
		return notified
	var/segment_length_squared = segment_length * segment_length

	var/turf/mid_turf = near_miss_world_to_turf((start_wx + end_wx) * 0.5, (start_wy + end_wy) * 0.5, segment_z)
	if(!mid_turf)
		return notified
	var/list/candidates = get_near_miss_candidates(start_wx, start_wy, end_wx, end_wy, segment_z)
	for(var/mob/living/near_mob as anything in candidates)
		if(!can_receive_near_miss(near_mob, segment_z))
			continue
		var/list/body_box = get_near_miss_box(near_mob)
		if(!body_box)
			continue
		var/body_center_x = (body_box[1] + body_box[3]) * 0.5
		var/body_center_y = (body_box[2] + body_box[4]) * 0.5
		var/body_projection = ((body_center_x - start_wx) * segment_dx + (body_center_y - start_wy) * segment_dy) / segment_length_squared
		// Only targets the segment actually passes can receive a cue. Targets ahead have not been reached yet;
		// targets behind the segment start (for example a teammate standing behind the shooter) are never passed by it.
		if(body_projection > 1 || body_projection < 0)
			continue
		var/distance = near_miss_segment_box_distance(start_wx, start_wy, end_wx, end_wy, body_box[1], body_box[2], body_box[3], body_box[4])
		if(distance > NEAR_MISS_CLEARANCE)
			continue

		// Play from the closest point on the projectile path so the cue is panned relative to the listener.
		var/closest_t = clamp(body_projection, 0, 1)
		var/turf/sound_turf = near_miss_world_to_turf(start_wx + segment_dx * closest_t, start_wy + segment_dy * closest_t, segment_z)
		if(!sound_turf)
			sound_turf = get_turf(near_mob) || mid_turf
		var/turf/listener_turf = get_turf(near_mob)
		if(!near_miss_can_hear(sound_turf, listener_turf))
			continue

		LAZYINITLIST(near_miss_heard)
		near_miss_heard[WEAKREF(near_mob)] = TRUE
		near_mob.next_near_miss_sound = world.time + NEAR_MISS_COOLDOWN
		near_mob.playsound_local(
			sound_turf,
			pick(near_miss_sounds),
			NEAR_MISS_VOLUME,
			vary = TRUE,
			pressure_affected = TRUE,
			use_reverb = FALSE,
		)
		notified += near_mob

	return notified

/// Checks the pixel segment a non-DMRUN projectile is animating across for near misses.
/obj/projectile/proc/handle_near_miss_animate(animate_x, animate_y)
	if(!isturf(loc) || (pixel_x == animate_x && pixel_y == animate_y))
		return
#ifdef DMRUN
	if(dmrun_cell_movement_enabled())
		return
#endif
	var/start_wx = (loc.x - 1) * ICON_SIZE_X + pixel_x
	var/start_wy = (loc.y - 1) * ICON_SIZE_Y + pixel_y
	var/end_wx = (loc.x - 1) * ICON_SIZE_X + animate_x
	var/end_wy = (loc.y - 1) * ICON_SIZE_Y + animate_y
	handle_projectile_near_miss(start_wx, start_wy, end_wx, end_wy, loc.z)

/// Checks all recorded beam path segments for near misses.
/obj/projectile/proc/handle_near_miss_beam_points()
	if(!length(beam_points))
		return
	for(var/datum/point/start_point as anything in beam_points)
		var/datum/point/end_point = beam_points[start_point]
		if(isnull(end_point) || start_point.z != end_point.z)
			continue
		handle_projectile_near_miss(
			start_point.return_px() - ICON_SIZE_X,
			start_point.return_py() - ICON_SIZE_Y,
			end_point.return_px() - ICON_SIZE_X,
			end_point.return_py() - ICON_SIZE_Y,
			start_point.z,
		)

// Projectiles with shared near-miss cues forward each actual path segment and hit event to the generic handler.
/obj/projectile/bullet/on_projectile_path_segment(start_wx, start_wy, end_wx, end_wy, segment_z)
	handle_projectile_near_miss(start_wx, start_wy, end_wx, end_wy, segment_z)
	update_bullet_trail(start_wx, start_wy, end_wx, end_wy, segment_z)

/obj/projectile/beam/on_projectile_path_segment(start_wx, start_wy, end_wx, end_wy, segment_z)
	handle_projectile_near_miss(start_wx, start_wy, end_wx, end_wy, segment_z)

/obj/projectile/energy/on_projectile_path_segment(start_wx, start_wy, end_wx, end_wy, segment_z)
	handle_projectile_near_miss(start_wx, start_wy, end_wx, end_wy, segment_z)

/obj/projectile/beam/prehit_pierce(atom/target)
	mark_near_miss_hit(target)
	return ..()

/obj/projectile/energy/prehit_pierce(atom/target)
	mark_near_miss_hit(target)
	return ..()

/obj/projectile/beam/move_animate(animate_x, animate_y, animate_time = world.tick_lag, deleting = FALSE)
	. = ..()
	handle_near_miss_animate(animate_x, animate_y)

/obj/projectile/energy/move_animate(animate_x, animate_y, animate_time = world.tick_lag, deleting = FALSE)
	. = ..()
	handle_near_miss_animate(animate_x, animate_y)

/// Extend the white trail along the exact pixel segment the bullet is animating across on non-DMRUN movement.
/obj/projectile/bullet/move_animate(animate_x, animate_y, animate_time = world.tick_lag, deleting = FALSE)
	. = ..()
	handle_near_miss_animate(animate_x, animate_y)
	if(!uses_ballistic_rules || !leaves_white_trail || armor_flag != BULLET || !isturf(loc))
		return
#ifdef DMRUN
	// DMRun movement emits exact world-pixel segments through on_projectile_path_segment. Its move_animate
	// offsets are relative to the final turf and only called for the first waypoint, so do not draw from here.
	if(dmrun_cell_movement_enabled())
		return
#endif
	if(pixel_x == animate_x && pixel_y == animate_y)
		return

	update_bullet_trail(
		(loc.x - 1) * ICON_SIZE_X + pixel_x,
		(loc.y - 1) * ICON_SIZE_Y + pixel_y,
		(loc.x - 1) * ICON_SIZE_X + animate_x,
		(loc.y - 1) * ICON_SIZE_Y + animate_y,
		loc.z,
	)

/// Hitscan bullets use their recorded beam points, so give them the same white trail.
/obj/projectile/bullet/generate_tracer(datum/point/start_point, list/passed_turfs)
	var/datum/point/end_point = beam_points[start_point]
	. = ..()
	if(!uses_ballistic_rules || !leaves_white_trail || armor_flag != BULLET || isnull(end_point) || start_point.z != end_point.z)
		return
	update_bullet_trail(
		start_point.return_px() - ICON_SIZE_X,
		start_point.return_py() - ICON_SIZE_Y,
		end_point.return_px() - ICON_SIZE_X,
		end_point.return_py() - ICON_SIZE_Y,
		start_point.z,
	)

/// Hitscan bullets check their recorded beam segments for near misses after tracer generation.
/obj/projectile/bullet/generate_hitscan_tracers(impact_point = TRUE, impact_visual = TRUE)
	. = ..()
	handle_near_miss_beam_points()

/// Hitscan beams and energy projectiles check their recorded beam segments after tracer generation.
/obj/projectile/beam/generate_hitscan_tracers(impact_point = TRUE, impact_visual = TRUE)
	. = ..()
	handle_near_miss_beam_points()

/obj/projectile/energy/generate_hitscan_tracers(impact_point = TRUE, impact_visual = TRUE)
	. = ..()
	handle_near_miss_beam_points()

/obj/projectile/bullet/Destroy()
	. = ..()
	// The trail outlives the projectile briefly so it fades instead of vanishing instantly.
	finish_bullet_trail()
	return .

/// Turf the current trail midpoint belongs to; the offset picks the same tile the old point-based builder used.
/obj/projectile/bullet/proc/get_bullet_trail_turf()
	if(!ballistic_trail_active)
		return null
	var/mid_wx = (ballistic_trail_start_wx + ballistic_trail_end_wx) * 0.5
	var/mid_wy = (ballistic_trail_start_wy + ballistic_trail_end_wy) * 0.5
	return near_miss_world_to_turf(mid_wx - ICON_SIZE_X * 0.5, mid_wy - ICON_SIZE_Y * 0.5, ballistic_trail_z)

/// Moves, rotates and stretches the single live trail atom without allocating datums or matrices per tick.
/obj/projectile/bullet/proc/update_bullet_trail_position()
	if(!ballistic_trail_active || QDELETED(ballistic_trail))
		return
	if(!ballistic_trail_matrix)
		finish_bullet_trail()
		return
	var/turf/trail_turf = get_bullet_trail_turf()
	if(!trail_turf)
		finish_bullet_trail()
		return
	var/mid_wx = (ballistic_trail_start_wx + ballistic_trail_end_wx) * 0.5
	var/mid_wy = (ballistic_trail_start_wy + ballistic_trail_end_wy) * 0.5
	if(ballistic_trail.loc != trail_turf)
		ballistic_trail.loc = trail_turf
	ballistic_trail.pixel_x = round(mid_wx - (trail_turf.x - 1) * ICON_SIZE_X, 0.1)
	ballistic_trail.pixel_y = round(mid_wy - (trail_turf.y - 1) * ICON_SIZE_Y, 0.1)
	var/trail_dx = ballistic_trail_end_wx - ballistic_trail_start_wx
	var/trail_dy = ballistic_trail_end_wy - ballistic_trail_start_wy
	var/trail_length = sqrt(trail_dx * trail_dx + trail_dy * trail_dy)
	var/new_scale = max(0.001, trail_length / ICON_SIZE_ALL)
	ballistic_trail_scale = new_scale
	// apply_vars scaled then rotated the vertical sprite once. base_b/base_e are normalized by the initial
	// leg scale when the trail is created, so multiplying by new_scale directly keeps the same angle while
	// giving the matrix the full current leg length on every tick (no compounding relative-scale shrink).
	var/matrix/trail_transform = ballistic_trail_matrix
	trail_transform.a = ballistic_trail_base_a
	trail_transform.b = ballistic_trail_base_b * new_scale
	trail_transform.c = 0
	trail_transform.d = ballistic_trail_base_d
	trail_transform.e = ballistic_trail_base_e * new_scale
	trail_transform.f = 0
	ballistic_trail.transform = trail_transform

/// Extends the current white trail with one world-pixel segment, starting a new trail on every turn or jump.
/obj/projectile/bullet/proc/update_bullet_trail(start_wx, start_wy, end_wx, end_wy, segment_z = z)
	if(!uses_ballistic_rules || !leaves_white_trail || armor_flag != BULLET)
		return
	if(!isnum(start_wx) || !isnum(start_wy) || !isnum(end_wx) || !isnum(end_wy) || !isnum(segment_z))
		return
	var/segment_dx = end_wx - start_wx
	var/segment_dy = end_wy - start_wy
	var/segment_length = sqrt(segment_dx * segment_dx + segment_dy * segment_dy)
	if(segment_length <= 0)
		return
	var/segment_angle = ATAN2(segment_dy, segment_dx)
	if(ballistic_trail_active)
		var/same_leg = segment_z == ballistic_trail_z && \
			abs(ballistic_trail_end_wx - start_wx) <= 0.75 && \
			abs(ballistic_trail_end_wy - start_wy) <= 0.75 && \
			abs(closer_angle_difference(ballistic_trail_angle, segment_angle)) <= 0.5
		if(!same_leg)
			finish_bullet_trail()
	if(ballistic_trail_active)
		ballistic_trail_end_wx = end_wx
		ballistic_trail_end_wy = end_wy
		update_bullet_trail_position()
		return

	ballistic_trail_start_wx = start_wx
	ballistic_trail_start_wy = start_wy
	ballistic_trail_end_wx = end_wx
	ballistic_trail_end_wy = end_wy
	ballistic_trail_z = segment_z
	ballistic_trail_angle = segment_angle
	ballistic_trail_scale = segment_length / ICON_SIZE_ALL
	ballistic_trail_active = TRUE
	var/turf/trail_turf = get_bullet_trail_turf()
	if(!trail_turf)
		finish_bullet_trail()
		return
	ballistic_trail = new /obj/effect/projectile/tracer/bullet(trail_turf)
	SET_PLANE_EXPLICIT(ballistic_trail, GAME_PLANE, src)
	ballistic_trail.apply_vars(
		angle_override = ballistic_trail_angle,
		p_x = 0,
		p_y = 0,
		color_override = COLOR_WHITE,
		scaling = ballistic_trail_scale,
	)
	ballistic_trail_matrix = ballistic_trail.transform
	if(!ballistic_trail_matrix)
		ballistic_trail_active = FALSE
		QDEL_NULL(ballistic_trail)
		return
	// Derive the rotation/shear columns once from apply_vars' result. The Y columns contain the initial leg
	// scaling, so normalize them by that scale and multiply by the current total length on every update.
	ballistic_trail_base_a = ballistic_trail_matrix.a
	ballistic_trail_base_b = ballistic_trail_matrix.b / max(0.001, ballistic_trail_scale)
	ballistic_trail_base_d = ballistic_trail_matrix.d
	ballistic_trail_base_e = ballistic_trail_matrix.e / max(0.001, ballistic_trail_scale)
	update_bullet_trail_position()

/// Schedules fade-out for the current trail atom and clears all per-leg trail state.
/obj/projectile/bullet/proc/finish_bullet_trail()
	if(ballistic_trail)
		var/obj/effect/projectile/tracer/bullet/old_trail = ballistic_trail
		ballistic_trail = null
		if(!QDELETED(old_trail))
			animate(old_trail, alpha = 0, time = BALLISTIC_TRAIL_DURATION)
			QDEL_IN(old_trail, BALLISTIC_TRAIL_DURATION)
	ballistic_trail_active = FALSE
	ballistic_trail_matrix = null
	ballistic_trail_start_wx = 0
	ballistic_trail_start_wy = 0
	ballistic_trail_end_wx = 0
	ballistic_trail_end_wy = 0
	ballistic_trail_z = 0
	ballistic_trail_angle = 0
	ballistic_trail_scale = 1
	ballistic_trail_base_a = 1
	ballistic_trail_base_b = 0
	ballistic_trail_base_d = 0
	ballistic_trail_base_e = 1

// Special projectile types that are not conventional firearm rounds opt out.
/obj/projectile/bullet/smite
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/arrow
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/ballista_spear
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/cannonball
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/a40mm
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/c980grenade
	uses_ballistic_rules = FALSE

// Explosive, EMP and incendiary special munitions must never punch through targets and trigger their AoE again.
/obj/projectile/bullet/mm40
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/mm20x138
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/ciws
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/p50/disruptor
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/p50/incendiary
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/dart
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/dnainjector
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/foam_dart
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/gyro
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/harpoon
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/rebar
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/rocket
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/mining_missile
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/security_missile
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/honker
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/mime
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/paperball
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/hair_tie
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/champagne_cork
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/gumball
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/lollipop
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/coin
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/shrapnel
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/incendiary/fire
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/pea
	uses_ballistic_rules = FALSE

// Less-lethal, confetti and training rounds are not firearm projectiles and must not inherit the ballistic trail,
// ricochet cue, cover penetration or overpenetration rules.
/obj/projectile/bullet/honkshot
	uses_ballistic_rules = FALSE
	leaves_white_trail = FALSE

/obj/projectile/bullet/pepperball
	uses_ballistic_rules = FALSE
	leaves_white_trail = FALSE

/obj/projectile/bullet/shotgun_frag12
	uses_ballistic_rules = FALSE

// Non-ballistic energy projectiles declared under the bullet type tree.
/obj/projectile/bullet/pulse
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/c22hl
	uses_ballistic_rules = FALSE

/obj/projectile/bullet/c22ls
	uses_ballistic_rules = FALSE

// Projectile families that keep their white trail and ricochet behaviour but never penetrate cover or bodies.
/obj/projectile/bullet/pellet
	ballistic_cover_penetration = FALSE
	ballistic_overpenetration = FALSE

/obj/projectile/bullet/shotgun_beanbag
	ballistic_cover_penetration = FALSE
	ballistic_overpenetration = FALSE

/obj/projectile/bullet/shotgun_stunslug
	ballistic_cover_penetration = FALSE
	ballistic_overpenetration = FALSE

/obj/projectile/bullet/shotgun_breaching
	ballistic_overpenetration = FALSE

/obj/projectile/bullet/scattershot
	ballistic_cover_penetration = FALSE
	ballistic_overpenetration = FALSE

/obj/projectile/bullet/frangible_slug
	ballistic_cover_penetration = FALSE
	ballistic_overpenetration = FALSE

// These less-lethal rubber/incapacitator rounds also keep their trail and impact audio but never pierce cover or bodies.
/obj/projectile/bullet/c585trappiste/incapacitator
	ballistic_cover_penetration = FALSE
	ballistic_overpenetration = FALSE

/obj/projectile/bullet/c27_54cesarzowa/rubber
	ballistic_cover_penetration = FALSE
	ballistic_overpenetration = FALSE

/obj/projectile/bullet/security/rubber
	ballistic_cover_penetration = FALSE
	ballistic_overpenetration = FALSE

// Ordinary incendiary rounds can still hit and ignite the first target, but must not leave fire fields through it.
/obj/projectile/bullet/incendiary
	ballistic_cover_penetration = FALSE
	ballistic_overpenetration = FALSE

// Calibers for the standard projectile families.
/obj/projectile/bullet/a223
	caliber_mm = 5.56

/obj/projectile/bullet/a300
	caliber_mm = 7.62

/obj/projectile/bullet/a50ae
	caliber_mm = 12.7

/obj/projectile/bullet/a7mm
	caliber_mm = 7

/obj/projectile/bullet/c10mm
	caliber_mm = 10

/obj/projectile/bullet/c14mm
	caliber_mm = 14

/obj/projectile/bullet/c160smart
	caliber_mm = 4.6

/obj/projectile/bullet/c27_54cesarzowa
	caliber_mm = 6.5

/obj/projectile/bullet/c34
	caliber_mm = 8.6

/obj/projectile/bullet/c357
	caliber_mm = 9

/obj/projectile/bullet/c35sol
	caliber_mm = 9

/obj/projectile/bullet/c38
	caliber_mm = 9.6

/obj/projectile/bullet/c3d
	caliber_mm = 9

/obj/projectile/bullet/c40sol
	caliber_mm = 10

/obj/projectile/bullet/c45
	caliber_mm = 11.43

/obj/projectile/bullet/c460rowland
	caliber_mm = 11.4

/obj/projectile/bullet/c46x30mm
	caliber_mm = 4.6

/obj/projectile/bullet/c50cal
	caliber_mm = 12.7

/obj/projectile/bullet/c585trappiste
	caliber_mm = 14.9

/obj/projectile/bullet/c68
	caliber_mm = 6.8

/obj/projectile/bullet/c9mm
	caliber_mm = 9

/obj/projectile/bullet/c9x17mm
	caliber_mm = 9

/obj/projectile/bullet/c9x19mm
	caliber_mm = 9

/obj/projectile/bullet/c38/c32
	caliber_mm = 8.1

/obj/projectile/bullet/ciws
	caliber_mm = 20

/obj/projectile/bullet/frangible_slug
	caliber_mm = 18.5

/obj/projectile/bullet/incendiary
	caliber_mm = 9

/obj/projectile/bullet/incendiary/a7mm
	caliber_mm = 7

/obj/projectile/bullet/incendiary/c10mm
	caliber_mm = 10

/obj/projectile/bullet/incendiary/c34_incendiary
	caliber_mm = 8.6

/obj/projectile/bullet/incendiary/c45
	caliber_mm = 11.43

/obj/projectile/bullet/incendiary/c46x30mm
	caliber_mm = 4.6

/obj/projectile/bullet/incendiary/c9mm
	caliber_mm = 9

/obj/projectile/bullet/incendiary/fnx99
	caliber_mm = 7.62

/obj/projectile/bullet/incendiary/shotgun
	caliber_mm = 18.5

/obj/projectile/bullet/junk
	caliber_mm = 9

/obj/projectile/bullet/lmg
	caliber_mm = 7.62

/obj/projectile/bullet/manned_turret
	caliber_mm = 7.62

/obj/projectile/bullet/marksman
	caliber_mm = 9

/obj/projectile/bullet/mm20x138
	caliber_mm = 20

/obj/projectile/bullet/mm40
	caliber_mm = 40

/obj/projectile/bullet/n762
	caliber_mm = 7.62

/obj/projectile/bullet/p50
	caliber_mm = 12.7

/obj/projectile/bullet/pellet
	caliber_mm = 8.4

/obj/projectile/bullet/pellet/flechette
	caliber_mm = 4

/obj/projectile/bullet/scattershot
	caliber_mm = 18.5

/obj/projectile/bullet/security
	caliber_mm = 9

/obj/projectile/bullet/shotgun_beanbag
	caliber_mm = 18.5

/obj/projectile/bullet/shotgun_breaching
	caliber_mm = 18.5

/obj/projectile/bullet/shotgun_frag12
	caliber_mm = 18.5

/obj/projectile/bullet/shotgun_slug
	caliber_mm = 18.5

/obj/projectile/bullet/shotgun_stunslug
	caliber_mm = 18.5

/obj/projectile/bullet/smart
	caliber_mm = 10

/obj/projectile/bullet/smartrifle
	caliber_mm = 6.8

/obj/projectile/bullet/strilka310
	caliber_mm = 7.9

/obj/projectile/bullet/syndicate_turret
	caliber_mm = 7.62

/obj/projectile/bullet/toolbox_turret
	caliber_mm = 7.62

#undef BALLISTIC_TRAIL_DURATION
#undef BALLISTIC_OVERPENETRATION_THRESHOLD
#undef BALLISTIC_OVERPENETRATION_SCALE
#undef BALLISTIC_OVERPENETRATION_MAX
#undef BALLISTIC_COVER_PENETRATION_SCALE
#undef BALLISTIC_MAX_PIERCES
#undef BALLISTIC_PIERCE_DECAY
#undef NEAR_MISS_CLEARANCE
#undef NEAR_MISS_SCAN_CHUNK
#undef NEAR_MISS_VOLUME
#undef NEAR_MISS_COOLDOWN
#undef ARMOR_RICOCHET_BULLET_THRESHOLD
#undef ARMOR_RICOCHET_VOLUME
#undef ARMOR_RICOCHET_WALL_RESISTANCE
#undef METAL_IMPACT_RICOCHET_VOLUME
#undef METAL_IMPACT_VOLUME_MULTIPLIER
