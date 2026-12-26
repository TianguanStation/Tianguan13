/datum/hud
	var/atom/movable/screen/thirst

/datum/hud/Destroy()
	. = ..()
	thirst = null

/// Maps a water level to a thirst state without leaving gaps between ranges.
/proc/get_thirst_state_for_level(level)
	if(level >= THIRST_LEVEL_FULL)
		return THIRST_STATE_FULL
	if(level >= THIRST_LEVEL_BIT_THIRSTY)
		return THIRST_STATE_FINE
	if(level > THIRST_LEVEL_PARCHED)
		return THIRST_STATE_HUNGRY
	return THIRST_STATE_STARVING

/atom/movable/screen/thirst
	name = "thirst"
	icon_state = "hungerbar"
	screen_loc = ui_thirst
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	/// What state of thirst are we in?
	VAR_PRIVATE/state = THIRST_STATE_FINE
	/// What icon do we show by the bar
	var/food_icon = 'icons/obj/drinks/mixed_drinks.dmi'
	/// What icon state do we show by the bar
	var/food_icon_state = "four_bit"
	/// The image shown by the bar.
	VAR_PRIVATE/image/food_image
	/// The actual fill bar, showing the current water level continuously.
	VAR_PRIVATE/atom/movable/screen/thirst_bar/thirst_bar

/atom/movable/screen/thirst/Initialize(mapload, datum/hud/hud_owner)
	. = ..()
	var/mob/living/thirst = hud_owner?.mymob
	if(!istype(thirst))
		return

	if(!ishuman(thirst))
		screen_loc = ui_mood

	food_image = image(icon = food_icon, icon_state = food_icon_state, pixel_x = -5)
	food_image.plane = plane
	food_image.appearance_flags |= KEEP_APART
	food_image.add_filter("simple_outline", 2, outline_filter(1, COLOR_BLACK, OUTLINE_SHARP))
	underlays += food_image

	thirst_bar = new(src, null)
	vis_contents += thirst_bar

	alpha = 0
	update_appearance()

/atom/movable/screen/thirst/proc/update_thirst_state()
	var/mob/living/thirst = hud?.mymob
	if(!istype(thirst))
		return

	if(HAS_TRAIT(thirst, TRAIT_NOTHIRST) || !thirst.get_organ_slot(ORGAN_SLOT_STOMACH))
		state = THIRST_STATE_FINE
		return

	state = get_thirst_state_for_level(thirst.water_level)

/atom/movable/screen/thirst/proc/update_thirst_bar(instant = FALSE)
	if(!istype(thirst_bar))
		return
	var/mob/living/owner = hud?.mymob
	if(!istype(owner))
		return
	thirst_bar.update_level(owner.water_level, instant)

/atom/movable/screen/thirst/update_appearance(updates)
	var/old_state = state
	update_thirst_state() // Do this before we call all the other update procs
	update_thirst_bar(instant = alpha == 0)
	. = ..()

	if(state == THIRST_STATE_FINE)
		alpha = 0
		if(get_filter("thirst_outline"))
			remove_filter("thirst_outline")
		return

	alpha = 255
	if(state == old_state)
		return

	if(state == THIRST_STATE_STARVING)
		if(!get_filter("thirst_outline"))
			add_filter("thirst_outline", 1, list("type" = "outline", "color" = "#FF0033", "alpha" = 0, "size" = 2))
			animate(get_filter("thirst_outline"), alpha = 200, time = 1.5 SECONDS, loop = -1)
			animate(alpha = 0, time = 1.5 SECONDS)
	else if(get_filter("thirst_outline"))
		remove_filter("thirst_outline")

	// Update color of the food
	underlays -= food_image
	food_image.color = state == THIRST_STATE_FAT ? COLOR_DARK : null
	underlays += food_image

/// A masked bar that fills according to the numeric water level, matching the hunger bar's rendering.
/atom/movable/screen/thirst_bar
	icon_state = "hungerbar_bar"
	vis_flags = VIS_INHERIT_ID | VIS_INHERIT_PLANE
	/// Mask
	VAR_PRIVATE/static/icon/bar_mask
	/// Gradient used to color the bar
	VAR_PRIVATE/static/list/thirst_gradient = list(
		0.0, "#c62828",
		0.25, "#ef6c00",
		0.5, "#f9a825",
		0.75, "#29b6f6",
		1.0, "#1565c0",
	)
	/// Offset of the mask
	VAR_PRIVATE/bar_offset
	/// Last water level band (rounded) we used to update the bar
	VAR_PRIVATE/last_level_band = -1

/atom/movable/screen/thirst_bar/Initialize(mapload, datum/hud/hud_owner)
	. = ..()
	var/atom/movable/movable_loc = ismovable(loc) ? loc : null
	screen_loc = movable_loc?.screen_loc
	bar_mask ||= icon(icon, "hungerbar_mask")

/atom/movable/screen/thirst_bar/proc/update_level(new_level, instant = FALSE)
	new_level = round(new_level / THIRST_LEVEL_FULL, 0.05)
	if(new_level == last_level_band)
		return
	last_level_band = new_level
	// Update color
	var/new_color = gradient(thirst_gradient, clamp(new_level, 0, 1))
	if(instant)
		color = new_color
	else
		animate(src, color = new_color, 0.5 SECONDS)
	// Update mask
	var/old_bar_offset = bar_offset
	bar_offset = clamp(-20 + (20 * new_level), -20, 0)
	if(old_bar_offset != bar_offset)
		if(instant || isnull(old_bar_offset))
			add_filter("thirst_bar_mask", 1, alpha_mask_filter(0, bar_offset, bar_mask))
		else
			transition_filter("thirst_bar_mask", alpha_mask_filter(0, bar_offset, bar_mask), 0.5 SECONDS)
