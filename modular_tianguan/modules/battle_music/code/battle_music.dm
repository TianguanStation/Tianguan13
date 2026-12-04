/**
 * 战斗 BGM（管理员指定）
 *
 * 管理员通过「管理面板 → 趣味 → 设置战斗BGM」给任意一个 mob 挂上这个组件；
 * 该单位自己出手打人（左键点击目标后真的造成伤害）或自己挨打（真的掉血）时，
 * 播放指定曲目。
 *
 * 规则：
 * · 听者：以单位为圆心的 15 格 3D 声源，音量按距离线性衰减，走进来从当前进度接上，走出去立刻断；
 * · 只统计同一张地图（z 层）上的玩家，跨层不算「附近」；
 * · 每个组件实例独占一个声音频道，实例之间和血矿工的 Boss 音乐互不覆盖；
 * · 停止：最后一次战斗事件后 10 秒；死亡立刻停；战斗模式开启时循环并阻止停止；
 * · 曲子列表在 GLOBAL_LIST_INIT(battle_music_tracks) 里，加新曲子往那里加一行。
 */

GLOBAL_LIST_INIT(battle_music_tracks, list(
	"血矿工 (bdm_boss)" = 'sound/music/boss/bdm_boss.ogg',
	"希罗芬特 (hiero_boss)" = 'sound/music/boss/hiero_boss.ogg',
	"无（移除）" = null,
))

/// 所有活着的战斗 BGM 实例：同一名听众只播放离他最近的那一个，避免两首歌叠在一起
GLOBAL_LIST_EMPTY(battle_music_sources)

/datum/component/battle_music
	var/track
	var/track_duration = 30 SECONDS
	/// 听得见的格数
	var/hear_range = 15
	/// 最后一次战斗事件之后多久停
	var/combat_timeout = 10 SECONDS
	/// 本实例独占的声音频道（由声音子系统分配，qdel 时自动释放）
	var/sound_channel
	var/list/mob/listening = list()
	/// 跨 z 层时按多远的距离算（同 x/y 的另一层也不会原声满音量）
	var/cross_z_penalty = 10

	var/playing = FALSE
	var/music_started_at = 0
	var/music_until = 0
	var/stop_timer
	var/loop_timer
	var/sync_timer

	/// 当前监听的目标（左键点过、还在 5 秒窗口内）
	var/datum/weakref/watched_target
	var/watch_timer

	/// 已经确认是我们打出去的、正在等待伤害落地的目标
	var/datum/weakref/pending_target
	var/pending_timer
	var/pending_until = 0

	/// 我们丢出去的投掷物，正在等它砸到人
	var/datum/weakref/thrown_watch_target
	var/datum/weakref/thrown_watch_item
	var/throw_watch_timer

/datum/component/battle_music/Initialize(track)
	if(isnull(track))
		return COMPONENT_INCOMPATIBLE
	src.track = track
	var/sound_length = SSsounds.get_sound_length(track)
	track_duration = sound_length ? sound_length : 30 SECONDS
	sound_channel = SSsounds.reserve_sound_channel_for_datum(src)
	GLOB.battle_music_sources += src

/datum/component/battle_music/RegisterWithParent()
	RegisterSignal(parent, COMSIG_MOB_CLICKON, PROC_REF(on_click))
	RegisterSignal(parent, COMSIG_MOB_APPLY_DAMAGE, PROC_REF(on_damaged))
	RegisterSignal(parent, COMSIG_PROJECTILE_FIRER_BEFORE_FIRE, PROC_REF(on_projectile_fired))
	RegisterSignal(parent, COMSIG_MOB_THROW, PROC_REF(on_throw))
	RegisterSignal(parent, COMSIG_LIVING_DEATH, PROC_REF(on_death))
	RegisterSignal(parent, COMSIG_COMBAT_MODE_TOGGLED, PROC_REF(on_combat_mode_toggled))

