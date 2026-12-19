class_name GoalSummary
extends RefCounted
## Formats collection progress for the colony log.


static func format_remaining(goal_id: String, current_count: int) -> String:
	var goal_check: Dictionary = Goals.row(goal_id).get("check", {})
	if goal_check.get("kind") != "collect":
		return ""
	var remaining := Goals.remaining_for(goal_id, current_count)
	if remaining == 0:
		return "Done"
	return "%d more %s" % [remaining, Items.item_name(goal_check.item)]
