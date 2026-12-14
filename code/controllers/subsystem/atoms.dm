// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
SUBSYSTEM_DEF(atoms)
	name = "Atoms"
	dependencies = list(
		/datum/controller/subsystem/processing/reagents,
		/datum/controller/subsystem/fluids,
		/datum/controller/subsystem/mapping,
		/datum/controller/subsystem/job,
	)
	ss_flags = SS_NO_FIRE

	/// A stack of list(source, desired initialized state)
	/// We read the source of init changes from the last entry, and assert that all changes will come with a reset
	var/list/initialized_state = list()
	var/base_initialized

	var/list/late_loaders = list()

	var/list/BadInitializeCalls = list()

	///initAtom() adds the atom its creating to this list iff InitializeAtoms() has been given a list to populate as an argument
	var/list/created_atoms

	/// Atoms that will be deleted once the subsystem is initialized
	var/list/queued_deletions = list()

	#ifdef DMRUN_BATCH_LATE_INIT
	// Only the initial world pass owns these. A template can yield inside CreateAtoms()
	// even with an empty initialized_state. Count the entire call, including its tail.
	var/dmrun_pending_passes = 0
	var/list/dmrun_boot_late
	var/list/dmrun_boot_deletions
	#endif

	var/init_start_time

	#ifdef PROFILE_MAPLOAD_INIT_ATOM
	var/list/mapload_init_times = list()
	#endif

	initialized = INITIALIZATION_INSSATOMS

/datum/controller/subsystem/atoms/Initialize()
	init_start_time = world.time
	setupGenetics() //to set the mutations' sequence

	initialized = INITIALIZATION_INNEW_MAPLOAD
	#ifdef DMRUN_BATCH_LATE_INIT
	InitializeAtoms(null, null, TRUE)
	#else
	InitializeAtoms()
	#endif
	initialized = INITIALIZATION_INNEW_REGULAR

	return SS_INIT_SUCCESS

#ifdef DMRUN_BATCH_LATE_INIT
/datum/controller/subsystem/atoms/proc/InitializeAtoms(list/atoms, list/atoms_to_return, dmrun_initial_pass = FALSE)
#else
/datum/controller/subsystem/atoms/proc/InitializeAtoms(list/atoms, list/atoms_to_return)
#endif
	if(initialized == INITIALIZATION_INSSATOMS)
		return

	#ifdef DMRUN_BATCH_LATE_INIT
	++dmrun_pending_passes
	#endif

	// Generate a unique mapload source for this run of InitializeAtoms
	var/static/uid = 0
	uid = WRAP_UID(uid + 1)
	var/source = "subsystem init [uid]"
	set_tracked_initalized(INITIALIZATION_INNEW_MAPLOAD, source)

	// This may look a bit odd, but if the actual atom creation runtimes for some reason, we absolutely need to set initialized BACK
	CreateAtoms(atoms, atoms_to_return, source)
	clear_tracked_initalize(source)
	SSicon_smooth.free_deferred(source)

	#ifdef DMRUN_BATCH_LATE_INIT
	// Do not split recovery, templates, or an interleaved creation pass. Keep
	// the original range and the original Cut, including callback additions.
	if(dmrun_initial_pass && isnull(atoms) && isnull(atoms_to_return) && isnull(created_atoms) && dmrun_pending_passes == 1 && !length(initialized_state) && initialized == INITIALIZATION_INNEW_MAPLOAD && Master && Master.init_stage_completed < INITSTAGE_MAX && !length(GLOB.clients) && late_loaders.len >= 256)
		dmrun_boot_late = late_loaders
		dmrun_boot_deletions = queued_deletions
		late_loaders = list()
		queued_deletions = list()
		var/original_count = dmrun_boot_late.len
		#ifdef DMRUN_TRACE_LATE_INIT
		var/calls = 0
		var/breaks = 0
		var/nested_waits = 0
		world.log << "DMRUN_BOOT_LATE_BEGIN count=[original_count] deletes=[dmrun_boot_deletions.len]"
		#endif
		for(var/index in 1 to original_count)
			var/atom/candidate = dmrun_boot_late[index]
			if(!QDELETED(candidate))
				#ifdef DMRUN_TRACE_LATE_INIT
				++calls
				#endif
				candidate.LateInitialize()

			// An asynchronous callback can start a template and suspend it.
			// Never run more boot callbacks inside its map-load context.
			if(dmrun_pending_passes > 1 || length(initialized_state))
				#ifdef DMRUN_TRACE_LATE_INIT
				++nested_waits
				#endif
				dmrun_wait_for_templates(INITIALIZATION_INNEW_MAPLOAD)
			if(index < original_count && !(index % 32) && (TICK_CHECK || world.tick_usage * world.tick_lag >= 7) && !length(GLOB.clients))
				// Work scheduled outside the pass would normally run after it
				// returned. It must not append to the private mapload queue.
				initialized = INITIALIZATION_INNEW_REGULAR
				#ifdef DMRUN_TRACE_LATE_INIT
				++breaks
				#endif
				stoplag()
				dmrun_wait_for_templates(INITIALIZATION_INNEW_REGULAR)
				initialized = INITIALIZATION_INNEW_MAPLOAD
		dmrun_wait_for_templates(INITIALIZATION_INNEW_MAPLOAD)
		late_loaders = dmrun_boot_late
		queued_deletions = dmrun_boot_deletions
		dmrun_boot_late = null
		dmrun_boot_deletions = null
		#ifdef DMRUN_TRACE_LATE_INIT
		world.log << "DMRUN_BOOT_LATE_END count=[original_count] calls=[calls] end=[late_loaders.len] deletes=[queued_deletions.len] yields=[breaks] waits=[nested_waits]"
		#endif
		testing("Late initialized [late_loaders.len] atoms")
		late_loaders.Cut()
	#endif

	if(late_loaders.len)
		for(var/I in 1 to late_loaders.len)
			var/atom/A = late_loaders[I]
			//I hate that we need this
			if(QDELETED(A))
				continue
			A.LateInitialize()
		testing("Late initialized [late_loaders.len] atoms")
		late_loaders.Cut()

	if (created_atoms)
		atoms_to_return += created_atoms
		created_atoms = null

	for (var/queued_deletion in queued_deletions)
		qdel(queued_deletion)

	testing("[queued_deletions.len] atoms were queued for deletion.")
	queued_deletions.Cut()

	#ifdef PROFILE_MAPLOAD_INIT_ATOM
	rustg_file_write(json_encode(mapload_init_times), "[GLOB.log_directory]/init_times.json")
	#endif

	#ifdef DMRUN_BATCH_LATE_INIT
	--dmrun_pending_passes
	#endif

