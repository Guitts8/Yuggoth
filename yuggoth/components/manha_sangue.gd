class_name ManhaSangue
extends EtapaInterludio
## I2 — a manhã do sangue (segunda, 3 de setembro; docs/PLANO_FAZENDA.md, "O resto
## do Interlúdio", 4): a carta de segunda vivida depois dos tiros. No quintal, as
## poças de sangue ao lado das poças da gosma verde (o cheiro turva a imagem de
## perto); os cinco cães mortos onde a noite os deixou, e o que levou o tiro nas
## costas; a escada de mão encostada na casa e o telhado, andável, com mais gosma e
## as telhas arrancadas; a vidraça do escritório reposta. Feito tudo, "Ir a
## Brattleboro" no Ford: ele vai buscar mais cães, e a etapa acaba.
##
## Cada frase da carta vem **depois** do que conta, como eco (o mesmo princípio da
## noite do telhado). Os vivos ficam quietos (Matilha.Modo.MANHA).

## Os cães mortos e onde caíram (do mundo): nome → [posição, giro em graus], na
## ordem; morrem os quatro primeiros que não são o das costas. O que levou o tiro
## nas costas é o que caiu no terceiro tiro, se ele ainda estiver lá
## (CaoIA.caido); senão, `nas_costas_padrao`, em `nas_costas_onde`.
@export var mortos: Dictionary = {}
@export var nas_costas_padrao := &"Sansão"
@export var nas_costas_onde := Vector3(9.5, 0, 3.5)

@export_group("Peças")
## As poças do quintal (visíveis só nesta etapa) e os centros das de gosma (o
## cheiro).
@export var pocas: Node3D
@export var gosma: PackedVector3Array = []
## O que há no telhado (a gosma, as telhas arrancadas).
@export var no_telhado: Node3D
## As covas atrás do celeiro (depois desta etapa: os cães enterrados).
@export var covas: Node3D
## A escada de mão encostada na casa (só nesta etapa).
@export var escada: Node3D
## Do pé da escada ao telhado (do mundo), na ordem de subir.
@export var subida: PackedVector3Array = []
## Para onde se olha subindo (a parede) e chegando (a cumeeira).
@export var olhar_subindo := Vector3.ZERO
@export var olhar_chegando := Vector3.ZERO
## A vidraça do escritório (a que estourou), os cacos no assoalho, e a nova,
## encostada debaixo da janela até ir para o caixilho.
@export var vidraca: Node3D
@export var estilhacos: Node3D
@export var vidraca_nova: Node3D
@export var diante_da_janela := Vector3.ZERO
## No Ford: onde ele senta e para onde olha (a estrada).
@export var banco_ford := Vector3.ZERO
@export var olhar_ford := Vector3.ZERO

@export_group("Áreas")
@export var ver_quintal: Area3D
@export var no_alto: Area3D
@export var olhar_cao: Interactable
@export var subir: Interactable
@export var descer: Interactable
@export var por_vidraca: Interactable
@export var ir_brattleboro: Interactable

@export_group("Sons")
@export var som_moscas: AudioStream
@export var som_degrau: AudioStream
@export var som_vidraca: AudioStream
@export var som_motor: AudioStream

@export_group("Falas")
## As frases da carta de segunda (ids: pocas, telhado, costas, vidracas,
## brattleboro), na letra de Akeley, depois do que contam.
@export var frases: Dictionary[StringName, NarrationLine] = {}

## O eco: segundos entre o acontecimento e a frase.
const ECO := 1.4
## Perto da gosma, a imagem turva (o cheiro).
const CHEIRO_RAIO := 1.8

var viu_quintal := false
var viu_costas := false
var subiu := false
var vidraca_posta := false
var _ocupado := false
var _no_telhado := false
var _partiu := false
var _cheiro := 0.0
var _moscas: Array[AudioStreamPlayer3D] = []


