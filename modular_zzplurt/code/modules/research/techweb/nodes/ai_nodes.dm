/// Remove robocop module from AI research node
/datum/techweb_node/ai/New()
	. = ..()
	unlocked_designs -= /datum/design/board/robocop_module


/// Keep the disabled design out of the research registry.
/datum/design/board/robocop_module
	abstract_type = /datum/design/board/robocop_module
