// THIS IS A TIANGUAN MODULE FILE
// Guest login notice: a draggable, modal TGUI page shown after a Guest-* login.
// Other game input is locked until the player presses "我知道了", which asks
// the DMRun client to quit.

#define TIANGUAN_GUEST_LOGIN_NOTICE_WINDOW_TITLE "游客登录提示"
#define TIANGUAN_GUEST_LOGIN_NOTICE_TITLE "注意，您正在以游客状态登入游戏。"
#define TIANGUAN_GUEST_LOGIN_NOTICE_BODY "天关13禁止游客登录服务器，这并非天关13有意歧视，而是为了安全。请先注册或登录您的DMrun账号后加入游戏。"
#define TIANGUAN_GUEST_LOGIN_NOTICE_CONFIRM "我知道了"
#define TIANGUAN_GUEST_LOGIN_NOTICE_TRAIT "guest_login_notice"

/// Whether a login with this key must be shown the guest login notice.
/proc/tianguan_guest_login_notice_required(key)
	return is_guest_key(key)

/client/var/datum/guest_login_notice/tianguan_guest_login_notice
/client/var/tianguan_guest_locked = FALSE

/// Prevents a guest from interacting with the game until they leave.
/client/proc/tianguan_lock_for_guest_login()
	if(tianguan_guest_locked)
		return
	reset_held_keys()
	intended_direction = NONE
	next_move_dir_add = NONE
	next_move_dir_sub = NONE
	tianguan_guest_locked = TRUE
	movement_locked = TRUE
	if(mob)
		ADD_TRAIT(mob, TRAIT_NO_TRANSFORM, TIANGUAN_GUEST_LOGIN_NOTICE_TRAIT)
	verbs.Cut()
	if(mob)
		mob.verbs.Cut()
	init_verbs()

/client/proc/tianguan_guest_login_locked()
	return tianguan_guest_locked

/// Topic calls allowed while locked: only the notice's own TGUI window.
/// Asset-cache bookkeeping is handled directly by /client/Topic.
/client/proc/tianguan_guest_topic_allowed(href_list)
	if(!islist(href_list) || !href_list["tgui"])
		return FALSE
	var/datum/guest_login_notice/notice = tianguan_guest_login_notice
	var/notice_window_id = notice?.ui?.window?.id
	return !!notice_window_id && href_list["window_id"] == notice_window_id

/// Opens the guest notice and locks the client into it until it leaves.
/client/proc/tianguan_show_guest_login_notice()
	if(!mob)
		return null
	var/datum/guest_login_notice/existing = tianguan_guest_login_notice
	if(existing?.active)
		return existing
	tianguan_lock_for_guest_login()
	var/datum/guest_login_notice/notice = new(src)
	tianguan_guest_login_notice = notice
	INVOKE_ASYNC(notice, TYPE_PROC_REF(/datum/guest_login_notice, open_ui))
	return notice

/datum/guest_login_notice
	var/client/owner
	var/datum/tgui/ui
	var/active = TRUE
	var/confirmed = FALSE
	var/closing = FALSE

/datum/guest_login_notice/New(client/new_owner)
	owner = new_owner
	if(owner)
		RegisterSignal(owner, COMSIG_QDELETING, PROC_REF(on_owner_deleted))

/datum/guest_login_notice/Destroy(force)
	active = FALSE
	if(owner)
		UnregisterSignal(owner, COMSIG_QDELETING)
		if(owner.tianguan_guest_login_notice == src)
			owner.tianguan_guest_login_notice = null
	var/datum/tgui/open_ui = ui
	ui = null
	if(open_ui)
		open_ui.close(can_be_suspended = FALSE)
	owner = null
	return ..()

/datum/guest_login_notice/proc/on_owner_deleted()
	SIGNAL_HANDLER
	active = FALSE
	qdel(src, force = TRUE)

/datum/guest_login_notice/proc/open_ui()
	if(QDELETED(src) || !active || closing || !owner?.mob)
		return
	ui_interact(owner.mob)

/datum/guest_login_notice/proc/disconnect_owner()
	if(!owner)
		return
	log_access("Guest Login Notice: [key_name(owner)] acknowledged; quitting game.")
	winset(owner, null, list("command"=".quit"))

/datum/guest_login_notice/ui_state(mob/user)
	return GLOB.always_state

/datum/guest_login_notice/ui_status(mob/user, datum/ui_state/state)
	if(!active || closing || !owner || user?.client != owner)
		return UI_CLOSE
	return UI_INTERACTIVE

/datum/guest_login_notice/ui_interact(mob/user, datum/tgui/ui)
	if(!active || closing || !owner || user?.client != owner)
		return
	ui = SStgui.try_update_ui(user, src, ui)
	if(isnull(ui))
		ui = new(user, src, "GuestLoginNotice", TIANGUAN_GUEST_LOGIN_NOTICE_WINDOW_TITLE)
		ui.set_autoupdate(FALSE)
		src.ui = ui
		ui.open()
	else
		src.ui = ui

/datum/guest_login_notice/ui_static_data(mob/user)
	return list(
		"title" = TIANGUAN_GUEST_LOGIN_NOTICE_TITLE,
		"body" = TIANGUAN_GUEST_LOGIN_NOTICE_BODY,
		"confirm_label" = TIANGUAN_GUEST_LOGIN_NOTICE_CONFIRM,
	)

/datum/guest_login_notice/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return
	if(action != "confirm" || !active || closing)
		return FALSE
	confirmed = TRUE
	disconnect_owner()
	return TRUE

/datum/guest_login_notice/ui_close(mob/user)
	ui = null
	if(confirmed && owner?.tianguan_guest_login_notice == src)
		owner.tianguan_guest_login_notice = null

#undef TIANGUAN_GUEST_LOGIN_NOTICE_WINDOW_TITLE
#undef TIANGUAN_GUEST_LOGIN_NOTICE_TITLE
#undef TIANGUAN_GUEST_LOGIN_NOTICE_BODY
#undef TIANGUAN_GUEST_LOGIN_NOTICE_CONFIRM
#undef TIANGUAN_GUEST_LOGIN_NOTICE_TRAIT
