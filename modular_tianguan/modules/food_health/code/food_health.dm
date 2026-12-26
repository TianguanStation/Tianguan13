// Nutrition-related conditions and food fatigue.

#define TIANGUAN_MALNUTRITION_HANDMADE_GRACE (30 MINUTES)
#define TIANGUAN_MALNUTRITION_CARAMEL_LIMIT 20
#define TIANGUAN_MALNUTRITION_RECOVERY_TIME (10 MINUTES)
#define TIANGUAN_MALNUTRITION_RECOVERY_FULLNESS (NUTRITION_LEVEL_FAT * 0.6)
#define TIANGUAN_MALNUTRITION_SLOWDOWN 0.3
#define TIANGUAN_MALNUTRITION_WEAPON_DROP_INTERVAL (3 SECONDS)
#define TIANGUAN_MALNUTRITION_WEAPON_DROP_CHANCE 10

#define TIANGUAN_STOMACH_PERFORATION_FASTING_TIME (30 MINUTES)
#define TIANGUAN_STOMACH_PERFORATION_UNTREATED_TIME (5 MINUTES)
#define TIANGUAN_STOMACH_PERFORATION_TREATMENT_TIME (5 MINUTES)
#define TIANGUAN_STOMACH_PERFORATION_DAMAGE_PER_SECOND 1
#define TIANGUAN_STOMACH_PERFORATION_HEAL_PER_SECOND (100 / (TIANGUAN_STOMACH_PERFORATION_TREATMENT_TIME / (1 SECONDS)))

#define TIANGUAN_FOOD_FATIGUE_LIMIT 100
#define TIANGUAN_FOOD_FATIGUE_GAIN_PER_MEAL 30
#define TIANGUAN_FOOD_FATIGUE_DECAY_PER_SECOND 0.05

/datum/movespeed_modifier/tianguan_malnutrition
	multiplicative_slowdown = TIANGUAN_MALNUTRITION_SLOWDOWN

/mob/living/carbon/human
	/// Last time this person ate a handmade food item or took a nutrition supplement.
	var/tianguan_last_handmade_food_at
	/// Tick on which a handmade bite was actually counted, to ignore caramel contained in it.
	var/tianguan_last_handmade_bite_at = -1
	/// Last time this person ate or drank anything.
	var/tianguan_last_food_at
	/// Caramel volume ingested since the last handmade meal.
	var/tianguan_caramel_since_handmade = 0
	/// Food typepath -> accumulated fatigue (0 to TIANGUAN_FOOD_FATIGUE_LIMIT).
	var/list/tianguan_food_fatigue
	var/tianguan_food_signals_registered = FALSE
#ifdef UNIT_TESTS
	/// Lets unit tests exercise player-online behavior without a real client connection.
	var/tianguan_unit_test_online = FALSE
#endif

/// Food processing is paused for player-owned humans while they are logged out.
/proc/tianguan_food_player_online(mob/living/target)
	if(!istype(target))
		return FALSE
#ifdef UNIT_TESTS
	if(ishuman(target))
		var/mob/living/carbon/human/human_target = target
		if(human_target.tianguan_unit_test_online)
			return TRUE
#endif
	return !isnull(target.client)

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
	return !isnull(malnutrition) && !malnutrition.recovery_started_at && tianguan_food_player_online(target)

/proc/tianguan_is_weapon(obj/item/item)
	if(!istype(item))
		return FALSE
	return istype(item, /obj/item/gun) || istype(item, /obj/item/melee) || item.force > 0

/mob/living/carbon/human/proc/tianguan_ensure_food_state()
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

/mob/living/carbon/human/proc/tianguan_on_eat_food(datum/source, atom/consumed, foodtypes)
	SIGNAL_HANDLER
	if(HAS_TRAIT(src, TRAIT_NOHUNGER) || stat == DEAD)
		return
	tianguan_ensure_food_state()
	tianguan_last_food_at = world.time

	var/is_handmade = HAS_TRAIT(consumed, TRAIT_HANDMADE)
	if(is_handmade)
		tianguan_last_handmade_food_at = world.time
		tianguan_last_handmade_bite_at = world.time
		tianguan_caramel_since_handmade = 0
		var/datum/disease/malnutrition/malnutrition = tianguan_get_disease(src, /datum/disease/malnutrition)
		if(malnutrition && !malnutrition.recovery_started_at)
			malnutrition.recovery_started_at = world.time
			to_chat(src, span_notice("手工制作的食物让你的身体舒缓了一些，营养不良开始缓解。"))

	var/datum/disease/stomach_perforation/perforation = tianguan_get_disease(src, /datum/disease/stomach_perforation)
	if(perforation)
		perforation.food_treatment = TRUE

	if(!istype(consumed, /obj/item/food))
		return
	var/datum/component/edible/edible = IS_EDIBLE(consumed)
	if(!edible || !consumed.reagents)
		return
	tianguan_record_food_fatigue(consumed, edible)

