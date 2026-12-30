## Machines that make something: a saw bench, a press and a mixer. How far each is with
## its job follows from the turns its shaft has made, so nothing is stepped and an edit
## or a pause loses no work. A machine that stands still costs one comparison a frame.
## No scene nodes, and no items: whoever has those listens to MachineWorks.worked.
class_name Workshop

const Kind := RotationParts.Kind
## Turns of the shaft one job takes.
const TURNS := {Kind.SAWMILL: 2.0, Kind.PRESS: 3.0, Kind.MIXER: 4.0}


class Job:
	var id: int
	var shape: RotationParts.Shape
	var rotor: int
	## Jobs finished since the machine was placed or loaded, and how far the next one is (0 to 1).
	var done := 0
	var part := 0.0


var jobs: Array[Job] = []
var _turning: RotationSim


func _init(turning: RotationSim) -> void:
	_turning = turning
	for i in turning.ids.size():
		if not TURNS.has(turning.shapes[i].kind):
			continue
		var job := Job.new()
		job.id = turning.ids[i]
		job.shape = turning.shapes[i]
		job.rotor = turning.first[i]
		_read(job)
		jobs.append(job)


func _read(job: Job) -> void:
	var all: float = _turning.turns(job.id) / TURNS[job.shape.kind]
	job.done = floori(all)
	job.part = all - job.done


## Call after the RotationSim's update. Returns the jobs that finished something.
func update() -> Array[Job]:
	var finished: Array[Job] = []
	for job in jobs:
		if _turning.rpm[job.rotor] == 0:
			continue
		var before := job.done
		_read(job)
		if job.done > before:
			finished.append(job)
	return finished
