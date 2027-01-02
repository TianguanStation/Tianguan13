// Zombie instincts: autonomous crowd seeking, retaliation, following, and horde calls.

#define ZOMBIE_RALLY_RANGE 10
#define ZOMBIE_HORDE_DURATION (60 SECONDS)
#define ZOMBIE_HORDE_ARRIVAL_DISTANCE 1
#define ZOMBIE_CROWD_SCAN_RADIUS 3
#define ZOMBIE_TARGET_SCAN_RANGE 9
#define ZOMBIE_TARGET_LOSS_DISTANCE 16
#define ZOMBIE_TARGET_CLAIM_LIMIT 4
#define ZOMBIE_ALERT_RANGE 8
#define ZOMBIE_ALERT_LINGER (8 SECONDS)
#define ZOMBIE_WANDER_MIN_DISTANCE 8
#define ZOMBIE_WANDER_MAX_DISTANCE 18
#define ZOMBIE_WANDER_MIN_TIME (10 SECONDS)
#define ZOMBIE_WANDER_MAX_TIME (22 SECONDS)
#define ZOMBIE_ESCORT_SCAN_RADIUS 9
#define ZOMBIE_ESCORT_DONE_RADIUS 2
#define ZOMBIE_ESCORT_DEST_SCAN_DELAY (2 SECONDS)
#define ZOMBIE_TILE_OCCUPANCY_LIMIT 4
#define ZOMBIE_FIRE_ROLL_MIN_HEALTH_FRACTION 0.5
#define ZOMBIE_BREAK_MAX_DEFLECTION 21
#define ZOMBIE_BREAK_MAX_EFFECTIVE_HP 1200
#define ZOMBIE_MECH_CLAW_DAMAGE 21
#define ZOMBIE_MECH_PART_RIP_CHANCE 5
#define ZOMBIE_MECH_PART_RIP_COOLDOWN (10 SECONDS)
#define ZOMBIE_MECH_EXTERNAL_RIP_HEALTH_FRACTION 0.75
#define ZOMBIE_MECH_INTERNAL_RIP_HEALTH_FRACTION 0.5
#define ZOMBIE_MECH_TARGET_PRIORITY_PENALTY 9000
#define ZOMBIE_MECH_RETALIATION_PRIORITY_BONUS 10000
#define ZOMBIE_COMMAND_ASSAULT_LINGER (5 SECONDS)

GLOBAL_LIST_INIT(zombie_breakable_obstacles, typecacheof(list(
	/obj/structure/window,
	/obj/structure/grille,
	/obj/machinery/door,
)))

/// Cache of the most attractive crowd destination for each Z-level.
GLOBAL_LIST_EMPTY(zombie_crowd_hotspot_cache)
/// Cache of the most infected-populated destination for each Z-level.
GLOBAL_LIST_EMPTY(zombie_infected_hotspot_cache)
/// Every active zombie AI controller, used to spread attackers between targets.
GLOBAL_LIST_EMPTY(zombie_ai_controllers)

/// Number of living humanoid zombies currently occupying a turf.
/// Pathfinding calls this very frequently, so the count is cached for the current tick.
/proc/zombie_tile_occupancy(turf/tile, ignore_cache = FALSE)
	if(!tile)
		return 0
	var/static/list/occupancy_cache = list()
	var/static/cache_tick = -1
	if(cache_tick != world.time)
		occupancy_cache.Cut()
		cache_tick = world.time
	if(!ignore_cache)
		var/cached = occupancy_cache[tile]
		if(!isnull(cached))
			return cached

	var/occupancy = 0
	for(var/atom/movable/occupant as anything in tile.contents)
		if(!isliving(occupant))
			continue
		var/mob/living/living_occupant = occupant
		if(living_occupant.stat == DEAD)
			continue
		if(zombie_is_mob(living_occupant))
			occupancy++
	occupancy_cache[tile] = occupancy
	return occupancy

/// Whether another AI zombie may enter this turf without exceeding the tile cap.
/proc/zombie_tile_has_room(turf/tile)
	return zombie_tile_occupancy(tile) < ZOMBIE_TILE_OCCUPANCY_LIMIT

/// Returns TRUE when a zombie can realistically smash through this obstacle via melee.
/// Filters out invisible fillers, high-deflection barriers (blast doors, reinforced airlocks,
/// prison gates, safes), 100% melee armor objects, and ultra-fortified glazing.
/proc/zombie_can_break_obstacle(obj/obstacle)
	if(!istype(obstacle) || !obstacle.uses_integrity || (obstacle.resistance_flags & INDESTRUCTIBLE))
		return FALSE
	if(istype(obstacle, /obj/structure/fluff/airlock_filler) || obstacle.invisibility > SEE_INVISIBLE_LIVING)
		return FALSE
	var/integrity = obstacle.get_integrity()
	if(integrity <= 0)
		return FALSE
	if(obstacle.damage_deflection > ZOMBIE_BREAK_MAX_DEFLECTION)
		return FALSE
	var/melee_armor = obstacle.get_armor_rating(MELEE)
	if(melee_armor >= 100)
		return FALSE
	var/effective_hp = integrity / max(1 - (melee_armor / 100), 0.01)
	return effective_hp <= ZOMBIE_BREAK_MAX_EFFECTIVE_HP

/// Attackers with a valid target may path through destructible obstacles and smash the quickest route.
/// Zombies under an active horde or command assault order likewise bulldoze obstacles toward their destination.
/proc/zombie_is_breaking_path(mob/living/requester)
	if(!zombie_is_mob(requester))
		return FALSE
	var/datum/ai_controller/zombie/controller = requester.ai_controller
	if(!istype(controller))
		return FALSE
	var/atom/attack_target = controller.attack_target?.resolve()
	if(!isnull(attack_target) && zombie_can_target(requester, attack_target) && !requester.Adjacent(attack_target))
		return TRUE
	var/datum/status_effect/zombie_instinct/instinct = requester.has_status_effect(/datum/status_effect/zombie_instinct)
	if(!istype(instinct) || !instinct.horde_destination || world.time > instinct.horde_expires_at || instinct.horde_destination.z != requester.z)
		return FALSE
	return get_dist(requester, instinct.horde_destination) > ZOMBIE_HORDE_ARRIVAL_DISTANCE

/// Zombies in combat mode should not body-block one another, except when their destination tile is full.
/mob/living/can_mobswap_with(mob/other)
	if(isliving(other) && isliving(src))
		var/mob/living/other_living = other
		if(zombie_is_mob(src) && zombie_is_mob(other_living))
			var/turf/destination = get_turf(other_living)
			if(destination && destination != get_turf(src) && zombie_tile_occupancy(destination, TRUE) >= ZOMBIE_TILE_OCCUPANCY_LIMIT)
				return FALSE
			if(HAS_TRAIT(other_living, TRAIT_NOMOBSWAP) || HAS_TRAIT(src, TRAIT_NOMOBSWAP))
				return FALSE
			var/too_strong = other_living.move_resist > move_force
#ifdef DMRUN
			too_strong = dmrun_mobswap_scale_too_strong(other_living, too_strong)
#endif
			if(!(other_living.mobility_flags & MOBILITY_MOVE))
				return !too_strong
			if(other_living.pulledby == src && !too_strong)
				return TRUE
			if(!isnull(other_living.client) && !isnull(client) && client.intended_direction == other_living.client.intended_direction)
				return cached_multiplicative_slowdown < other_living.cached_multiplicative_slowdown
			return TRUE
	return ..()

/// Let zombies pass through other zombies (even in combat mode), while strictly enforcing the tile cap
/// even when occupants or movers are lying down or otherwise undense.
/mob/living/CanAllowThrough(atom/movable/mover, border_dir)
	if(isliving(mover) && zombie_is_mob(src))
		var/mob/living/living_mover = mover
		if(zombie_is_mob(living_mover))
			var/turf/blocker_turf = get_turf(src)
			var/turf/mover_turf = get_turf(living_mover)
			if(blocker_turf && blocker_turf != mover_turf && zombie_tile_occupancy(blocker_turf, TRUE) >= ZOMBIE_TILE_OCCUPANCY_LIMIT)
				return FALSE
			if(!HAS_TRAIT(src, TRAIT_NOMOBSWAP) && !HAS_TRAIT(living_mover, TRAIT_NOMOBSWAP) && !buckled)
				return TRUE
	return ..()

/// Returns TRUE for the humanoid zombie types created by the infection systems.
/proc/zombie_is_mob(mob/living/target)
	if(!ishuman(target) || isdummy(target))
		return FALSE
	var/mob/living/carbon/human/human_target = target
	if(human_target.has_status_effect(/datum/status_effect/zombie))
		return TRUE
	return istype(human_target.dna?.species, /datum/species/mutant/infectious)

