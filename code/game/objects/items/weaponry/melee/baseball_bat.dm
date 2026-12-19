// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
/obj/item/melee/baseball_bat
	name = "baseball bat"
	desc = "There ain't a skull in the league that can withstand a swatter."
	icon = 'icons/obj/weapons/bat.dmi'
	icon_state = "baseball_bat"
	worn_icon_state="bostaff0"
	inhand_icon_state = "baseball_bat"
	icon_angle = -45
	lefthand_file = 'icons/mob/inhands/weapons/melee_lefthand.dmi'
	righthand_file = 'icons/mob/inhands/weapons/melee_righthand.dmi'
	force = 13
	wound_bonus = -10
	throwforce = 13
	demolition_mod = 1.25
	attack_verb_continuous = list("beats", "smacks")
	attack_verb_simple = list("beat", "smack")
	custom_materials = list(/datum/material/wood = SHEET_MATERIAL_AMOUNT * 3.5)
	resistance_flags = FLAMMABLE
	w_class = WEIGHT_CLASS_HUGE
	slot_flags = ITEM_SLOT_BACK
	/// Are we able to do a homerun?
	var/homerun_able = FALSE
	/// Are we ready to do a homerun?
	var/homerun_ready = FALSE
	/// Can we launch mobs thrown at us away?
	var/mob_thrower = FALSE
	/// List of all thrown datums we sent.
	var/list/thrown_datums = list()

/obj/item/melee/baseball_bat/Initialize(mapload)
	. = ..()
	AddElement(/datum/element/kneecapping)
	// No subtypes
	if(type != /obj/item/melee/baseball_bat)
		return
	if(prob(check_holidays(APRIL_FOOLS) ? 50 : 1))
		make_silly()

/obj/item/melee/baseball_bat/attack_self(mob/user)
	if(!homerun_able)
		return ..()
	if(homerun_ready)
		to_chat(user, span_warning(LANG("obj.6b3ffa994cc6c8e3", null)))
		return ..()
	to_chat(user, span_warning(LANG("obj.bf363863ac8986d7", null)))
	playsound(get_turf(src), 'sound/effects/magic/lightning_chargeup.ogg', 65, TRUE)
	if(do_after(user, 9 SECONDS, target = src))
		to_chat(user, span_userdanger(LANG("obj.a699768239ffa9ab", null)))
		homerun_ready = TRUE
	return ..()

/obj/item/melee/baseball_bat/attack(mob/living/target, mob/living/user)
	// we obtain the relative direction from the bat itself to the target
#ifdef DMRUN
	var/pixel_mode = dmrun_cell_movement_enabled()
	var/kb_dx = pixel_mode ? dmrun_pixel_dx(user || src, target) : 0
	var/kb_dy = pixel_mode ? dmrun_pixel_dy(user || src, target) : 0
	if(pixel_mode && !kb_dx && !kb_dy)
		var/kb_ang = dir2angle(user ? user.dir : dir)
		kb_dx = sin(kb_ang)
		kb_dy = cos(kb_ang)
	var/relative_direction = pixel_mode ? (dmrun_pixel_cardinal_dir(user || src, target) || get_cardinal_dir(src, target)) : get_cardinal_dir(src, target)
#else
	var/relative_direction = get_cardinal_dir(src, target)
#endif
	var/atom/throw_target = get_edge_target_turf(target, relative_direction)
	. = ..()
	if(HAS_TRAIT(user, TRAIT_PACIFISM))
		return
	if(homerun_ready)
		user.visible_message(span_userdanger(LANG("obj.44b428d0ff236379", null)))
		if(!QDELETED(target))
#ifdef DMRUN
			if(pixel_mode)
				dmrun_throw_along_vector(target, kb_dx, kb_dy, rand(8, 10), 14, user)
			else
				target.throw_at(throw_target, rand(8,10), 14, user)
#else
			target.throw_at(throw_target, rand(8,10), 14, user)
