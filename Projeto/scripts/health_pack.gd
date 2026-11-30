extends Area2D
class_name HealthPack

const SpriteUtil := preload("res://scripts/sprite_util.gd")

## Item de recuperacao de vida. Fica flutuando levemente no chao e
## cura o jogador ao ser tocado, sem nunca ultrapassar a vida maxima
## (a logica de limite fica dentro do componente Health).

@export var heal_amount: float = 20.0

## Sprite opcional no lugar da cruz verde (ex.: queijo do Skinner).
## Definidos por quem cria o item (Enemy), antes de ele entrar na arvore.
var custom_sprite_path: String = ""
var custom_sprite_scale: float = 1.0

@onready var visual: Node2D = $Visual
@onready var cross_a: Polygon2D = $Visual/CrossA
@onready var cross_b: Polygon2D = $Visual/CrossB

var bob_time: float = 0.0

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	monitoring = true
	monitorable = false
	_apply_custom_sprite()

func _apply_custom_sprite() -> void:
	if custom_sprite_path == "":
		return
	var tex: Texture2D = SpriteUtil.load_texture(custom_sprite_path)
	# Esconde o desenho padrao (base verde + cruz) e coloca o sprite no mesmo no que flutua.
	for child_name in ["Base", "CrossA", "CrossB"]:
		var poly := visual.get_node_or_null(child_name) as CanvasItem
		if poly:
			poly.visible = false
	if tex == null:
		# Sem a imagem (ainda nao importada?), desenha o queijo por codigo.
		_add_cheese_polygons()
		return
	var spr := Sprite2D.new()
	spr.texture = tex
	spr.centered = true
	spr.scale = Vector2.ONE * custom_sprite_scale
	visual.add_child(spr)

func _add_cheese_polygons() -> void:
	var root := Node2D.new()
	root.scale = Vector2.ONE * custom_sprite_scale
	visual.add_child(root)
	var o := Vector2(-20, -16)   # centraliza o desenho de 40x32
	var parts := [
		[[Vector2(2, 28), Vector2(30, 28), Vector2(30, 11)], Color(0.98, 0.78, 0.16)],          # frente
		[[Vector2(2, 28), Vector2(30, 11), Vector2(38, 4), Vector2(10, 21)], Color(1.0, 0.9, 0.47)],  # topo
		[[Vector2(30, 28), Vector2(30, 11), Vector2(38, 4), Vector2(38, 21)], Color(0.87, 0.59, 0.08)], # lado
	]
	for part in parts:
		var poly := Polygon2D.new()
		var pts := PackedVector2Array()
		for pt in part[0]:
			pts.append(pt + o)
		poly.polygon = pts
		poly.color = part[1]
		root.add_child(poly)
	for hole in [[Vector2(21, 23), 2.3], [Vector2(14.5, 25.6), 1.5], [Vector2(26, 19), 1.4]]:
		var h := Polygon2D.new()
		var hp := PackedVector2Array()
		for i in 12:
			var a: float = TAU * float(i) / 12.0
			hp.append(hole[0] + o + Vector2(cos(a), sin(a)) * float(hole[1]))
		h.polygon = hp
		h.color = Color(0.68, 0.4, 0.05)
		root.add_child(h)

func _process(delta: float) -> void:
	bob_time += delta
	visual.position.y = -10.0 + sin(bob_time * 4.0) * 4.0
	# +1000: mantem sempre positivo, acima do cenario (z 0), mesmo com Y negativo
	z_index = int(position.y) + 1000

func _on_body_entered(body: Node) -> void:
	if not body.is_in_group("player"):
		return
	var health_node := body.get_node_or_null("Health") as Health
	if health_node:
		health_node.heal(heal_amount)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2(1.6, 1.6), 0.15)
	tw.parallel().tween_property(self, "modulate:a", 0.0, 0.15)
	tw.tween_callback(queue_free)