/// Returns TRUE for living humans who have reached the terminal infection stage.
/proc/zombie_is_stage_three_infected(mob/living/target)
	if(!ishuman(target))
		return FALSE
	var/datum/status_effect/zombie_infection_stage/stage_effect = target.has_status_effect(/datum/status_effect/zombie_infection_stage)
	return stage_effect && stage_effect.stage >= 3

/// A healthy-or-wounded human or monkey, or a non-zombie lifeform that recently attacked a zombie.
/// Stage-three infected are deliberately excluded: zombies escort them instead of attacking.
/proc/zombie_is_attackable_prey(mob/living/carbon/human/zombie, mob/living/living_target)
	if(QDELETED(living_target) || living_target == zombie || living_target.stat == DEAD)
		return FALSE
	if(zombie_is_mob(living_target) || zombie_is_stage_three_infected(living_target))
		return FALSE
	if(ishuman(living_target) || ismonkey(living_target))
		return TRUE
	return living_target.has_status_effect(/datum/status_effect/zombie_retaliation) ? TRUE : FALSE

/// Prey includes occupied mechs whose occupants are valid targets.
/proc/zombie_can_target(mob/living/carbon/human/zombie, atom/target)
	if(QDELETED(target) || target == zombie)
		return FALSE
	if(ismecha(target))
		var/obj/vehicle/sealed/mecha/mech = target
		if(mech.z != zombie.z)
			return FALSE
		for(var/mob/living/occupant as anything in mech.occupants)
			if(zombie_is_attackable_prey(zombie, occupant))
				return TRUE
		return FALSE
	if(!isliving(target))
		return FALSE
	var/mob/living/living_target = target
	if(living_target.z != zombie.z)
		return FALSE
	return zombie_is_attackable_prey(zombie, living_target)

/// A stage-three infected who can be grabbed and towed to an infected gathering.
/proc/zombie_can_drag(mob/living/carbon/human/zombie, atom/target)
	if(QDELETED(target) || target == zombie || !ishuman(target))
		return FALSE
	var/mob/living/living_target = target
	if(living_target.stat == DEAD || living_target.z != zombie.z)
		return FALSE
	if(!zombie_is_stage_three_infected(living_target))
		return FALSE
	var/atom/movable/existing_puller = living_target.pulledby
	if(existing_puller && existing_puller != zombie && isliving(existing_puller) && zombie_is_mob(existing_puller))
		return FALSE
	return TRUE

/// Counts nearby primary prey to favour moving toward the densest rooms.
/proc/zombie_crowd_density(atom/center)
	var/nearby_people = 0
	for(var/mob/living/other in range(ZOMBIE_CROWD_SCAN_RADIUS, center))
		if(other.stat == DEAD || zombie_is_mob(other) || zombie_is_stage_three_infected(other))
			continue
		if(ishuman(other) || ismonkey(other))
			nearby_people++
	return nearby_people

/// Number of other zombies already assigned to this target.
/proc/zombie_target_claim_count(atom/target, datum/ai_controller/zombie/requester = null)
	var/assigned = 0
	for(var/datum/ai_controller/zombie/other as anything in GLOB.zombie_ai_controllers)
		if(other == requester || QDELETED(other))
			continue
		if(other.attack_target?.resolve() == target && other.ai_status != AI_STATUS_OFF)
			assigned++
	return assigned

/// Healthier prey is preferred, then crowded rooms; attackers get a small priority bump.
/// Exposed crew is preferred over mechs unless the mech crew has retaliated.
/proc/zombie_target_score(mob/living/carbon/human/zombie, atom/candidate)
	if(ismecha(candidate))
		var/obj/vehicle/sealed/mecha/mech = candidate
		var/best_health_fraction = 0
		var/retaliating = FALSE
		for(var/mob/living/occupant as anything in mech.occupants)
			if(!zombie_is_attackable_prey(zombie, occupant))
				continue
			best_health_fraction = max(best_health_fraction, clamp(occupant.health / max(occupant.maxHealth, 1), 0, 1))
			if(occupant.has_status_effect(/datum/status_effect/zombie_retaliation))
				retaliating = TRUE
		var/turf/mech_turf = get_turf(mech)
		var/mech_score = round(best_health_fraction * 10000) + (mech_turf ? zombie_crowd_density(mech_turf) * 100 : 0) - get_dist(zombie, mech) - ZOMBIE_MECH_TARGET_PRIORITY_PENALTY
		if(retaliating)
			mech_score += ZOMBIE_MECH_RETALIATION_PRIORITY_BONUS
		return mech_score
	var/mob/living/living_candidate = candidate
	var/health_fraction = clamp(living_candidate.health / max(living_candidate.maxHealth, 1), 0, 1)
	var/score = round(health_fraction * 10000) + zombie_crowd_density(living_candidate) * 100 - get_dist(zombie, living_candidate)
	if(living_candidate.has_status_effect(/datum/status_effect/zombie_retaliation))
		score += 2000
	return score

/// Picks the best visible attack target not already being handled by four other zombies.
/proc/find_zombie_attack_target(mob/living/carbon/human/zombie, datum/ai_controller/zombie/requester = null)
	var/atom/best_target
	var/best_score = -INFINITY
	var/list/nearby_atoms = oview(ZOMBIE_TARGET_SCAN_RANGE, zombie)
	for(var/obj/vehicle/sealed/mecha/mech in nearby_atoms)
		if(!zombie_can_target(zombie, mech))
			continue
		if(zombie_target_claim_count(mech, requester) >= ZOMBIE_TARGET_CLAIM_LIMIT)
			continue
		var/mech_score = zombie_target_score(zombie, mech)
		if(mech_score > best_score)
			best_score = mech_score
			best_target = mech
	for(var/mob/living/candidate in nearby_atoms)
		if(!zombie_can_target(zombie, candidate))
			continue
		if(zombie_target_claim_count(candidate, requester) >= ZOMBIE_TARGET_CLAIM_LIMIT)
			continue
		var/score = zombie_target_score(zombie, candidate)
		if(score > best_score)
			best_score = score
			best_target = candidate
	return best_target

/// Finds a populated area anywhere on the zombie's Z-level. Cached briefly per Z.
/proc/get_zombie_crowd_hotspot(mob/living/carbon/human/zombie)
	var/z_level = zombie.z
	if(!z_level)
		return null
	var/z_key = "[z_level]"
	var/list/cache = GLOB.zombie_crowd_hotspot_cache
	var/list/cached = cache[z_key]
	if(cached && cached["time"] <= world.time && world.time - cached["time"] < 3 SECONDS)
		var/datum/weakref/cached_ref = cached["target"]
		var/mob/living/cached_target = cached_ref?.resolve()
		if(cached_target && !QDELETED(cached_target) && cached_target.z == z_level)
			return cached_target

	var/mob/living/best_target
	var/best_score = -INFINITY
	for(var/mob/living/candidate as anything in GLOB.mob_living_list)
		if(!zombie_can_target(zombie, candidate))
			continue
		var/score = zombie_target_score(zombie, candidate)
		if(score > best_score)
			best_score = score
			best_target = candidate

	cache[z_key] = list("time" = world.time, "target" = best_target ? WEAKREF(best_target) : null)
	return best_target

/// Finds the turf of the largest local concentration of zombies or infected humans.
/proc/get_zombie_infected_hotspot(mob/living/carbon/human/zombie, mob/living/excluded = null)
	var/z_level = zombie.z
	if(!z_level)
		return null
	var/z_key = "[z_level]"
	if(!excluded)
		var/list/cached = GLOB.zombie_infected_hotspot_cache[z_key]
		if(cached && cached["time"] <= world.time && world.time - cached["time"] < 3 SECONDS)
			var/datum/weakref/cached_ref = cached["target"]
			var/mob/living/cached_target = cached_ref?.resolve()
			if(cached_target && !QDELETED(cached_target) && cached_target.z == z_level)
				return get_turf(cached_target)

	var/mob/living/best_center
	var/best_score = -INFINITY
	for(var/mob/living/candidate as anything in GLOB.mob_living_list)
		if(candidate.z != z_level || candidate.stat == DEAD || candidate == zombie || candidate == excluded)
			continue
		if(!zombie_is_mob(candidate) && !zombie_infection_is_active(candidate))
			continue
		var/infected_nearby = 0
		for(var/mob/living/other in range(4, candidate))
			if(other.stat == DEAD || other == zombie || other == excluded)
				continue
			if(zombie_is_mob(other) || zombie_infection_is_active(other))
				infected_nearby++
		var/score = infected_nearby * 100 - get_dist(zombie, candidate)
		if(score > best_score)
			best_score = score
			best_center = candidate

	if(!excluded)
		GLOB.zombie_infected_hotspot_cache[z_key] = list("time" = world.time, "target" = best_center ? WEAKREF(best_center) : null)
	return get_turf(best_center)

