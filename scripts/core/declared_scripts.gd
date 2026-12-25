class_name DeclaredScripts
## Finds the scripts that declare a constant, so that a script can add a row to a table without a list in a shared
## file (#1050). The caller reads the row from the script: `script.get(constant)`.

static var folders_read := 0
static var _found := {}  # [constant, roots] -> its scripts


## Every script below `roots` that declares `constant` itself, sorted by path. An inherited constant does not count.
## A script that does not load stays in the list, so the caller's read of its constant fails too.
static func with_constant(constant: StringName, roots: PackedStringArray) -> Array[Script]:
	var key := [constant, roots]
	if not _found.has(key):
		_found[key] = _search(constant, roots)
	return _found[key]


static func _search(constant: StringName, roots: PackedStringArray) -> Array[Script]:
	var paths: PackedStringArray = []
	for root in roots:
		_add_scripts_below(root, paths)
	paths.sort()
	var scripts: Array[Script] = []
	for path in paths:
		var script := load(path) as Script
		if not _is_usable(script):
			push_error("%s does not load, so its %s is unknown" % [path, constant])
			scripts.append(script)
		elif script.get_script_constant_map().has(constant):
			scripts.append(script)
	scripts.make_read_only()
	return scripts


## A script with a compile error does load, but without its constants.
static func _is_usable(script: Script) -> bool:
	return script != null and (script.can_instantiate() or script.is_abstract())


## An export renames its scripts; `ResourceLoader` still lists them under their source names, DirAccess does not.
static func _add_scripts_below(folder: String, paths: PackedStringArray) -> void:
	folders_read += 1
	for entry in ResourceLoader.list_directory(folder):
		var path := folder.path_join(entry)
		if entry.ends_with("/"):
			_add_scripts_below(path.trim_suffix("/"), paths)
		elif entry.ends_with(".gd"):
			paths.append(path)
