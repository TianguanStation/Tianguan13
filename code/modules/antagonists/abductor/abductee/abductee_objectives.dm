/datum/objective/abductee
	completed = 1

/datum/objective/abductee/random

/datum/objective/abductee/random/New()
	explanation_text = lang_reverse_text(pick(world.file2list("strings/abductee_objectives.txt")))

/datum/objective/abductee/steal
	explanation_text = "Steal all"

/datum/objective/abductee/steal/New()
	explanation_text = pick(list(
		LANG("manual.obj2_abductee_steal_pets", null),
		LANG("manual.obj2_abductee_steal_lights", null),
		LANG("manual.obj2_abductee_steal_monkeys", null),
		LANG("manual.obj2_abductee_steal_fruits", null),
		LANG("manual.obj2_abductee_steal_shoes", null),
		LANG("manual.obj2_abductee_steal_soap", null),
		LANG("manual.obj2_abductee_steal_weapons", null),
		LANG("manual.obj2_abductee_steal_computers", null),
		LANG("manual.obj2_abductee_steal_organs", null),
	))

/datum/objective/abductee/paint
	explanation_text = "The station is hideous. You must color it all"

/datum/objective/abductee/paint/New()
	explanation_text = pick(list(
		LANG("manual.obj2_abductee_paint_red", null),
		LANG("manual.obj2_abductee_paint_blue", null),
		LANG("manual.obj2_abductee_paint_green", null),
		LANG("manual.obj2_abductee_paint_yellow", null),
		LANG("manual.obj2_abductee_paint_orange", null),
		LANG("manual.obj2_abductee_paint_purple", null),
		LANG("manual.obj2_abductee_paint_black", null),
		LANG("manual.obj2_abductee_paint_rainbows", null),
		LANG("manual.obj2_abductee_paint_blood", null),
	))

/datum/objective/abductee/speech
	explanation_text = "Your brain is broken... you can only communicate in"

/datum/objective/abductee/speech/New()
	explanation_text = pick(list(
		LANG("manual.obj2_abductee_speech_pantomime", null),
		LANG("manual.obj2_abductee_speech_rhyme", null),
		LANG("manual.obj2_abductee_speech_haiku", null),
		LANG("manual.obj2_abductee_speech_metaphors", null),
		LANG("manual.obj2_abductee_speech_riddles", null),
		LANG("manual.obj2_abductee_speech_literal", null),
		LANG("manual.obj2_abductee_speech_sfx", null),
		LANG("manual.obj2_abductee_speech_jargon", null),
		LANG("manual.obj2_abductee_speech_three_words", null),
	))

/datum/objective/abductee/capture
	explanation_text = "Capture"

/datum/objective/abductee/capture/New()
	var/list/jobs = SSjob.joinable_occupations.Copy()
	for(var/datum/job/job as anything in jobs)
		if(job.current_positions < 1)
			jobs -= job
	if(length(jobs) > 0)
		var/datum/job/target = pick(jobs)
		explanation_text = LANG("manual.obj2_abductee_capture_job", list(lang_localize_job_title(target.title)))
	else
		explanation_text = LANG("manual.obj2_abductee_capture_someone", null)

/datum/objective/abductee/calling/New()
	var/mob/dead/D = pick(GLOB.dead_mob_list)
	if(D)
		explanation_text = LANG("manual.obj2_abductee_calling", list(D, D.p_them()))

/datum/objective/abductee/forbiddennumber

/datum/objective/abductee/forbiddennumber/New()
	var/number = rand(2,10)
	explanation_text = LANG("manual.obj2_abductee_forbiddennumber", list(number))
