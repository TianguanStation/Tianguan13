// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
/client/proc/admin_delete(datum/D)
	var/atom/A = D
	var/coords = ""
	var/display_location = ""
	var/jmp_coords = ""
	var/turf/T // SKYRAT EDIT -- Bluespace sparks on admin delete
	if(istype(A))
		T = get_turf(A) // SKYRAT EDIT, orginal: var/turf/T = get_turf(A)
		if(T)
			var/atom/a_loc = A.loc
			var/is_turf = isturf(a_loc)
			coords = "[is_turf ? "at" : "from [a_loc] at"] [AREACOORD(T)]"
			var/area_label = lang_atom_text(get_area(T), get_area_name(T, TRUE))
			var/display_coords = "[area_label] [COORD(T)]"
			display_location = is_turf ? LANG("manual.admin_delete_at", list(display_coords)) : LANG("manual.admin_delete_from_at", list(a_loc, display_coords))
			jmp_coords = "[is_turf ? "at" : "from [a_loc] at"] [ADMIN_VERBOSEJMP(T)]"
		else
			jmp_coords = coords = "in nullspace"
			display_location = LANG("manual.admin_delete_nullspace", null)

	if (tgui_alert(usr, LANG("client.69e783da80114100", list(D, display_location)), LANG("client.15bc27b6fe454546", null), list("Yes", "No")) == "Yes")
		log_admin("[key_name(usr)] deleted [D] [coords]")
		message_admins("[key_name_admin(usr)] deleted [D] [jmp_coords]")
		BLACKBOX_LOG_ADMIN_VERB("Delete")
		SEND_SIGNAL(D, COMSIG_ADMIN_DELETING, src)
		if(isturf(D))
			T = D // SKYRAT EDIT, orginal: var/turf/T = D
			T.ScrapeAway()
		else
			vv_update_display(D, "deleted", VV_MSG_DELETED)
			qdel(D)
			if(!QDELETED(D))
				vv_update_display(D, "deleted", "")
		// BUBBER EDIT - ADDITION - START
		if(T && prefs.read_preference(/datum/preference/toggle/admin/delete_sparks))
			playsound(T, 'sound/effects/magic/repulse.ogg', 100, 1)
			var/datum/effect_system/basic/spark_spread/quantum/sparks = new
			sparks = new(T, 2, FALSE)
			sparks.attach(T)
			sparks.start()
		// BUBBER EDIT - ADDITION - END
