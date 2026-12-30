// Admin round log folder archiving & download.
//
// Player/admin-facing strings use LANG() with keys in strings/i18n/{en,zh-Hans}/_downstream.json.
//
// The stock "Download Folder" option ftp()s every file in the folder
// separately, which makes the client raise one save prompt per file - a dozen
// confirmations for a single round's logs. This module adds a second option
// that merges the whole folder (recursively) into a single text bundle and
// sends it with a single ftp(), plus a one-click verb for the current round.
//
// 为什么不用 tar/zip：非 Trusted 的 DreamDaemon 禁用 world.shelleo()，而 DM 的
// 文本写入无法产生 NUL 字节（tar/zip 头必须靠 NUL 填充），所以这里不做二进制
// 归档，改为在 DM 里直接把所有日志拼成一个文本包，目录结构写进分隔头和每段的
// 文件路径里。
//
// The only core touchpoint is the option list and switch branch in
// /client/proc/browse_files, marked with TIANGUAN EDIT in code/__HELPERS/files.dm.

/// Where generated bundles are written. Deliberately OUTSIDE data/logs so a
/// bundle never shows up in the log browser, never gets swallowed by a later
/// bundle of a parent folder, and is never picked up by log collection.
#define LOG_ARCHIVE_DIR "data/log_archives/"
/// How long a bundle is kept before it is deleted, so a slow ftp() transfer
/// is never cut short.
#define LOG_ARCHIVE_LIFETIME (30 MINUTES)
/// Maximum directory recursion depth (guards against symlink loops).
#define LOG_ARCHIVE_MAX_DEPTH 8
/// Maximum number of files collected in a single round bundle.
#define LOG_ARCHIVE_MAX_FILES 500
/// Per-file byte cap before skipping content to prevent server OOM.
#define LOG_ARCHIVE_MAX_FILE_BYTES (20 * 1024 * 1024)
/// Total byte cap across all files in one bundle.
#define LOG_ARCHIVE_MAX_TOTAL_BYTES (80 * 1024 * 1024)

/// Set once the bundle directory has been prepared and swept this round.
GLOBAL_VAR_INIT(log_archive_dir_ready, FALSE)

/**
 * Creates the bundle staging directory and clears anything left in it.
 *
 * The delete timer does not survive a reboot, so bundles from previous rounds
 * would otherwise pile up forever. Sweeping on first use each round keeps the
 * directory bounded without needing to stat file ages, which DM cannot do.
 */
/proc/prepare_log_archive_dir()
	if(GLOB.log_archive_dir_ready)
		return
	GLOB.log_archive_dir_ready = TRUE
	for(var/leftover in flist(LOG_ARCHIVE_DIR))
		fdel("[LOG_ARCHIVE_DIR][leftover]")
	// Writing a file is also how the directory gets created.
	text2file("Staging area for admin log downloads. Cleared every round.", "[LOG_ARCHIVE_DIR]README.txt")

/// Deletes a finished download bundle once it has had time to transfer.
/proc/delete_log_archive(archive_path)
	fdel(archive_path)

/// Validates that `path` refers strictly to a single round's log directory
/// (either a `data/logs/.../round-<id>/` folder or `[GLOB.log_directory]/`) and
/// cannot traverse outside the log root or escape `LOG_ARCHIVE_DIR` when flattened.
/proc/log_archive_is_valid_round_path(path)
	if(!istext(path) || length(path) < 2 || copytext(path, -1) != "/")
		return FALSE
	if(copytext(path, 1, 2) == "/")
		return FALSE
	if(findtext(path, "\\") || findtext(path, "..") || findtext(path, "//"))
		return FALSE
	var/static/regex/control_chars = regex(@"[\x00-\x1f]")
	if(control_chars.Find(path))
		return FALSE
	var/trimmed_path = copytext_char(path, 1, -1)
	var/is_current_round = istext(GLOB.log_directory) && length(GLOB.log_directory) && (trimmed_path == GLOB.log_directory)
	if(is_current_round)
		return TRUE
	if(copytext(path, 1, 11) != "data/logs/")
		return FALSE
	var/last_slash = findlasttext(trimmed_path, "/")
	var/folder_name = last_slash ? copytext(trimmed_path, last_slash + 1) : trimmed_path
	return copytext(folder_name, 1, 7) == "round-"