#ifdef DMRUN_BATCH_LATE_INIT
/// A failed nested pass must not let the world appear ready or replay any
/// callback. Sleep while waiting for the owning pass. External startup
/// supervision can reject the still-unready candidate on its usual timeout.
/datum/controller/subsystem/atoms/proc/dmrun_wait_for_templates(expected_state)
	var/waits = 0
	while(dmrun_pending_passes != 1 || length(initialized_state) || initialized != expected_state || !isnull(created_atoms) || late_loaders.len || queued_deletions.len)
		if(++waits == 20)
			world.log << "DMRUN_BOOT_LATE_WAIT passes=[dmrun_pending_passes] contexts=[length(initialized_state)] late=[late_loaders.len] deletes=[queued_deletions.len]"
		stoplag()
#endif

/// Actually creates the list of atoms. Exists solely so a runtime in the creation logic doesn't cause initialized to totally break
/datum/controller/subsystem/atoms/proc/CreateAtoms(list/atoms, list/atoms_to_return = null, mapload_source = null)
	if (atoms_to_return)
		LAZYINITLIST(created_atoms)

	#ifdef TESTING
	var/count
	#endif

	var/list/mapload_arg = list(TRUE)

	if(atoms)
		#ifdef TESTING
		count = atoms.len
		#endif

		for(var/I in 1 to atoms.len)
			var/atom/A = atoms[I]
			if(!(A.flags_1 & INITIALIZED_1))
				// Unrolled CHECK_TICK setup to let us enable/disable mapload based off source
				if(TICK_CHECK)
					clear_tracked_initalize(mapload_source)
					stoplag()
					if(mapload_source)
						set_tracked_initalized(INITIALIZATION_INNEW_MAPLOAD, mapload_source)
				PROFILE_INIT_ATOM_BEGIN()
				InitAtom(A, TRUE, mapload_arg)
				PROFILE_INIT_ATOM_END(A)
	else
		#ifdef TESTING
		count = 0
		#endif

		for(var/atom/A as anything in world)
			if(!(A.flags_1 & INITIALIZED_1))
				PROFILE_INIT_ATOM_BEGIN()
				InitAtom(A, FALSE, mapload_arg)
				PROFILE_INIT_ATOM_END(A)
				#ifdef TESTING
				++count
				#endif
				if(TICK_CHECK)
					clear_tracked_initalize(mapload_source)
					stoplag()
					if(mapload_source)
						set_tracked_initalized(INITIALIZATION_INNEW_MAPLOAD, mapload_source)

	testing("Initialized [count] atoms")

