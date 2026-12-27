/// Portable command communications platform. The item delegates all console behavior to an embedded core.
GLOBAL_LIST_EMPTY(tianguan_command_platform_consoles)

/obj/item/command_platform
	name = "指挥平台电脑"
	desc = "便携式指挥通讯控制台，可随身携带并接入站内指挥通讯网络。"
	icon = 'modular_tianguan/modules/command_platform/icons/cotablet.dmi'
	icon_state = "Cotablet"
	inhand_icon_state = "electronic"
	lefthand_file = 'icons/mob/inhands/items/devices_lefthand.dmi'
	righthand_file = 'icons/mob/inhands/items/devices_righthand.dmi'
	w_class = WEIGHT_CLASS_SMALL
	slot_flags = ITEM_SLOT_BELT

	/// The embedded communications console core that owns the TGUI state and handles all console actions.
	var/obj/machinery/computer/communications/portable/internal_console

/obj/item/command_platform/Initialize(mapload)
	. = ..()
	internal_console = new(src)

/obj/item/command_platform/Destroy()
	QDEL_NULL(internal_console)
	return ..()

/obj/item/command_platform/attack_self(mob/user, modifiers)
	if(QDELETED(internal_console))
		return
	internal_console.ui_interact(user)
	return TRUE

/// Embedded communications core. It reuses every communications console proc and TGUI state.
/obj/machinery/computer/communications/portable
	name = "指挥平台电脑"
	desc = "指挥平台电脑内置的便携指挥通讯核心。"
	density = FALSE
	circuit = null
	use_power = NO_POWER_USE
	idle_power_usage = 0
	active_power_usage = 0
	processing_flags = NONE
	interaction_flags_machine = NONE

/obj/machinery/computer/communications/portable/Initialize(mapload)
	// Never count an embedded core as map-required machinery or as a station-bound console for auto-evac.
	..(FALSE)
	GLOB.shuttle_caller_list -= src
	GLOB.tianguan_command_platform_consoles += src
	machine_stat &= ~(BROKEN|NOPOWER)
	return INITIALIZE_HINT_NORMAL

/obj/machinery/computer/communications/portable/Destroy()
	GLOB.tianguan_command_platform_consoles -= src
	return ..()

/obj/machinery/computer/communications/portable/ui_state(mob/user)
	return GLOB.deep_inventory_state

/obj/machinery/computer/communications/portable/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(isnull(ui))
		ui = new /datum/tgui/station_voices(user, src, "CommunicationsConsole")
		ui.open()

// The portable core has no power relationship to an area, so do not touch machine power state on close.
/obj/machinery/computer/communications/portable/ui_close(mob/user)
	return