/mob/living/carbon/human/proc/tianguan_record_food_fatigue(obj/item/food/food, datum/component/edible/edible)
	var/fraction = clamp(edible.bite_consumption / max(food.reagents.total_volume, 1), 0, 1)
	var/complexity = clamp(edible.get_recipe_complexity(), FOOD_COMPLEXITY_0, FOOD_COMPLEXITY_5)
	if(!complexity)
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
	if(HAS_TRAIT(src, TRAIT_NOHUNGER) || stat == DEAD || amount <= 0)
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

/// A nutrition supplement substitutes for handmade food for malnutrition prevention and recovery.
/mob/living/carbon/human/proc/tianguan_record_supplement_ingested(amount)
	if(HAS_TRAIT(src, TRAIT_NOHUNGER) || stat == DEAD || amount <= 0)
		return
	tianguan_ensure_food_state()
	tianguan_last_handmade_food_at = world.time
	tianguan_caramel_since_handmade = 0
	var/datum/disease/malnutrition/malnutrition = tianguan_get_disease(src, /datum/disease/malnutrition)
	if(malnutrition && !malnutrition.recovery_started_at)
		malnutrition.recovery_started_at = world.time
		to_chat(src, span_notice("营养补充剂替代了手工食物，你的营养不良开始缓解。"))
	else
		to_chat(src, span_notice("营养补充剂补足了你所需的营养。"))

/mob/living/carbon/human/proc/tianguan_contract_food_disease(disease_path)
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
		var/pause_delta = seconds_per_tick * (1 SECONDS)
		if(!isnull(tianguan_last_food_at))
			tianguan_last_food_at += pause_delta
		if(!isnull(tianguan_last_handmade_food_at))
			tianguan_last_handmade_food_at += pause_delta
		return
	tianguan_ensure_food_state()
	tianguan_decay_food_fatigue(seconds_per_tick)

	var/datum/disease/malnutrition/malnutrition = tianguan_get_disease(src, /datum/disease/malnutrition)
	if(!malnutrition && (world.time - tianguan_last_handmade_food_at >= TIANGUAN_MALNUTRITION_HANDMADE_GRACE || tianguan_caramel_since_handmade >= TIANGUAN_MALNUTRITION_CARAMEL_LIMIT))
		tianguan_caramel_since_handmade = 0
		tianguan_contract_food_disease(/datum/disease/malnutrition)

	if(!tianguan_get_disease(src, /datum/disease/stomach_perforation) && world.time - tianguan_last_food_at >= TIANGUAN_STOMACH_PERFORATION_FASTING_TIME)
		if(get_fullness(only_consumable = TRUE) <= 0 && get_organ_slot(ORGAN_SLOT_STOMACH))
			tianguan_contract_food_disease(/datum/disease/stomach_perforation)

/// Malnutrition: 30 minutes without handmade food, or 20u caramel since the last handmade food.
/datum/disease/malnutrition
	name = "营养不良"
	desc = "长期缺乏手工制作食物造成的营养失调。患者面黄肌瘦，容易嗜睡、疲惫，开门或持械时可能因虚弱而失手。"
	form = "营养性疾病"
	agent = "长期缺乏手工制作食物"
	spread_text = "非传染性"
	cure_text = "食用手工制作食物，并保持饱食度不低于60%达十分钟"
	severity = DISEASE_SEVERITY_MEDIUM
	max_stages = 1
	infectivity = 0
	spreading_modifier = 0
	spread_flags = DISEASE_SPREAD_NON_CONTAGIOUS
	viable_mobtypes = list(/mob/living/carbon/human)
	infectable_biotypes = MOB_ORGANIC
	bypasses_immunity = TRUE
	disease_flags = NONE
	var/recovery_started_at = 0
	var/next_weapon_drop_check = 0

/datum/disease/malnutrition/after_add()
	. = ..()
	if(!ishuman(affected_mob))
		return
	var/mob/living/carbon/human/human = affected_mob
	next_weapon_drop_check = world.time + TIANGUAN_MALNUTRITION_WEAPON_DROP_INTERVAL
	to_chat(human, span_warning("你觉得四肢发软、提不起精神……"))