#endif
		SSexplosions.medturf += throw_target
		playsound(get_turf(src), 'sound/items/weapons/homerun.ogg', 100, TRUE)
		homerun_ready = FALSE
		return
	else if(!QDELETED(target) && !target.anchored)
		var/whack_speed = (prob(60) ? 1 : 4)
#ifdef DMRUN
		if(pixel_mode)
			dmrun_throw_along_vector(target, kb_dx, kb_dy, rand(1, 2), whack_speed, user, gentle = TRUE)
		else
			target.throw_at(throw_target, rand(1, 2), whack_speed, user, gentle = TRUE) // sorry friends, 7 speed batting caused wounds to absolutely delete whoever you knocked your target into (and said target)
#else
		target.throw_at(throw_target, rand(1, 2), whack_speed, user, gentle = TRUE) // sorry friends, 7 speed batting caused wounds to absolutely delete whoever you knocked your target into (and said target)
#endif

/obj/item/melee/baseball_bat/Destroy(force)
	for(var/target in thrown_datums)
		var/datum/thrownthing/throw_datum = thrown_datums[target]
		throw_datum.callback.Invoke()
	thrown_datums.Cut()
	return ..()

/obj/item/melee/baseball_bat/pre_attack(atom/movable/target, mob/living/user, list/modifiers, list/attack_modifiers)
	var/turf/target_turf = get_turf(target)
	if(!target_turf)
		return ..()
	for(var/atom/movable/atom as anything in target_turf)
		if(!try_launch(atom, user, target))
			continue
		return TRUE
#ifdef DMRUN
	if(dmrun_cell_movement_enabled())
		var/atom/movable/best_thrown = null
		var/best_dist = INFINITY
		for(var/atom/movable/flying as anything in SSthrowing.processing)
			if(QDELETED(flying) || flying == user || flying.z != user.z || !flying.throwing)
				continue
			if(ismob(flying) && !mob_thrower)
				continue
			var/d = dmrun_pixel_dist(user, flying)
			if(d <= DMRUN_MELEE_REACH_PX && d < best_dist)
				best_dist = d
				best_thrown = flying
		if(best_thrown && try_launch(best_thrown, user, target))
			return TRUE
#endif
	return ..()

/obj/item/melee/baseball_bat/proc/try_launch(atom/movable/target, mob/living/user, atom/aim_target = null)
	if(!target.throwing || (ismob(target) && !mob_thrower))
		return FALSE
	var/datum/thrownthing/throw_datum = target.throwing
	var/datum_throw_speed = throw_datum.speed
	var/angle = 0
	var/target_to_user = get_dir(target, user)
	if(target.dir & turn(target_to_user, 90))
		angle = 270
	if(target.dir & turn(target_to_user, 270))
		angle = 90
	if(target.dir & REVERSE_DIR(target_to_user))
		angle = 180
	if(target.dir & target_to_user)
		angle = 360
	var/turf/return_to_sender = get_ranged_target_turf_direct(user, throw_datum.starting_turf, max(3, round(target.throw_range * 1.5, 1)), offset = angle + (rand(-1, 1) * 10))
#ifdef DMRUN
	var/bat_angle = null
	if(dmrun_cell_movement_enabled())
		if(aim_target && aim_target != target && aim_target != user && (dmrun_pixel_dx(user, aim_target) || dmrun_pixel_dy(user, aim_target)))
			bat_angle = dmrun_pixel_angle(user, aim_target)
		else if(throw_datum.dmrun_pixel_active && (throw_datum.dmrun_vx || throw_datum.dmrun_vy))
			bat_angle = SIMPLIFY_DEGREES(delta_to_angle(-throw_datum.dmrun_vx, -throw_datum.dmrun_vy) + rand(-10, 10))
		else if(throw_datum.starting_turf)
			bat_angle = SIMPLIFY_DEGREES(dmrun_pixel_angle(user, throw_datum.starting_turf) + rand(-10, 10))
