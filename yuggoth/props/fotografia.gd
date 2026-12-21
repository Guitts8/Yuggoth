@tool
class_name Fotografia
extends Node3D
## Fotografia de câmera Kodak, deitada (imagem para +Y, topo da imagem para -Z),
## com borda branca. Detalhes escondidos são ExamineHotspot filhos, posicionados
## com pos_na_imagem() — o ExamineViewer os acha de perto, "com a lupa".
##
## Para trocar pelo modelo final: filho "Modelo" substitui o cartão provisório;
## a imagem continua sendo esta textura.

const CARTAO := Vector2(0.13, 0.1)
const IMAGEM := Vector2(0.116, 0.087)
const ESPESSURA := 0.0025

@export var imagem: Texture2D:
	set(v):
		imagem = v
		_reconstruir()


func _ready() -> void:
	_reconstruir()


## Ponto da imagem (uv 0..1, origem no canto superior esquerdo) em coordenadas
## locais, logo acima da superfície.
static func pos_na_imagem(uv: Vector2) -> Vector3:
	return Vector3((uv.x - 0.5) * IMAGEM.x, ESPESSURA * 0.5 + 0.0006, (uv.y - 0.5) * IMAGEM.y)


func _reconstruir() -> void:
	if not is_inside_tree():
		return
	for child in get_children():
		if child.name.begins_with("_"):
			remove_child(child)
			child.queue_free()
	# Cada cópia empena do seu jeito (F9: "o cartão com cantos e empenamento").
	var semente := hash(imagem.resource_path if imagem else name)
	var curva := 0.0012 + float(semente % 7) * 0.00015
	var torcao := (float(semente % 11) - 5.0) * 0.00012
	if not has_node(^"Modelo"):
		var mi := MeshInstance3D.new()
		mi.name = "_Cartao"
		mi.mesh = _cartao(curva, torcao)
		mi.material_override = load("res://art/materials/cartao_foto.tres")
		add_child(mi)
	if imagem:
		var mat := (load("res://art/materials/foto.tres") as ShaderMaterial).duplicate() as ShaderMaterial
		mat.set_shader_parameter(&"albedo_tex", imagem)
		var mi := MeshInstance3D.new()
		mi.name = "_Imagem"
		mi.mesh = _imagem(curva, torcao)
		mi.material_override = mat
		add_child(mi)


## O empeno do papel em (x, z) locais: as bordas levantam (o papel fotográfico
## enrola para o lado da emulsão), mais no comprido; e uma leve torção.
static func _empeno(x: float, z: float, curva: float, torcao: float) -> float:
	var u := x / (CARTAO.x * 0.5)
	var v := z / (CARTAO.y * 0.5)
	return curva * (u * u * 0.8 + v * v * 0.35) + torcao * u * v


## O cartão: o contorno com os cantos arredondados, em anéis do meio para a borda
## (para o empeno curvar), a face de baixo e a borda da espessura.
func _cartao(curva: float, torcao: float) -> ArrayMesh:
	var contorno := PackedVector2Array()
	var r := 0.005
	var h := CARTAO * 0.5
	for canto: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		var c := Vector2(canto.x * (h.x - r), canto.y * (h.y - r))
		var a0 := atan2(canto.y, canto.x) - PI / 4.0
		for k in 4:
			var a := a0 + (PI / 2.0) * k / 3.0
			contorno.append(c + Vector2(cos(a), sin(a)) * r)
	# Os lados retos em pedaços de ~1 cm: inteiros, a corda passava por cima do
	# empeno e o cartão cobria a imagem.
	var denso := PackedVector2Array()
	for i in contorno.size():
		var a := contorno[i]
		var b := contorno[(i + 1) % contorno.size()]
		var n := maxi(1, ceili(a.distance_to(b) / 0.01))
		for k in n:
			denso.append(a.lerp(b, float(k) / n))
	contorno = denso
	var aneis := 6
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var e := ESPESSURA * 0.5
	var ponto := func(q: Vector2, f: float, y: float) -> Vector3:
		var p := q * f
		return Vector3(p.x, y + _empeno(p.x, p.y, curva, torcao), p.y)
	for lado: float in [1.0, -1.0]:
		for anel in aneis:
			var f0 := float(anel) / aneis
			var f1 := float(anel + 1) / aneis
			for i in contorno.size():
				var j := (i + 1) % contorno.size()
				var a: Vector3 = ponto.call(contorno[i], f0, e * lado)
				var b: Vector3 = ponto.call(contorno[j], f0, e * lado)
				var c: Vector3 = ponto.call(contorno[j], f1, e * lado)
				var d: Vector3 = ponto.call(contorno[i], f1, e * lado)
				var tris := [[a, c, b], [a, d, c]] if lado > 0.0 else [[a, b, c], [a, c, d]]
				for t: Array in tris:
					var n := ((t[1] as Vector3) - (t[0] as Vector3)).cross((t[2] as Vector3) - (t[0] as Vector3)).normalized() * -1.0
					if n.length() < 0.5:
						n = Vector3.UP * lado
					for v: Vector3 in t:
						st.set_normal(n)
						st.add_vertex(v)
	# A borda.
	for i in contorno.size():
		var j := (i + 1) % contorno.size()
		var a: Vector3 = ponto.call(contorno[i], 1.0, e)
		var b: Vector3 = ponto.call(contorno[j], 1.0, e)
		var c: Vector3 = ponto.call(contorno[j], 1.0, -e)
		var d: Vector3 = ponto.call(contorno[i], 1.0, -e)
		var n := Vector3(contorno[i].x + contorno[j].x, 0.0, contorno[i].y + contorno[j].y).normalized()
		for v: Vector3 in [a, b, c, a, c, d]:
			st.set_normal(n)
			st.add_vertex(v)
	return st.commit()


## A imagem: uma grade sobre o cartão, seguindo o mesmo empeno.
func _imagem(curva: float, torcao: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 8
	var nz := 6
	var y := ESPESSURA * 0.5 + 0.0003
	var em := func(i: int, j: int) -> Array:
		var u := float(i) / nx
		var w := float(j) / nz
		var x := (u - 0.5) * IMAGEM.x
		var z := (w - 0.5) * IMAGEM.y
		return [Vector3(x, y + _empeno(x, z, curva, torcao), z), Vector2(u, w)]
	for j in nz:
		for i in nx:
			var q: Array = [em.call(i, j), em.call(i + 1, j), em.call(i + 1, j + 1), em.call(i, j + 1)]
			for k: int in [0, 1, 2, 0, 2, 3]:
				var a: Array = q[k]
				st.set_normal(Vector3.UP)
				st.set_uv(a[1])
				st.add_vertex(a[0])
	return st.commit()
