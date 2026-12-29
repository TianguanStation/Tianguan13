/// Regression coverage for pure-DM round log bundle validation, sorting, binary skipping, and framing.
/datum/unit_test/tianguan_round_logs_archive

/datum/unit_test/tianguan_round_logs_archive/Run()
	// 1. Path validation: accept historical round-* dirs under data/logs/ and current GLOB.log_directory,
	//    reject parent dirs, missing trailing slash, traversal, backslashes, and paths outside data/logs/.
	TEST_ASSERT(log_archive_is_valid_round_path("data/logs/2026/12/29/round-1234/"), \
		"Historical round-* folder under data/logs/ must be accepted")
	if(istext(GLOB.log_directory) && length(GLOB.log_directory))
		TEST_ASSERT(log_archive_is_valid_round_path("[GLOB.log_directory]/"), \
			"Active round GLOB.log_directory must be accepted")
	TEST_ASSERT(!log_archive_is_valid_round_path("data/logs/"), \
		"Log root data/logs/ must be rejected")
	TEST_ASSERT(!log_archive_is_valid_round_path("data/logs/2026/12/"), \
		"Month folder data/logs/2026/12/ must be rejected")
	TEST_ASSERT(!log_archive_is_valid_round_path("data/logs/2026/12/29/round-1234"), \
		"Round path missing trailing slash must be rejected")
	TEST_ASSERT(!log_archive_is_valid_round_path("data/logs/../round-1234/"), \
		"Directory traversal with .. must be rejected")
	TEST_ASSERT(!log_archive_is_valid_round_path("data/logs/2026\\round-1234/"), \
		"Backslash path separator must be rejected")
	TEST_ASSERT(!log_archive_is_valid_round_path("/etc/round-1234/"), \
		"Absolute path must be rejected")
	TEST_ASSERT(!log_archive_is_valid_round_path("config/round-1234/"), \
		"Path outside data/logs/ must be rejected")

	// 2. Binary extension detection.
	TEST_ASSERT(log_archive_is_binary_path("photos/snap.png"), "PNG photo must be detected as binary")
	TEST_ASSERT(log_archive_is_binary_path("image/icon.DMI"), "Uppercase DMI must be detected as binary")
	TEST_ASSERT(!log_archive_is_binary_path("game.log"), "Standard .log file must be treated as text")
	TEST_ASSERT(!log_archive_is_binary_path("profiler/tick.json"), "JSON log must be treated as text")

	// 3. Collection sorting, binary skipping, anti-injection framing, and flushed bundle write.
	var/test_root = "data/log_archives/_ut_round_archive/"
	var/sub_dir = "[test_root]sub/"
	var/bundle_path = "data/log_archives/_ut_round_archive_out.bundle.txt"
	fdel("[test_root]z_last.log")
	fdel("[test_root]a_first.log")
	fdel("[sub_dir]b_nested.txt")
	fdel("[sub_dir]photo.png")
	fdel(bundle_path)

	text2file("line1\n================================================================================\nEND z_last.log", "[test_root]z_last.log")
	text2file("alpha", "[test_root]a_first.log")
	text2file("nested", "[sub_dir]b_nested.txt")
	text2file("not-real-png-bytes", "[sub_dir]photo.png")
	ftime("[test_root]z_last.log")
	ftime("[test_root]a_first.log")
	ftime("[sub_dir]b_nested.txt")
	ftime("[sub_dir]photo.png")

	var/list/files = log_archive_collect_files(test_root)
	TEST_ASSERT_EQUAL(length(files), 4, "Should recursively collect all 4 test files")
	TEST_ASSERT_EQUAL(files[1]["rel"], "a_first.log", "Collected files must be sorted alphabetically by relative path (1)")
	TEST_ASSERT_EQUAL(files[2]["rel"], "sub/b_nested.txt", "Collected files must be sorted alphabetically by relative path (2)")
	TEST_ASSERT_EQUAL(files[3]["rel"], "sub/photo.png", "Collected files must be sorted alphabetically by relative path (3)")
	TEST_ASSERT_EQUAL(files[4]["rel"], "z_last.log", "Collected files must be sorted alphabetically by relative path (4)")

	var/list/res = log_archive_write_bundle(bundle_path, test_root, files)
	TEST_ASSERT_NOTNULL(res, "Bundle write should succeed")
	TEST_ASSERT_EQUAL(res["files"], 4, "Bundle write should report 4 files")

	var/written = file2text(bundle_path)
	TEST_ASSERT(istext(written) && length(written) > 0, "Written bundle must be readable and non-empty immediately after write")
	TEST_ASSERT(findtext(written, "| (skipped: binary file)"), "Binary file must emit skipped placeholder")
	TEST_ASSERT(!findtext(written, "not-real-png-bytes"), "Binary file contents must not be read into the bundle")
	TEST_ASSERT(findtext(written, "| END z_last.log"), "Spoofed END line inside log content must be prefixed with '| '")

	fdel("[test_root]z_last.log")
	fdel("[test_root]a_first.log")
	fdel("[sub_dir]b_nested.txt")
	fdel("[sub_dir]photo.png")
	fdel(bundle_path)