/datum/component/battle_music/UnregisterFromParent()
	UnregisterSignal(parent, list(
		COMSIG_MOB_CLICKON,
		COMSIG_MOB_APPLY_DAMAGE,
		COMSIG_PROJECTILE_FIRER_BEFORE_FIRE,
		COMSIG_MOB_THROW,
		COMSIG_LIVING_DEATH,
		COMSIG_COMBAT_MODE_TOGGLED,
	))

/* ----------------------------------------------------------------------------
 * 出手
 * ------------------------------------------------------------------------- */

/// 左键点了谁：先记住目标，等它真的挨我们打时再确认
/datum/component/battle_music/proc/on_click(datum/source, atom/target, params)
	SIGNAL_HANDLER
	if(!isliving(target) || target == parent)
		return
	watch_target(target)

/datum/component/battle_music/proc/watch_target(mob/living/target)
	clear_watch()
	watched_target = WEAKREF(target)
	RegisterSignal(target, COMSIG_ATOM_ATTACKBY, PROC_REF(on_target_attackby))
	RegisterSignal(target, COMSIG_ATOM_ATTACK_HAND, PROC_REF(on_target_attack_hand))
	watch_timer = addtimer(CALLBACK(src, PROC_REF(clear_watch)), 5 SECONDS, TIMER_STOPPABLE)

/// 被点过的目标挨了武器攻击：只有攻击者是我们自己才继续等伤害落地
/datum/component/battle_music/proc/on_target_attackby(datum/source, obj/item/attacking_item, mob/user)
	SIGNAL_HANDLER
	if(user != parent)
		return
	arm_pending_hit(source)

/// 被点过的目标挨了空手攻击：同上（帮助意图不会掉血，所以不会触发）
/datum/component/battle_music/proc/on_target_attack_hand(datum/source, mob/user)
	SIGNAL_HANDLER
	if(user != parent)
		return
	arm_pending_hit(source)

/// 目标已经收到我们的攻击动作，3 分秒内它真的掉血才算数
/datum/component/battle_music/proc/arm_pending_hit(datum/target)
	clear_pending()
	pending_target = WEAKREF(target)
	pending_until = world.time + 3
	RegisterSignal(target, COMSIG_MOB_APPLY_DAMAGE, PROC_REF(on_pending_damage))
	pending_timer = addtimer(CALLBACK(src, PROC_REF(clear_pending)), 4, TIMER_STOPPABLE)

/datum/component/battle_music/proc/on_pending_damage(datum/source, damage_amount)
	SIGNAL_HANDLER
	if(!isnum(damage_amount) || damage_amount <= 0)
		return
	if(world.time > pending_until)
		return
	clear_pending()
	start_combat()

/// 我们扣下扳机：拿到这颗子弹，等它命中活物时确认（朝地板开枪、子弹随后打中人也能接住）
/datum/component/battle_music/proc/on_projectile_fired(datum/source, obj/projectile/fired, datum/fired_from, atom/original_target)
	SIGNAL_HANDLER
	if(!istype(fired))
		return
	RegisterSignal(fired, COMSIG_PROJECTILE_SELF_ON_HIT, PROC_REF(on_projectile_self_hit))

/// 子弹命中：确认发射者是我们自己，且打中的是另一个活物
/datum/component/battle_music/proc/on_projectile_self_hit(obj/projectile/source, atom/movable/firer, atom/target, angle, hit_limb, blocked, pierce)
	SIGNAL_HANDLER
	UnregisterSignal(source, COMSIG_PROJECTILE_SELF_ON_HIT)
	if(firer != parent || !isliving(target) || target == parent)
		return
	start_combat()

