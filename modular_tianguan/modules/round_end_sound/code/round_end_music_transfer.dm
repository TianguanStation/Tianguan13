// THIS IS A TIANGUAN MODULE FILE
// 模块：round_end_sound —— 回合结束音乐的限速预传输控制器
// 参考 admin_sound_board 的「register_clients + 定时 tick + 逐个推送」架构。

/proc/tianguan_round_end_music_transfer_controller()
	RETURN_TYPE(/datum/tianguan_round_end_music_transfer)
	var/static/datum/tianguan_round_end_music_transfer/transfer
	if(!transfer)
		transfer = new
	return transfer

/datum/tianguan_round_end_music_transfer
	/// 等待接收回合结束音乐的客户端 ckey 队列
	var/list/queue = list()
	/// ckey -> TRUE：本轮已向该客户端推送过当前回合结束音乐
	var/list/sent = list()
	var/push_timer
	var/tick_timer
	/// 代际号：每次 start()/stop() 递增，防止 Export 期间切歌或停止后旧回调重挂定时器
	var/generation = 0

/datum/tianguan_round_end_music_transfer/Destroy()
	stop()
	return ..()

/// 扫描在线客户端，把尚未收到音乐的新客户端排进队列，必要时启动推送。
/datum/tianguan_round_end_music_transfer/proc/register_clients()
	if(!SSticker.round_end_music)
		return
	for(var/client/C as anything in GLOB.clients)
		if(QDELETED(C) || !C.ckey || sent[C.ckey] || (C.ckey in queue))
			continue
		queue += C.ckey
	if(length(queue) && !push_timer)
		push_now(generation)

/// 启动：清旧状态、注册客户端、启动每秒扫描。
/datum/tianguan_round_end_music_transfer/proc/start()
	stop()
	generation++
	register_clients()
	if(!tick_timer)
		tick_timer = addtimer(CALLBACK(src, PROC_REF(tick)), 1 SECONDS, TIMER_LOOP | TIMER_STOPPABLE)

/// 停止：清定时器与队列。
/datum/tianguan_round_end_music_transfer/proc/stop()
	generation++
	if(tick_timer)
		deltimer(tick_timer)
		tick_timer = null
	if(push_timer)
		deltimer(push_timer)
		push_timer = null
	queue.Cut()
	sent.Cut()

/// 每秒：发现新客户端并入队；音乐被清除则停止。
/datum/tianguan_round_end_music_transfer/proc/tick()
	if(!SSticker.round_end_music)
		stop()
		return
	register_clients()

/// 逐个客户端推送（每个之间间隔由配置控制）。
/datum/tianguan_round_end_music_transfer/proc/push_now(expected_generation = generation)
	if(expected_generation != generation)
		return
	push_timer = null
	push_one(expected_generation)
	if(expected_generation != generation || !SSticker.round_end_music)
		return
	if(length(queue))
		push_timer = addtimer(
			CALLBACK(src, PROC_REF(push_now), expected_generation),
			CONFIG_GET(number/round_end_music_transfer_interval) * (1 SECONDS),
			TIMER_STOPPABLE,
		)

/// 出队一个客户端并推送音乐。
/datum/tianguan_round_end_music_transfer/proc/push_one(expected_generation = generation)
	if(expected_generation != generation || !length(queue))
		return
	var/ckey = queue[1]
	queue.Cut(1, 2)
	var/client/C = GLOB.directory[ckey]
	if(QDELETED(C))
		return
	var/sending_music = SSticker.round_end_music
	if(!sending_music)
		return
	C.Export("##action=load_rsc", sending_music)
	if(expected_generation == generation && SSticker.round_end_music == sending_music)
		sent[ckey] = TRUE
