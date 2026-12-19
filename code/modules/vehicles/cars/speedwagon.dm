// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
/// Big 3x3 car only available to admins which can run people over
/obj/vehicle/sealed/car/speedwagon
	name = "BM Speedwagon"
	desc = "Push it to the limit, walk along the razor's edge."
	icon = 'icons/obj/toys/car.dmi'
	icon_state = "speedwagon"
	layer = LYING_MOB_LAYER
	max_occupants = 4
	pixel_y = -48
	pixel_x = -48
	enter_delay = 0 SECONDS
	escape_time = 0 SECONDS // Just get out dumbass
	vehicle_move_delay = 0
	///Determines whether we throw all things away when ramming them or just mobs, varedit only
	var/crash_all = FALSE
#ifdef DMRUN
	/// Per-victim cooldown timestamps (REF -> next world.time) for pixel-overlap roadkill checks.
	var/tmp/list/dmrun_roadkill_cd
#endif

#ifdef DMRUN
/obj/vehicle/sealed/car/speedwagon/Initialize(mapload)
	. = ..()
	RegisterSignal(src, COMSIG_DMRUN_PIXEL_STEP, PROC_REF(dmrun_check_roadkill))
#endif

/obj/vehicle/sealed/car/speedwagon/update_overlays()
	. = ..()
	var/mutable_appearance/cover_overlay = mutable_appearance(icon, "speedwagon_cover", ABOVE_MOB_LAYER, src, appearance_flags = KEEP_APART)
	cover_overlay = color_atom_overlay(cover_overlay)
	. += cover_overlay

/obj/vehicle/sealed/car/speedwagon/Bump(atom/bumped)
	. = ..()
	if(!bumped.density || occupant_amount() == 0)
		return

	if(crash_all)
		if(ismovable(bumped))
			var/atom/movable/flying_debris = bumped
#ifdef DMRUN
			if(dmrun_cell_movement_enabled())
				var/throw_ang = dmrun_speed_px > 0 ? dmrun_move_angle : ((dmrun_pixel_dist(src, bumped) > 0) ? dmrun_pixel_angle(src, bumped) : dir2angle(dir))
				dmrun_throw_along_vector(flying_debris, sin(throw_ang), cos(throw_ang), 4, 3)
			else
				flying_debris.throw_at(get_edge_target_turf(bumped, dir), 4, 3)
#else
			flying_debris.throw_at(get_edge_target_turf(bumped, dir), 4, 3)
#endif
		visible_message(span_danger(LANG("obj.fcbe80cfc0d61810", list(src, bumped))))
		playsound(src, 'sound/effects/bang.ogg', 50, TRUE)
	if(!ishuman(bumped))
		return
	var/mob/living/carbon/human/rammed = bumped
	rammed.Paralyze(100)
	rammed.adjust_stamina_loss(30)
	rammed.apply_damage(rand(20,35), BRUTE)
	if(!crash_all)
#ifdef DMRUN
		if(dmrun_cell_movement_enabled())
			var/ram_ang = dmrun_speed_px > 0 ? dmrun_move_angle : ((dmrun_pixel_dist(src, rammed) > 0) ? dmrun_pixel_angle(src, rammed) : dir2angle(dir))
			dmrun_throw_along_vector(rammed, sin(ram_ang), cos(ram_ang), 4, 3)
		else
			rammed.throw_at(get_edge_target_turf(bumped, dir), 4, 3)
#else
		rammed.throw_at(get_edge_target_turf(bumped, dir), 4, 3)
#endif
		visible_message(span_danger(LANG("obj.fcbe80cfc0d61810", list(src, rammed))))
		playsound(src, 'sound/effects/bang.ogg', 50, TRUE)

/obj/vehicle/sealed/car/speedwagon/Moved(atom/old_loc, movement_dir, forced, list/old_locs, momentum_change = TRUE)
	. = ..()
	if(occupant_amount() == 0)
		return
#ifdef DMRUN
	if(dmrun_cell_movement_enabled())
		dmrun_check_roadkill()
		return
#endif
	for(var/atom/future_statistic in range(2, src))
		if(future_statistic == src)
			continue
		if(!LAZYACCESS(occupants, future_statistic))
			Bump(future_statistic)

#ifdef DMRUN
/obj/vehicle/sealed/car/speedwagon/proc/dmrun_check_roadkill()
	SIGNAL_HANDLER
	if(!dmrun_cell_movement_enabled() || occupant_amount() == 0 || !isturf(loc))
		return
	var/list/car_box = dmrun_pixel_box(src)
	if(!car_box)
		return
	for(var/atom/future_statistic in range(2, src))
		if(future_statistic == src || QDELETED(future_statistic) || LAZYACCESS(occupants, future_statistic))
			continue
		if(!future_statistic.density && !ishuman(future_statistic))
			continue
		var/key = REF(future_statistic)
		if(LAZYACCESS(dmrun_roadkill_cd, key) > world.time)
			continue
		if(!dmrun_boxes_overlap(car_box, dmrun_body_box(future_statistic)))
			continue
		LAZYSET(dmrun_roadkill_cd, key, world.time + 1 SECONDS)
		Bump(future_statistic)
#endif
