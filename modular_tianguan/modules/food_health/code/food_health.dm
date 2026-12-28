// Nutrition-related conditions and food fatigue.

/// Early craving mood reminder before malnutrition sets in.
#define TIANGUAN_MALNUTRITION_WARNING_TIME (60 MINUTES)
/// Normal time-based malnutrition onset: one and a half hours without a proper meal.
#define TIANGUAN_MALNUTRITION_TIME_BASED_GRACE (90 MINUTES)
/// A warm Donk-pocket can extend the current meal's time-based grace to three hours once.
#define TIANGUAN_MALNUTRITION_WARM_DONKPOCKET_TIME_BASED_GRACE (TIANGUAN_MALNUTRITION_TIME_BASED_GRACE * 2)
/// Time-based onset also requires fullness below 40% of the normal full value.
#define TIANGUAN_MALNUTRITION_ONSET_FULLNESS (NUTRITION_LEVEL_FULL * 0.4)
#define TIANGUAN_MALNUTRITION_CARAMEL_LIMIT 20
#define TIANGUAN_MALNUTRITION_RECOVERY_TIME (10 MINUTES)
#define TIANGUAN_MALNUTRITION_RECOVERY_FULLNESS (NUTRITION_LEVEL_FULL * 0.6)
#define TIANGUAN_MALNUTRITION_SLOWDOWN 0.2

#define TIANGUAN_STOMACH_PERFORATION_FASTING_TIME (30 MINUTES)
#define TIANGUAN_STOMACH_PERFORATION_UNTREATED_TIME (5 MINUTES)
#define TIANGUAN_STOMACH_PERFORATION_TREATMENT_TIME (5 MINUTES)
#define TIANGUAN_STOMACH_PERFORATION_DAMAGE_PER_SECOND 1
#define TIANGUAN_STOMACH_PERFORATION_HEAL_PER_SECOND (100 / (TIANGUAN_STOMACH_PERFORATION_TREATMENT_TIME / (1 SECONDS)))
/// Severe stamina exhaustion kept just below stamcrit threshold (100) so the patient can still crawl to a bed and eat.
#define TIANGUAN_STOMACH_PERFORATION_STAMINA_FLOOR 85

#define TIANGUAN_FOOD_FATIGUE_LIMIT 100
#define TIANGUAN_FOOD_FATIGUE_GAIN_PER_MEAL 30
#define TIANGUAN_FOOD_FATIGUE_DECAY_PER_SECOND 0.05

#define TIANGUAN_NUTRITION_SUPPLEMENT_MIN_DOSE 5
#define TIANGUAN_NUTRITION_SUPPLEMENT_NOTICE_COOLDOWN (10 SECONDS)

/datum/movespeed_modifier/tianguan_malnutrition
	multiplicative_slowdown = TIANGUAN_MALNUTRITION_SLOWDOWN

/datum/mood_event/tianguan_craving_meal
	description = "好久没吃顿像样的热饭菜了，有点嘴馋、精神不太集中。"
	mood_change = -2

/datum/mood_event/tianguan_malnutrition
	description = "长期缺乏正餐营养让你浑身发虚、精神萎靡。吃份手工食物、极好品质食物、烤肉/军粮或 5u 营养补充剂，并保持饱食度 60% 以上即可恢复。"
	mood_change = -5

/datum/mood_event/tianguan_malnutrition_recovering
	description = "吃了顿像样的饭后舒服多了，继续保持饱食度 60% 以上就能彻底恢复。"
	mood_change = -1

/datum/mood_event/tianguan_stomach_perforation
	description = "空腹过久导致的剧烈胃痛让你几乎喘不过气，快躺到床上或休眠舱里吃点东西！"
	mood_change = -8

/atom/movable/screen/alert/tianguan_malnutrition
	name = "营养不良"
	desc = "长期缺乏正餐导致轻度虚弱、嗜睡、动作变慢。食用手工食物、极好品质食物、烤肉/军粮或 5u 营养补充剂，并保持饱食度不低于 60% 达十分钟即可恢复。"
	use_user_hud_icon = USER_HUD_STYLE_INHERIT
	overlay_state = "gross2"

/atom/movable/screen/alert/tianguan_malnutrition_recovering
	name = "营养不良（恢复中）"
	desc = "已经补足正餐营养，正在逐步恢复。请保持饱食度不低于 60% 直至痊愈。"
	use_user_hud_icon = USER_HUD_STYLE_INHERIT
	overlay_state = "gross"

/atom/movable/screen/alert/tianguan_stomach_perforation
	name = "胃穿孔"
	desc = "长期空腹引起剧烈腹痛与严重耐力透支。请尽快躺卧在床或休眠舱内并进食，否则胃耐久会持续下降。"
	use_user_hud_icon = USER_HUD_STYLE_INHERIT
	overlay_state = "gross3"

