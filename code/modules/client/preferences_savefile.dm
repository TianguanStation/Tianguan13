// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
/// Placeholder to check against the SAVE_DATA_EMPTY and SAVE_DATA_OBSOLETE values.
/// _Any_ generated save data version will be zero or a positive integer, so it's only necessary to check against this value for anything negative (error states).
#define SAVE_DATA_NO_ERROR 0
/// Typically signifies an empty list, where the savefile is not loaded or the character is new. Will just trigger a regeneration.
#define SAVE_DATA_EMPTY -1
/// The save data is below the accepted minimum and should be reset.
#define SAVE_DATA_OBSOLETE -2

/// This is the lowest supported version, anything below this is completely obsolete and the entire savefile will be wiped.
#define SAVEFILE_VERSION_MIN 32

/// This is the current version, anything below this will attempt to update (if it's not obsolete)
/// You do not need to raise this if you are adding new values that have sane defaults.
/// Only raise this value when changing the meaning/format/name/layout of an existing value
/// where you would want the updater procs below to run
#define SAVEFILE_VERSION_MAX 52

#define IS_DATA_OBSOLETE(version) (version == SAVE_DATA_OBSOLETE)
#define SHOULD_UPDATE_DATA(version) (version >= SAVE_DATA_NO_ERROR && version < SAVEFILE_VERSION_MAX)

/*
SAVEFILE UPDATING/VERSIONING - 'Simplified', or rather, more coder-friendly ~Carn
	This proc checks if the current directory of the savefile S needs updating
	It is to be used by the load_character and load_preferences procs.
	(S.cd == "/" is preferences, S.cd == "/character[integer]" is a character slot, etc)

	if the current directory's version is below SAVEFILE_VERSION_MIN it will simply wipe everything in that directory
	(if we're at root "/" then it'll just wipe the entire savefile, for instance.)

	if its version is below SAVEFILE_VERSION_MAX but above the minimum, it will load data but later call the
	respective update_preferences() or update_character() proc.
	Those procs allow coders to specify format changes so users do not lose their setups and have to redo them again.

	Failing all that, the standard sanity checks are performed. They simply check the data is suitable, reverting to
	initial() values if necessary.
*/
/datum/preferences/proc/check_savedata_version(list/save_data)
	if(!save_data)
		return -3 // BUBBER EDIT - ORIGINAL: return SAVE_DATA_EMPTY
	var/save_version = save_data["version"]
	if(isnull(save_version))
		var/root_version = savefile?.get_entry("version")
		if(isnum(root_version) && root_version >= SAVEFILE_VERSION_MIN)
			save_version = root_version

	if(!isnum(save_version) || save_version < SAVEFILE_VERSION_MIN)
		return SAVE_DATA_OBSOLETE
	if(save_version < SAVEFILE_VERSION_MAX)
		return save_version
	return SAVE_DATA_EMPTY

//should these procs get fairly long
//just increase SAVEFILE_VERSION_MIN so it's not as far behind
//SAVEFILE_VERSION_MAX and then delete any obsolete if clauses
//from these procs.
//This only really meant to avoid annoying frequent players
//if your savefile is 3 months out of date, then 'tough shit'.

/datum/preferences/proc/update_preferences(current_version, datum/json_savefile/S)
	if(current_version < 34)
		write_preference(/datum/preference/toggle/auto_fit_viewport, TRUE)

	if(current_version < 35) //makes old keybinds compatible with #52040, sets the new default
		var/newkey = FALSE
		for(var/list/key in key_bindings)
			for(var/bind in key)
				if(bind == "quick_equipbelt")
					key -= "quick_equipbelt"
					key |= "quick_equip_belt"

				if(bind == "bag_equip")
					key -= "bag_equip"
					key |= "quick_equip_bag"

				if(bind == "quick_equip_suit_storage")
					newkey = TRUE
		if(!newkey && !key_bindings["ShiftQ"])
			key_bindings["ShiftQ"] = list("quick_equip_suit_storage")

	if(current_version < 36)
		if(key_bindings["ShiftQ"] == "quick_equip_suit_storage")
			key_bindings["ShiftQ"] = list("quick_equip_suit_storage")

	if(current_version < 37)
		if(read_preference(/datum/preference/numeric/fps) == 0)
			write_preference(GLOB.preference_entries[/datum/preference/numeric/fps], -1)

	if (current_version < 38)
		var/found_block_movement = FALSE

		for (var/list/key in key_bindings)
			for (var/bind in key)
				if (bind == "block_movement")
					found_block_movement = TRUE
					break
			if (found_block_movement)
				break

		if (!found_block_movement)
			LAZYADD(key_bindings["Ctrl"], "block_movement")

	if (current_version < 39)
		LAZYADD(key_bindings["F"], "toggle_combat_mode")
		LAZYADD(key_bindings["4"], "toggle_combat_mode")
	if (current_version < 40)
		LAZYADD(key_bindings["Space"], "hold_throw_mode")

	if (current_version < 41)
		migrate_preferences_to_tgui_prefs_menu()

	if (current_version < 44)
		update_tts_blip_prefs()

