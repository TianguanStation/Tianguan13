/// 曲目使用仓库自带的音频。
GLOBAL_LIST_INIT(battle_music_tracks, list(
	"血矿工 (bdm_boss)" = 'sound/music/boss/bdm_boss.ogg',
	"希罗芬特 (hiero_boss)" = 'sound/music/boss/hiero_boss.ogg',
	"无（移除）" = null,
))

/// 正在播放的音源按开始播放的顺序排列，同距离时优先较早的音源。
GLOBAL_LIST_EMPTY(battle_music_sources)

/datum/component/battle_music
	var/track
	var/track_duration
	var/hear_range = 15
	var/combat_timeout = 10 SECONDS
	var/sound_channel
	var/list/mob/listening = list()
	var/music_started_at
	var/music_until
	var/stop_timer
	var/loop_timer
	var/sync_timer

/datum/component/battle_music/Initialize(track)
	if(!isliving(parent) || isnull(track))
		return COMPONENT_INCOMPATIBLE
	src.track = track
	track_duration = SSsounds.get_sound_length(track)
	if(track_duration <= 0)
		track_duration = 30 SECONDS
	sound_channel = SSsounds.reserve_sound_channel_for_datum(src)

/datum/component/battle_music/RegisterWithParent()
	RegisterSignal(parent, COMSIG_MOB_DEALT_COMBAT_DAMAGE, PROC_REF(on_dealt_damage))
	RegisterSignal(parent, COMSIG_MOB_AFTER_APPLY_DAMAGE, PROC_REF(on_received_damage))
	RegisterSignal(parent, COMSIG_LIVING_DEATH, PROC_REF(on_death))
	RegisterSignal(parent, COMSIG_COMBAT_MODE_TOGGLED, PROC_REF(on_combat_mode_toggled))

/datum/component/battle_music/UnregisterFromParent()
	UnregisterSignal(parent, list(
		COMSIG_MOB_DEALT_COMBAT_DAMAGE,
		COMSIG_MOB_AFTER_APPLY_DAMAGE,
		COMSIG_LIVING_DEATH,
		COMSIG_COMBAT_MODE_TOGGLED,
	))

/datum/component/battle_music/Destroy()
	stop_music()
	return ..()

/datum/component/battle_music/proc/on_dealt_damage(mob/living/attacker, mob/living/target, damage_dealt)
	SIGNAL_HANDLER

	if(target != attacker && damage_dealt > 0)
		start_combat()

/datum/component/battle_music/proc/on_received_damage(mob/living/owner, damage_dealt, damage_type)
	SIGNAL_HANDLER

	if(damage_type != STAMINA && damage_dealt > 0)
		start_combat()

/datum/component/battle_music/proc/on_death()
	SIGNAL_HANDLER

	stop_music()

/datum/component/battle_music/proc/on_combat_mode_toggled(mob/living/owner)
	SIGNAL_HANDLER

	if(isnull(music_until))
		return
	update_stop_timer(owner)

/datum/component/battle_music/proc/update_stop_timer(mob/living/owner)
	if(stop_timer)
		deltimer(stop_timer)
		stop_timer = null
	if(!owner.combat_mode)
		stop_timer = addtimer(CALLBACK(src, PROC_REF(stop_music)), combat_timeout, TIMER_STOPPABLE)

/datum/component/battle_music/proc/start_combat()
	var/mob/living/owner = parent
	if(QDELETED(owner) || owner.stat == DEAD)
		return

	if(isnull(music_until))
		GLOB.battle_music_sources += src
		start_track()
		sync_timer = addtimer(CALLBACK(src, PROC_REF(sync_listeners)), 0.5 SECONDS, TIMER_LOOP | TIMER_STOPPABLE)
	update_stop_timer(owner)

/datum/component/battle_music/proc/start_track()
	music_started_at = world.time
	music_until = world.time + track_duration
	loop_timer = addtimer(CALLBACK(src, PROC_REF(on_track_end)), track_duration, TIMER_STOPPABLE)
	sync_listeners(restart = TRUE)

/datum/component/battle_music/proc/on_track_end()
	loop_timer = null
	var/mob/living/owner = parent
	if(QDELETED(owner) || owner.stat == DEAD || !owner.combat_mode)
		stop_music()
		return
	start_track()

/// 只在音源所在地图层计算距离。BYOND 的 get_dist 不区分不同地图的相同坐标。
/datum/component/battle_music/proc/distance_to(turf/hearer_turf)
	var/turf/source_turf = get_turf(parent)
	if(!hearer_turf || !source_turf || hearer_turf.z != source_turf.z)
		return INFINITY
	return max(0, get_dist(source_turf, hearer_turf))

