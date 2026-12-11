/obj/modular_map_root
	invisibility = INVISIBILITY_ABSTRACT
	icon = 'icons/obj/devices/tracker.dmi'
	icon_state = "pinonclose"

	resistance_flags = INDESTRUCTIBLE | LAVA_PROOF | FIRE_PROOF | UNACIDABLE | ACID_PROOF
	anchored = TRUE

	/// Points to a .toml file storing configuration data about the modules associated with this root
	var/config_file = null
	/// Key used to look up the appropriate map paths in the associated .toml file
	var/key = null
	/// Reservation that owned this root's turf at initialization, if any. // ZH EDIT
	var/datum/turf_reservation/owning_reservation

INITIALIZE_IMMEDIATE(/obj/modular_map_root)

/obj/modular_map_root/Initialize(mapload)
	. = ..()
	// ZH EDIT START - Track owning reservation and bail early on unconfigured roots
	if(!config_file || !key)
		return INITIALIZE_HINT_QDEL

	var/turf/init_turf = get_turf(src)
	if(!istype(init_turf))
		return INITIALIZE_HINT_QDEL

	owning_reservation = SSmapping ? SSmapping.used_turfs[init_turf] : null
	if(owning_reservation)
		LAZYADD(owning_reservation.pending_modular_roots, src)
	// ZH EDIT END
	INVOKE_ASYNC(src, PROC_REF(load_map))

// ZH EDIT START - Unregister from owning reservation and guard async map loading
/obj/modular_map_root/Destroy(force)
	if(owning_reservation)
		LAZYREMOVE(owning_reservation.pending_modular_roots, src)
		owning_reservation = null
	return ..()

/// Returns TRUE if src is still valid and allowed to place a module onto spawn_area.
/obj/modular_map_root/proc/can_load_into_turf(turf/spawn_area)
	if(QDELETED(src) || !istype(spawn_area))
		return FALSE
	if(spawn_area.turf_flags & UNUSED_RESERVATION_TURF)
		return FALSE
	if(owning_reservation)
		if(QDELETED(owning_reservation) || SSmapping.used_turfs[spawn_area] != owning_reservation)
			return FALSE
	else if((spawn_area.turf_flags & RESERVATION_TURF) && !SSmapping.used_turfs[spawn_area])
		return FALSE
	return TRUE

/obj/modular_map_root/proc/should_wait_for_load()
	return Master.map_loading || owning_reservation?.initializing_template
// ZH EDIT END

/// Randonly selects a map file from the TOML config specified in config_file, loads it, then deletes itself.
/obj/modular_map_root/proc/load_map()
	// ZH EDIT START - Wrap body so any runtime still deletes src and unblocks waiters
	_load_map_impl()
	if(!QDELETED(src))
		qdel(src, force = TRUE)

/obj/modular_map_root/proc/_load_map_impl()
	PRIVATE_PROC(TRUE)
	var/turf/spawn_area = get_turf(src)
	if(!config_file || !key || !can_load_into_turf(spawn_area))
		return

	while(should_wait_for_load())
		stoplag()
		if(!can_load_into_turf(spawn_area))
			return

	var/config = rustg_read_toml_file(config_file)
	var/list/rooms = islist(config) ? config["rooms"] : null
	var/list/room_entry = islist(rooms) ? rooms[key] : null
	var/list/modules = islist(room_entry) ? room_entry["modules"] : null
	if(!islist(config) || !config["directory"] || !length(modules))
		stack_trace("[type] at [AREACOORD(spawn_area)] has invalid modular map config '[config_file]' / key '[key]'")
		return

	var/mapfile = config["directory"] + pick(modules)
	if(!fexists(mapfile))
		stack_trace("[type] at [AREACOORD(spawn_area)] could not find modular map file '[mapfile]'")
		return

	var/datum/map_template/map_module/map = new()
	map.mappath = mapfile
	map.preload_size(mapfile, cache = TRUE)
	if(!map.cached_map)
		return

	// parsed_map/New() can CHECK_TICK; re-verify map_loading and turf ownership before entering map.load()
	while(should_wait_for_load())
		stoplag()
		if(!can_load_into_turf(spawn_area))
			return

	if(!can_load_into_turf(spawn_area))
		return

	map.load(spawn_area, FALSE, mapfile)
	// ZH EDIT END

/datum/map_template/map_module
	name = "Base Map Module Template"

	var/x_offset = 0
	var/y_offset = 0

/datum/map_template/map_module/load(turf/T, centered = FALSE, mapfile = null)

	if(!mapfile)
		return

	mappath = mapfile

	if(!cached_map) // ZH EDIT - Reuse preloaded parsed_map to avoid double parse & yield before StartLoadingMap
		preload_size(mappath, cache = TRUE)

	T = locate(T.x - x_offset, T.y - y_offset, T.z)
	. = ..()

/datum/map_template/map_module/preload_size(path, cache)
	. = ..(path, TRUE) // Done this way because we still want to know if someone actualy wanted to cache the map
	if(!cached_map)
		return

	var/list/offset = discover_offset(/obj/modular_map_connector)
	if(offset) // ZH EDIT - Guard null offset defensively
		x_offset = offset[1] - 1
		y_offset = offset[2] - 1

	if(!cache)
		cached_map = null

/obj/modular_map_connector
	invisibility = INVISIBILITY_ABSTRACT
	icon = 'icons/obj/devices/tracker.dmi'
	icon_state = "pinonclose"

	resistance_flags = INDESTRUCTIBLE | LAVA_PROOF | FIRE_PROOF | UNACIDABLE | ACID_PROOF
	anchored = TRUE
