/obj/item/gun/energy/process(seconds_per_tick)
	var/old_charge = cell?.charge
	. = ..()
	if(selfcharge && cell && cell.charge != old_charge)
		SEND_SIGNAL(src, COMSIG_UPDATE_AMMO_HUD)

/obj/item/gun/energy/select_fire(mob/living/user)
	. = ..()
	SEND_SIGNAL(src, COMSIG_UPDATE_AMMO_HUD)

/obj/item/gun/energy/emp_act(severity)
	. = ..()
	SEND_SIGNAL(src, COMSIG_UPDATE_AMMO_HUD)

/obj/item/gun/energy/instant_recharge()
	SIGNAL_HANDLER
	. = ..()
	SEND_SIGNAL(src, COMSIG_UPDATE_AMMO_HUD)
