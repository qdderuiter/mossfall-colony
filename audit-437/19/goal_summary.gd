class_name GoalSummary
extends RefCounted
## Short progress labels for collection goals.


static func format_remaining(goal_id: String, current_count: int) -> String:
	var goal: Dictionary = Goals.row(goal_id)
	var condition: Dictionary = goal.get("check", {})
	if condition.get("kind") != "collect":
		return ""
	var remaining: int = Goals.remaining_for(goal_id, current_count)
	if remaining == 0:
		return "Done"
	var item: String = condition.item
	return "%d more %s" % [remaining, Items.item_name(item)]
