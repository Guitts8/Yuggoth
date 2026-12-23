extends "res://tests/smoke_test.gd"
## Os caminhos fora do roteiro (a sessão de tester): o que o jogador pode fazer
## que o teste de fumaça não faz — abrir a pausa ou o dossiê no meio de uma cena,
## sair para o menu e continuar no meio de um dia, esquecer a lareira, descer a
## escada com a carta na mão, folhear o diário vazio, continuar em Boston. E o
## macaco (só com CAMINHOS=macaco): um jogador ao acaso joga a demo inteira.
## Rodar com:
##   godot --headless --path . res://tests/caminhos_test.tscn
## Sai com código = número de falhas.

const ESCRITORIO := "res://levels/escritorio/escritorio.tscn"
## Um save e preferências próprios: roda junto com o teste de fumaça sem um
## sobrescrever o do outro.
const SAVE_CAMINHOS := "user://caminhos_test_save.json"
const SETTINGS_CAMINHOS := "user://caminhos_test_settings.cfg"

var root: Node
var reader: Control
var writer: Control
var pause: PauseMenu
var dossie: Control
var main_menu: MainMenu


## Todo erro do motor ou de script durante o teste (ex.: um lambda de tween com
## o nó já liberado) conta como falha no fim.
class Registro extends Logger:
	var erros := PackedStringArray()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		# Avisos não contam, menos o de uma tela liberada sem fechar (Events).
		if error_type == ERROR_TYPE_WARNING and not (code + rationale).contains("Tela liberada"):
			return
		var onde := "%s:%d" % [file, line]
		if not script_backtraces.is_empty() and script_backtraces[0].get_frame_count() > 0:
			onde = "%s:%d" % [script_backtraces[0].get_frame_file(0), script_backtraces[0].get_frame_line(0)]
		erros.append("%s (%s, %s)" % [code if rationale.is_empty() else rationale, function, onde])


var _registro := Registro.new()
## As últimas ações do macaco (para saber o que levou a um travamento).
var _historico := PackedStringArray()


func _anotar_acao(texto: String) -> void:
	_historico.append("[dia %s] %s" % [GameState.get_value(&"dia"), texto])
	if _historico.size() > 25:
		_historico.remove_at(0)


func _ready() -> void:
	# A demo (o fim depois dos tiros); o jogo completo segue, e tem a sua parte.
	Fazenda.demo = true
	OS.add_logger(_registro)
	# O macaco também tem o seu (um por semente): roda junto com os caminhos e com
	# outros macacos.
	var so := OS.get_environment("CAMINHOS").split(",", false)
	SaveSystem.save_path = SAVE_CAMINHOS.replace("caminhos", "macaco_" + OS.get_environment("SEMENTE")) if ("macaco" in so or "macaco_fazenda" in so) else SAVE_CAMINHOS
	SaveSystem.delete_save()
	Settings.settings_path = SETTINGS_CAMINHOS
	DirAccess.remove_absolute(SETTINGS_CAMINHOS)
	root = load("res://main/game_root.tscn").instantiate()
	root.boot_to_menu = false
	root.start_level = load("res://levels/test/test_room.tscn")
	add_child(root)
	if SceneDirector.is_busy:
		await SceneDirector.level_changed
	reader = root.get_node("UI/DocumentReader")
	writer = root.get_node("UI/ReplyWriter")
	dossie = root.get_node("UI/Dossier")
	pause = root.get_node("Menus/Necronomicon/Paginas/PauseMenu")
	main_menu = root.get_node("Menus/Necronomicon/Paginas/MainMenu")
	Engine.time_scale = 8.0

	# CAMINHOS=escada_com_a_carta,... roda só esses (depuração do próprio teste).
	# O macaco é longo (o jogo inteiro): só quando pedido (CAMINHOS=macaco).
	for parte: Callable in [_textos, _modais_no_meio_das_cenas, _menu_no_meio_do_dia, _escada_com_a_carta,
			_diario_vazio, _noite_sem_fogo, _estranhezas, _exame_na_ligacao_de_keene, _diario_na_ligacao_de_keene, _continuar_em_boston,
			_legenda_presa, _depuracao_no_meio_das_cenas, _menu_no_fim_da_demo, _fazenda_fora_do_roteiro,
			_menu_no_meio_da_noite, _depuracao_na_fazenda, _interludio_continua, _manha_de_segunda, _menu_pelo_teclado, _abertura_do_livro,
			_acessibilidade, _menu_pelo_mouse, _prologo_fora_do_roteiro, _boston_em_todas_as_ordens, _macaco, _macaco_fazenda]:
		var nome := parte.get_method().trim_prefix("_")
		if (so.is_empty() and not nome.begins_with("macaco")) or nome in so:
			print("-- %s" % parte.get_method())
			await parte.call()

	Engine.time_scale = 1.0
	_check(_registro.erros.is_empty(), "nenhum erro no log %s" % [_registro.erros if _registro.erros else ""])
	SaveSystem.delete_save()
	DirAccess.remove_absolute(SETTINGS_CAMINHOS)
	print("CAMINHOS: %s (%d falha(s))" % ["OK" if _failures == 0 else "FALHOU", _failures])
	get_tree().quit(_failures)


## O escritório na manhã do dia `n` (como o F2: o Prólogo feito), no corredor.
func _dia(n: int, estado := {}) -> Escritorio:
	GameState.reset()
	GameState.set_flag(&"prologo_concluido")
	GameState.set_value(&"dia", n)
	for k: StringName in estado:
		GameState.set_value(k, estado[k])
	await SceneDirector.change_level(ESCRITORIO, &"Porta", false)
	await _frames(2)
	return root.find_child("Escritorio", true, false) as Escritorio


## Do chão à carta lida: o correio do Dia 1 aberto e a carta no dossiê.
func _ler_carta_1(esc: Escritorio) -> void:
	await _entrar(esc)
	var dia1 := esc.find_child("Dia1", true, false)
	await _abrir_correio(esc, dia1.get_node("Envelope/Correio"))
	(dia1.get_node("Carta/Ler") as DocumentPickup).interact(esc.player)
	await _frames(2)
	reader.close()
	await _frames(2)


## O estado da porta e da cena, para as mensagens de falha.
func _estado(esc: Escritorio) -> String:
	return "[porta %s movendo %s enabled %s | conduzido %s input %s seated %s | saindo %s selando %s postando %s lapso %s | carta %s pos %s]" % [
		esc.calha.porta_aberta, esc.calha.movendo, esc.porta.enabled, esc.player.conduzido, esc.player.input_enabled,
		esc.player.seated, esc._saindo, esc.selando, esc.postando, esc.em_lapso, CartaSaida.atual != null, esc.player.global_position]


## Abre e fecha a pausa (Esc) e o dossiê (Tab), como o jogador, no meio de algo.
func _abrir_e_fechar_telas() -> void:
	# No tempo normal: acelerado, a cena acabaria enquanto as telas abrem e fecham.
	var escala := Engine.time_scale
	Engine.time_scale = 1.0
	await _press(&"ui_cancel")
	var abriu := pause.visible
	await _press(&"ui_cancel")
	await _press(&"dossie")
	abriu = abriu and dossie.visible
	await _press(&"dossie")
	Engine.time_scale = escala
	_check(abriu and not pause.visible and not dossie.visible and not get_tree().paused, "a pausa e o dossiê abrem e fecham no meio da cena")


# --- 1. Textos -------------------------------------------------------------------

## Todo documento, em toda combinação de tons das respostas, resolve um texto não
## vazio, sem tag BBCode aberta que atravesse parágrafos (o leitor pagina por
## parágrafo) nem tag desconhecida.
func _textos() -> void:
	var problemas := PackedStringArray()
	var conhecidas := ["i", "b", "u", "s", "center", "right", "font_size", "color", "sussurro", "tremulo", "queda", "ilegivel", "indent", "p", "url", "font", "nota"]
	var tags := RegEx.create_from_string("\\[(/?)([a-z_]+)[^\\]]*\\]")
	for arquivo in DirAccess.get_files_at("res://narrative/documents"):
		var doc := load("res://narrative/documents/" + arquivo.trim_suffix(".remap")) as DocumentData
		for tom in [-1, 0, 1]:
			GameState.reset()
			for d in range(1, 7):
				GameState.set_value(StringName("resposta_dia_%d" % d), tom)
			var textos: Array = [doc.resolve_pages()]
			for v in doc.variants:
				if v:
					textos.append(v.pages)
			for paginas: PackedStringArray in textos:
				if "".join(paginas).strip_edges().is_empty():
					problemas.append("%s: vazio" % doc.id)
				for pagina: String in paginas:
					for par in pagina.split("\n\n"):
						var abertas: Array[String] = []
						for m in tags.search_all(par):
							var nome := m.get_string(2)
							if nome not in conhecidas:
								problemas.append("%s: tag [%s]" % [doc.id, nome])
							elif m.get_string(1) == "/":
								if abertas.is_empty() or abertas.back() != nome:
									problemas.append("%s: [/%s] sem abrir" % [doc.id, nome])
								else:
									abertas.pop_back()
							else:
								abertas.append(nome)
						if not abertas.is_empty():
							problemas.append("%s: [%s] atravessa o parágrafo" % [doc.id, abertas.back()])
	var unicos := PackedStringArray()
	for p in problemas:
		if p not in unicos:
			unicos.append(p)
	_check(unicos.is_empty(), "documentos: texto em todo tom, tags BBCode fechadas no parágrafo %s" % [unicos if unicos else ""])
	var linhas := PackedStringArray()
	for arquivo in DirAccess.get_files_at("res://narrative/narration"):
		var linha := load("res://narrative/narration/" + arquivo.trim_suffix(".remap")) as NarrationLine
		if linha == null or linha.text.strip_edges().is_empty() or String(linha.id) != arquivo.trim_suffix(".remap").get_basename():
			linhas.append(arquivo)
	_check(linhas.is_empty(), "falas do narrador: texto e id igual ao arquivo %s" % [linhas if linhas else ""])
	GameState.reset()


# --- 2. Telas no meio das cenas --------------------------------------------------

## Playtest de tester: a pausa (Esc) ou o dossiê (Tab) abertos e fechados no meio
## de uma cena (selar, o diário, a porta) devolviam o controle antes da hora — ele
## andava com a carta sendo selada, levantava da mesa no meio do diário.
func _modais_no_meio_das_cenas() -> void:
	var esc := await _dia(1)
	var player := esc.player
	await _ler_carta_1(esc)
	var escrever: WriteReply = esc.find_child("Escrever", true, false)
	escrever.interact(player)
	await _frames(1)
	writer._choose(escrever.reply.options[0])
	writer._finish_writing()
	writer._seal()
	await _until(func() -> bool: return esc.selando, 10.0)
	await _seconds(1.0)
	await _abrir_e_fechar_telas()
	_check(esc.selando and not player.input_enabled, "selando: fechada a pausa, ele continua parado à mesa")
	await _until(func() -> bool: return not esc.selando, 60.0)
	await _frames(2)
	_check(player.input_enabled and CartaSaida.atual != null, "selada, o controle volta")

	# A porta: ele vai à maçaneta (conduzido); a pausa no meio não o solta.
	esc.porta.interact(player)
	await _frames(3)
	await _abrir_e_fechar_telas()
	_check(not player.input_enabled and (esc.calha.movendo or not esc.calha.porta_aberta), "abrindo a porta: fechada a pausa, ele continua conduzido")
	await _until(func() -> bool: return esc.calha.porta_aberta and player.input_enabled, 20.0)
	await _frames(2)
	esc.por_na_calha.interact(player)
	await _frames(3)
	await _abrir_e_fechar_telas()
	_check(esc.postando and not player.input_enabled, "pondo a carta na calha: a pausa não o solta (postando %s, input %s, carta %s)" % [esc.postando, player.input_enabled, CartaSaida.atual])
	await _until(func() -> bool: return not esc.postando, 30.0)
	await _entrar(esc)

	# O diário: com o caderno aberto e a pena escrevendo, a pausa e o dossiê.
	await _anotar(esc)
	await _until(func() -> bool: return esc.diario.aberto, 45.0)
	await _seconds(0.5)
	await _abrir_e_fechar_telas()
	_check(not player.input_enabled and player.seated, "escrevendo o diário: fechada a pausa, ele continua sentado escrevendo")
	Input.action_press(&"mover_frente")
	await _frames(4)
	Input.action_release(&"mover_frente")
	_check(player.seated and esc._saindo, "escrevendo o diário: andar não o levanta")
	await _until(func() -> bool: return esc._pode_ir and player.input_enabled, 90.0)
	_check(esc._pode_ir and player.input_enabled and not player.seated, "o diário acaba e o controle volta")
	_check(not Events.is_modal_open, "nenhuma tela presa aberta")


