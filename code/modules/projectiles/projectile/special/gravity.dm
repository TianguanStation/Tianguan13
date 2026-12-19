/obj/projectile/gravityrepulse
	name = "repulsion bolt"
	icon = 'icons/effects/effects.dmi'
	icon_state = "chronofield"
	hitsound = 'sound/items/weapons/wave.ogg'
	damage = 0
	damage_type = BRUTE
	color = COLOR_BLUE_LIGHT
	var/turf/T
	var/power = 4
	var/list/thrown_items = list()

/obj/projectile/gravityrepulse/Initialize(mapload)
	. = ..()
	var/obj/item/ammo_casing/energy/gravity/repulse/C = loc
	if(istype(C)) //Hard-coded maximum power so servers can't be crashed by trying to throw the entire Z level's items
		power = min(C.gun?.power, 15)

/obj/projectile/gravityrepulse/on_hit(atom/target, blocked = 0, pierce_hit)
	. = ..()
	T = get_turf(src)
#ifdef DMRUN
	var/pixel_mode = dmrun_cell_movement_enabled()
#endif
	for(var/atom/movable/A in range(T, power))
		if(A == src || (firer && A == src.firer) || A.anchored || thrown_items[A])
			continue
#ifdef DMRUN
		if(pixel_mode && dmrun_pixel_dist_tiles(src, A) > power + 0.25)
			continue
#endif
		if(ismob(A)) //because (ismob(A) && A:mob_negates_gravity()) is a recipe for bugs.
			var/mob/M = A
			if(M.mob_negates_gravity())
				continue
#ifdef DMRUN
		if(pixel_mode)
			var/vx = dmrun_pixel_dx(src, A)
			var/vy = dmrun_pixel_dy(src, A)
			if(!vx && !vy)
				var/rand_ang = rand(0, 359)
				vx = sin(rand_ang)
				vy = cos(rand_ang)
			dmrun_throw_along_vector(A, vx, vy, power + 1, 1, force = MOVE_FORCE_EXTREMELY_STRONG)
		else
			var/throwtarget = get_edge_target_turf(src, get_dir(src, get_step_away(A, src)))
			A.safe_throw_at(throwtarget, power + 1, 1, force = MOVE_FORCE_EXTREMELY_STRONG)
#else
		var/throwtarget = get_edge_target_turf(src, get_dir(src, get_step_away(A, src)))
		A.safe_throw_at(throwtarget,power+1,1, force = MOVE_FORCE_EXTREMELY_STRONG)
#endif
		thrown_items[A] = A
	for(var/turf/F in RANGE_TURFS(power, T))
		new /obj/effect/temp_visual/gravpush(F)

/obj/projectile/gravityattract
	name = "attraction bolt"
	icon = 'icons/effects/effects.dmi'
	icon_state = "chronofield"
	hitsound = 'sound/items/weapons/wave.ogg'
	damage = 0
	damage_type = BRUTE
	color = "#FF6600"
	var/turf/T
	var/power = 4
	var/list/thrown_items = list()

/obj/projectile/gravityattract/Initialize(mapload)
	. = ..()
	var/obj/item/ammo_casing/energy/gravity/attract/C = loc
	if(istype(C)) //Hard-coded maximum power so servers can't be crashed by trying to throw the entire Z level's items
		power = min(C.gun?.power, 15)

/obj/projectile/gravityattract/on_hit(atom/target, blocked = 0, pierce_hit)
	. = ..()
	T = get_turf(src)
#ifdef DMRUN
	var/pixel_mode = dmrun_cell_movement_enabled()
#endif
	for(var/atom/movable/A in range(T, power))
		if(A == src || (firer && A == src.firer) || A.anchored || thrown_items[A])
			continue
#ifdef DMRUN
		if(pixel_mode && dmrun_pixel_dist_tiles(src, A) > power + 0.25)
			continue
#endif
		if(ismob(A))
			var/mob/M = A
			if(M.mob_negates_gravity())
				continue
#ifdef DMRUN
		if(pixel_mode)
			var/vx = dmrun_pixel_dx(A, src)
			var/vy = dmrun_pixel_dy(A, src)
			var/dist_tiles = dmrun_pixel_dist_tiles(A, src)
			if(vx || vy)
				dmrun_throw_along_vector(A, vx, vy, min(power + 1, max(round(dist_tiles, 1), 1)), 1, force = MOVE_FORCE_EXTREMELY_STRONG)
		else
			A.safe_throw_at(T, power+1, 1, force = MOVE_FORCE_EXTREMELY_STRONG)
#else
		A.safe_throw_at(T, power+1, 1, force = MOVE_FORCE_EXTREMELY_STRONG)
#endif
		thrown_items[A] = A
	for(var/turf/F in RANGE_TURFS(power, T))
		new /obj/effect/temp_visual/gravpush(F)

/obj/projectile/gravitychaos
	name = "gravitational blast"
	icon = 'icons/effects/effects.dmi'
	icon_state = "chronofield"
	hitsound = 'sound/items/weapons/wave.ogg'
	damage = 0
	damage_type = BRUTE
	color = COLOR_FULL_TONER_BLACK
	var/turf/T
	var/power = 4
	var/list/thrown_items = list()

/obj/projectile/gravitychaos/Initialize(mapload)
	. = ..()
	var/obj/item/ammo_casing/energy/gravity/chaos/C = loc
	if(istype(C)) //Hard-coded maximum power so servers can't be crashed by trying to throw the entire Z level's items
		power = min(C.gun?.power, 15)

/obj/projectile/gravitychaos/on_hit(atom/target, blocked = 0, pierce_hit)
	. = ..()
	T = get_turf(src)
#ifdef DMRUN
	var/pixel_mode = dmrun_cell_movement_enabled()
#endif
	for(var/atom/movable/A in range(T, power))
		if(A == src || (firer && A == src.firer) || A.anchored || thrown_items[A])
			continue
#ifdef DMRUN
		if(pixel_mode && dmrun_pixel_dist_tiles(src, A) > power + 0.25)
			continue
#endif
		if(ismob(A))
			var/mob/M = A
			if(M.mob_negates_gravity())
				continue
#ifdef DMRUN
		if(pixel_mode)
			var/rand_ang = rand() * 360
			dmrun_throw_along_vector(A, sin(rand_ang), cos(rand_ang), power + 1, 1, force = MOVE_FORCE_EXTREMELY_STRONG)
		else
			A.safe_throw_at(get_edge_target_turf(A, pick(GLOB.cardinals)), power+1, 1, force = MOVE_FORCE_EXTREMELY_STRONG)
#else
		A.safe_throw_at(get_edge_target_turf(A, pick(GLOB.cardinals)), power+1, 1, force = MOVE_FORCE_EXTREMELY_STRONG)
#endif
		thrown_items[A] = A
	for(var/turf/Z as anything in RANGE_TURFS(power,T))
		new /obj/effect/temp_visual/gravpush(Z)
