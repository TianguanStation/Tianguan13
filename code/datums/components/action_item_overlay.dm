/**
 * Apply to an action to allow it to take an item
 * and apply it as an overlay of the action button
 */
/datum/component/action_item_overlay
	/// Weakref to what item the component uses to apply as an overlay.
	var/datum/weakref/item_ref
	/// Callback that dictates what item the component uses to apply as an overlay.
	var/datum/callback/item_callback

	/// Assoc list of action_button -> mutable_appearance currently applied to that button.
	/// Tracked per button so multi-viewer actions (e.g. owner + observers/riders) never
	/// overwrite each other's cached overlay reference and leave stacked stale icons behind.
	var/list/applied_appearances

/datum/component/action_item_overlay/Initialize(atom/movable/item, datum/callback/item_callback)
	if(!istype(parent, /datum/action))
		return COMPONENT_INCOMPATIBLE

	ASSERT(isnull(item) || istype(item))

	if(!item && !item_callback)
		stack_trace("[type] created without a reference item or an item callback - one or the other is required.")
		return COMPONENT_INCOMPATIBLE

	src.item_ref = WEAKREF(item)
	src.item_callback = item_callback

/datum/component/action_item_overlay/Destroy(force)
	item_ref = null
	item_callback = null
	. = ..()
	// Fallback cleanup if Destroy(force = TRUE) bypassed UnregisterFromParent().
	clear_applied_appearances(cut_from_buttons = FALSE)

/datum/component/action_item_overlay/RegisterWithParent()
	RegisterSignal(parent, COMSIG_ACTION_OVERLAY_APPLY, PROC_REF(on_overlays_applied))

	var/datum/action/parent_action = parent
	parent_action.build_all_button_icons(UPDATE_BUTTON_OVERLAY)

/datum/component/action_item_overlay/UnregisterFromParent()
	UnregisterSignal(parent, COMSIG_ACTION_OVERLAY_APPLY)

	// If we're being unregistered / deleted while our parent stays alive,
	// strip our tracked overlays from every viewer's button.
	clear_applied_appearances(cut_from_buttons = !QDELING(parent))

/// Removes and unregisters our tracked overlay for a single action button.
/datum/component/action_item_overlay/proc/clear_button_appearance(atom/movable/screen/movable/action_button/button, cut_from_button = TRUE)
	if(!button)
		return
	var/mutable_appearance/old_appearance = LAZYACCESS(applied_appearances, button)
	if(old_appearance)
		if(cut_from_button && !QDELETED(button))
			button.cut_overlay(old_appearance)
		LAZYREMOVE(applied_appearances, button)
	UnregisterSignal(button, COMSIG_QDELETING)

/// Removes and unregisters all tracked button overlays.
/datum/component/action_item_overlay/proc/clear_applied_appearances(cut_from_buttons = TRUE)
	if(!LAZYLEN(applied_appearances))
		return
	for(var/atom/movable/screen/movable/action_button/button as anything in applied_appearances)
		var/mutable_appearance/old_appearance = applied_appearances[button]
		if(cut_from_buttons && old_appearance && !QDELETED(button))
			button.cut_overlay(old_appearance)
		UnregisterSignal(button, COMSIG_QDELETING)
	LAZYNULL(applied_appearances)

/// Drops our cached entry when an action button is deleted so we never keep a dangling ref.
/datum/component/action_item_overlay/proc/on_button_qdeleting(atom/movable/screen/movable/action_button/source)
	SIGNAL_HANDLER
	LAZYREMOVE(applied_appearances, source)

/// Signal proc for [COMSIG_ACTION_OVERLAY_APPLY], applies the item appearance if possible.
/datum/component/action_item_overlay/proc/on_overlays_applied(datum/action/source, atom/movable/screen/movable/action_button/current_button, force)
	SIGNAL_HANDLER

	if(QDELETED(current_button))
		return

	// We're in the middle of being removed / deleted, remove our associated overlay
	if(QDELING(src))
		clear_button_appearance(current_button)
		return

	var/atom/movable/muse = item_callback?.Invoke() || item_ref?.resolve()
	if(!istype(muse))
		clear_button_appearance(current_button)
		return

	var/mutable_appearance/old_appearance = LAZYACCESS(applied_appearances, current_button)
	if(old_appearance)
		// For caching purposes, we will try not to update if we don't need to
		if(!force && old_appearance.icon == muse.icon && old_appearance.icon_state == muse.icon_state)
			return
		current_button.cut_overlay(old_appearance)

	var/mutable_appearance/muse_appearance = new(muse.appearance)
	muse_appearance.plane = FLOAT_PLANE
	muse_appearance.layer = FLOAT_LAYER
	muse_appearance.pixel_x = 0
	muse_appearance.pixel_y = 0

	current_button.add_overlay(muse_appearance)
	LAZYSET(applied_appearances, current_button, muse_appearance)
	RegisterSignal(current_button, COMSIG_QDELETING, PROC_REF(on_button_qdeleting), override = TRUE)
