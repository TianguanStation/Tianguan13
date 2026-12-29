/// Regression coverage for the guest login notice's trigger and required copy.
/datum/unit_test/tianguan_guest_login_notice

/datum/unit_test/tianguan_guest_login_notice/Run()
	TEST_ASSERT(tianguan_guest_login_notice_required("Guest-1234"), "Guest-* keys should trigger the guest notice")
	TEST_ASSERT(!tianguan_guest_login_notice_required("lanhongqiu"), "Registered keys should not trigger the guest notice")
	TEST_ASSERT(!tianguan_guest_login_notice_required("Guest-abc"), "Malformed guest keys should not trigger the guest notice")
	TEST_ASSERT(!tianguan_guest_login_notice_required("Guest-1234x"), "Guest keys with trailing letters should not trigger the notice")

	var/datum/guest_login_notice/guest_notice = new(null)
	var/list/static_data = guest_notice.ui_static_data(null)
	TEST_ASSERT_EQUAL(static_data["title"], "注意，您正在以游客状态登入游戏。", "The notice should use the required heading")
	TEST_ASSERT_EQUAL(static_data["body"], "天关13禁止游客登录服务器，这并非天关13有意歧视，而是为了安全。请先注册或登录您的DMrun账号后加入游戏。", "The notice should use the required body copy")
	TEST_ASSERT_EQUAL(static_data["confirm_label"], "我知道了", "The notice should use the required button label")
	QDEL_NULL(guest_notice)