/mob/living/carbon/human
	/// Last time this person ate a handmade or excellent-quality food item, or took a full nutrition supplement dose.
	var/tianguan_last_handmade_food_at
	/// Whether a warm Donk-pocket has already extended the time-based grace for this handmade/equivalent meal cycle.
	var/tianguan_warm_donkpocket_grace_used = FALSE
	/// Tick on which a handmade bite was actually counted, to ignore caramel contained in it.
	var/tianguan_last_handmade_bite_at = -1
	/// Last time this person ate or drank anything.
	var/tianguan_last_food_at
	/// Caramel volume ingested since the last handmade meal.
	var/tianguan_caramel_since_handmade = 0
	/// Accumulated nutrition supplement volume toward a full therapeutic dose.
	var/tianguan_supplement_ingested = 0
	/// Next world.time when healthy nutrition supplement feedback may be shown.
	var/tianguan_next_supplement_notice = 0
	/// Food typepath -> accumulated fatigue (0 to TIANGUAN_FOOD_FATIGUE_LIMIT).
	var/list/tianguan_food_fatigue
	var/tianguan_food_signals_registered = FALSE
	/// Set TRUE once a player has controlled this human (so NPCs, monkeys, and unit-test dummies are never offline-frozen).
	var/tianguan_has_player_owner = FALSE
#ifdef UNIT_TESTS
	/// Lets unit tests exercise player-online behavior without a real client connection.
	var/tianguan_unit_test_online = FALSE
#endif

/mob/living/carbon/human/Initialize(mapload)
	. = ..()
	if(!isdummy(src))
		tianguan_ensure_food_state()

/// Returns TRUE when a player is actively online in this mob.
/proc/tianguan_food_player_online(mob/living/target)
	if(!istype(target))
		return FALSE
#ifdef UNIT_TESTS
	if(ishuman(target))
		var/mob/living/carbon/human/human_target = target
		if(human_target.tianguan_unit_test_online)
			human_target.tianguan_has_player_owner = TRUE
			return TRUE
#endif
	if(!isnull(target.client))
		if(ishuman(target))
			var/mob/living/carbon/human/human_target = target
			human_target.tianguan_has_player_owner = TRUE
		return TRUE
	return FALSE

/// Only humans owned by a disconnected player pause hunger/thirst/food digestion.
/// Monkeys, NPC humans, and uncliented test dummies continue normal metabolism.
/mob/living/carbon/human/is_food_thirst_paused()
	if(tianguan_food_player_online(src))
		return FALSE
	return tianguan_has_player_owner

/// Find an active disease of the requested type on this mob.
/proc/tianguan_get_disease(mob/living/target, disease_path)
	if(!istype(target) || !length(target.diseases))
		return null
	for(var/datum/disease/possible as anything in target.diseases)
		if(istype(possible, disease_path))
			return possible
	return null

/proc/tianguan_malnutrition_symptomatic(mob/living/target)
	var/datum/disease/malnutrition/malnutrition = tianguan_get_disease(target, /datum/disease/malnutrition)
	return !isnull(malnutrition) && !malnutrition.recovery_started_at && tianguan_food_player_online(target) && tianguan_requires_regular_food(target)

/// Malnutrition and stomach perforation only apply to species that normally need to eat regular solid food.
/// Excludes NO_HUNGER, synthetics, mineral/cloth eaters (golems, moths), flypeople (or fly stomachs),
/// plantpeople, robotics, and any species with allows_food_preferences() == FALSE.
/proc/tianguan_requires_regular_food(mob/living/target)
	if(!ishuman(target))
		return FALSE
	if(HAS_TRAIT(target, TRAIT_NOHUNGER) || HAS_TRAIT(target, TRAIT_SYNTHETIC) || HAS_TRAIT(target, TRAIT_ROCK_EATER) || HAS_TRAIT(target, TRAIT_CLOTH_EATER))
		return FALSE
	var/mob/living/carbon/human/human_target = target
	var/datum/species/species = human_target.dna?.species
	if(isnull(species))
		return FALSE
	if(!species.allows_food_preferences())
		return FALSE
	if(species.inherent_biotypes & (MOB_PLANT | MOB_ROBOTIC))
		return FALSE
	if(istype(human_target.get_organ_slot(ORGAN_SLOT_STOMACH), /obj/item/organ/stomach/fly))
		return FALSE
	return TRUE

/// Returns TRUE if `consumed` counts as a proper meal for preventing/recovering from malnutrition:
/// handmade dishes, objectively fantastic-quality food, or field/miner staples (cooked steaks, rationpacks, healthy jerky).
/proc/tianguan_is_proper_meal(atom/consumed, datum/component/edible/edible)
	if(HAS_TRAIT(consumed, TRAIT_HANDMADE))
		return TRUE
	if(edible && edible.get_recipe_complexity() >= FOOD_QUALITY_FANTASTIC)
		return TRUE
	if(istype(consumed, /obj/item/food/meat/steak) || istype(consumed, /obj/item/food/bearsteak) || istype(consumed, /obj/item/food/rationpack) || istype(consumed, /obj/item/food/sosjerky/healthy))
		return TRUE
	return FALSE

