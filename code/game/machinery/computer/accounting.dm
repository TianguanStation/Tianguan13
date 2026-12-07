// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
#define MAX_ADVANCES 3
#define MIN_PAY_MOD 0.5
#define MAX_PAY_MOD 1.7 // TIANGUAN EDIT - Feedback #149

/obj/machinery/computer/accounting
	name = "account lookup console"
	desc = "Used to view crew member accounts and purchases."
	icon_state = MAP_SWITCH("computer", "/obj/machinery/computer/accounting")
	icon_screen = "accounts"
	icon_keyboard = "id_key"
	circuit = /obj/item/circuitboard/computer/accounting
	light_color = LIGHT_COLOR_GREEN

/obj/machinery/computer/accounting/ui_interact(mob/user, datum/tgui/ui)
	. = ..()
	ui = SStgui.try_update_ui(user, src, ui)
	if (!ui)
		ui = new(user, src, "AccountingConsole", name)
		ui.open()

/obj/machinery/computer/accounting/ui_data(mob/user)
	. = ..()
	var/list/data = list()
	var/list/player_accounts = list()

	for(var/id in SSeconomy.bank_accounts_by_id)
		var/datum/bank_account/current_bank_account = SSeconomy.bank_accounts_by_id[id]
		if(!(current_bank_account.account_job?.job_flags & JOB_CREW_MANIFEST))
			continue
		player_accounts += list(list(
			"name" = current_bank_account.account_holder,
			"job" = current_bank_account.account_job.title,
			"balance" = round(current_bank_account.account_balance),
			"modifier" = current_bank_account.payday_modifier,
			"num_advances" = current_bank_account.paydays_to_skip,
			"id" = id,
		))
	data["accounts"] = player_accounts
	data["can_manage_payroll"] = can_manage_payroll(user)
	data["audit_log"] = SSeconomy.audit_log
	data["crashing"] = HAS_TRAIT(SSeconomy, TRAIT_MARKET_CRASHING)
	data["station_time"] = round_timestamp("hh:mm")
	return data

/obj/machinery/computer/accounting/ui_static_data(mob/user)
	var/list/data = list()
	var/static/ian_format = pick("png", "jpg", "jpeg", "webp", "bmp")
	data["pic_file_format"] = ian_format
	data["young_ian"] = check_holidays(IAN_HOLIDAY)
	data["max_advances"] = MAX_ADVANCES
	data["max_pay_mod"] = MAX_PAY_MOD
	data["min_pay_mod"] = MIN_PAY_MOD
	return data

/// Command escorts may carry office access, while payroll is reserved for the personnel head and captain.
/obj/machinery/computer/accounting/proc/can_manage_payroll(mob/user)
	var/mob/living/operator = user
	if(!istype(operator))
		return FALSE
	var/obj/item/card/id/id_card = operator.get_idcard(TRUE)
	if(!id_card)
		return FALSE
	var/list/access = id_card.GetAccess()
	if(istype(id_card.trim, /datum/id_trim/job/captain))
		return ACCESS_CAPTAIN in access
	return istype(id_card.trim, /datum/id_trim/job/head_of_personnel) && (ACCESS_HOP in access)

/obj/machinery/computer/accounting/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return
	if(!can_manage_payroll(ui.user))
		return

	playsound(src, SFX_TERMINAL_TYPE, 50, FALSE)
	var/datum/bank_account/bank_account = SSeconomy.bank_accounts_by_id[params["account_id"]]
	if(isnull(bank_account) || !(bank_account.account_job?.job_flags & JOB_CREW_MANIFEST))
		return

	switch(action)
		if("paycheck_advance")
			if(bank_account.paydays_to_skip < MAX_ADVANCES && bank_account.payday(1, event = "Paycheck advance"))
				bank_account.paydays_to_skip++
			return TRUE
		if("change_pay_mod")
			var/requested_modifier = params["pay_mod"]
			if(istext(requested_modifier))
				requested_modifier = text2num(requested_modifier)
			if(!IS_FINITE(requested_modifier))
				return FALSE
			var/old_modifier = bank_account.payday_modifier
			var/new_modifier = clamp(round(requested_modifier, 0.05), MIN_PAY_MOD, MAX_PAY_MOD)
			if(new_modifier == old_modifier)
				return TRUE
			bank_account.payday_modifier = new_modifier
			var/new_check_total = bank_account.get_regular_paycheck()
			var/raise_or_cut = new_modifier > old_modifier ? "raised" : "cut"
			bank_account.bank_card_talk(LANG("obj.a26d4ddf6a4f230a", list(raise_or_cut, new_check_total, MONEY_SYMBOL)), force = TRUE)
			SSeconomy.add_audit_entry(bank_account, new_check_total, "Paycheck [raise_or_cut]")
			log_econ("[key_name(ui.user)] changed [bank_account.account_holder]'s pay modifier from [old_modifier] to [new_modifier] at [AREACOORD(src)].")
			return TRUE

#undef MAX_ADVANCES
#undef MIN_PAY_MOD
#undef MAX_PAY_MOD
