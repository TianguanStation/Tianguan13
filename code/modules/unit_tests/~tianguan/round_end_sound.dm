/// 回归单测：验证回合结束音效与音乐管理面板、回退曲库、预传输控制器生命周期及状态清理。
/datum/unit_test/tianguan_round_end_sound
	var/saved_round_end_sound
	var/saved_round_end_sound_sent
	var/saved_round_end_music
	var/saved_sound_key
	var/saved_music_key

/datum/unit_test/tianguan_round_end_sound/Destroy()
	SSticker.round_end_sound = saved_round_end_sound
	SSticker.round_end_sound_sent = saved_round_end_sound_sent
	SSticker.round_end_music = saved_round_end_music
	GLOB.tianguan_round_end_sound_key = saved_sound_key
	GLOB.tianguan_round_end_music_key = saved_music_key
	if(!SSticker.round_end_music)
		tianguan_round_end_music_transfer_controller().stop()
	return ..()

/datum/unit_test/tianguan_round_end_sound/Run()
	saved_round_end_sound = SSticker.round_end_sound
	saved_round_end_sound_sent = SSticker.round_end_sound_sent
	saved_round_end_music = SSticker.round_end_music
	saved_sound_key = GLOB.tianguan_round_end_sound_key
	saved_music_key = GLOB.tianguan_round_end_music_key

	// 1. 曲库扫描与默认内置音乐回退
	var/list/sound_catalog = tianguan_round_end_catalog()
	TEST_ASSERT(islist(sound_catalog) && length(sound_catalog) > 0, "config/reboot_themes/ 应扫描出可用回合结束音效")
	var/list/music_catalog = tianguan_round_end_music_catalog()
	TEST_ASSERT(islist(music_catalog) && length(music_catalog) > 0, "音乐曲库在配置目录为空时应回退至内置大厅曲库")
	TEST_ASSERT_EQUAL(tianguan_round_end_display_name("clown.ogg"), "小丑进行曲", "映射表中的音频应显示中文名")

	// 2. 设置/清除回合结束音效与音乐，验证预传输控制器启停及状态同步
	var/first_sound_key = sound_catalog[1]
	var/list/first_sound = sound_catalog[first_sound_key]
	var/first_music_key = music_catalog[1]
	var/list/first_music = music_catalog[first_music_key]

	GLOB.tianguan_round_end_sound_key = first_sound_key
	SSticker.SetRoundEndSound(first_sound["path"])
	TEST_ASSERT_NOTNULL(SSticker.round_end_sound, "SetRoundEndSound 应设置 round_end_sound")
	SSticker.ClearRoundEndSound()
	GLOB.tianguan_round_end_sound_key = null
	TEST_ASSERT_NULL(SSticker.round_end_sound, "ClearRoundEndSound 应清空 round_end_sound")
	TEST_ASSERT(SSticker.round_end_sound_sent, "ClearRoundEndSound 应将 round_end_sound_sent 复位为 TRUE")

	var/datum/tianguan_round_end_music_transfer/transfer = tianguan_round_end_music_transfer_controller()
	GLOB.tianguan_round_end_music_key = first_music_key
	SSticker.SetRoundEndMusic(first_music["path"])
	TEST_ASSERT_NOTNULL(SSticker.round_end_music, "SetRoundEndMusic 应设置 round_end_music")
	TEST_ASSERT_NOTNULL(transfer.tick_timer, "设置结束音乐后应启动预传输定时扫描")

	// 3. UI 面板数据与活跃窗口列表登记
	var/datum/tianguan_round_end_sound_ui/ui_datum = new /datum/tianguan_round_end_sound_ui(null)
	TEST_ASSERT_EQUAL(ui_datum.get_active_ui_list(), GLOB.tianguan_round_end_sound_uis, "面板应登记到全局活跃列表以同步多管理员视图")
	var/list/data = ui_datum.ui_data(null)
	TEST_ASSERT(data["using_random"], "清除音效后 using_random 应为 TRUE")
	TEST_ASSERT(!data["using_default_music"], "设置结束音乐后 using_default_music 应为 FALSE")
	TEST_ASSERT_EQUAL(data["current_music_key"], first_music_key, "ui_data 应暴露当前选中的音乐 key")
	TEST_ASSERT_EQUAL(data["current_music_name"], first_music["name"], "ui_data 应暴露当前选中的音乐显示名")
	qdel(ui_datum)

	// 4. 清除结束音乐应停止预传输定时器并清空队列
	SSticker.ClearRoundEndMusic()
	GLOB.tianguan_round_end_music_key = null
	TEST_ASSERT_NULL(SSticker.round_end_music, "ClearRoundEndMusic 应清空 round_end_music")
	TEST_ASSERT_NULL(transfer.tick_timer, "清除结束音乐后应停止预传输定时扫描")
	TEST_ASSERT_NULL(transfer.push_timer, "清除结束音乐后应停止推送定时器")
	TEST_ASSERT_EQUAL(length(transfer.queue), 0, "清除结束音乐后队列应清空")