/datum/component/battle_music/proc/is_best_source_for(turf/hearer_turf)
	var/best_distance = INFINITY
	var/datum/component/battle_music/best
	for(var/datum/component/battle_music/other as anything in GLOB.battle_music_sources)
		if(QDELETED(other) || isnull(other.music_until) || world.time >= other.music_until)
			continue
		var/distance = other.distance_to(hearer_turf)
		if(distance <= other.hear_range && distance < best_distance)
			best_distance = distance
			best = other
	return best == src

/datum/component/battle_music/proc/sync_listeners(restart = FALSE)
	if(isnull(music_until) || world.time >= music_until)
		return

	var/turf/source_turf = get_turf(parent)
	var/list/mob/nearby = list()
	for(var/mob/hearer in GLOB.player_list)
		if(QDELETED(hearer) || !hearer.client || HAS_TRAIT(hearer, TRAIT_DEAF))
			continue
		var/turf/hearer_turf = get_turf(hearer)
		var/distance = distance_to(hearer_turf)
		if(distance > hear_range || !is_best_source_for(hearer_turf))
			continue

		var/volume = round(clamp(100 - 95 * distance / hear_range, 5, 100))
		var/x_offset = source_turf.x - hearer_turf.x
		var/z_offset = source_turf.y - hearer_turf.y
		var/placement = "[x_offset],[z_offset],[volume]"
		nearby[hearer] = placement
		if(!restart && listening[hearer] == placement)
			continue

		for(var/datum/component/battle_music/other as anything in GLOB.battle_music_sources)
			if(other != src && other.listening[hearer])
				other.remove_listener(hearer)

		var/was_listening = !restart && listening[hearer]
		var/sound/music = was_listening ? sound(null) : sound(track)
		music.channel = sound_channel
		music.x = x_offset
		music.z = z_offset
		music.volume = volume
		music.falloff = hear_range
		if(was_listening)
			music.status = SOUND_UPDATE
		else
			music.offset = (world.time - music_started_at) / (1 SECONDS)
		SEND_SOUND(hearer, music)

	for(var/mob/hearer as anything in listening)
		if(!nearby[hearer] && !QDELETED(hearer))
			hearer.stop_sound_channel(sound_channel)
	listening = nearby

/datum/component/battle_music/proc/remove_listener(mob/hearer)
	listening -= hearer
	if(!QDELETED(hearer))
		hearer.stop_sound_channel(sound_channel)

/datum/component/battle_music/proc/stop_music()
	GLOB.battle_music_sources -= src
	music_until = null
	if(loop_timer)
		deltimer(loop_timer)
		loop_timer = null
	if(sync_timer)
		deltimer(sync_timer)
		sync_timer = null
	if(stop_timer)
		deltimer(stop_timer)
		stop_timer = null
	for(var/mob/hearer as anything in listening)
		if(!QDELETED(hearer))
			hearer.stop_sound_channel(sound_channel)
	listening.Cut()

// 声音子系统会在组件被删除时回收独占频道。

/// 管理面板：设置 / 更改 / 移除一个单位的战斗 BGM
ADMIN_VERB(add_battle_music, R_FUN, "设置战斗BGM", "给一个单位设置战斗BGM；选「无」表示移除。", ADMIN_CATEGORY_FUN)
	VERB_ARG_TYPED(M, VERB_ARG_TYPE_MOB, VERB_ARG_SOURCE_WORLD, /mob/living)
	if(!isliving(M) || QDELETED(M))
		return
	var/track_name = tgui_input_list(user, "选择要播放的曲子（选「无（移除）」表示摘掉）", "战斗BGM", GLOB.battle_music_tracks)
	if(!track_name || QDELETED(M) || !check_rights_for(user, R_FUN))
		return
	var/had_music = M.GetComponent(/datum/component/battle_music)
	// 切换曲目前先停掉旧曲目。
	if(had_music)
		qdel(had_music)
	var/track = GLOB.battle_music_tracks[track_name]
	if(isnull(track))
		log_admin("[key_name(user)] 移除了 [key_name(M)] 的战斗BGM")
		message_admins("[key_name_admin(user)] 移除了 [ADMIN_FLW(M)] 的战斗BGM")
		to_chat(user, span_notice("已移除 [M] 的战斗BGM。"))
		BLACKBOX_LOG_ADMIN_VERB("Remove Battle Music")
		return
	M.AddComponent(/datum/component/battle_music, track)
	log_admin("[key_name(user)] 给 [key_name(M)] 设置了战斗BGM：[track_name]")
	message_admins("[key_name_admin(user)] 给 [ADMIN_FLW(M)] 设置了战斗BGM：[track_name]")
	to_chat(user, span_notice("已设置 [M] 的战斗BGM：[track_name]（15 格内有声，音量随距离衰减；脱战 10 秒后停）。"))
	BLACKBOX_LOG_ADMIN_VERB("Add Battle Music")
