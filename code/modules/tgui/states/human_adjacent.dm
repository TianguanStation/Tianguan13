/*!
 * Copyright (c) 2020 Aleksej Komarov
 * SPDX-License-Identifier: MIT
 */

/**
 * tgui state: human_adjacent_state
 *
 * In addition to default checks, only allows interaction for a
 * human adjacent user.
 */

GLOBAL_DATUM_INIT(human_adjacent_state, /datum/ui_state/human_adjacent_state, new)

/datum/ui_state/human_adjacent_state/can_use_topic(src_object, mob/user)
	. = user.default_can_use_topic(src_object)

#ifdef DMRUN
	var/too_far = dmrun_cell_movement_enabled() ? !dmrun_in_pixel_reach(user, src_object, dmrun_reach_px(user) + 12, src_object, user) : (get_dist(src_object, user) > 1)
	if(too_far || (!ishuman(user)))
#else
	var/dist = get_dist(src_object, user)
	if((dist > 1) || (!ishuman(user)))
#endif
		// Can't be used unless adjacent and human, even with TK
		. = min(., UI_UPDATE)
