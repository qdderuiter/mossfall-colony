class_name GoalSummary17
extends RefCounted
## Formats collection progress for the colony log.


static func format_remaining(goal_id: String, current_count: int) -> String:
	var check: Dictionary = Goals17.row(goal_id).get("check", {})
	if check.get("kind") != "collect":
		return ""
	var remaining: int = Goals17.remaining_for(goal_id, current_count)
	if remaining == 0:
		return "Done"
	return "%d more %s" % [remaining, Items.item_name(check.item)]
