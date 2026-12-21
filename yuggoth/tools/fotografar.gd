extends Node
## As fotografias de Akeley (docs/PLANO_FAZENDA.md, F9; playtest 9, "dar uma
## melhorada"): cada uma é uma cena pequena montada em 3D — a lama com a marca de
## garra, a caverna do bosque do disco, o círculo de pedras, a pedra negra na mesa
## dele, o pântano, a colina, a marca junto da casa, a casa com os cães e o próprio
## Akeley, o exército de pegadas — fotografada num SubViewport com mundo próprio
## e revelada como uma kodak de 1928 (sépia, grão, vinheta, o foco mole).
##
## Precisa da placa (sem --headless), mas é leve: cenas pequenas, uma imagem cada,
## e sai sozinho. Rodar de yuggoth/:
##   godot --path . res://tools/fotografar.tscn
## FOTOS=pegada,casa fotografa só essas. Escreve art/textures/foto_<nome>.png e
## imprime, para cada detalhe examinável, onde ele caiu na imagem (o uv que
## gerar_escritorio.FOTOS usa para o ExamineHotspot).

const Vistas = preload("res://tools/vistas.gd")
const Cidade = preload("res://tools/cidade_arkham.gd")
const DIR := "res://art/textures/"
const LARG := 256
const ALT := 192
## Renderiza maior e reduz (o foco mole e sem serrilhado de uma lente de 1928).
const ESCALA := 3
const FAZENDA := "res://levels/fazenda/fazenda.tscn"

const NOMES := ["pegada", "caverna", "circulo", "pedra", "pantano_1", "colina", "pantano_2", "marca", "casa", "exercito"]

var _vistas = Vistas.new()
var _ruido := FastNoiseLite.new()
## O grão das superfícies (pedra, terra, madeira): um ruído claro que multiplica a
## cor, em projeção triplanar do mundo — sem ele, as faces lisas pareciam brinquedo.
var _detalhe: NoiseTexture2D
## Quantas vezes o detalhe se repete por metro (cada cena diz o seu).
var _escala_detalhe := 2.0


func _ready() -> void:
	_ruido.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_ruido.fractal_type = FastNoiseLite.FRACTAL_FBM
	_ruido.fractal_octaves = 4
	_detalhe = NoiseTexture2D.new()
	_detalhe.width = 256
	_detalhe.height = 256
	_detalhe.seamless = true
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = 5
	n.frequency = 0.03
	_detalhe.noise = n
	var g := Gradient.new()
	g.set_color(0, Color(0.55, 0.55, 0.55))
	g.set_color(1, Color(1.0, 1.0, 1.0))
	_detalhe.color_ramp = g
	await _detalhe.changed
	var so := OS.get_environment("FOTOS").split(",", false)
	for nome: String in NOMES:
		if so.is_empty() or nome in so:
			await _fotografar(nome)
	get_tree().quit()


# --- Fotografar e revelar ------------------------------------------------------------

## Uma cena é um Dictionary: `raiz` (Node3D), `olho` e `alvo` (a câmera), `fov`,
## `sol` (direção para onde a luz vai), `sol_cor`, `sol_energia`, `sombra` (alcance
## da sombra), `ambiente` (cor, energia), `ceu` ([alto, horizonte] ou vazio: fundo
## na cor `fundo`), `neblina` (densidade), `revelar` (contraste, brilho,
## desfoque), `semente`, `detalhes` ({nome: ponto do mundo}).
func _fotografar(nome: String) -> void:
	_escala_detalhe = 2.0
	var cena: Dictionary = call("_cena_" + nome)
	var vp := SubViewport.new()
	vp.size = Vector2i(LARG, ALT) * ESCALA
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	vp.add_child(cena.raiz)
	var cam := Camera3D.new()
	cam.fov = cena.get("fov", 45.0)
	cam.near = cena.get("perto", 0.02)
	cam.far = 2000.0
	vp.add_child(cam)
	cam.look_at_from_position(cena.olho, cena.alvo, Vector3.UP)
	cam.current = true
	var sol := DirectionalLight3D.new()
	vp.add_child(sol)
	sol.look_at_from_position(Vector3.ZERO, cena.get("sol", Vector3(-1, -1, -0.5)), Vector3.UP if absf((cena.get("sol", Vector3(-1, -1, -0.5)) as Vector3).normalized().y) < 0.99 else Vector3.FORWARD)
	sol.light_color = cena.get("sol_cor", Color(1.0, 0.96, 0.9))
	sol.light_energy = cena.get("sol_energia", 2.0)
	sol.shadow_enabled = cena.get("sombra", 0.0) > 0.0
	sol.directional_shadow_max_distance = cena.get("sombra", 20.0)
	sol.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sol.shadow_blur = 1.5
	var env := Environment.new()
	var ceu: Array = cena.get("ceu", [])
	if ceu.is_empty():
		env.background_mode = Environment.BG_COLOR
		env.background_color = cena.get("fundo", Color(0.5, 0.5, 0.5))
	else:
		env.background_mode = Environment.BG_SKY
		var sky := Sky.new()
		var sm := ProceduralSkyMaterial.new()
		sm.sky_top_color = ceu[0]
		sm.sky_horizon_color = ceu[1]
		sm.ground_horizon_color = ceu[1]
		sm.ground_bottom_color = (ceu[1] as Color).darkened(0.5)
		sm.sun_angle_max = 2.0
		sky.sky_material = sm
		env.sky = sky
	var amb: Array = cena.get("ambiente", [Color(0.6, 0.62, 0.66), 0.5])
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = amb[0]
	env.ambient_light_energy = amb[1]
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = cena.get("exposicao", 0.8)
	if cena.get("neblina", 0.0) > 0.0:
		env.fog_enabled = true
		env.fog_density = cena.neblina
		env.fog_light_color = cena.get("neblina_cor", Color(0.75, 0.76, 0.78))
		env.fog_aerial_perspective = 0.4
	if cena.get("ssao", true):
		env.ssao_enabled = true
		env.ssao_radius = cena.get("ssao_raio", 0.6)
		env.ssao_intensity = 1.6
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	for i in 8:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	# Onde caíram os detalhes (o uv da imagem, de 0 a 1).
	var detalhes: Dictionary = cena.get("detalhes", {})
	for d: String in detalhes:
		var p := cam.unproject_position(detalhes[d])
		print("FOTO %-10s detalhe %-14s uv (%.2f, %.2f)%s" % [nome, d, p.x / vp.size.x, p.y / vp.size.y, "" if cam.is_position_in_frustum(detalhes[d]) else "  FORA DA IMAGEM"])
	vp.queue_free()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(LARG, ALT, Image.INTERPOLATE_LANCZOS)
	var rev: Array = cena.get("revelar", [1.35, -0.04, 1])
	var final := _revelar(img, cena.get("semente", 1), rev[0], rev[1], rev[2])
	final.save_png(ProjectSettings.globalize_path(DIR + "foto_%s.png" % nome))
	print("FOTO %-10s gravada" % nome)


