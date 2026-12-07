/mob/living
	COOLDOWN_DECLARE(handheld_flash_cooldown)
	COOLDOWN_DECLARE(warden_kaza_ruk_cooldown)

/datum/martial_art/kaza_ruk/warden
	special_move_cooldown = 5 SECONDS

/datum/martial_art/kaza_ruk/warden/low_sweep(mob/living/attacker, mob/living/defender)
	// A fresh sweep cannot refresh the existing knockdown before it expires.
	if(defender.IsKnockdown())
		return MARTIAL_ATTACK_INVALID
	return ..()

/datum/action/cooldown/hemophage/master_of_the_house
	name = "屋主"
	desc = "重新掌控呼吸。你将需要空气，耐力上限减半且移动减慢。正常呼吸时可逐渐恢复血量，最高至肿瘤容量的六成。开启期间，肿瘤暂停消耗血液修复伤势。"
	cooldown_time = 2 SECONDS
	background_icon = 'modular_zubbers/icons/mob/actions/bloodsucker.dmi'
	background_icon_state = "vamp_power_off"
	active_background_icon_state = "vamp_power_on"

/datum/action/cooldown/hemophage/master_of_the_house/Activate(atom/action_target)
	var/obj/item/organ/heart/hemophage/tumor = target
	var/mob/living/carbon/human/hemophage = owner
	if(!istype(tumor) || !istype(hemophage) || tumor.owner != hemophage)
		return FALSE
	if(tumor.is_dormant)
		hemophage.balloon_alert(hemophage, "请先结束休眠")
		return FALSE
	if(hemophage.has_status_effect(/datum/status_effect/hemophage_master_of_the_house))
		hemophage.remove_status_effect(/datum/status_effect/hemophage_master_of_the_house)
		hemophage.balloon_alert(hemophage, "已退出屋主状态")
	else
		hemophage.apply_status_effect(/datum/status_effect/hemophage_master_of_the_house)
		hemophage.balloon_alert(hemophage, "已进入屋主状态")
	StartCooldown()
	return TRUE

/datum/status_effect/hemophage_master_of_the_house
	id = "hemophage_master_of_the_house"
	duration = STATUS_EFFECT_PERMANENT
	tick_interval = STATUS_EFFECT_NO_TICK
	status_type = STATUS_EFFECT_UNIQUE
	alert_type = /atom/movable/screen/alert/status_effect/hemophage_master_of_the_house
	/// Whether the hemophagia quirk supplied breathing immunity when this effect began.
	var/restore_quirk_breathing_immunity = FALSE

/datum/status_effect/hemophage_master_of_the_house/on_apply()
	if(!ishuman(owner))
		return FALSE
	var/mob/living/carbon/human/hemophage = owner
	restore_quirk_breathing_immunity = HAS_TRAIT_FROM(hemophage, TRAIT_NOBREATH, QUIRK_TRAIT)
	if(restore_quirk_breathing_immunity)
		REMOVE_TRAIT(hemophage, TRAIT_NOBREATH, QUIRK_TRAIT)
	hemophage.failed_last_breath = TRUE
	hemophage.remove_status_effect(/datum/status_effect/blood_regen_active)
	hemophage.max_stamina *= 0.5
	hemophage.set_stamina_loss(hemophage.get_stamina_loss() * 0.5, forced = TRUE)
	hemophage.add_movespeed_modifier(/datum/movespeed_modifier/hemophage_master_of_the_house)
	return TRUE

/datum/status_effect/hemophage_master_of_the_house/on_remove()
	if(QDELETED(owner))
		return
	var/mob/living/carbon/human/hemophage = owner
	hemophage.remove_movespeed_modifier(/datum/movespeed_modifier/hemophage_master_of_the_house)
	hemophage.max_stamina *= 2
	hemophage.set_stamina_loss(hemophage.get_stamina_loss() * 2, forced = TRUE)
	if(restore_quirk_breathing_immunity && hemophage.has_quirk(/datum/quirk/hemophage))
		ADD_TRAIT(hemophage, TRAIT_NOBREATH, QUIRK_TRAIT)

/// Returns whether the owner can regenerate and suspend the tumor's regular blood drain.
/datum/status_effect/hemophage_master_of_the_house/proc/try_regenerate_blood(max_blood_capacity, seconds_per_tick)
	var/mob/living/carbon/human/hemophage = owner
	if(hemophage.failed_last_breath || HAS_TRAIT(hemophage, TRAIT_NOBREATH) || !hemophage.get_organ_slot(ORGAN_SLOT_LUNGS))
		linked_alert?.desc = "呼吸条件未满足，血量恢复已暂停。肿瘤修复伤势已暂停。"
		return FALSE
	var/recovery_limit = max_blood_capacity * 0.6
	hemophage.adjust_blood_volume(0.5 * seconds_per_tick, maximum = recovery_limit)
	if(hemophage.get_blood_volume() >= recovery_limit)
		linked_alert?.desc = "血量已达到肿瘤容量的六成。肿瘤修复伤势已暂停。"
	else
		linked_alert?.desc = "呼吸正常，血量正在缓慢恢复。肿瘤修复伤势已暂停。"
	return TRUE

/atom/movable/screen/alert/status_effect/hemophage_master_of_the_house
	name = "屋主"
	desc = "等待正常呼吸后开始恢复血量。肿瘤修复伤势已暂停。"
	icon = 'icons/effects/bleed.dmi'
	icon_state = "bleed10"

/datum/movespeed_modifier/hemophage_master_of_the_house
	blacklisted_movetypes = FLYING | FLOATING
	multiplicative_slowdown = 0.75

/obj/item/flatpacked_machine/organics_ration_printer/smartfridge
	name = "智能冰箱有机打印机安装包"
	type_to_deploy = /obj/machinery/biogenerator/lizard_gas_smartfridge

/datum/supply_pack/service/smartfridge_organic_fabricator
	name = "智能冰箱有机打印机安装箱"
	desc = "内含一套智能冰箱有机打印机安装包，展开后可用生物质制备厨房食材。"
	cost = CARGO_CRATE_VALUE * 1.5
	contains = list(/obj/item/flatpacked_machine/organics_ration_printer/smartfridge)
	crate_name = "智能冰箱有机打印机安装箱"

/// The main Moonstation bunker uses heads' office accesses because bridge assistants also hold general command access.
/obj/effect/mapping_helpers/airlock/access/any/command/tianguan_secure_bunker/get_access()
	return list(ACCESS_CAPTAIN, ACCESS_HOP, ACCESS_HOS, ACCESS_CE, ACCESS_CMO, ACCESS_RD, ACCESS_QM, ACCESS_CENT_GENERAL)

/// Fixed station-crew starting credits. A null result retains the job's existing starting pay.
/datum/job/proc/tianguan_starting_funds()
	if(!(job_flags & JOB_CREW_MEMBER) || paycheck <= PAYCHECK_ZERO || istype(src, /datum/job/prisoner))
		return null
	if(istype(src, /datum/job/assistant))
		return 300
	if((job_flags & JOB_HEAD_OF_STAFF) && !istype(src, /datum/job/bridge_assistant))
		return 800
	return 500
