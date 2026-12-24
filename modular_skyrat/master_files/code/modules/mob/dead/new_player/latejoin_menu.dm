/datum/latejoin_menu/ui_data(mob/user)
	. = ..()
	var/level = SSsecurity_level.get_current_level_as_text()
	var/color = level
	switch(level)
		if("delta", "gamma")
			color = "red"
		if("government")
			color = "black"

	.["alert_level"] = list("name" = capitalize(lang_localize_display_name(level)), "color" = color)