# --- 3. Menu e continuar no meio do dia -------------------------------------------

## Sair para o menu no meio de uma cena e continuar: volta ao checkpoint (o começo
## do dia), sem nada da cena pendurado (a carta na mão, a pilha, o sonho, a tela).
func _menu_no_meio_do_dia() -> void:
	var esc := await _dia(2)
	var dia2 := esc.find_child("Dia2", true, false)
	await _entrar(esc)
	var correio: Correspondencia = dia2.get_node("Envelope/Correio")
	correio.interact(esc.player)
	await _frames(2)
	_check(Correspondencia.na_mao.size() == 1, "Dia 2: o correio na mão")
	await _press(&"ui_cancel")
	await root.quit_to_menu()
	await _frames(2)
	_check(main_menu.visible and Correspondencia.na_mao.is_empty() and CartaSaida.atual == null and not get_tree().paused,
		"no menu, nada na mão nem a pausa presa")
	await root.continue_game()
	await _until(func() -> bool: return not SceneDirector.is_busy and SceneDirector.current_level == ESCRITORIO, 20.0)
	await _frames(3)
	esc = root.find_child("Escritorio", true, false)
	correio = esc.find_child("Dia2", true, false).get_node("Envelope/Correio")
	_check(GameState.get_value(&"dia") == 2 and correio.estado() == Correspondencia.NO_CHAO and esc._fora()
		and esc.player.input_enabled and not Events.is_modal_open, "continuar: a manhã do Dia 2, o correio no chão")
	await _check_dia(esc, 2)
	await _abrir_correio(esc, correio)
	for i in 3:
		correio.interact(esc.player)
	await _seconds(0.5)

	# No meio do sonho da noite 2, de volta ao menu e continuar: a manhã do Dia 2 de
	# novo (o checkpoint), sem a estética do sonho presa. (Responder pede as nove
	# fotografias fora do envelope.)
	while correio.tiradas() < correio.retirar.size():
		correio.interact(esc.player)
	await _seconds(0.7)
	(esc.find_child("Dia2", true, false).get_node("Carta/Ler") as DocumentPickup).interact(esc.player)
	await _frames(2)
	reader.close()
	await _frames(2)
	var escrever2: WriteReply = esc.find_child("Dia2", true, false).get_node("Escrever")
	escrever2.interact(esc.player)
	await _frames(1)
	writer._choose(escrever2.reply.options[0])
	writer._finish_writing()
	await _selar(esc, writer)
	await _porta(esc)
	await _anotar(esc)
	await _until(func() -> bool: return GameState.get_value(&"sonhando") == 2 and esc.player.input_enabled, 120.0)
	_check(GameState.get_value(&"sonhando") == 2, "a noite do Dia 2: o sonho " + _estado(esc))
	await root.quit_to_menu()
	await _frames(2)
	await root.continue_game()
	await _until(func() -> bool: return not SceneDirector.is_busy and SceneDirector.current_level == ESCRITORIO, 20.0)
	await _seconds(1.0)
	esc = root.find_child("Escritorio", true, false)
	_check(GameState.get_value(&"dia") == 2 and GameState.get_value(&"sonhando", 0) == 0 and is_zero_approx(GameState.get_number(&"sonho"))
		and root.dream_level < 0.2 and not esc.find_child("Noite2", true, false).visible, "continuar depois de sair no sonho: a manhã, sem o sonho")
	var fotos := esc.find_child("Fotografias", true, false).find_children("*", "Fotografia", false, false)
	_check(fotos.all(func(f: Node3D) -> bool: return not f.is_visible_in_tree()), "continuar: as fotografias de volta ao envelope (o checkpoint)")


# --- 4. A escada com a carta na mão --------------------------------------------------

## Com a carta selada na mão, ele abre a porta e, em vez da calha, desce a escada:
## o dia não acaba (falta postar); volta, a porta fecha atrás, e posta depois.
func _escada_com_a_carta() -> void:
	var esc := await _dia(1)
	var player := esc.player
	await _ler_carta_1(esc)
	var escrever: WriteReply = esc.find_child("Escrever", true, false)
	escrever.interact(player)
	await _frames(1)
	writer._choose(escrever.reply.options[1])
	writer._finish_writing()
	await _selar(esc, writer)
	esc.porta.interact(player)
	await _until(func() -> bool: return esc.calha.porta_aberta and player.input_enabled, 20.0)
	await _andar(player, [Vector3(esc.calha.soleira.x, 0, 3.8), esc.escada.global_position])
	await _seconds(1.0)
	_check(GameState.get_value(&"dia") == 1 and not esc._saindo and CartaSaida.atual != null, "com a carta na mão, a escada não acaba o dia")
	await _andar(player, [Vector3(esc.calha.soleira.x, 0, 3.8), Vector3(esc.calha.soleira.x, 0, 1.6), Vector3(-0.2, 0, 1.2)])
	await _until(func() -> bool: return not esc.calha.porta_aberta and not esc.calha.movendo, 20.0)
	_check(not esc.calha.porta_aberta and CartaSaida.atual != null, "de volta à sala, a porta fecha; a carta continua na mão")
	await _frames(2)
	esc.porta.interact(player)
	await _until(func() -> bool: return esc.calha.porta_aberta and player.input_enabled, 20.0)
	await _frames(2)
	esc.por_na_calha.interact(player)
	await _until(func() -> bool: return not esc.postando, 30.0)
	await _entrar(esc)
	_check(CartaSaida.atual == null and GameState.get_value(&"diario") == 1, "depois, a carta vai pela calha " + _estado(esc))


# --- 5. O diário vazio -------------------------------------------------------------

## "Ler o diário" no Dia 1, antes de qualquer entrada: abre na folha de rosto, o
## Esc fecha o caderno (não abre a pausa) e ele se levanta.
func _diario_vazio() -> void:
	var esc := await _dia(1)
	await _entrar(esc)
	var ler: Interactable = esc.diario.get_node("Ler")
	_check(ler.can_interact(esc.player), "Dia 1: \"Ler o diário\"")
	ler.interact(esc.player)
	await _until(func() -> bool: return esc.diario.lendo, 30.0)
	await _seconds(0.3)
	await _press(&"ui_cancel")
	_check(not pause.visible, "folheando o diário, o Esc fecha o caderno, não abre a pausa")
	await _until(func() -> bool: return esc.player.input_enabled and not esc.diario.aberto, 30.0)
	_check(esc.player.input_enabled and not esc.player.seated and not esc.diario.aberto and not Events.is_modal_open, "fechado o diário, ele se levanta")

	# O macaco (semente 1): o dossiê aberto enquanto o caderno abria; fechado o
	# dossiê, tudo se dava por fechado, e o Esc abria a pausa em vez de fechar o
	# caderno — ele ficava sentado, preso, entre a pausa e o diário.
	Engine.time_scale = 1.0
	ler.interact(esc.player)
	await _seconds(0.5)
	await _press(&"dossie")
	_check(dossie.visible and not esc.diario.lendo, "o dossiê abre enquanto o caderno abre")
	await _until(func() -> bool: return esc.diario.lendo, 30.0)
	await _press(&"dossie")
	_check(not dossie.visible and esc.diario.lendo and Events.is_modal_open, "fechado o dossiê, o diário continua aberto (e é uma tela)")
	await _press(&"ui_cancel")
	_check(not pause.visible and not esc.diario.lendo, "o Esc fecha o caderno, não abre a pausa")
	Engine.time_scale = 8.0
	await _until(func() -> bool: return esc.player.input_enabled and not esc.diario.aberto, 30.0)
	_check(esc.player.input_enabled and not esc.player.seated and not Events.is_modal_open, "e ele se levanta, livre")


# --- 6. A noite do Dia 5 sem o fogo -------------------------------------------------

## A lareira do Dia 5 não é obrigatória; anotado o dia sem tê-la acendido, "Sentar
## diante do fogo" só existe com o fogo: a fala diz o que falta, e acendê-la abre a
## noite (antes, ele ficava sem saber o que fazer).
func _noite_sem_fogo() -> void:
	var esc := await _dia(5, {&"escreveu_renovacao_dia_5": true, &"diario": 5, &"comecou_dia_5": true})
	await _entrar(esc)
	var dia5 := esc.find_child("Dia5", true, false)
	var sentar: LugarSono = esc._lugar_sono(5)
	var ditas: Array[String] = []
	var ouvir := func(texto: String, _estilo: Narrator.Style) -> void: ditas.append(texto)
	Narrator.line_started.connect(ouvir)
	await _anotar(esc)
	await _until(func() -> bool: return GameState.get_value(&"sono", 0) == 5 and esc.player.input_enabled, 120.0)
	Narrator.line_started.disconnect(ouvir)
	_check(not sentar.can_interact(esc.player) and ditas.any(func(d: String) -> bool: return d.contains("lareira")),
		"anotado o dia sem o fogo: a fala lembra a lareira %s" % [ditas])
	var acender: AcenderLareira = dia5.get_node("AcenderLareira")
	_check(acender.can_interact(esc.player), "a lareira ainda se acende")
	acender.interact(esc.player)
	await _frames(2)
	await _until(func() -> bool: return esc.player.input_enabled, 30.0)
	_check(sentar.can_interact(esc.player), "com o fogo aceso, \"Sentar diante do fogo\"")
	sentar.interact(esc.player)
	await _until(func() -> bool: return GameState.get_value(&"sonhando") == 5 and esc.player.input_enabled, 120.0)
	_check(GameState.get_value(&"sonhando") == 5, "diante do fogo, o sonho da noite 5")
	await _frames(2)
	_check(not esc.porta.can_interact(esc.player) and not esc.diario.get_node("Ler").visible,
		"no sonho, a porta não oferece \"Ir para casa\" nem o caderno \"Ler o diário\"")
	esc.find_child("TelefoneSonho", true, false).interact(esc.player)
	await _until(func() -> bool: return GameState.get_value(&"sonhando") == 0 and not SceneDirector.hold_black, 90.0)
	await _ir_para_casa(esc)
	await _until(func() -> bool: return GameState.get_value(&"dia") == 6 and not SceneDirector.hold_black and not esc._saindo, 45.0)
	_check(GameState.get_value(&"dia") == 6, "e a noite segue até o fim de agosto")


# --- 6a. As estranhezas (Fase 6) ------------------------------------------------------

## Com a exposição alta, no Dia 4: o relógio parado mostra outra hora e o cilindro
## sai da máquina — só fora da vista (ele está no corredor). Tocar o disco põe o
## cilindro de volta, e não acontece mais. Com a exposição baixa, nada muda.
func _estranhezas() -> void:
	var esc := await _dia(4, {&"comecou_dia_4": true, &"exposicao": 0.1, &"fono_cilindro": true, &"tocou_disco": true})
	await _seconds(5.0)
	_check(not GameState.has_flag(&"estranheza_relogio") and not GameState.has_flag(&"estranheza_cilindro"), "exposição baixa: nada estranho")
	esc = await _dia(4, {&"comecou_dia_4": true, &"exposicao": 0.8, &"fono_cilindro": true, &"tocou_disco": true})
	var cera: Node3D = esc.find_child("MaquinaFonografo", true, false).get_node("Cilindro/Cera")
	var no_mandril := cera.transform
	await _until(func() -> bool: return GameState.has_flag(&"estranheza_relogio") and GameState.has_flag(&"estranheza_cilindro"), 20.0)
	_check(GameState.has_flag(&"estranheza_relogio") and GameState.has_flag(&"estranheza_cilindro") and not cera.transform.is_equal_approx(no_mandril),
		"exposição alta, fora da vista: o relógio noutra hora, o cilindro fora da máquina")
	await _entrar(esc)
	var fono: Fonografo = esc.find_child("MaquinaFonografo", true, false).get_node("Fonografo")
	fono.interact(esc.player)
	await _frames(2)
	_check(cera.transform.is_equal_approx(no_mandril) and GameState.has_flag(&"estranheza_cilindro_desfeita"), "tocar o disco põe o cilindro de volta")
	fono.parar()


