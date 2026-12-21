class_name EtapaInterludio
extends Node
## Uma etapa do resto do Interlúdio (docs/PLANO_FAZENDA.md, "O resto do
## Interlúdio": a manhã do sangue, "falaram comigo", a terça, a coisa morta, a
## carta verdadeira, o mensageiro). A `Fazenda` as roda em `ordem` depois do
## domingo (a rotina, a preparação, a noite do telhado): guarda a etapa no
## `GameState` (`interludio_etapa`), salva o checkpoint e chama `comecar`; a etapa
## emite `terminou` quando acaba.
##
## Ao continuar de um save numa etapa mais adiante, a fazenda chama `restaurar` de
## cada etapa anterior: o que ficou dela no mundo, de uma vez (as vidraças postas,
## os cães enterrados...). `pular` (o F2 de teste) faz o mesmo e acaba a etapa.
## Quem estende sobrescreve `_jogar` (a etapa em si, com `await`) e `restaurar`, e
## confere `feita` depois de cada espera (pulada no meio, ela para ali).

signal terminou

## A posição na sequência (1 = segunda de manhã).
@export var ordem := 1
## Onde Akeley começa ao continuar de um save nesta etapa, e para onde olha.
@export var inicio := Vector3.ZERO
@export var olhar := Vector3.FORWARD

var feita := false
var fazenda: Fazenda


## A fazenda chama: a etapa corre até acabar (ou ser pulada).
func comecar(f: Fazenda) -> void:
	fazenda = f
	await _jogar()
	if is_inside_tree():
		_fim()


## A etapa em si (subclasses).
func _jogar() -> void:
	pass


## O que fica depois desta etapa, de uma vez (continuar mais adiante, ou pular).
func restaurar(f: Fazenda) -> void:
	fazenda = f


## O F2 de teste: dá a etapa por feita.
func pular() -> void:
	if feita:
		return
	restaurar(fazenda)
	var p := fazenda.player if fazenda else null
	if p and not p.conduzido:
		p.input_enabled = true
	_fim()


## O que a luz-guia pode apontar agora (LuzGuia).
func guias() -> Array[Interactable]:
	return []


func _fim() -> void:
	if feita:
		return
	feita = true
	terminou.emit()