/datum/preferences/proc/update_character(current_version, list/save_data)
	if (current_version < 41)
		migrate_character_to_tgui_prefs_menu()

	if (current_version < 42)
		// migrate_body_types(save_data) // SKYRAT EDIT - This'll fuck up savefiles
		migrate_mentor() // SKYRAT EDIT - Make mentors alive again

	if (current_version < 43)
		migrate_legacy_sound_toggles(savefile)

	if (current_version < 45)
		migrate_quirk_to_loadout(
			quirk_to_migrate = "Pride Pin",
			new_typepath = /obj/item/clothing/accessory/pride,
			data_to_migrate = list(INFO_RESKIN = save_data?["pride_pin"]),
		)
	if (current_version < 46)
		migrate_boolean_sound_prefs_to_default_volume()
	if (current_version < 47)
		migrate_boolean_sound_prefs_to_default_volume_v2()
	if (current_version < 48)
		migrate_quirk_to_loadout(
			quirk_to_migrate = "Colorist",
			new_typepath = /obj/item/dyespray,
		)
	if(current_version < 49)
		migrate_quirk_to_loadout(
			quirk_to_migrate = "Cyborg Pre-screened dogtag",
			new_typepath = /obj/item/clothing/accessory/dogtag/borg_ready,
		)
	if(current_version < 50)
		migrate_quirk_to_personality(
			quirk_to_migrate = "Extrovert",
			new_typepath = /datum/personality/extrovert,
		)
		migrate_quirk_to_personality(
			quirk_to_migrate = "Introvert",
			new_typepath = /datum/personality/introvert,
		)
		migrate_quirk_to_personality(
			quirk_to_migrate = "Bad Touch",
			new_typepath = /datum/personality/aloof,
		)
		migrate_quirk_to_personality(
			quirk_to_migrate = "Apathetic",
			new_typepath = /datum/personality/apathetic,
		)
		migrate_quirk_to_personality(
			quirk_to_migrate = "Snob",
			new_typepath = /datum/personality/snob,
		)
		migrate_quirk_to_personality(
			quirk_to_migrate = "Spiritual",
			new_typepath = /datum/personality/spiritual,
		)
	if(current_version < 51)
		migrate_felinid_feature_keys(save_data)

	if(current_version < 52)
		migrate_gendered_nonbinary_physique(save_data)

/// checks through keybindings for outdated unbound keys and updates them
/datum/preferences/proc/check_keybindings()
	if(!parent)
		return
	if(!islist(key_bindings))
		key_bindings = list()
	// 修掉历史遗留的 null 键位条目；修复结果由本 proc 末尾的 save_preferences() 落盘。
	sanitize_key_binding_values(key_bindings)
	var/list/binds_by_key = get_key_bindings_by_key(key_bindings)
	var/list/notadded = list()
	for (var/name in GLOB.keybindings_by_name)
		var/datum/keybinding/kb = GLOB.keybindings_by_name[name]
		if(kb.name in key_bindings)
			continue // key is unbound and or bound to something

		var/addedbind = FALSE
		key_bindings[kb.name] = list()

		if(parent.hotkeys)
			for(var/hotkeytobind in kb.hotkey_keys)
				if(hotkeytobind == UNBOUND_KEY)
					addedbind = TRUE
				else if(!length(binds_by_key[hotkeytobind])) //Only bind to the key if nothing else is bound
					key_bindings[kb.name] |= hotkeytobind
					addedbind = TRUE
		else
			for(var/classickeytobind in kb.classic_keys)
				if(classickeytobind == UNBOUND_KEY)
					addedbind = TRUE
				else if(!length(binds_by_key[classickeytobind])) //Only bind to the key if nothing else is bound
					key_bindings[kb.name] |= classickeytobind
					addedbind = TRUE

		if(!addedbind)
			notadded += kb
	save_preferences() //Save the players pref so that new keys that were set to UNBOUND_KEY as default are permanently stored
	if(length(notadded))
		addtimer(CALLBACK(src, PROC_REF(announce_conflict), notadded), 5 SECONDS)