# --- 6b. Examinando quando a ligação leva a Boston ---------------------------------

## O macaco (semente 2): examinando algo enquanto o relato de Keene acabava, a fase
## trocava para Boston com o visualizador aberto sobre um objeto já liberado (erro
## a cada quadro, a tela de exame presa em Boston). E as cartas da noite apareciam
## na mesa uns segundos antes da troca.
func _exame_na_ligacao_de_keene() -> void:
	var esc := await _dia(4, {&"comecou_dia_4": true, &"ligou_agencia_arkham": true, &"ligou_boston": true,
		&"ligou_telegrama_noturno": true, &"narrou_cartao_sexta": true, &"correio_telegrama_pedra": 3, &"correio_julho": 3})
	await _entrar(esc)
	var tel: Telefone = esc.find_child("Telefone", true, false)
	_check(tel.atual() != null and tel.atual().id == &"relato_keene", "sexta-feira: o telefone toca (Keene)")
	tel.interact(esc.player)
	await _frames(2)
	var escrever: WriteReply = esc.find_child("Dia4", true, false).get_node("Escrever")
	var alvo: Examinable = null
	for e: Examinable in esc.find_children("*", "Examinable", true, false):
		if e.is_visible_in_tree() and e.can_interact(esc.player):
			alvo = e
			break
	var viewer: Control = root.get_node("UI/ExamineViewer")
	var escreveu_antes := [false]
	# Examinando sem parar enquanto a ligação corre; acabada, ele sai a pé
	# (playtest 11) — fecha o exame, abre a porta, desce a escada.
	while tel.em_ligacao() or not esc._pode_ir:
		if is_instance_valid(alvo) and not viewer.visible and not Events.is_modal_open:
			alvo.interact(esc.player)
		if is_instance_valid(escrever) and escrever.can_interact(esc.player):
			escreveu_antes[0] = true
		await get_tree().process_frame
	_check(SceneDirector.current_level == ESCRITORIO, "acabada a ligação de Keene, examinando: ainda no escritório (sai-se a pé)")
	await _until(func() -> bool: return viewer.visible, 5.0)
	viewer.close()
	await _sair_para_boston(esc)
	await _until(func() -> bool: return SceneDirector.current_level.ends_with("boston.tscn") and not SceneDirector.is_busy, 30.0)
	await _frames(3)
	_check(not escreveu_antes[0], "as cartas da noite só depois de Boston")
	_check(SceneDirector.current_level.ends_with("boston.tscn") and not viewer.visible and not Events.is_modal_open,
		"examinando quando a ligação acaba: em Boston, o exame fechado e nenhuma tela presa")


## O macaco (semente 7, sessão de tester 2): lendo o diário enquanto o relato de
## Keene acabava, a fase trocava para Boston com o caderno aberto; a tela nunca
## fechava, e o jogador ficava sem controle pelo resto do jogo.
func _diario_na_ligacao_de_keene() -> void:
	var esc := await _dia(4, {&"comecou_dia_4": true, &"ligou_agencia_arkham": true, &"ligou_boston": true,
		&"ligou_telegrama_noturno": true, &"narrou_cartao_sexta": true, &"correio_telegrama_pedra": 3, &"correio_julho": 3})
	await _entrar(esc)
	var tel: Telefone = esc.find_child("Telefone", true, false)
	tel.interact(esc.player)
	await _until(func() -> bool: return tel.em_ligacao() and esc.player.input_enabled, 20.0)
	var ler: Interactable = esc.diario.get_node("Ler")
	_check(ler.can_interact(esc.player), "ao telefone com Keene: \"Ler o diário\"")
	ler.interact(esc.player)
	# Acabada a ligação, ainda folheando: nada troca de fase; ele fecha o caderno e
	# sai a pé (playtest 11).
	await _until(func() -> bool: return esc._pode_ir and esc.diario.lendo, 120.0)
	_check(SceneDirector.current_level == ESCRITORIO and esc.diario.lendo, "acabado o relato de Keene, folheando: ainda no escritório")
	esc.diario.lendo = false
	await _sair_para_boston(esc)
	await _until(func() -> bool: return SceneDirector.current_level.ends_with("boston.tscn") and not SceneDirector.is_busy, 30.0)
	await _seconds(1.0)
	var boston: Boston = root.find_child("Boston", true, false)
	_check(boston != null and not Events.is_modal_open and boston.player.input_enabled,
		"lendo o diário quando a ligação leva a Boston: lá, nenhuma tela presa, e ele anda")


# --- 7. Continuar em Boston -----------------------------------------------------------

## O checkpoint da Boston (a troca de fase salva): sair dali para o menu e
## continuar volta ao corredor da pensão, e a volta a Arkham segue de noite.
func _continuar_em_boston() -> void:
	GameState.reset()
	GameState.set_flag(&"prologo_concluido")
	GameState.set_value(&"dia", 4)
	for f: StringName in [&"comecou_dia_4", &"ligou_agencia_arkham", &"ligou_boston", &"ligou_telegrama_noturno", &"ligou_relato_keene",
			&"narrou_cartao_sexta", &"leu_telegrama_pedra"]:
		GameState.set_flag(f)
	await SceneDirector.change_level("res://levels/boston/boston.tscn", &"", false)
	await _frames(2)
	await root.quit_to_menu()
	await _frames(2)
	await root.continue_game()
	await _until(func() -> bool: return not SceneDirector.is_busy and SceneDirector.current_level != "", 20.0)
	await _frames(3)
	var boston: Boston = root.find_child("Boston", true, false)
	_check(boston != null and GameState.get_value(&"dia") == 4, "continuar na Boston: o corredor da pensão")
	if boston == null:
		return
	boston.bater.interact(boston.player)
	await _until(func() -> bool: return GameState.has_flag(&"porta_aberta_boston"), 20.0)
	var rapaz: Interlocutor = boston.get_node("%Conversa")
	rapaz.interact(boston.player)
	await _frames(1)
	while rapaz.em_conversa():
		if OpcoesConversa.atual and OpcoesConversa.atual.is_inside_tree():
			OpcoesConversa.atual.confirmar(0)
		await get_tree().process_frame
	await _until(func() -> bool: return boston.saida.can_interact(boston.player), 20.0)
	_check(boston.saida.can_interact(boston.player), "a conversa acaba e a escada leva de volta")
	await _andar(boston.player, [Vector3(0, 0, 2.6), boston.descida.global_position], 20.0)
	await _until(func() -> bool: return SceneDirector.current_level == ESCRITORIO and not SceneDirector.is_busy, 30.0)
	await _frames(3)
	var esc: Escritorio = root.find_child("Escritorio", true, false)
	_check(esc.world_env.environment == esc.env_noite, "de volta a Arkham, de noite")
	await _entrar(esc)
	_check((esc.find_child("Dia4", true, false).get_node("Escrever") as WriteReply).can_interact(esc.player), "as cartas da noite esperam")


# --- 7b. A legenda presa ------------------------------------------------------------------

## Sessão de tester 2: a legenda de som (o disco, o telefone, uma conversa) ficava
## na tela depois de sair para o menu ou trocar de fase, até o tempo dela acabar —
## e reaparecia por cima do jogo continuado.
func _legenda_presa() -> void:
	var hud := root.get_node("UI/HUD")
	var esc := await _dia(4, {&"comecou_dia_4": true, &"fono_corneta": true, &"fono_manivela": true, &"fono_agulha": true,
		&"fono_cilindro": true, &"cilindro_chegou": true, &"tocou_disco": true})
	await _entrar(esc)
	# No tempo normal: acelerado, a legenda acabaria sozinha durante o fade.
	Engine.time_scale = 1.0
	var legendas: Array[String] = []
	var ouvir := func(t: String, _s: float) -> void: legendas.append(t)
	Events.subtitle_requested.connect(ouvir)
	esc.fonografo.tocar()
	await _until(func() -> bool: return legendas.any(func(t: String) -> bool: return not t.is_empty()), 60.0)
	Events.subtitle_requested.disconnect(ouvir)
	_check(hud.subtitle.modulate.a > 0.5 and not hud.subtitle.text.is_empty(), "o disco tocando: a legenda na tela")
	await root.quit_to_menu()
	await _frames(2)
	await root.continue_game()
	await _until(func() -> bool: return not SceneDirector.is_busy and SceneDirector.current_level == ESCRITORIO, 20.0)
	await _frames(3)
	_check(_sem_legenda(), "saído para o menu com o disco tocando: ao continuar, a legenda não volta")
	Engine.time_scale = 8.0


func _sem_legenda() -> bool:
	var hud := root.get_node("UI/HUD")
	return hud.subtitle.text.is_empty() or hud.subtitle.modulate.a < 0.05


# --- 7c. F2/F3 no meio das cenas -----------------------------------------------------------

## Os atalhos de teste (F2 pula o dia, F3 recarrega) no meio de uma cena: selando,
## escrevendo o diário, adormecendo, ao telefone, no lapso, acendendo a lareira.
## Nada fica pendurado (a tela de sonho, as pálpebras, a legenda, a pausa), e o dia
## seguinte (ou o mesmo) se joga.
func _depuracao_no_meio_das_cenas() -> void:
	var dep := get_node_or_null(^"/root/Depuracao")
	if dep == null:
		return
	# Selando a carta, F3: a carta selada não se perde (antes, a resposta ficava
	# escrita e a carta sumia com o load — não havia mais o que postar).
	var esc := await _dia(1)
	await _ler_carta_1(esc)
	var escrever: WriteReply = esc.find_child("Escrever", true, false)
	escrever.interact(esc.player)
	await _frames(1)
	writer._choose(escrever.reply.options[0])
	writer._finish_writing()
	writer._seal()
	await _until(func() -> bool: return esc.selando, 10.0)
	await _seconds(1.0)
	esc = await _atalho(dep.recarregar_dia)
	await _limpo(esc, 1, "F3 selando")
	_check(CartaSaida.atual != null, "F3 selando: a carta selada continua na mão")
	if CartaSaida.atual:
		await _porta(esc)
	_check(GameState.get_value(&"diario") == 1, "F3 selando: a carta vai pela calha, e falta o diário")

	# Escrevendo o diário, F2.
	await _anotar(esc)
	await _until(func() -> bool: return esc.diario.aberto, 45.0)
	esc = await _atalho(dep.pular_dia)
	await _limpo(esc, 2, "F2 escrevendo o diário")

	# Adormecendo à mesa (a noite 2), F2.
	esc = await _dia(2, {&"comecou_dia_2": true, &"escreveu_resposta_dia_2": true, &"resposta_dia_2": 0, &"diario": 2})
	await _entrar(esc)
	await _anotar(esc)
	await _until(func() -> bool: return GameState.get_number(&"sonho") > 0.2, 120.0)
	_check(GameState.get_number(&"sonho") > 0.2, "Dia 2: adormecendo à mesa")
	esc = await _atalho(dep.pular_dia)
	await _limpo(esc, 3, "F2 adormecendo")

	# Ao telefone (o relato de Keene, que leva a Boston), F2: nem a legenda nem a
	# Boston vêm depois.
	esc = await _dia(4, {&"comecou_dia_4": true, &"ligou_agencia_arkham": true, &"ligou_boston": true,
		&"ligou_telegrama_noturno": true, &"narrou_cartao_sexta": true, &"correio_telegrama_pedra": 3, &"correio_julho": 3})
	await _entrar(esc)
	var tel: Telefone = esc.find_child("Telefone", true, false)
	var legendas: Array[String] = []
	var ouvir := func(t: String, _s: float) -> void: legendas.append(t)
	Events.subtitle_requested.connect(ouvir)
	tel.interact(esc.player)
	await _until(func() -> bool: return legendas.any(func(t: String) -> bool: return not t.is_empty()), 30.0)
	Events.subtitle_requested.disconnect(ouvir)
	esc = await _atalho(dep.pular_dia)
	await _limpo(esc, 5, "F2 ao telefone")
	await _seconds(3.0)
	_check(SceneDirector.current_level == ESCRITORIO and GameState.get_value(&"dia") == 5, "F2 ao telefone: a ligação não leva a Boston depois")

	# No meio do lapso (Dia 5), F2.
	esc = await _dia(5, {&"comecou_dia_5": true})
	await _entrar(esc)
	SceneDirector.time_skip(load("res://narrative/narration/cartao_aprofundava.tres"))
	await _until(func() -> bool: return esc.lapso.passando, 30.0)
	await _seconds(0.5)
	esc = await _atalho(dep.pular_dia)
	await _limpo(esc, 6, "F2 no meio do lapso")

	# Acendendo a lareira (Dia 6), F3.
	esc = await _dia(6, {&"comecou_dia_6": true})
	await _entrar(esc)
	var acender: AcenderLareira = esc.find_child("Dia6", true, false).get_node("AcenderLareira")
	acender.interact(esc.player)
	await _seconds(1.0)
	_check(not esc.player.input_enabled, "Dia 6: acendendo a lareira")
	esc = await _atalho(dep.recarregar_dia)
	await _limpo(esc, 6, "F3 acendendo a lareira")


