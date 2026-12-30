/// Shared TianGuan faction-contact helpers used by the fixed communications console and the portable command platform.
GLOBAL_LIST_INIT(tianguan_station_contacts, list(
	"uar_admin" = "团结联盟地方行政委员会",
	"solar_defense_pact" = "太阳系联邦防御条约",
))
GLOBAL_LIST_INIT(tianguan_rerouted_contacts, list(
	"socialist_republic" = "世界社会主义共和国",
	"syndicate_independent_brigade" = "大辛迪加国第一独立旅",
))

/proc/tianguan_get_associate_destinations(syndicate = FALSE, emagged = FALSE)
	if(syndicate)
		return null
	return emagged ? GLOB.tianguan_rerouted_contacts : GLOB.tianguan_station_contacts

/proc/tianguan_get_associate_recipient(destination, syndicate = FALSE, emagged = FALSE)
	if(!istext(destination))
		return null
	var/list/contacts = tianguan_get_associate_destinations(syndicate, emagged)
	return contacts?[destination]

/proc/tianguan_get_associate_buttons(syndicate = FALSE, emagged = FALSE)
	var/list/contacts = tianguan_get_associate_destinations(syndicate, emagged)
	var/list/contact_buttons = list()
	for(var/contact in contacts)
		contact_buttons += list(list("id" = contact, "name" = contacts[contact]))
	return contact_buttons

/proc/tianguan_send_associate_message(message, mob/user, recipient, emagged = FALSE)
	var/request_message = "[recipient]： [message]"
	if(emagged)
		message_syndicate(request_message, user)
	else
		message_centcom(request_message, user)
	to_chat(user, span_notice("已向[recipient]发送消息。"))

/// TianGuan contacts available on the current routing table of a station console.
/obj/machinery/computer/communications/proc/tianguan_associate_destinations()
	return tianguan_get_associate_destinations(syndicate, obj_flags & EMAGGED)

/obj/machinery/computer/communications/proc/tianguan_associate_recipient(destination)
	return tianguan_get_associate_recipient(destination, syndicate, obj_flags & EMAGGED)

/obj/machinery/computer/communications/proc/tianguan_associate_buttons()
	return tianguan_get_associate_buttons(syndicate, obj_flags & EMAGGED)

/obj/machinery/computer/communications/proc/message_tianguan_associate(message, mob/user, recipient)
	tianguan_send_associate_message(message, user, recipient, obj_flags & EMAGGED)