/// 我们丢东西：优先盯住手里那个被丢出去的物品本身（目标常常是 turf，不是人）
/datum/component/battle_music/proc/on_throw(datum/source, atom/target)
	SIGNAL_HANDLER
	if(!isliving(parent))
		return
	clear_throw_watch()
	var/mob/living/owner = parent
	var/obj/item/thrown = owner.get_active_held_item()
	if(istype(thrown))
		thrown_watch_item = WEAKREF(thrown)
		RegisterSignal(thrown, COMSIG_MOVABLE_IMPACT_ZONE, PROC_REF(on_item_impact_zone))
		throw_watch_timer = addtimer(CALLBACK(src, PROC_REF(clear_throw_watch)), 10 SECONDS, TIMER_STOPPABLE)
		return
	// 非物品投掷（比如把人扔出去）：退回按目标监听
	if(isliving(target) && target != parent)
		thrown_watch_target = WEAKREF(target)
		RegisterSignal(target, COMSIG_ATOM_HITBY, PROC_REF(on_thrown_hitby))
		throw_watch_timer = addtimer(CALLBACK(src, PROC_REF(clear_throw_watch)), 10 SECONDS, TIMER_STOPPABLE)

/// 我们丢出去的东西砸中了一个活物（IMPACT_ZONE 是发给被丢物品的，能确认投掷者）
/datum/component/battle_music/proc/on_item_impact_zone(obj/item/source, mob/living/target, zone, blocked, datum/thrownthing/throwingdatum)
	SIGNAL_HANDLER
	var/mob/thrower = throwingdatum?.get_thrower()
	if(blocked || !isliving(target) || target == parent)
		return
	if(!source.throwforce)
		return
	if(thrower != parent)
		return
	clear_throw_watch()
	start_combat()

/// 被我们丢出去的东西砸中（非物品投掷时用）
/datum/component/battle_music/proc/on_thrown_hitby(datum/source, atom/movable/hitting_atom, skipcatch, hitpush, blocked, datum/thrownthing/throwingdatum)
	SIGNAL_HANDLER
	if(!throwingdatum)
		return
	var/mob/thrower = throwingdatum.get_thrower()
	if(thrower != parent)
		return
	clear_throw_watch()
	start_combat()

/datum/component/battle_music/proc/clear_throw_watch()
	if(throw_watch_timer)
		deltimer(throw_watch_timer)
		throw_watch_timer = null
	var/mob/target = thrown_watch_target?.resolve()
	if(target)
		UnregisterSignal(target, COMSIG_ATOM_HITBY)
	thrown_watch_target = null
	var/obj/item/item = thrown_watch_item?.resolve()
	if(item)
		UnregisterSignal(item, COMSIG_MOVABLE_IMPACT_ZONE)
	thrown_watch_item = null

/* ----------------------------------------------------------------------------
 * 挨打 / 死亡 / 战斗模式
 * ------------------------------------------------------------------------- */

/// 自己掉血（apply_damage 之后才发，0 伤害不会触发）
/datum/component/battle_music/proc/on_damaged(datum/source, damage_amount)
	SIGNAL_HANDLER
	if(!isnum(damage_amount) || damage_amount <= 0)
		return
	start_combat()

/datum/component/battle_music/proc/on_death(datum/source)
	SIGNAL_HANDLER
	stop_music()

/datum/component/battle_music/proc/is_in_combat_mode()
	if(!isliving(parent))
		return FALSE
	var/mob/living/owner = parent
	return owner.combat_mode

/// 玩家开/关战斗模式
/datum/component/battle_music/proc/on_combat_mode_toggled(datum/source)
	SIGNAL_HANDLER
	if(!playing)
		return
	if(is_in_combat_mode())
		// 这一轮已经结束（或马上就要结束）就重开一轮，并把起止时间一起对齐
		if(world.time >= music_until - 1)
			music_started_at = world.time
			music_until = world.time + track_duration
			sync_listeners()
			play_music()
		else
			sync_listeners()
		if(loop_timer)
			deltimer(loop_timer)
			loop_timer = null
		loop_timer = addtimer(CALLBACK(src, PROC_REF(on_track_end)), max(1, music_until - world.time), TIMER_STOPPABLE)
	else
		if(stop_timer)
			deltimer(stop_timer)
		stop_timer = addtimer(CALLBACK(src, PROC_REF(after_combat_pause)), combat_timeout, TIMER_STOPPABLE)

/* ----------------------------------------------------------------------------
 * 播放
 * ------------------------------------------------------------------------- */

