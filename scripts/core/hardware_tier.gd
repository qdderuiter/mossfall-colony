class_name HardwareTier
## Which graphics preset a PC can run with headroom to spare, judged from its specs alone. Errs low: AutoQuality only
## ever steps down from here, and the player can always pick a higher preset. Ultra is never picked for them.

const GIB := 1 << 30
const MIN_RAM_GIB := 7  # an "8 GB" PC reports a little under 8 GiB; below this it gets Low
const FULL_RAM_GIB := 15  # likewise for "16 GB", needed for High
const FULL_CORES := 8  # logical cores needed for High
# Desktop cards from the 60 class up: "RTX 4060 Ti", "RTX 3080", "RX 6650 XT", "RX 9070"
const STRONG_GPUS := "RTX\\s*[345]0[6-9]0|RX\\s*(6[6-9]|7[6-9]|90[67])\\d\\d"
# Laptop versions run well below the desktop card of the same name: "RTX 4060 Laptop GPU", "RX 6700M"
const MOBILE_GPUS := "Laptop|Mobile|Max-Q|RX\\s*\\d{4}[MS]\\b"


## The specs of this machine, read locally and never stored or sent anywhere.
static func current_specs() -> Dictionary:
	return {
		"type": RenderingServer.get_video_adapter_type(),
		"gpu": RenderingServer.get_video_adapter_name(),
		"cores": OS.get_processor_count(),
		"ram": int(OS.get_memory_info().get("physical", 0)),  # bytes; 0 or less when unknown
	}


## `Low`, `Medium` or `High` for `specs` (see current_specs).
static func recommend(specs: Dictionary) -> String:
	var level := _gpu_level(int(specs["type"]), String(specs["gpu"]))
	var ram: int = specs["ram"]
	var cores: int = specs["cores"]
	if ram > 0 and ram < MIN_RAM_GIB * GIB:
		level = 0
	elif cores < FULL_CORES or (ram > 0 and ram < FULL_RAM_GIB * GIB):
		level = mini(level, 1)
	return GameSettings.GRAPHICS_PRESET_ORDER[level]


## Index into GRAPHICS_PRESET_ORDER.
static func _gpu_level(type: int, gpu: String) -> int:
	if type == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
		return 1 if gpu.begins_with("Apple M") else 0
	if type != RenderingDevice.DEVICE_TYPE_DISCRETE_GPU:
		return 0
	if _matches(MOBILE_GPUS, gpu):
		return 1
	return 2 if _matches(STRONG_GPUS, gpu) else 1


static func _matches(pattern: String, text: String) -> bool:
	return RegEx.create_from_string(pattern).search(text) != null
