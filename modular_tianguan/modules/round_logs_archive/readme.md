# 回合日志打包下载 (Round Logs Archive)

模块 ID：ROUND_LOGS_ARCHIVE

### 说明：

管理员下载日志时，原来的「Download Folder」会对文件夹里每个文件各发一次 `ftp()`，客户端需要为每一个文件点一次保存确认——下载一整局日志要反复确认十几次。本模块新增：

1. **「Download Folder (Archive)」选项**：在日志浏览对话框原「Download Folder」旁新增，把整个**单局**文件夹（递归含子目录）合并成单个文本包，只发一次 `ftp()`，客户端只需保存一次。原有「Download Folder」行为保持不变（逐个文件下载）。
2. **「下载当前回合日志」管理 verb**：管理员面板一键下载当前回合的全部日志，无需进入文件浏览界面。

### 为什么是「文本包」而不是 tar/zip：

老版本用 `world.shelleo()` 调系统 tar，要求 DreamDaemon 跑在 **Trusted 模式**；非 Trusted 时 `shelleo()` 直接可用不了，报「服务器必须以 Trusted 模式运行，并且能用 tar」。

改写成纯 DM 之后发现 **DM 写不出二进制归档**：DM 字符串里无法包含 NUL 字节（`ascii2text(0)` 是空串、`"\0"` 编译不过），而 tar/zip 的头部正是靠 NUL 填充的（实测用空格填充解出来的文件名会带一串尾随空格），且 `text2file()` 每写一段还会自动补 `\r\n`。所以这里不做二进制归档，改为把目录里所有文件顺序拼成**一个纯文本包**：

- 包头写明 source 目录、生成时间（UTC）、文件数
- 每个文件一段：`FILE i/N: 相对路径 (字节数)` 分隔行 → 文件内容 → `END 相对路径`
- **防注入**：文件内容的每一行都以 `| ` 开头，而结构行（`====…`、`FILE …`、`END …`）都不以 `| ` 开头。玩家在聊天/备注里写出分隔符样式文本时只会变成 `| ====…` 的普通内容行，无法伪造或提前闭合分片；解析时剥掉行首 `| ` 即还原原文
- 按相对路径排序（`sortTim`），子目录递归（`job/`、`ahelp/`、`profiler/` 等，带深度与文件数上限），并跳过已知二进制扩展名（`.png`/`.dmi`/`.sqlite` 等）以防污染文本包
- 文件名 `data/log_archives/<扁平源路径>_<UTC时间戳>_<序号>.bundle.txt`

### 安全 / 限制：

- **只能打包 `data/logs/` 下的单局（`round-*`）目录或当前回合 `GLOB.log_directory`**：禁止 `..`、`\`、前导 `/` 与控制字符；日志根 `data/logs/`、年/月目录（`data/logs/2026/`、`data/logs/2026/12/`）一律拒绝。提示文案见 `client.7aea08c3c3903602`。
- 写入过程带 `CHECK_TICK` 与单文件/总大小上限（20 MB / 80 MB），写完通过 `ftime()` 同步落盘以适配 DMRun 异步 I/O。
- **输出写在 `data/log_archives/`，不在日志树内**：否则会出现在下次浏览列表里、被父目录的打包递归吞进去、并被日志收集一起带走。
- **清理两道**：发送后 30 分钟定时删除；定时器不跨重启，所以每回合首次使用时会清空整个 `data/log_archives/`。
- `download_folder_as_archive()` 自己做 `check_rights_for(src, R_ADMIN)` 与 `file_spam_check()`，不依赖调用方；确认框返回后会重新校验目录仍然存在（input-stalling）。

### 国际化 (i18n)：

- 玩家/管理员可见字符串全部走 `LANG()`，key 在 `strings/i18n/{en,zh-Hans}/_downstream.json`。
- 用到的 key：`client.7aea08c3c3903602`（只允许单局目录）/ `cc8ba79bc21a9d99`（目录为空）/ `9f71aac0a8a6810e`（确认框）/ `9b753d182153e9a3`（写失败）/ `15bc27b6fe454546`（Confirmation）/ `04c7cd22dc6cb17f`（发送提示）。`2a9ef63f1a5c0307`（shell 路径白名单）与 `17c151c01f589ad7`（tar 退出码）不再使用，条目保留。
- **`"Download Folder (Archive)"` 这个选项串刻意不进目录**：它是 `browse_files()` 里的 switch 比较键（值兼标识符），进目录就会进全局反查表并触发碰撞。同理原有的 `"Download Folder"` 也一直是英文。
- `message_admins()` / `log_admin()` 与 `data/log_archives/README.txt` 是管理日志与内部文件，按惯例保持英文。

### 核心文件 / Proc 改动：

- `code/__HELPERS/files.dm`：`proc/browse_files` —— 两处 `TIANGUAN EDIT` 标记钩子：
  - 选项列表行（`TIANGUAN EDIT CHANGE`）：追加 `"Download Folder (Archive)"` 选项；
  - switch 分支（`TIANGUAN EDIT ADDITION`）：调用模块 proc `download_folder_as_archive()`，返回 FALSE（管理员取消）时 `continue` 回到浏览界面。
  - 为什么不能完全模块化：选项列表与分支在 core 的 `browse_files()` 函数体内，DM 无运行时反射/函数体注入，必须留最小触点；逻辑本身全部在模块内。
  - 同步上游时注意：钩子按 `TIANGUAN EDIT` 标记包裹，冲突时保留标记块即可。

### 模块内容：

- `modular_tianguan/modules/round_logs_archive/code/round_logs_archive.dm`：
  - `proc/prepare_log_archive_dir`（新，全局）
  - `proc/delete_log_archive`（新，全局）
  - `proc/log_archive_collect_files` / `proc/log_archive_sort_file` / `proc/log_archive_write_bundle`（新，全局）
  - `proc/download_folder_as_archive`（新，/client）
  - `ADMIN_VERB(download_current_round_logs)`（新）

### Defines：

- `LOG_ARCHIVE_DIR` / `LOG_ARCHIVE_LIFETIME`：单文件使用，已在文件末尾 `#undef`。

### 本模块目录外的依赖文件：

- 无（仅使用内置 `flist()` / `file2text()` / `text2file()` / `ftime()` / `fexists()` / `fdel()` 与仓库的 `sortTim()` / `cmp_text_asc()`）

### 测试方式：

- DreamMaker 编译通过（0 errors）。
- 把真实的 `log_archive_collect_files` / `log_archive_write_bundle` 抽到独立 DM 小工程里跑样例目录（含中文、含子目录）：输出文件数/字节数正确、条目按相对路径排序、中文内容完整。
- 本地起服实测：两个入口（verb / Archive 选项）均成功下载，内容完整；根目录与年月目录被拒绝；原有「Download Folder」逐文件下载行为保持正常。

### 变更记录：

- 原版为 `world.shelleo()` + 系统 tar（需 Trusted 模式），在新源的非 Trusted 环境下不可用，改为纯 DM 文本包；同时把「拒绝对日志根打包」收紧为「只允许单局 `round-*` 目录」。

### 致谢：

- mohu19（作者）
