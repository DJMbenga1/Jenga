class_name FrameSolver
extends RefCounted
## Static equilibrium of rigid blocks joined by elastic connections.
##
## Every member is a rigid block with three translations and three rotations. Every joint is a
## spring with axial, shear and rotational stiffness acting at a point. Solving K x = f by
## preconditioned conjugate gradient yields the force and moment carried by every joint, so
## uneven support, cantilevers, overturning and load redistribution need no special cases.
##
## The class touches nothing outside its own arrays, which makes it safe on a worker thread.

var node_count: int = 0
var force := PackedVector3Array()
var torque := PackedVector3Array()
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


func solve() -> void:
	var started := Time.get_ticks_usec()
	var n := node_count
	var size := n + 1
	u.resize(size)
	w.resize(size)
	u[n] = Vector3.ZERO
	w[n] = Vector3.ZERO

	var mt := PackedFloat64Array()
	var mr := PackedFloat64Array()
	mt.resize(size)
	mr.resize(size)
	for j in ja.size():
		var a := ja[j]
		var b := jb[j]
		var k := (kn[j] + 2.0 * ks[j]) / 3.0
		mt[a] += k
		mt[b] += k
		mr[a] += kr[j] + k * ra[j].length_squared() * 0.6667
		mr[b] += kr[j] + k * rb[j].length_squared() * 0.6667

	var ax_u := PackedVector3Array()
	var ax_w := PackedVector3Array()
	ax_u.resize(size)
	ax_w.resize(size)
	_apply(u, w, ax_u, ax_w)

	var r_u := PackedVector3Array()
	var r_w := PackedVector3Array()
	var p_u := PackedVector3Array()
	var p_w := PackedVector3Array()
	r_u.resize(size)
	r_w.resize(size)
	p_u.resize(size)
	p_w.resize(size)
	var rz := 0.0
	var norm_b := 0.0
	for i in n:
		mt[i] = 1.0 / maxf(mt[i], 1e-9)
		mr[i] = 1.0 / maxf(mr[i], 1e-9)
		var ru := force[i] - ax_u[i]
		var rw := torque[i] - ax_w[i]
		r_u[i] = ru
		r_w[i] = rw
		p_u[i] = ru * mt[i]
		p_w[i] = rw * mr[i]
		rz += ru.length_squared() * mt[i] + rw.length_squared() * mr[i]
		norm_b += force[i].length_squared() * mt[i] + torque[i].length_squared() * mr[i]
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
		var rz_next := 0.0
		for i in n:
			u[i] += p_u[i] * alpha
			w[i] += p_w[i] * alpha
			var ru := r_u[i] - ax_u[i] * alpha
			var rw := r_w[i] - ax_w[i] * alpha
			r_u[i] = ru
			r_w[i] = rw
			rz_next += ru.length_squared() * mt[i] + rw.length_squared() * mr[i]
		var beta := rz_next / rz
		rz = rz_next
		for i in n:
			p_u[i] = r_u[i] * mt[i] + p_u[i] * beta
			p_w[i] = r_w[i] * mr[i] + p_w[i] * beta

	residual = sqrt(rz / maxf(norm_b, 1e-12))
	_extract()
	elapsed_ms = (Time.get_ticks_usec() - started) / 1000.0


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