/mob/living/carbon/human/proc/tianguan_ensure_food_state()
	if(tianguan_food_player_online(src))
		tianguan_has_player_owner = TRUE
	if(isnull(tianguan_last_food_at))
		tianguan_last_food_at = world.time
	if(isnull(tianguan_last_handmade_food_at))
		tianguan_last_handmade_food_at = world.time
	if(isnull(tianguan_food_fatigue))
		tianguan_food_fatigue = list()
	if(tianguan_food_signals_registered)
		return
	tianguan_food_signals_registered = TRUE
	RegisterSignal(src, COMSIG_LIVING_EAT_FOOD, PROC_REF(tianguan_on_eat_food))
	RegisterSignal(src, COMSIG_CARBON_ATTEMPT_EAT, PROC_REF(tianguan_on_attempt_eat))
	RegisterSignal(src, COMSIG_LIVING_POST_FULLY_HEAL, PROC_REF(tianguan_on_fully_heal))
	RegisterSignal(src, COMSIG_MOB_LOGIN, PROC_REF(tianguan_on_player_login))

/mob/living/carbon/human/proc/tianguan_on_player_login(datum/source)
	SIGNAL_HANDLER
	tianguan_has_player_owner = TRUE

/mob/living/carbon/human/proc/tianguan_on_fully_heal(datum/source, heal_flags)
	SIGNAL_HANDLER
	tianguan_last_food_at = world.time
	tianguan_last_handmade_food_at = world.time
	tianguan_warm_donkpocket_grace_used = FALSE
	tianguan_caramel_since_handmade = 0
	tianguan_supplement_ingested = 0
	clear_mood_event("tianguan_malnutrition")
	clear_mood_event("tianguan_stomach_perforation")
	clear_alert("tianguan_malnutrition")
	clear_alert("tianguan_stomach_perforation")

/// Shifts food & disease timers forward while paused (logged out, in stasis, or dead).
/mob/living/carbon/human/proc/tianguan_pause_food_timers(seconds_per_tick)
	var/pause_delta = seconds_per_tick * (1 SECONDS)
	if(!isnull(tianguan_last_food_at))
		tianguan_last_food_at += pause_delta
	if(!isnull(tianguan_last_handmade_food_at))
		tianguan_last_handmade_food_at += pause_delta
	var/datum/disease/malnutrition/malnutrition = tianguan_get_disease(src, /datum/disease/malnutrition)
	if(malnutrition && malnutrition.recovery_started_at)
		malnutrition.recovery_started_at += pause_delta
	var/datum/disease/stomach_perforation/perforation = tianguan_get_disease(src, /datum/disease/stomach_perforation)
	if(perforation)
		perforation.onset_at += pause_delta
		if(perforation.treatment_started_at)
			perforation.treatment_started_at += pause_delta
		perforation.next_pain_message += pause_delta

/// Called when drinking or ingesting consumable reagents (cups, drinks, pills, food).
/mob/living/carbon/human/proc/tianguan_record_oral_intake()
	if(HAS_TRAIT(src, TRAIT_NOHUNGER) || stat == DEAD)
		return
	tianguan_ensure_food_state()
	tianguan_last_food_at = world.time
	var/datum/disease/stomach_perforation/perforation = tianguan_get_disease(src, /datum/disease/stomach_perforation)
	if(perforation)
		perforation.food_treatment = TRUE

/mob/living/carbon/human/proc/tianguan_on_eat_food(datum/source, atom/consumed, foodtypes)
	SIGNAL_HANDLER
	if(HAS_TRAIT(src, TRAIT_NOHUNGER) || stat == DEAD)
		return
	tianguan_ensure_food_state()
	tianguan_last_food_at = world.time

	var/datum/component/edible/edible
	if(istype(consumed, /obj/item/food))
		edible = IS_EDIBLE(consumed)
	var/is_handmade = HAS_TRAIT(consumed, TRAIT_HANDMADE)
	var/is_excellent_quality = edible && edible.get_recipe_complexity() >= FOOD_QUALITY_FANTASTIC
	var/is_proper_meal = tianguan_is_proper_meal(consumed, edible)
	if(is_proper_meal)
		tianguan_last_handmade_food_at = world.time
		tianguan_last_handmade_bite_at = world.time
		tianguan_caramel_since_handmade = 0
		tianguan_warm_donkpocket_grace_used = FALSE
		var/datum/disease/malnutrition/malnutrition = tianguan_get_disease(src, /datum/disease/malnutrition)
		if(malnutrition)
			if(!malnutrition.recovery_started_at)
				malnutrition.recovery_started_at = world.time
				if(is_handmade)
					to_chat(src, span_notice("手工制作的食物让你的身体舒缓了一些，营养不良开始缓解。"))
				else if(is_excellent_quality)
					to_chat(src, span_notice("这份品质极好的食物让你的身体舒缓了一些，营养不良开始缓解。"))
				else
					to_chat(src, span_notice("这顿扎实的食物让你的身体舒缓了一些，营养不良开始缓解。"))
			malnutrition.sync_feedback(src)
		else
			clear_mood_event("tianguan_malnutrition")
	else if(istype(consumed, /obj/item/food/donkpocket/warm))
		tianguan_warm_donkpocket_grace_used = TRUE

	var/datum/disease/stomach_perforation/perforation = tianguan_get_disease(src, /datum/disease/stomach_perforation)
	if(perforation)
		perforation.food_treatment = TRUE

	if(!edible || !consumed.reagents)
		return
	tianguan_record_food_fatigue(consumed, edible)

