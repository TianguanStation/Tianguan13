SUBSYSTEM_DEF(assets)
	name = "Assets"
	dependencies = list(
		/datum/controller/subsystem/atoms,
		/datum/controller/subsystem/persistent_paintings,
		/datum/controller/subsystem/greyscale_previews,
	)
	ss_flags = SS_NO_FIRE
	var/list/datum/asset_cache_item/cache = list()
	var/list/preload = list()
	var/datum/asset_transport/transport = new()

/datum/controller/subsystem/assets/OnConfigLoad()
	var/newtransporttype = /datum/asset_transport
	switch (CONFIG_GET(string/asset_transport))
		if ("webroot")
			newtransporttype = /datum/asset_transport/webroot

	if (newtransporttype == transport.type)
		return

	var/datum/asset_transport/newtransport = new newtransporttype ()
	if (newtransport.validate_config())
		transport = newtransport
	transport.Load()

/datum/controller/subsystem/assets/Initialize()
	for(var/datum/asset/asset_type as anything in valid_subtypesof(/datum/asset))
		#ifdef DMRUN_BATCH_ASSETS
		// Only between complete registrations in the initial MC pass.
		// Do not suspend a partially published asset or its children.
		if((TICK_CHECK || world.tick_usage * world.tick_lag >= 7) && Master.current_initializing_subsystem == src && !initialized && Master.init_stage_completed < SSasset_loading.init_stage && !length(GLOB.clients))
			stoplag()
		#endif
		#ifdef DMRUN_BATCH_LOADOUT
		if(asset_type == /datum/asset/json/preferences && !GLOB.asset_datums[asset_type] && !initialized && Master.current_initializing_subsystem == src && Master.init_stage_completed < SSasset_loading.init_stage && !length(GLOB.clients))
			dmrun_stage_preferences()
		#endif
		load_asset_datum(asset_type)

	transport.Initialize(cache)

	return SS_INIT_SUCCESS

/datum/controller/subsystem/assets/Recover()
	cache = SSassets.cache
	preload = SSassets.preload

#ifdef DMRUN_BATCH_LOADOUT
/datum/controller/subsystem/assets
	/// Temporary private input to the very first preferences generation.
	var/list/dmrun_prefix
	var/list/dmrun_rows

/datum/controller/subsystem/assets/proc/dmrun_stage_preferences()
	// Stage only through loadout, in normal middleware order. No asset is
	// published and no temporary JSON file touched while this can suspend.
	var/list/prefix = list()
	dmrun_prefix = prefix
	dmrun_rows = list()
	for(var/middleware_type in subtypesof(/datum/preference_middleware))
		var/datum/preference_middleware/middleware = new middleware_type
		var/data = middleware.get_constant_data()
		if(dmrun_prefix != prefix)
			// A synchronous reader finished the registration during stoplag.
			qdel(middleware)
			return
		prefix[middleware_type] = list(middleware.key, data)
		qdel(middleware)
		if(middleware_type == /datum/preference_middleware/loadout)
			break
	dmrun_rows = null
#endif
