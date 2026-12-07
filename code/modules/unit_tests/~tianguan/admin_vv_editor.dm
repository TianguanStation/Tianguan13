/datum/tianguan_vv_test_target
	var/private_value = "sentinel"
	var/list/test_values
	var/list/locked_values

/datum/tianguan_vv_test_target/can_vv_get(field)
	return field != NAMEOF(src, private_value) && ..()

/datum/tianguan_vv_test_target/vv_edit_var(field, value)
	if(field == NAMEOF(src, locked_values))
		return FALSE
	return ..()

/// Exercise list copy-on-write without a connected client. The ordinary UI retains the real rights check.
/datum/tianguan_vv_editor/unit_test/can_write_field(client/actor, field)
	return can_read_field(field)

/datum/unit_test/tianguan_vv_editor/Run()
	var/datum/tianguan_vv_test_target/inspected = allocate(/datum/tianguan_vv_test_target)
	inspected.test_values = list(1, 3, 8, "nested" = list("score" = 2))
	inspected.locked_values = list("score" = 2)

	var/datum/tianguan_vv_editor/editor = allocate(/datum/tianguan_vv_editor, inspected)
	TEST_ASSERT(!editor.can_read_field("private_value"), "The VV visibility hook must be respected")
	var/list/fields = editor.ui_data(null)["values"]
	TEST_ASSERT(!("private_value" in fields), "Hidden values must not be serialized")
	TEST_ASSERT(!editor.can_write_field(null, "test_values"), "A caller without rights must not write fields")

	var/datum/tianguan_vv_editor/unit_test/list_editor = allocate(/datum/tianguan_vv_editor/unit_test, inspected, "test_values")
	list_editor.list_data(null)
	var/list/second_row = list_editor.selected_list_row(inspected.test_values, "2")
	TEST_ASSERT_EQUAL(second_row["value"], 3, "A numerical list item must be read by position")
	inspected.test_values[2] = 9
	TEST_ASSERT_NULL(list_editor.selected_list_row(inspected.test_values, "2"), "An action from a stale row must be refused")

	var/list/original = inspected.test_values
	var/list/original_nested = original["nested"]
	var/datum/tianguan_vv_editor/unit_test/nested_editor = allocate(/datum/tianguan_vv_editor/unit_test, inspected, "test_values", list("nested"))
	TEST_ASSERT(nested_editor.write_list(null, nested_editor.list_layers(), "score", 5), "A nested map entry should be writable")
	TEST_ASSERT_EQUAL(inspected.test_values["nested"]["score"], 5, "The replacement must update the owning datum")
	TEST_ASSERT_EQUAL(original_nested["score"], 2, "A nested edit must not directly mutate a shared list")

	var/datum/tianguan_vv_editor/unit_test/locked_editor = allocate(/datum/tianguan_vv_editor/unit_test, inspected, "locked_values")
	TEST_ASSERT(!locked_editor.write_list(null, locked_editor.list_layers(), "score", 5), "The object's write veto must be respected")
	TEST_ASSERT_EQUAL(inspected.locked_values["score"], 2, "A failed edit must leave the original list unchanged")
