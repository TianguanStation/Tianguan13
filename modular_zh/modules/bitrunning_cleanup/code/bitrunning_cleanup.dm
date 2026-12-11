/obj/machinery/quantum_server
	/// The reservation allocated for this run, owned by this server.
	var/datum/turf_reservation/domain_reservation
	/// Goal turfs with active server signals for the current run.
	var/list/turf/domain_goal_turfs

/obj/machinery/quantum_server/proc/is_in_domain_reservation(atom/target)
	if(QDELETED(domain_reservation))
		return FALSE
	var/turf/target_turf = get_turf(target)
	if(!target_turf)
		return FALSE
	return SSmapping.used_turfs[target_turf] == domain_reservation

/obj/machinery/quantum_server/proc/register_domain_goal_turf(turf/tile)
	if(!tile)
		return
	LAZYOR(domain_goal_turfs, tile)
	RegisterSignal(tile, COMSIG_ATOM_ENTERED, PROC_REF(on_goal_turf_entered), override = TRUE)
	RegisterSignal(tile, COMSIG_ATOM_EXAMINE, PROC_REF(on_goal_turf_examined), override = TRUE)

/obj/machinery/quantum_server/proc/release_domain_reservation()
	if(length(domain_goal_turfs))
		for(var/turf/tile as anything in domain_goal_turfs)
			UnregisterSignal(tile, list(COMSIG_ATOM_ENTERED, COMSIG_ATOM_EXAMINE))
		domain_goal_turfs = null
	if(domain_reservation)
		for(var/obj/effect/landmark/bitrunning/landmark in GLOB.landmarks_list)
			var/turf/landmark_turf = get_turf(landmark)
			if(landmark_turf && SSmapping.used_turfs[landmark_turf] == domain_reservation)
				qdel(landmark)
	if(generated_domain)
		UnregisterSignal(generated_domain, COMSIG_LAZY_TEMPLATE_LOADED)
		generated_domain.reservations -= domain_reservation
	QDEL_NULL(domain_reservation)
