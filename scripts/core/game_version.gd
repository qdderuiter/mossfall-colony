class_name GameVersion
## The build's version, read from the `VERSION` file at the project root (the file release-please bumps).

const PATH := "res://VERSION"
const UNKNOWN := "v?"  # shown when the file is missing from a build


## "v0.0.1": the trimmed content of `VERSION` with a leading "v".
static func text() -> String:
	if not FileAccess.file_exists(PATH):
		return UNKNOWN
	var number := FileAccess.get_file_as_string(PATH).strip_edges()
	return "v" + number if not number.is_empty() else UNKNOWN