/// Returns TRUE if `rel_path` has a known binary file extension that should not be read with file2text().
/proc/log_archive_is_binary_path(rel_path)
	if(!istext(rel_path) || !length(rel_path))
		return FALSE
	var/last_slash = findlasttext(rel_path, "/")
	var/filename = last_slash ? copytext(rel_path, last_slash + 1) : rel_path
	var/last_dot = findlasttext(filename, ".")
	if(!last_dot)
		return FALSE
	var/ext = lowertext(copytext(filename, last_dot + 1))
	var/static/list/binary_exts = list(
		"png" = TRUE,
		"dmi" = TRUE,
		"jpg" = TRUE,
		"jpeg" = TRUE,
		"gif" = TRUE,
		"webp" = TRUE,
		"bmp" = TRUE,
		"ico" = TRUE,
		"ogg" = TRUE,
		"mp3" = TRUE,
		"wav" = TRUE,
		"gz" = TRUE,
		"zip" = TRUE,
		"tar" = TRUE,
		"xz" = TRUE,
		"7z" = TRUE,
		"sqlite" = TRUE,
		"db" = TRUE,
		"dmb" = TRUE,
		"rsc" = TRUE,
		"pdf" = TRUE,
		"bin" = TRUE,
		"wasm" = TRUE,
		"ttf" = TRUE,
		"otf" = TRUE,
		"woff" = TRUE,
		"woff2" = TRUE,
	)
	return !!binary_exts[ext]

/**
 * Recursively collects every file under source_dir into a flat list of
 * list("rel" = path relative to source_dir, "full" = path on disk).
 * Subdirectory entries come back from flist() with a trailing "/".
 */
/proc/log_archive_collect_files(source_dir, prefix = "", list/out, depth = 0, list/truncated_out)
	if(isnull(out))
		out = list()
	if(depth > LOG_ARCHIVE_MAX_DEPTH)
		if(islist(truncated_out))
			truncated_out[1] = TRUE
		return out
	for(var/entry in flist("[source_dir]"))
		CHECK_TICK
		if(length(out) >= LOG_ARCHIVE_MAX_FILES)
			if(islist(truncated_out))
				truncated_out[1] = TRUE
			break
		if(copytext(entry, -1) == "/")
			log_archive_collect_files("[source_dir][entry]", "[prefix][entry]", out, depth + 1, truncated_out)
		else
			out += list(list("rel" = "[prefix][entry]", "full" = "[source_dir][entry]"))
	if(depth == 0 && length(out) > 1)
		out = sortTim(out, GLOBAL_PROC_REF(log_archive_sort_file))
	return out

/// sortTim comparator for log_archive_collect_files (sorts by relative path).
/proc/log_archive_sort_file(list/a, list/b)
	return cmp_text_asc(a["rel"], b["rel"])

/**
 * Writes every collected file into one plain-text bundle at archive_path.
 * Each file gets a header line with its relative path and byte size, its
 * content, and an end marker.
 *
 * 文件内容的每一行都以 "| " 开头：日志里的文字（玩家聊天、备注等）即使写出
 * "====...FILE i/N: ..." 或 "====...END ..." 这种分隔符，也只会是 "| ====..."
 * 的普通内容行，不可能伪造或提前闭合分片（防注入）。
 * Returns list("files" = count, "bytes" = total) or null when it could not be written.
 */
/proc/log_archive_write_bundle(archive_path, source_dir, list/files, truncated = FALSE)
	fdel(archive_path)
	var/total_bytes = 0
	var/total_files = 0
	var/header = "################################################################\n"
	header += "# TianGuan log bundle\n"
	header += "# source: [source_dir]\n"
	header += "# generated: [time2text(world.realtime, "YYYY-MM-DD hh:mm:ss", TIMEZONE_UTC)] UTC\n"
	header += "# files: [length(files)][truncated ? " (truncated at limit)" : ""]\n"
	header += "# 文件内容行以 \"| \" 开头；结构行不以 \"| \" 开头（内容无法伪造分隔符）\n"
	header += "################################################################\n\n"
	if(!text2file(header, archive_path))
		fdel(archive_path)
		return null

	var/i = 0
	var/file_count = length(files)
	for(var/list/item as anything in files)
		CHECK_TICK
		i++
		var/rel_path = item["rel"]
		var/path = item["full"]
		var/content
		var/size = 0
		if(log_archive_is_binary_path(rel_path))
			content = "(skipped: binary file)"
		else
			var/raw_file = file2text(path)
			if(isnull(raw_file))
				content = "(unreadable: file could not be read)"
			else
				size = length(raw_file)
				if(size > LOG_ARCHIVE_MAX_FILE_BYTES)
					content = "(skipped: file exceeds size limit, [size] bytes)"
				else if(total_bytes + size > LOG_ARCHIVE_MAX_TOTAL_BYTES)
					content = "(skipped: bundle exceeds total size limit, [size] bytes)"
				else
					content = raw_file
					total_bytes += size
		// 内容每一行加 "| " 前缀：日志文字无法伪造结构行（见 proc 注释）
		var/raw_content = content
		if(length(raw_content) && copytext(raw_content, -1) == "\n")
			raw_content = copytext(raw_content, 1, -1)
		var/body = "| " + replacetext(raw_content, "\n", "\n| ")
		var/sep = "================================================================================\n"
		var/chunk = "[sep]FILE [i]/[file_count]: [rel_path]  ([size] bytes)\n[sep][body]\n[sep]END [rel_path]\n\n"
		if(!text2file(chunk, archive_path))
			fdel(archive_path)
			return null
		total_files++
	// Stat the file so DMRun flushes any queued AsyncIo writes before ftp() serves it.
	ftime(archive_path)
	if(!fexists(archive_path))
		return null
	return list("files" = total_files, "bytes" = total_bytes)

