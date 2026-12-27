// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
/// Helper to open the panel
/datum/lootpanel/proc/open(turf/tile)
	if (tile != source_turf)
		if (source_turf)
			UnregisterSignal(source_turf, list(COMSIG_ATOM_ENTERED, COMSIG_ATOM_AFTER_SUCCESSFUL_INITIALIZED_ON))
		RegisterSignals(tile, list(COMSIG_ATOM_ENTERED, COMSIG_ATOM_AFTER_SUCCESSFUL_INITIALIZED_ON), PROC_REF(on_source_turf_entered))

	source_turf = tile

#if !defined(OPENDREAM) && !defined(UNIT_TESTS)
	if(!notified)
		var/build = owner.byond_build
		var/version = owner.byond_version
		if(build < 515 || (build == 515 && version < 1635))
			to_chat(owner.mob, boxed_message(span_info(LANG("datum.1b1168581960646d", list(version, build)))))

			notified = TRUE
#endif

	populate_contents()
	ui_interact(owner.mob)


/**
 * Called by SSlooting whenever this datum is added to its backlog.
 * Iterates over to_image list to create icons, then removes them.
 * Returns boolean - whether this proc has finished the queue or not.
 */
/datum/lootpanel/proc/process_images()
	var/datum/tgui/window = owner?.mob ? SStgui.get_open_ui(owner.mob, src) : null
	if(isnull(window))
		reset_contents()
		return TRUE

	var/generated_any = FALSE
	while(length(to_image))
		if(TICK_CHECK)
			break

		var/datum/search_object/index = to_image[length(to_image)]
		to_image.len--

		if(QDELETED(index) || QDELETED(index.item) || index.icon)
			continue

		index.generate_icon(owner)
		generated_any = TRUE

		if(TICK_CHECK)
			break

	if(QDELETED(src) || !owner?.mob)
		return TRUE

	window = SStgui.get_open_ui(owner.mob, src)
	if(isnull(window))
		reset_contents()
		return TRUE

	if(generated_any || !length(to_image))
		window.send_update()

	return !length(to_image)
