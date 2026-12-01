// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
/datum/element/art
	element_flags = ELEMENT_BESPOKE | ELEMENT_DETACH_ON_HOST_DESTROY // Detach for turfs
	argument_hash_start_idx = 2
	var/impressiveness = 0

/datum/element/art/Attach(datum/target, impress)
	. = ..()
	if(!isatom(target) || isarea(target))
		return ELEMENT_INCOMPATIBLE
	impressiveness = impress
	RegisterSignal(target, COMSIG_ATOM_EXAMINE, PROC_REF(on_examine))

/datum/element/art/Detach(datum/target)
	UnregisterSignal(target, COMSIG_ATOM_EXAMINE)
	return ..()

/datum/element/art/proc/apply_moodlet(atom/source, mob/living/user, impress)
	SIGNAL_HANDLER

	var/msg
	switch(impress)
		if(GREAT_ART to INFINITY)
			user.add_mood_event("artgreat", /datum/mood_event/artgreat)
			msg = LANG("manual.art_rank_excellent", list(LANG(pick("manual.art_masterpiece_1", "manual.art_masterpiece_2"), null), LANG(pick("manual.art_excellent_1", "manual.art_excellent_2", "manual.art_excellent_3", "manual.art_excellent_4"), null)))
		if (GOOD_ART to GREAT_ART)
			user.add_mood_event("artgood", /datum/mood_event/artgood)
			msg = LANG("manual.art_rank_good", list(source.p_Theyre(), LANG(pick("manual.art_good_1", "manual.art_good_2", "manual.art_good_3"), null)))
		if (BAD_ART to GOOD_ART)
			user.add_mood_event("artok", /datum/mood_event/artok)
			msg = LANG("manual.art_rank_middling", list(source.p_Theyre()))
		if (0 to BAD_ART)
			user.add_mood_event("artbad", /datum/mood_event/artbad)
			msg = LANG("manual.art_rank_bad", list(source.p_they(), source.p_s()))

	user.visible_message(span_notice(LANG("datum.73935422446989eb", list(user, source))), \
		span_notice(LANG("datum.1183c7b0e5b30caf", list(source, msg))))

/datum/element/art/proc/on_examine(atom/source, mob/user, list/examine_texts)
	SIGNAL_HANDLER
	if(!isliving(user))
		return
	if(!DOING_INTERACTION_WITH_TARGET(user, source))
		INVOKE_ASYNC(src, PROC_REF(appraise), source, user) //Do not sleep the proc.

/datum/element/art/proc/appraise(atom/source, mob/user)
	to_chat(user, span_notice(LANG("datum.b4636bdf0c0a01e0", list(source))))
	if(!do_after(user, 2 SECONDS, target = source))
		return
	var/mult = 1
	if(source.uses_integrity)
		mult = source.get_integrity() / source.max_integrity
	apply_moodlet(source, user, impressiveness * mult)

/datum/element/art/rev

/datum/element/art/rev/apply_moodlet(atom/source, mob/living/user, impress)
	var/msg
	if(user.mind?.has_antag_datum(/datum/antagonist/rev))
		user.add_mood_event("artgreat", /datum/mood_event/artgreat)
		msg = LANG("manual.art_rank_rev", list(LANG(pick("manual.art_masterpiece_1", "manual.art_masterpiece_2"), null), source.p_theyre(), LANG(pick("manual.art_rev_1", "manual.art_rev_2", "manual.art_rev_3", "manual.art_rev_4"), null)))
	else
		user.add_mood_event("artbad", /datum/mood_event/artbad)
		msg = LANG("manual.art_rank_bad", list(source.p_they(), source.p_s()))

	user.visible_message(span_notice(LANG("datum.31cf3ad174176e19", list(user, source))), \
		span_notice(LANG("datum.eaeec52b303dbcda", list(source, msg))))

/datum/element/art/commoner

/datum/element/art/commoner/apply_moodlet(atom/source, mob/living/user, impress)
	var/msg
	var/list/haters = list()
	for(var/hater_department_type in list(/datum/job_department/security, /datum/job_department/command))
		var/datum/job_department/hater_department = SSjob.get_department_type(hater_department_type)
		if (isnull(hater_department))
			continue
		for(var/datum/job/hater_job as anything in hater_department.department_jobs)
			haters += hater_job.title
	var/datum/job/quartermaster/fucking_quartermaster = SSjob.get_job_type(/datum/job/quartermaster)
	haters += fucking_quartermaster.title

	if(!(user.mind.assigned_role.title in haters))
		user.add_mood_event("artgreat", /datum/mood_event/artgreat)
		msg = LANG("manual.art_rank_common", list(LANG(pick("manual.art_masterpiece_1", "manual.art_masterpiece_2"), null), source.p_theyre(), LANG(pick("manual.art_common_1", "manual.art_common_2", "manual.art_common_3", "manual.art_common_4"), null)))
	else
		user.add_mood_event("artbad", /datum/mood_event/artbad)
		msg = LANG("manual.art_rank_bad", list(source.p_they(), source.p_s()))

	user.visible_message(span_notice(LANG("datum.31cf3ad174176e19", list(user, source))), \
		span_notice(LANG("datum.eaeec52b303dbcda", list(source, msg))))
