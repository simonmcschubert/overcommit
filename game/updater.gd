class_name GameUpdater
extends Node

enum Phase { IDLE, CHECKING, DOWNLOADING, READY, INSTALLING }
const RELEASE := "https://api.github.com/repos/simonmcschubert/overcommit/releases/tags/main-build"
const ARCHIVE := "Overcommit-linux-x86_64.tar.gz"
const DOWNLOAD := "https://github.com/simonmcschubert/overcommit/releases/download/main-build/" + ARCHIVE
const HEADERS := ["User-Agent: Overcommit"]
const MAX_BYTES := 256 * 1024 * 1024

var phase := Phase.IDLE
var status := ""
var build := int(ProjectSettings.get_setting("application/config/version", "0"))
var _http: HTTPRequest
var _stage := ""
var _package := {}
var _next := 0
var _exe := OS.get_executable_path()

func _ready() -> void:
	# The previous process waits for a successful first frame before retiring.
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--updated" and args[1].length() == 24 and args[1].is_valid_hex_number():
		await RenderingServer.frame_post_draw
		var marker := FileAccess.open("user://update-" + args[1], FileAccess.WRITE)
		if marker:
			marker.store_32(build)
			marker.close()
			status = "Updated successfully."

func build_label() -> String:
	return "Main   ·   Build %d" % build if build > 0 else "Development build"

func busy() -> bool:
	return phase in [Phase.CHECKING, Phase.DOWNLOADING, Phase.INSTALLING]

func progress() -> float:
	if phase != Phase.DOWNLOADING:
		return 0
	return clampf(float(_http.get_downloaded_bytes()) / _package.size, 0, 1)

func cancel() -> void:
	if phase != Phase.INSTALLING:
		_finish("Update canceled.")

func start(paused: bool) -> void:
	if phase != Phase.IDLE:
		return
	if OS.has_feature("editor") or OS.get_name() != "Linux":
		status = "Updates are available in the Linux game."
		return
	phase = Phase.CHECKING
	status = "Checking for updates…"
	_http = HTTPRequest.new()
	add_child(_http)
	_http.use_threads = true
	_http.accept_gzip = false
	_http.timeout = 20
	_http.body_size_limit = 1024 * 1024
	if _http.request(RELEASE, HEADERS) != OK:
		_finish("Couldn’t connect. Check your network and retry.")
		return
	var response: Array = await _http.request_completed
	if response[0] != HTTPRequest.RESULT_SUCCESS or response[1] != 200:
		_finish("Couldn’t check for updates. Try again later.")
		return
	_package = _asset(JSON.parse_string(response[3].get_string_from_utf8()))
	if _package.is_empty():
		_finish("Build unavailable. Try again later.")
		return
	_next = int(_package.label.trim_prefix("Build "))
	if _next <= build:
		_finish("You’re up to date.")
		return

	# Keep the download on the same filesystem for atomic replacement.
	var folder := _exe + ".update-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.make_dir_absolute(folder) != OK:
		_finish("Can’t write to the game folder.")
		return
	_stage = folder
	phase = Phase.DOWNLOADING
	status = "Downloading build %d…" % _next
	_http.download_file = _stage.path_join(ARCHIVE)
	_http.body_size_limit = int(_package.size)
	_http.timeout = 600
	if _http.request(DOWNLOAD, HEADERS) != OK:
		_finish("Couldn’t start the download. Try again.")
		return
	response = await _http.request_completed
	if response[0] != HTTPRequest.RESULT_SUCCESS or response[1] != 200:
		_finish("Download failed. Check space and connection.")
		return
	phase = Phase.READY
	status = "Downloaded. Installs at the main menu."
	if not paused:
		install()

static func _asset(release: Variant) -> Dictionary:
	if not release is Dictionary or not release.get("assets") is Array:
		return {}
	for item in release.assets:
		if not item is Dictionary or item.get("name") != ARCHIVE or item.get("state") != "uploaded":
			continue
		var label := str(item.get("label"))
		var digest := str(item.get("digest"))
		if not label.begins_with("Build ") or not label.trim_prefix("Build ").is_valid_int():
			return {}
		if not digest.begins_with("sha256:") or digest.length() != 71 or not digest.substr(7).is_valid_hex_number():
			return {}
		if item.get("size") is float or item.get("size") is int:
			if item.size > 0 and item.size <= MAX_BYTES:
				return item
	return {}

static func _verified(path: String, asset: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	return file != null and file.get_length() == int(asset.size) and "sha256:" + FileAccess.get_sha256(path) == asset.digest

func install() -> void:
	if phase != Phase.READY:
		return
	phase = Phase.INSTALLING
	# A paused battle can leave the file waiting on disk. Check it at use.
	var archive := _stage.path_join(ARCHIVE)
	if not _verified(archive, _package):
		_finish("Verification failed. Your game is unchanged.")
		return
	status = "Installing build %d…" % _next
	# Only extract the embedded game. Never run a downloaded installer.
	var pid := OS.create_process("/usr/bin/tar", ["-xzf", archive, "-C", _stage, "--strip-components=1", "Overcommit/overcommit"])
	while pid > 0 and OS.is_process_running(pid):
		await get_tree().process_frame
	if pid <= 0 or OS.get_process_exit_code(pid) != 0:
		_finish("Couldn’t unpack update. Check disk space.")
		return
	var previous := _stage.path_join("previous")
	var candidate := _stage.path_join("overcommit")
	if OS.execute("/usr/bin/ln", ["--", _exe, previous]) != 0 or DirAccess.rename_absolute(candidate, _exe) != OK:
		_finish("Couldn’t replace the game. Check permissions.")
		return

	# Keep the backup until the new game confirms it started.
	status = "Restarting…"
	get_tree().auto_accept_quit = false
	var started := await _restart()
	get_tree().auto_accept_quit = true
	if started:
		get_tree().quit()
		return
	if DirAccess.rename_absolute(previous, _exe) != OK:
		push_error("Previous game saved in " + previous)
		_stage = ""
		_finish("Restart failed. Couldn’t restore the game.")
		return
	_finish("Restart failed. Previous build restored.")

func _restart() -> bool:
	var token := Crypto.new().generate_random_bytes(12).hex_encode()
	var marker := "user://update-" + token
	var pid := OS.create_process(_exe, ["--", "--updated", token])
	var deadline := Time.get_ticks_msec() + 20000
	while pid > 0 and OS.is_process_running(pid) and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if FileAccess.file_exists(marker):
			var file := FileAccess.open(marker, FileAccess.READ)
			if file and file.get_length() == 4:
				if file.get_32() == _next:
					DirAccess.remove_absolute(marker)
					return true
				break
	if pid > 0 and OS.is_process_running(pid):
		OS.kill(pid)
	DirAccess.remove_absolute(marker)
	return false

func _finish(message: String) -> void:
	phase = Phase.IDLE
	status = message
	if _http:
		_http.cancel_request()
		_http.queue_free()
		_http = null
	if _stage != "":
		for name in [ARCHIVE, "overcommit", "previous"]:
			DirAccess.remove_absolute(_stage.path_join(name))
		DirAccess.remove_absolute(_stage)
		_stage = ""

func _exit_tree() -> void:
	_finish("")