/datum/disease/malnutrition/register_disease_signals()
	. = ..()
	if(!affected_mob)
		return
	RegisterSignal(affected_mob, COMSIG_MOB_FIRED_GUN, PROC_REF(on_mob_fired_gun))
	RegisterSignals(affected_mob, list(COMSIG_MOB_OPENED_DOOR, COMSIG_MOB_OPENED_AIRLOCK), PROC_REF(on_opened_door))
	RegisterSignal(affected_mob, COMSIG_ATOM_EXAMINE, PROC_REF(on_examine))

/datum/disease/malnutrition/unregister_disease_signals()
	if(affected_mob)
		UnregisterSignal(affected_mob, list(COMSIG_MOB_FIRED_GUN, COMSIG_MOB_OPENED_DOOR, COMSIG_MOB_OPENED_AIRLOCK, COMSIG_ATOM_EXAMINE))
		if(ishuman(affected_mob))
			var/mob/living/carbon/human/human = affected_mob
			human.remove_movespeed_modifier(/datum/movespeed_modifier/tianguan_malnutrition)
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
	if(HAS_TRAIT(human, TRAIT_NOHUNGER))
		cure(add_resistance = FALSE)
		return

	if(!tianguan_food_player_online(human))
		var/pause_delta = seconds_per_tick * (1 SECONDS)
		if(recovery_started_at)
			recovery_started_at += pause_delta
		next_weapon_drop_check += pause_delta
		human.remove_movespeed_modifier(/datum/movespeed_modifier/tianguan_malnutrition)
		human.remove_status_effect(/datum/status_effect/drowsiness)
		return

	if(recovery_started_at)
		if(human.get_fullness(only_consumable = TRUE) < TIANGUAN_MALNUTRITION_RECOVERY_FULLNESS)
			recovery_started_at = 0
			to_chat(human, span_warning("饱腹感跌破了所需的水平，你的营养不良症状又回来了。"))
		else if(world.time - recovery_started_at >= TIANGUAN_MALNUTRITION_RECOVERY_TIME)
			to_chat(human, span_notice("你的营养不良痊愈了。"))
			cure(add_resistance = FALSE)
			return

	if(recovery_started_at)
		human.remove_movespeed_modifier(/datum/movespeed_modifier/tianguan_malnutrition)
		return

	human.add_movespeed_modifier(/datum/movespeed_modifier/tianguan_malnutrition)
	if(!human.has_status_effect(/datum/status_effect/drowsiness))
		human.apply_status_effect(/datum/status_effect/drowsiness, 12 SECONDS)

	if(world.time >= next_weapon_drop_check)
		next_weapon_drop_check = world.time + TIANGUAN_MALNUTRITION_WEAPON_DROP_INTERVAL
		if(prob(TIANGUAN_MALNUTRITION_WEAPON_DROP_CHANCE))
			var/list/weapons = list()
			for(var/obj/item/held_item as anything in human.held_items)
				if(held_item && tianguan_is_weapon(held_item))
					weapons += held_item
			if(length(weapons))
				var/obj/item/dropped_weapon = pick(weapons)
				human.dropItemToGround(dropped_weapon, TRUE)
				to_chat(human, span_warning("你的手臂一阵酸软，失手丢下了[dropped_weapon.name]。"))

/datum/disease/malnutrition/proc/on_mob_fired_gun(mob/user, obj/item/gun/gun_fired, target, params, zone_override, list/bonus_spread_values)
	SIGNAL_HANDLER
	if(!tianguan_food_player_online(user) || !tianguan_malnutrition_symptomatic(affected_mob) || !istype(gun_fired))
		return
	var/fatigue_spread = max(4, round(gun_fired.spread * 0.3))
	bonus_spread_values[MIN_BONUS_SPREAD_INDEX] += fatigue_spread
	bonus_spread_values[MAX_BONUS_SPREAD_INDEX] += fatigue_spread * 2

/datum/disease/malnutrition/proc/on_opened_door(mob/living/source, forced)
	SIGNAL_HANDLER
	if(!tianguan_food_player_online(source) || source != affected_mob || !tianguan_malnutrition_symptomatic(source))
		return
	if(source.body_position != STANDING_UP || source.IsKnockdown())
		return
	if(!prob(20))
		return
	source.visible_message(
		span_warning("[source]双腿一软，虚弱地瘫倒在门边。"),
		span_userdanger("你眼前发黑，双腿一软，虚弱地倒在了地上。"),
	)
	source.Knockdown(2 SECONDS, ignore_canstun = TRUE)

