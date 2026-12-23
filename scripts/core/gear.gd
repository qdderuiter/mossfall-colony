class_name Gear
## The colonist's own upgrades: one item per slot, worn from the inventory bar. Pure data plus
## lookups. A tier is an index into a slot's rows; tier 0 is what every colonist starts with and is
## not an item. Upgrade items are made at the fabricator (see Recipes).

const BASE_SLOTS := 8  # inventory slots without a backpack

const GOAL_EVENT := "gear_"  # plus the slot name, sent to the colony log when that slot is upgraded

## slot -> {"label": short name on the gear bar, "tiers": [{"item", "value", "badge", "effect"}]}.
## value: tool = mining speed factor, backpack = extra inventory slots, boots = walk speed factor.
## A base row also names its "icon": it has no item to take one from (see icon).
const GEAR := {
	"tool": {"label": "Pick", "tiers": [
		{"item": "", "icon": "tool_mk1", "value": 1.0, "badge": "Mk1", "effect": "mines at normal speed"},
		{"item": "tool_mk2", "value": 1.4, "badge": "Mk2", "effect": "mines 1.4x as fast"},
		{"item": "tool_mk3", "value": 2.0, "badge": "Mk3", "effect": "mines 2x as fast"},
	]},
	"backpack": {"label": "Pack", "tiers": [
		{"item": "", "icon": "backpack_0", "value": 0, "badge": "-", "effect": "no backpack"},
		{"item": "backpack_1", "value": 4, "badge": "+4", "effect": "carries 4 more slots"},
		{"item": "backpack_2", "value": 8, "badge": "+8", "effect": "carries 8 more slots"},
	]},
	"boots": {"label": "Boots", "tiers": [
		{"item": "", "icon": "boots_0", "value": 1.0, "badge": "-", "effect": "walks at normal speed"},
		{"item": "boots_1", "value": 1.1, "badge": "+10%", "effect": "walks 10% faster"},
		{"item": "boots_2", "value": 1.2, "badge": "+20%", "effect": "walks 20% faster"},
	]},
}


## A colonist with nothing upgraded: slot -> tier.
static func base() -> Dictionary:
	var out := {}
	for slot: String in GEAR:
		out[slot] = 0
	return out


static func row(slot: String, tier: int) -> Dictionary:
	return GEAR[slot].tiers[tier]


## The icon id of a gear slot at `tier`: the worn item's, or the base row's own picture.
static func icon(slot: String, tier: int) -> String:
	var worn := row(slot, tier)
	return worn.get("icon", worn.item)


static func value(slot: String, tier: int) -> float:
	return float(row(slot, tier).value)


static func max_tier(slot: String) -> int:
	return GEAR[slot].tiers.size() - 1


## The gear slot `item` is worn in, "" when it is not gear.
static func slot_of(item: String) -> String:
	for slot: String in GEAR:
		if tier_of(slot, item) > 0:
			return slot
	return ""


## The tier `item` has in `slot` (0 when it is not an upgrade for that slot).
static func tier_of(slot: String, item: String) -> int:
	for tier in range(1, max_tier(slot) + 1):
		if row(slot, tier).item == item:
			return tier
	return 0