## Aperta o atalho de teste e espera o escritório novo (o atalho volta o tempo a 1×).
func _atalho(acao: Callable) -> Escritorio:
	acao.call()
	await _until(func() -> bool: return SceneDirector.is_busy, 5.0)
	await _until(func() -> bool: return not SceneDirector.is_busy, 30.0)
	await _frames(3)
	Engine.time_scale = 8.0
	return root.find_child("Escritorio", true, false) as Escritorio


## Depois de um atalho no meio de uma cena: o dia `n`, nada pendurado, e ele entra.
func _limpo(esc: Escritorio, n: int, quando: String) -> void:
	await _seconds(1.5)
	var pendurados := root.get_tree().root.find_children("*", "Palpebras", true, false) \
		+ root.get_tree().root.find_children("*", "TintaTransicao", true, false)
	_check(esc != null and GameState.get_value(&"dia") == n and not Events.is_modal_open and not get_tree().paused
		and pendurados.is_empty() and Correspondencia.na_mao.is_empty(),
		"%s: o Dia %d, sem tela nem pálpebras presas %s" % [quando, n, pendurados])
	_check(root.dream_level < 0.2 and is_zero_approx(GameState.get_number(&"sonho")) and int(GameState.get_value(&"sonhando", 0)) == 0,
		"%s: sem o sonho" % quando)
	_check(_sem_legenda(), "%s: sem legenda presa" % quando)
	if esc == null:
		return
	await _entrar(esc)
	_check(esc.player.input_enabled and not esc.player.seated and is_zero_approx(esc.player.debrucado), "%s: ele entra e anda" % quando)


# --- 7d. O menu no fim da demo ---------------------------------------------------------------

## Postada a última carta, a tinta, que cai no quintal da fazenda (F2), e o
## cartão do fim em tela preta. No cartão, o Esc abre a pausa; sair para o menu e
## continuar volta ao começo do Interlúdio (o checkpoint é a troca de fase), sem
## a tela preta presa, com Akeley e o balde.
func _menu_no_fim_da_demo() -> void:
	var esc := await _dia(6, {&"comecou_dia_6": true, &"escreveu_resposta_dia_6": true, &"resposta_dia_6": 1})
	await _entrar(esc)
	CartaSaida.criar(esc.miskatonic, load("res://narrative/replies/resposta_dia_6.tres"))
	await _frames(2)
	await _porta(esc)
	var tinta_na_tela := func() -> bool: return get_tree().root.get_children().any(func(n: Node) -> bool: return n is TintaTransicao)
	await _until(tinta_na_tela, 60.0)
	_check(tinta_na_tela.call(), "a última carta postada: a tinta")
	await _press(&"ui_cancel")
	_check(not pause.visible, "durante a tinta, a pausa não abre")
	await _until(func() -> bool: return SceneDirector.current_level == FAZENDA and not tinta_na_tela.call(), 120.0)
	_check(SceneDirector.current_level == FAZENDA, "a tinta cai no quintal da fazenda")
	# A rotina (F5), de uma vez: o caminho aqui é o do menu no fim.
	var faz_r := root.find_child("Fazenda", true, false) as Fazenda
	await _until(func() -> bool: return faz_r.rotina._ativa, 60.0)
	faz_r.rotina.pular()
	await _until(func() -> bool: return SceneDirector.hold_black and Narrator.is_speaking(), 120.0)
	Engine.time_scale = 1.0
	await _press(&"ui_cancel")
	_check(pause.visible, "no cartão do fim, o Esc abre a pausa")
	if pause.visible:
		await root.quit_to_menu()
		await _frames(3)
	Engine.time_scale = 8.0
	await _seconds(2.0)
	_check(main_menu.visible and not SceneDirector.hold_black and not get_tree().paused, "saído no cartão do fim: o menu, sem a tela presa")
	await root.continue_game()
	await _until(func() -> bool: return not SceneDirector.is_busy and SceneDirector.current_level == FAZENDA, 20.0)
	await _seconds(2.0)
	var faz := root.find_child("Fazenda", true, false) as Fazenda
	_check(faz != null and GameState.has_flag(&"interludio") and SceneDirector._fade.modulate.a < 0.05 and not SceneDirector.hold_black and not main_menu.visible,
		"continuar: o começo do Interlúdio, à vista")
	if faz:
		# A chegada é a descida do céu, também ao continuar (F3).
		await _until(func() -> bool: return not faz.descendo, 40.0)
		_check(faz.balde.visible and faz.player.input_enabled and not Events.is_modal_open, "Akeley com o balde, e anda")


# --- 7f. A fazenda fora do roteiro (sessão de tester 4) ----------------------------------------

## O Interlúdio pelo F4 (o estado do fim do Dia 6, 2 de setembro); espera a descida
## do céu acabar, se pedido.
func _interludio(esperar_descida := true) -> Fazenda:
	await get_node(^"/root/Depuracao").interludio()
	Engine.time_scale = 8.0
	await _frames(3)
	var faz := root.get(&"_level") as Fazenda
	if faz and esperar_descida:
		await _until(func() -> bool: return not faz.descendo, 40.0)
		await _frames(2)
	return faz


## Põe Akeley em `de`, mira a área (ou `alvo`) e aperta E; se a mira não a pegou,
## usa direto (e diz o que pegou). Não espera a ação acabar.
func _usar(p: Player, area: Interactable, de: Vector3, alvo := Vector3.INF) -> bool:
	p.global_position = de
	p.velocity = Vector3.ZERO
	await _mirar(p, area.global_position if alvo == Vector3.INF else alvo)
	var mirou := p._target == area
	if mirou:
		await _press(&"interagir")
	else:
		print("   (a mira em %s pegou %s)" % [area.name, p.ray.get_collider()])
		area.interact(p)
	return mirou


## A fazenda como um jogador que não segue o roteiro: a pausa na descida e no meio
## das cenas, o Tab (sem dossiê), a rotina e a preparação fora de ordem, Yautja sem
## chamar, a noite com os tiros de trás para a frente.
func _fazenda_fora_do_roteiro() -> void:
	var faz := await _interludio(false)
	_check(faz != null, "F4: o Interlúdio")
	if faz == null:
		return
	var p := faz.player
	# A pausa no meio da descida do céu.
	await _until(func() -> bool: return faz._camera_ceu != null, 10.0)
	await _seconds(0.5)
	await _press(&"ui_cancel")
	var pausou := pause.visible and get_tree().paused
	if pause.visible:
		await _seconds(0.3)
		await _press(&"ui_cancel")
	_check(pausou and not pause.visible and not get_tree().paused, "na descida do céu, o Esc abre e fecha a pausa")
	await _until(func() -> bool: return not faz.descendo, 60.0)
	_check(p.camera.current and p.input_enabled and faz.balde.visible, "depois da pausa, a descida chega aos olhos de Akeley, com o balde")
	await _press(&"dossie")
	_check(not dossie.visible and not Events.is_modal_open, "como Akeley, o Tab não abre o dossiê")

	# A rotina: a pausa no meio da ração; o celeiro antes da lenha; a caixa de
	# correio com a braçada nos braços; Yautja sem chamar.
	var r := faz.rotina
	await _until(func() -> bool: return r._ativa, 20.0)
	var livre_r := func() -> bool: return not r._ocupado and p.input_enabled
	await _usar(p, r.por_racao, Vector3(-1.0, 0, -15.45), Vector3(-2.4, 0.4, -16.2))
	await _seconds(0.4)
	await _press(&"ui_cancel")
	var pausou_r := pause.visible
	if pause.visible:
		await _seconds(0.3)
		await _press(&"ui_cancel")
	await _until(livre_r, 40.0)
	_check(pausou_r and p.input_enabled and r.etapa == Rotina.Etapa.AGUA and r.racao_gamela.scale.x > 0.9,
		"despejando a ração, a pausa abre e fecha; a ração acaba na gamela e ele anda")
	await _usar(p, r.bombear, r.diante_da_bomba)
	await _until(livre_r, 30.0)
	var beb := r.encher_bebedouro.global_position
	await _usar(p, r.encher_bebedouro, Vector3(beb.x - 1.1, 0, beb.z), beb)
	await _until(livre_r, 30.0)
	await _usar(p, r.fechar_celeiro, r.fechar_celeiro.global_position + Vector3(0, -1.4, 2.2))
	await _until(livre_r, 30.0)
	_check(r.celeiro_feito and r.etapa == Rotina.Etapa.LIVRE, "o celeiro antes da lenha: a rotina espera a lenha")
	await _usar(p, r.pegar_lenha, Vector3(-11.0, 0, 3.6))
	await _until(livre_r, 30.0)
	await _usar(p, r.abrir_caixa, Vector3(26.6, 0, 2.4))
	await _until(livre_r, 40.0)
	_check(r.caixa_feita and r.bracada.visible and r.etapa == Rotina.Etapa.LIVRE, "a caixa de correio com a braçada nos braços")
	await _usar(p, r.por_lenha, Vector3(2.5, 0.6, 3.7))
	await _until(func() -> bool: return r.etapa == Rotina.Etapa.CHAMAR, 40.0)
	# Sem chamar Yautja: em meio minuto acaba do mesmo jeito.
	await _until(func() -> bool: return r.etapa == Rotina.Etapa.FIM, 80.0)
	await _seconds(1.0)
	_check(r.etapa == Rotina.Etapa.FIM and not is_instance_valid(r._chamar) and p.input_enabled, "sem chamar Yautja, a rotina acaba sozinha")

	# A preparação de trás para a frente: os cães soltos primeiro, o telefone duas
	# vezes, o rifle pela metade, a pausa acendendo a lareira, os lampiões e as
	# venezianas, e só então os últimos cartuchos.
	var pr := faz.preparacao
	await _until(func() -> bool: return pr._ativa, 60.0)
	var livre_p := func() -> bool: return not pr._ocupado and p.input_enabled
	await _usar(p, pr.soltar_caes, pr.soltar_caes.global_position + Vector3(0.05, -0.7, 0.65), pr.soltar_caes.global_position + Vector3(0, -0.1, -0.15))
	await _until(livre_p, 30.0)
	_check(pr.caes_soltos and faz.get_node("Caes").modo == Matilha.Modo.SOLTOS and not pr.feita, "os cães soltos primeiro")
	for k in 2:
		await _usar(p, pr.telefone, Vector3(2.4, 0.6, 0.3))
		await _until(livre_p, 30.0)
	_check(pr.telefone.collision_layer != 0 and p.input_enabled, "o telefone, duas vezes: mudo, e ainda à mão")
	await _usar(p, pr.pegar_rifle, Vector3(-1.0, 0.6, -4.2))
	await _until(livre_p, 30.0)
	for k in 2:
		await _usar(p, pr.carregar_rifle, Vector3(-1.4, 0.6, -3.2))
		await _until(livre_p, 30.0)
	_check(pr.cartuchos == 2 and pr.rifle.visible and pr.carregar_rifle.collision_layer != 0, "o rifle pela metade (2 de 4)")
	await _usar(p, pr.acender_lareira, Vector3(3.0, 0.6, 2.9))
	await _seconds(0.6)
	await _press(&"ui_cancel")
	var pausou_l := pause.visible
	if pause.visible:
		await _seconds(0.3)
		await _press(&"ui_cancel")
	await _until(func() -> bool: return pr.lareira_acesa and p.input_enabled, 40.0)
	_check(pausou_l and pr.lareira_acesa and p.input_enabled and not pr.feita, "acendendo a lareira, a pausa abre e fecha; o fogo pega")
	await _usar(p, pr.lampioes[0], Vector3(4.6, 0.6, 3.25))
	await _until(func() -> bool: return pr.lampioes[0].aceso and p.input_enabled, 20.0)
	for l in pr.lampioes:
		if not l.aceso:
			l.interact(p)
			await _until(func() -> bool: return l.aceso and p.input_enabled, 20.0)
	for v in pr.venezianas:
		if not v.fechada:
			v.interact(p)
			await _until(func() -> bool: return p.input_enabled, 20.0)
	await _frames(3)
	_check(not pr.feita and pr._falta() == &"rifle", "luzes e venezianas feitas: ainda falta o rifle")
	for k in 2:
		await _usar(p, pr.carregar_rifle, Vector3(-1.4, 0.6, -3.2))
		await _until(livre_p, 30.0)
	_check(pr.feita and pr.cartuchos == Preparacao.CARTUCHOS, "o último cartucho fecha a preparação")

	# A noite: a pausa no cochilo; com as luzes acesas não se atira; os tiros da
	# sala para o escritório (de trás para a frente).
	var n := faz.noite_telhado
	await _until(func() -> bool: return n.etapa == NoiteTelhado.Etapa.SENTAR, 30.0)
	await _usar(p, n.sentar, Vector3(2.7, 0.6, 4.2))
	await _until(func() -> bool: return n.etapa == NoiteTelhado.Etapa.ESPERA and p.seated and not p.conduzido, 30.0)
	await _seconds(4.0)
	await _press(&"ui_cancel")
	var pausou_n := pause.visible
	if pause.visible:
		await _seconds(0.3)
		await _press(&"ui_cancel")
	await _until(func() -> bool: return n.etapa == NoiteTelhado.Etapa.APAGAR, 200.0)
	await _frames(3)
	_check(pausou_n and n.etapa == NoiteTelhado.Etapa.APAGAR and p.input_enabled and not p.seated,
		"a pausa no cochilo; depois, as balas, e o jogo é dele")
	_check(n.atirar.all(func(a: Interactable) -> bool: return a.collision_layer == 0) and n.apagar[1].collision_layer == 0,
		"com a luz do escritório acesa: nem seteira nem o lampião da sala")
	await _usar(p, n.apagar[0], Vector3(4.6, 0.6, 3.25))
	await _until(func() -> bool: return not n.apagar[0].aceso and p.input_enabled, 10.0)
	_check(n.etapa == NoiteTelhado.Etapa.TIROS and n.atirar[3].collision_layer == 0 and n.atirar[2].collision_layer == 0,
		"com a luz da sala acesa, as seteiras de lá esperam")
	await _usar(p, n.apagar[1], Vector3(3.4, 0.6, -2.6))
	await _until(func() -> bool: return not n.apagar[1].aceso and p.input_enabled, 10.0)
	var de_pe := [Vector3(4.55, 0.6, 4.8), Vector3(4.6, 0.6, 4.55), Vector3(4.55, 0.6, -2.6), Vector3(4.6, 0.6, -4.55)]
	for i: int in [3, 2, 1, 0]:
		await _usar(p, n.atirar[i], de_pe[i])
		await _until(func() -> bool: return (not n._ocupado and p.input_enabled) or n.etapa == NoiteTelhado.Etapa.FIM, 30.0)
	var caidos := (faz.get_node("Caes") as Matilha).caes().filter(func(c: CaoIA) -> bool: return c.caido)
	_check(n.tiros == 4 and caidos.size() == 1 and n.etapa == NoiteTelhado.Etapa.FIM, "de trás para a frente: os quatro tiros, um ganido (%d)" % caidos.size())
	await _until(func() -> bool: return main_menu.visible, 120.0)
	_check(main_menu.visible and not SceneDirector.hold_black and Narrator.voz == Narrator.Voz.WILMARTH, "a fazenda fora do roteiro chega ao fim da demo")