## A cópia de papel: a luminância, o contraste da emulsão, o foco mole, o grão, a
## vinheta da lente, o sépia do viragem, o preto que não chega a preto, e uns
## pontinhos de poeira.
func _revelar(img: Image, semente: int, contraste: float, brilho: float, desfoque: int) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	var l := PackedFloat32Array()
	l.resize(w * h)
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			l[y * w + x] = c.r * 0.3 + c.g * 0.59 + c.b * 0.11
	for k in desfoque:
		var copia := l.duplicate()
		for y in h:
			for x in w:
				var soma := 0.0
				for oy in range(-1, 2):
					for ox in range(-1, 2):
						soma += copia[clampi(y + oy, 0, h - 1) * w + clampi(x + ox, 0, w - 1)] * (2.0 if ox == 0 and oy == 0 else 1.0)
				l[y * w + x] = soma / 10.0
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var v := l[y * w + x]
			v = clampf((v - 0.5) * contraste + 0.5 + brilho, 0.0, 1.0)
			# A curva da emulsão: os médios mais cheios, as luzes que estouram devagar.
			v = v * v * (3.0 - 2.0 * v) * 0.35 + v * 0.65
			v += rng.randf_range(-0.035, 0.035)
			var d := Vector2((x - w * 0.5) / w, (y - h * 0.5) / h).length()
			v *= clampf(1.1 - d * d * 1.5, 0.0, 1.0)
			v = 0.05 + clampf(v, 0.0, 1.0) * 0.9
			out.set_pixel(x, y, Color(v * 1.03 + 0.01, v * 0.92, v * 0.74))
	# Poeira na cópia: pontinhos claros e um risco fino.
	for k in 14:
		var p := Vector2i(rng.randi_range(2, w - 3), rng.randi_range(2, h - 3))
		var c := out.get_pixel(p.x, p.y).lightened(rng.randf_range(0.2, 0.45))
		out.set_pixel(p.x, p.y, c)
	var a := Vector2(rng.randf_range(0, w), 0)
	var b := a + Vector2(rng.randf_range(-20, 20), h)
	for i in 120:
		var p := a.lerp(b, i / 120.0)
		if rng.randf() < 0.6:
			var px := Vector2i(clampi(int(p.x), 0, w - 1), clampi(int(p.y), 0, h - 1))
			out.set_pixel(px.x, px.y, out.get_pixel(px.x, px.y).lightened(0.12))
	return out


# --- Materiais e peças -----------------------------------------------------------------

