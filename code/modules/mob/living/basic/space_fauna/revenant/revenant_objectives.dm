/datum/objective/revenant

/datum/objective/revenant/New()
	target_amount = rand(350, 600)
	explanation_text = LANG("manual.obj2_revenant_essence", list(target_amount))
	return ..()

/datum/objective/revenant/check_completion()
	if(!isrevenant(owner.current))
		return FALSE
	var/mob/living/basic/revenant/owner_mob = owner.current
	if(QDELETED(owner_mob) || owner_mob.stat == DEAD)
		return FALSE
	var/essence_stolen = owner_mob.essence_accumulated
	return essence_stolen >= target_amount

/datum/objective/revenant_fluff

/datum/objective/revenant_fluff/New()
	var/list/explanation_texts = list(
		LANG("manual.obj2_revenant_fluff_1", null),
		LANG("manual.obj2_revenant_fluff_2", null),
		LANG("manual.obj2_revenant_fluff_3", null),
		LANG("manual.obj2_revenant_fluff_4", null),
		LANG("manual.obj2_revenant_fluff_5", null),
		LANG("manual.obj2_revenant_fluff_6", null),
		LANG("manual.obj2_revenant_fluff_7", null),
		LANG("manual.obj2_revenant_fluff_8", null),
		LANG("manual.obj2_revenant_fluff_9", null),
	)
	if(SSjob.assigned_captain)
		explanation_texts += LANG("manual.obj2_revenant_fluff_captain", null)
	var/datum/job/clown/clown_job = SSjob.get_job(JOB_CLOWN)
	if(clown_job.current_positions)
		explanation_texts += LANG("manual.obj2_revenant_fluff_clown", null)
	explanation_text = pick(explanation_texts)
	return ..()

/datum/objective/revenant_fluff/check_completion()
	return TRUE
