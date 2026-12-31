/// 管理员 PM 的屏幕弹窗效果（maptext）必须走 LANG() 目录。
/// 此前消息写死英文，zh-Hans 目录中已有译文 (atom.2f52716f3cec3728) 却永远不会显示。
/// locale 不是 zh-Hans 或目录未加载时跳过（见 i18n_zh_catalog_ready）。
/datum/unit_test/i18n_admin_pm_popup
	var/saved_locale

/datum/unit_test/i18n_admin_pm_popup/Destroy()
	if(!isnull(saved_locale))
		GLOB.i18n_server_locale = saved_locale
	return ..()

/datum/unit_test/i18n_admin_pm_popup/Run()
	saved_locale = GLOB.i18n_server_locale
	if(!i18n_zh_catalog_ready())
		return
	GLOB.i18n_server_locale = LANGUAGE_LOCALE_ZH_HANS

	var/atom/movable/screen/admin_popup/popup = allocate(/atom/movable/screen/admin_popup)
	popup.last_update_time = world.time - (2 SECONDS) - 1
	popup.update_text()
	TEST_ASSERT(findtext(popup.maptext, "管理员正在尝试与你交谈"), "管理员 PM 弹窗应使用 zh-Hans 目录译文：[popup.maptext]")
	TEST_ASSERT(findtext(popup.maptext, "点击他们的名字"), "管理员 PM 弹窗的完整译文应保留：[popup.maptext]")
	TEST_ASSERT(!findtext(popup.maptext, "An admin is trying to talk to you"), "管理员 PM 弹窗不应再残留英文原文：[popup.maptext]")

	GLOB.i18n_server_locale = DEFAULT_UI_LOCALE
	popup.last_update_time = world.time - (2 SECONDS) - 1
	popup.update_text()
	TEST_ASSERT(findtext(popup.maptext, "An admin is trying to talk to you!"), "英文 locale 下弹窗应回落到英文原文：[popup.maptext]")