/datum/preferences/proc/announce_conflict(list/notadded)
	to_chat(parent, LANG("datum.16cadbf336896946", list(REF(src))))
	for(var/item in notadded)
		var/datum/keybinding/conflicted = item
		to_chat(parent, span_danger(LANG("datum.3baf3d70ea8b5d94", list(conflicted.category, conflicted.full_name))))

/// Only player preferences use this policy. A null path is never writable.
/datum/json_savefile/player_profile
	var/expected_digest
	var/hold_writes = FALSE
	var/preserve_original = FALSE
	var/current_payload_digest
	var/freeze_reported = FALSE

/datum/preferences/var/profile_warning_sent = FALSE

/datum/preferences/proc/profile_read_only()
	return istype(savefile, /datum/json_savefile/player_profile) && !savefile.path

/datum/preferences/proc/warn_read_only()
	if(!profile_warning_sent && parent && profile_read_only())
		profile_warning_sent = TRUE
		to_chat(parent, span_warning("角色档案暂时只读，本次修改无法保存。请通过游戏内管理员求助或反馈中心说明时间和操作步骤。请勿公开账号信息或上传存档。"))

/datum/preferences/proc/commit_profile()
	var/saved = savefile.save()
	if(!saved)
		warn_read_only()
	return saved

/proc/player_profile_slot(key)
	var/static/regex/slot_key = regex(@"^character[0-9]+$")
	if(!istext(key) || !slot_key.Find(key))
		return null
	var/index = text2num(copytext(key, 10))
	return index >= 1 && index == round(index) && "character[index]" == key ? index : 0


/datum/json_savefile/player_profile/proc/freeze(reason)
	path = null
	if(!freeze_reported)
		freeze_reported = TRUE
		// log_world also records LOG_CATEGORY_RUNTIME with the custom error handler.
		SEND_TEXT(world.log, "\[profile-read-only\] [reason]. Check JSON, SAV, pending copy and backups before reconnecting.")
	return FALSE

/datum/json_savefile/player_profile/proc/current_source(target)
	if(!expected_digest)
		return !fexists(target)
	return fexists(target) && rustg_hash_file(RUSTG_HASH_SHA256, target) == expected_digest

/datum/json_savefile/player_profile/proc/version_ok(list/data)
	if(!islist(data))
		return FALSE
	var/version = data["version"]
	return isnum(version) && version == round(version) && version >= SAVEFILE_VERSION_MIN

// Some rust-g builds reject valid documents past seven nested containers.
// Validate deeper inputs one container at a time, leaving strings intact.
/datum/json_savefile/player_profile/proc/payload_ok(payload)
	if(rustg_json_is_valid(payload))
		return TRUE
	if(!istext(payload))
		return FALSE
	var/regex/tokens = regex(@"\x22(?:\\.|[^\x22\\])*\x22|[{}\[\]]", "g")
	var/list/layers = list("")
	var/offset = 1
	var/peak = 0
	while(tokens.Find(payload))
		var/token = tokens.match
		if(length(token) > 1)
			continue
		var/depth = length(layers)
		if(token == "{" || token == "\[")
			if(depth >= 20)
				return FALSE
			peak = max(peak, depth)
			layers[depth] += copytext(payload, offset, tokens.index) + " null "
			layers += token
		else
			if(depth <= 1 || !rustg_json_is_valid(layers[depth] + copytext(payload, offset, tokens.index + 1)))
				return FALSE
			layers.len--
		offset = tokens.index + 1
	return peak >= 8 && length(layers) == 1 && rustg_json_is_valid(layers[1] + copytext(payload, offset))

