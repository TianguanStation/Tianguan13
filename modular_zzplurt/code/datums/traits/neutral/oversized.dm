/datum/quirk/oversized/add(client/client_source)
	. = ..()
	quirk_holder.adjust_mobsize(get_size(quirk_holder))

/datum/quirk/oversized/remove()
	. = ..()
	quirk_holder.adjust_mobsize(get_size(quirk_holder))
