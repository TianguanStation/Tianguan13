/**
 * Bluespace artillery goal
 *
 * Requires the crew to construct an artillery piece by shift end.
 */

/datum/station_goal/bluespace_cannon
	name = "Bluespace Artillery"

/datum/station_goal/bluespace_cannon/get_report()
	// ZH EDIT CHANGE START - I18N
	return list(
		"<blockquote>[LANG("manual.station_goal_bsa_intro", null)]",
		LANG("manual.station_goal_bsa_construct", list(rand(1, 99))),
		"",
		LANG("manual.station_goal_bsa_cargo", null),
		"[LANG("manual.station_goal_bsa_signoff", null)]</blockquote>",
	).Join("\n")
	// ZH EDIT CHANGE END

/datum/station_goal/bluespace_cannon/on_report()
	//Unlock BSA parts
	var/datum/supply_pack/engineering/bsa/parts = SSshuttle.supply_packs[/datum/supply_pack/engineering/bsa]
	parts.order_flags = ORDER_SPECIAL | ORDER_SPECIAL_ENABLED

/datum/station_goal/bluespace_cannon/check_completion()
	if(..())
		return TRUE
	var/obj/machinery/bsa/full/built_cannon = locate()
	if(built_cannon && !built_cannon.machine_stat)
		return TRUE
	return FALSE