/datum/controller/subsystem/atoms/proc/map_loader_begin(source)
	set_tracked_initalized(INITIALIZATION_INSSATOMS, source)

/datum/controller/subsystem/atoms/proc/map_loader_stop(source)
	clear_tracked_initalize(source)

/// Returns the source currently modifying SSatom's init behavior
/datum/controller/subsystem/atoms/proc/get_initialized_source()
	var/state_length = length(initialized_state)
	if(!state_length)
		return null
	return initialized_state[state_length][1]

/// Use this to set initialized to prevent error states where the old initialized is overridden, and we end up losing all context
/// Accepts a state and a source, the most recent state is used, sources exist to prevent overriding old values accidentally
/datum/controller/subsystem/atoms/proc/set_tracked_initalized(state, source)
	if(!length(initialized_state))
		base_initialized = initialized
	initialized_state += list(list(source, state))
	initialized = state

/datum/controller/subsystem/atoms/proc/clear_tracked_initalize(source)
	if(!length(initialized_state))
		return
	for(var/i in length(initialized_state) to 1 step -1)
		if(initialized_state[i][1] == source)
			initialized_state.Cut(i, i+1)
			break

	if(!length(initialized_state))
		initialized = base_initialized
		base_initialized = INITIALIZATION_INNEW_REGULAR
		return

	initialized = initialized_state[length(initialized_state)][2]

/// Returns TRUE if anything is currently being initialized
/datum/controller/subsystem/atoms/proc/initializing_something()
	return length(initialized_state) > 1

/datum/controller/subsystem/atoms/Recover()
	initialized = SSatoms.initialized
	if(initialized == INITIALIZATION_INNEW_MAPLOAD)
		InitializeAtoms()
	initialized_state = SSatoms.initialized_state
	BadInitializeCalls = SSatoms.BadInitializeCalls

/datum/controller/subsystem/atoms/proc/setupGenetics()
	var/list/mutations = subtypesof(/datum/mutation)
	shuffle_inplace(mutations)
	for(var/i in 1 to LAZYLEN(mutations))
		var/path = mutations[i] //byond gets pissy when we do it in one line
		var/datum/mutation/B = new path ()
		B.alias = "Mutation [i]"
		GLOB.all_mutations[B.type] = B
		GLOB.full_sequences[B.type] = generate_gene_sequence(B.blocks)
		GLOB.alias_mutations[B.alias] = B.type
		if(B.locked)
			continue
		if(B.quality == POSITIVE)
			GLOB.good_mutations |= B
		else if(B.quality == NEGATIVE)
			GLOB.bad_mutations |= B
		else if(B.quality == MINOR_NEGATIVE)
			GLOB.not_good_mutations |= B
		CHECK_TICK

/datum/controller/subsystem/atoms/proc/InitLog()
	. = ""
	for(var/path in BadInitializeCalls)
		. += LANG("datum.ffc8cf7d9d9fb91e", list(path))
		var/fails = BadInitializeCalls[path]
		if(fails & BAD_INIT_DIDNT_INIT)
			. += LANG("datum.da73789a77ead2ec", null)
		if(fails & BAD_INIT_NO_HINT)
			. += LANG("datum.6db7867c09cfdb0e", null)
		if(fails & BAD_INIT_QDEL_BEFORE)
			. += LANG("datum.5ac3b22438c73eb1", null)
		if(fails & BAD_INIT_SLEPT)
			. += LANG("datum.6d5eb86ca468e587", null)

/// Prepares an atom to be deleted once the atoms SS is initialized.
/datum/controller/subsystem/atoms/proc/prepare_deletion(atom/target)
	if (initialized == INITIALIZATION_INNEW_REGULAR)
		// Atoms SS has already completed, just kill it now.
		qdel(target)
	else
		#ifdef DMRUN_BATCH_LATE_INIT
		if(dmrun_boot_deletions && dmrun_pending_passes == 1 && !length(initialized_state))
			dmrun_boot_deletions += WEAKREF(target)
			return
		#endif
		queued_deletions += WEAKREF(target)

/datum/controller/subsystem/atoms/Shutdown()
	var/initlog = InitLog()
	if(initlog)
		text2file(initlog, "[GLOB.log_directory]/initialize.log")