/mob/living/carbon/human/proc/tianguan_record_food_fatigue(obj/item/food/food, datum/component/edible/edible)
	// Use reconstructed initial meal volume so all bites sum to ~1.0 instead of harmonic H_n over-accumulation.
	var/remaining_volume = max(food.reagents.total_volume, 0)
	var/bite_volume = min(edible.bite_consumption, remaining_volume)
	if(bite_volume <= 0)
		return
	var/estimated_initial_volume = max(remaining_volume + edible.bitecount * edible.bite_consumption, remaining_volume, 1)
	var/fraction = clamp(bite_volume / estimated_initial_volume, 0, 1)

	var/complexity = clamp(edible.get_recipe_complexity(), FOOD_COMPLEXITY_0, FOOD_COMPLEXITY_5)
	if(!complexity && HAS_TRAIT(food, TRAIT_HANDMADE))
		complexity = clamp(edible.handmade_complexity, FOOD_COMPLEXITY_0, FOOD_COMPLEXITY_5)
	var/liked_types = edible.count_matching_foodtypes(edible.foodtypes, get_liked_foodtypes())
	var/disliked_types = edible.count_matching_foodtypes(edible.foodtypes, get_disliked_foodtypes())
	var/gain_multiplier = 1 / (1 + 0.25 * complexity)
	gain_multiplier *= max(0.4, 1 - 0.25 * liked_types)
	gain_multiplier *= 1 + 0.35 * disliked_types

	var/previous_fatigue = tianguan_food_fatigue[food.type] || 0
	var/new_fatigue = min(TIANGUAN_FOOD_FATIGUE_LIMIT, previous_fatigue + TIANGUAN_FOOD_FATIGUE_GAIN_PER_MEAL * gain_multiplier * fraction)
	tianguan_food_fatigue[food.type] = new_fatigue
	if(previous_fatigue < TIANGUAN_FOOD_FATIGUE_LIMIT && new_fatigue >= TIANGUAN_FOOD_FATIGUE_LIMIT)
		to_chat(src, span_warning("你已经吃腻了[food.name]的味道，再吃就要反胃了。"))

/mob/living/carbon/human/proc/tianguan_decay_food_fatigue(seconds_per_tick)
	if(!length(tianguan_food_fatigue))
		return
	var/list/finished = list()
	for(var/food_key in tianguan_food_fatigue)
		var/remaining = tianguan_food_fatigue[food_key] - TIANGUAN_FOOD_FATIGUE_DECAY_PER_SECOND * seconds_per_tick
		if(remaining <= 0)
			finished += food_key
		else
			tianguan_food_fatigue[food_key] = remaining
	for(var/food_key in finished)
		tianguan_food_fatigue -= food_key

/// Called before a bite is taken. Returns BLOCK_EAT_ATTEMPT when the person is tired of this food.
/mob/living/carbon/human/proc/tianguan_on_attempt_eat(datum/source, atom/consumed)
	SIGNAL_HANDLER
	if(HAS_TRAIT(src, TRAIT_NOHUNGER) || stat == DEAD)
		return NONE
	if(!istype(consumed, /obj/item/food))
		return NONE
	tianguan_ensure_food_state()
	if((tianguan_food_fatigue[consumed.type] || 0) < TIANGUAN_FOOD_FATIGUE_LIMIT)
		return NONE

	if(prob(35))
		visible_message(
			span_warning("[src]脸色发青，扶着肚子干呕起来。"),
			span_userdanger("你吃腻了[consumed.name]，胃里翻江倒海！"),
		)
		vomit(MOB_VOMIT_MESSAGE | MOB_VOMIT_HARM | MOB_VOMIT_FORCE, lost_nutrition = 5)
	else
		to_chat(src, span_warning("你已经吃腻了[consumed.name]，实在不想再吃这种东西了。"))
	return BLOCK_EAT_ATTEMPT

/mob/living/carbon/human/proc/tianguan_record_caramel_ingested(amount)
	if(HAS_TRAIT(src, TRAIT_NOHUNGER) || stat == DEAD || amount <= 0 || !tianguan_food_player_online(src) || !tianguan_requires_regular_food(src))
		return
	tianguan_ensure_food_state()
	// Caramel that is part of the handmade meal itself is covered by that meal.
	if(tianguan_last_handmade_bite_at == world.time)
		return
	tianguan_caramel_since_handmade += amount
	if(tianguan_caramel_since_handmade < TIANGUAN_MALNUTRITION_CARAMEL_LIMIT)
		return
	tianguan_caramel_since_handmade = 0
	tianguan_contract_food_disease(/datum/disease/malnutrition)