/// TRUE when the zombie is standing inside any shuttle area of the emergency shuttle.
/proc/zombie_is_on_evac_shuttle(mob/living/carbon/human/zombie)
	if(!SSshuttle || !SSshuttle.emergency)
		return FALSE
	var/obj/docking_port/mobile/emergency/evac = SSshuttle.emergency
	if(!evac.shuttle_areas || !length(evac.shuttle_areas))
		return FALSE
	var/area/current_area = get_area(zombie)
	return current_area in evac.shuttle_areas

/// Picks an interior tile of the docked emergency shuttle for one zombie to board.
/proc/get_zombie_evac_target(mob/living/carbon/human/zombie)
	if(!SSshuttle || !SSshuttle.emergency)
		return null
	var/obj/docking_port/mobile/emergency/evac = SSshuttle.emergency
	if((evac.mode != SHUTTLE_DOCKED && evac.mode != SHUTTLE_IGNITING) || !evac.shuttle_areas || !length(evac.shuttle_areas))
		return null

	var/list/turf/open/interior = list()
	for(var/turf/candidate as anything in evac.return_turfs())
		if(candidate.z != zombie.z || !istype(candidate, /turf/open))
			continue
		if(is_space_or_openspace(candidate) || candidate.is_blocked_turf(exclude_mobs = TRUE, source_atom = zombie))
			continue
		if(!(get_area(candidate) in evac.shuttle_areas))
			continue
		var/has_outside_neighbor = FALSE
		for(var/neighbor_dir in GLOB.alldirs)
			var/turf/neighbor = get_step(candidate, neighbor_dir)
			if(!neighbor || neighbor.z != candidate.z || !(get_area(neighbor) in evac.shuttle_areas))
				has_outside_neighbor = TRUE
				break
		if(!has_outside_neighbor)
			interior += candidate

	var/list/open_interior = list()
	var/best_occupancy = ZOMBIE_TILE_OCCUPANCY_LIMIT
	for(var/turf/candidate as anything in interior)
		var/occupancy = zombie_tile_occupancy(candidate)
		if(occupancy >= ZOMBIE_TILE_OCCUPANCY_LIMIT || occupancy > best_occupancy)
			continue
		if(occupancy < best_occupancy)
			best_occupancy = occupancy
			open_interior.Cut()
		open_interior += candidate
	if(!length(open_interior))
		return null
	return pick(open_interior)

/// A random safe destination on the same Z-level, avoiding space and open holes.
/proc/zombie_pick_roam_turf(mob/living/carbon/human/zombie)
	var/turf/origin = get_turf(zombie)
	if(!origin)
		return null
	for(var/i = 1 to 12)
		var/turf/candidate = get_ranged_target_turf(origin, pick(GLOB.alldirs), rand(ZOMBIE_WANDER_MIN_DISTANCE, ZOMBIE_WANDER_MAX_DISTANCE))
		if(!candidate || candidate.z != origin.z || candidate == origin)
			continue
		if(is_space_or_openspace(candidate) || !isopenturf(candidate))
			continue
		if(candidate.is_blocked_turf(exclude_mobs = TRUE, source_atom = zombie))
			continue
		if(!zombie_tile_has_room(candidate))
			continue
		return candidate
	return null

/// Picks the least crowded, step-reachable adjacent turf for a zombie escaping an overcrowded tile.
/proc/get_zombie_overcrowding_relief_turf(mob/living/carbon/human/zombie)
	var/turf/origin = get_turf(zombie)
	if(!origin || zombie_tile_occupancy(origin, TRUE) <= ZOMBIE_TILE_OCCUPANCY_LIMIT)
		return null
	var/datum/can_pass_info/step_info = new(zombie)
	step_info.zombie_breaking = FALSE
	var/list/best_turfs = list()
	var/best_occupancy = ZOMBIE_TILE_OCCUPANCY_LIMIT
	for(var/turf/candidate in orange(1, origin))
		if(candidate == origin || !isopenturf(candidate) || is_space_or_openspace(candidate))
			continue
		if(candidate.is_blocked_turf(exclude_mobs = TRUE, source_atom = zombie))
			continue
		var/occupancy = zombie_tile_occupancy(candidate, TRUE)
		if(occupancy >= ZOMBIE_TILE_OCCUPANCY_LIMIT || occupancy > best_occupancy)
			continue
		if(origin.LinkBlockedWithAccess(candidate, step_info))
			continue
		if(occupancy < best_occupancy)
			best_occupancy = occupancy
			best_turfs.Cut()
		best_turfs += candidate
	return length(best_turfs) ? pick(best_turfs) : null

/// Marks a living creature that attacked a zombie so living zombies will retaliate.
/datum/status_effect/zombie_retaliation
	id = "zombie_retaliation"
	alert_type = null
	duration = 60 SECONDS
	tick_interval = STATUS_EFFECT_NO_TICK
	status_type = STATUS_EFFECT_REFRESH

/// AI controller used by infected humanoid zombies while no client is attached.
/datum/ai_controller/zombie
	ai_movement = /datum/ai_movement/jps
	movement_delay = 0.4 SECONDS

	var/datum/weakref/attack_target
	var/datum/weakref/investigate_target
	var/investigate_until = 0
	var/datum/weakref/wander_target
	var/wander_expires_at = 0
	var/wander_arrived = FALSE
	var/datum/weakref/escort_target
	var/turf/escort_destination
	var/next_escort_dest_scan = 0
	var/next_escort_scan = 0
	var/turf/evac_target
	var/next_target_scan = 0
	var/next_attack_time = 0
	var/next_obstacle_attack = 0
	var/next_fire_roll_attempt = 0
	var/next_move_retry = 0
	var/current_min_distance = 1

/datum/ai_controller/zombie/TryPossessPawn(atom/new_pawn)
	. = ..()
	GLOB.zombie_ai_controllers |= src
	return .

/datum/ai_controller/zombie/Destroy(force)
	GLOB.zombie_ai_controllers -= src
	release_escort()
	stop_zombie_movement()
	attack_target = null
	investigate_target = null
	wander_target = null
	escort_target = null
	escort_destination = null
	evac_target = null
	return ..(force)

/datum/ai_controller/zombie/on_sentience_gained()
	. = ..()
	attack_target = null
	investigate_target = null
	wander_target = null
	evac_target = null
	release_escort()
	stop_zombie_movement()

/datum/ai_controller/zombie/SelectBehaviors(seconds_per_tick)
	if(QDELETED(pawn) || !ishuman(pawn))
		return
	var/mob/living/carbon/human/zombie = pawn
	if(zombie.stat == DEAD || !zombie_is_mob(zombie))
		release_escort()
		stop_zombie_movement()
		attack_target = null
		return

	var/datum/status_effect/zombie_instinct/instinct = zombie.has_status_effect(/datum/status_effect/zombie_instinct)
	if(!istype(instinct))
		release_escort()
		stop_zombie_movement()
		attack_target = null
		return

	if(try_zombie_fire_roll_response(zombie))
		return
	if(try_zombie_stand_up(zombie))
		return

	var/atom/current_investigate_target = investigate_target?.resolve()
	if(!current_investigate_target || world.time > investigate_until || !zombie_can_target(zombie, current_investigate_target))
		investigate_target = null
		current_investigate_target = null

	var/atom/current_attack_target = attack_target?.resolve()
	if(world.time >= next_target_scan || !zombie_attack_target_valid(zombie, current_attack_target))
		next_target_scan = world.time + 1 SECONDS
		var/atom/previous_target = current_attack_target
		current_attack_target = find_zombie_attack_target(zombie, src)
		attack_target = current_attack_target ? WEAKREF(current_attack_target) : null
		if(current_attack_target && current_attack_target != previous_target)
			zombie_announce_attack_target(zombie, current_attack_target)

	// A command assault only finishes after its followers have been idle at the destination.
	if(current_attack_target && zombie_attack_target_valid(zombie, current_attack_target))
		instinct.horde_arrived_at = 0

	// Already in melee reach: never abandon biting an adjacent target just to spread tiles or smash furniture.
	if(current_attack_target && zombie_attack_target_valid(zombie, current_attack_target) && zombie.Adjacent(current_attack_target))
		release_escort()
		stop_zombie_movement()
		try_attack_adjacent(zombie, current_attack_target)
		return

	if(try_zombie_spread_from_overcrowded_turf(zombie))
		return

	// A follower breaks off as soon as it has a target. The target is kept while
	// it remains within loss range so the zombie does not abandon a wounded prey.
	if(current_attack_target && zombie_attack_target_valid(zombie, current_attack_target))
		release_escort()
		start_zombie_movement(zombie, current_attack_target)
		try_break_path_obstacles(zombie, current_attack_target)
		return
	attack_target = null

	if(try_zombie_evacuation(zombie))
		return

	// The horde call overrides following, dragging, and ordinary roaming.
	if(instinct.horde_destination && world.time <= instinct.horde_expires_at && instinct.horde_destination.z == zombie.z)
		release_escort()
		if(get_dist(zombie, instinct.horde_destination) > ZOMBIE_HORDE_ARRIVAL_DISTANCE)
			instinct.horde_arrived_at = 0
			start_zombie_movement(zombie, instinct.horde_destination)
			try_break_path_obstacles(zombie, instinct.horde_destination)
		else
			stop_zombie_movement()
			if(instinct.horde_is_assault)
				if(!instinct.horde_arrived_at)
					instinct.horde_arrived_at = world.time
				else if(world.time >= instinct.horde_arrived_at + ZOMBIE_COMMAND_ASSAULT_LINGER)
					instinct.clear_horde_order()
		return

	if(try_zombie_escort(zombie))
		return

	if(current_investigate_target && world.time <= investigate_until && zombie_can_target(zombie, current_investigate_target))
		release_escort()
		if(!zombie.Adjacent(current_investigate_target))
			start_zombie_movement(zombie, current_investigate_target)
			try_break_obstacles(zombie, current_investigate_target)
		else
			stop_zombie_movement()
		return

	var/mob/living/carbon/human/leader = instinct.follow_leader?.resolve()
	if(leader && zombie_is_mob(leader) && leader.stat != DEAD && leader.z == zombie.z)
		follow_zombie_leader(zombie, leader)
		return
	else if(instinct.follow_leader)
		instinct.follow_leader = null

	if(try_zombie_wander(zombie))
		return
	stop_zombie_movement()

