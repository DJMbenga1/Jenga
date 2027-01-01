class_name FrameSolver
extends RefCounted
## Static equilibrium of rigid blocks joined by elastic connections.
##
## Every member is a rigid block with three translations and three rotations. Every joint is a
## spring with axial, shear and rotational stiffness acting at a point. Solving K x = f by
## preconditioned conjugate gradient yields the force and moment carried by every joint, so
## uneven support, cantilevers, overturning and load redistribution need no special cases.
##
## The preconditioner has two parts. Each block is first balanced against its own connections. That
## alone is slow in a tower, where a change at the foot has to travel to the roof one joint per round,
## so whole storeys are also balanced against each other as rigid pieces (`group`), directly.
## Together they need about 40 rounds where the first part alone takes 200.
##
## The class touches nothing outside its own arrays, which makes it safe on a worker thread.

const UNITS: Array[Vector3] = [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
## Smaller structures do without the storeys.
const LEAST_FOR_GROUPS := 60

var node_count: int = 0
var force := PackedVector3Array()
var torque := PackedVector3Array()
## Where each node is, and which storey it belongs to (0 .. groups - 1).
var place := PackedVector3Array()
var group := PackedInt32Array()
var groups: int = 0
## Index `node_count` is the ground, which never moves.
var ja := PackedInt32Array()
var jb := PackedInt32Array()
var ra := PackedVector3Array()
var rb := PackedVector3Array()
var axis := PackedVector3Array()
var kn := PackedFloat64Array()
var ks := PackedFloat64Array()
var kr := PackedFloat64Array()

## Warm start on input, solution on output.
var u := PackedVector3Array()
var w := PackedVector3Array()

var joint_force := PackedVector3Array()
var joint_moment := PackedVector3Array()
var iterations: int = 0
var residual: float = 0.0
var elapsed_ms: float = 0.0

var tolerance: float = 0.002
var max_iterations: int = 400

## Inverse of every node's own 6 x 6 block, as four 3 x 3 parts.
var _uu: Array[Basis] = []
var _uw: Array[Basis] = []
var _wu: Array[Basis] = []
var _ww: Array[Basis] = []
## Offset of a node from the middle of its storey.
var _arm := PackedVector3Array()
## Factor of the stiffness between storeys, row by row, with the diagonal inverted.
var _low: Array[PackedFloat64Array] = []


func solve() -> void:
	var started := Time.get_ticks_usec()
	var n := node_count
	var size := n + 1
	u.resize(size)
	w.resize(size)
	u[n] = Vector3.ZERO
	w[n] = Vector3.ZERO
	if n < LEAST_FOR_GROUPS or group.size() < n:
		groups = 0
	_invert_blocks()
	if groups > 0:
		_factor_storeys()

	var ax_u := PackedVector3Array()
	var ax_w := PackedVector3Array()
	var r_u := PackedVector3Array()
	var r_w := PackedVector3Array()
	var z_u := PackedVector3Array()
	var z_w := PackedVector3Array()
	ax_u.resize(size)
	ax_w.resize(size)
	r_u.resize(size)
	r_w.resize(size)
	z_u.resize(size)
	z_w.resize(size)
	_apply(u, w, ax_u, ax_w)
	_precondition(force, torque, z_u, z_w)
	var norm_b := 0.0
	for i in n:
		norm_b += force[i].dot(z_u[i]) + torque[i].dot(z_w[i])
		r_u[i] = force[i] - ax_u[i]
		r_w[i] = torque[i] - ax_w[i]
	_precondition(r_u, r_w, z_u, z_w)
	var p_u := z_u.duplicate()
	var p_w := z_w.duplicate()
	var rz := 0.0
	for i in n:
		rz += r_u[i].dot(z_u[i]) + r_w[i].dot(z_w[i])
	var target := maxf(norm_b, 1e-12) * tolerance * tolerance

	iterations = 0
	while iterations < max_iterations and rz > target:
		iterations += 1
		_apply(p_u, p_w, ax_u, ax_w)
		var pap := 0.0
		for i in n:
			pap += p_u[i].dot(ax_u[i]) + p_w[i].dot(ax_w[i])
		if pap <= 1e-20:
			break
		var alpha := rz / pap
		for i in n:
			u[i] += p_u[i] * alpha
			w[i] += p_w[i] * alpha
			r_u[i] -= ax_u[i] * alpha
			r_w[i] -= ax_w[i] * alpha
		_precondition(r_u, r_w, z_u, z_w)
		var rz_next := 0.0
		for i in n:
			rz_next += r_u[i].dot(z_u[i]) + r_w[i].dot(z_w[i])
		var beta := rz_next / rz
		rz = rz_next
		for i in n:
			p_u[i] = z_u[i] + p_u[i] * beta
			p_w[i] = z_w[i] + p_w[i] * beta

	residual = sqrt(maxf(rz, 0.0) / maxf(norm_b, 1e-12))
	_extract()
	elapsed_ms = (Time.get_ticks_usec() - started) / 1000.0


static func _plus(a: Basis, b: Basis) -> Basis:
	return Basis(a.x + b.x, a.y + b.y, a.z + b.z)


static func _minus(a: Basis) -> Basis:
	return Basis(-a.x, -a.y, -a.z)


## The stiffness each node feels with all others held still, inverted.
func _invert_blocks() -> void:
	var zero := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	for part: Array[Basis] in [_uu, _uw, _wu, _ww]:
		part.resize(node_count + 1)
		part.fill(zero)
	for j in ja.size():
		var n := axis[j]
		var shear := ks[j]
		var k := kn[j] - shear
		var s := Basis(n * (n.x * k) + Vector3(shear, 0, 0), n * (n.y * k) + Vector3(0, shear, 0), n * (n.z * k) + Vector3(0, 0, shear))
		var turn := Basis.from_scale(Vector3.ONE * -kr[j])
		for side in 2:
			var i := ja[j] if side == 0 else jb[j]
			var r := ra[j] if side == 0 else rb[j]
			var x := Basis(Vector3(0, r.z, -r.y), Vector3(-r.z, 0, r.x), Vector3(r.y, -r.x, 0))
			var sx := s * x
			_uu[i] = _plus(_uu[i], s)
			_uw[i] = _plus(_uw[i], sx)
			_ww[i] = _plus(_ww[i], _plus(x * sx, turn))
	for i in node_count:
		if _uu[i].determinant() == 0.0:
			continue
		var b := _minus(_uw[i])
		var ai := _uu[i].inverse()
		var aib := ai * b
		var si := _minus(_plus(_ww[i], b.transposed() * aib)).inverse()
		var t := aib * si
		_uu[i] = _plus(ai, t * aib.transposed())
		_uw[i] = _minus(t)
		_wu[i] = _uw[i].transposed()
		_ww[i] = si


## Stiffness between storeys that move as rigid pieces: a small dense matrix, Cholesky-factored.
func _factor_storeys() -> void:
	var size := groups * 6
	var center := PackedVector3Array()
	var count := PackedInt32Array()
	center.resize(groups)
	count.resize(groups)
	for i in node_count:
		center[group[i]] += place[i]
		count[group[i]] += 1
	_arm.resize(node_count)
	for i in node_count:
		_arm[i] = place[i] - center[group[i]] / count[group[i]]
	var m: Array[PackedFloat64Array] = []
	for i in size:
		var row := PackedFloat64Array()
		row.resize(size)
		m.append(row)
	for j in ja.size():
		var a := ja[j]
		var b := jb[j]
		var ga := group[a] if a < node_count else -1
		var gb := group[b] if b < node_count else -1
		if ga == gb:
			continue  # Within a storey nothing stretches.
		var n := axis[j]
		var shear := ks[j]
		var k := kn[j] - shear
		var xa := ra[j] + (_arm[a] if ga >= 0 else Vector3.ZERO)
		var xb := rb[j] + (_arm[b] if gb >= 0 else Vector3.ZERO)
		for side in 2:
			var g := ga if side == 0 else gb
			if g < 0:
				continue
			var x := xa if side == 0 else xb
			var way := -1.0 if side == 0 else 1.0
			for c in 6:
				var e := UNITS[c % 3] * way
				var gap := e if c < 3 else e.cross(x)
				var f := gap * shear + n * (n.dot(gap) * k)
				var turn := e * kr[j] if c >= 3 else Vector3.ZERO
				var col := g * 6 + c
				if gb >= g:
					_add(m, gb * 6, col, f, xb.cross(f) + turn)
				if ga >= g:
					_add(m, ga * 6, col, -f, -xa.cross(f) - turn)
	_low.clear()
	for i in size:
		var row := m[i]
		var own := row[i]
		for j in i:
			var other := _low[j]
			var sum := row[j]
			for q in j:
				sum -= row[q] * other[q]
			row[j] = sum * other[j]
			row[i] -= row[j] * row[j]
		row[i] = 1.0 / sqrt(maxf(row[i], absf(own) * 1e-6 + 1e-9))
		row.resize(i + 1)
		_low.append(row)


func _add(m: Array[PackedFloat64Array], o: int, col: int, f: Vector3, t: Vector3) -> void:
	m[o][col] += f.x
	m[o + 1][col] += f.y
	m[o + 2][col] += f.z
	m[o + 3][col] += t.x
	m[o + 4][col] += t.y
	m[o + 5][col] += t.z


func _precondition(in_u: PackedVector3Array, in_w: PackedVector3Array,
		out_u: PackedVector3Array, out_w: PackedVector3Array) -> void:
	for i in node_count:
		var a := in_u[i]
		var b := in_w[i]
		out_u[i] = _uu[i] * a + _uw[i] * b
		out_w[i] = _wu[i] * a + _ww[i] * b
	if groups == 0:
		return
	var move := PackedVector3Array()
	var turn := PackedVector3Array()
	move.resize(groups)
	turn.resize(groups)
	for i in node_count:
		var g := group[i]
		move[g] += in_u[i]
		turn[g] += in_w[i] + _arm[i].cross(in_u[i])
	var size := groups * 6
	var y := PackedFloat64Array()
	y.resize(size)
	for i in size:
		y[i] = (move[i / 6] if i % 6 < 3 else turn[i / 6])[i % 3]
	for i in size:
		var row := _low[i]
		var sum := y[i]
		for q in i:
			sum -= row[q] * y[q]
		y[i] = sum * row[i]
	for i in range(size - 1, -1, -1):
		var row := _low[i]
		var v := y[i] * row[i]
		y[i] = v
		for q in i:
			y[q] -= row[q] * v
	for g in groups:
		var o := g * 6
		move[g] = Vector3(y[o], y[o + 1], y[o + 2])
		turn[g] = Vector3(y[o + 3], y[o + 4], y[o + 5])
	for i in node_count:
		var g := group[i]
		out_u[i] += move[g] + turn[g].cross(_arm[i])
		out_w[i] += turn[g]

func _apply(x_u: PackedVector3Array, x_w: PackedVector3Array,
		out_u: PackedVector3Array, out_w: PackedVector3Array) -> void:
	out_u.fill(Vector3.ZERO)
	out_w.fill(Vector3.ZERO)
	for j in ja.size():
		var a := ja[j]
		var b := jb[j]
		var arm_a := ra[j]
		var arm_b := rb[j]
		var wa := x_w[a]
		var wb := x_w[b]
		var n := axis[j]
		var shear_k := ks[j]
		var d := x_u[b] + wb.cross(arm_b) - x_u[a] - wa.cross(arm_a)
		var f := d * shear_k + n * (n.dot(d) * (kn[j] - shear_k))
		var m := (wb - wa) * kr[j]
		out_u[b] += f
		out_w[b] += arm_b.cross(f) + m
		out_u[a] -= f
		out_w[a] -= arm_a.cross(f) + m
	var ground := node_count
	out_u[ground] = Vector3.ZERO
	out_w[ground] = Vector3.ZERO


func _extract() -> void:
	joint_force.resize(ja.size())
	joint_moment.resize(ja.size())
	for j in ja.size():
		var a := ja[j]
		var b := jb[j]
		var d := u[b] + w[b].cross(rb[j]) - u[a] - w[a].cross(ra[j])
		joint_force[j] = d * ks[j] + axis[j] * (axis[j].dot(d) * (kn[j] - ks[j]))
		joint_moment[j] = (w[b] - w[a]) * kr[j]