// Both engines collapse duplicate JSON fields. Compare member counts excluding
// string contents, including escaped quotes, before permitting a rewrite.
/datum/json_savefile/player_profile/proc/member_count(payload)
	var/regex/skip = regex(@"\x22(?:\\.|[^\x22\\])*\x22|[^:\x22]+", "g")
	return length(skip.Replace(payload, ""))

// json_encode can silently replace a deeply nested value with null.
/datum/json_savefile/player_profile/proc/depth_ok(value, depth = 0)
	if(depth >= 20)
		return FALSE
	if(!islist(value))
		return TRUE
	var/list/items = value
	for(var/key in items)
		if(islist(key) && !depth_ok(key, depth + 1))
			return FALSE
		if(istext(key) && !depth_ok(items[key], depth + 1))
			return FALSE
		if(depth == 19)
			return FALSE
	return TRUE

/datum/json_savefile/player_profile/proc/profile_ok(list/data)
	if(!version_ok(data) || !depth_ok(data))
		return FALSE
	var/slot = data["default_slot"]
	if(("default_slot" in data) && (!isnum(slot) || slot != round(slot) || slot < 1))
		return FALSE
	for(var/key in data)
		if(!istext(key))
			return FALSE
		var/index = player_profile_slot(key)
		if(isnull(index))
			continue
		var/list/character = data[key]
		if(!index || !islist(character) || !supported_modular_profile(character))
			return FALSE
		if(!version_ok(character) && (!isnull(character["version"]) || !length(character)))
			return FALSE
	return TRUE

/datum/json_savefile/player_profile/proc/read_existing(target)
	expected_digest = rustg_hash_file(RUSTG_HASH_SHA256, target)
	var/payload = rustg_file_read(target)
	if(length(expected_digest) != 64 || !payload_ok(payload))
		return freeze("invalid or unreadable JSON")
	// rust-g normalizes CRLF. A truncated NUL-terminated prefix is not the whole file.
	if(rustg_hash_string(RUSTG_HASH_SHA256, payload) != expected_digest && rustg_hash_string(RUSTG_HASH_SHA256, replacetext(payload, "\n", ascii2text(13) + "\n")) != expected_digest)
		return freeze("invalid or unreadable JSON")
	// BYOND strings cannot hold an embedded zero without losing the suffix.
	var/regex/nul = regex(@"(?:^|[^\\])(?:\\\\)*\\u0000")
	if(nul.Find(payload))
		return freeze("unsupported embedded zero")
	path = target
	hold_writes = TRUE
	if(!load() || !profile_ok(get_entry()) || !current_source(target) || member_count(payload) != member_count(json_encode(get_entry())))
		return freeze("invalid schema, unsupported version or changed JSON")
	var/encoded = json_encode(get_entry(), JSON_PRETTY_PRINT)
	current_payload_digest = rustg_hash_string(RUSTG_HASH_SHA256, encoded)
	if(length(current_payload_digest) != 64)
		return freeze("cannot fingerprint parsed data")
	// Preserve non-canonical input and non-current-version slots before the first rewrite.
	preserve_original = current_payload_digest != expected_digest || get_entry("version") != SAVEFILE_VERSION_MAX
	for(var/key in get_entry())
		if(player_profile_slot(key))
			var/list/slot = get_entry(key)
			if(slot["version"] != SAVEFILE_VERSION_MAX || older_modular_profile(slot))
				preserve_original = TRUE
	hold_writes = FALSE
	return TRUE

/datum/json_savefile/player_profile/proc/backup_existing()
	if(!path || !expected_digest || !current_source(path))
		return freeze("upgrade source unavailable")
	var/backup = PREFS_BACKUP_PATH(path)
	if(fexists(backup))
		backup = "[backup].[expected_digest]"
	if(!fexists(backup) && !fcopy(path, backup))
		return freeze("upgrade backup failed")
	if(rustg_hash_file(RUSTG_HASH_SHA256, backup) != expected_digest)
		return freeze("upgrade backup mismatch")
	preserve_original = FALSE
	return TRUE