## Sair para o menu no meio da noite do telhado (o cheiro: a imagem turva, as
## pálpebras de pé) e continuar: o entardecer do começo, limpo.
func _menu_no_meio_da_noite() -> void:
	var faz := await _interludio()
	if faz == null:
		_check(false, "F4: o Interlúdio")
		return
	faz.rotina.pular()
	await _until(func() -> bool: return faz.preparacao._ativa, 30.0)
	faz.preparacao.pular()
	var n := faz.noite_telhado
	await _until(func() -> bool: return n.etapa == NoiteTelhado.Etapa.SENTAR, 30.0)
	n.sentar.interact(faz.player)
	await _until(func() -> bool: return GameState.get_number(&"sonho") > 0.2, 200.0)
	_check(GameState.get_number(&"sonho") > 0.2, "o cheiro: a imagem turva")
	await _press(&"ui_cancel")
	_check(pause.visible, "no cheiro, o Esc abre a pausa")
	await root.quit_to_menu()
	await _frames(3)
	await _seconds(2.0)
	var pendurados := get_tree().root.find_children("*", "Palpebras", true, false)
	_check(main_menu.visible and not get_tree().paused and pendurados.is_empty() and is_zero_approx(GameState.get_number(&"sonho")) and root.dream_level < 0.2,
		"saído no meio da noite: o menu, sem pálpebras nem a imagem turva %s" % [pendurados])
	_check(Narrator.voz == Narrator.Voz.WILMARTH and _sem_legenda(), "no menu, a voz de Wilmarth e nenhuma legenda presa")
	await root.continue_game()
	await _until(func() -> bool: return not SceneDirector.is_busy and SceneDirector.current_level == FAZENDA, 20.0)
	faz = root.get(&"_level") as Fazenda
	if faz == null:
		_check(false, "continuar: a fazenda")
		return
	await _until(func() -> bool: return not faz.descendo, 40.0)
	await _seconds(1.0)
	_check(faz.rotina.etapa == Rotina.Etapa.RACAO and faz.balde.visible and is_zero_approx(faz.noite) and faz.player.input_enabled
		and faz.noite_telhado.etapa == NoiteTelhado.Etapa.ANTES and AudioDirector.get_ambience() == faz.som_passaros,
		"continuar: o entardecer de novo, com os pássaros, e a rotina do começo")
	SceneDirector.clear_level()


## O F2 de teste na fazenda no meio de cada cena (despejando a ração, acendendo a
## lareira, indo à poltrona): a etapa pula, e nada fica pela metade por cima da
## seguinte.
func _depuracao_na_fazenda() -> void:
	var dep := get_node(^"/root/Depuracao")
	var faz := await _interludio()
	if faz == null:
		_check(false, "F4: o Interlúdio")
		return
	var p := faz.player
	var matilha := faz.get_node("Caes") as Matilha
	var r := faz.rotina
	await _until(func() -> bool: return r._ativa, 20.0)
	r.por_racao.interact(p)
	await _seconds(0.2)
	dep.pular_dia()
	Engine.time_scale = 8.0
	await _until(func() -> bool: return faz.preparacao._ativa, 30.0)
	# A ração anda devagar ao longo da gamela: a cena em curso acaba primeiro.
	await _until(func() -> bool: return not r._ocupado and p.input_enabled, 40.0)
	await _seconds(2.0)
	_check(r.etapa == Rotina.Etapa.FIM and faz.preparacao._ativa and p.input_enabled and not r._ocupado,
		"F2 despejando a ração: a rotina pulada, ele anda (etapa %s, preparação %s, controle %s, ocupada %s)"
		% [Rotina.Etapa.keys()[r.etapa], faz.preparacao._ativa, p.input_enabled, r._ocupado])
	_check(matilha.modo == Matilha.Modo.DEPOIS and not faz.balde.visible, "F2 despejando a ração: os cães não voltam a comer; sem o balde na mão (%s)" % Matilha.Modo.keys()[matilha.modo])
	var pr := faz.preparacao
	pr.acender_lareira.interact(p)
	await _seconds(0.4)
	dep.pular_dia()
	Engine.time_scale = 8.0
	await _until(func() -> bool: return faz.noite_telhado.etapa == NoiteTelhado.Etapa.SENTAR, 30.0)
	# Ajoelhado, o fósforo: a cena em curso acaba (o fogo, já aceso, não recomeça).
	await _until(func() -> bool: return p.input_enabled and not pr.acender_lareira._acendendo, 40.0)
	await _seconds(1.0)
	_check(pr.acender_lareira.fogo == null or pr.acender_lareira.fogo.intensidade > 0.9, "F2 acendendo a lareira: o fogo não volta ao começo")
	_check(pr.feita and pr.lareira_acesa and p.input_enabled and not p.conduzido and is_zero_approx(p.abaixar),
		"F2 acendendo a lareira: a preparação pulada, ele de pé e anda (feita %s, acesa %s, controle %s, conduzido %s, abaixar %.2f)"
		% [pr.feita, pr.lareira_acesa, p.input_enabled, p.conduzido, p.abaixar])
	var n := faz.noite_telhado
	n.sentar.interact(p)
	await _seconds(0.3)
	dep.pular_dia()
	Engine.time_scale = 8.0
	await _until(func() -> bool: return main_menu.visible, 120.0)
	await _seconds(1.0)
	var pendurados := get_tree().root.find_children("*", "Palpebras", true, false)
	_check(main_menu.visible and not get_tree().paused and pendurados.is_empty() and not SceneDirector.hold_black,
		"F2 indo à poltrona: a noite pulada, o fim da demo, nada preso %s" % [pendurados])


# --- 7g. O jogo completo depois da noite do telhado (I1) -------------------------------------

## Sem a feature `demo`: depois dos tiros, o dia nasce cinzento (sem pássaros), a
## etapa 1 do Interlúdio fica no save, e continuar volta à manhã — o domingo refeito
## de uma vez, Akeley no escritório dele, sem a descida do céu nem o balde.
func _interludio_continua() -> void:
	Fazenda.demo = false
	var faz := await _interludio()
	if faz == null:
		_check(false, "F4: o Interlúdio")
		Fazenda.demo = true
		return
	faz.rotina.pular()
	await _until(func() -> bool: return faz.preparacao._ativa, 30.0)
	faz.preparacao.pular()
	await _until(func() -> bool: return faz.noite_telhado.etapa == NoiteTelhado.Etapa.SENTAR, 30.0)
	faz.noite_telhado.pular()
	await _until(func() -> bool: return faz.manha > 0.3, 30.0)
	_check(faz.manha > 0.3 and not SceneDirector.hold_black and not main_menu.visible, "jogo completo: depois dos tiros, o dia nasce (sem o cartão do fim)")
	await _until(func() -> bool: return faz.manha >= 0.999 and faz.player.input_enabled, 60.0)
	_check(faz.player.input_enabled and AudioDirector.get_ambience() == faz.som and faz.sol.light_energy > 0.2,
		"a manhã cinzenta: a luz do dia, sem pássaros, e ele anda")
	_check(int(GameState.get_value(&"interludio_etapa", 0)) == 1 and SaveSystem.has_save(), "a etapa 1 do Interlúdio, salva")
	await _press(&"ui_cancel")
	await root.quit_to_menu()
	await _frames(3)
	await _seconds(1.0)
	await root.continue_game()
	await _until(func() -> bool: return not SceneDirector.is_busy and SceneDirector.current_level == FAZENDA, 20.0)
	faz = root.get(&"_level") as Fazenda
	await _seconds(2.0)
	_check(faz != null and not faz.descendo and faz.manha >= 0.999 and not faz.balde.visible and faz.player.input_enabled
		and faz.player.global_position.distance_to(faz.inicio_manha) < 0.6 and Narrator.voz == Narrator.Voz.AKELEY,
		"continuar: a manhã de segunda, Akeley no escritório dele, sem a descida nem o balde %s" % [str(
			[faz.descendo, faz.manha, faz.balde.visible, faz.player.input_enabled, faz.player.global_position, Narrator.voz] if faz else [])])
	_check(faz != null and faz.noite_telhado.feita and faz.rotina.etapa == Rotina.Etapa.FIM and faz.preparacao.feita
		and AudioDirector.get_ambience() == faz.som, "continuar: o domingo refeito, sem pássaros")
	SceneDirector.clear_level()
	Fazenda.demo = true


# --- 7h. A manhã do sangue (I2) -------------------------------------------------------------

## O Interlúdio direto numa etapa (como continuar um save nela), no jogo completo.
func _interludio_na_etapa(n: int) -> Fazenda:
	GameState.reset()
	GameState.set_flag(&"prologo_concluido")
	GameState.set_value(&"dia", 6)
	for flag: StringName in [&"comecou_dia_6", &"leu_carta_akeley_quarta", &"escreveu_resposta_dia_6", &"interludio"]:
		GameState.set_flag(flag)
	GameState.set_value(&"interludio_etapa", n)
	await SceneDirector.change_level(FAZENDA, &"Entardecer", false)
	await _frames(3)
	var faz := root.get(&"_level") as Fazenda
	if faz:
		await _until(func() -> bool: return faz.player.input_enabled, 20.0)
	return faz