/// Moves zombies that started stacked beyond the tile cap toward a less occupied neighbor,
/// keeping the chosen relief turf across ticks so 0.25s AI ticks do not cancel the 0.4s move loop.
/datum/ai_controller/zombie/proc/try_zombie_spread_from_overcrowded_turf(mob/living/carbon/human/zombie)
	var/turf/origin = get_turf(zombie)
	if(!origin || zombie_tile_occupancy(origin, TRUE) <= ZOMBIE_TILE_OCCUPANCY_LIMIT)
		return FALSE
	var/turf/current_dest = ai_movement.moving_controllers[src]
	if(isturf(current_dest) && current_dest != origin && get_dist(origin, current_dest) <= 1 && isopenturf(current_dest) && !is_space_or_openspace(current_dest) && zombie_tile_occupancy(current_dest, TRUE) < ZOMBIE_TILE_OCCUPANCY_LIMIT)
		var/datum/can_pass_info/keep_info = new(zombie)
		keep_info.zombie_breaking = FALSE
		if(!origin.LinkBlockedWithAccess(current_dest, keep_info))
			start_zombie_movement(zombie, current_dest, 0)
			return TRUE
	var/turf/destination = get_zombie_overcrowding_relief_turf(zombie)
	if(!destination)
		return FALSE
	start_zombie_movement(zombie, destination, 0)
	return TRUE

/// Follows a player zombie from an adjacent tile, leaving the leader's tile clear for movement and interaction.
/datum/ai_controller/zombie/proc/follow_zombie_leader(mob/living/carbon/human/zombie, mob/living/carbon/human/leader)
	release_escort()
	var/turf/leader_turf = get_turf(leader)
	var/turf/zombie_turf = get_turf(zombie)
	if(!leader_turf || !zombie_turf || leader_turf.z != zombie_turf.z)
		stop_zombie_movement()
		return FALSE
	if(leader_turf == zombie_turf)
		stop_zombie_movement()
		return TRUE
	if(zombie.Adjacent(leader))
		stop_zombie_movement()
		return TRUE
	start_zombie_movement(zombie, leader, 1)
	try_break_obstacles(zombie, leader)
	return TRUE

/// Healthy zombies stop to roll out fires. Seriously injured zombies ignore the flames and keep attacking.
/datum/ai_controller/zombie/proc/try_zombie_fire_roll_response(mob/living/carbon/human/zombie)
	if(!zombie.on_fire || zombie.fire_stacks <= 0)
		return FALSE
	var/seriously_injured = zombie.health <= zombie.maxHealth * ZOMBIE_FIRE_ROLL_MIN_HEALTH_FRACTION
	var/datum/status_effect/stop_drop_roll/rolling = zombie.has_status_effect(/datum/status_effect/stop_drop_roll)
	if(rolling)
		stop_zombie_movement()
		if(seriously_injured)
			qdel(rolling)
			zombie.SetKnockdown(0)
			return FALSE
		return TRUE
	if(seriously_injured || world.time < next_fire_roll_attempt)
		return FALSE
	if(zombie.buckled || HAS_TRAIT(zombie, TRAIT_IMMOBILIZED))
		return FALSE
	next_fire_roll_attempt = world.time + 1 SECONDS
	if(!zombie.resist_fire())
		return FALSE
	stop_zombie_movement()
	return TRUE

/// AI zombies prefer to fight on their feet and wait out temporary knockdowns instead of crawling,
/// while allowing permanently floored (legless), buckled, or aggressively grabbed zombies to keep acting.
/datum/ai_controller/zombie/proc/try_zombie_stand_up(mob/living/carbon/human/zombie)
	if(zombie.body_position == STANDING_UP)
		return FALSE
	if(zombie.has_status_effect(/datum/status_effect/stop_drop_roll))
		stop_zombie_movement()
		return TRUE
	if(zombie.buckled || (zombie.pulledby && zombie.pulledby.grab_state) || !(zombie.mobility_flags & MOBILITY_REST))
		return FALSE
	if(HAS_TRAIT_FROM(zombie, TRAIT_FLOORED, LACKING_LOCOMOTION_APPENDAGES_TRAIT))
		return FALSE
	if(zombie.IsKnockdown() || HAS_TRAIT(zombie, TRAIT_FLOORED))
		stop_zombie_movement()
		return TRUE
	stop_zombie_movement()
	if(zombie.resting)
		zombie.set_resting(FALSE, TRUE, TRUE)
	else
		zombie.get_up(instant = TRUE)
	return FALSE

/// Handles the emergency shuttle: board when docked, stay aboard after departure.
/datum/ai_controller/zombie/proc/try_zombie_evacuation(mob/living/carbon/human/zombie)
	if(!SSshuttle || !SSshuttle.emergency)
		return FALSE
	var/obj/docking_port/mobile/emergency/evac = SSshuttle.emergency
	var/evac_active = evac.mode == SHUTTLE_DOCKED || evac.mode == SHUTTLE_IGNITING
	if(evac_active)
		release_escort()
		if(QDELETED(evac_target) || evac_target.z != zombie.z || (!zombie.Adjacent(evac_target) && !zombie_tile_has_room(evac_target)))
			evac_target = get_zombie_evac_target(zombie)
		if(!evac_target)
			if(zombie_is_on_evac_shuttle(zombie))
				stop_zombie_movement()
				return TRUE
			return FALSE
		if(zombie_is_on_evac_shuttle(zombie) && zombie.Adjacent(evac_target))
			stop_zombie_movement()
		else
			start_zombie_movement(zombie, evac_target, 0)
			try_break_obstacles(zombie, evac_target)
		return TRUE
	if(zombie_is_on_evac_shuttle(zombie))
		release_escort()
		stop_zombie_movement()
		return TRUE
	return FALSE

/// Tries to grab a stage-three infected and tow them toward the densest infected group.
/datum/ai_controller/zombie/proc/try_zombie_escort(mob/living/carbon/human/zombie)
	var/mob/living/current_escort = escort_target?.resolve()
	if(escort_target && (!current_escort || !zombie_can_drag(zombie, current_escort)))
		release_escort()
		current_escort = null
		next_escort_scan = world.time + 1 SECONDS

	if(!current_escort && world.time >= next_escort_scan)
		next_escort_scan = world.time + 1 SECONDS
		var/mob/living/candidate = find_zombie_escort_target(zombie)
		if(candidate)
			var/turf/destination = get_zombie_infected_hotspot(zombie, candidate)
			if(destination && get_dist(candidate, destination) > ZOMBIE_ESCORT_DONE_RADIUS)
				current_escort = candidate
				escort_target = WEAKREF(candidate)
				escort_destination = destination
				next_escort_dest_scan = world.time + ZOMBIE_ESCORT_DEST_SCAN_DELAY
			else
				next_escort_scan = world.time + 5 SECONDS

	if(!current_escort)
		return FALSE

	if(zombie.pulling != current_escort)
		if(!zombie.Adjacent(current_escort))
			start_zombie_movement(zombie, current_escort)
			try_break_obstacles(zombie, current_escort)
			return TRUE
		if(zombie.pulling)
			zombie.stop_pulling()
		zombie.start_pulling(current_escort, supress_message = TRUE)
		if(zombie.pulling != current_escort)
			release_escort()
			next_escort_scan = world.time + 5 SECONDS
			return FALSE

	if(world.time >= next_escort_dest_scan || QDELETED(escort_destination))
		escort_destination = get_zombie_infected_hotspot(zombie, current_escort)
		next_escort_dest_scan = world.time + ZOMBIE_ESCORT_DEST_SCAN_DELAY

	if(!escort_destination)
		stop_zombie_movement()
		return TRUE
	if(get_dist(zombie, escort_destination) <= ZOMBIE_ESCORT_DONE_RADIUS)
		stop_zombie_movement()
		release_escort()
		next_escort_scan = world.time + 5 SECONDS
		return FALSE

	start_zombie_movement(zombie, escort_destination)
	try_break_obstacles(zombie, escort_destination)
	return TRUE

