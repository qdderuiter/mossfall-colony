class_name GoalSummary14
extends RefCounted
## Formats collection progress for the colony log.


static func format_remaining(goal_id: String, current_count: int) -> String:
	var goal: Dictionary = Goals14.row(goal_id)
	var check: Dictionary = goal.get("check", {})
	if check.get("kind") != "collect":
		return ""
	var remaining: int = Goals14.remaining_for(goal_id, current_count)
	if remaining == 0:
		return "Done"
	return "%d more %s" % [remaining, Items.item_name(check.item)]