func _mat(rugoso := 0.9, dois_lados := false, escala := -1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rugoso
	m.albedo_texture = _detalhe
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	var e := _escala_detalhe if escala < 0.0 else escala
	m.uv1_scale = Vector3(e, e, e)
	if dois_lados:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _instancia(malha: Mesh, mat: Material, pai: Node3D, sombra := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = malha
	mi.material_override = mat
	if not sombra:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(mi)
	return mi


## Um chão de alturas: a grade (de `origem`, `tam` em metros, `passo`), a altura de
## base pelo ruído, as `marcas` carimbadas (cada uma um Dictionary: tipo garra|cao,
## centro, giro, escala, fundura) e a cor (a lama mais escura no fundo das marcas).
## As normais saem da própria grade.
func _lama(origem: Vector2, tam: Vector2, passo: float, base: Callable, cor: Callable, marcas: Array) -> ArrayMesh:
	var nx := int(ceil(tam.x / passo))
	var nz := int(ceil(tam.y / passo))
	var alt := PackedFloat32Array()
	var fundo := PackedFloat32Array()
	alt.resize((nx + 1) * (nz + 1))
	fundo.resize(alt.size())
	for j in nz + 1:
		for i in nx + 1:
			alt[j * (nx + 1) + i] = base.call(origem.x + i * passo, origem.y + j * passo)
	for mk: Dictionary in marcas:
		var c: Vector2 = mk.centro
		var r: float = 0.16 * float(mk.get("escala", 1.0))
		var i0 := clampi(int((c.x - r - origem.x) / passo), 0, nx)
		var i1 := clampi(int((c.x + r - origem.x) / passo) + 1, 0, nx)
		var j0 := clampi(int((c.y - r - origem.y) / passo), 0, nz)
		var j1 := clampi(int((c.y + r - origem.y) / passo) + 1, 0, nz)
		var giro: float = mk.get("giro", 0.0)
		var esc: float = mk.get("escala", 1.0)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var p := (Vector2(origem.x + i * passo, origem.y + j * passo) - c).rotated(-giro) / esc
				var d := _garra(p) if mk.get("tipo", "garra") == "garra" else _pata(p)
				var k := j * (nx + 1) + i
				alt[k] += (-d.x * float(mk.get("fundura", 1.0)) + d.y) * esc
				fundo[k] = maxf(fundo[k], d.x * float(mk.get("fundura", 1.0)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in nz + 1:
		for i in nx + 1:
			var k := j * (nx + 1) + i
			var hx := alt[j * (nx + 1) + mini(i + 1, nx)] - alt[j * (nx + 1) + maxi(i - 1, 0)]
			var hz := alt[mini(j + 1, nz) * (nx + 1) + i] - alt[maxi(j - 1, 0) * (nx + 1) + i]
			st.set_normal(Vector3(-hx / (2.0 * passo), 1.0, -hz / (2.0 * passo)).normalized())
			var x := origem.x + i * passo
			var z := origem.y + j * passo
			st.set_color((cor.call(x, z) as Color).darkened(clampf(fundo[k] * 30.0, 0.0, 0.35)))
			st.add_vertex(Vector3(x, alt[k], z))
	for j in nz:
		for i in nx:
			var a := j * (nx + 1) + i
			var b := a + 1
			var c2 := a + nx + 1
			var d2 := c2 + 1
			st.add_index(a)
			st.add_index(b)
			st.add_index(c2)
			st.add_index(b)
			st.add_index(d2)
			st.add_index(c2)
	return st.commit()


## A marca de garra do livro (cap. II), no plano da marca (x para as pinças, y de
## lado; uns 0,25 m de ponta a ponta): de uma almofada central, pares de pinças
## serrilhadas se projetam em direções opostas — e a direção fica ambígua.
## Devolve (fundura, rebordo) em metros.
func _garra(p: Vector2) -> Vector2:
	var fund := 0.0
	var dist := 1e9
	# A almofada: uma elipse funda.
	var e := Vector2(p.x / 0.038, p.y / 0.03).length()
	fund = maxf(fund, 0.013 * (1.0 - smoothstep(0.75, 1.0, e)))
	dist = minf(dist, (e - 1.0) * 0.03)
	for lado: float in [-1.0, 1.0]:
		for k: float in [-1.0, 1.0]:
			# A pinça: do lado da almofada para fora, abrindo; a ponta curva para dentro.
			var a := Vector2(lado * 0.03, k * 0.008)
			var b := Vector2(lado * 0.105, k * 0.03)
			var c := Vector2(lado * 0.128, k * 0.017)
			for seg: Array in [[a, b, 0.011, 0.007], [b, c, 0.007, 0.002]]:
				var s0: Vector2 = seg[0]
				var s1: Vector2 = seg[1]
				var ab := s1 - s0
				var t := clampf((p - s0).dot(ab) / ab.length_squared(), 0.0, 1.0)
				var q := s0 + ab * t
				var meia := lerpf(seg[2], seg[3], t)
				# A serrilha: dentes na borda de dentro (a do lado do outro par).
				var dentro := signf((p - q).y) == -k
				if dentro:
					meia += 0.0035 * maxf(0.0, sin(t * PI * 9.0))
				var dd := (p - q).length() - meia
				dist = minf(dist, dd)
				fund = maxf(fund, 0.009 * (1.0 - smoothstep(-0.002, 0.0015, dd)) * (1.0 - t * 0.3))
	# O rebordo: a lama que a pisada empurrou para fora.
	var rebordo := 0.0025 * (1.0 - smoothstep(0.0, 0.012, absf(dist - 0.004))) if dist > -0.001 else 0.0
	return Vector2(fund, rebordo)


## A pegada de um cão grande: quatro dedos com as unhas e a almofada (uns 9 cm).
func _pata(p: Vector2) -> Vector2:
	var fund := 0.0
	var dist := 1e9
	var e := Vector2(p.x / 0.024, (p.y + 0.012) / 0.02).length()
	fund = maxf(fund, 0.008 * (1.0 - smoothstep(0.7, 1.0, e)))
	dist = minf(dist, (e - 1.0) * 0.02)
	for d: Vector2 in [Vector2(-0.024, 0.016), Vector2(-0.009, 0.03), Vector2(0.009, 0.03), Vector2(0.024, 0.016)]:
		var ed := (p - d).length() / 0.0105
		fund = maxf(fund, 0.007 * (1.0 - smoothstep(0.7, 1.0, ed)))
		dist = minf(dist, (ed - 1.0) * 0.0105)
		# A unha, um furinho adiante do dedo.
		var u := (p - (d + d.normalized() * 0.016)).length() / 0.004
		fund = maxf(fund, 0.006 * (1.0 - smoothstep(0.5, 1.0, u)))
	var rebordo := 0.0018 * (1.0 - smoothstep(0.0, 0.008, absf(dist - 0.003))) if dist > -0.001 else 0.0
	return Vector2(fund, rebordo)


## Um seixo (escala na fotografia: "os seixos e as folhas de grama").
func _seixo(m: Cidade.Malha, c: Vector3, r: float, rng: RandomNumberGenerator) -> void:
	var cor := Color(0.7, 0.68, 0.64) * rng.randf_range(0.75, 1.2)
	_vistas._bola(m, c + Vector3(0, r * 0.35, 0), Vector3(r, r * rng.randf_range(0.5, 0.8), r * rng.randf_range(0.7, 1.0)), cor, rng)


## Um tufo de capim: folhas finas, curvas, cada uma um triângulo comprido.
func _tufo(m: Cidade.Malha, c: Vector3, alto: float, n: int, cor: Color, rng: RandomNumberGenerator) -> void:
	for i in n:
		var ang := rng.randf() * TAU
		var inc := rng.randf_range(0.15, 0.7)
		var a := alto * rng.randf_range(0.6, 1.2)
		var base := c + Vector3(rng.randf_range(-0.02, 0.02), 0, rng.randf_range(-0.02, 0.02))
		var lado := Vector3(cos(ang + PI / 2), 0, sin(ang + PI / 2)) * a * 0.035
		var meio := base + Vector3(cos(ang) * inc * a * 0.4, a * 0.6, sin(ang) * inc * a * 0.4)
		var ponta := base + Vector3(cos(ang) * inc * a, a * (1.0 - inc * 0.4), sin(ang) * inc * a)
		var n2 := lado.cross(meio - base).normalized()
		var co := cor * rng.randf_range(0.75, 1.2)
		m.quad(base - lado, base + lado, meio + lado * 0.6, meio - lado * 0.6, n2, co)
		m.tri(meio - lado * 0.6, meio + lado * 0.6, ponta, n2, co * 1.1)


## Uma folha caída: um losango comprido, um pouco dobrado.
func _folha(m: Cidade.Malha, c: Vector3, compr: float, giro: float, cor: Color) -> void:
	var d := Vector3(cos(giro), 0, sin(giro)) * compr * 0.5
	var l := Vector3(-sin(giro), 0, cos(giro)) * compr * 0.18
	m.quad(c - d, c + l + Vector3(0, 0.002, 0), c + d, c - l + Vector3(0, 0.002, 0), Vector3.UP, cor)


# --- As cenas ---------------------------------------------------------------------------

## A pegada (cap. II): "A pior de todas era a pegada": lama num planalto deserto, o
## sol batendo; os seixos e as folhas de grama dão a escala.
func _cena_pegada() -> Dictionary:
	_escala_detalhe = 9.0
	var raiz := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_ruido.seed = 7
	_ruido.frequency = 6.0
	var base := func(x: float, z: float) -> float: return _ruido.get_noise_2d(x, z) * 0.004 + _ruido.get_noise_2d(x * 4.0, z * 4.0) * 0.0012
	var cor := func(x: float, z: float) -> Color:
		var n := _ruido.get_noise_2d(x * 3.0 + 40.0, z * 3.0)
		return Color(0.2, 0.16, 0.12).lerp(Color(0.33, 0.28, 0.21), n * 0.5 + 0.5)
	var marcas := [{tipo = "garra", centro = Vector2(0.0, 0.0), giro = 0.35, escala = 1.0, fundura = 1.6}]
	_instancia(_lama(Vector2(-0.6, -0.5), Vector2(1.2, 1.0), 0.004, base, cor, marcas), _mat(0.75), raiz)
	var m := Cidade.Malha.new()
	for k in 46:
		var p := Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.4, 0.4))
		if Vector2(p.x, p.z).rotated(-0.35).length() < 0.16:
			continue
		_seixo(m, p, rng.randf_range(0.004, 0.016), rng)
	for k in 16:
		var p := Vector3(rng.randf_range(-0.5, -0.2) if k % 2 == 0 else rng.randf_range(0.2, 0.5), 0, rng.randf_range(-0.42, 0.42))
		_tufo(m, p, rng.randf_range(0.06, 0.13), rng.randi_range(7, 14), Color(0.5, 0.52, 0.3), rng)
	for k in 4:
		_folha(m, Vector3(rng.randf_range(-0.4, 0.4), 0.004, rng.randf_range(-0.3, 0.3)), rng.randf_range(0.03, 0.05), rng.randf() * TAU, Color(0.45, 0.38, 0.22))
	_instancia(m.fechar(), _mat(0.85, true), raiz)
	return {
		raiz = raiz, olho = Vector3(0.06, 0.46, 0.24), alvo = Vector3(0.0, 0.0, 0.0), fov = 46.0,
		sol = Vector3(-0.85, -0.32, -0.4), sol_energia = 2.4, sol_cor = Color(1.0, 0.95, 0.86), sombra = 3.0,
		ambiente = [Color(0.62, 0.66, 0.72), 0.28], fundo = Color(0.3, 0.3, 0.3), ssao_raio = 0.05,
		revelar = [1.45, -0.05, 1], semente = 11, detalhes = {garra = Vector3.ZERO}, exposicao = 1.0,
	}


## A marca perto da casa (cap. II): fotografada na manhã depois de uma noite de
## cães; muito borrada. O canto da casa ao fundo, o capim, as patas dos cães.
func _cena_marca() -> Dictionary:
	_escala_detalhe = 6.0
	var raiz := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	_ruido.seed = 8
	_ruido.frequency = 3.0
	var base := func(x: float, z: float) -> float: return _ruido.get_noise_2d(x, z) * 0.012
	var cor := func(x: float, z: float) -> Color:
		var n := _ruido.get_noise_2d(x * 2.0 + 9.0, z * 2.0)
		return Color(0.3, 0.27, 0.2).lerp(Color(0.4, 0.4, 0.26), n * 0.5 + 0.5)
	var marcas := [{tipo = "garra", centro = Vector2(0.05, 0.2), giro = -0.5, escala = 1.05, fundura = 1.5}]
	for k in 9:
		marcas.append({tipo = "cao", centro = Vector2(rng.randf_range(-0.9, 0.9), rng.randf_range(-0.6, 0.9)), giro = rng.randf() * TAU, escala = 1.0})
	_instancia(_lama(Vector2(-1.4, -1.0), Vector2(2.8, 2.2), 0.008, base, cor, marcas), _mat(0.9), raiz)
	var m := Cidade.Malha.new()
	for k in 140:
		var p := Vector3(rng.randf_range(-1.4, 1.4), 0, rng.randf_range(-1.0, 1.2))
		if Vector2(p.x - 0.05, p.z - 0.2).length() < 0.25:
			continue
		_tufo(m, p, rng.randf_range(0.06, 0.16), rng.randi_range(4, 9), Color(0.34, 0.38, 0.2), rng)
	# O canto da casa: o tabuado branco, a soleira de pedra.
	for k in 18:
		m.caixa(Vector3(2.2, 0.15, 0.03), Vector3(0.2, 0.1 + k * 0.14, -1.05 + (k % 2) * 0.004), Color(0.86, 0.85, 0.8))
	m.caixa(Vector3(2.3, 0.12, 0.35), Vector3(0.2, 0.04, -0.95), Color(0.5, 0.49, 0.46))
	m.caixa(Vector3(0.12, 2.6, 0.12), Vector3(-0.85, 1.3, -1.0), Color(0.9, 0.89, 0.85))
	_instancia(m.fechar(), _mat(0.85, true), raiz)
	return {
		raiz = raiz, olho = Vector3(0.2, 0.95, 1.15), alvo = Vector3(0.05, 0.0, 0.1), fov = 48.0,
		sol = Vector3(0.55, -0.34, -0.75), sol_energia = 1.8, sombra = 6.0,
		ambiente = [Color(0.66, 0.68, 0.72), 0.35], fundo = Color(0.45, 0.45, 0.45),
		revelar = [1.4, -0.05, 2], semente = 18, detalhes = {marca = Vector3(0.05, 0.0, 0.2)},
	}


## O exército de pegadas (cap. III, a foto de julho): na lama da estrada, um
## verdadeiro exército de marcas em fila, de frente para uma linha igualmente
## cerrada e resoluta de pegadas de cães.
func _cena_exercito() -> Dictionary:
	_escala_detalhe = 5.0
	var raiz := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 10
	_ruido.seed = 10
	_ruido.frequency = 1.5
	var base := func(x: float, z: float) -> float:
		return _ruido.get_noise_2d(x, z) * 0.02 + _ruido.get_noise_2d(x * 9.0, z * 9.0) * 0.002 - 0.012 * (1.0 - smoothstep(0.2, 0.5, absf(absf(x) - 0.75)))
	var cor := func(x: float, z: float) -> Color:
		var n := _ruido.get_noise_2d(x * 3.0, z * 3.0 + 7.0)
		return Color(0.32, 0.27, 0.2).lerp(Color(0.44, 0.38, 0.28), n * 0.5 + 0.5)
	var marcas := []
	# As de lá: em fileiras cerradas, viradas para os cães (para +z).
	for fila in 6:
		for k in 7:
			marcas.append({tipo = "garra", centro = Vector2(-1.2 + k * 0.4 + rng.randf_range(-0.08, 0.08) + (fila % 2) * 0.2, -1.6 + fila * 0.26 + rng.randf_range(-0.05, 0.05)),
				giro = PI / 2 + rng.randf_range(-0.25, 0.25), escala = rng.randf_range(0.85, 1.05), fundura = 1.6})
	# Os cães: uma linha cerrada, a uns palmos, virados para elas (para -z).
	for fila in 3:
		for k in 12:
			marcas.append({tipo = "cao", centro = Vector2(-1.3 + k * 0.24 + rng.randf_range(-0.05, 0.05), 0.0 + fila * 0.17 + rng.randf_range(-0.04, 0.04)),
				giro = PI + rng.randf_range(-0.3, 0.3), escala = rng.randf_range(0.95, 1.1), fundura = 1.5})
	_instancia(_lama(Vector2(-2.0, -2.6), Vector2(4.0, 3.6), 0.008, base, cor, marcas), _mat(0.8), raiz)
	# A estrada continua além (sem marcas, mais grossa).
	for faixa: Rect2 in [Rect2(-6.0, -12.0, 12.0, 9.4), Rect2(-6.0, 1.0, 12.0, 4.0), Rect2(-6.0, -2.6, 4.0, 3.6), Rect2(2.0, -2.6, 4.0, 3.6)]:
		_instancia(_lama(faixa.position, faixa.size, 0.05, base, cor, []), _mat(0.8), raiz)
	var m := Cidade.Malha.new()
	for k in 60:
		var lado := -1.0 if k % 2 == 0 else 1.0
		_tufo(m, Vector3(lado * rng.randf_range(1.6, 2.0), 0, rng.randf_range(-2.6, 1.0)), rng.randf_range(0.1, 0.25), rng.randi_range(5, 10), Color(0.34, 0.37, 0.2), rng)
	for k in 30:
		_seixo(m, Vector3(rng.randf_range(-1.8, 1.8), 0, rng.randf_range(-2.4, 0.9)), rng.randf_range(0.006, 0.02), rng)
	_instancia(m.fechar(), _mat(0.85, true), raiz)
	return {
		raiz = raiz, olho = Vector3(0.15, 1.35, 1.9), alvo = Vector3(0.0, 0.0, -0.9), fov = 52.0,
		sol = Vector3(-0.8, -0.3, -0.35), sol_energia = 2.3, sombra = 8.0,
		ambiente = [Color(0.64, 0.66, 0.7), 0.3], ceu = [Color(0.6, 0.62, 0.64), Color(0.78, 0.78, 0.76)],
		revelar = [1.4, -0.04, 1], semente = 21, exposicao = 0.9,
	}


## A caverna (cap. II): uma exposição longa, em sombra funda — a boca de uma
## caverna na mata, entupida por um matacão de regularidade arredondada; no chão
## nu diante dela, uma rede densa de rastros.
func _cena_caverna() -> Dictionary:
	var raiz := Node3D.new()
	var boca := Vector3(0, 0, -8.0)
	var bosque: Node3D = _vistas.bosque(_mat(0.95), Vector3.ZERO, boca)
	raiz.add_child(bosque)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	_ruido.seed = 12
	_ruido.frequency = 2.0
	var base := func(x: float, z: float) -> float: return 0.012 + _ruido.get_noise_2d(x, z) * 0.008
	var cor := func(x: float, z: float) -> Color: return Color(0.24, 0.22, 0.17) * (0.9 + _ruido.get_noise_2d(x * 4.0, z * 4.0) * 0.15)
	var marcas := []
	for k in 34:
		marcas.append({tipo = "garra", centro = Vector2(rng.randf_range(-1.3, 1.3), boca.z + rng.randf_range(0.5, 2.6)), giro = rng.randf() * TAU, escala = rng.randf_range(1.3, 1.6), fundura = 1.8})
	_instancia(_lama(Vector2(-1.6, boca.z + 0.2), Vector2(3.2, 2.8), 0.01, base, cor, marcas), _mat(0.9), raiz)
	return {
		raiz = raiz, olho = boca + Vector3(0.3, 1.45, 4.4), alvo = boca + Vector3(0.0, 0.55, 0.3), fov = 54.0,
		sol = Vector3(0.2, -0.6, -0.75), sol_energia = 1.1, sol_cor = Color(0.85, 0.88, 0.92), sombra = 25.0,
		ambiente = [Color(0.5, 0.55, 0.52), 0.55], ceu = [Color(0.55, 0.58, 0.6), Color(0.7, 0.72, 0.72)],
		neblina = 0.012, neblina_cor = Color(0.55, 0.57, 0.56), exposicao = 1.05,
		revelar = [1.35, -0.08, 2], semente = 14, detalhes = {rastros = boca + Vector3(0.0, 0.0, 1.3)},
	}


## O círculo de pedras (cap. II): de pé, como de druidas, no alto de um morro
## selvagem; ao fundo, um mar de montanhas desabitadas; a grama em volta batida e
## gasta — e nenhuma pegada.
func _cena_circulo() -> Dictionary:
	_escala_detalhe = 2.0
	var raiz := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	_ruido.seed = 2
	_ruido.frequency = 0.06
	var topo := Vector3(0.0, 0.0, 0.0)
	# O alto do morro: arredondado, caindo para todos os lados, a grama gasta em
	# volta das pedras (mais clara).
	var alt := func(x: float, z: float) -> float:
		var r := Vector2(x, z).length()
		return -pow(maxf(0.0, r - 6.0) / 22.0, 2.0) * 9.0 + _ruido.get_noise_2d(x, z) * 0.7
	var cor := func(x: float, z: float) -> Color:
		var r := Vector2(x, z).length()
		var c := Color(0.36, 0.38, 0.26).lerp(Color(0.44, 0.42, 0.3), _ruido.get_noise_2d(x * 3.0, z * 3.0) * 0.5 + 0.5)
		return c.lerp(Color(0.5, 0.46, 0.36), 1.0 - smoothstep(5.5, 8.5, r))
	_instancia(_lama(Vector2(-60, -60), Vector2(120, 120), 0.75, alt, cor, []), _mat(0.95), raiz)
	var m := Cidade.Malha.new()
	# As pedras de pé, como de druidas: lajes brutas, afinando para cima, tortas.
	for i in 11:
		var ang := TAU * i / 11.0 + rng.randf_range(-0.08, 0.08)
		var p := Vector3(cos(ang), 0, sin(ang)) * 5.0
		p.y = alt.call(p.x, p.z)
		_laje(m, p, rng.randf_range(2.0, 3.3), rng.randf_range(1.2, 1.8), rng.randf_range(0.55, 0.8), ang + PI / 2 + rng.randf_range(-0.3, 0.3), rng)
	_laje(m, Vector3(0.3, alt.call(0.3, 0.2), 0.2), 0.5, 1.8, 1.1, 0.4, rng)
	# O capim alto fora do círculo.
	for k in 700:
		var p := Vector3(rng.randf_range(-20, 20), 0, rng.randf_range(-8, 22))
		if Vector2(p.x, p.z).length() < 8.0:
			continue
		p.y = alt.call(p.x, p.z)
		_tufo(m, p, rng.randf_range(0.18, 0.38), rng.randi_range(14, 24), Color(0.42, 0.44, 0.26), rng)
	# O mar de montanhas, abaixo do alto, em cristas cada vez mais apagadas.
	for k in 5:
		_vistas._cristas(m, -70.0 - k * 30.0, -40.0, 28.0 + k * 8.0, Color(0.34, 0.37, 0.32) * (1.0 - k * 0.08), rng)
	# Abetos descendo a encosta.
	for k in 50:
		var p := Vector3(rng.randf_range(-55, 55), 0, rng.randf_range(-55, -18))
		p.y = alt.call(p.x, p.z) - 0.2
		_vistas._abeto(m, p, rng.randf_range(6.0, 10.0), Color(0.16, 0.2, 0.15), rng)
	_instancia(m.fechar(), _mat(0.95, true), raiz)
	var olho := Vector3(3.0, alt.call(3.0, 15.0) + 2.2, 15.0)
	return {
		raiz = raiz, olho = olho, alvo = Vector3(0.0, -0.8, -40.0), fov = 46.0,
		sol = Vector3(-0.75, -0.35, -0.55), sol_energia = 1.9, sombra = 50.0,
		ambiente = [Color(0.62, 0.65, 0.7), 0.28], ceu = [Color(0.5, 0.58, 0.7), Color(0.95, 0.94, 0.9)],
		neblina = 0.006, neblina_cor = Color(0.76, 0.78, 0.8), exposicao = 0.78,
		revelar = [1.35, -0.03, 1], semente = 22, detalhes = {grama = Vector3(0.0, alt.call(0.0, 6.3), 6.3)},
	}


## Uma laje bruta de pé: a base retangular torta, o topo menor e deslocado, com uma
## quina quebrada; um pouco inclinada.
func _laje(m: Cidade.Malha, pe: Vector3, alto: float, larg: float, esp: float, giro: float, rng: RandomNumberGenerator) -> void:
	var b := Basis(Vector3.UP, giro) * Basis(Vector3.FORWARD, rng.randf_range(-0.08, 0.08))
	var baixo: Array[Vector3] = []
	var cima: Array[Vector3] = []
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		baixo.append(pe + b * Vector3(c.x * larg * 0.5 * rng.randf_range(0.9, 1.1), -0.3, c.y * esp * 0.5 * rng.randf_range(0.9, 1.1)))
		cima.append(pe + b * Vector3(c.x * larg * 0.36 * rng.randf_range(0.8, 1.1) + 0.05, alto * rng.randf_range(0.88, 1.0), c.y * esp * 0.38))
	var cor := Color(0.34, 0.33, 0.31) * rng.randf_range(0.8, 1.1)
	var centro := pe + b * Vector3(0, alto * 0.5, 0)
	for i in 4:
		var j := (i + 1) % 4
		for t: Array in [[baixo[i], baixo[j], cima[j]], [baixo[i], cima[j], cima[i]]]:
			var a: Vector3 = t[0]
			var bb: Vector3 = t[1]
			var c: Vector3 = t[2]
			var n := (bb - a).cross(c - a).normalized()
			if n.dot((a + bb + c) / 3.0 - centro) < 0.0:
				n = -n
			m.tri(a, bb, c, n, cor * rng.randf_range(0.92, 1.06))
	m.tri(cima[0], cima[1], cima[2], Vector3.UP, cor * 1.08)
	m.tri(cima[0], cima[2], cima[3], Vector3.UP, cor * 1.08)


## A pedra negra (cap. II): sobre a mesa do escritório de Akeley, fileiras de livros
## e um busto de Milton ao fundo. "Que princípios geométricos guiaram o corte dela,
## eu não saberia dizer."
func _cena_pedra() -> Dictionary:
	_escala_detalhe = 7.0
	var raiz := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 15
	var m := Cidade.Malha.new()
	# A mesa: o tampo de nogueira, a borda.
	m.caixa(Vector3(1.6, 0.04, 0.9), Vector3(0, 0.74, 0), Color(0.36, 0.24, 0.15))
	m.caixa(Vector3(1.6, 0.06, 0.04), Vector3(0, 0.71, 0.43), Color(0.3, 0.2, 0.12))
	# A estante ao fundo: as tábuas e as fileiras de livros.
	for prat in 5:
		var y := 0.55 + prat * 0.36
		m.caixa(Vector3(2.4, 0.025, 0.3), Vector3(0, y, -1.0), Color(0.3, 0.2, 0.13))
		var x := -1.15
		while x < 1.15:
			var w := rng.randf_range(0.025, 0.06)
			var h := rng.randf_range(0.22, 0.31)
			var cores := [Color(0.35, 0.12, 0.1), Color(0.15, 0.2, 0.14), Color(0.42, 0.33, 0.2), Color(0.12, 0.12, 0.14), Color(0.5, 0.42, 0.3)]
			m.caixa(Vector3(w, h, 0.2), Vector3(x + w / 2, y + 0.0125 + h / 2, -0.98), (cores[rng.randi() % cores.size()] as Color) * rng.randf_range(0.8, 1.15))
			x += w + 0.003
	m.caixa(Vector3(0.05, 1.9, 0.32), Vector3(-1.22, 1.3, -1.0), Color(0.28, 0.19, 0.12))
	m.caixa(Vector3(0.05, 1.9, 0.32), Vector3(1.22, 1.3, -1.0), Color(0.28, 0.19, 0.12))
	# O busto de Milton, de gesso, numa coluna diante da estante, à direita.
	m.caixa(Vector3(0.2, 1.24, 0.2), Vector3(0.98, 0.62, -0.72), Color(0.42, 0.3, 0.2))
	m.caixa(Vector3(0.26, 0.04, 0.26), Vector3(0.98, 1.26, -0.72), Color(0.38, 0.27, 0.18))
	var bc := Vector3(0.98, 1.31, -0.72)
	m.caixa(Vector3(0.16, 0.06, 0.14), bc, Color(0.86, 0.84, 0.8))
	_vistas._bola(m, bc + Vector3(0, 0.1, 0), Vector3(0.13, 0.07, 0.08), Color(0.86, 0.84, 0.8), rng)
	m.caixa(Vector3(0.05, 0.06, 0.05), bc + Vector3(0, 0.18, 0), Color(0.86, 0.84, 0.8))
	_vistas._bola(m, bc + Vector3(0, 0.27, 0.01), Vector3(0.065, 0.085, 0.075), Color(0.88, 0.86, 0.82), rng)
	_vistas._bola(m, bc + Vector3(0, 0.29, -0.015), Vector3(0.075, 0.08, 0.07), Color(0.84, 0.82, 0.78), rng)
	# Papéis e uma lupa na mesa.
	m.caixa(Vector3(0.21, 0.002, 0.28), Vector3(-0.5, 0.762, 0.1), Color(0.86, 0.84, 0.76))
	m.caixa(Vector3(0.21, 0.002, 0.28), Vector3(-0.46, 0.764, 0.14), Color(0.82, 0.8, 0.72))
	_instancia(m.fechar(), _mat(0.8), raiz)
	# A pedra: um bloco de faces tortas, nenhuma em ângulo reto, com os hieróglifos.
	var pedra := _pedra_negra(rng)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(DIR + "pedra_negra.png")
	mat.albedo_color = Color(1.8, 1.8, 1.8)
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(2.2, 2.2, 2.2)
	mat.roughness = 0.45
	var mi := _instancia(pedra, mat, raiz)
	mi.position = Vector3(0.08, 0.76, -0.05)
	mi.rotation.y = -0.35
	# A parede atrás da estante.
	var w := Cidade.Malha.new()
	w.quad_v(Vector3(0, 1.5, -1.17), Vector2(4.0, 3.0), Color(0.5, 0.46, 0.4))
	_instancia(w.fechar(), _mat(0.95), raiz)
	return {
		raiz = raiz, olho = Vector3(-0.2, 1.22, 0.95), alvo = Vector3(0.3, 1.0, -0.35), fov = 50.0, perto = 0.05,
		sol = Vector3(0.75, -0.45, -0.5), sol_energia = 2.0, sol_cor = Color(1.0, 0.95, 0.88), sombra = 6.0,
		ambiente = [Color(0.6, 0.58, 0.55), 0.35], fundo = Color(0.3, 0.3, 0.3), ssao_raio = 0.2, exposicao = 0.8,
		revelar = [1.3, -0.03, 1], semente = 31, detalhes = {hieroglifos = Vector3(0.08, 0.92, 0.03)},
	}


## O bloco da pedra negra: uma base de sete lados torta, o topo inclinado e de
## outra forma; as faces não se encontram em ângulos que se reconheçam.
func _pedra_negra(rng: RandomNumberGenerator) -> ArrayMesh:
	var m := Cidade.Malha.new()
	var baixo: Array[Vector3] = []
	var cima: Array[Vector3] = []
	var lados := 7
	for i in lados:
		var a := TAU * i / lados + rng.randf_range(-0.2, 0.2)
		var r := Vector2(0.26, 0.17)
		baixo.append(Vector3(cos(a) * r.x * rng.randf_range(0.85, 1.1), 0.0, sin(a) * r.y * rng.randf_range(0.85, 1.1)))
		var a2 := a + 0.25
		cima.append(Vector3(cos(a2) * r.x * 0.82, 0.2 + cos(a) * 0.05 + rng.randf_range(-0.015, 0.015), sin(a2) * r.y * 0.78))
	var topo := Vector3(0.02, 0.26, -0.01)
	for i in lados:
		var j := (i + 1) % lados
		for tri: Array in [[baixo[i], baixo[j], cima[j]], [baixo[i], cima[j], cima[i]], [cima[i], cima[j], topo]]:
			var a: Vector3 = tri[0]
			var b: Vector3 = tri[1]
			var c: Vector3 = tri[2]
			var n := (b - a).cross(c - a).normalized()
			if n.dot((a + b + c) / 3.0 - Vector3(0, 0.12, 0)) < 0.0:
				n = -n
			m.tri(a, b, c, n, Color.WHITE)
	return m.fechar()


## O pântano (cap. II): uma cena que parece trazer marcas de uma ocupação
## escondida e malsã — as poças, os juncos, as bétulas, os troncos mortos; e um
## caminho de juncos pisados até um monte de pedras arrumado demais.
func _cena_pantano_1() -> Dictionary:
	return _pantano(51, false)


func _cena_pantano_2() -> Dictionary:
	return _pantano(53, true)


func _pantano(semente: int, clareira: bool) -> Dictionary:
	var raiz := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	_ruido.seed = semente
	_ruido.frequency = 0.08
	var m := Cidade.Malha.new()
	var agua := Cidade.Malha.new()
	# O chão: ilhas de musgo entre a água parada.
	for x in range(-30, 30):
		for z in range(-40, 6):
			var n := _ruido.get_noise_2d(x, z)
			var c := Vector3(x, n * 0.25, z)
			if n > -0.15:
				m.quad_h(c, c + Vector3(1, 0, 1), Color(0.3, 0.32, 0.2) * rng.randf_range(0.85, 1.1))
	agua.quad_h(Vector3(-30, -0.06, -40), Vector3(30, -0.06, 6), Color(0.18, 0.2, 0.2))
	# Juncos em touceiras, troncos mortos, bétulas e cicutas.
	for k in 90:
		var p := Vector3(rng.randf_range(-14, 14), 0, rng.randf_range(-22, 2))
		_tufo(m, p, rng.randf_range(0.5, 1.1), rng.randi_range(8, 16), Color(0.42, 0.42, 0.26), rng)
	for k in 7:
		var p := Vector3(rng.randf_range(-12, 12), 0.1, rng.randf_range(-20, -3))
		var g := rng.randf() * TAU
		var comp := rng.randf_range(2.0, 4.5)
		var d := Vector3(cos(g), 0, sin(g)) * comp * 0.5
		m.quad(p - d + Vector3(0, 0.15, 0), p + d + Vector3(0, 0.15, 0), p + d + Vector3(0, 0.35, 0), p - d + Vector3(0, 0.35, 0), Vector3(-sin(g), 0.3, cos(g)).normalized(), Color(0.4, 0.36, 0.3))
		m.quad(p - d, p + d, p + d + Vector3(0, 0.15, 0), p - d + Vector3(0, 0.15, 0), Vector3(-sin(g), 0, cos(g)), Color(0.3, 0.27, 0.22))
	for k in 26:
		var p := Vector3(rng.randf_range(-22, 22), 0, rng.randf_range(-36, -6))
		if rng.randf() < 0.5:
			_betula_morta(m, p, rng.randf_range(4.0, 8.0), rng)
		else:
			_vistas._abeto(m, p, rng.randf_range(6.0, 11.0), Color(0.12, 0.16, 0.12), rng)
	# Troncos mortos de pé, sem copa.
	for k in 5:
		var p := Vector3(rng.randf_range(-10, 10), 0, rng.randf_range(-16, -5))
		m.caixa(Vector3(0.22, rng.randf_range(2.5, 5.0), 0.22), p + Vector3(0, 1.5, 0), Color(0.42, 0.4, 0.36))
	# A ocupação: o rastro de juncos pisados, e no fim dele um monte de pedras
	# chatas empilhadas com cuidado — ou, na outra, uma clareira de juncos
	# deitados em círculo, com estacas fincadas em volta.
	var fim := Vector3(1.5, 0, -9.0)
	if clareira:
		for k in 14:
			var a := TAU * k / 14.0
			var p := fim + Vector3(cos(a) * 2.4, 0, sin(a) * 2.4)
			m.caixa(Vector3(0.07, 0.8, 0.07), p + Vector3(0, 0.4, 0), Color(0.3, 0.28, 0.24))
		m.quad_h(fim + Vector3(-2.2, 0.03, -2.2), fim + Vector3(2.2, 0.03, 2.2), Color(0.5, 0.48, 0.34))
	else:
		for k in 12:
			var p := Vector3(0, 0.02, 2.0).lerp(fim, k / 12.0) + Vector3(rng.randf_range(-0.3, 0.3), 0, 0)
			m.quad_h(p + Vector3(-0.35, 0, -0.4), p + Vector3(0.35, 0, 0.4), Color(0.48, 0.45, 0.32))
		for k in 7:
			m.caixa(Vector3(0.7 - k * 0.07, 0.12, 0.5 - k * 0.04), fim + Vector3(rng.randf_range(-0.03, 0.03), 0.06 + k * 0.12, 0), Color(0.5, 0.5, 0.47) * rng.randf_range(0.85, 1.1))
	_instancia(m.fechar(), _mat(0.92, true), raiz)
	var ma := StandardMaterial3D.new()
	ma.vertex_color_use_as_albedo = true
	ma.roughness = 0.08
	ma.metallic = 0.3
	_instancia(agua.fechar(), ma, raiz, false)
	return {
		raiz = raiz, olho = Vector3(-0.5, 1.35, 4.0), alvo = fim + Vector3(0, 0.6, 0), fov = 52.0,
		sol = Vector3(0.4, -0.42, -0.75), sol_energia = 1.6, sombra = 30.0,
		ambiente = [Color(0.6, 0.63, 0.66), 0.4], ceu = [Color(0.6, 0.63, 0.66), Color(0.78, 0.79, 0.78)],
		neblina = 0.012, neblina_cor = Color(0.72, 0.74, 0.74), exposicao = 0.75,
		revelar = [1.35, -0.04, 2], semente = semente,
	}


## Uma bétula morta do pântano: o tronco pálido com os nós escuros, sem copa,
## uns galhos finos tortos.
func _betula_morta(m: Cidade.Malha, base: Vector3, alt: float, rng: RandomNumberGenerator) -> void:
	m.caixa(Vector3(0.16, alt, 0.16), base + Vector3(0, alt / 2, 0), Color(0.8, 0.78, 0.72))
	for k in 4:
		m.caixa(Vector3(0.17, 0.05, 0.17), base + Vector3(0, rng.randf_range(0.6, alt - 0.8), 0), Color(0.12, 0.12, 0.12))
	for k in rng.randi_range(3, 5):
		var de := base + Vector3(0, rng.randf_range(alt * 0.45, alt * 0.92), 0)
		var ang := rng.randf() * TAU
		var ate := de + Vector3(cos(ang), rng.randf_range(0.3, 0.9), sin(ang)) * rng.randf_range(0.8, 1.8)
		_galho(m, de, ate, 0.05, Color(0.62, 0.6, 0.55))


## Um galho: dois quads finos cruzados de `a` a `b`.
func _galho(m: Cidade.Malha, a: Vector3, b: Vector3, esp: float, cor: Color) -> void:
	var d := (b - a).normalized()
	var l1 := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized() * esp * 0.5
	var l2 := d.cross(l1).normalized() * esp * 0.5
	for l: Vector3 in [l1, l2]:
		var n := d.cross(l).normalized()
		m.quad(a - l, a + l, b + l * 0.3, b - l * 0.3, n, cor)


## A colina (cap. II): a mesma ocupação escondida, numa encosta — um terraço chato
## demais cortado no mato, e uma fileira de buracos redondos e regulares.
func _cena_colina() -> Dictionary:
	var raiz := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 52
	_ruido.seed = 52
	_ruido.frequency = 0.05
	var m := Cidade.Malha.new()
	var alt := func(x: float, z: float) -> float: return -z * 0.42 + _ruido.get_noise_2d(x, z) * 1.6
	var terraco := Rect2(-3.0, -14.0, 6.0, 4.0)
	for x in range(-40, 40):
		for z in range(-50, 8):
			var a := Vector3(x, alt.call(x, z), z)
			var b := Vector3(x + 1, alt.call(x + 1, z), z)
			var c := Vector3(x + 1, alt.call(x + 1, z + 1), z + 1)
			var d := Vector3(x, alt.call(x, z + 1), z + 1)
			for v: Vector3 in [a, b, c, d]:
				if terraco.has_point(Vector2(v.x, v.z)):
					v.y = alt.call(0.0, -12.0)
			var pts := [a, b, c, d]
			for i in 4:
				if terraco.has_point(Vector2(pts[i].x, pts[i].z)):
					pts[i].y = alt.call(0.0, -12.0)
			var n := ((pts[2] as Vector3) - (pts[0] as Vector3)).cross((pts[1] as Vector3) - (pts[3] as Vector3)).normalized()
			if n.y < 0.0:
				n = -n
			m.quad(pts[0], pts[1], pts[2], pts[3], n, Color(0.36, 0.38, 0.24) * rng.randf_range(0.85, 1.1))
	for k in 70:
		var p := Vector3(rng.randf_range(-30, 30), 0, rng.randf_range(-48, -16))
		p.y = alt.call(p.x, p.z) - 0.1
		_vistas._abeto(m, p, rng.randf_range(7.0, 12.0), Color(0.12, 0.16, 0.12), rng)
	for k in 160:
		var p := Vector3(rng.randf_range(-14, 14), 0, rng.randf_range(-16, 3))
		if terraco.grow(0.5).has_point(Vector2(p.x, p.z)):
			continue
		p.y = alt.call(p.x, p.z)
		_tufo(m, p, rng.randf_range(0.25, 0.55), rng.randi_range(6, 12), Color(0.4, 0.42, 0.24), rng)
	for k in 9:
		var p := Vector3(rng.randf_range(-12, 12), 0, rng.randf_range(-20, 0))
		p.y = alt.call(p.x, p.z)
		_vistas._bola(m, p, Vector3(rng.randf_range(0.4, 0.9), rng.randf_range(0.3, 0.6), rng.randf_range(0.4, 0.8)), Color(0.5, 0.5, 0.47), rng)
	# Os buracos: discos escuros em fila, regulares demais, na beira do terraço.
	var y0: float = alt.call(0.0, -12.0) + 0.03
	for k in 6:
		var c := Vector3(-2.4 + k * 0.95, y0, -10.3)
		for i in 8:
			var a0 := TAU * i / 8.0
			var a1 := TAU * (i + 1) / 8.0
			m.tri(c, c + Vector3(cos(a0), 0, sin(a0)) * 0.28, c + Vector3(cos(a1), 0, sin(a1)) * 0.28, Vector3.UP, Color(0.06, 0.06, 0.05))
	_instancia(m.fechar(), _mat(0.95, true), raiz)
	var olho := Vector3(1.5, alt.call(1.5, -1.0) + 1.6, -1.0)
	return {
		raiz = raiz, olho = olho, alvo = Vector3(0, alt.call(0.0, -12.0) + 0.5, -12.0), fov = 50.0,
		sol = Vector3(-0.3, -0.55, -0.78), sol_energia = 1.6, sombra = 40.0,
		ambiente = [Color(0.62, 0.65, 0.7), 0.35], ceu = [Color(0.55, 0.6, 0.68), Color(0.8, 0.8, 0.79)],
		neblina = 0.005, neblina_cor = Color(0.76, 0.78, 0.8), exposicao = 0.75,
		revelar = [1.35, -0.03, 1], semente = 52,
	}


## A casa de Akeley (cap. II): uma casa branca e bem cuidada, de dois andares e
## sótão; o gramado, o caminho ladeado de pedras, a porta georgiana. No gramado,
## vários cães policiais enormes, sentados junto de um homem de rosto agradável e
## barba grisalha aparada — o próprio Akeley, seu próprio fotógrafo, com a pera do
## disparador na mão direita.
##
## A casa é a da fazenda de verdade (só o que fica perto dela: a fazenda inteira
## não vai à placa).
func _cena_casa() -> Dictionary:
	var raiz := Node3D.new()
	var faz := (load(FAZENDA) as PackedScene).instantiate()
	var perto := Vector3(4.0, 0, 0)
	for nome in ["Chao", "Estrada", "PortaFrente", "Portas", "Janelas", "JanelasPuxado", "Obras", "Canil"]:
		var n := faz.get_node_or_null(NodePath(nome)) as Node3D
		if n == null:
			continue
		faz.remove_child(n)
		n.owner = null
		raiz.add_child(n)
	faz.free()
	# Só os pedaços das obras perto da casa (e nada do longe).
	var obras := raiz.get_node_or_null(^"Obras")
	if obras:
		for mi: MeshInstance3D in obras.find_children("*", "MeshInstance3D", true, false):
			var centro := mi.global_transform * mi.get_aabb().get_center() if mi.is_inside_tree() else mi.get_aabb().get_center()
			if String(mi.get_parent().name).contains("longe") or Vector2(centro.x - perto.x, centro.z - perto.z).length() > 40.0:
				mi.queue_free()
	# Akeley, de frente para a câmera, entre os cães.
	var ak := Pessoa.new()
	ak.altura = 1.78
	ak.cabelo = Color(0.62, 0.6, 0.56)
	ak.camisa = Color(0.82, 0.8, 0.74)
	ak.colete = Color(0.3, 0.28, 0.25)
	ak.paleto = true
	ak.calca = Color(0.3, 0.28, 0.25)
	raiz.add_child(ak)
	var onde := Vector3(16.5, 0.0, 2.4)
	ak.position = onde
	ak.rotation.y = deg_to_rad(-78.0)
	_barba_e_pera(ak)
	var caes := []
	for k in 5:
		var c := Cao.new()
		c.pose = Cao.Pose.SENTADO if k != 3 else Cao.Pose.DEITADO
		c.pelagem = [-0.4, 0.3, 0.0, 0.6, -0.2][k]
		c.porte = [1.05, 0.98, 1.02, 0.95, 1.0][k]
		raiz.add_child(c)
		c.position = onde + [Vector3(0.6, 0, -0.9), Vector3(0.9, 0, 0.7), Vector3(1.3, 0, -0.1), Vector3(1.6, 0, 1.4), Vector3(0.2, 0, 1.25)][k]
		c.rotation.y = deg_to_rad([-100.0, -70.0, -95.0, -40.0, -85.0][k])
		caes.append(c)
	return {
		raiz = raiz, olho = Vector3(25.0, 1.55, 4.0), alvo = Vector3(5.0, 3.4, 0.6), fov = 48.0,
		sol = Vector3(-0.75, -0.5, 0.25), sol_energia = 1.9, sol_cor = Color(1.0, 0.96, 0.9), sombra = 45.0,
		ambiente = [Color(0.64, 0.68, 0.74), 0.55], ceu = [Color(0.48, 0.58, 0.72), Color(0.84, 0.84, 0.82)],
		neblina = 0.004, neblina_cor = Color(0.8, 0.82, 0.84),
		revelar = [1.12, 0.03, 1], semente = 41, detalhes = {akeley = onde + Vector3(0, 1.2, 0)},
	}


## A barba grisalha aparada e a pera de borracha do disparador na mão direita, com o
## cabo que sai do quadro (ele é o próprio fotógrafo).
func _barba_e_pera(ak: Pessoa) -> void:
	var cab := ak.get_node_or_null(^"_Corpo/_Cabeca") as Node3D
	if cab:
		var m := Cidade.Malha.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		_vistas._bola(m, Vector3(0, 0.04, -0.065), Vector3(0.07, 0.06, 0.05), Color(0.6, 0.58, 0.54), rng)
		_vistas._bola(m, Vector3(0, 0.09, -0.085), Vector3(0.045, 0.012, 0.02), Color(0.58, 0.56, 0.52), rng)
		_instancia(m.fechar(), _mat(0.95), cab)
	var punho := ak.get_node_or_null(^"_Corpo/_OmbroD/_Cotovelo/_Punho") as Node3D
	var cotovelo := ak.get_node_or_null(^"_Corpo/_OmbroD/_Cotovelo") as Node3D
	if cotovelo:
		cotovelo.rotation.x = 0.7
	if punho:
		var m := Cidade.Malha.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = 4
		_vistas._bola(m, Vector3(0, -0.07, -0.02), Vector3(0.022, 0.03, 0.022), Color(0.15, 0.13, 0.12), rng)
		m.caixa(Vector3(0.006, 0.006, 1.6), Vector3(0.2, -0.3, 0.6), Color(0.1, 0.1, 0.1))
		_instancia(m.fechar(), _mat(0.6), punho)