## A segunda de manhã: as poças, os cinco mortos, o cão das costas, a escada e o
## telhado andável (e não se cai dele), a vidraça nova, o Ford; e continuar depois
## dela: o quintal limpo, as covas, a vidraça no lugar.
func _manha_de_segunda() -> void:
	Fazenda.demo = false
	var faz := await _interludio_na_etapa(1)
	var e := faz.get_node_or_null(^"ManhaSangue") as ManhaSangue if faz else null
	_check(e != null and faz.etapa_atual == e, "a etapa 1: a manhã do sangue")
	if e == null:
		Fazenda.demo = true
		return
	var p := faz.player
	var m := faz.get_node("Caes") as Matilha
	await _seconds(2.0)
	_check(m.mortos().size() == 5 and m.modo == Matilha.Modo.MANHA and e.pocas.visible and e.escada.visible,
		"os cinco mortos, os vivos quietos, as poças, a escada (%d mortos)" % m.mortos().size())
	_check(m.caes().filter(func(c: CaoIA) -> bool: return c.visible and not c.morto and not c.fugiu).size() == 6, "seis vivos")
	# De dia, os lampiões apagados e o fogo nas brasas, sem sombra (a placa integrada).
	var acesos := faz.preparacao.lampioes.filter(func(l: Lampiao) -> bool: return l.aceso or (l.luz and l.luz.visible))
	var fogo := faz.preparacao.acender_lareira.fogo
	_check(acesos.is_empty() and fogo.intensidade <= Fazenda.BRASAS + 0.01 and not fogo.luz.shadow_enabled,
		"de dia: os lampiões apagados (%d acesos), o fogo nas brasas (%.2f), sem sombra" % [acesos.size(), fogo.intensidade])
	# O quintal: as poças, e o eco.
	p.global_position = Vector3(10.0, 0.2, 0.0)
	await _until(func() -> bool: return e.viu_quintal, 10.0)
	_check(e.viu_quintal, "no quintal: as poças (o eco da carta)")
	# O cheiro, junto da gosma.
	p.global_position = Vector3(e.gosma[0].x + 0.3, 0.2, e.gosma[0].z)
	await _seconds(3.0)
	_check(GameState.get_number(&"sonho") > 0.1, "junto da gosma, a imagem turva (%.2f)" % GameState.get_number(&"sonho"))
	# O cão das costas.
	var cao_p := e.olhar_cao.global_position
	await _usar(p, e.olhar_cao, cao_p + Vector3(1.2, -0.3, 0.0), cao_p)
	await _until(func() -> bool: return e.viu_costas and p.input_enabled, 30.0)
	_check(e.viu_costas and p.input_enabled and is_zero_approx(p.abaixar), "o cão das costas (a frase), e ele se levanta")
	# A escada e o telhado.
	await _usar(p, e.subir, e.subida[0] + Vector3(-0.4, 0, 0), e.subir.global_position)
	await _until(func() -> bool: return e._no_telhado and p.input_enabled, 40.0)
	await _seconds(1.5)
	_check(e._no_telhado and p.global_position.y > 6.6 and p.is_on_floor(), "subiu a escada: no telhado, de pé %s" % p.global_position)
	# Andar até a gosma por cima do escritório, passando a cumeeira.
	await _andar(p, [Vector3(1.4, 0, -2.0), Vector3(1.6, 0, 2.0), Vector3(3.2, 0, 3.0)], 30.0)
	await _seconds(1.0)
	_check(e.subiu and p.global_position.y > 7.0 and p.global_position.x > 2.0, "anda no telhado até a gosma, por cima do escritório %s" % p.global_position)
	# Na beira, a parede invisível segura.
	await _andar(p, [Vector3(8.0, 0, 3.0)], 6.0)
	await _seconds(1.0)
	_check(p.global_position.y > 6.0 and p.global_position.x < 6.7, "na beira do leste, não cai %s" % p.global_position)
	# Descer.
	await _andar(p, [Vector3(1.6, 0, 2.0), Vector3(1.4, 0, -2.0), Vector3(-2.4, 0, -2.6)], 30.0)
	e.descer.interact(p)
	await _until(func() -> bool: return not e._no_telhado and p.input_enabled, 40.0)
	await _seconds(1.0)
	_check(not e._no_telhado and p.global_position.y < 1.0 and p.is_on_floor(), "desce a escada %s" % p.global_position)
	_check(e.ir_brattleboro.collision_layer == 0, "ainda falta a vidraça: o Ford espera")
	# A vidraça.
	await _usar(p, e.por_vidraca, e.diante_da_janela + Vector3(0, 0, -0.3), e.por_vidraca.global_position)
	await _until(func() -> bool: return e.vidraca_posta and p.input_enabled, 30.0)
	_check(e.vidraca.visible and not e.estilhacos.visible and not e.vidraca_nova.visible, "a vidraça nova no lugar, os cacos varridos")
	# O Ford.
	await _usar(p, e.ir_brattleboro, e.ir_brattleboro.global_position + Vector3(-0.6, -1.0, -0.9), e.ir_brattleboro.global_position)
	await _until(func() -> bool: return e.feita, 40.0)
	_check(e.feita and is_zero_approx(GameState.get_number(&"sonho")), "ao Ford: a etapa acaba (vai a Brattleboro)")
	await _until(func() -> bool: return main_menu.visible, 120.0)
	# Continuar depois dela (a etapa 2 ainda não existe: o que ficou da manhã).
	faz = await _interludio_na_etapa(2)
	e = faz.get_node_or_null(^"ManhaSangue") as ManhaSangue if faz else null
	if e:
		m = faz.get_node("Caes") as Matilha
		await _seconds(1.0)
		var vivos := m.caes().filter(func(c: CaoIA) -> bool: return c.visible)
		_check(e.vidraca.visible and not e.pocas.visible and e.covas.visible and not e.escada.visible and vivos.size() == 6,
			"depois da manhã: a vidraça no lugar, o quintal limpo, as covas, seis cães (%d)" % vivos.size())
	SceneDirector.clear_level()
	Fazenda.demo = true


# --- 7e. O menu pelo teclado ------------------------------------------------------------------

## O Necronomicon sem mouse: as setas andam pelo sumário, Enter abre as Opções (a
## folha vira), Esc volta com o foco nas Opções, e Continuar volta ao jogo.
func _menu_pelo_teclado() -> void:
	await _dia(2)
	await root.quit_to_menu()
	await _until(func() -> bool: return main_menu.visible and not SceneDirector.is_busy, 10.0)
	Engine.time_scale = 1.0
	await _seconds(2.0)
	var foco := func() -> Control: return main_menu.get_viewport().gui_get_focus_owner()
	_check(foco.call() == main_menu.continue_button, "menu: o foco começa em Continuar (há save)")
	await _press(&"ui_down")
	await _press(&"ui_down")
	_check(foco.call() == main_menu.options_button, "menu: duas setas para baixo, Opções")
	await _tecla(&"ui_accept")
	await _seconds(1.5)
	var opcoes: OptionsMenu = main_menu.options_menu
	_check(opcoes.visible and opcoes.get_viewport().gui_get_focus_owner() != null, "Enter: as Opções, com o foco num controle")
	await _press(&"ui_cancel")
	await _seconds(1.5)
	_check(not opcoes.visible and main_menu.visible and foco.call() == main_menu.options_button, "Esc: de volta ao sumário, o foco nas Opções")
	await _press(&"ui_up")
	await _press(&"ui_up")
	_check(foco.call() == main_menu.continue_button, "menu: duas setas para cima, Continuar")
	await _tecla(&"ui_accept")
	await _until(func() -> bool: return not main_menu.visible and not SceneDirector.is_busy and SceneDirector.current_level == ESCRITORIO, 20.0)
	Engine.time_scale = 8.0
	await _frames(3)
	_check(not main_menu.visible and SceneDirector.current_level == ESCRITORIO and GameState.get_value(&"dia") == 2 and not Events.is_modal_open,
		"Enter em Continuar: de volta ao Dia 2")


## O jogo começando (o menu com a abertura): enquanto a capa abre, as teclas não
## escolhem nada; uma tecla pula a abertura, e o livro responde.
func _abertura_do_livro() -> void:
	var nec: Necronomicon = root.get_node("Menus/Necronomicon")
	await _dia(1)
	await root.quit_to_menu()
	await _until(func() -> bool: return main_menu.visible and not SceneDirector.is_busy, 10.0)
	main_menu.close()
	await _frames(2)
	Engine.time_scale = 1.0
	main_menu.open(true)
	await _frames(3)
	_check(nec.visible and not nec.pronto(), "a abertura: o livro ainda fechado não responde")
	await _tecla(&"ui_down")
	_check(nec.pronto() and main_menu.get_viewport().gui_get_focus_owner() == main_menu.continue_button,
		"uma tecla pula a abertura (sem mexer no sumário)")
	await _tecla(&"ui_down")
	_check(main_menu.get_viewport().gui_get_focus_owner() == main_menu.new_game_button, "depois, as setas andam no sumário")
	# Sem tecla nenhuma, a abertura acaba sozinha.
	main_menu.close()
	await _frames(2)
	main_menu.open(true)
	await _until(func() -> bool: return nec.pronto(), 15.0)
	_check(nec.pronto(), "a abertura acaba sozinha")
	Engine.time_scale = 8.0


## As opções de acessibilidade: o campo de visão chega à câmera do jogador, ao vivo;
## o tremor e a ondulação a zero desligam o tremor das formas e o afim.
func _acessibilidade() -> void:
	var esc := await _dia(1)
	Settings.set_value(&"campo_visao", 90.0)
	await _seconds(1.0)
	_check(absf(esc.player.camera.fov - 90.0) < 1.0, "campo de visão 90°: a câmera do jogador acompanha (%.1f)" % esc.player.camera.fov)
	Settings.set_value(&"tremor", 0.0)
	Settings.set_value(&"distorcao", 0.0)
	await _quadros(3)
	_check(is_zero_approx(root.tremor_atual) and is_zero_approx(root.afim_atual), "tremor e ondulação a zero: desligados")
	GameState.set_value(&"sonho", 1.0)
	await _quadros(3)
	_check(is_zero_approx(root.tremor_atual), "nem no sonho o tremor volta")
	GameState.set_value(&"sonho", 0.0)
	Settings.reset_to_defaults()
	await _quadros(3)
	_check(root.tremor_atual > 0.0, "restaurados os padrões, o tremor volta")


