extends Area2D
class_name Projectile

const SpriteUtil := preload("res://scripts/sprite_util.gd")

## Projetil reutilizavel para jogador e chefoes. A camada-alvo
## (collision_mask) e definida em runtime pelo metodo setup(), o que
## permite que o mesmo componente sirva tanto para atacar inimigos
## quanto para atacar o jogador.

@export var speed: float = 420.0
@export var lifetime: float = 2.0
@export var damage: float = 8.0

var direction: float = 1.0
var life_timer: float = 0.0
var impacted: bool = false

@onready var body: Polygon2D = $Body
@onready var glow: Polygon2D = $Glow

func _ready() -> void:
	monitoring = true
	monitorable = false
	area_entered.connect(_on_area_entered)
	life_timer = lifetime

func setup(dir: float, dmg: float, target_layer_bit: int) -> void:
	direction = sign(dir) if dir != 0.0 else 1.0
	damage = dmg
	collision_mask = target_layer_bit
	scale.x = direction

func _process(delta: float) -> void:
	z_index = int(position.y) + 1001
	if impacted:
		return
	position.x += direction * speed * delta
	life_timer -= delta
	if life_timer <= 0.0:
		queue_free()

func _on_area_entered(area: Area2D) -> void:
	if impacted:
		return
	var hurtbox := area as Hurtbox
	if hurtbox:
		hurtbox.receive_hit(damage, direction * 120.0)
		_impact()

func _impact() -> void:
	impacted = true
	set_deferred("monitoring", false)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2(1.8 * direction, 1.8), 0.12)
	tw.parallel().tween_property(self, "modulate:a", 0.0, 0.12)
	tw.tween_callback(queue_free)

## Troca o desenho de poligonos por uma tira de sprite girando (ex.: engrenagem).
## `hit_radius` > 0 troca o raio de colisao; `trail` adiciona um rastro luminoso atras do projetil.
func use_sprite(path: String, frame_size: int, frame_count: int, sprite_scale: float = 1.0, hit_radius: float = 0.0, trail: bool = false) -> void:
	var tex: Texture2D = SpriteUtil.load_texture(path)
	if tex == null:
		return
	var frames := SpriteFrames.new()
	if frames.has_animation(&"default"):
		frames.rename_animation(&"default", &"spin")
	else:
		frames.add_animation(&"spin")
	frames.set_animation_speed(&"spin", 18.0)
	frames.set_animation_loop(&"spin", true)
	for i in frame_count:
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = Rect2(i * frame_size, 0, frame_size, frame_size)
		frames.add_frame(&"spin", atlas)
	var spr := AnimatedSprite2D.new()
	spr.sprite_frames = frames
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	spr.scale = Vector2.ONE * sprite_scale
	add_child(spr)
	spr.play(&"spin")
	if hit_radius > 0.0:
		var cshape := get_node_or_null("CollisionShape2D") as CollisionShape2D
		if cshape and cshape.shape is CircleShape2D:
			var circle := (cshape.shape as CircleShape2D).duplicate() as CircleShape2D
			circle.radius = hit_radius
			cshape.shape = circle
	if trail:
		# Rastro: triangulo afilado atras do projetil (o no inteiro espelha com `direction`).
		var reach: float = frame_size * sprite_scale
		var streak := Polygon2D.new()
		streak.polygon = PackedVector2Array([Vector2(-reach * 0.25, -reach * 0.16), Vector2(-reach * 0.25, reach * 0.16), Vector2(-reach * 1.9, 0)])
		streak.color = Color(0.85, 0.93, 1.0, 0.32)
		add_child(streak)
		move_child(streak, 0)
	if body:
		body.visible = false
	if glow:
		glow.visible = false