/// A nutrition supplement substitutes for handmade food once a meaningful dose (5u) is taken.
/mob/living/carbon/human/proc/tianguan_record_supplement_ingested(amount)
	if(HAS_TRAIT(src, TRAIT_NOHUNGER) || stat == DEAD || amount <= 0)
		return
	tianguan_ensure_food_state()
	tianguan_last_food_at = world.time
	var/datum/disease/stomach_perforation/perforation = tianguan_get_disease(src, /datum/disease/stomach_perforation)
	if(perforation)
		perforation.food_treatment = TRUE

	tianguan_supplement_ingested += amount
	if(tianguan_supplement_ingested < TIANGUAN_NUTRITION_SUPPLEMENT_MIN_DOSE)
		return
	tianguan_supplement_ingested = 0
	tianguan_last_handmade_food_at = world.time
	tianguan_caramel_since_handmade = 0
	tianguan_warm_donkpocket_grace_used = FALSE
	var/datum/disease/malnutrition/malnutrition = tianguan_get_disease(src, /datum/disease/malnutrition)
	if(malnutrition)
		if(!malnutrition.recovery_started_at)
			malnutrition.recovery_started_at = world.time
			to_chat(src, span_notice("营养补充剂替代了手工食物，你的营养不良开始缓解。"))
		malnutrition.sync_feedback(src)
	else
		clear_mood_event("tianguan_malnutrition")
		if(world.time >= tianguan_next_supplement_notice)
			tianguan_next_supplement_notice = world.time + TIANGUAN_NUTRITION_SUPPLEMENT_NOTICE_COOLDOWN
			to_chat(src, span_notice("营养补充剂补足了你所需的营养。"))

/mob/living/carbon/human/proc/tianguan_contract_food_disease(disease_path)
	if((disease_path == /datum/disease/malnutrition || disease_path == /datum/disease/stomach_perforation) && !tianguan_requires_regular_food(src))
		return FALSE
	if(tianguan_get_disease(src, disease_path))
		return FALSE
	var/datum/disease/new_disease = new disease_path()
	if(!ForceContractDisease(new_disease, make_copy = FALSE, del_on_fail = TRUE))
		return FALSE
	return TRUE

/// Called once per living human Life tick.
/mob/living/carbon/human/proc/handle_tianguan_food_health(seconds_per_tick)
	if(QDELETED(src) || stat == DEAD || HAS_TRAIT(src, TRAIT_NOHUNGER))
		return
	if(!tianguan_food_player_online(src))
		if(tianguan_has_player_owner)
			var/pause_delta = seconds_per_tick * (1 SECONDS)
			if(!isnull(tianguan_last_food_at))
				tianguan_last_food_at += pause_delta
			if(!isnull(tianguan_last_handmade_food_at))
				tianguan_last_handmade_food_at += pause_delta
		return
	tianguan_ensure_food_state()
	tianguan_decay_food_fatigue(seconds_per_tick)

	var/requires_regular_food = tianguan_requires_regular_food(src)
	var/datum/disease/malnutrition/malnutrition = tianguan_get_disease(src, /datum/disease/malnutrition)
	var/time_based_grace = tianguan_warm_donkpocket_grace_used ? TIANGUAN_MALNUTRITION_WARM_DONKPOCKET_TIME_BASED_GRACE : TIANGUAN_MALNUTRITION_TIME_BASED_GRACE
	var/since_proper_meal = world.time - tianguan_last_handmade_food_at
	var/time_based_grace_expired = since_proper_meal >= time_based_grace
	var/fullness_below_onset_threshold = get_fullness(only_consumable = TRUE) < TIANGUAN_MALNUTRITION_ONSET_FULLNESS

	if(!requires_regular_food)
		if(!malnutrition)
			clear_mood_event("tianguan_malnutrition")
			clear_alert("tianguan_malnutrition")
		return

	if(!malnutrition && ((time_based_grace_expired && fullness_below_onset_threshold) || tianguan_caramel_since_handmade >= TIANGUAN_MALNUTRITION_CARAMEL_LIMIT))
		tianguan_caramel_since_handmade = 0
		tianguan_contract_food_disease(/datum/disease/malnutrition)
		malnutrition = tianguan_get_disease(src, /datum/disease/malnutrition)

	if(!malnutrition)
		if(since_proper_meal >= TIANGUAN_MALNUTRITION_WARNING_TIME)
			add_mood_event("tianguan_malnutrition", /datum/mood_event/tianguan_craving_meal)
		else
			clear_mood_event("tianguan_malnutrition")

	if(!tianguan_get_disease(src, /datum/disease/stomach_perforation) && world.time - tianguan_last_food_at >= TIANGUAN_STOMACH_PERFORATION_FASTING_TIME)
		if(get_fullness(only_consumable = TRUE) <= 0 && get_organ_slot(ORGAN_SLOT_STOMACH))
			tianguan_contract_food_disease(/datum/disease/stomach_perforation)

/// Malnutrition: 90 minutes without a proper meal while fullness is below 40%, or 20u caramel since the last proper meal.
/// Only regular food-eating species can contract it. A warm Donk-pocket can once double that meal cycle's grace to three hours.
/datum/disease/malnutrition
	name = "营养不良"
	desc = "长期缺乏正餐营养造成的轻度营养失调。患者面黄肌瘦，容易疲惫、情绪低落且动作变慢。"
	form = "营养状态"
	agent = "长期缺乏正餐营养"
	spread_text = "非传染性"
	cure_text = "食用手工制作食物、品质极好的食物、烤肉/军粮或 5u 营养补充剂，并保持饱食度不低于60%达十分钟"
	severity = DISEASE_SEVERITY_MINOR
	max_stages = 1
	infectivity = 0
	spreading_modifier = 0
	spread_flags = DISEASE_SPREAD_NON_CONTAGIOUS
	visibility_flags = HIDDEN_PANDEMIC | HIDDEN_BOOK
	viable_mobtypes = list(/mob/living/carbon/human)
	infectable_biotypes = MOB_ORGANIC
	bypasses_immunity = TRUE
	disease_flags = NONE
	var/recovery_started_at = 0
	var/applied_drowsiness = FALSE