/datum/json_savefile/player_profile/save()
	if(!path || hold_writes || path == DEV_PREFS_PATH)
		return FALSE
	// Keep the original generation until the verified successor is visible.
	// Single writer only. A leftover pending file always requires review.
	var/pending = "[path].pending"
	if(fexists(pending) || !current_source(path) || !profile_ok(get_entry()))
		return freeze("changed source, pending write or invalid output")
	var/payload = json_encode(get_entry(), JSON_PRETTY_PRINT)
	if(!payload_ok(payload) || !profile_ok(json_decode(payload)))
		return freeze("invalid encoded profile")
	var/digest = rustg_hash_string(RUSTG_HASH_SHA256, payload)
	if(length(digest) != 64)
		return freeze("digest unavailable")
	if(expected_digest && digest == current_payload_digest)
		return TRUE
	if(preserve_original && !backup_existing())
		return FALSE
	if(expected_digest)
		if(!fcopy(path, pending) || rustg_hash_file(RUSTG_HASH_SHA256, pending) != expected_digest)
			return freeze("cannot preserve previous generation")
	else if(rustg_file_write(payload, pending) || rustg_hash_file(RUSTG_HASH_SHA256, pending) != digest)
		return freeze("cannot stage first generation")
	if(!current_source(path) || rustg_file_write(payload, path) || rustg_hash_file(RUSTG_HASH_SHA256, path) != digest)
		return freeze("write or readback failed")
	expected_digest = digest
	current_payload_digest = digest
	if(!fdel(pending))
		return freeze("pending copy requires review")
	return TRUE

/datum/preferences/proc/load_path(ckey, filename="preferences.json")
	if(!ckey || !load_and_save)
		return
	path = "data/player_saves/[ckey[1]]/[ckey]/[filename]"

/datum/preferences/proc/load_savefile()
	if(load_and_save && !path)
		CRASH("Attempted to load savefile without first loading a path!")
	if(!load_and_save || path == DEV_PREFS_PATH)
		savefile = new /datum/json_savefile(load_and_save ? path : null)
		return
	profile_warning_sent = FALSE
	// Reconnect reuses cached preference values without rerunning load_preferences().
	// Never rebind those values to another file generation.
	if(istype(savefile, /datum/json_savefile/player_profile))
		var/datum/json_savefile/player_profile/cached = savefile
		if(!cached.path || cached.path != path || cached.hold_writes || !cached.expected_digest || fexists("[path].pending") || !cached.current_source(path))
			cached.freeze("cached profile no longer matches disk")
			warn_read_only()
			return FALSE
		return TRUE
	var/datum/json_savefile/player_profile/profile = new()
	savefile = profile
	var/ready = FALSE
	if(!fexists("[path].pending"))
		if(fexists(path))
			ready = profile.read_existing(path)
		else
			ready = try_savefile_type_migration()
	if(!ready)
		profile.freeze("initialization did not complete")
		var/datum/json_savefile/player_profile/readonly_profile = new()
		readonly_profile.freeze_reported = profile.freeze_reported
		savefile = readonly_profile
		warn_read_only()

