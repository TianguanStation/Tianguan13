/// UI helper for converting the associative list to a list of lists
/datum/lootpanel/proc/get_contents()
	var/list/items = list()

	for(var/datum/search_object/index as anything in contents)
		UNTYPED_LIST_ADD(items, list(
			"icon_state" = index.icon_state,
			"icon" = index.icon,
			"name" = isatom(index.item) ? index.item.lang_localize_name_for_display(index.name) : lang_localize_display_name(index.name), // ZH EDIT - I18N: Alt-click loot list bypasses examine/AC; localize the display name (act uses ref, safe). ORIGINAL: "name" = index.name,
			"path" = index.path,
			"ref" = REF(index),
		))

	return items


/// Clicks an object from the contents. Validates the object and the user
/datum/lootpanel/proc/grab(mob/user, list/params)
	var/ref = params["ref"]
	if(isnull(ref))
		return FALSE

	var/datum/search_object/index = locate(ref) in contents
	var/atom/thing = index?.item
	if(QDELETED(index) || QDELETED(thing)) // Obj is gone
		return FALSE

#ifdef DMRUN
	var/on_loot_turf = (thing == source_turf) || (locate(thing) in source_turf.contents)
	if(!on_loot_turf && dmrun_cell_movement_enabled() && ismovable(thing) && isturf(thing.loc) && isturf(source_turf) && get_dist(thing.loc, source_turf) <= 1)
		var/list/tbox = dmrun_pixel_box(source_turf)
		var/list/vbox = dmrun_visual_box(thing)
		if(tbox && vbox && dmrun_boxes_overlap(tbox, vbox))
			on_loot_turf = TRUE
	if(!on_loot_turf)
#else
	if(thing != source_turf && !(locate(thing) in source_turf.contents))
#endif
		qdel(index) // Item has moved
		return TRUE

	var/modifiers = ""
	if(params["ctrl"])
		modifiers += "ctrl=1;"
	if(params["middle"])
		modifiers += "middle=1;"
	if(params["shift"])
		modifiers += "shift=1;"
	if(params["alt"])
		modifiers += "alt=1;"
	if(params["right"])
		modifiers += "right=1;"


	user.ClickOn(thing, modifiers)

	return TRUE
