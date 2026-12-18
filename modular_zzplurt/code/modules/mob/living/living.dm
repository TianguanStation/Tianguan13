// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
/mob/living
	var/size_multiplier = RESIZE_NORMAL
	var/mob_size_base_health

/// Returns false on failure
/mob/living/proc/update_size(new_size, cur_size)
	if(!new_size)
		return FALSE
	if(!cur_size)
		cur_size = get_size(src)
	if(new_size == cur_size)
		return FALSE

	if(ishuman(src))
		remove_movespeed_modifier(/datum/movespeed_modifier/small_stride)
		update_transform(new_size / cur_size)

		if(get_size(src) >= (RESIZE_A_BIGNORMAL + RESIZE_NORMAL) / 2)
			small_sprite.Grant(src)
		else
			small_sprite.Remove(src)

		var/new_slowdown = (abs(get_size(src) - 1) * CONFIG_GET(number/body_size_slowdown_multiplier))
		add_or_update_variable_movespeed_modifier(/datum/movespeed_modifier/small_stride, TRUE, new_slowdown)
	else
		size_multiplier = new_size
		update_transform(new_size / cur_size)

	adjust_mobsize(new_size)
	SEND_SIGNAL(src, COMSIG_MOB_RESIZED, new_size, cur_size)
	return TRUE

/// Resets visual transform and reapplies current_size cleanly (for temporary visual overrides).
/mob/living/proc/refresh_size_transform()
	var/desired_size = get_size(src)
	current_size = RESIZE_DEFAULT_SIZE
	body_maptext_height_offset = 0
	maptext_height = initial(maptext_height)
	transform = matrix()
	if(desired_size != RESIZE_DEFAULT_SIZE)
		update_transform(desired_size)

/mob/living/proc/adjust_mobsize(size)
	if(isnull(size))
		size = get_size(src)
	switch(size)
		if(0 to 0.49)
			mob_size = MOB_SIZE_TINY
		if(0.5 to 0.79)
			mob_size = MOB_SIZE_SMALL
		if(0.8 to 1.2)
			mob_size = MOB_SIZE_HUMAN
		if(1.21 to INFINITY)
			mob_size = MOB_SIZE_LARGE

	// Add health and speed penalty based on mob_size category
	if(ishuman(src))
		var/mob/living/carbon/human/H = src

		// Store base health before size and quirk modifiers
		if(!H.mob_size_base_health)
			var/current_max = H.maxHealth
			if(HAS_TRAIT(H, TRAIT_TOUGH))
				current_max /= 1.1
			if(HAS_TRAIT(H, TRAIT_OVERSIZED))
				current_max /= OVERSIZED_HEALTH_BUFF
			H.mob_size_base_health = max(1, round(current_max))

		var/base_health = H.mob_size_base_health

		// Remove existing modifiers first
		H.remove_movespeed_modifier(/datum/movespeed_modifier/small_size)
		H.remove_movespeed_modifier(/datum/movespeed_modifier/tiny_size)

		// Apply penalties based on size category
		var/target_max_health = base_health
		switch(mob_size)
			if(MOB_SIZE_TINY)
				target_max_health = max(1, base_health - 60) // 60 less at 0.49 and below
				H.add_movespeed_modifier(/datum/movespeed_modifier/tiny_size)
			if(MOB_SIZE_SMALL)
				target_max_health = max(1, base_health - 35) // 35 less at 0.5 to 0.79
				H.add_movespeed_modifier(/datum/movespeed_modifier/small_size)

		if(HAS_TRAIT(H, TRAIT_TOUGH))
			target_max_health *= 1.1
		if(HAS_TRAIT(H, TRAIT_OVERSIZED))
			target_max_health *= OVERSIZED_HEALTH_BUFF

		H.maxHealth = target_max_health
		H.health = min(H.health, H.maxHealth)

/datum/movespeed_modifier/small_size
	multiplicative_slowdown = 0.25

/datum/movespeed_modifier/tiny_size
	multiplicative_slowdown = 0.5

/mob/living/fully_heal(heal_flags)
	set_thirst(THIRST_LEVEL_QUENCHED + 50)
	. = ..()


/mob/living/vv_edit_var(var_name, var_value)
	switch(var_name)
		if(NAMEOF(src, current_size))
			update_size(var_value)
			. = TRUE
		if(NAMEOF(src, size_multiplier))
			update_size(var_value)
			. = TRUE

	if(!isnull(.))
		datum_flags |= DF_VAR_EDITED
		return

	return ..()

GAME_VERB_DESC(/mob/living, switch_scaling, "切换缩放模式", "Switch sharp/fuzzy scaling for current mob.", "IC")
	fuzzy = !fuzzy
	regenerate_icons()