/datum/preferences/proc/load_preferences()
	if(!savefile)
		stack_trace("Attempted to load the preferences of [parent] without a savefile; did you forget to call load_savefile?")
		load_savefile()
		if(!savefile)
			stack_trace("Failed to load the savefile for [parent] after manually calling load_savefile; something is very wrong.")
			return FALSE

	var/datum/json_savefile/player_profile/profile = savefile
	if(load_and_save && !savefile.path)
		return FALSE
	var/data_validity_integer = check_savedata_version(savefile.get_entry())
	if(load_and_save && IS_DATA_OBSOLETE(data_validity_integer))
		return FALSE

	apply_all_client_preferences()

	//general preferences
	lastchangelog = savefile.get_entry("lastchangelog", lastchangelog)
	be_special = savefile.get_entry("be_special", be_special)
	default_slot = savefile.get_entry("default_slot", default_slot)
	chat_toggles = savefile.get_entry("chat_toggles", chat_toggles)
	toggles = savefile.get_entry("toggles", toggles)
	ignoring = savefile.get_entry("ignoring", ignoring)
	job_assigned_profiles = savefile.get_entry("job_assigned_profiles")

	// OOC commendations
	hearted_until = savefile.get_entry("hearted_until", hearted_until)
	if(hearted_until > world.realtime)
		hearted = TRUE
	//favorite outfits
	favorite_outfits = savefile.get_entry("favorite_outfits", favorite_outfits)

	var/list/parsed_favs = list()
	for(var/typetext in favorite_outfits)
		var/datum/outfit/path = text2path(typetext)
		if(ispath(path)) //whatever typepath fails this check probably doesn't exist anymore
			parsed_favs += path
	favorite_outfits = unique_list(parsed_favs)

	// Custom hotkeys
	key_bindings = savefile.get_entry("key_bindings", key_bindings)

	//try to fix any outdated data if necessary
	if(SHOULD_UPDATE_DATA(data_validity_integer))
		if(path != DEV_PREFS_PATH)
			if(!profile.backup_existing())
				return FALSE
			profile.hold_writes = TRUE
		update_preferences(data_validity_integer, savefile)

	check_keybindings() // this apparently fails every time and overwrites any unloaded prefs with the default values, so don't load anything after this line or it won't actually save

	//Sanitize
	lastchangelog = sanitize_text(lastchangelog, initial(lastchangelog))
	default_slot = sanitize_integer(default_slot, 1, max_save_slots, initial(default_slot))
	toggles = sanitize_integer(toggles, 0, SHORT_REAL_LIMIT-1, initial(toggles))
	be_special = sanitize_be_special(SANITIZE_LIST(be_special))
	key_bindings = sanitize_keybindings(key_bindings)
	favorite_outfits = SANITIZE_LIST(favorite_outfits)
	job_assigned_profiles = SANITIZE_LIST(job_assigned_profiles)

	key_bindings_by_key = get_key_bindings_by_key(key_bindings)

	if(SHOULD_UPDATE_DATA(data_validity_integer)) //save the updated version
		var/old_default_slot = default_slot
		var/old_max_save_slots = max_save_slots

		for (var/slot in savefile.get_entry()) //but first, update all current character slots.
			var/slotnum = player_profile_slot(slot)
			if (!slotnum)
				continue
			max_save_slots = max(max_save_slots, slotnum) //so we can still update byond member slots after they lose memeber status
			default_slot = slotnum
			if(!load_character() || !save_character())
				default_slot = old_default_slot
				max_save_slots = old_max_save_slots
				if(path != DEV_PREFS_PATH)
					profile.freeze("character upgrade failed")
				return FALSE
		default_slot = old_default_slot
		max_save_slots = old_max_save_slots
		if(path != DEV_PREFS_PATH)
			profile.hold_writes = FALSE
		if(!save_preferences())
			return FALSE

	return TRUE

/datum/preferences/proc/save_preferences()
	if(!savefile)
		CRASH("Attempted to save the preferences of [parent] without a savefile. This should have been handled by load_preferences()")
	if(path == DEV_PREFS_PATH)
		// Don't save over dev preferences
		return TRUE
	if(!savefile.path)
		return FALSE

	var/existing_version = savefile.get_entry("version")
	if(!isnum(existing_version) || existing_version < SAVEFILE_VERSION_MAX)
		savefile.set_entry("version", SAVEFILE_VERSION_MAX) //updates (or failing that the sanity checks) will ensure data is not invalid at load. Assume up-to-date

	for (var/preference_type in GLOB.preference_entries)
		var/datum/preference/preference = GLOB.preference_entries[preference_type]
		if (preference.savefile_identifier != PREFERENCE_PLAYER)
			continue

		if (!(preference.type in recently_updated_keys))
			continue

		recently_updated_keys -= preference.type

		if (preference_type in value_cache)
			write_preference(preference, preference.serialize(value_cache[preference_type]))

	savefile.set_entry("lastchangelog", lastchangelog)
	savefile.set_entry("be_special", be_special)
	savefile.set_entry("default_slot", default_slot)
	savefile.set_entry("toggles", toggles)
	savefile.set_entry("chat_toggles", chat_toggles)
	savefile.set_entry("ignoring", ignoring)
	savefile.set_entry("key_bindings", key_bindings)
	savefile.set_entry("hearted_until", (hearted_until > world.realtime ? hearted_until : null))
	savefile.set_entry("favorite_outfits", favorite_outfits)
	savefile.set_entry("job_assigned_profiles", job_assigned_profiles)
	return commit_profile()

