class_name Jobs
extends RefCounted
## The work a settler can do: one row in JOBS plus one behaviour method per job.
## A behaviour takes (settler, game seconds) and returns false when there is nothing to do (the settler then strolls).
## Row keys: name, color, icon (polylines in a -1..1 square), work, and for jobs that tend buildings
## "buildings": the ids tended, or [] for any machine that is not a farm.

const DEFAULT := "technician"  # what a new settler and every settler of an old save does
const FARM_IDS: Array[String] = ["grow_dome", "garden_plot"]
const PLOT_ID := "garden_plot"  # worked, not stood beside: one farmer serves every plot
const JOB_RETRY := 2.0  # game seconds between looks for something to do
const HAUL_CARRY := 5  # units a hauler carries in one trip
const HAUL_PACE := 0.7  # walking speed with a load, as a share of the normal speed
const SURVEY_SECONDS := 12.0  # game seconds a prospector studies a deposit before marking it

## A static var, not a const, so a mod or a test can add a row.
static var JOBS := {
	"technician": {"name": "Technician", "color": Color(1.0, 0.72, 0.38), "buildings": [], "work": Jobs._tend,
		"icon": [[Vector2(-0.8, 0.8), Vector2(0.15, -0.15)], [Vector2(0.75, -0.75), Vector2(0.4, -0.4), Vector2(0.15, -0.45),
			Vector2(0.1, -0.75), Vector2(0.45, -0.9)]]},
	"hauler": {"name": "Hauler", "color": Color(0.55, 0.85, 0.95), "work": Jobs._haul,
		"icon": [[Vector2(-0.75, -0.55), Vector2(0.75, -0.55), Vector2(0.75, 0.75), Vector2(-0.75, 0.75), Vector2(-0.75, -0.55)],
			[Vector2(-0.75, -0.1), Vector2(0.75, -0.1)]]},
	"farmer": {"name": "Farmer", "color": Color(0.55, 0.95, 0.60), "buildings": FARM_IDS, "work": Jobs._farm,
		"icon": [[Vector2(0, 0.85), Vector2(0, -0.1)], [Vector2(0, 0.1), Vector2(-0.8, -0.2), Vector2(-0.55, -0.75), Vector2(0, 0.1)],
			[Vector2(0, -0.1), Vector2(0.8, -0.35), Vector2(0.45, -0.9), Vector2(0, -0.1)]]},
	"prospector": {"name": "Prospector", "color": Color(0.90, 0.65, 1.0), "work": Jobs._prospect,
		"icon": [[Vector2(-0.2, -0.85), Vector2(0.35, -0.55), Vector2(0.4, 0.05), Vector2(-0.1, 0.4), Vector2(-0.65, 0.15),
			Vector2(-0.7, -0.45), Vector2(-0.2, -0.85)], [Vector2(0.25, 0.25), Vector2(0.85, 0.85)]]},
}


## Stands next to a machine (technician) or a farm (farmer) and speeds it up.
static func _tend(s: Settler, dt: float) -> bool:
	if s.job != null and (not is_instance_valid(s.job) or s.job.world == null or not s.colony.may_tend(s, s.job)):
		s.drop_job()
	if s.job == null:
		s.job_wait -= dt
		if s.job_wait <= 0.0:
			s.job_wait = JOB_RETRY
			s.job = s.colony.assign_job(s)
	if s.job == null:
		return false
	s.walk_to(s.tend_cell(), dt)
	return true


## Plants and harvests garden plots, and tends a grow dome while no plot needs anything.
static func _farm(s: Settler, dt: float) -> bool:
	if not s.job is GardenPlot and s.colony.plot_work_waiting(s):
		s.drop_job()
		s.job_wait = 0.0
	if not _tend(s, dt):
		return false
	if s.job is GardenPlot and s.is_tending(s.job):
		(s.job as GardenPlot).farm()
	return true


## Carries items from a source to a storage, by hand. The claim is shared with the drones.
static func _haul(s: Settler, dt: float) -> bool:
	var logistics := s.world.logistics
	if s.haul.is_empty():
		s.job_wait -= dt
		if s.job_wait > 0.0:
			return false
		s.job_wait = JOB_RETRY
		var from := s.world.building_at(s.haul_from)
		var to := s.world.building_at(s.haul_to)
		if s.cargo.is_empty():
			s.haul = logistics.find_haul(s.world, s.home.cell, Colony.WORK_RANGE, HAUL_CARRY, from, to)
		else:
			s.haul = logistics.find_drop(s.world, s.home, Colony.WORK_RANGE, s.cargo.item, s.cargo.count, to)
		if s.haul.is_empty():
			return false
	var source = s.haul.source  # untyped: both ends may have been removed since the claim
	var dest = s.haul.dest
	if not is_instance_valid(source) or not is_instance_valid(dest):
		s.release_haul()
		return false
	var target: Building = source if s.cargo.is_empty() else dest
	var arrived := s.walk_to(s.cell_beside(target), (dt if s.cargo.is_empty() else dt * HAUL_PACE) * Mood.work_speed(s))
	if not s.is_beside(target):
		if arrived:  # no way there
			s.release_haul()
		return true
	if s.cargo.is_empty():
		var got: int = source.take_item(s.haul.item, s.haul.count)
		logistics.release_source(s.haul)
		if got > 0:
			s.cargo = {"item": s.haul.item, "count": got}
		else:
			logistics.release_dest(s.haul)
			s.haul = {}
		return true
	var left: int = dest.deliver(s.cargo.item, s.cargo.count)
	logistics.release_dest(s.haul)
	s.haul = {}
	s.cargo = {"item": s.cargo.item, "count": left} if left > 0 else {}
	s.job_wait = 0.0
	return true


## Walks out to the nearest unmarked deposit, studies it and adds it to the HUD deposit list.
static func _prospect(s: Settler, dt: float) -> bool:
	if s.prospect == Settler.NO_CELL:
		s.job_wait -= dt
		if s.job_wait > 0.0:
			return false
		s.job_wait = JOB_RETRY
		s.prospect = s.colony.next_prospect(s)
		s.survey = SURVEY_SECONDS
		if s.prospect == Settler.NO_CELL:
			return false
	# A deposit across water has no path: walk_to is true at once and it is marked from afar.
	if not s.walk_to(s.colony.nearest_free(s.prospect), dt):
		return true
	s.survey -= dt * Mood.work_speed(s)
	if s.survey <= 0.0:
		s.colony.mark_deposit(s, s.prospect)
		s.prospect = Settler.NO_CELL
		s.job_wait = 0.0
	return true
