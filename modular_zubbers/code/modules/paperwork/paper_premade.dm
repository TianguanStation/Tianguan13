/obj/item/paper/fluff/merge_my_fucking_pr
	default_raw_text = "UH OH"

/obj/item/paper/fluff/merge_my_fucking_pr/Initialize(mapload)

	//I love madlibs.
	//The fallbacks should never roll but you never know.
	var/pr_number = 40000 + (text2num(copytext("\ref[src]",2),16) % 100000) //While scientific notation is funny, it wasn't precise enough
	var/thing_to_remove = LOWER_TEXT(pick_list_replacements(ION_FILE, "ionobjects")) || "Kebab" //2006 called, they want their meme back
	var/obj/machinery/nuclearbomb/selfdestruct/self_destruct = locate() in SSmachines.get_machines_by_type_and_subtypes(/obj/machinery/nuclearbomb/selfdestruct) //Wait, why the fuck are we trying to get the nuke??? Coder backdoor???
	if(self_destruct)
		if(self_destruct.r_code == NUKE_CODE_UNSET)
			self_destruct.r_code = random_nukecode()
			message_admins("Through salt PRs, the self-destruct code was set to \"[self_destruct.r_code]\".")
		if(self_destruct.r_code == pr_number)
			thing_to_remove = "the station's nuclear self-destruct device" //Just made every senior admin shit themselves with this line. 1 in 140,000 chance, by the way.

	var/title = "Removes [capitalize(thing_to_remove)]"
	var/display_title = LANG("manual.w5_pr_title", list(capitalize(thing_to_remove)))
	var/author = "[pick(GLOB.first_names)] [pick(GLOB.last_names)]" || "Joe Momma"
	var/author_dash = replacetextEx(author," ","-")
	var/conversation = pick_list_replacements(HALLUCINATION_FILE, "conversation") || "Fuck off?"
	var/redpill = pick_list_replacements(REDPILL_FILE, "redpill_questions") || "Why not?"
	var/job = replacetextEx(pick_list_replacements(HALLUCINATION_FILE, "people") ,"\\%TARGETNAME","Security") || "Security"
	var/traitor = replacetextEx(pick_list_replacements(HALLUCINATION_FILE, "accusations") ,"\\%TARGETNAME","a griefer") || "a griefer"
	var/location = replacetextEx(pick_list_replacements(HALLUCINATION_FILE, "location") ,"\\%TARGETNAME","dorms") || "dorms"
	var/branch = replacetextEx("[traitor]-[thing_to_remove]-removal"," ","-")
	var/dirty_commits = rand(4,75)

	var/who_needs = LANG(pick("manual.w5_pr_need_rd", "manual.w5_pr_need_sec", "manual.w5_pr_need_we", "manual.w5_pr_need_cc", "manual.w5_pr_need_nt"), null)
	var/remove_from = pick(LANG("manual.w5_pr_from_station", null), LANG("manual.w5_pr_from_crew", null), job, location)
	var/you_think = LANG(pick("manual.w5_pr_think_1", "manual.w5_pr_think_2", "manual.w5_pr_think_3", "manual.w5_pr_think_4", "manual.w5_pr_think_5"), null)
	var/let_me_explain = LANG(pick("manual.w5_pr_explain_1", "manual.w5_pr_explain_2", "manual.w5_pr_explain_3", "manual.w5_pr_explain_4", "manual.w5_pr_explain_5"), null)
	var/when_time = LANG(pick("manual.w5_pr_when_1", "manual.w5_pr_when_2", "manual.w5_pr_when_3", "manual.w5_pr_when_4"), null)
	var/as_while = LANG(pick("manual.w5_pr_as_1", "manual.w5_pr_as_2"), null)
	var/pronoun_subj = LANG(pick("manual.w5_pr_pronoun_he", "manual.w5_pr_pronoun_they"), null)
	var/assault_verb = LANG(pick("manual.w5_pr_verb_1", "manual.w5_pr_verb_2", "manual.w5_pr_verb_3", "manual.w5_pr_verb_4", "manual.w5_pr_verb_5"), null)
	var/assault_target = LANG(pick("manual.w5_pr_target_1", "manual.w5_pr_target_2", "manual.w5_pr_target_3", "manual.w5_pr_target_4"), null)
	var/near_prep = LANG(pick("manual.w5_pr_near_1", "manual.w5_pr_near_2", "manual.w5_pr_near_3"), null)
	var/with_prep = LANG(pick("manual.w5_pr_with_1", "manual.w5_pr_with_2", "manual.w5_pr_with_3"), null)
	var/reaction_phrase = LANG(pick("manual.w5_pr_react_1", "manual.w5_pr_react_2", "manual.w5_pr_react_3", "manual.w5_pr_react_4", "manual.w5_pr_react_5"), null)
	var/ask_verb = LANG(pick("manual.w5_pr_ask_1", "manual.w5_pr_ask_2", "manual.w5_pr_ask_3", "manual.w5_pr_ask_4"), null)
	var/cl_tag = pick("del", "remove", "balance", "fix", "bugfix")

	var/para1 = LANG("manual.w5_pr_para1", list(who_needs, thing_to_remove, remove_from, you_think, conversation, let_me_explain))
	var/sent2a = LANG("manual.w5_pr_sent2a", list(when_time, traitor, as_while, job, pronoun_subj, assault_verb, assault_target, near_prep, location, with_prep, thing_to_remove))
	var/sent2b = LANG("manual.w5_pr_sent2b", list(reaction_phrase, ask_verb))
	default_raw_text = LANG("manual.w5_pr_body", list(display_title, pr_number, author, dirty_commits, author_dash, branch, thing_to_remove, redpill, para1, sent2a, sent2b, cl_tag))

	name = "[initial(name)] - pull request #[pr_number], [title]"

	return ..()