/datum/preferences/proc/load_character(slot = default_slot)
	SHOULD_NOT_SLEEP(TRUE)
	slot = sanitize_integer(slot, 1, max_save_slots, initial(default_slot))
	var/original_default_slot = default_slot
	if(slot != default_slot)
		slot_switch_serial++
		default_slot = slot
		savefile.set_entry("default_slot", slot)

	var/tree_key = "character[slot]"
	var/list/save_data = savefile.get_entry(tree_key)
	if(isnull(save_data)) // This is the case where we have a new character slot being switched to
		for (var/datum/preference/preference as anything in get_preferences_in_priority_order()) // clear the cache in this case
			if (preference.savefile_identifier != PREFERENCE_CHARACTER)
				continue
			value_cache -= preference.type
		return FALSE

	var/data_validity_integer = check_savedata_version(save_data)
	if(IS_DATA_OBSOLETE(data_validity_integer)) //fatal, can't load any data
		default_slot = original_default_slot
		savefile.set_entry("default_slot", original_default_slot)
		return FALSE

	// Read everything into cache
	// Uses priority order as some values may rely on others for creating default values
	for (var/datum/preference/preference as anything in get_preferences_in_priority_order())
		if (preference.savefile_identifier != PREFERENCE_CHARACTER)
			continue

		value_cache -= preference.type
		read_preference(preference.type)

	//Character
	randomise = save_data?["randomise"]

	//Load prefs
	job_preferences = save_data?["job_preferences"]

	//Quirks
	all_quirks = save_data?["all_quirks"]
	load_character_skyrat(save_data) // SKYRAT EDIT ADDITION

	//try to fix any outdated data if necessary
	//preference updating will handle saving the updated data for us.
	if(SHOULD_UPDATE_DATA(data_validity_integer))
		update_character(data_validity_integer, save_data)

	//Sanitize
	randomise = SANITIZE_LIST(randomise)
	job_preferences = SANITIZE_LIST(job_preferences)
	all_quirks = SANITIZE_LIST(all_quirks)

	//Validate job prefs
	for(var/job, priority in job_preferences)
		if(priority != JP_LOW && priority != JP_MEDIUM && priority != JP_HIGH)
			job_preferences -= job

	all_quirks = SSquirks.filter_invalid_quirks(SANITIZE_LIST(all_quirks), augments)// SKYRAT EDIT - AUGMENTS+
	validate_quirks()

	// SPLURT EDIT START: CUSTOM EMOTE PANEL
	custom_emote_panel = save_data?["custom_emote_panel"] || list()
	custom_emote_panel = SANITIZE_LIST(custom_emote_panel)
	// SPLURT EDIT END: CUSTOM EMOTE PANEL

	if(needs_update == -3 && istype(savefile, /datum/json_savefile/player_profile))
		var/datum/json_savefile/player_profile/profile = savefile
		return profile.freeze("existing character could not be loaded")
	return needs_update != -3 // BUBBER EDIT

/datum/preferences/proc/save_character(update, override_slot) // Skyrat edit - Choose when to update (This is stupid) //Bubber Edit - duplication support
	SHOULD_NOT_SLEEP(TRUE)
	if(profile_read_only())
		warn_read_only()
	if(!path || !savefile?.path)
		return FALSE
	var/tree_key = "character[default_slot]"
	if(!(tree_key in savefile.get_entry()))
		savefile.set_entry(tree_key, list())
	var/save_data //BUBBER EDIT START - Original var/save_data = savefile.get_entry(tree_key)
	if(!isnull(override_slot))
		var/override_tree_key = "character[override_slot]"
		savefile.set_entry(override_tree_key, list())
		save_data = savefile.get_entry(override_tree_key)
	else
		save_data = savefile.get_entry(tree_key) //BUBBER EDIT END

	for (var/datum/preference/preference as anything in get_preferences_in_priority_order())
		if (preference.savefile_identifier != PREFERENCE_CHARACTER)
			continue

		if (!update && !(preference.type in recently_updated_keys)) // BUBBER EDIT
			continue

		recently_updated_keys -= preference.type

		if (preference.type in value_cache)
			if(!isnull(override_slot)) //BUBBER EDIT ADDITION START - Original: write_preference(preference, preference.serialize(value_cache[preference.type]))
				write_preference_special(preference, preference.serialize(value_cache[preference.type]), override_slot)
			else
				write_preference(preference, preference.serialize(value_cache[preference.type])) //BUBBER EDIT ADDITION END

	var/existing_version = save_data["version"]
	if(!isnum(existing_version) || existing_version < SAVEFILE_VERSION_MAX)
		var/root_version = savefile.get_entry("version")
		if(isnull(existing_version) && isnum(root_version) && root_version > SAVEFILE_VERSION_MAX)
			save_data["version"] = root_version
		else
			save_data["version"] = SAVEFILE_VERSION_MAX //load_character will sanitize any bad data, so assume up-to-date.

	// This is the version when the random security department was removed.
	// When the minimum is higher than that version, it's impossible for someone to have the "Random" department.
	#if SAVEFILE_VERSION_MIN > 40
	#warn The prefered_security_department check in code/modules/client/preferences/security_department.dm is no longer necessary.
	#endif

	//Character
	save_data["randomise"] = randomise

	//Write prefs
	save_data["job_preferences"] = job_preferences


	//Quirks
	save_data["all_quirks"] = all_quirks
	save_character_skyrat(save_data, update) // SKYRAT EDIT ADDITION

	return TRUE

