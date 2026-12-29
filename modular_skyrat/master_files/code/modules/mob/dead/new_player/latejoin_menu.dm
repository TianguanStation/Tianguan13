/datum/latejoin_menu/ui_data(mob/user)
	. = ..()
	var/level = SSsecurity_level.get_current_level_as_text()
	var/color = level
	switch(level)
		if("delta", "gamma")
			color = "red"
		if("government")
			color = "black"

	var/alert_name = GLOB.i18n_server_locale == DEFAULT_UI_LOCALE ? capitalize(level) : (lang_state_words()?[lowertext(level)] || capitalize(lang_localize_display_name(level)))
	.["alert_level"] = list("name" = alert_name, "color" = color)