/datum/component/battle_music/proc/start_combat()
	// 尸体不再触发：死亡后打尸体不应该重新开播
	if(!isliving(parent))
		return
	var/mob/living/owner = parent
	if(QDELETED(owner) || owner.stat == DEAD)
		return
	if(!playing)
		playing = TRUE
		music_started_at = world.time
		music_until = world.time + track_duration
		sync_listeners()
		if(sync_timer)
			deltimer(sync_timer)
		sync_timer = addtimer(CALLBACK(src, PROC_REF(sync_listeners)), 5, TIMER_LOOP | TIMER_STOPPABLE)
		if(loop_timer)
			deltimer(loop_timer)
		loop_timer = addtimer(CALLBACK(src, PROC_REF(on_track_end)), track_duration, TIMER_STOPPABLE)
	// 每来一次战斗事件就把 10 秒的收尾计时器重置一次
	if(stop_timer)
		deltimer(stop_timer)
	stop_timer = addtimer(CALLBACK(src, PROC_REF(after_combat_pause)), combat_timeout, TIMER_STOPPABLE)

/// 曲子放完了：战斗模式开着就从头再放一遍（循环），否则让它自然结束
/datum/component/battle_music/proc/on_track_end()
	loop_timer = null
	if(!playing || !is_in_combat_mode())
		return
	music_started_at = world.time
	music_until = world.time + track_duration
	sync_listeners()
	play_music()
	loop_timer = addtimer(CALLBACK(src, PROC_REF(on_track_end)), track_duration, TIMER_STOPPABLE)

/// 最后一次战斗事件过去 10 秒：战斗模式还开着就不停，继续等；关了才真的停
/datum/component/battle_music/proc/after_combat_pause()
	stop_timer = null
	if(is_in_combat_mode())
		stop_timer = addtimer(CALLBACK(src, PROC_REF(after_combat_pause)), combat_timeout, TIMER_STOPPABLE)
		return
	stop_music()

/// 同步听众：新进入范围的、距离档位变了的、离开范围的
/datum/component/battle_music/proc/sync_listeners()
	if(!playing || world.time >= music_until)
		return
	var/mob/owner = parent
	var/turf/source_turf = get_turf(owner)
	if(!source_turf)
		return
	// 只遍历有客户端的玩家（GLOB.player_list），不扫整片 range(15) 的地块，
	// 否则每次同步都要枚举几千个 atom，开局那一帧会卡。
	var/list/mob/nearby = list()
	for(var/mob/near in GLOB.player_list)
		if(QDELETED(near) || !near.client)
			continue
		var/dist = distance_to(near)
		if(dist > hear_range)
			continue
		// 同一名听众只放离他最近的那个音源，别让两首歌叠在一起
		if(!is_best_source_for(near))
			continue
		nearby += near
	// 新走进范围的 / 距离档位变了的
	for(var/mob/near in nearby)
		var/bucket = round(distance_to(near) / 2)
		if(near in listening && listening[near] == bucket)
			continue
		listening[near] = bucket
		send_music(near)
	// 走出范围 / 掉线 / 被删的 / 不是最近音源的
	for(var/mob/hearer in listening.Copy())
		if(QDELETED(hearer) || !(hearer in nearby))
			listening -= hearer
			if(!QDELETED(hearer))
				hearer.stop_sound_channel(sound_channel)

/// 听众到本音源的有效距离：跨 z 层加一段惩罚，同 x/y 的另一层也不会原声满音量
/datum/component/battle_music/proc/distance_to(mob/hearer)
	if(QDELETED(hearer) || QDELETED(parent))
		return INFINITY
	var/mob/owner = parent
	var/dist = get_dist(owner, hearer)
	// BYOND 的 get_dist 不计 z 层，同 x/y 的另一层会返回 0
	if(hearer.z != owner.z)
		dist += cross_z_penalty
	return dist