/datum/preferences/proc/switch_to_slot(new_slot)
	if(new_slot == default_slot) // sanity check, nothing to do here.
		return
	// SAFETY: `load_character` performs sanitization on the slot number
	if (!load_character(new_slot))
		tainted_character_profiles = TRUE
		randomise_appearance_prefs()
		reset_default_languages()
		all_quirks = list()
		recently_updated_keys |= /datum/preference/name/real_name
		save_character(TRUE) // BUBBER EDIT - PREVIOUS: save_character()

	for (var/datum/preference_middleware/preference_middleware as anything in middleware)
		preference_middleware.on_new_character(usr)

	character_preview_view.update_body()

	// SPLURT EDIT START: CUSTOM EMOTE PANEL
	if(usr.client?.prefs)
		usr.client.tgui_panel?.emotes_send_list()
	// SPLURT EDIT END: CUSTOM EMOTE PANEL

/datum/preferences/proc/remove_current_slot()
	PRIVATE_PROC(TRUE)

	var/closest_slot
	for (var/other_slot in default_slot - 1 to 1 step -1)
		var/save_data = savefile.get_entry("character[other_slot]")
		if (!isnull(save_data))
			closest_slot = other_slot
			break

	if (isnull(closest_slot))
		for (var/other_slot in default_slot + 1 to max_save_slots)
			var/save_data = savefile.get_entry("character[other_slot]")
			if (!isnull(save_data))
				closest_slot = other_slot
				break

	if (isnull(closest_slot))
		stack_trace("remove_current_slot() being called when there are no slots to go to, the client should prevent this")
		return

	savefile.remove_entry("character[default_slot]")
	tainted_character_profiles = TRUE
	switch_to_slot(closest_slot)

/datum/preferences/proc/duplicate_current_slot(target_slot)
	PRIVATE_PROC(TRUE)
	if(!isnum(target_slot) || target_slot != round(target_slot) || target_slot < 1 || target_slot > max_save_slots || target_slot == default_slot)
		return FALSE
	if(default_slot < 1 || default_slot > max_save_slots)
		return FALSE
	return save_character(TRUE, target_slot)

/datum/preferences/proc/write_preference_special(datum/preference/preference, preference_value, override_slot)
	var/save_data = savefile.get_entry("character[override_slot]")
	var/new_value = preference.deserialize(preference_value, src)
	var/success = preference.write(save_data, new_value)
	if (success)
		value_cache[preference.type] = new_value
	return success

/datum/preferences/proc/sanitize_be_special(list/input_be_special)
	var/list/output = list()

	for (var/role in input_be_special)
		if (role in get_all_antag_flags())
			output += role

	return output.len == input_be_special.len ? input_be_special : output

/proc/sanitize_keybindings(value)
	var/list/base_bindings = sanitize_islist(value,list())
	for(var/keybind_name in base_bindings)
		if (!(keybind_name in GLOB.keybindings_by_name))
			base_bindings -= keybind_name
	return base_bindings

#undef SAVEFILE_VERSION_MAX
#undef SAVEFILE_VERSION_MIN
#undef SAVE_DATA_NO_ERROR
#undef SAVE_DATA_EMPTY
#undef SAVE_DATA_OBSOLETE
#undef IS_DATA_OBSOLETE
#undef SHOULD_UPDATE_DATA
