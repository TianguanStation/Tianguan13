/// A prototype job introduction panel for players with less than 20 hours in their assigned job.

#define TIANGUAN_JOB_INTRO_PLAYTIME_LIMIT_MINUTES (20 * 60)
#define TIANGUAN_JOB_INTRO_CLOSE_DELAY (10 SECONDS)

/datum/tianguan_job_intro_panel
	var/mob/living/owner
	var/datum/job/job
	/// Cached 128x128 PNG-encoded HUD icon sent to the TGUI interface.
	var/hud_icon_base64
	/// The "我知道了" button cannot close the window before this world time.
	var/close_available_at

/datum/tianguan_job_intro_panel/New(mob/living/new_owner, datum/job/new_job)
	owner = new_owner
	job = new_job

/datum/tianguan_job_intro_panel/Destroy()
	owner = null
	job = null
	return ..()

/datum/tianguan_job_intro_panel/proc/get_hud_icon_base64()
	if(!isnull(hud_icon_base64))
		return hud_icon_base64
	var/icon/hud_icon = get_job_hud_icon(job)
	if(isnull(hud_icon))
		return null
	hud_icon.Scale(128, 128)
	hud_icon_base64 = icon2base64(hud_icon)
	return hud_icon_base64

/// Job-specific text for the introduction panel. Jobs without an override keep placeholder text for now.
/datum/job/proc/tianguan_job_intro_content()
	return list(
		"intro" = "职业介绍内容占位。",
		"should" = "内容占位。",
		"should_not" = "内容占位。",
		"guide" = "基础操作指南内容占位。",
	)

/datum/job/captain/tianguan_job_intro_content()
	return list(
		"intro" = {"舰长负责整座空间站与全体船员，协调各部门主管、确保各司其职；在多数情况下是站内最高权威，需具备良好的领导能力与处置经验。

虽然你可以访问所有的无线电频道，但你将使用的最重要的频道是用于指挥频道的‘c’频道。

舰长的主要工作是领导和指导空间站。因此，舰长对各部门负责人有直接指挥权，可以改变警戒级别、联系中央指挥部、呼叫紧急逃生穿梭机，并协调全站的紧急疏散和防御。

舰长的职责是确保所有部门主管能够适当沟通和领导他们的部门。除非被相关部门主管要求或当情况变得无法由该部门主管管理时，他们不应直接干预部门事务；任何潜在的舰长在处理此事时都必须小心，因为过多的这种行为可能会被视为微观管理。

例如，舰长不应该需要告诉工程主管启动超物质，一个有能力的主管应该能够自己做到这一点。如果他们不能，舰长需要决定是否降职当前的主管，是否提拔某人担任主管，或者与那个部门咨询以确定最佳行动方案。舰长的工作不是为他人工作，而是确保所有事情都做正确。

如果他们对你的指令有意见，那一定是他们的问题，除非你的指令荒谬透顶，否则他们不能拒绝执行。"},
		"should" = {"向船员宣布本次轮班的任务。

使用通讯控制台发牢骚。

把任务甩给有关部门的主管，并在他们表示无能的情况下训斥他们。

督促部长们准备精美文件，向老板报告的时候多拿出一些文件有助于你逃脱惩罚。

保护你的核磁盘。

卖弄权威。

开除无能者(如果你犹豫，你的老板就会开除你。别怪我，这就是资本主义。)

在有危险的情况下逃跑，做一个胆小怕死的懦夫。

监督SOP，这是指挥官们的圣经，而你是主教。"},
		"should_not" = {"弄丢你的核磁盘。

懒政。

当老板向你索要文件时你拿不出一张纸。

滥用权威。

组建私人军队。

欺骗中央指挥部。

不忠诚。

违反SOP。

擅自离开空间站。

把自己当做高级兵。"},
		"guide" = "清楚了解你的通讯控制台作用，当空间站有解决不了的危险时呼叫紧急穿梭机。(当然别忘了问其他主管的意见）",
	)

/datum/tianguan_job_intro_panel/ui_state(mob/user)
	return GLOB.always_state

/datum/tianguan_job_intro_panel/ui_status(mob/user, datum/ui_state/state)
	return user == owner ? UI_INTERACTIVE : UI_CLOSE

/datum/tianguan_job_intro_panel/ui_interact(mob/user, datum/tgui/ui)
	if(!user?.client || user != owner)
		return
	ui = SStgui.try_update_ui(user, src, ui)
	if(isnull(ui))
		ui = new(user, src, "JobIntro")
		ui.set_autoupdate(FALSE)
		close_available_at = world.time + TIANGUAN_JOB_INTRO_CLOSE_DELAY
		ui.open()

/datum/tianguan_job_intro_panel/ui_static_data(mob/user)
	var/list/content = job.tianguan_job_intro_content()
	return list(
		"job_name" = lang_localize_job_title(job.title),
		"hud_icon" = get_hud_icon_base64(),
		"intro" = content["intro"],
		"should" = content["should"],
		"should_not" = content["should_not"],
		"guide" = content["guide"],
	)

/datum/tianguan_job_intro_panel/ui_data(mob/user)
	return list(
		"close_delay_seconds" = max(ceil((close_available_at - world.time) / 10), 0),
	)

/datum/tianguan_job_intro_panel/proc/can_close()
	return world.time >= close_available_at

/datum/tianguan_job_intro_panel/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return
	if(action == "close")
		if(!can_close())
			return FALSE
		ui.close()
		return TRUE

/datum/tianguan_job_intro_panel/ui_close(mob/user)
	if(owner?.tianguan_job_intro_panel == src)
		owner.tianguan_job_intro_panel = null

/mob/living
	var/datum/tianguan_job_intro_panel/tianguan_job_intro_panel

/// Returns TRUE when this player has played the assigned job for less than 20 hours.
/mob/living/proc/tianguan_job_intro_eligible()
	var/datum/job/assigned_job = mind?.assigned_role
	if(!istype(assigned_job) || is_unassigned_job(assigned_job))
		return FALSE
	var/client_or_mock = GET_CLIENT(src)
	if(!client_or_mock?.prefs)
		return FALSE
	var/list/experience = client_or_mock.prefs.exp
	var/raw_minutes = (islist(experience) && (assigned_job.title in experience)) ? experience[assigned_job.title] : 0
	var/minutes = isnum(raw_minutes) ? raw_minutes : text2num(raw_minutes)
	return isnum(minutes) && minutes < TIANGUAN_JOB_INTRO_PLAYTIME_LIMIT_MINUTES

/// Called after the new_player mob hands the client over to the spawned character.
/mob/living/proc/tianguan_show_job_intro()
	if(!tianguan_job_intro_eligible() || !client)
		return FALSE
	var/datum/tianguan_job_intro_panel/panel = new(src, mind.assigned_role)
	if(isnull(panel.get_hud_icon_base64()))
		qdel(panel)
		return FALSE
	tianguan_job_intro_panel = panel
	panel.ui_interact(src)
	return TRUE

#undef TIANGUAN_JOB_INTRO_PLAYTIME_LIMIT_MINUTES
#undef TIANGUAN_JOB_INTRO_CLOSE_DELAY