func _ready() -> void:
	set_process(false)
	for n: Node3D in [pocas, no_telhado, escada, vidraca_nova, covas]:
		if n:
			n.visible = false
	if ver_quintal:
		ver_quintal.body_entered.connect(func(b: Node3D) -> void:
			if b is Player and _ativa():
				_viu_o_quintal())
	if no_alto:
		no_alto.body_entered.connect(func(b: Node3D) -> void:
			if b is Player and _ativa():
				_chegou_ao_alto())
	if olhar_cao:
		olhar_cao.interacted.connect(func(_by: Node) -> void: _olhar_o_cao())
	if subir:
		subir.interacted.connect(func(_by: Node) -> void: _subir())
	if descer:
		descer.interacted.connect(func(_by: Node) -> void: _descer())
	if por_vidraca:
		por_vidraca.interacted.connect(func(_by: Node) -> void: _por_a_vidraca())
	if ir_brattleboro:
		ir_brattleboro.interacted.connect(func(_by: Node) -> void: _ir())
	_ligar.call_deferred()


func _ativa() -> bool:
	return fazenda != null and fazenda.etapa_atual == self and not feita


func _jogar() -> void:
	_montar()
	set_process(true)
	_ligar()
	while not feita and not _partiu and is_inside_tree():
		await get_tree().process_frame
	set_process(false)
	_soltar_o_cheiro()


## O quintal da manhã: as poças, os mortos, a escada, a vidraça nova; os vivos
## quietos.
func _montar() -> void:
	var m := fazenda.get_node_or_null(^"Caes") as Matilha
	pocas.visible = true
	no_telhado.visible = true
	escada.visible = true
	vidraca_nova.visible = vidraca != null and not vidraca.visible
	_matar(m)
	_guardar_o_rifle()
	if m:
		m.modo = Matilha.Modo.MANHA
	# As moscas, sobre cada morto.
	for c in (m.mortos() if m else [] as Array[CaoIA]):
		if som_moscas == null:
			break
		var a := AudioStreamPlayer3D.new()
		a.stream = som_moscas
		a.bus = &"Ambience"
		a.volume_db = -14.0
		a.unit_size = 1.2
		a.max_distance = 12.0
		a.autoplay = true
		add_child(a)
		a.global_position = c.global_position + Vector3.UP * 0.3
		_moscas.append(a)


## De manhã, o rifle fica encostado (subir a escada com ele na mão não dá).
func _guardar_o_rifle() -> void:
	var r := fazenda.preparacao.rifle if fazenda and fazenda.preparacao else null
	if r:
		r.visible = false
		r.process_mode = Node.PROCESS_MODE_DISABLED


## Os cinco: o que caiu no terceiro tiro (se estiver lá) é o das costas; os
## outros quatro, os primeiros da lista de `mortos` que não são ele.
func _matar(m: Matilha) -> void:
	if m == null:
		return
	var costas: CaoIA = null
	for c in m.caes():
		if c.caido and not c.morto and c.visible:
			costas = c
	if costas == null:
		costas = m.cao(String(nas_costas_padrao))
		if costas:
			costas.global_position = nas_costas_onde
	if costas:
		costas.morrer(Vector3(costas.global_position.x, nas_costas_onde.y, costas.global_position.z), rad_to_deg(costas.rotation.y))
		if olhar_cao:
			olhar_cao.global_position = costas.global_position + Vector3.UP * 0.3
	for nome in _outros_quatro(costas):
		var c := m.cao(String(nome))
		var par: Array = mortos[nome]
		if c and not c.morto:
			c.morrer(par[0], par[1])


func _outros_quatro(costas: CaoIA) -> Array:
	var lista: Array = []
	for nome in mortos.keys():
		if costas == null or StringName(nome) != StringName(costas.name):
			lista.append(nome)
	return lista.slice(0, 4)


