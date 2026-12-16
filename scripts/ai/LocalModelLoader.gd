extends RefCounted
## Locates and caches the shipped GGUF model outside .pck into user://models/.
## Never assumes a multi-GB GGUF is readable directly from res:// inside a .pck.

const DEFAULT_MODEL_FILENAME := "Qwen_Qwen3-1.7B-Q4_K_M.gguf"
const USER_MODELS_DIR := "user://models"
const MIN_GGUF_BYTES := 1024 * 1024  # 1 MiB sanity floor for real model weights
const COPY_CHUNK_BYTES := 8 * 1024 * 1024

# Official NobodyWho Hugging Face Q4_K_M GGUF checksums for integrity verification.
const KNOWN_SHA256 := {
	"Qwen_Qwen3-4B-Q4_K_M.gguf": "9aba1b4749ce09d4eee857a060f3b4cbf679d69fa95508a49bbc91c5f26f439a",
	"Qwen_Qwen3-1.7B-Q4_K_M.gguf": "3ebcddd7418577d7c6e64d35aece35fd4a7b7ac16aa75b84aa4179f257e656f0",
	"Qwen_Qwen3-0.6B-Q4_K_M.gguf": "168a5fd6091254189e2594764db1c66dd6b2984f0091f92a86f388bddd1d9bb2",
}


static func get_configured_filename() -> String:
	var env_name := OS.get_environment("AB_AI_MODEL_FILE").strip_edges()
	return env_name if not env_name.is_empty() else DEFAULT_MODEL_FILENAME


static func get_user_model_path(filename: String = "") -> String:
	var target := filename if not filename.is_empty() else get_configured_filename()
	return ProjectSettings.globalize_path(USER_MODELS_DIR).path_join(target)


static func get_sidecar_candidates(filename: String = "") -> Array[String]:
	var target := filename if not filename.is_empty() else get_configured_filename()
	var candidates: Array[String] = []

	var exe_dir := OS.get_executable_path().get_base_dir()
	if not exe_dir.is_empty():
		# Windows/Linux exported layout: <GameDir>/models/<file>.gguf
		candidates.append(exe_dir.path_join("models").path_join(target))
		# macOS .app bundle layout: FortressCup.app/Contents/MacOS/../Resources/models/<file>.gguf
		candidates.append(exe_dir.path_join("../Resources/models").path_join(target).simplify_path())

	# Editor / source checkout layout (gitignored local folder, NOT packed into .pck)
	var project_root := ProjectSettings.globalize_path("res://")
	if not project_root.is_empty():
		candidates.append(project_root.path_join("models").path_join(target))

	return candidates


static func is_valid_gguf(abs_path: String, min_bytes: int = MIN_GGUF_BYTES, require_chat_template: bool = false) -> bool:
	if abs_path.is_empty() or not FileAccess.file_exists(abs_path):
		return false
	var f := FileAccess.open(abs_path, FileAccess.READ)
	if f == null:
		return false
	var size := f.get_length()
	if size < min_bytes:
		f.close()
		return false
	var header := f.get_buffer(24)
	if header.size() < 24:
		f.close()
		return false
	var magic := header.slice(0, 4).get_string_from_ascii()
	if magic != "GGUF":
		f.close()
		return false
	var version := header.decode_u32(4)
	if version != 2 and version != 3:
		f.close()
		return false
	if require_chat_template:
		var has_tpl := _has_gguf_chat_template(f, size)
		f.close()
		return has_tpl
	f.close()
	return true


static func _has_gguf_chat_template(f: FileAccess, file_len: int) -> bool:
	## Walks the GGUF KV metadata table (using seek over large arrays) to verify
	## tokenizer.chat_template exists and is non-empty anywhere in the metadata header.
	f.seek(8)  # skip magic (4) + version (4)
	var _tensor_count := f.get_64()
	var kv_count := f.get_64()
	if kv_count <= 0 or kv_count > 4096:
		return false
	for _i in range(kv_count):
		if f.get_position() + 12 > file_len:
			return false
		var key_len := f.get_64()
		if key_len <= 0 or key_len > 4096 or f.get_position() + key_len + 4 > file_len:
			return false
		var key := f.get_buffer(key_len).get_string_from_utf8()
		var vtype := f.get_32()
		if key == "tokenizer.chat_template":
			if vtype != 8:
				return false
			var tpl_len := f.get_64()
			if tpl_len <= 0 or f.get_position() + tpl_len > file_len:
				return false
			var tpl := f.get_buffer(mini(tpl_len, 8192)).get_string_from_utf8()
			return not tpl.strip_edges().is_empty()
		if not _skip_gguf_value(f, vtype, file_len):
			return false
	return false