## Quadros de processo (o que o GameRoot calcula no _process; com o tempo
## acelerado, vários quadros de física cabem num de processo).
func _quadros(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Aperta e solta (os botões agem na soltura, como no teclado de verdade).
func _tecla(action: StringName) -> void:
	await _press(action)
	var solta := InputEventAction.new()
	solta.action = action
	solta.pressed = false
	Input.parse_input_event(solta)
	for i in 3:
		await get_tree().process_frame


# --- 7f. O menu pelo mouse ---------------------------------------------------------------------

## O Necronomicon pelo mouse (sessão de tester 3): o ponteiro sobre uma entrada,
## projetada da página ao livro 3D e à tela, a escolhe (o raio da câmera até a
## página devolve o mesmo ponto); o clique abre as Opções; um clique fora do
## livro não faz nada; o clique em Voltar e depois em Continuar volta ao jogo.
func _menu_pelo_mouse() -> void:
	var nec: Necronomicon = root.get_node("Menus/Necronomicon")
	await _dia(3)
	await root.quit_to_menu()
	await _until(func() -> bool: return main_menu.visible and nec.pronto() and not SceneDirector.is_busy, 15.0)
	Engine.time_scale = 1.0
	await _seconds(1.5)
	var foco := func() -> Control: return main_menu.get_viewport().gui_get_focus_owner()
	# O raio de volta: a tela de cada entrada cai na mesma entrada.
	var ida_e_volta := true
	for b: Control in [main_menu.continue_button, main_menu.new_game_button, main_menu.options_button]:
		var uv := b.get_global_rect().get_center() / Vector2(Necronomicon.TINTA)
		var volta: Variant = nec._na_pagina(_tela_da_pagina(nec, uv))
		if volta == null or (volta as Vector2).distance_to(uv) > 0.01:
			ida_e_volta = false
			print("   %s: uv %s, de volta %s" % [b.name, uv, volta])
	_check(ida_e_volta, "menu pelo mouse: o ponto da tela de cada entrada volta à mesma entrada")
	await _mouse_em(nec, main_menu.options_button)
	_check(foco.call() == main_menu.options_button, "o ponteiro sobre Opções a escolhe")
	await _clique(nec, main_menu.options_button)
	await _seconds(1.5)
	var opcoes: OptionsMenu = main_menu.options_menu
	_check(opcoes.visible, "o clique em Opções vira a folha")
	# Fora do livro (o canto da tela, a mesa): nada muda.
	await _clique_na_tela(Vector2(4, 4))
	await _seconds(0.5)
	_check(nec._na_pagina(Vector2(4, 4)) == null and opcoes.visible, "o clique fora do livro não faz nada")
	await _clique(nec, opcoes.back_button)
	await _seconds(1.5)
	_check(main_menu.visible and not opcoes.visible, "o clique em Voltar volta ao sumário")
	await _clique(nec, main_menu.continue_button)
	await _until(func() -> bool: return not main_menu.visible and not SceneDirector.is_busy and SceneDirector.current_level == ESCRITORIO, 20.0)
	Engine.time_scale = 8.0
	await _frames(3)
	_check(not main_menu.visible and GameState.get_value(&"dia") == 3 and not Events.is_modal_open, "o clique em Continuar volta ao Dia 3")


## A posição na tela do ponto `uv` (0..1 nas duas páginas) do livro 3D.
func _tela_da_pagina(nec: Necronomicon, uv: Vector2) -> Vector2:
	var p := nec._livro.global_transform * nec._ponto_da_pagina(uv)
	var local := nec._camera.unproject_position(p)
	return local * nec._container.size / Vector2(nec._mundo.size) + nec._container.global_position


func _mouse_em(nec: Necronomicon, c: Control) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = _tela_da_pagina(nec, c.get_global_rect().get_center() / Vector2(Necronomicon.TINTA))
	ev.global_position = ev.position
	# Direto no viewport raiz, em coordenadas dele (no headless, a janela do sistema
	# reescala a posição de um evento posto por Input.parse_input_event).
	get_tree().root.push_input(ev, true)
	for i in 3:
		await get_tree().process_frame


func _clique(nec: Necronomicon, c: Control) -> void:
	await _mouse_em(nec, c)
	await _clique_na_tela(_tela_da_pagina(nec, c.get_global_rect().get_center() / Vector2(Necronomicon.TINTA)))


func _clique_na_tela(pos: Vector2) -> void:
	for apertado in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = apertado
		ev.position = pos
		ev.global_position = pos
		get_tree().root.push_input(ev, true)
		for i in 3:
			await get_tree().process_frame


# --- 7g. O Prólogo fora do roteiro ------------------------------------------------------------

## O Prólogo como o jogador o faz sem seguir o roteiro (sessão de tester 3): a
## pausa e o dossiê no cartão em tela preta; andar sentado (levanta e anda); sair
## para o menu no meio e continuar (o Prólogo recomeça inteiro); a pausa no meio
## da lembrança (o sonho sobe) — e maio chega do mesmo jeito.
func _prologo_fora_do_roteiro() -> void:
	GameState.reset()
	await SceneDirector.change_level(ESCRITORIO, &"", false)
	await _frames(2)
	var esc: Escritorio = root.find_child("Escritorio", true, false)
	_check(SceneDirector.hold_black and esc.player.seated, "Prólogo: o cartão em tela preta, ele sentado")
	await _abrir_e_fechar_telas()
	await _until(func() -> bool: return not SceneDirector.hold_black, 40.0)
	_check(not SceneDirector.hold_black and not get_tree().paused, "a pausa e o dossiê no cartão: o cartão acaba e a sala aparece")
	# Para trás: à frente da cadeira está a escrivaninha.
	var antes := esc.player.global_position
	Input.action_press(&"mover_tras")
	await _seconds(1.5)
	Input.action_release(&"mover_tras")
	_check(not esc.player.seated and esc.player.global_position.distance_to(antes) > 0.5, "andar sentado: ele levanta e anda (%.2f m)" % esc.player.global_position.distance_to(antes))
	# Sair no meio e continuar: o checkpoint é o começo do Prólogo.
	await root.quit_to_menu()
	await _frames(2)
	await root.continue_game()
	await _until(func() -> bool: return not SceneDirector.is_busy and SceneDirector.current_level == ESCRITORIO, 20.0)
	await _frames(2)
	esc = root.find_child("Escritorio", true, false)
	_check(esc.gabinete.visible and esc.player.seated and SceneDirector.hold_black, "continuar no meio: o Prólogo recomeça (o cartão, sentado)")
	await _until(func() -> bool: return not SceneDirector.hold_black, 40.0)
	esc.gabinete.get_node("Folha/Ler").interact(esc.player)
	await _frames(2)
	reader.close()
	await _frames(2)
	_check(esc.caixa.can_interact(esc.player), "lido o relato, a caixa abre")
	Events.examine_closed.emit(esc.caixa)
	# No meio da lembrança (o sonho subindo), a pausa e o dossiê.
	await _seconds(1.0)
	await _abrir_e_fechar_telas()
	await _until(func() -> bool: return GameState.has_flag(&"prologo_concluido") and not SceneDirector.hold_black \
		and is_zero_approx(GameState.get_number(&"sonho")), 60.0)
	_check(GameState.get_value(&"dia") == 1 and esc.miskatonic.visible and not SceneDirector.hold_black and is_zero_approx(GameState.get_number(&"sonho")),
		"a pausa na lembrança: maio chega, sem tela preta nem sonho presos")
	await _frames(2)
	_check(esc.player.input_enabled and not Events.is_modal_open, "no fim do Prólogo, o controle volta")


# --- 7h. Boston em todas as ordens ---------------------------------------------------------------

## A conversa com o rapaz da pensão (sessão de tester 3) em toda ordem possível
## das perguntas, com despedidas no meio (ir embora antes do homem de Keene,
## voltar a falar): em toda ordem a conversa acaba, nada fica preso, e a escada
## leva de volta só depois do homem de Keene.
func _boston_em_todas_as_ordens() -> void:
	# Cada ordem: a sequência de escolhas pelo texto ("despedida" = a despedida).
	var ordens := [
		["Apresentar-se", "Perguntar pelo homem de Keene", "Perguntar pela voz dele", "Perguntar se o reconheceria"],
		["Apresentar-se", "Perguntar pelo homem de Keene", "Perguntar se o reconheceria", "Perguntar pela voz dele"],
		["Apresentar-se", "despedida", "Perguntar pelo homem de Keene", "despedida", "Perguntar pela voz dele", "Perguntar se o reconheceria"],
		["Apresentar-se", "Perguntar pelo homem de Keene", "despedida"],
		["despedida", "Apresentar-se", "Perguntar pelo homem de Keene", "Perguntar se o reconheceria", "despedida"],
	]
	for ordem: Array in ordens:
		GameState.reset()
		GameState.set_flag(&"prologo_concluido")
		GameState.set_value(&"dia", 4)
		for f: StringName in [&"comecou_dia_4", &"ligou_agencia_arkham", &"ligou_boston", &"ligou_telegrama_noturno", &"ligou_relato_keene",
				&"narrou_cartao_sexta", &"leu_telegrama_pedra"]:
			GameState.set_flag(f)
		await SceneDirector.change_level("res://levels/boston/boston.tscn", &"", false)
		await _frames(2)
		var boston: Boston = root.find_child("Boston", true, false)
		boston.bater.interact(boston.player)
		await _until(func() -> bool: return GameState.has_flag(&"porta_aberta_boston"), 20.0)
		var rapaz: Interlocutor = boston.get_node("%Conversa")
		var nome := " → ".join(ordem)
		var ok := true
		for escolha: String in ordem:
			if not rapaz.em_conversa():
				if not rapaz.can_interact(boston.player):
					ok = false
					print("   %s: não dá para voltar a falar antes de \"%s\"" % [nome, escolha])
					break
				rapaz.interact(boston.player)
			await _until(func() -> bool: return OpcoesConversa.atual != null and OpcoesConversa.atual.is_inside_tree(), 30.0)
			var op := OpcoesConversa.atual
			if op == null:
				ok = false
				print("   %s: as opções não vieram para \"%s\"" % [nome, escolha])
				break
			var i := op._frases.size() - 1 if escolha == "despedida" else op._frases.find(escolha)
			if i < 0:
				ok = false
				print("   %s: \"%s\" não está entre %s" % [nome, escolha, op._frases])
				break
			if escolha == "despedida" and not GameState.has_flag(&"ligou_boston_homem"):
				_check(not boston.saida.can_interact(boston.player), "%s: antes do homem de Keene, a escada não leva embora" % nome)
			op.confirmar(i)
			await _frames(2)
			# A fala acaba (ou a despedida fecha a conversa).
			await _until(func() -> bool: return not rapaz.em_conversa() or (OpcoesConversa.atual != null and OpcoesConversa.atual.is_inside_tree()), 60.0)
		# O que restou: despede-se, se ainda estiver na conversa.
		if rapaz.em_conversa():
			await _until(func() -> bool: return OpcoesConversa.atual != null and OpcoesConversa.atual.is_inside_tree(), 30.0)
			if OpcoesConversa.atual:
				OpcoesConversa.atual.confirmar(OpcoesConversa.atual._frases.size() - 1)
			await _until(func() -> bool: return not rapaz.em_conversa(), 30.0)
		await _until(func() -> bool: return not Narrator.is_speaking(), 30.0)
		_check(ok and not rapaz.em_conversa() and boston.player.input_enabled and not Events.is_modal_open and is_zero_approx(GameState.get_number(&"sonho")),
			"Boston (%s): a conversa acaba sem nada preso" % nome)
		_check(boston.saida.can_interact(boston.player), "Boston (%s): depois do homem de Keene, a escada leva de volta" % nome)
	# A última ordem volta a Arkham pela escada a pé.
	var b: Boston = root.find_child("Boston", true, false)
	await _andar(b.player, [Vector3(0, 0, 2.6), b.descida.global_position], 20.0)
	await _until(func() -> bool: return SceneDirector.current_level == ESCRITORIO and not SceneDirector.is_busy, 30.0)
	_check(SceneDirector.current_level == ESCRITORIO and GameState.has_flag(&"anoiteceu_dia_4"), "descendo a escada a pé: de volta a Arkham, de noite")


# --- 8. O macaco ----------------------------------------------------------------------

## Um jogador ao acaso, do Dia 1 ao fim da demo (CAMINHOS=macaco, SEMENTE=n para
## repetir): a cada passo escolhe uma das interações disponíveis (as menos usadas
## primeiro), vai para perto dela, mira de verdade e aperta E; nas telas, escolhe
## qualquer abertura, às vezes amassa a carta, folheia, fecha; no meio das cenas,
## às vezes abre a pausa ou o dossiê, ou aperta Espaço para pular a fala. Acusa: um dia
## que não acaba (travou), o corpo fora do mapa, a mira que não alcança o alvo,
## erros no log.
func _macaco(comecar_na_fazenda := false) -> void:
	var semente := int(OS.get_environment("SEMENTE")) if OS.has_environment("SEMENTE") else int(Time.get_unix_time_from_system()) % 100000
	seed(semente)
	print("   semente %d%s" % [semente, ", tom %s" % OS.get_environment("TOM") if OS.has_environment("TOM") else ""])
	if comecar_na_fazenda:
		await _interludio(false)
	else:
		await _dia(1)
	var usos: Dictionary[String, int] = {}
	var dia := 1
	var desde := 0.0
	var mira_falhou := PackedStringArray()
	var fora_do_mapa := false
	var travou := ""
	var acoes := 0
	var parado := 0.0
	while not main_menu.visible:
		var t0 := Time.get_ticks_msec()
		await _macaco_passo(usos, mira_falhou)
		acoes += 1
		desde += (Time.get_ticks_msec() - t0) / 1000.0 * Engine.time_scale
		var fase := root.get(&"_level") as Node
		var player: Player = fase.find_child("Player", true, false) if fase else null
		var na_fazenda := fase is Fazenda
		if player and not na_fazenda and (player.global_position.y < -6.0 or absf(player.global_position.x) > 30.0 or absf(player.global_position.z) > 30.0):
			fora_do_mapa = true
			print("   fora do mapa em %s" % player.global_position)
			break
		# Sem controle e sem nenhuma cena conhecida por muito tempo: travou.
		var esc_m := root.find_child("Escritorio", true, false) as Escritorio
		# Na fazenda (sessão de tester 4: antes, sem escritório, tudo contava como cena).
		var faz_m := fase as Fazenda
		var em_cena_faz := faz_m != null and (faz_m.descendo or (faz_m.rotina and faz_m.rotina._ocupado)
			or (faz_m.preparacao and faz_m.preparacao._ocupado) or (faz_m.noite_telhado and (faz_m.noite_telhado._ocupado
			or faz_m.noite_telhado.etapa in [NoiteTelhado.Etapa.ESPERA, NoiteTelhado.Etapa.TELHADO, NoiteTelhado.Etapa.BALAS, NoiteTelhado.Etapa.FIM])))
		var em_algo := (esc_m == null and faz_m == null) or em_cena_faz or SceneDirector.hold_black or (esc_m != null and (esc_m._saindo or esc_m.selando or esc_m.postando or esc_m.em_lapso or esc_m._saltando \
			or esc_m.calha.movendo or int(GameState.get_value(&"sonhando", 0)) != 0)) or Events.is_modal_open or Narrator.is_speaking()
		if player and not player.input_enabled and not em_algo:
			parado += (Time.get_ticks_msec() - t0) / 1000.0 * Engine.time_scale
			if parado > 90.0:
				travou = "sem controle há %d s, sem cena: %s
      %s" % [parado, _estado_geral(), "
      ".join(_historico)]
				break
		else:
			parado = 0.0
		var agora := int(GameState.get_value(&"dia", 1))
		if agora != dia:
			print("   Dia %d acabou em %d s de jogo (%d ações)" % [dia, desde, acoes])
			dia = agora
			desde = 0.0
			usos.clear()
		elif desde > 1500.0:
			travou = "Dia %d sem acabar depois de %d s de jogo; %s
      %s" % [dia, desde, _estado_geral(), "
      ".join(_historico)]
			break
	_check(travou.is_empty(), "macaco (semente %d): todos os dias acabam %s" % [semente, travou])
	_check(not fora_do_mapa, "macaco: o corpo nunca sai do mapa")
	# Só informativo: o macaco mira de pé (o teste de fumaça confere o alcance de
	# pé e sentado, de toda a sala).
	if not mira_falhou.is_empty():
		print("   (de pé, a mira do macaco não pegou %d alvos, ex.: %s)" % [mira_falhou.size(), mira_falhou.slice(0, 5)])
	_check(main_menu.visible, "macaco: chegou ao fim da demo")


## O macaco só na fazenda (CAMINHOS=macaco_fazenda): do começo do Interlúdio ao
## fim da demo, ao acaso (sessão de tester 4).
func _macaco_fazenda() -> void:
	await _macaco(true)


func _estado_geral() -> String:
	var esc := root.find_child("Escritorio", true, false) as Escritorio
	var txt := "fase %s, modal %s, hold %s, busy %s" % [SceneDirector.current_level.get_file(), Events.is_modal_open, SceneDirector.hold_black, SceneDirector.is_busy]
	if esc:
		txt += ", " + _estado(esc) + " pode_ir %s diario %s sono %s sonhando %s" % [esc._pode_ir, GameState.get_value(&"diario"), GameState.get_value(&"sono"), GameState.get_value(&"sonhando")]
	return txt


## Um passo do macaco: resolve a tela aberta, ou espera a cena, ou faz algo.
func _macaco_passo(usos: Dictionary[String, int], mira_falhou: PackedStringArray) -> void:
	if SceneDirector.is_busy or SceneDirector.hold_black:
		await _seconds(0.3)
		return
	var viewer: Control = root.get_node("UI/ExamineViewer")
	if pause.visible:
		await _press(&"ui_cancel")
		return
	if dossie.visible:
		await _press(&"dossie")
		return
	if reader.visible:
		if randf() < 0.3:
			await _press(&"pagina_proxima")
		await _seconds(randf_range(0.1, 0.6))
		await _press(&"ui_cancel")
		return
	if writer.visible:
		if writer._selando:
			await _frames(2)
		elif writer._chosen == null:
			if randf() < 0.1:
				_anotar_acao("escrever: mais tarde")
				await _press(&"ui_cancel")  # mais tarde
			else:
				var opcoes: Array = writer._reply.options
				# TOM=-1/0/1: sempre a resposta desse tom (as que só têm uma, sem tom, vão assim).
				if OS.has_environment("TOM"):
					var tom := int(OS.get_environment("TOM"))
					var desse := opcoes.filter(func(o: ReplyOption) -> bool: return int(o.tom) == tom)
					if not desse.is_empty():
						opcoes = desse
				_anotar_acao("escrever: abertura")
				writer._choose(opcoes[randi() % opcoes.size()])
		elif randf() < 0.2:
			_anotar_acao("escrever: amassa")
			await _press(&"ui_cancel")  # amassa a folha
		else:
			_anotar_acao("escrever: sela")
			writer._finish_writing()
			await writer._seal()
		await _frames(2)
		return
	if viewer.visible:
		await _seconds(randf_range(0.2, 0.8))
		viewer.close()
		return
	if OpcoesConversa.atual and OpcoesConversa.atual.is_inside_tree():
		OpcoesConversa.atual.confirmar(randi() % OpcoesConversa.atual._frases.size())
		await _frames(2)
		return
	var esc := root.find_child("Escritorio", true, false) as Escritorio
	if esc and esc.diario.lendo:
		if randf() < 0.5:
			await _press(&"pagina_proxima")
			await _seconds(0.3)
		await _press(&"ui_cancel")
		return
	var fase := root.get(&"_level") as Node
	var player: Player = fase.find_child("Player", true, false) if fase else null
	if player == null:
		await _frames(2)
		return
	if not player.input_enabled:
		# Uma cena correndo: às vezes a pausa ou o dossiê no meio, ou pular a fala.
		var r := randf()
		if r < 0.03:
			_anotar_acao("na cena: Esc")
			await _press(&"ui_cancel")
		elif r < 0.05:
			_anotar_acao("na cena: Tab")
			await _press(&"dossie")
		await _seconds(0.25)
		return
	if randf() < 0.15 and Narrator.is_speaking():
		await _press(&"pular_fala")
	if esc and esc._fora() and player.global_position.y < -0.1:
		_anotar_acao("sobe a escada")
		await _subir_a_escada(esc)
		return
	if esc and esc._pode_ir and esc.calha.porta_aberta and randf() < 0.85:
		# Hora de ir: quase sempre desce a escada (às vezes ainda faz algo).
		_anotar_acao("desce a escada")
		await _andar(player, [Vector3(esc.calha.soleira.x, 0, 3.8), esc.escada.global_position], 25.0)
		await _seconds(1.0)
		return
	var boston := fase as Boston
	if boston and boston.saida.can_interact(player) and randf() < 0.5:
		# Feita a conversa, a escada leva embora (playtest 10: sem "Voltar a Arkham").
		_anotar_acao("desce a escada de Boston")
		await _andar(player, [Vector3(0, 0, 2.6), boston.descida.global_position], 20.0)
		await _seconds(1.0)
		return
	var alvos := _alvos(fase, player, esc)
	if alvos.is_empty():
		# Nada a fazer: anda um pouco (o sonho acorda sozinho, uma fala termina).
		player.rotate_y(randf_range(-PI, PI))
		Input.action_press(&"mover_frente")
		await _seconds(randf_range(0.2, 0.8))
		Input.action_release(&"mover_frente")
		await _seconds(0.5)
		return
	# As menos usadas primeiro, com um pouco de acaso.
	var peso := {}
	for a in alvos:
		peso[a] = usos.get(str(a.get_path()), 0) + randf() * 1.5
	alvos.sort_custom(func(a: Interactable, b: Interactable) -> bool: return peso[a] < peso[b])
	var alvo: Interactable = alvos[0]
	var caminho := str(alvo.get_path())
	usos[caminho] = usos.get(caminho, 0) + 1
	var mirou := await _ir_ate(player, alvo)
	# A fase pode ter trocado enquanto ele mirava (a ligação de Keene leva a Boston).
	if not is_instance_valid(alvo) or not is_instance_valid(fase) or not alvo.is_inside_tree():
		return
	if mirou:
		_anotar_acao("E em %s (\"%s\")" % [fase.get_path_to(alvo), alvo.prompt])
		await _press(&"interagir")
	else:
		var onde := "%s (dia %s)" % [fase.get_path_to(alvo), GameState.get_value(&"dia")]
		if onde not in mira_falhou:
			mira_falhou.append(onde)
		# Só se ainda vale (sumiu da mira enquanto ele ia até lá: o jogador não o usaria).
		if alvo.is_visible_in_tree() and alvo.can_interact(player):
			_anotar_acao("direto em %s (\"%s\")" % [fase.get_path_to(alvo), alvo.prompt])
			alvo.interact(player)
	await _seconds(randf_range(0.1, 1.0))


## As interações que o jogador pode usar agora, do lado da porta em que ele está.
func _alvos(fase: Node, player: Player, esc: Escritorio) -> Array[Interactable]:
	var lista: Array[Interactable] = []
	for a: Interactable in fase.find_children("*", "Interactable", true, false):
		# Fora da física (collision_layer 0), nunca fica na mira.
		if not a.is_visible_in_tree() or not a.can_interact(player) or a.get_child_count() == 0 or a.collision_layer == 0:
			continue
		if esc and not esc.calha.porta_aberta and esc._fora() != esc.calha.do_lado_de_fora(a.global_position):
			continue
		lista.append(a)
	return lista


## Põe o jogador num ponto de onde a mira alcança o alvo (como _inalcancaveis), de
## pé (ou sentado, para o que se mira de perto da mesa), e mira. Devolve se a mira
## pegou o alvo.
func _ir_ate(player: Player, alvo: Interactable) -> bool:
	var space := player.get_world_3d().direct_space_state
	var centro := (alvo.get_child(0) as Node3D).global_position
	var chao := player.global_position.y if absf(player.global_position.y - centro.y) < 3.0 else 0.0
	var na_fazenda := root.get(&"_level") is Fazenda
	var pontos: Array[Vector3] = []
	for h: float in [1.62]:
		for r: float in [0.6, 0.9, 1.2, 0.4]:
			for i in 16:
				var ang := TAU * i / 16.0
				pontos.append(Vector3(centro.x + cos(ang) * r, chao + h, centro.z + sin(ang) * r))
	pontos.shuffle()
	for origem in pontos:
		var pe := Vector3(origem.x, chao, origem.z)
		# Só onde há chão (sessão de tester 2: posto além da fresta da porta do
		# rapaz, em Boston, onde o jogador não chega a pé, caía no vazio).
		var chao_q := PhysicsRayQueryParameters3D.create(pe + Vector3.UP * 0.3, pe + Vector3.DOWN * 0.5, 1, [player.get_rid()])
		if na_fazenda or space.intersect_ray(chao_q).is_empty():
			# Na fazenda (sessão de tester 4: o assoalho da casa fica 0,6 m acima do
			# quintal, e o terreno continua por baixo dele), o chão logo abaixo do alvo.
			var baixo := PhysicsRayQueryParameters3D.create(Vector3(origem.x, centro.y + 0.2, origem.z), Vector3(origem.x, centro.y - 2.2, origem.z), 1, [player.get_rid()])
			var hit := space.intersect_ray(baixo)
			if hit.is_empty() or (hit.normal as Vector3).y < 0.7:
				continue
			pe.y = (hit.position as Vector3).y
			origem.y = pe.y + 1.62
		if origem.distance_to(centro) > 1.9 or not player.livre(pe):
			continue
		var q := PhysicsRayQueryParameters3D.create(origem, centro, 3, [player.get_rid()])
		q.collide_with_areas = true
		q.hit_from_inside = true
		if space.intersect_ray(q).get("collider") != alvo:
			continue
		player.stand()
		player.global_position = pe
		player.head.position.y = player.eye_height
		await _mirar(player, centro)
		if not is_instance_valid(player) or not is_instance_valid(alvo):
			return false
		if player._target == alvo:
			return true
	return false
