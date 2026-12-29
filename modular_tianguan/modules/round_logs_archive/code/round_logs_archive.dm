// ROUND_LOGS_ARCHIVE - 日志文件夹打包下载
// 玩家/管理员可见字符串走 LANG()，key 由 `nova-i18n key client "<模板>"` 校验后写入
// strings/i18n/{en,zh-Hans}/client.json；请勿手改 key。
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

/**
 * Recursively collects every file under source_dir into a flat list of
 * list("rel" = path relative to source_dir, "full" = path on disk).
 * Subdirectory entries come back from flist() with a trailing "/".
 */
/proc/log_archive_collect_files(source_dir, prefix = "", list/out)
	if(isnull(out))
		out = list()
	for(var/entry in flist("[source_dir]"))
		if(copytext(entry, -1) == "/")
			log_archive_collect_files("[source_dir][entry]", "[prefix][entry]", out)
		else
			out += list(list("rel" = "[prefix][entry]", "full" = "[source_dir][entry]"))
	sort_list(out, GLOBAL_PROC_REF(log_archive_sort_file))
	return out

/// sortList comparator for log_archive_collect_files (sorts by relative path).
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
/proc/log_archive_write_bundle(archive_path, source_dir, list/files)
	var/total_bytes = 0
	var/total_files = 0
	var/header = "################################################################\n"
	header += "# TianGuan log bundle\n"
	header += "# source: [source_dir]\n"
	header += "# generated: [time2text(world.realtime, "YYYY-MM-DD hh:mm:ss", TIMEZONE_UTC)] UTC\n"
	header += "# files: [length(files)]\n"
	header += "# 文件内容行以 \"| \" 开头；结构行不以 \"| \" 开头（内容无法伪造分隔符）\n"
	header += "################################################################\n\n"
	text2file(header, archive_path)

	var/i = 0
	for(var/list/item as anything in files)
		i++
		var/path = item["full"]
		var/content = file2text(path)
		if(isnull(content))
			content = "(unreadable: file could not be read)"
		var/size = length(content)
		total_bytes += size
		// 内容每一行加 "| " 前缀：日志文字无法伪造结构行（见 proc 注释）
		var/raw_content = content
		if(length(raw_content) && copytext(raw_content, -1) == "\n")
			raw_content = copytext(raw_content, 1, -1)
		var/body = "| " + replacetext(raw_content, "\n", "\n| ")
		var/sep = "================================================================================\n"
		var/chunk = "[sep]FILE [i]/[length(files)]: [item["rel"]]  ([size] bytes)\n[sep][body]\n[sep]END [item["rel"]]\n\n"
		text2file(chunk, archive_path)
		total_files++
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
	// frozen, so anything that is not a round-* folder (or the current round's
	// exact folder) is refused.
	var/trimmed_path = copytext_char(path, 1, -1)
	var/last_slash = findlasttext(trimmed_path, "/")
	var/folder_name = last_slash ? copytext(trimmed_path, last_slash + 1) : trimmed_path
	if(copytext(folder_name, 1, 6) != "round-" && trimmed_path != GLOB.log_directory)
		to_chat(src, span_boldwarning(LANG("client.7aea08c3c3903602", list(path))), confidential = TRUE)
		return TRUE

	if(!length(flist(path)))
		to_chat(src, span_boldwarning(LANG("client.cc8ba79bc21a9d99", list(path))), confidential = TRUE)
		return TRUE

	if(tgui_alert(src, LANG("client.9f71aac0a8a6810e", list(path)), LANG("client.15bc27b6fe454546", null), list("Yes", "No")) != "Yes")
		return FALSE

	// The folder can be rotated away or emptied while the confirmation is open.
	if(!length(flist(path)))
		to_chat(src, span_boldwarning(LANG("client.cc8ba79bc21a9d99", list(path))), confidential = TRUE)
		return TRUE

	if(file_spam_check())
		return TRUE

	prepare_log_archive_dir()

	// The flattened source path keeps bundles of different folders apart, the
	// timestamp keeps repeat downloads of the same folder apart.
	var/archive_name = "[pathflatten(copytext_char(path, 1, -1))]_[time2text(world.realtime, "YYYYMMDD-hhmmss", TIMEZONE_UTC)]"
	var/archive_path = "[LOG_ARCHIVE_DIR][archive_name].bundle.txt"

	var/list/files = log_archive_collect_files(path)
	var/list/result = log_archive_write_bundle(archive_path, path, files)
	if(isnull(result))
		fdel(archive_path)
		to_chat(src, span_boldwarning(LANG("client.9b753d182153e9a3", list(archive_path, "bundle could not be written"))), confidential = TRUE)
		return TRUE

	message_admins("[key_name_admin(src)] downloaded the contents of [path] as a single text bundle ([archive_path], [result["files"]] files).")
	log_admin("[key_name(src)] downloaded the contents of [path] as a single text bundle ([archive_path], [result["files"]] files).")
	src << ftp(file(archive_path))
	to_chat(src, span_notice(LANG("client.04c7cd22dc6cb17f", list(archive_path))), confidential = TRUE)
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(delete_log_archive), archive_path), LOG_ARCHIVE_LIFETIME)
	return TRUE

/// One-click verb: download the whole current round's log folder as one bundle.
ADMIN_VERB(download_current_round_logs, R_ADMIN, "下载当前回合日志", "Download all logfiles for the current round as a single text bundle.", ADMIN_CATEGORY_SERVER)
	user.download_folder_as_archive("[GLOB.log_directory]/")

#undef LOG_ARCHIVE_DIR
#undef LOG_ARCHIVE_LIFETIME