/// Self-directed roaming. Sometimes heads to a shared gathering spot, sometimes splits off alone.
/datum/ai_controller/zombie/proc/try_zombie_wander(mob/living/carbon/human/zombie)
	var/atom/current_wander = wander_target?.resolve()
	if(world.time >= wander_expires_at || !zombie_wander_target_valid(zombie, current_wander))
		current_wander = choose_zombie_wander_target(zombie, current_wander)
		wander_target = current_wander ? WEAKREF(current_wander) : null
		wander_arrived = FALSE
		if(!current_wander)
			wander_expires_at = world.time + 3 SECONDS
			return FALSE

	if(current_wander && zombie.Adjacent(current_wander))
		stop_zombie_movement()
		if(!wander_arrived)
			wander_arrived = TRUE
			wander_expires_at = min(wander_expires_at, world.time + rand(2 SECONDS, 5 SECONDS))
		return TRUE

	wander_arrived = FALSE
	start_zombie_movement(zombie, current_wander)
	try_break_obstacles(zombie, current_wander)
	return TRUE

/datum/ai_controller/zombie/proc/choose_zombie_wander_target(mob/living/carbon/human/zombie, atom/previous_target = null)
	var/atom/new_target
	if(prob(70))
		var/list/gather_spots = list()
		var/mob/living/humans = get_zombie_crowd_hotspot(zombie)
		if(humans)
			gather_spots += humans
		var/turf/infected_turf = get_zombie_infected_hotspot(zombie)
		if(infected_turf)
			gather_spots += infected_turf
		if(length(gather_spots))
			new_target = pick(gather_spots)
	if(!new_target || new_target == previous_target)
		new_target = zombie_pick_roam_turf(zombie)
	if(!new_target)
		wander_expires_at = world.time + 3 SECONDS
		return null
	wander_expires_at = world.time + rand(ZOMBIE_WANDER_MIN_TIME, ZOMBIE_WANDER_MAX_TIME)
	return new_target

/datum/ai_controller/zombie/proc/zombie_wander_target_valid(mob/living/carbon/human/zombie, atom/target)
	if(QDELETED(target) || target.z != zombie.z)
		return FALSE
	if(isliving(target))
		return zombie_can_target(zombie, target)
	if(isturf(target))
		var/turf/wander_turf = target
		return !is_space_or_openspace(wander_turf) && !wander_turf.is_blocked_turf(exclude_mobs = TRUE, source_atom = zombie)
	return FALSE

/datum/ai_controller/zombie/proc/zombie_attack_target_valid(mob/living/carbon/human/zombie, atom/target)
	return zombie_can_target(zombie, target) && get_dist(zombie, target) <= ZOMBIE_TARGET_LOSS_DISTANCE

/// Called when another living thing or occupied mech attacks the controlling zombie.
/datum/ai_controller/zombie/proc/alert_to_attacker(atom/attacker)
	if(!zombie_can_target(pawn, attacker))
		return
	if(zombie_target_claim_count(attacker, src) >= ZOMBIE_TARGET_CLAIM_LIMIT)
		investigate_target = WEAKREF(attacker)
		investigate_until = world.time + ZOMBIE_ALERT_LINGER
		return
	attack_target = WEAKREF(attacker)
	next_target_scan = world.time + 3 SECONDS
	zombie_announce_attack_target(pawn, attacker)

/// Another zombie calls this when it finds prey; join if a target slot is free.
/datum/ai_controller/zombie/proc/hear_zombie_alert(atom/target)
	if(!zombie_can_target(pawn, target))
		return
	var/atom/current_attack_target = attack_target?.resolve()
	if(current_attack_target && zombie_attack_target_valid(pawn, current_attack_target))
		return
	if(zombie_target_claim_count(target, src) >= ZOMBIE_TARGET_CLAIM_LIMIT)
		investigate_target = WEAKREF(target)
		investigate_until = world.time + ZOMBIE_ALERT_LINGER
		return
	attack_target = WEAKREF(target)
	next_target_scan = world.time + 3 SECONDS

/datum/ai_controller/zombie/proc/stop_zombie_movement()
	if(ai_movement.moving_controllers[src])
		ai_movement.stop_moving_towards(src)
	current_min_distance = 1

/datum/ai_controller/zombie/proc/start_zombie_movement(mob/living/carbon/human/zombie, atom/target, min_distance = 1)
	var/already_moving = ai_movement.moving_controllers[src]
	if(already_moving == target && current_min_distance == min_distance)
		return
	if(already_moving)
		ai_movement.stop_moving_towards(src)
	else if(world.time < next_move_retry)
		return
	if(!already_moving)
		next_move_retry = world.time + 1 SECONDS
	current_min_distance = min_distance
	ai_movement.start_moving_towards(src, target, min_distance)

/datum/ai_controller/zombie/proc/try_attack_adjacent(mob/living/carbon/human/zombie, atom/target)
	if(world.time < next_attack_time)
		return
	next_attack_time = world.time + 0.6 SECONDS
	if(ismecha(target))
		var/obj/vehicle/sealed/mecha/mech = target
		mech.zombie_attack_mecha(zombie)
		return
	INVOKE_ASYNC(src, TYPE_PROC_REF(/datum/ai_controller, ai_interact), target, TRUE)

/// Zombies claw at mechs instead of harmlessly tapping their armor. Covers client-controlled zombies.
/obj/vehicle/sealed/mecha/attack_hand(mob/living/user, list/modifiers)
	if(zombie_is_mob(user) && user.combat_mode)
		return zombie_attack_mecha(user)
	return ..()

/// Client-controlled zombies attack mechs with their claw item; intercept that chain so it uses the same claw logic.
/obj/item/mutant_hand/zombie/pre_attack(atom/target, mob/living/user, list/modifiers, list/attack_modifiers)
	if(ismecha(target) && zombie_is_mob(user))
		var/obj/vehicle/sealed/mecha/mech = target
		mech.zombie_attack_mecha(user, ZOMBIE_MECH_PART_RIP_CHANCE, src)
		return TRUE
	return ..()

/// Performs one zombie claw attack against a mech. Parts are only torn when the strike actually lowers
/// chassis integrity, so a Durand shield or a fully absorbing armor module cannot trigger a rip.
/obj/vehicle/sealed/mecha/proc/zombie_attack_mecha(mob/living/carbon/human/zombie, rip_chance = ZOMBIE_MECH_PART_RIP_CHANCE, obj/item/claw_item = null)
	if(QDELETED(zombie) || QDELETED(src) || !zombie_is_mob(zombie))
		return 0
	var/obj/item/claw = claw_item || zombie.get_active_held_item()
	var/claw_damage = max(1, claw?.force || ZOMBIE_MECH_CLAW_DAMAGE)
	var/claw_damage_type = claw?.damtype || BRUTE
	zombie.changeNext_move(CLICK_CD_MELEE)
	zombie.do_attack_animation(src, ATTACK_EFFECT_CLAW)
	playsound(loc, claw?.hitsound || 'sound/effects/hallucinations/growl1.ogg', 60, TRUE)
	zombie.visible_message(
		span_danger(LANG("manual.zombie_mecha_claw", list(zombie, src))),
		span_danger(LANG("manual.zombie_mecha_claw_self", list(src))),
	)
	log_combat(zombie, src, "clawed")
	log_message("Attack by zombie. Attacker - [zombie].", LOG_MECHA, color="red")
	var/integrity_before = atom_integrity
	// The claw animation/cooldown above must be the only one; suppress the generic animation inside attack_generic.
	var/damage_taken = attack_generic(zombie, claw_damage, claw_damage_type, MELEE, TRUE, 0, perform_animation = FALSE)
	if(!QDELETED(src) && atom_integrity > 0 && atom_integrity < integrity_before && prob(rip_chance))
		zombie_rip_mecha_part(zombie)
	return damage_taken

