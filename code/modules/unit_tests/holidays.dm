// test Jewish holiday
/datum/unit_test/hanukkah_2123/Run()
	var/datum/holiday/hebrew/hanukkah/hanukkah = new
	TEST_ASSERT(hanukkah.shouldCelebrate(14, DECEMBER, 2123, TUESDAY), "December 14, 2123 was not Hanukkah.")

// test Islamic holiday
/datum/unit_test/ramadan_2165/Run()
	var/datum/holiday/islamic/ramadan/ramadan = new
	TEST_ASSERT(ramadan.shouldCelebrate(6, NOVEMBER, 2165, WEDNESDAY), "November 6, 2165 was not Ramadan.")

// nth day of week
/datum/unit_test/thanksgiving_2020/Run()
	var/datum/holiday/nth_week/thanksgiving/thanksgiving = new
	TEST_ASSERT(thanksgiving.shouldCelebrate(26, NOVEMBER, 2020, THURSDAY), "November 26, 2020 was not Thanksgiving.")

// another nth day of week
/datum/unit_test/mother_3683/Run()
	var/datum/holiday/nth_week/mother/mother = new
	TEST_ASSERT(mother.shouldCelebrate(9, MAY, 3683, 2, SUNDAY), "May 9, 3683 was not Mother's Day.")

// plain old simple holiday
/datum/unit_test/hello_2020/Run()
	var/datum/holiday/hello/hello = new
	TEST_ASSERT(hello.shouldCelebrate(21, NOVEMBER, 2020, SATURDAY), "November 21, 2020 was not Hello day.")

// holiday which goes across months
/datum/unit_test/new_year_1983/Run()
	var/datum/holiday/new_year/new_year = new
	TEST_ASSERT(new_year.shouldCelebrate(2, JANUARY, 1983, SUNDAY), "January 2, 1983 was not New Year.")

/datum/unit_test/moth_week_2020/Run()
	// We expect 2 year's worth of moth week, falling on the last full week of july
	// We test ahead and behind just in case something's fucked
	// Both lists are in the form yyyy/m/d
	var/list/produced_moth_days = poll_holiday(/datum/holiday/nth_week/moth, 6, 8, 2020, 2021, 31)
	var/list/predicted_moth_days = list()
	for(var/day in 18 to 26) // Last full week of July 2020
		predicted_moth_days += "2020/7/[day]"
	for(var/day in 17 to 25) // Last full week of July 2021
		predicted_moth_days += "2021/7/[day]"
	var/list/unexpected_moths = produced_moth_days - predicted_moth_days
	for(var/date in unexpected_moths)
		TEST_FAIL("[date] was improperly Moth Week")

	var/list/missing_moths = predicted_moth_days - produced_moth_days
	for(var/date in missing_moths)
		TEST_FAIL("[date] was not Moth Week")

/// The 2026 Christmas and festive season events end after December 24 without changing future years.
/datum/unit_test/end_2026_christmas_event

/datum/unit_test/end_2026_christmas_event/Run()
	var/datum/holiday/xmas/christmas = new
	var/datum/holiday/festive_season/festive = new

	TEST_ASSERT(christmas.shouldCelebrate(24, DECEMBER, 2026, THURSDAY), "Christmas should be active until December 24, 2026")
	TEST_ASSERT(!christmas.shouldCelebrate(25, DECEMBER, 2026, FRIDAY), "The 2026 Christmas event should be over after December 24")
	TEST_ASSERT(!christmas.shouldCelebrate(26, DECEMBER, 2026, SATURDAY), "The 2026 Christmas event should remain over on December 26")
	TEST_ASSERT(!christmas.shouldCelebrate(27, DECEMBER, 2026, SUNDAY), "The 2026 Christmas event should remain over on December 27")
	TEST_ASSERT(christmas.shouldCelebrate(26, DECEMBER, 2027, SUNDAY), "Future Christmas events should keep their normal schedule")

	TEST_ASSERT(festive.shouldCelebrate(24, DECEMBER, 2026, THURSDAY), "The festive season should be active until December 24, 2026")
	TEST_ASSERT(!festive.shouldCelebrate(25, DECEMBER, 2026, FRIDAY), "The 2026 festive season should be over after December 24")
	TEST_ASSERT(!festive.shouldCelebrate(26, DECEMBER, 2026, SATURDAY), "The 2026 festive season should remain over on December 26")
	TEST_ASSERT(festive.shouldCelebrate(26, DECEMBER, 2027, SUNDAY), "Future festive seasons should keep their normal schedule")

	christmas.always_celebrate = TRUE
	festive.always_celebrate = TRUE
	TEST_ASSERT(christmas.shouldCelebrate(26, DECEMBER, 2026, SATURDAY), "always_celebrate should still force Christmas active")
	TEST_ASSERT(festive.shouldCelebrate(26, DECEMBER, 2026, SATURDAY), "always_celebrate should still force Festive Season active")
