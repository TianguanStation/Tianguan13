/// 管理员 ID 卡应保留职业印记，并让人事控制台可以撤销额外门禁。
/datum/unit_test/tianguan_admin_id_editor/Run()
	var/datum/id_card_editor/editor = allocate(/datum/id_card_editor)
	var/obj/item/card/id/advanced/card = allocate(/obj/item/card/id/advanced)
	editor.trim_path = /datum/id_trim/job/chief_engineer
	var/datum/id_trim/trim = editor.trim_singleton()
	TEST_ASSERT(trim.wildcard_access.len, "测试用印记应包含专用通配权限。")

	editor.access = trim.access | trim.wildcard_access | ACCESS_CENT_LIVING
	editor.registered_name = "R&D"

	TEST_ASSERT(editor.apply_to_card(card), "应能把轮机长印记应用到自定义 ID 卡。")
	TEST_ASSERT_EQUAL(card.trim, trim, "卡片应保存所选印记。")
	TEST_ASSERT_EQUAL(card.registered_name, "R&amp;D", "卡片姓名应安全地进入聊天 HTML。")
	var/list/wildcard_usage = card.wildcard_slots[WILDCARD_NAME_ALL]["usage"]
	TEST_ASSERT(ACCESS_CENT_LIVING in wildcard_usage, "额外门禁应同步写入通配槽。")

	card.remove_access(list(ACCESS_CENT_LIVING))
	TEST_ASSERT(!(ACCESS_CENT_LIVING in card.GetAccess()), "现有 ID 卡接口应能撤销额外门禁。")
	TEST_ASSERT(!(ACCESS_CENT_LIVING in wildcard_usage), "撤销后也应清除通配槽记录。")
