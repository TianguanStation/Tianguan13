/obj/structure/closet/crate/mail
	packable = TRUE
	packing_icon_state = "mailpacking"

/obj/structure/closet/crate/mail/populate(amount)
	. = ..()
	if(!packing_overlay && packable && (locate(/obj/item/mail) in src))
		get_packed()

/obj/structure/closet/crate/mail/after_open(mob/living/user, force)
	. = ..()
	if(user && packing_overlay && (locate(/obj/item/mail) in src))
		to_chat(user, span_notice(LANG("manual.cargo_unpack_mail", null)))