/datum/disease/malnutrition/proc/sync_feedback(mob/living/carbon/human/human)
	if(!istype(human))
		return
	if(recovery_started_at)
		human.add_mood_event("tianguan_malnutrition", /datum/mood_event/tianguan_malnutrition_recovering)
		human.throw_alert("tianguan_malnutrition", /atom/movable/screen/alert/tianguan_malnutrition_recovering)
	else
		human.add_mood_event("tianguan_malnutrition", /datum/mood_event/tianguan_malnutrition)
		human.throw_alert("tianguan_malnutrition", /atom/movable/screen/alert/tianguan_malnutrition)

/datum/disease/malnutrition/after_add()
	. = ..()
	if(!ishuman(affected_mob))
		return
	var/mob/living/carbon/human/human = affected_mob
	sync_feedback(human)
	to_chat(human, span_warning("你觉得四肢发软、提不起精神……看来得吃顿像样的正餐了。"))

/datum/disease/malnutrition/cure(add_resistance = TRUE)
	if(ishuman(affected_mob))
		var/mob/living/carbon/human/human = affected_mob
		human.tianguan_last_handmade_food_at = world.time
		human.tianguan_caramel_since_handmade = 0
		human.tianguan_warm_donkpocket_grace_used = FALSE
		human.clear_mood_event("tianguan_malnutrition")
		human.clear_alert("tianguan_malnutrition")
	return ..(add_resistance)

/datum/disease/malnutrition/register_disease_signals()
	. = ..()
	if(!affected_mob)
		return
	RegisterSignal(affected_mob, COMSIG_MOB_FIRED_GUN, PROC_REF(on_mob_fired_gun))
	RegisterSignal(affected_mob, COMSIG_ATOM_EXAMINE, PROC_REF(on_examine))

/datum/disease/malnutrition/unregister_disease_signals()
	if(affected_mob)
		UnregisterSignal(affected_mob, list(COMSIG_MOB_FIRED_GUN, COMSIG_ATOM_EXAMINE))
		if(ishuman(affected_mob))
			var/mob/living/carbon/human/human = affected_mob
			human.remove_movespeed_modifier(/datum/movespeed_modifier/tianguan_malnutrition)
			human.clear_mood_event("tianguan_malnutrition")
			human.clear_alert("tianguan_malnutrition")
			if(applied_drowsiness)
				human.remove_status_effect(/datum/status_effect/drowsiness)
				applied_drowsiness = FALSE
	return ..()

/datum/disease/malnutrition/get_cure_text_for_display()
	if(recovery_started_at)
		var/remaining = max(0, TIANGUAN_MALNUTRITION_RECOVERY_TIME - (world.time - recovery_started_at))
		return "正在缓解：保持饱食度不低于60%，还需[DisplayTimeText(remaining)]"
	return cure_text

/datum/disease/malnutrition/stage_act(seconds_per_tick)
	if(!ishuman(affected_mob))
		cure(add_resistance = FALSE)
		return
	var/mob/living/carbon/human/human = affected_mob
	if(!tianguan_requires_regular_food(human))
		cure(add_resistance = FALSE)
		return

	if(!tianguan_food_player_online(human))
		var/pause_delta = seconds_per_tick * (1 SECONDS)
		if(recovery_started_at)
			recovery_started_at += pause_delta
		human.remove_movespeed_modifier(/datum/movespeed_modifier/tianguan_malnutrition)
		if(applied_drowsiness)
			human.remove_status_effect(/datum/status_effect/drowsiness)
			applied_drowsiness = FALSE
		return

	if(recovery_started_at)
		if(human.get_fullness(only_consumable = TRUE) < TIANGUAN_MALNUTRITION_RECOVERY_FULLNESS)
			recovery_started_at = 0
			sync_feedback(human)
			to_chat(human, span_warning("饱腹感跌破了所需的水平，你的营养不良症状又回来了。"))
		else if(world.time - recovery_started_at >= TIANGUAN_MALNUTRITION_RECOVERY_TIME)
			to_chat(human, span_notice("你的营养不良痊愈了。"))
			cure(add_resistance = FALSE)
			return

	sync_feedback(human)

	if(recovery_started_at)
		human.remove_movespeed_modifier(/datum/movespeed_modifier/tianguan_malnutrition)
		if(applied_drowsiness)
			human.remove_status_effect(/datum/status_effect/drowsiness)
			applied_drowsiness = FALSE
		return

	human.add_movespeed_modifier(/datum/movespeed_modifier/tianguan_malnutrition)
	if(!human.has_status_effect(/datum/status_effect/drowsiness))
		human.apply_status_effect(/datum/status_effect/drowsiness, 12 SECONDS)
		applied_drowsiness = TRUE