/// 这名听众离哪个音源最近（距离相同则先开的优先）
/datum/component/battle_music/proc/is_best_source_for(mob/hearer)
	var/best_dist = hear_range + 1
	var/datum/component/battle_music/best = null
	for(var/datum/component/battle_music/other as anything in GLOB.battle_music_sources)
		if(QDELETED(other) || !other.playing)
			continue
		var/dist = other.distance_to(hearer)
		if(dist > hear_range)
			continue
		if(dist < best_dist || (dist == best_dist && best && other.music_started_at < best.music_started_at))
			best_dist = dist
			best = other
	return best == src

/// 给一个人发当前这一遍曲子：音量按距离手算，播放位置用 sound.offset 衔接
/datum/component/battle_music/proc/send_music(mob/hearer)
	if(!hearer || QDELETED(hearer) || !hearer.client)
		return
	var/dist = distance_to(hearer)
	if(dist > hear_range)
		return
	var/sound/S = sound(track)
	S.channel = sound_channel
	// 15 格内从 100 线性降到 5，走出去就不发了
	S.volume = round(clamp(100 * (1 - dist / hear_range), 5, 100))
	var/off = get_music_offset()
	if(off > 0)
		S.offset = off
	hearer << S

/// 当前这一遍已经放到第几秒（BYOND 的 offset 单位是秒）
/datum/component/battle_music/proc/get_music_offset()
	var/elapsed = (world.time - music_started_at) / 10
	var/max_offset = max(0, (track_duration / 10) - 0.5)
	return clamp(elapsed, 0, max_offset)

/// 给当前在听的所有人从头再放一遍
/datum/component/battle_music/proc/play_music()
	for(var/mob/hearer in listening)
		if(QDELETED(hearer))
			continue
		send_music(hearer)

/datum/component/battle_music/proc/stop_music()
	if(loop_timer)
		deltimer(loop_timer)
		loop_timer = null
	if(sync_timer)
		deltimer(sync_timer)
		sync_timer = null
	if(stop_timer)
		deltimer(stop_timer)
		stop_timer = null
	playing = FALSE
	for(var/mob/hearer in listening)
		if(!QDELETED(hearer))
			hearer.stop_sound_channel(sound_channel)
	listening = list()

/* ----------------------------------------------------------------------------
 * 清理
 * ------------------------------------------------------------------------- */

/datum/component/battle_music/proc/clear_watch()
	if(watch_timer)
		deltimer(watch_timer)
		watch_timer = null
	var/mob/target = watched_target?.resolve()
	if(target)
		UnregisterSignal(target, list(COMSIG_ATOM_ATTACKBY, COMSIG_ATOM_ATTACK_HAND))
	watched_target = null

/datum/component/battle_music/proc/clear_pending()
	if(pending_timer)
		deltimer(pending_timer)
		pending_timer = null
	var/mob/target = pending_target?.resolve()
	if(target)
		UnregisterSignal(target, COMSIG_MOB_APPLY_DAMAGE)
	pending_target = null
	pending_until = 0

/datum/component/battle_music/Destroy()
	clear_watch()
	clear_pending()
	clear_throw_watch()
	stop_music()
	GLOB.battle_music_sources -= src
	SSsounds.free_datum_channels(src)
	return ..()

/* ----------------------------------------------------------------------------
 * 管理面板
 * ------------------------------------------------------------------------- */

/// 管理面板：设置 / 更改 / 移除一个单位的战斗 BGM
ADMIN_VERB(add_battle_music, R_FUN, "设置战斗BGM", "给一个单位设置战斗BGM；选「无」表示移除。", ADMIN_CATEGORY_FUN)
	VERB_ARG_TYPED(M, VERB_ARG_TYPE_MOB, VERB_ARG_SOURCE_WORLD, /mob)
	if(!M)
		return
	var/track_name = tgui_input_list(user, "选择要播放的曲子（选「无（移除）」表示摘掉）", "战斗BGM", GLOB.battle_music_tracks)
	if(!track_name)
		return
	var/had_music = M.GetComponent(/datum/component/battle_music)
	// 先摘掉旧的，选「无」就到此为止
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
