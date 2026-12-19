class_name GoalSummary13
extends RefCounted
## Formats collection progress for the colony log.


static func format_remaining(goal_id: String, current_count: int) -> String:
	var goal_check: Dictionary = Goals13.row(goal_id).get("check", {})
	if goal_check.get("kind") != "collect":
		return ""
	var remaining := Goals13.remaining_for(goal_id, current_count)
	if remaining == 0:
		return "Done"
	return "%d more %s" % [remaining, Items.item_name(goal_check.item)]