/**
 * Merges every file in the given folder into a single text bundle and sends it
 * with one ftp(). Recurses into subfolders (job/, ahelp/, profiler/ and so on).
 *
 * No external program is involved, so this works without Trusted mode.
 * Returns TRUE when the request was handled one way or another, and FALSE only
 * when the admin declined the confirmation, so browse_files() can let them keep
 * browsing instead of dropping out of the dialog.
 */
/client/proc/download_folder_as_archive(path)
	// This proc is handed filesystem paths, so it checks rights itself rather
	// than trusting every present and future caller to have done it.
	if(!check_rights_for(src, R_ADMIN))
		return TRUE

	// Only a single round's folder may be bundled. The log root or a
	// year/month folder would pack many rounds at once while the server sits
	// frozen, so anything that is not a round-* folder under data/logs/ (or
	// the current round's exact folder) is refused.
	if(!log_archive_is_valid_round_path(path))
		to_chat(src, span_boldwarning(LANG("client.7aea08c3c3903602", list(path))), confidential = TRUE)
		return TRUE

	if(!length(flist(path)))
		to_chat(src, span_boldwarning(LANG("client.cc8ba79bc21a9d99", list(path))), confidential = TRUE)
		return TRUE

	if(tgui_alert(src, LANG("client.9f71aac0a8a6810e", list(path)), LANG("client.15bc27b6fe454546", null), list("Yes", "No")) != "Yes")
		return FALSE

	// Re-check rights, path validity, and existence after yielding to the dialog.
	if(QDELETED(src) || !check_rights_for(src, R_ADMIN))
		return TRUE

	if(!log_archive_is_valid_round_path(path))
		to_chat(src, span_boldwarning(LANG("client.7aea08c3c3903602", list(path))), confidential = TRUE)
		return TRUE

	if(!length(flist(path)))
		to_chat(src, span_boldwarning(LANG("client.cc8ba79bc21a9d99", list(path))), confidential = TRUE)
		return TRUE

	if(file_spam_check())
		return TRUE

	prepare_log_archive_dir()

	var/list/truncated_flag = list(FALSE)
	var/list/files = log_archive_collect_files(path, truncated_out = truncated_flag)
	if(!length(files))
		to_chat(src, span_boldwarning(LANG("client.cc8ba79bc21a9d99", list(path))), confidential = TRUE)
		return TRUE

	// The flattened source path keeps bundles of different folders apart, while
	// the UTC timestamp + monotonic counter prevent same-second append collisions.
	var/static/log_archive_seq = 0
	log_archive_seq++
	var/archive_name = "[pathflatten(copytext_char(path, 1, -1))]_[time2text(world.realtime, "YYYYMMDD-hhmmss", TIMEZONE_UTC)]_[log_archive_seq]"
	var/archive_path = "[LOG_ARCHIVE_DIR][archive_name].bundle.txt"

	// Schedule cleanup before writing so a runtime mid-bundle cannot leak temp files.
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(delete_log_archive), archive_path), LOG_ARCHIVE_LIFETIME)

	var/list/result = log_archive_write_bundle(archive_path, path, files, truncated_flag[1])
	if(isnull(result))
		fdel(archive_path)
		to_chat(src, span_boldwarning(LANG("client.9b753d182153e9a3", list(archive_path, "write failed"))), confidential = TRUE)
		return TRUE

	message_admins("[key_name_admin(src)] downloaded the contents of [path] as a single text bundle ([archive_path], [result["files"]] files).")
	log_admin("[key_name(src)] downloaded the contents of [path] as a single text bundle ([archive_path], [result["files"]] files).")
	src << ftp(file(archive_path))
	to_chat(src, span_notice(LANG("client.04c7cd22dc6cb17f", list(archive_path))), confidential = TRUE)
	return TRUE

/// One-click verb: download the whole current round's log folder as one bundle.
ADMIN_VERB(download_current_round_logs, R_ADMIN, "下载当前回合日志", "Download all logfiles for the current round as a single text bundle.", ADMIN_CATEGORY_SERVER)
	user.download_folder_as_archive("[GLOB.log_directory]/")

#undef LOG_ARCHIVE_DIR
#undef LOG_ARCHIVE_LIFETIME
#undef LOG_ARCHIVE_MAX_DEPTH
#undef LOG_ARCHIVE_MAX_FILES
#undef LOG_ARCHIVE_MAX_FILE_BYTES
#undef LOG_ARCHIVE_MAX_TOTAL_BYTES
