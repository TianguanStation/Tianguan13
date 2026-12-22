// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
/mob/living/silicon/ai/Login()
	. = ..()
	if(!. || !client)
		return FALSE
	if(stat != DEAD)
		if(lacks_power() && apc_override) //Placing this in Login() in case the AI doesn't have this link for whatever reason.
			to_chat(usr, LANG("mob.5c7523863786e1a4", list(span_warning("Main power is unavailable, backup power in use. Diagnostics scan complete."), REF(src), TRUE)))
	set_eyeobj_visible(TRUE)
	if(multicam_on)
		end_multicam()
	view_core()
	for(var/atom/movable/screen/movable/pic_in_pic/ai/camera_screen as anything in multicam_screens)
		if(camera_screen.aiEye)
			camera_screen.aiEye.clear_camera_chunks()
			camera_screen.aiEye.update_visibility()
		var/popup_map = camera_screen.popup_screen?.assigned_map
		if(popup_map && client.screen_maps[popup_map])
			for(var/atom/movable/screen/screen_obj as anything in client.screen_maps[popup_map])
				client.screen |= screen_obj
			camera_screen.popup_screen.display_to_client(client)
			camera_screen.refresh_view()