/datum/disease/malnutrition/proc/on_mob_fired_gun(mob/user, obj/item/gun/gun_fired, target, params, zone_override, list/bonus_spread_values)
	SIGNAL_HANDLER
	if(!tianguan_food_player_online(user) || !tianguan_malnutrition_symptomatic(affected_mob) || !istype(gun_fired))
		return
	var/fatigue_spread = max(2, round(gun_fired.spread * 0.15))
	bonus_spread_values[MIN_BONUS_SPREAD_INDEX] += fatigue_spread
	bonus_spread_values[MAX_BONUS_SPREAD_INDEX] += fatigue_spread * 2

/datum/disease/malnutrition/proc/on_examine(datum/source, mob/user, list/examine_list)
	SIGNAL_HANDLER
	examine_list += span_notice("看上去面黄肌瘦。")

/// Stomach perforation: 30 minutes without food while completely empty.
/datum/disease/stomach_perforation
	name = "胃穿孔"
	desc = "长期空腹造成的胃壁穿孔性病变。伴随剧烈腹痛和严重耐力透支，未及时治疗会导致胃器质性衰竭。"
	form = "消化系统疾病"
	agent = "长时间空腹与胃壁穿孔"
	spread_text = "非传染性"
	cure_text = "卧床休息（躺卧在床或休眠舱内）并进食；未治疗超过五分钟后胃耐久会持续下降"
	severity = DISEASE_SEVERITY_DANGEROUS
	max_stages = 1
	infectivity = 0
	spreading_modifier = 0
	spread_flags = DISEASE_SPREAD_NON_CONTAGIOUS
	visibility_flags = HIDDEN_PANDEMIC | HIDDEN_BOOK
	viable_mobtypes = list(/mob/living/carbon/human)
	infectable_biotypes = MOB_ORGANIC
	bypasses_immunity = TRUE
	disease_flags = NONE
	var/onset_at = 0
	var/food_treatment = FALSE
	var/treatment_started_at = 0
	var/next_pain_message = 0

/datum/disease/stomach_perforation/after_add()
	. = ..()
	onset_at = world.time
	next_pain_message = world.time + 10 SECONDS
	if(ishuman(affected_mob))
		var/mob/living/carbon/human/human = affected_mob
		human.add_mood_event("tianguan_stomach_perforation", /datum/mood_event/tianguan_stomach_perforation)
		human.throw_alert("tianguan_stomach_perforation", /atom/movable/screen/alert/tianguan_stomach_perforation)
		to_chat(human, span_userdanger("你的胃部传来一阵撕裂般的剧痛！"))

/datum/disease/stomach_perforation/unregister_disease_signals()
	if(ishuman(affected_mob))
		var/mob/living/carbon/human/human = affected_mob
		human.clear_mood_event("tianguan_stomach_perforation")
		human.clear_alert("tianguan_stomach_perforation")
	return ..()

/datum/disease/stomach_perforation/cure(add_resistance = TRUE)
	if(ishuman(affected_mob))
		var/mob/living/carbon/human/human = affected_mob
		human.tianguan_last_food_at = world.time
		human.clear_mood_event("tianguan_stomach_perforation")
		human.clear_alert("tianguan_stomach_perforation")
		if(human.staminaloss > 0)
			human.set_stamina_loss(0, updating_stamina = TRUE, forced = TRUE)
	return ..(add_resistance)

/datum/disease/stomach_perforation/get_cure_text_for_display()
	if(!ishuman(affected_mob))
		return cure_text
	var/mob/living/carbon/human/human = affected_mob
	var/obj/item/organ/stomach/stomach = human.get_organ_slot(ORGAN_SLOT_STOMACH)
	if(!istype(stomach))
		return cure_text
	var/durability = round(100 * (stomach.maxHealth - stomach.damage) / stomach.maxHealth)
	if(treatment_started_at)
		var/remaining = max(0, TIANGUAN_STOMACH_PERFORATION_TREATMENT_TIME - (world.time - treatment_started_at))
		return "正在治疗：胃耐久[durability]%，继续卧床并保持进食，还需[DisplayTimeText(remaining)]"
	return "胃耐久[durability]%。卧床休息（躺卧在床或休眠舱内）并进食；未治疗超过五分钟后胃耐久会持续下降至0"