func _process(delta: float) -> void:
	var p := fazenda.player if fazenda else null
	if p == null:
		return
	# O cheiro: perto da gosma, a imagem lacrimeja e o fôlego encurta.
	var perto := INF
	for g in gosma:
		perto = minf(perto, Vector2(p.global_position.x - g.x, p.global_position.z - g.z).length())
	var alvo := (1.0 - clampf((perto - 0.6) / CHEIRO_RAIO, 0.0, 1.0)) * 0.32
	_cheiro = move_toward(_cheiro, alvo, delta * 0.4)
	GameState.set_value(&"sonho", _cheiro)
	p.respiracao = fazenda.akeley_respiracao * (1.0 + _cheiro * 3.0 + (0.8 if _no_telhado else 0.0))
	# No telhado, perto da beira, a vertigem: a cabeça balança um pouco.
	if _no_telhado and not p.conduzido:
		var t := Time.get_ticks_msec() / 1000.0
		p.camera.h_offset = sin(t * 1.1) * 0.012
		p.camera.v_offset = sin(t * 0.7 + 1.0) * 0.01
	else:
		p.camera.h_offset = 0.0
		p.camera.v_offset = 0.0


func _soltar_o_cheiro() -> void:
	_cheiro = 0.0
	GameState.set_value(&"sonho", 0.0)
	if fazenda and fazenda.player:
		fazenda.player.respiracao = fazenda.akeley_respiracao
		fazenda.player.camera.h_offset = 0.0
		fazenda.player.camera.v_offset = 0.0


# --- As áreas ----------------------------------------------------------------------

## Cada área vale na sua hora; fora dela, sai da física (não tampa a mira).
func _ligar() -> void:
	var ativa := _ativa()
	_area(olhar_cao, ativa and not viu_costas and not _ocupado)
	_area(subir, ativa and not _no_telhado and not _ocupado)
	_area(descer, ativa and _no_telhado and not _ocupado)
	_area(por_vidraca, ativa and not vidraca_posta and not _ocupado)
	_area(ir_brattleboro, ativa and _pronto() and not _ocupado)


func _area(a: Interactable, sim: bool) -> void:
	if a:
		a.collision_layer = Interactable.LAYER_INTERACAO if sim else 0


func _pronto() -> bool:
	return viu_quintal and viu_costas and subiu and vidraca_posta and not _no_telhado


## O que a luz-guia aponta: o que falta.
func guias() -> Array[Interactable]:
	var lista: Array[Interactable] = []
	if not _ativa():
		return lista
	if not viu_costas:
		lista.append(olhar_cao)
	if not subiu:
		lista.append(subir)
	elif _no_telhado:
		lista.append(descer)
	if not vidraca_posta:
		lista.append(por_vidraca)
	if _pronto():
		lista.append(ir_brattleboro)
	return lista


func _eco(id: StringName) -> void:
	await get_tree().create_timer(ECO, false).timeout
	if is_inside_tree() and frases.has(id):
		Narrator.say(frases[id])


# --- Os acontecimentos -----------------------------------------------------------

func _viu_o_quintal() -> void:
	if viu_quintal:
		return
	viu_quintal = true
	_eco(&"pocas")


func _olhar_o_cao() -> void:
	if viu_costas or _ocupado:
		return
	var p := fazenda.player
	_ocupado = true
	_ligar()
	p.input_enabled = false
	var onde := olhar_cao.global_position
	var de := p.global_position
	var junto := onde + (Vector3(de.x - onde.x, 0, de.z - onde.z).normalized() * 1.1)
	junto.y = de.y
	await p.conduzir([junto], onde + Vector3.DOWN * 0.3)
	if feita or not is_inside_tree():
		return
	# Ele se abaixa junto do cão.
	p.abaixar = 0.7
	await get_tree().create_timer(2.0, false).timeout
	viu_costas = true
	_eco(&"costas")
	await get_tree().create_timer(2.5, false).timeout
	p.abaixar = 0.0
	_ocupado = false
	if not feita:
		p.input_enabled = true
	_ligar()


## A escada: do pé até o telhado, degrau a degrau.
func _subir() -> void:
	if _ocupado or _no_telhado or subida.size() < 2:
		return
	var p := fazenda.player
	_ocupado = true
	_ligar()
	p.input_enabled = false
	await p.conduzir([subida[0]], olhar_subindo)
	if feita or not is_inside_tree():
		return
	var degraus := _degraus()
	await p.conduzir(subida.slice(1, subida.size() - 1), olhar_subindo, 0.45, true)
	if feita or not is_inside_tree():
		return
	await p.conduzir([subida[-1]], olhar_chegando, 0.6, true)
	degraus.kill()
	_no_telhado = true
	_ocupado = false
	if not feita:
		p.input_enabled = true
	_ligar()


