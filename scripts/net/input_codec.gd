class_name InputCodec
extends RefCounted
## A WorkerInput on its way to the host. Sent every tick without waiting for an answer, so some get lost. What is
## held down is simply said again. What is pressed once is counted, and the host notices that the count has gone up.

const PRESSES := ["jump", "grab", "throw", "interact", "use"]
const SIZE := 37

static var _tools: Array = []

## Sender: how often each has been pressed so far. Receiver: the last counts seen.
var counts := PackedByteArray([0, 0, 0, 0, 0, 0])
var _was_using: bool = false
var _started: bool = false


## Every tool has the same number everywhere.
static func tool_number(id: String) -> int:
	if _tools.is_empty():
		_tools = Tuning.file("equipment")["tools"].keys()
	return _tools.find(id) + 1


static func tool_name(number: int) -> String:
	if _tools.is_empty():
		tool_number("")
	return _tools[number - 1] if number > 0 and number <= _tools.size() else ""


func write(i: WorkerInput, tick: int) -> PackedByteArray:
	var now := [i.jump, i.grab, i.throw, i.interact, i.use and not _was_using]
	_was_using = i.use
	for n in 5:
		if now[n]:
			counts[n] = (counts[n] + 1) & 255
	if i.trigger != "":
		counts[5] = (counts[5] + 1) & 255
	var b := Wire.writer()
	b.put_u32(tick)
	b.put_u8(int(i.run) | int(i.jump_held) << 1 | int(i.climb_down) << 2 | int(i.use) << 3 | int(i.aim_valid) << 4)
	Wire.put_small(b, i.move.x, 1.0)
	Wire.put_small(b, i.move.z, 1.0)
	Wire.put_small(b, i.drive.x, 1.0)
	Wire.put_small(b, i.drive.y, 1.0)
	b.put_data(counts)
	b.put_u8(tool_number(i.trigger))
	b.put_u8(tool_number(i.tool_id))
	for axis in 3:
		b.put_float(i.aim_point[axis])
	Wire.put_vec(b, i.aim_normal, 1.0)
	var kind := 0
	var id := 0
	if i.aim_valid and is_instance_valid(i.aim_body):
		if i.aim_body is MemberBody:
			kind = 1
			id = (i.aim_body as MemberBody).member.id
		elif i.aim_body is LooseBody:
			kind = 2
			id = (i.aim_body as LooseBody).net_id
	b.put_u8(kind)
	b.put_u32(id)
	return b.data_array


## The number of the tick a message was written in, or -1 if it is no such message.
static func tick_of(bytes: PackedByteArray) -> int:
	return bytes.decode_u32(0) if bytes.size() == SIZE else -1


## Puts a message into the input of the worker it is for. `loose` looks up loose bodies by their number.
func read(bytes: PackedByteArray, i: WorkerInput, building: Building, loose: Dictionary) -> void:
	var b := Wire.reader(bytes)
	b.get_u32()
	var flags := b.get_u8()
	i.run = flags & 1
	i.jump_held = flags >> 1 & 1
	i.climb_down = flags >> 2 & 1
	i.use = flags >> 3 & 1
	var valid := bool(flags >> 4 & 1)
	var x := Wire.get_small(b, 1.0)
	var z := Wire.get_small(b, 1.0)
	i.move = Vector3(x, 0, z).limit_length(1.0)
	x = Wire.get_small(b, 1.0)
	z = Wire.get_small(b, 1.0)
	i.drive = Vector2(x, z)
	var now: PackedByteArray = b.get_data(6)[1]
	var trigger := tool_name(b.get_u8())
	i.tool_id = tool_name(b.get_u8())
	var at := Vector3(b.get_float(), b.get_float(), b.get_float())
	i.aim_normal = Wire.get_vec(b, 1.0)
	i.aim_normal = i.aim_normal.normalized() if i.aim_normal.length() > 0.1 else Vector3.UP
	var kind := b.get_u8()
	var id := b.get_u32()
	i.aim_valid = valid and at.is_finite() and at.length() < 250.0
	i.aim_point = at if i.aim_valid else Vector3.ZERO
	i.aim_body = null
	if i.aim_valid:
		if kind == 1:
			i.aim_body = building.bodies.get(id)
		elif kind == 2 and is_instance_valid(loose.get(id)):
			i.aim_body = loose[id]
	# The first message only says where the counts stand.
	if _started:
		i.jump = i.jump or now[0] != counts[0]
		i.grab = i.grab or now[1] != counts[1]
		i.throw = i.throw or now[2] != counts[2]
		i.interact = i.interact or now[3] != counts[3]
		if now[4] != counts[4]:
			i.use = true
		if now[5] != counts[5]:
			i.trigger = trigger
	_started = true
	counts = now