/// Tears a random removable module off a damaged mech. Internal parts require lower integrity or
/// an opened/damaged panel, and each mech can lose at most one part per cooldown.
/obj/vehicle/sealed/mecha/proc/zombie_rip_mecha_part(mob/living/carbon/human/zombie)
	if(QDELETED(src) || QDELETED(zombie) || world.time < next_zombie_part_rip)
		return null
	var/turf/drop_turf = get_turf(src)
	if(!drop_turf)
		return null
	// Operational armor plating must be broken through before any equipment can be torn off.
	for(var/obj/item/mecha_parts/mecha_equipment/armor/mech_armor in flat_equipment)
		if(mech_armor.armor_operational)
			return null
	var/integrity_fraction = max_integrity > 0 ? atom_integrity / max_integrity : 0
	var/list/obj/item/mecha_parts/mecha_equipment/detachable_equipment = list()
	for(var/obj/item/mecha_parts/mecha_equipment/equipment as anything in flat_equipment)
		if(equipment.detachable)
			detachable_equipment += equipment
	if(length(detachable_equipment) && integrity_fraction < ZOMBIE_MECH_EXTERNAL_RIP_HEALTH_FRACTION)
		var/obj/item/mecha_parts/mecha_equipment/ripped_equipment = pick(detachable_equipment)
		ripped_equipment.detach(drop_turf)
		next_zombie_part_rip = world.time + ZOMBIE_MECH_PART_RIP_COOLDOWN
		zombie_rip_mecha_part_feedback(zombie, ripped_equipment, drop_turf)
		return ripped_equipment
	if(!(mecha_flags & PANEL_OPEN) && !internal_damage && integrity_fraction >= ZOMBIE_MECH_INTERNAL_RIP_HEALTH_FRACTION)
		return null
	var/list/obj/item/stock_parts/installed_parts = list()
	if(cell)
		installed_parts += cell
	if(scanmod)
		installed_parts += scanmod
	if(capacitor)
		installed_parts += capacitor
	if(servo)
		installed_parts += servo
	if(!length(installed_parts))
		return null
	var/obj/item/stock_parts/ripped_part = pick(installed_parts)
	ripped_part.forceMove(drop_turf)
	locate_parts()
	next_zombie_part_rip = world.time + ZOMBIE_MECH_PART_RIP_COOLDOWN
	zombie_rip_mecha_part_feedback(zombie, ripped_part, drop_turf)
	return ripped_part

/obj/vehicle/sealed/mecha/proc/zombie_rip_mecha_part_feedback(mob/living/carbon/human/zombie, atom/movable/ripped, turf/drop_turf)
	zombie.visible_message(
		span_danger(LANG("manual.zombie_mecha_part_ripped", list(zombie, ripped, src))),
		span_danger(LANG("manual.zombie_mecha_part_ripped_self", list(ripped, src))),
	)
	to_chat(occupants, span_userdanger(LANG("manual.zombie_mecha_part_ripped_pilot", list(zombie, ripped))))
	playsound(drop_turf, 'sound/items/weapons/slash.ogg', 70, TRUE)
	log_message("[zombie] tore [ripped] off [src].", LOG_MECHA, color="red")

/datum/ai_controller/zombie/proc/release_escort()
	var/mob/living/current_escort = escort_target?.resolve()
	if(current_escort && ishuman(pawn))
		var/mob/living/carbon/human/zombie = pawn
		if(zombie.pulling == current_escort)
			zombie.stop_pulling()
	escort_target = null
	escort_destination = null

/// Returns TRUE when an obstacle is an unlocked, powered public airlock that opens on bump.
/proc/zombie_airlock_opens_on_bump(mob/living/carbon/human/zombie, obj/obstacle)
	if(!istype(obstacle, /obj/machinery/door/airlock))
		return FALSE
	var/obj/machinery/door/airlock/door = obstacle
	return door.hasPower() && !door.locked && !door.welded && door.allowed(zombie)

/// Returns the first visible, dense, destructible object blocking a step in this direction.
/datum/ai_controller/zombie/proc/find_zombie_breakable_blocker(mob/living/carbon/human/zombie, turf/origin, direction, break_any = TRUE)
	if(!zombie || !origin || !direction)
		return null
	var/is_diag = ISDIAGONALDIR(direction)
	if(!is_diag)
		for(var/obj/obstacle in origin.contents)
			if(!(obstacle.flags_1 & ON_BORDER_1) || obstacle.dir != direction)
				continue
			if(!break_any && !is_type_in_typecache(obstacle, GLOB.zombie_breakable_obstacles))
				continue
			if(!zombie_can_break_obstacle(obstacle) || !obstacle.density || obstacle.IsObscured() || zombie.see_invisible < obstacle.invisibility)
				continue
			if(zombie_airlock_opens_on_bump(zombie, obstacle))
				continue
			return obstacle

	var/turf/next_turf = get_step(origin, direction)
	if(!next_turf)
		return null
	var/reverse_dir = turn(direction, 180)
	for(var/obj/obstacle in next_turf.contents)
		if(obstacle.flags_1 & ON_BORDER_1)
			if(is_diag || obstacle.dir != reverse_dir)
				continue
		if(!break_any && !is_type_in_typecache(obstacle, GLOB.zombie_breakable_obstacles))
			continue
		if(!zombie_can_break_obstacle(obstacle) || !obstacle.density || obstacle.IsObscured() || zombie.see_invisible < obstacle.invisibility)
			continue
		if(zombie_airlock_opens_on_bump(zombie, obstacle))
			continue
		return obstacle
	return null

/datum/ai_controller/zombie/proc/attack_zombie_obstacle(obj/obstacle)
	next_obstacle_attack = world.time + 1 SECONDS
	INVOKE_ASYNC(src, TYPE_PROC_REF(/datum/ai_controller, ai_interact), obstacle, TRUE)

/// Attacks blocking obstacles along the heading toward target (restricted to doors/windows/grilles
/// unless break_any is TRUE, and skipping steps that are already passable without breaking).
/datum/ai_controller/zombie/proc/try_break_obstacles(mob/living/carbon/human/zombie, atom/target, break_any = FALSE)
	if(world.time < next_obstacle_attack)
		return FALSE
	var/turf/zombie_turf = get_turf(zombie)
	if(!zombie_turf)
		return FALSE
	var/direction = get_dir(zombie, target)
	if(!direction)
		return FALSE
	var/list/directions = list(direction)
	if(ISDIAGONALDIR(direction))
		directions = list()
		for(var/cardinal in GLOB.cardinals)
			if(cardinal & direction)
				directions += cardinal

	var/datum/can_pass_info/normal_info = new(zombie)
	normal_info.zombie_breaking = FALSE
	for(var/direction_to_check as anything in directions)
		var/turf/next_turf = get_step(zombie_turf, direction_to_check)
		if(next_turf && !zombie_turf.LinkBlockedWithAccess(next_turf, normal_info))
			continue
		var/obj/obstacle = find_zombie_breakable_blocker(zombie, zombie_turf, direction_to_check, break_any)
		if(obstacle)
			attack_zombie_obstacle(obstacle)
			return TRUE
	return FALSE

/// Chasing or ordered zombies may path through destructible obstacles and smash each blocker along that fastest route.
/datum/ai_controller/zombie/proc/try_break_path_obstacles(mob/living/carbon/human/zombie, atom/target)
	if(world.time < next_obstacle_attack)
		return FALSE
	var/turf/zombie_turf = get_turf(zombie)
	if(!zombie_turf)
		return FALSE
	var/datum/move_loop/has_target/jps/path_loop = GLOB.move_manager.processing_on(zombie, SSai_movement)
	if(!istype(path_loop) || !length(path_loop.movement_path))
		return try_break_obstacles(zombie, target, break_any = TRUE)

	var/turf/next_turf
	for(var/turf/path_turf as anything in path_loop.movement_path)
		if(path_turf == zombie_turf)
			continue
		next_turf = path_turf
		break
	if(!next_turf)
		return try_break_obstacles(zombie, target, break_any = TRUE)
	var/datum/can_pass_info/normal_info = new(zombie)
	normal_info.zombie_breaking = FALSE
	if(get_dist(zombie_turf, next_turf) <= 1 && !zombie_turf.LinkBlockedWithAccess(next_turf, normal_info))
		return FALSE
	var/direction = get_dir(zombie_turf, next_turf)
	if(!direction)
		return FALSE

	var/list/directions = list(direction)
	if(ISDIAGONALDIR(direction))
		directions = list()
		for(var/cardinal in GLOB.cardinals)
			if(cardinal & direction)
				directions += cardinal
	for(var/direction_to_check as anything in directions)
		var/obj/obstacle = find_zombie_breakable_blocker(zombie, zombie_turf, direction_to_check, break_any = TRUE)
		if(obstacle)
			attack_zombie_obstacle(obstacle)
			return TRUE
	if(ISDIAGONALDIR(direction))
		var/obj/diagonal_obstacle = find_zombie_breakable_blocker(zombie, zombie_turf, direction, break_any = TRUE)
		if(diagonal_obstacle)
			attack_zombie_obstacle(diagonal_obstacle)
			return TRUE
	return FALSE

/proc/find_zombie_escort_target(mob/living/carbon/human/zombie)
	var/mob/living/best_target
	var/best_distance = INFINITY
	for(var/mob/living/candidate in oview(ZOMBIE_ESCORT_SCAN_RADIUS, zombie))
		if(!zombie_can_drag(zombie, candidate))
			continue
		var/distance = get_dist(zombie, candidate)
		if(distance < best_distance)
			best_distance = distance
			best_target = candidate
	return best_target

