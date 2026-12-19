/proc/empulse(turf/epicenter, heavy_range, light_range, emp_source)
	if(!epicenter)
		return

#ifdef DMRUN
	var/atom/origin_atom = epicenter
#endif
	if(!isturf(epicenter))
		epicenter = get_turf(epicenter.loc)

	if(emp_source)
		message_admins("EMP with size ([heavy_range], [light_range]) in [ADMIN_VERBOSEJMP(epicenter)], caused by [emp_source] ")
		log_game("EMP with size ([heavy_range], [light_range]) in [ADMIN_VERBOSEJMP(epicenter)], caused by [emp_source] ")

	if(heavy_range > 1)
		new /obj/effect/temp_visual/emp/pulse(epicenter)

	if(heavy_range > light_range)
		light_range = heavy_range

#ifdef DMRUN
	var/pixel_mode = dmrun_cell_movement_enabled()
#endif
	for(var/A in spiral_range(light_range, epicenter))
		var/atom/T = A
#ifdef DMRUN
		if(pixel_mode)
			var/px_dist = dmrun_pixel_dist_tiles(origin_atom, T)
			if(px_dist < heavy_range - 0.15)
				T.emp_act(EMP_HEAVY)
			else if(px_dist <= heavy_range + 0.15)
				if(prob(50))
					T.emp_act(EMP_HEAVY)
				else
					T.emp_act(EMP_LIGHT)
			else if(px_dist <= light_range + 0.15)
				T.emp_act(EMP_LIGHT)
			continue
#endif
		var/distance = get_dist(epicenter, T)
		if(distance < 0)
			distance = 0
		if(distance < heavy_range)
			T.emp_act(EMP_HEAVY)
		else if(distance == heavy_range)
			if(prob(50))
				T.emp_act(EMP_HEAVY)
			else
				T.emp_act(EMP_LIGHT)
		else if(distance <= light_range)
			T.emp_act(EMP_LIGHT)
	return 1
