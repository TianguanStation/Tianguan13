/datum/security_level/government
	name = "government"
	name_shortform = "政府"
	announcement_color = "black"
	number_level = SEC_LEVEL_GOVERNMENT
	status_display_icon_state = "epsilonalert"
	fire_alarm_light_color = "#000000"
	elevating_to_configuration_key = /datum/config_entry/string/alert_government
	shuttle_call_time_mod = ALERT_COEFF_DELTA
	sound = 'modular_tianguan/sound/security_levels/Government.ogg'
	disables_mail = TRUE

/datum/config_entry/string/alert_government
	default = "注意，团结联盟共和国及太阳系联邦防御条约发布全国紧急通告，由于不明原因，不可避免的宇宙级蓝空现实崩溃现象正在以超光速扩张。团结联盟政府与银河幸存国家紧急会议后证实我们无法阻止该异常发展，永别了，诸位。"
