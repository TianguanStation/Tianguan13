/datum/preferences/proc/try_savefile_type_migration()
	load_path(parent.ckey, "preferences.sav")
	var/old_path = path
	load_path(parent.ckey)
	var/datum/json_savefile/player_profile/profile = savefile
	var/stage = "[old_path].importing"
	if(fexists(path) || fexists(PREFS_BACKUP_PATH(path)) || fexists(stage) || fexists("[stage].dmrun-sidecar") || fexists("[old_path].dmrun-sidecar"))
		return profile.freeze("ambiguous legacy or backup files")
	var/directory_end = findlasttext(path, "/") + 1
	var/backup_prefix = copytext(PREFS_BACKUP_PATH(path), directory_end) + "."
	for(var/entry in flist(copytext(path, 1, directory_end)))
		if(findtext(entry, backup_prefix) == 1)
			return profile.freeze("orphaned upgrade backup")
	if(!fexists(old_path))
		profile.path = path
		return TRUE

	// DreamDaemon may repair a damaged SAV just by opening it. Never open the original.
	var/digest = rustg_hash_file(RUSTG_HASH_SHA256, old_path)
	if(length(digest) != 64 || !fcopy(old_path, stage) || rustg_hash_file(RUSTG_HASH_SHA256, stage) != digest)
		return profile.freeze("cannot stage legacy savefile")
	var/imported = FALSE
	try
		var/savefile/legacy = new(stage)
		imported = profile.import_byond_savefile(legacy, TRUE)
		legacy = null
	catch
		return profile.freeze("legacy read failed")
	if(!imported || !profile.profile_ok(profile.get_entry()) || rustg_hash_file(RUSTG_HASH_SHA256, stage) != digest || rustg_hash_file(RUSTG_HASH_SHA256, old_path) != digest)
		return profile.freeze("legacy file changed or unsupported")
	if(fexists("[stage].dmrun-sidecar") || fexists("[old_path].dmrun-sidecar") || !fdel(stage))
		return profile.freeze("legacy import requires review")
	profile.path = path
	return profile.save()