static func _skip_gguf_value(f: FileAccess, vtype: int, file_len: int) -> bool:
	var fixed_width := _gguf_scalar_width(vtype)
	if fixed_width > 0:
		if f.get_position() + fixed_width > file_len:
			return false
		f.seek(f.get_position() + fixed_width)
		return true
	if vtype == 8:  # STRING
		if f.get_position() + 8 > file_len:
			return false
		var slen := f.get_64()
		if slen < 0 or f.get_position() + slen > file_len:
			return false
		f.seek(f.get_position() + slen)
		return true
	if vtype == 9:  # ARRAY
		if f.get_position() + 12 > file_len:
			return false
		var elem_type := f.get_32()
		var count := f.get_64()
		if count < 0 or count > 10_000_000:
			return false
		var elem_w := _gguf_scalar_width(elem_type)
		if elem_w > 0:
			var jump := count * elem_w
			if f.get_position() + jump > file_len:
				return false
			f.seek(f.get_position() + jump)
			return true
		for _j in range(count):
			if not _skip_gguf_value(f, elem_type, file_len):
				return false
		return true
	return false


static func _gguf_scalar_width(vtype: int) -> int:
	match vtype:
		0, 1, 7:  # UINT8, INT8, BOOL
			return 1
		2, 3:  # UINT16, INT16
			return 2
		4, 5, 6:  # UINT32, INT32, FLOAT32
			return 4
		10, 11, 12:  # UINT64, INT64, FLOAT64
			return 8
		_:
			return 0


static func verify_sha256(abs_path: String, expected_hex: String) -> bool:
	if expected_hex.is_empty() or not FileAccess.file_exists(abs_path):
		return false
	var ctx := HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA256) != OK:
		return false
	var f := FileAccess.open(abs_path, FileAccess.READ)
	if f == null:
		return false
	while f.get_position() < f.get_length():
		var chunk := f.get_buffer(COPY_CHUNK_BYTES)
		if chunk.is_empty():
			break
		ctx.update(chunk)
	f.close()
	var actual := ctx.finish().hex_encode().to_lower()
	return actual == expected_hex.to_lower()


static func resolve_ready_model_path(filename: String = "", min_bytes: int = MIN_GGUF_BYTES, require_chat_template: bool = true) -> Dictionary:
	## Resolves an immediately usable model path without copying.
	## Returns: {status: "ready"|"needs_copy"|"missing", path: String, source_path: String, dest_path: String}
	var env_path := OS.get_environment("AB_AI_MODEL_PATH").strip_edges()
	if not env_path.is_empty():
		var abs_env := env_path
		if env_path.begins_with("user://") or env_path.begins_with("res://"):
			abs_env = ProjectSettings.globalize_path(env_path)
		if is_valid_gguf(abs_env, min_bytes, require_chat_template):
			return {"status": "ready", "path": abs_env, "source_path": abs_env, "dest_path": abs_env}
		return {"status": "missing", "path": "", "source_path": abs_env, "dest_path": abs_env}

	var target := filename if not filename.is_empty() else get_configured_filename()
	var dest := get_user_model_path(target)
	if is_valid_gguf(dest, min_bytes, require_chat_template):
		return {"status": "ready", "path": dest, "source_path": dest, "dest_path": dest}

	for cand in get_sidecar_candidates(target):
		if is_valid_gguf(cand, min_bytes, require_chat_template):
			return {"status": "needs_copy", "path": "", "source_path": cand, "dest_path": dest}

	return {"status": "missing", "path": "", "source_path": "", "dest_path": dest}


static func copy_to_user_atomic(
	source_path: String,
	dest_path: String,
	progress_cb: Callable = Callable(),
	min_bytes: int = MIN_GGUF_BYTES,
	require_chat_template: bool = true
) -> Error:
	## Copies a sidecar GGUF into user://models/<file>.part, validates it, and renames atomically.
	if not is_valid_gguf(source_path, min_bytes, require_chat_template):
		return ERR_FILE_CORRUPT
	var dest_dir := dest_path.get_base_dir()
	var mk_err := DirAccess.make_dir_recursive_absolute(dest_dir)
	if mk_err != OK and mk_err != ERR_ALREADY_EXISTS:
		return mk_err

	var src := FileAccess.open(source_path, FileAccess.READ)
	if src == null:
		return FileAccess.get_open_error()
	var total := src.get_length()
	var part_path := dest_path + ".%d.part" % OS.get_process_id()
	var dst := FileAccess.open(part_path, FileAccess.WRITE)
	if dst == null:
		src.close()
		return FileAccess.get_open_error()

	var copied := 0
	var last_pct := -1
	while copied < total:
		var chunk := src.get_buffer(mini(COPY_CHUNK_BYTES, total - copied))
		if chunk.is_empty():
			break
		dst.store_buffer(chunk)
		copied += chunk.size()
		var pct := int(floor(float(copied) / float(maxi(1, total)) * 100.0))
		if progress_cb.is_valid() and pct != last_pct:
			last_pct = pct
			progress_cb.call(pct, copied, total)
	src.close()
	dst.flush()
	dst.close()

	if copied != total or not is_valid_gguf(part_path, min_bytes, require_chat_template):
		DirAccess.remove_absolute(part_path)
		return ERR_FILE_CORRUPT

	# Two instances can warm up simultaneously on the same computer.
	if is_valid_gguf(dest_path, min_bytes, require_chat_template):
		DirAccess.remove_absolute(part_path)
		return OK
	var ren_err := DirAccess.rename_absolute(part_path, dest_path)
	if ren_err != OK:
		DirAccess.remove_absolute(part_path)
		if is_valid_gguf(dest_path, min_bytes, require_chat_template): return OK
		return ren_err
	return OK