#endif
	throw_datum.finalize(hit = FALSE)
	target.mouse_opacity = MOUSE_OPACITY_TRANSPARENT //dont mess with our ball
	target.color = list(1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,3) //make them super light
	animate(target, 0.5 SECONDS, color = null, flags = ANIMATION_PARALLEL)
	user.color = list(1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,3)
	animate(user, 0.5 SECONDS, color = null, flags = ANIMATION_PARALLEL)
	playsound(src, 'sound/items/baseballhit.ogg', 100, TRUE)
	user.do_attack_animation(target, used_item = src)
	ADD_TRAIT(user, TRAIT_IMMOBILIZED, type)
#ifdef DMRUN
	addtimer(CALLBACK(src, PROC_REF(launch_back), target, user, return_to_sender, datum_throw_speed, bat_angle), 0.5 SECONDS)
#else
	addtimer(CALLBACK(src, PROC_REF(launch_back), target, user, return_to_sender, datum_throw_speed), 0.5 SECONDS)
#endif
	return TRUE

/obj/item/melee/baseball_bat/proc/launch_back(atom/movable/target, mob/living/user, turf/target_turf, datum_throw_speed, launch_angle = null)
	playsound(target, 'sound/effects/magic/tail_swing.ogg', 50, TRUE)
	REMOVE_TRAIT(user, TRAIT_IMMOBILIZED, type)
	target.mouse_opacity = initial(target.mouse_opacity)
	target.add_filter("baseball_launch", 3, motion_blur_filter(1, 3))
	target.throwforce *= 2
#ifdef DMRUN
	if(dmrun_cell_movement_enabled() && isnum(launch_angle))
		var/bat_range = max(3, round(target.throw_range * 1.5, 1))
		dmrun_throw_along_vector(target, sin(launch_angle), cos(launch_angle), bat_range, datum_throw_speed + 1, user, callback = CALLBACK(src, PROC_REF(on_hit), target))
	else
		target.throw_at(target_turf, get_dist(target, target_turf), datum_throw_speed + 1, user, callback = CALLBACK(src, PROC_REF(on_hit), target))
#else
	target.throw_at(target_turf, get_dist(target, target_turf), datum_throw_speed + 1, user, callback = CALLBACK(src, PROC_REF(on_hit), target))
#endif
	if(target.throwing)
		thrown_datums[target] = target.throwing

/obj/item/melee/baseball_bat/proc/make_silly()
	name = "cricket bat"
	icon_state = "baseball_bat_brit"
	inhand_icon_state = "baseball_bat_brit"
	desc = pick("You've got red on you.", "You gotta know what a crumpet is to understand cricket.")

/obj/item/melee/baseball_bat/proc/on_hit(atom/movable/target)
	target.remove_filter("baseball_launch")
	target.throwforce *= 0.5
	thrown_datums -= target

/obj/item/melee/baseball_bat/homerun
	name = "home run bat"
	desc = "This thing looks dangerous... Dangerously good at baseball, that is."
	icon_state = "baseball_bat_home"
	inhand_icon_state = "baseball_bat_home"
	homerun_able = TRUE
	mob_thrower = TRUE

/obj/item/melee/baseball_bat/ablative
	name = "metal baseball bat"
	desc = "This bat is made of highly reflective, highly armored material."
	icon_state = "baseball_bat_metal"
	inhand_icon_state = "baseball_bat_metal"
	custom_materials = list(/datum/material/titanium = SHEET_MATERIAL_AMOUNT * 3.5)
	resistance_flags = NONE
	force = 20
	throwforce = 20
	mob_thrower = TRUE
	block_sound = 'sound/items/weapons/effects/batreflect.ogg'

/obj/item/melee/baseball_bat/ablative/IsReflect()//some day this will reflect thrown items instead of lasers
	return TRUE

// In case you ever want to spawn it via map/admin console
/obj/item/melee/baseball_bat/british/Initialize(mapload)
	. = ..()
	make_silly()
