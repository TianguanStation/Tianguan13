// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
/obj/machinery/mass_driver
	name = "mass driver"
	desc = "The finest in spring-loaded piston toy technology, now on a space station near you."
	icon = 'icons/obj/machines/floor.dmi'
	icon_state = "mass_driver"
	base_icon_state = "mass_driver"
	circuit = /obj/item/circuitboard/machine/mass_driver
	var/power = 1
	var/code = 1
	var/id = 1
	var/drive_range = 10
	var/power_per_obj = 1000

/obj/machinery/mass_driver/Initialize(mapload)
	. = ..()
	wires = new /datum/wires/mass_driver(src)

/obj/machinery/mass_driver/chapelgun
	name = "holy driver"
	id = MASSDRIVER_CHAPEL

/obj/machinery/mass_driver/ordnance
	id = MASSDRIVER_ORDNANCE

/obj/machinery/mass_driver/trash
	id = MASSDRIVER_DISPOSALS

/obj/machinery/mass_driver/shack
	id = MASSDRIVER_SHACK

/obj/machinery/mass_driver/Destroy()
	for(var/obj/machinery/computer/pod/control as anything in SSmachines.get_machines_by_type_and_subtypes(/obj/machinery/computer/pod))
		if(control.id == id)
			control.connected = null
	return ..()

/obj/machinery/mass_driver/connect_to_shuttle(mapload, obj/docking_port/mobile/port, obj/docking_port/stationary/dock)
	id = "[port.shuttle_id]_[id]"

/obj/machinery/mass_driver/proc/drive(amount)
	if(machine_stat & (BROKEN|NOPOWER) || panel_open)
		return
	use_energy(power_per_obj)
	var/O_limit
	var/atom/target = get_edge_target_turf(src, dir)
#ifdef DMRUN
	var/list/candidates
	var/turf/pad_turf = get_turf(src)
	if(dmrun_cell_movement_enabled() && isturf(pad_turf))
		candidates = list()
		var/px = dmrun_pixel_x(src)
		var/py = dmrun_pixel_y(src)
		var/list/pad_box = list(px - 12, py - 12, px + 12, py + 12)
		var/list/scan_turfs = block(
			max(1, pad_turf.x - 1), max(1, pad_turf.y - 1), pad_turf.z,
			min(world.maxx, pad_turf.x + 1), min(world.maxy, pad_turf.y + 1), pad_turf.z,
		)
		for(var/turf/T as anything in scan_turfs)
			for(var/atom/movable/M as anything in T.contents)
				if(M == src || QDELETED(M))
					continue
				if(T == pad_turf)
					if(dmrun_boxes_overlap(pad_box, dmrun_nav_box(M)))
						candidates += M
				else if(dmrun_boxes_overlap(pad_box, dmrun_nav_box(M)) && dmrun_turf_adj_clear(pad_turf, T, M, M))
					candidates += M
	else
		candidates = loc.contents
	for(var/atom/movable/O as anything in candidates)
#else
	for(var/atom/movable/O in loc)
#endif
		if(!O.anchored || ismecha(O)) //Mechs need their launch platforms.
			if(ismob(O) && !isliving(O))
				continue
			O_limit++
			if(O_limit >= 20)
				audible_message(span_notice(LANG("obj.8569ebcdc5e8c549", list(src))))
				break
			use_energy(power_per_obj)
			O.throw_at(target, drive_range * power, power)
	flick("[base_icon_state]1", src)

/obj/machinery/mass_driver/update_icon_state()
	. = ..()
	icon_state = panel_open ? "[base_icon_state]_o" : base_icon_state

/obj/machinery/mass_driver/item_interaction(mob/living/user, obj/item/tool, list/modifiers)
	if(is_wire_tool(tool) && panel_open)
		wires.interact(user)
		return ITEM_INTERACT_SUCCESS

	return NONE

/obj/machinery/mass_driver/screwdriver_act(mob/living/user, obj/item/tool)
	return default_deconstruction_screwdriver(user, tool)

/obj/machinery/mass_driver/wrench_act(mob/living/user, obj/item/tool)
	return default_change_direction_wrench(user, tool)

/obj/machinery/mass_driver/crowbar_act(mob/living/user, obj/item/tool)
	return default_deconstruction_crowbar(user, tool)

/obj/machinery/mass_driver/RefreshParts()
	. = ..()
	for(var/datum/stock_part/servo/new_servo in component_parts)
		drive_range += new_servo.tier * 10

/obj/machinery/mass_driver/emp_act(severity)
	. = ..()
	if (. & EMP_PROTECT_SELF)
		return
	if(machine_stat & (BROKEN|NOPOWER) || panel_open)
		return
	drive()