/datum/disease/stomach_perforation/stage_act(seconds_per_tick)
	if(!ishuman(affected_mob))
		cure(add_resistance = FALSE)
		return
	var/mob/living/carbon/human/human = affected_mob
	if(!tianguan_requires_regular_food(human))
		cure(add_resistance = FALSE)
		return
	if(!tianguan_food_player_online(human))
		var/pause_delta = seconds_per_tick * (1 SECONDS)
		onset_at += pause_delta
		if(treatment_started_at)
			treatment_started_at += pause_delta
		next_pain_message += pause_delta
		return
	var/obj/item/organ/stomach/stomach = human.get_organ_slot(ORGAN_SLOT_STOMACH)
	if(!istype(stomach))
		cure(add_resistance = FALSE)
		return

	var/in_bed = istype(human.loc, /obj/machinery/sleeper) || (human.body_position == LYING_DOWN && (istype(human.buckled, /obj/structure/bed) || (locate(/obj/structure/bed) in get_turf(human))))
	if(food_treatment && in_bed)
		if(!treatment_started_at)
			treatment_started_at = world.time
			to_chat(human, span_notice("你在床上好好休息并吃了东西，胃部的疼痛开始缓和。"))
		if(stomach.damage > 0)
			stomach.apply_organ_damage(-TIANGUAN_STOMACH_PERFORATION_HEAL_PER_SECOND * seconds_per_tick)
		if(world.time - treatment_started_at >= TIANGUAN_STOMACH_PERFORATION_TREATMENT_TIME)
			if(stomach.damage > 0)
				stomach.set_organ_damage(0)
			to_chat(human, span_notice("充分的卧床休息和进食让你的胃逐渐愈合了。"))
			cure(add_resistance = FALSE)
			return
	else
		if(treatment_started_at)
			to_chat(human, span_warning("你停止了卧床治疗，穿孔的胃部又疼了起来。"))
		treatment_started_at = 0
		if(human.get_fullness(only_consumable = TRUE) <= 0)
			food_treatment = FALSE

		// Keep stamina severely drained without triggering permanent stamcrit incapacitation softlock.
		if(human.staminaloss < TIANGUAN_STOMACH_PERFORATION_STAMINA_FLOOR)
			human.set_stamina_loss(TIANGUAN_STOMACH_PERFORATION_STAMINA_FLOOR, updating_stamina = TRUE, forced = TRUE)
		human.set_jitter_if_lower(8 SECONDS)
		human.set_eye_blur_if_lower(3 SECONDS)
		if(world.time >= next_pain_message)
			next_pain_message = world.time + rand(10 SECONDS, 20 SECONDS)
			human.visible_message(span_danger("[human]痛苦地弯下腰，死死按住腹部。"), span_userdanger("你的胃像被刀割一样剧痛！"))
			if(prob(35))
				human.emote("scream")

	if(!treatment_started_at && world.time - onset_at >= TIANGUAN_STOMACH_PERFORATION_UNTREATED_TIME)
		if(stomach.damage < stomach.maxHealth)
			stomach.apply_organ_damage(TIANGUAN_STOMACH_PERFORATION_DAMAGE_PER_SECOND * seconds_per_tick)

/// Complete nutritional substitute for handmade food; used to prevent and treat malnutrition.
/datum/reagent/consumable/nutrition_supplement
	name = "营养补充剂"
	description = "由糖、营养与维生素加热调制而成的均衡补剂，在缺乏现做餐食时可替代手工制作食物。"
	color = "#e7b85a"
	taste_description = "微甜的维生素"
	nutriment_factor = 15
	chemical_flags = REAGENT_CAN_BE_SYNTHESIZED

/datum/reagent/consumable/nutrition_supplement/expose_mob(mob/living/exposed_mob, methods = TOUCH, reac_volume)
	. = ..()
	if((methods & (INGEST | INJECT)) && ishuman(exposed_mob))
		var/mob/living/carbon/human/human = exposed_mob
		human.tianguan_record_supplement_ingested(reac_volume)

/datum/chemical_reaction/tianguan_nutrition_supplement
	results = list(/datum/reagent/consumable/nutrition_supplement = 3)
	required_reagents = list(
		/datum/reagent/consumable/sugar = 1,
		/datum/reagent/consumable/nutriment = 1,
		/datum/reagent/consumable/nutriment/vitamin = 1,
	)
	required_container = /obj/item/reagent_containers/cup
	required_container_accepts_subtypes = TRUE
	mob_react = FALSE
	required_temp = 370
	optimal_temp = 380
	overheat_temp = 600
	reaction_tags = REACTION_TAG_EASY | REACTION_TAG_OTHER
	mix_message = "糖、营养和维生素在加热后融合成了淡金色的营养补充剂。"

#undef TIANGUAN_MALNUTRITION_WARNING_TIME
#undef TIANGUAN_MALNUTRITION_TIME_BASED_GRACE
#undef TIANGUAN_MALNUTRITION_WARM_DONKPOCKET_TIME_BASED_GRACE
#undef TIANGUAN_MALNUTRITION_ONSET_FULLNESS
#undef TIANGUAN_MALNUTRITION_CARAMEL_LIMIT
#undef TIANGUAN_MALNUTRITION_RECOVERY_TIME
#undef TIANGUAN_MALNUTRITION_RECOVERY_FULLNESS
#undef TIANGUAN_MALNUTRITION_SLOWDOWN
#undef TIANGUAN_STOMACH_PERFORATION_FASTING_TIME
#undef TIANGUAN_STOMACH_PERFORATION_UNTREATED_TIME
#undef TIANGUAN_STOMACH_PERFORATION_TREATMENT_TIME
#undef TIANGUAN_STOMACH_PERFORATION_DAMAGE_PER_SECOND
#undef TIANGUAN_STOMACH_PERFORATION_HEAL_PER_SECOND
#undef TIANGUAN_STOMACH_PERFORATION_STAMINA_FLOOR
#undef TIANGUAN_FOOD_FATIGUE_LIMIT
#undef TIANGUAN_FOOD_FATIGUE_GAIN_PER_MEAL
#undef TIANGUAN_FOOD_FATIGUE_DECAY_PER_SECOND
#undef TIANGUAN_NUTRITION_SUPPLEMENT_MIN_DOSE
#undef TIANGUAN_NUTRITION_SUPPLEMENT_NOTICE_COOLDOWN
