extends Node3D

## 单间阅读和多人小屋共用的布偶及书本道具，局部正面为 +Z。
var book := Node3D.new()
var page := Node3D.new()
var head: Node3D
var arms: Array[Node3D] = []
var legs: Array[Node3D] = []
var eyes: Array[MeshInstance3D] = []
var highlights: Array[MeshInstance3D] = []


func build_book() -> void:
	book.name = "Book"
	add_child(book)
	for side in [-1.0, 1.0]:
		var cover := Node3D.new()
		book.add_child(cover)
		cover.rotation.z = side * 0.18
		var x: float = 0.101 * side
		_box(cover, Vector3(0.207, 0.012, 0.267), Vector3(x, 0, 0), "245859")
		_box(cover, Vector3(0.196, 0.024, 0.25), Vector3(x, 0.016, 0), "fff1cf")
		for z in [-0.112, 0.112]:
			_box(cover, Vector3(0.17, 0.002, 0.004), Vector3(x, -0.007, z), "efc07a")
		_box(cover, Vector3(0.043, 0.002, 0.043), Vector3(x, -0.007, 0), "f0c47d").rotation.y = PI / 4
		for i in 7:
			_box(cover, Vector3(0.134 if i < 6 else 0.077, 0.001, 0.004),
				Vector3(x, 0.029, 0.074 - i * 0.022), "9c8372")
	_box(book, Vector3(0.017, 0.004, 0.102), Vector3(-0.012, 0.021, -0.163), "bd4941")
	book.add_child(page)
	_box(page, Vector3(0.194, 0.002, 0.25), Vector3(0.097, 0, 0), "fff3d5")
	page.position.y = 0.031


# 未安装本地模型时，使用项目内生成的布偶，保留同一套动作和交互。
func build_doll(ling := false) -> void:
	var jacket := "3c9187" if ling else "b36751"
	var hair := "593f55" if ling else "623949"
	var beret := "60beb0" if ling else "d77c4d"
	head = Node3D.new()
	head.position.z = -0.05
	head.scale = Vector3.ONE * 0.82
	self.add_child(head)
	_ball(self, Vector3(0.44, 0.28, 0.35), Vector3(0, 1.48, 0), "dbab77")
	_ball(self, Vector3(0.58, 0.88, 0.42), Vector3(0, 1.08, 0), jacket)
	_ball(self, Vector3(0.68, 0.49, 0.53), Vector3(0, 0.74, 0), "344058")
	_ball(head, Vector3(0.76, 0.79, 0.72), Vector3(0, 0.04, -0.079), hair)
	_ball(head, Vector3(0.63, 0.59, 0.56), Vector3(0, 0, 0.072), "ffe2c9")
	_ball(head, Vector3(0.80, 0.28, 0.74), Vector3(0, 0.34, -0.01), beret)
	_ball(head, Vector3(0.08, 0.1, 0.08), Vector3(0, 0.5, -0.015), "8a5344")
	for s in [-1, 1]:
		eyes.append(_ball(head, Vector3(0.049, 0.083, 0.03), Vector3(0.115*s, -0.022, 0.33), "392438"))
		highlights.append(_ball(head, Vector3(0.018, 0.02, 0.01), Vector3(0.115*s, -0.002, 0.347), "fff3dd"))
		_ball(head, Vector3(0.071, 0.032, 0.02), Vector3(0.174*s, -0.082, 0.293), "ff9685")
		_ball(head, Vector3(0.38, 0.18, 0.13), Vector3(0.13*s, 0.174, 0.246), hair).rotation.z = -0.44*s
		_ball(head, Vector3(0.14, 0.55, 0.25), Vector3(0.308*s, -0.06, 0.118), hair)
		var leg := Node3D.new()
		leg.position = Vector3(0.14*s, 0.69, 0)
		add_child(leg)
		legs.append(leg)
		_ball(leg, Vector3(0.17, 0.63, 0.18), Vector3(0, -0.305, 0), "e7ceae")
		_ball(leg, Vector3(0.21, 0.19, 0.31), Vector3(0, -0.593, 0.047), "583544")
		var arm := Node3D.new()
		arm.position = Vector3(0.25*s, 1.22, 0.0)
		add_child(arm)
		arms.append(arm)
		_ball(arm, Vector3(0.19, 0.21, 0.47), Vector3(-0.004*s, 0.04, 0.114), jacket).rotation.x = -0.52
		_ball(arm, Vector3(0.12, 0.16, 0.14), Vector3(-0.074*s, 0.224, 0.32), "ffe2c9")


func _box(parent: Node3D, size: Vector3, at: Vector3, color: String) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _part(parent, box, at, color)


func _ball(parent: Node3D, size: Vector3, at: Vector3, color: String) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 20
	sphere.rings = 12
	var part := _part(parent, sphere, at, color)
	part.scale = size
	return part


func _part(parent: Node3D, mesh: PrimitiveMesh, at: Vector3, color: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mat.roughness = 0.92
	mesh.material = mat
	parent.add_child(part)
	return part