/datum/disease/malnutrition/proc/on_examine(datum/source, mob/user, list/examine_list)
	SIGNAL_HANDLER
	examine_list += span_notice("看上去面黄肌瘦。")

/// Stomach perforation: 30 minutes without food while completely empty.
/datum/disease/stomach_perforation
	name = "胃穿孔"
	desc = "长期空腹造成的胃壁穿孔性病变。伴随剧烈腹痛和耐力耗竭，未及时治疗会导致胃器质性衰竭。"
	form = "消化系统疾病"
	agent = "长时间空腹与胃壁穿孔"
	spread_text = "非传染性"
	cure_text = "卧床休息并进食；未治疗超过五分钟后胃耐久会持续下降"
	severity = DISEASE_SEVERITY_DANGEROUS
	max_stages = 1
	infectivity = 0
	spreading_modifier = 0
	spread_flags = DISEASE_SPREAD_NON_CONTAGIOUS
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
		to_chat(affected_mob, span_userdanger("你的胃部传来一阵撕裂般的剧痛！"))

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
	return "胃耐久[durability]%。卧床休息并进食；未治疗超过五分钟后胃耐久会持续下降至0"

/datum/disease/stomach_perforation/stage_act(seconds_per_tick)
	if(!ishuman(affected_mob))
		cure(add_resistance = FALSE)
		return
	var/mob/living/carbon/human/human = affected_mob
	if(HAS_TRAIT(human, TRAIT_NOHUNGER))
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

	human.set_stamina_loss(human.max_stamina, updating_stamina = TRUE, forced = TRUE)
	human.set_jitter_if_lower(8 SECONDS)
	human.set_eye_blur_if_lower(3 SECONDS)
	if(world.time >= next_pain_message)
		next_pain_message = world.time + rand(10 SECONDS, 20 SECONDS)
		human.visible_message(span_danger("[human]痛苦地弯下腰，死死按住腹部。"), span_userdanger("你的胃像被刀割一样剧痛！"))
		if(prob(35))
			human.emote("scream")

	var/in_bed = human.body_position == LYING_DOWN && istype(human.buckled, /obj/structure/bed)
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

	if(!treatment_started_at && world.time - onset_at >= TIANGUAN_STOMACH_PERFORATION_UNTREATED_TIME)
		if(stomach.damage < stomach.maxHealth)
			stomach.apply_organ_damage(TIANGUAN_STOMACH_PERFORATION_DAMAGE_PER_SECOND * seconds_per_tick)

/// Complete nutritional substitute for handmade food; used to prevent and treat malnutrition.
/datum/reagent/consumable/nutrition_supplement
	name = "营养补充剂"
	description = "A balanced blend of sugar, nutrients, and vitamins. It can stand in for a handmade meal when fresh food is unavailable."
	color = "#e7b85a"
	taste_description = "sweet vitamins"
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
	reaction_tags = REACTION_TAG_EASY | REACTION_TAG_OTHER
	mix_message = "The sugar, nutrients, and vitamins blend into a pale golden nutritional supplement."

/// Called from the human Life loop so food timers always run while a player is alive.
/mob/living/carbon/human/proc/tianguan_tick_food_health(seconds_per_tick)
	handle_tianguan_food_health(seconds_per_tick)

#undef TIANGUAN_MALNUTRITION_HANDMADE_GRACE
#undef TIANGUAN_MALNUTRITION_CARAMEL_LIMIT
#undef TIANGUAN_MALNUTRITION_RECOVERY_TIME
#undef TIANGUAN_MALNUTRITION_RECOVERY_FULLNESS
#undef TIANGUAN_MALNUTRITION_SLOWDOWN
#undef TIANGUAN_MALNUTRITION_WEAPON_DROP_INTERVAL
#undef TIANGUAN_MALNUTRITION_WEAPON_DROP_CHANCE
#undef TIANGUAN_STOMACH_PERFORATION_FASTING_TIME
#undef TIANGUAN_STOMACH_PERFORATION_UNTREATED_TIME
#undef TIANGUAN_STOMACH_PERFORATION_TREATMENT_TIME
#undef TIANGUAN_STOMACH_PERFORATION_DAMAGE_PER_SECOND
#undef TIANGUAN_STOMACH_PERFORATION_HEAL_PER_SECOND
#undef TIANGUAN_FOOD_FATIGUE_LIMIT
#undef TIANGUAN_FOOD_FATIGUE_GAIN_PER_MEAL
#undef TIANGUAN_FOOD_FATIGUE_DECAY_PER_SECOND
