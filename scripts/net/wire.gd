class_name Wire
extends RefCounted
## Packs what goes over the network, and unpacks it without trusting it.

## Metres that a packed place can be from the middle of the site. Steps of a third of a centimetre.
const FAR := 109.0
const SMALLEST := 0.70710678


static func writer() -> StreamPeerBuffer:
	return StreamPeerBuffer.new()


static func reader(bytes: PackedByteArray) -> StreamPeerBuffer:
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	return b


static func left(b: StreamPeerBuffer) -> int:
	return b.get_size() - b.get_position()


# --- Places and directions ----------------------------------------------------------------------

static func put_place(b: StreamPeerBuffer, p: Vector3) -> void:
	b.put_16(_short(p.x))
	b.put_16(_short(p.y))
	b.put_16(_short(p.z))


static func get_place(b: StreamPeerBuffer) -> Vector3:
	var x := b.get_16()
	var y := b.get_16()
	var z := b.get_16()
	return Vector3(x, y, z) * (FAR / 32767.0)


static func _short(v: float) -> int:
	return clampi(roundi(v * 32767.0 / FAR), -32767, 32767) if is_finite(v) else 0


## A turn in four bytes: the three smaller parts of the quaternion.
static func put_turn(b: StreamPeerBuffer, q: Quaternion) -> void:
	var v := [q.x, q.y, q.z, q.w]
	var top := 0
	for i in 4:
		if absf(v[i]) > absf(v[top]):
			top = i
	var flip := -1.0 if v[top] < 0.0 else 1.0
	var out := top
	for i in 4:
		if i != top:
			out = out << 10 | clampi(roundi((v[i] * flip / SMALLEST * 0.5 + 0.5) * 1023.0), 0, 1023)
	b.put_u32(out)


static func get_turn(b: StreamPeerBuffer) -> Quaternion:
	var n := b.get_u32()
	var top := n >> 30 & 3
	var v := [0.0, 0.0, 0.0, 0.0]
	var sum := 0.0
	var at := 20
	for i in 4:
		if i != top:
			v[i] = ((n >> at & 1023) / 1023.0 * 2.0 - 1.0) * SMALLEST
			sum += v[i] * v[i]
			at -= 10
	v[top] = sqrt(maxf(0.0, 1.0 - sum))
	return Quaternion(v[0], v[1], v[2], v[3]).normalized()


## Where the last get_turn_after_place() was.
static var last_place := Vector3.ZERO


## A place and a turn, one after the other. Returns the turn.
static func get_turn_after_place(b: StreamPeerBuffer) -> Quaternion:
	last_place = get_place(b)
	return get_turn(b)


## Between -limit and limit in one byte.
static func put_small(b: StreamPeerBuffer, v: float, limit: float) -> void:
	b.put_8(clampi(roundi(v / limit * 127.0), -127, 127) if is_finite(v) else 0)


static func get_small(b: StreamPeerBuffer, limit: float) -> float:
	return clampf(b.get_8() / 127.0, -1.0, 1.0) * limit


static func put_vec(b: StreamPeerBuffer, v: Vector3, limit: float) -> void:
	put_small(b, v.x, limit)
	put_small(b, v.y, limit)
	put_small(b, v.z, limit)


static func get_vec(b: StreamPeerBuffer, limit: float) -> Vector3:
	var x := get_small(b, limit)
	var y := get_small(b, limit)
	var z := get_small(b, limit)
	return Vector3(x, y, z)


## Between 0 and 1 in one byte.
static func put_share(b: StreamPeerBuffer, v: float) -> void:
	b.put_u8(clampi(roundi(v * 255.0), 0, 255) if is_finite(v) else 0)


static func get_share(b: StreamPeerBuffer) -> float:
	return b.get_u8() / 255.0


# --- Whole messages -----------------------------------------------------------------------------

## Any plain value. Long ones are squeezed. (Objects never travel.)
static func pack(what: Variant) -> PackedByteArray:
	var raw := var_to_bytes(what)
	var out := PackedByteArray([0])
	if raw.size() < 200:
		out.append_array(raw)
		return out
	var tight := raw.compress(FileAccess.COMPRESSION_ZSTD)
	out.resize(5)
	out[0] = 1
	out.encode_u32(1, raw.size())
	out.append_array(tight)
	return out


## Null when it makes no sense. `limit` is the most it may unpack to, so that a few bytes cannot fill the memory.
static func unpack(bytes: PackedByteArray, limit := 1 << 25) -> Variant:
	if bytes.size() < 2:
		return null
	if bytes[0] == 0:
		return bytes_to_var(bytes.slice(1))
	if bytes.size() < 6:
		return null
	var size := bytes.decode_u32(1)
	if size <= 0 or size > limit:
		return null
	var raw := bytes.slice(5).decompress(size, FileAccess.COMPRESSION_ZSTD)
	return bytes_to_var(raw) if raw.size() == size else null