/// A nearby zombie spots prey and calls out; nearby zombies swarm to the same target.
/proc/zombie_announce_attack_target(mob/living/carbon/human/zombie, atom/target)
	playsound(get_turf(zombie), 'sound/effects/hallucinations/growl1.ogg', 50, TRUE, ZOMBIE_ALERT_RANGE)
	for(var/mob/living/carbon/human/hearer in range(ZOMBIE_ALERT_RANGE, zombie))
		if(hearer == zombie || hearer.client || !zombie_is_mob(hearer))
			continue
		var/datum/ai_controller/zombie/listener = hearer.ai_controller
		if(istype(listener))
			listener.hear_zombie_alert(target)

/// Shared zombie instincts: player abilities, follow orders, and horde orders.
/datum/status_effect/zombie_instinct
	id = "zombie_instinct"
	alert_type = null
	duration = STATUS_EFFECT_PERMANENT
	tick_interval = 0.5 SECONDS

	var/datum/weakref/follow_leader
	var/turf/horde_destination
	var/horde_expires_at = 0
	/// TRUE when the current destination came from Command Assault instead of Summon the Horde.
	var/horde_is_assault = FALSE
	/// World time at which a Command Assault follower first became idle at its destination.
	var/horde_arrived_at = 0
	var/datum/action/cooldown/zombie/rally/rally_action
	var/datum/action/cooldown/zombie/horde/horde_action
	var/datum/action/cooldown/zombie/dismiss/dismiss_action
	var/datum/action/cooldown/zombie/command_assault/command_assault_action
	var/atom/movable/screen/zombie_horde_arrow/horde_arrow
	/// Whether this status effect attached `/datum/element/relay_attackers` to owner.
	var/added_relay_attackers = FALSE

/datum/status_effect/zombie_instinct/on_apply()
	. = ..()
	var/mob/living/carbon/human/zombie = owner
	if(!zombie_is_mob(zombie) || isdummy(zombie))
		return FALSE

	if(!HAS_TRAIT(zombie, TRAIT_RELAYING_ATTACKER))
		zombie.AddElement(/datum/element/relay_attackers)
		added_relay_attackers = TRUE
	RegisterSignal(zombie, COMSIG_ATOM_WAS_ATTACKED, PROC_REF(on_owner_attacked))
	RegisterSignal(zombie, COMSIG_MOB_LOGOUT, PROC_REF(on_owner_logout))

	ensure_zombie_ai_controller(zombie)

	rally_action = new(zombie)
	horde_action = new(zombie)
	dismiss_action = new(zombie)
	command_assault_action = new(zombie)
	rally_action.Grant(zombie)
	horde_action.Grant(zombie)
	dismiss_action.Grant(zombie)
	command_assault_action.Grant(zombie)
	return .

/datum/status_effect/zombie_instinct/proc/ensure_zombie_ai_controller(mob/living/carbon/human/zombie)
	if(!SSai_movement?.initialized || !SSai_movement.movement_types)
		return
	if(zombie.ai_controller && !istype(zombie.ai_controller, /datum/ai_controller/zombie))
		qdel(zombie.ai_controller)
	if(!istype(zombie.ai_controller, /datum/ai_controller/zombie))
		zombie.ai_controller = new /datum/ai_controller/zombie(zombie)
	if(zombie.client)
		zombie.ai_controller.on_sentience_gained()

/datum/status_effect/zombie_instinct/on_remove()
	if(owner)
		UnregisterSignal(owner, list(COMSIG_ATOM_WAS_ATTACKED, COMSIG_MOB_LOGOUT))
		if(added_relay_attackers)
			owner.RemoveElement(/datum/element/relay_attackers)
			added_relay_attackers = FALSE
		if(owner.client && horde_arrow)
			owner.client.screen -= horde_arrow
		if(owner.ai_controller && istype(owner.ai_controller, /datum/ai_controller/zombie))
			qdel(owner.ai_controller)
	QDEL_NULL(horde_arrow)
	QDEL_NULL(rally_action)
	QDEL_NULL(horde_action)
	QDEL_NULL(dismiss_action)
	QDEL_NULL(command_assault_action)
	return ..()

/datum/status_effect/zombie_instinct/proc/on_owner_logout(datum/source)
	SIGNAL_HANDLER
	if(owner?.client && horde_arrow)
		owner.client.screen -= horde_arrow

/datum/status_effect/zombie_instinct/tick(seconds_between_ticks)
	var/mob/living/carbon/human/zombie = owner
	if(QDELETED(zombie) || !zombie_is_mob(zombie))
		qdel(src)
		return

	if(!istype(zombie.ai_controller, /datum/ai_controller/zombie))
		ensure_zombie_ai_controller(zombie)

	if(horde_destination && (world.time > horde_expires_at || zombie.z != horde_destination.z))
		clear_horde_order()

	update_horde_arrow(zombie)

/datum/status_effect/zombie_instinct/proc/set_follow_leader(mob/living/carbon/human/leader)
	follow_leader = WEAKREF(leader)
	clear_horde_order()

/datum/status_effect/zombie_instinct/proc/set_horde_destination(turf/destination, duration, is_assault = FALSE)
	horde_destination = destination
	horde_expires_at = world.time + duration
	horde_is_assault = is_assault
	horde_arrived_at = 0

/datum/status_effect/zombie_instinct/proc/clear_horde_order()
	horde_destination = null
	horde_expires_at = 0
	horde_is_assault = FALSE
	horde_arrived_at = 0
	update_horde_arrow(owner)

/datum/status_effect/zombie_instinct/proc/on_owner_attacked(datum/source, atom/attacker, attack_flags, direction)
	SIGNAL_HANDLER
	if(QDELETED(attacker) || attacker == owner)
		return
	if(ismecha(attacker))
		var/obj/vehicle/sealed/mecha/mech = attacker
		var/applied_retaliation = FALSE
		for(var/mob/living/occupant as anything in mech.occupants)
			if(!zombie_is_attackable_prey(owner, occupant))
				continue
			occupant.apply_status_effect(/datum/status_effect/zombie_retaliation)
			applied_retaliation = TRUE
		if(applied_retaliation && istype(owner.ai_controller, /datum/ai_controller/zombie))
			var/datum/ai_controller/zombie/zombie_controller = owner.ai_controller
			zombie_controller.alert_to_attacker(mech)
		return
	if(!isliving(attacker) || zombie_is_mob(attacker))
		return
	var/mob/living/living_attacker = attacker
	living_attacker.apply_status_effect(/datum/status_effect/zombie_retaliation)
	if(istype(owner.ai_controller, /datum/ai_controller/zombie))
		var/datum/ai_controller/zombie/zombie_controller = owner.ai_controller
		var/atom/alert_target = ismecha(living_attacker.loc) ? living_attacker.loc : living_attacker
		zombie_controller.alert_to_attacker(alert_target)

/datum/status_effect/zombie_instinct/proc/update_horde_arrow(mob/living/carbon/human/zombie)
	if(!zombie.client)
		return
	if(!horde_destination || zombie.z != horde_destination.z)
		if(horde_arrow)
			zombie.client.screen -= horde_arrow
		return
	var/direction = get_dir(zombie, horde_destination)
	if(!direction)
		if(horde_arrow)
			zombie.client.screen -= horde_arrow
		return
	var/arrow_symbol
	switch(direction)
		if(NORTH)
			arrow_symbol = "↑"
		if(SOUTH)
			arrow_symbol = "↓"
		if(EAST)
			arrow_symbol = "→"
		if(WEST)
			arrow_symbol = "←"
		if(NORTHEAST)
			arrow_symbol = "↗"
		if(NORTHWEST)
			arrow_symbol = "↖"
		if(SOUTHEAST)
			arrow_symbol = "↘"
		if(SOUTHWEST)
			arrow_symbol = "↙"
	if(!arrow_symbol)
		if(horde_arrow)
			zombie.client.screen -= horde_arrow
		return
	if(!horde_arrow)
		horde_arrow = new()
	horde_arrow.maptext = "<span style='font-size: 56px; font-weight: bold; color: #ff2626; text-align: center'>[arrow_symbol]</span>"
	zombie.client.screen |= horde_arrow

/// A large on-screen direction glyph shown to client-controlled zombies during a horde call.
/atom/movable/screen/zombie_horde_arrow
	name = "horde direction"
	icon_state = "blank"
	screen_loc = "CENTER-2,CENTER+2"
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	maptext_width = 128
	maptext_height = 128
	maptext_x = 16
	maptext_y = 16
	layer = 1000

/// Cooldown action that turns nearby zombies into followers.
/datum/action/cooldown/zombie/rally
	name = "Rally Zombies"
	desc = "Call nearby zombies to follow you. They will break off to attack when they find a target, then resume following."
	button_icon = 'icons/mob/actions/actions_animal.dmi'
	button_icon_state = "command"
	check_flags = AB_CHECK_CONSCIOUS
	cooldown_time = 0

