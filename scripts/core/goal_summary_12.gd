class_name GoalSummary12
extends RefCounted
## Short progress labels for collection goals.

static func format_remaining(goal_id: String, current_count: int) -> String:
	var goal := Goals12.row(goal_id)
	if goal.is_empty() or goal.check.kind != "collect":
		return ""
	var remaining := Goals12.remaining_for(goal_id, current_count)
	if remaining == 0:
		return "Done"
	return "%d more %s" % [remaining, Items.item_name(goal.check.item)]