func _descer() -> void:
	if _ocupado or not _no_telhado or subida.size() < 2:
		return
	var p := fazenda.player
	_ocupado = true
	_ligar()
	p.input_enabled = false
	var volta := subida.duplicate()
	volta.reverse()
	await p.conduzir([volta[0]], olhar_subindo, 0.6, true)
	if feita or not is_inside_tree():
		return
	var degraus := _degraus()
	await p.conduzir(volta.slice(1), olhar_subindo, 0.45, true)
	degraus.kill()
	_no_telhado = false
	_ocupado = false
	if not feita:
		p.input_enabled = true
	_ligar()


## O estalo de cada degrau enquanto ele sobe ou desce.
func _degraus() -> Tween:
	var t := create_tween().set_loops()
	t.tween_callback(func() -> void:
		if som_degrau:
			AudioDirector.play_sfx(som_degrau, -8.0))
	t.tween_interval(0.42)
	return t


func _chegou_ao_alto() -> void:
	if subiu:
		return
	subiu = true
	_eco(&"telhado")
	_ligar()


## A vidraça nova: de junto da parede para o caixilho; os cacos, varridos.
func _por_a_vidraca() -> void:
	if vidraca_posta or _ocupado:
		return
	var p := fazenda.player
	_ocupado = true
	_ligar()
	p.input_enabled = false
	await p.conduzir([diante_da_janela], vidraca.global_position if vidraca else diante_da_janela)
	if feita or not is_inside_tree():
		return
	if vidraca_nova and vidraca:
		var t := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		t.tween_property(vidraca_nova, ^"global_transform", vidraca.global_transform, 1.4)
		await t.finished
		if feita or not is_inside_tree():
			return
	if som_vidraca:
		AudioDirector.play_sfx(som_vidraca, -6.0)
	await get_tree().create_timer(0.8, false).timeout
	_vidraca_no_lugar()
	vidraca_posta = true
	_eco(&"vidracas")
	_ocupado = false
	if not feita:
		p.input_enabled = true
	_ligar()


func _vidraca_no_lugar() -> void:
	if vidraca:
		vidraca.visible = true
	if vidraca_nova:
		vidraca_nova.visible = false
	if estilhacos:
		estilhacos.visible = false


## O Ford: ele senta ao volante, o motor pega, e a frase; a etapa acaba (a ida a
## Brattleboro fica fora de cena).
func _ir() -> void:
	if _ocupado or not _pronto():
		return
	var p := fazenda.player
	_ocupado = true
	_ligar()
	p.input_enabled = false
	await p.conduzir([banco_ford], olhar_ford)
	if feita or not is_inside_tree():
		return
	p.sit()
	if som_motor:
		AudioDirector.play_sfx(som_motor, -4.0)
	if frases.has(&"brattleboro"):
		await Narrator.say(frases[&"brattleboro"])
	await get_tree().create_timer(2.0, false).timeout
	_partiu = true


# --- Depois desta etapa -----------------------------------------------------------

## O que fica: a vidraça no lugar, o quintal limpo, os mortos enterrados atrás do
## celeiro (as covas), a escada guardada.
func restaurar(f: Fazenda) -> void:
	super(f)
	_vidraca_no_lugar()
	_guardar_o_rifle()
	for n: Node3D in [pocas, no_telhado, escada]:
		if n:
			n.visible = false
	if covas:
		covas.visible = true
	for a in _moscas:
		a.queue_free()
	_moscas.clear()
	var m := f.get_node_or_null(^"Caes") as Matilha if f else null
	if m:
		# Continuando de um save (a manhã não se viu): os cinco da lista.
		if m.mortos().is_empty():
			var costas := m.cao(String(nas_costas_padrao))
			if costas:
				costas.morto = true
			for nome in _outros_quatro(costas):
				var c := m.cao(String(nome))
				if c:
					c.morto = true
		for c in m.caes():
			if c.morto or c.caido:
				c.visible = false
				c.process_mode = Node.PROCESS_MODE_DISABLED
	_soltar_o_cheiro()
	_no_telhado = false
	_ligar()