/datum/action/cooldown/zombie/rally/New(Target)
	name = LANG("manual.zombie_rally_name", null)
	desc = LANG("manual.zombie_rally_desc", null)
	return ..()

/datum/action/cooldown/zombie/rally/Activate(atom/target)
	if(!istype(owner, /mob/living/carbon/human))
		return FALSE
	var/mob/living/carbon/human/leader = owner
	for(var/mob/living/carbon/human/follower in range(ZOMBIE_RALLY_RANGE, leader))
		if(follower == leader || !zombie_is_mob(follower))
			continue
		var/datum/status_effect/zombie_instinct/instinct = follower.has_status_effect(/datum/status_effect/zombie_instinct)
		if(instinct)
			instinct.set_follow_leader(leader)
	to_chat(leader, span_notice(LANG("manual.zombie_rally_feedback", null)))
	StartCooldown()
	return TRUE

/// Releases every zombie that is currently following the caster.
/datum/action/cooldown/zombie/dismiss
	name = "Dismiss Followers"
	desc = "Release all zombies currently following you."
	button_icon = 'icons/mob/actions/actions_animal.dmi'
	button_icon_state = "message"
	check_flags = AB_CHECK_CONSCIOUS
	cooldown_time = 0

/datum/action/cooldown/zombie/dismiss/New(Target)
	name = LANG("manual.zombie_dismiss_name", null)
	desc = LANG("manual.zombie_dismiss_desc", null)
	return ..()

/datum/action/cooldown/zombie/dismiss/Activate(atom/target)
	if(!istype(owner, /mob/living/carbon/human))
		return FALSE
	var/mob/living/carbon/human/leader = owner
	for(var/mob/living/carbon/human/zombie in GLOB.human_list)
		if(zombie == leader || !zombie_is_mob(zombie))
			continue
		var/datum/status_effect/zombie_instinct/instinct = zombie.has_status_effect(/datum/status_effect/zombie_instinct)
		if(instinct && instinct.follow_leader?.resolve() == leader)
			instinct.follow_leader = null
	to_chat(leader, span_notice(LANG("manual.zombie_dismiss_feedback", null)))
	StartCooldown()
	return TRUE

/// Five-minute cooldown action that directs every zombie on the Z-level to the caster.
/datum/action/cooldown/zombie/horde
	name = "Summon the Horde"
	desc = "All zombies on your Z-level advance toward your position. Cooldown: 5 minutes."
	check_flags = AB_CHECK_CONSCIOUS
	cooldown_time = 5 MINUTES
	button_icon_state = "default"

/datum/action/cooldown/zombie/horde/New(Target)
	name = LANG("manual.zombie_horde_name", null)
	desc = LANG("manual.zombie_horde_desc", null)
	return ..()

/datum/action/cooldown/zombie/horde/Activate(atom/target)
	if(!istype(owner, /mob/living/carbon/human))
		return FALSE
	var/mob/living/carbon/human/caster = owner
	var/turf/destination = get_turf(caster)
	if(!destination)
		return FALSE
	for(var/mob/living/carbon/human/zombie in GLOB.human_list)
		if(zombie.z != caster.z || zombie.stat == DEAD || !zombie_is_mob(zombie))
			continue
		var/datum/status_effect/zombie_instinct/instinct = zombie.has_status_effect(/datum/status_effect/zombie_instinct)
		if(instinct)
			instinct.set_horde_destination(destination, ZOMBIE_HORDE_DURATION)
	to_chat(caster, span_notice(LANG("manual.zombie_horde_feedback", null)))
	StartCooldown()
	return TRUE

/// Click-to-target order that sends only the casters current followers to the chosen location.
/datum/action/cooldown/zombie/command_assault
	name = "Command Assault"
	desc = "Order the zombies following you to advance to a location you choose. Cooldown: 30 seconds."
	button_icon = 'icons/mob/actions/actions_animal.dmi'
	button_icon_state = "directive"
	check_flags = AB_CHECK_CONSCIOUS
	cooldown_time = 30 SECONDS
	click_to_activate = TRUE
	ranged_mousepointer = 'icons/effects/mouse_pointers/supplypod_target.dmi'

/datum/action/cooldown/zombie/command_assault/New(Target)
	name = LANG("manual.zombie_command_assault_name", null)
	desc = LANG("manual.zombie_command_assault_desc", null)
	return ..()

/datum/action/cooldown/zombie/command_assault/set_click_ability(mob/on_who)
	. = ..()
	if(. && on_who)
		on_who.balloon_alert(on_who, LANG("manual.zombie_command_assault_prompt", null))
	return .

/datum/action/cooldown/zombie/command_assault/Activate(atom/target)
	if(!istype(owner, /mob/living/carbon/human))
		return FALSE
	var/mob/living/carbon/human/caster = owner
	if(isnull(target))
		return FALSE
	var/turf/destination = get_turf(target)
	if(!destination || destination.z != caster.z)
		caster.balloon_alert(caster, LANG("manual.zombie_command_assault_invalid", null))
		return FALSE
	var/follower_count = 0
	for(var/mob/living/carbon/human/zombie in GLOB.human_list)
		if(zombie == caster || zombie.stat == DEAD || zombie.z != caster.z || !zombie_is_mob(zombie))
			continue
		var/datum/status_effect/zombie_instinct/instinct = zombie.has_status_effect(/datum/status_effect/zombie_instinct)
		if(!instinct || instinct.follow_leader?.resolve() != caster)
			continue
		instinct.set_horde_destination(destination, ZOMBIE_HORDE_DURATION, TRUE)
		follower_count++
	if(!follower_count)
		unset_click_ability(caster, refund_cooldown = TRUE)
		caster.balloon_alert(caster, LANG("manual.zombie_command_assault_no_followers", null))
		return FALSE
	to_chat(caster, span_notice(LANG("manual.zombie_command_assault_feedback", null)))
	StartCooldown()
	return TRUE

/// Gives a freshly risen stage-three casualty four seconds of baseline human speed.
/datum/status_effect/zombie_reanimation_haste
	id = "zombie_reanimation_haste"
	alert_type = null
	duration = 4 SECONDS
	tick_interval = STATUS_EFFECT_NO_TICK

/datum/status_effect/zombie_reanimation_haste/on_apply()
	. = ..()
	var/base_slowdown = owner.cached_multiplicative_slowdown
	if(base_slowdown > 0)
		owner.add_or_update_variable_movespeed_modifier(/datum/movespeed_modifier/zombie_reanimation_haste, multiplicative_slowdown = -base_slowdown)
	return .

/datum/status_effect/zombie_reanimation_haste/on_remove()
	owner.remove_movespeed_modifier(/datum/movespeed_modifier/zombie_reanimation_haste)
	return ..()

/datum/movespeed_modifier/zombie_reanimation_haste
	variable = TRUE

#undef ZOMBIE_RALLY_RANGE
#undef ZOMBIE_HORDE_DURATION
#undef ZOMBIE_HORDE_ARRIVAL_DISTANCE
#undef ZOMBIE_CROWD_SCAN_RADIUS
#undef ZOMBIE_TARGET_SCAN_RANGE
#undef ZOMBIE_TARGET_LOSS_DISTANCE
#undef ZOMBIE_TARGET_CLAIM_LIMIT
#undef ZOMBIE_ALERT_RANGE
#undef ZOMBIE_ALERT_LINGER
#undef ZOMBIE_WANDER_MIN_DISTANCE
#undef ZOMBIE_WANDER_MAX_DISTANCE
#undef ZOMBIE_WANDER_MIN_TIME
#undef ZOMBIE_WANDER_MAX_TIME
#undef ZOMBIE_ESCORT_SCAN_RADIUS
#undef ZOMBIE_ESCORT_DONE_RADIUS
#undef ZOMBIE_ESCORT_DEST_SCAN_DELAY
#undef ZOMBIE_TILE_OCCUPANCY_LIMIT
#undef ZOMBIE_FIRE_ROLL_MIN_HEALTH_FRACTION
#undef ZOMBIE_BREAK_MAX_DEFLECTION
#undef ZOMBIE_BREAK_MAX_EFFECTIVE_HP
#undef ZOMBIE_MECH_CLAW_DAMAGE
#undef ZOMBIE_MECH_PART_RIP_CHANCE
#undef ZOMBIE_MECH_PART_RIP_COOLDOWN
#undef ZOMBIE_MECH_EXTERNAL_RIP_HEALTH_FRACTION
#undef ZOMBIE_MECH_INTERNAL_RIP_HEALTH_FRACTION
#undef ZOMBIE_MECH_TARGET_PRIORITY_PENALTY
#undef ZOMBIE_MECH_RETALIATION_PRIORITY_BONUS
#undef ZOMBIE_COMMAND_ASSAULT_LINGER
