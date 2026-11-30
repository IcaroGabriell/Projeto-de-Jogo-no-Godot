extends CharacterBody2D
class_name Player

## Controlador do jogador.
## Movimento em X (esquerda/direita) e Y (profundidade, simulando o
## eixo "para dentro da tela"). A ordenacao visual (quem desenha na
## frente de quem) e feita via z_index baseado na posicao Y atual,
## entao quanto mais "para baixo/perto da camera" o personagem estiver,
## mais na frente ele e desenhado.

signal health_updated(current: float, max_health: float)
signal died

@export var character_data: CharacterData

# Limites do corredor de profundidade (eixo Y). Configurados pela LevelManager.
var depth_min: float = -1000.0
var depth_max: float = 1000.0

@onready var health: Health = $Health
@onready var hurtbox: Hurtbox = $Hurtbox
@onready var hitbox: Hitbox = $Visuals/AttackPivot/Hitbox
@onready var visuals: Node2D = $Visuals
@onready var body_polygon: Polygon2D = $Visuals/Body
@onready var head_polygon: Polygon2D = $Visuals/Head
@onready var weapon_polygon: Polygon2D = $Visuals/AttackPivot/WeaponFlash
@onready var shadow: Polygon2D = $Shadow
@onready var sprite: AnimatedSprite2D = $Visuals/Sprite
@onready var name_label: Label = $NameLabel
@onready var attack_pivot: Node2D = $Visuals/AttackPivot
@onready var camera: Camera2D = $Camera2D

const PROJECTILE_SCENE := preload("res://scenes/projectile.tscn")
const PunchFx := preload("res://scripts/punch_fx.gd")
const SpriteUtil := preload("res://scripts/sprite_util.gd")
const ENEMY_HURTBOX_LAYER_BIT := 16 # camada 5 (EnemyHurtbox)

enum State { IDLE, WALK, JUMP, ATTACK, HURT, DEAD }
var state: State = State.IDLE

var facing: float = 1.0

var attack_cooldown_timer: float = 0.0
var attack_cooldown: float = 0.45
var attack_duration: float = 0.28
var attack_timer: float = 0.0

var ranged_cooldown_timer: float = 0.0
var ranged_cooldown: float = 0.6

var ranged_anim_timer: float = 0.0

var hurt_timer: float = 0.0
var hurt_duration: float = 0.3

var vertical_velocity: float = 0.0
var jump_height: float = 0.0
var gravity: float = 1500.0
var jump_force: float = 480.0
var is_jumping: bool = false

# Verdadeiro quando o heroi usa sprites animados (ex.: Pantera Negra) em vez dos poligonos.
var uses_sprite: bool = false

# Efeitos do soco (tween do avanco do corpo e tremor de camera).
var _lunge_tween: Tween
var _shake_tween: Tween

# Corrida: anda ha `sprint_after` segundos seguidos -> mais rapido + sprite de vento/poeira.
var run_timer: float = 0.0
var sprinting: bool = false
var sprint_fx: AnimatedSprite2D
var _sprint_tween: Tween

# Comemoracao de vitoria (chefao derrotado).
var celebrating: bool = false

# Posicao base da etiqueta de nome (ela sobe junto com pulos).
var _label_top: float = 0.0
var _label_bottom: float = 0.0

func _content_height() -> float:
	if character_data == null:
		return 62.0
	return character_data.sprite_height if character_data.sprite_height > 0.0 else 136.0 * character_data.sprite_scale

func _sync_name_label() -> void:
	# visuals.position.y = -altura do pulo (ou do pulinho da comemoracao)
	name_label.offset_top = _label_top + visuals.position.y
	name_label.offset_bottom = _label_bottom + visuals.position.y

func _ready() -> void:
	add_to_group("player")
	if character_data:
		apply_character_data()
	_setup_sprite()
	_label_top = name_label.offset_top
	_label_bottom = name_label.offset_bottom
	# Passa a colidir com os corpos dos inimigos (camada 3), para nao ficar "dentro" deles.
	collision_mask |= 4
	health.died.connect(_on_died)
	health.health_changed.connect(func(c, m): health_updated.emit(c, m))
	hurtbox.hit_received.connect(_on_hit_received)
	hitbox.hit_landed.connect(_on_melee_hit_landed)
	weapon_polygon.visible = false

func apply_character_data() -> void:
	health.setup(character_data.max_health)
	body_polygon.color = character_data.body_color
	head_polygon.color = character_data.head_color
	weapon_polygon.color = character_data.accent_color
	name_label.text = character_data.character_name

func _setup_sprite() -> void:
	uses_sprite = false
	sprite.visible = false
	if character_data == null or not character_data.has_sprites():
		return
	var frames: SpriteFrames = character_data.build_sprite_frames()
	if frames == null:
		return
	sprite.sprite_frames = frames
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sprite.centered = true
	sprite.offset = character_data.sprite_offset
	sprite.scale = Vector2.ONE * character_data.sprite_scale
	sprite.visible = true
	body_polygon.visible = false
	head_polygon.visible = false
	uses_sprite = true
	# Quando o sprite e ampliado (combat_scale > 1), hitbox/hurtbox/sombra/nome acompanham.
	var cs: float = character_data.combat_scale
	# Hurtbox mais alta para acompanhar o tamanho do sprite.
	var hurt_shape := hurtbox.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if hurt_shape and hurt_shape.shape is RectangleShape2D:
		var rect := (hurt_shape.shape as RectangleShape2D).duplicate() as RectangleShape2D
		rect.size = Vector2(30, 62) * cs
		hurt_shape.shape = rect
		hurt_shape.position = Vector2(0, -31) * cs
	# Alcance do golpe corpo a corpo (hitbox fica dentro do AttackPivot).
	attack_pivot.scale = Vector2.ONE * cs
	# Sombra um pouco maior, combinando com a base larga do personagem.
	var wide := PackedVector2Array()
	for pt in shadow.polygon:
		wide.append(Vector2(pt.x * 1.4 * cs, pt.y * 1.2 * cs))
	shadow.polygon = wide
	# Corpo (colisao com inimigos) acompanha o tamanho, sem ficar muito "grosso" em profundidade.
	var body_shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if body_shape and body_shape.shape is RectangleShape2D:
		var brect := (body_shape.shape as RectangleShape2D).duplicate() as RectangleShape2D
		brect.size = Vector2(22.0 * cs, 16.0 * cs * 0.8)
		body_shape.shape = brect
		body_shape.position = Vector2(0, -7.0 * cs * 0.8)
	# Etiqueta com o nome acima da cabeca.
	if not is_equal_approx(cs, 1.0):
		name_label.offset_left = -90.0
		name_label.offset_right = 90.0
		name_label.offset_bottom = -_content_height() - 15.0
		name_label.offset_top = name_label.offset_bottom - 20.0
	_label_top = name_label.offset_top
	_label_bottom = name_label.offset_bottom
	if frames.has_animation("idle"):
		sprite.play("idle")
	_setup_sprint_fx()

func _setup_sprint_fx() -> void:
	if character_data.sprint_after <= 0.0 or character_data.sprint_fx_path == "":
		return
	var tex: Texture2D = SpriteUtil.load_texture(character_data.sprint_fx_path)
	if tex == null:
		return
	var fs: Vector2i = character_data.sprint_fx_frame_size
	var fx_frames := SpriteFrames.new()
	if fx_frames.has_animation(&"default"):
		fx_frames.rename_animation(&"default", &"run")
	else:
		fx_frames.add_animation(&"run")
	fx_frames.set_animation_speed(&"run", 14.0)
	fx_frames.set_animation_loop(&"run", true)
	for i in character_data.sprint_fx_frames:
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = Rect2(i * fs.x, 0, fs.x, fs.y)
		fx_frames.add_frame(&"run", atlas)
	sprint_fx = AnimatedSprite2D.new()
	sprint_fx.sprite_frames = fx_frames
	sprint_fx.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sprint_fx.centered = true
	sprint_fx.scale = Vector2.ONE * character_data.combat_scale * 0.8
	sprint_fx.position = character_data.sprint_fx_offset
	sprint_fx.modulate.a = 0.0
	sprint_fx.visible = false
	# Fica atras do heroi: Visuals espelha com o lado do olhar, entao X negativo = costas.
	visuals.add_child(sprint_fx)
	visuals.move_child(sprint_fx, 0)

func _set_sprinting(on: bool) -> void:
	if on == sprinting:
		return
	sprinting = on
	if uses_sprite:
		sprite.speed_scale = 1.3 if on else 1.0
	if sprint_fx == null:
		return
	if _sprint_tween and _sprint_tween.is_valid():
		_sprint_tween.kill()
	_sprint_tween = create_tween()
	if on:
		sprint_fx.visible = true
		sprint_fx.play(&"run")
		_sprint_tween.tween_property(sprint_fx, "modulate:a", 0.75, 0.25)
	else:
		_sprint_tween.tween_property(sprint_fx, "modulate:a", 0.0, 0.15)
		_sprint_tween.tween_callback(func():
			sprint_fx.visible = false
			sprint_fx.stop())

func _physics_process(delta: float) -> void:
	if celebrating:
		velocity = Vector2.ZERO
		_update_visual_order()
		_sync_name_label()
		return
	if state == State.DEAD:
		return
	_tick_timers(delta)
	if state != State.HURT:
		_handle_input(delta)
	else:
		velocity = Vector2.ZERO
	_apply_jump(delta)
	move_and_slide()
	_clamp_depth()
	_update_visual_order()
	_sync_name_label()
	_update_animation(delta)

func _tick_timers(delta: float) -> void:
	if attack_cooldown_timer > 0.0:
		attack_cooldown_timer -= delta
	if ranged_cooldown_timer > 0.0:
		ranged_cooldown_timer -= delta
	if ranged_anim_timer > 0.0:
		ranged_anim_timer -= delta
	if state == State.ATTACK:
		attack_timer -= delta
		if attack_timer <= 0.0:
			hitbox.deactivate()
			weapon_polygon.visible = false
			state = State.IDLE
	if state == State.HURT:
		hurt_timer -= delta
		if hurt_timer <= 0.0:
			state = State.IDLE

func _handle_input(delta: float) -> void:
	var input_dir := Vector2.ZERO
	input_dir.x = Input.get_axis("move_left", "move_right")
	input_dir.y = Input.get_axis("move_up", "move_down")

	var speed: float = character_data.move_speed if character_data else 220.0
	if character_data and character_data.sprint_after > 0.0:
		if input_dir != Vector2.ZERO:
			run_timer += delta
		else:
			run_timer = 0.0
		_set_sprinting(run_timer >= character_data.sprint_after)
		if sprinting:
			speed *= character_data.sprint_speed_mult
	if input_dir != Vector2.ZERO:
		velocity = input_dir.normalized() * speed
	else:
		velocity = Vector2.ZERO

	if input_dir.x != 0.0:
		facing = sign(input_dir.x)
		var s: float = abs(visuals.scale.x)
		visuals.scale.x = facing * s

	if state == State.ATTACK:
		velocity *= 0.2 # levemente reduz movimento durante ataque

	if Input.is_action_just_pressed("jump") and not is_jumping:
		is_jumping = true
		vertical_velocity = jump_force
		state = State.JUMP

	if Input.is_action_just_pressed("attack_melee") and attack_cooldown_timer <= 0.0 and state != State.ATTACK:
		_start_attack()

	if Input.is_action_just_pressed("attack_ranged") and ranged_cooldown_timer <= 0.0:
		_fire_projectile()

	if state != State.ATTACK and state != State.JUMP:
		if input_dir != Vector2.ZERO:
			state = State.WALK
		else:
			state = State.IDLE

func _apply_jump(delta: float) -> void:
	if is_jumping:
		jump_height += vertical_velocity * delta
		vertical_velocity -= gravity * delta
		if jump_height <= 0.0:
			jump_height = 0.0
			is_jumping = false
			vertical_velocity = 0.0
			if state == State.JUMP:
				state = State.IDLE
	visuals.position.y = -jump_height
	shadow.scale = Vector2.ONE * clamp(1.0 - jump_height / 260.0, 0.45, 1.0)
	shadow.modulate.a = clamp(1.0 - jump_height / 260.0, 0.25, 0.55)

func _clamp_depth() -> void:
	position.y = clamp(position.y, depth_min, depth_max)

func _update_visual_order() -> void:
	z_index = int(position.y) + 1000 # sempre acima do cenario (z 0), mesmo com Y negativo

func _start_attack() -> void:
	state = State.ATTACK
	attack_timer = attack_duration
	attack_cooldown_timer = attack_cooldown
	var dmg: float = character_data.melee_damage if character_data else 12.0
	hitbox.activate(dmg)
	# O no Visuals ja espelha para o lado do olhar (scale.x = facing), entao a
	# hitbox fica sempre com X positivo no espaco local; assim ela acompanha o
	# desenho tanto olhando para a direita quanto para a esquerda.
	hitbox.position.x = abs(hitbox.position.x)
	weapon_polygon.visible = not uses_sprite
	weapon_polygon.position.x = abs(weapon_polygon.position.x) * facing
	_play_sprite_once(_anim_or("kick", "punch"))
	if uses_sprite and character_data and character_data.punch_fx:
		_punch_flourish()

## Soco com efeito: avanco/estica do corpo + rastro, onda de choque e faiscas no punho.
func _punch_flourish() -> void:
	var base_scale: Vector2 = Vector2.ONE * character_data.sprite_scale
	if _lunge_tween and _lunge_tween.is_valid():
		_lunge_tween.kill()
	sprite.position.x = 0.0
	sprite.scale = base_scale
	_lunge_tween = create_tween()
	# antecipacao curta (recua), explosao para frente (estica) e retorno suave
	_lunge_tween.tween_property(sprite, "position:x", -1.0, 0.04)
	_lunge_tween.parallel().tween_property(sprite, "scale", base_scale * Vector2(0.99, 1.01), 0.04)
	_lunge_tween.tween_property(sprite, "position:x", 2.0, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_lunge_tween.parallel().tween_property(sprite, "scale", base_scale * Vector2(1.02, 0.99), 0.06)
	_lunge_tween.tween_property(sprite, "position:x", 0.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_lunge_tween.parallel().tween_property(sprite, "scale", base_scale, 0.16)
	# efeito no punho, sincronizado com o braco esticando
	await get_tree().create_timer(0.04).timeout
	if state == State.DEAD or not is_inside_tree():
		return
	var fx := PunchFx.new()
	fx.setup(PunchFx.Mode.SWING, character_data.combat_scale)
	visuals.add_child(fx)
	fx.position = character_data.punch_fx_offset

## Faiscas e tremor de camera quando o golpe acerta um inimigo.
func _on_melee_hit_landed(target_hurtbox: Hurtbox) -> void:
	if character_data == null or not character_data.punch_fx or get_parent() == null:
		return
	var hit_pos: Vector2 = hitbox.global_position
	var target_shape := target_hurtbox.get_node_or_null("CollisionShape2D") as Node2D
	if target_shape:
		hit_pos = hit_pos.lerp(target_shape.global_position, 0.6)
	var fx := PunchFx.new()
	fx.setup(PunchFx.Mode.IMPACT, character_data.combat_scale)
	get_parent().add_child(fx)
	fx.global_position = hit_pos
	fx.z_index = 3000
	_shake_camera(0.5, 0.06)

func _shake_camera(amount: float, duration: float) -> void:
	if camera == null:
		return
	if _shake_tween and _shake_tween.is_valid():
		_shake_tween.kill()
	_shake_tween = create_tween()
	var steps := 4
	for i in steps:
		var falloff: float = 1.0 - float(i) / float(steps)
		var off := Vector2(randf_range(-amount, amount), randf_range(-amount, amount)) * falloff
		_shake_tween.tween_property(camera, "offset", off, duration / float(steps))
	_shake_tween.tween_property(camera, "offset", Vector2.ZERO, 0.03)

func _fire_projectile() -> void:
	if not get_parent():
		return
	ranged_cooldown_timer = ranged_cooldown
	if uses_sprite and state != State.ATTACK:
		ranged_anim_timer = 0.3
		_play_sprite_once(_anim_or("throw", "punch"))
	var fire_facing: float = facing
	var origin: Vector2 = character_data.projectile_origin if character_data else Vector2(20.0, -26.0)
	if character_data and origin == Vector2(20.0, -26.0):
		origin *= character_data.combat_scale   # padrao acompanha o tamanho do sprite
	var delay: float = character_data.projectile_spawn_delay if character_data else 0.0
	# Espera o braco esticar antes de a shuriken sair da mao.
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
		if state == State.DEAD or not is_inside_tree() or get_parent() == null:
			return
	var proj = PROJECTILE_SCENE.instantiate()
	get_parent().add_child(proj)
	proj.global_position = global_position + Vector2(origin.x * fire_facing, origin.y - jump_height)
	var dmg: float = character_data.projectile_damage if character_data else 8.0
	proj.setup(fire_facing, dmg, ENEMY_HURTBOX_LAYER_BIT)
	if character_data and character_data.projectile_sprite_path != "":
		proj.use_sprite(character_data.projectile_sprite_path, character_data.projectile_sprite_size, character_data.projectile_sprite_frames, character_data.projectile_sprite_scale, character_data.projectile_hit_radius, character_data.projectile_trail)
	if uses_sprite and character_data and character_data.punch_fx and delay > 0.0:
		var glint := PunchFx.new()
		glint.setup(PunchFx.Mode.GLINT, character_data.combat_scale)
		visuals.add_child(glint)
		glint.position = Vector2(origin.x, origin.y)

func _on_hit_received(_amount: float, _knockback_x: float) -> void:
	if state == State.DEAD:
		return
	state = State.HURT
	hurt_timer = hurt_duration
	run_timer = 0.0
	_set_sprinting(false)
	modulate = Color(1.0, 0.45, 0.45)
	var tw := create_tween()
	tw.tween_property(self, "modulate", Color(1, 1, 1), hurt_duration)

## Comemoracao ao vencer o chefao: dois pulinhos com a pose de salto e brilhos discretos.
func celebrate() -> void:
	if celebrating or state == State.DEAD:
		return
	celebrating = true
	_set_sprinting(false)
	hitbox.deactivate()
	state = State.IDLE
	velocity = Vector2.ZERO
	hurtbox.set_deferred("monitorable", false)
	if _lunge_tween and _lunge_tween.is_valid():
		_lunge_tween.kill()
	if uses_sprite:
		sprite.position.x = 0.0
		sprite.scale = Vector2.ONE * character_data.sprite_scale
		if sprite.sprite_frames.has_animation("victory"):
			sprite.play("victory")
		elif sprite.sprite_frames.has_animation("idle"):
			sprite.play("idle")
	var hop := 30.0 * maxf(character_data.combat_scale if character_data else 1.0, 1.0)
	var tw := create_tween()
	tw.tween_interval(0.25)
	for i in 2:
		tw.tween_callback(_celebrate_up)
		tw.tween_property(visuals, "position:y", -hop, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(visuals, "position:y", 0.0, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(_celebrate_down)
		tw.tween_interval(0.12)

func _celebrate_up() -> void:
	if uses_sprite and sprite.sprite_frames.has_animation("jump"):
		sprite.play("jump")
	if get_parent() == null or character_data == null or not character_data.punch_fx:
		return
	for side in [-1.0, 1.0]:
		var fx := PunchFx.new()
		fx.setup(PunchFx.Mode.GLINT, character_data.combat_scale * 1.2)
		visuals.add_child(fx)
		fx.position = Vector2(26.0 * side, -_content_height() * 0.85)

func _celebrate_down() -> void:
	if uses_sprite and sprite.sprite_frames.has_animation("idle"):
		sprite.play("idle")

func _on_died() -> void:
	state = State.DEAD
	velocity = Vector2.ZERO
	if uses_sprite and sprite.sprite_frames.has_animation("hurt"):
		sprite.play("hurt")
	var tw := create_tween()
	tw.tween_property(visuals, "modulate:a", 0.0, 0.6)
	tw.parallel().tween_property(visuals, "rotation", deg_to_rad(80.0) * facing, 0.6)
	died.emit()

## Usa a animacao preferida se o heroi tiver (ex.: Skinner: kick/throw); senao, o fallback (punch).
func _anim_or(preferred: String, fallback: String) -> String:
	if uses_sprite and sprite.sprite_frames.has_animation(preferred):
		return preferred
	return fallback

func _play_sprite_once(anim: String) -> void:
	if not uses_sprite or not sprite.sprite_frames.has_animation(anim):
		return
	sprite.stop()
	sprite.animation = anim
	sprite.frame = 0
	sprite.play(anim)

func _update_sprite_animation() -> void:
	if not uses_sprite:
		return
	var wanted := "idle"
	match state:
		State.WALK:
			wanted = "walk"
		State.ATTACK:
			wanted = _anim_or("kick", "punch")
		State.JUMP:
			wanted = "jump"
		State.HURT, State.DEAD:
			wanted = "hurt"
	if ranged_anim_timer > 0.0 and (state == State.IDLE or state == State.WALK):
		wanted = _anim_or("throw", "punch")
	if sprite.sprite_frames.has_animation(wanted) and sprite.animation != wanted:
		sprite.play(wanted)

func _update_animation(delta: float) -> void:
	if uses_sprite:
		_update_sprite_animation()
		return
	match state:
		State.WALK:
			body_polygon.scale.y = 1.0 + sin(Time.get_ticks_msec() * 0.018) * 0.05
		State.ATTACK:
			body_polygon.scale.x = lerp(body_polygon.scale.x, 1.18, 20.0 * delta)
		_:
			body_polygon.scale.y = lerp(body_polygon.scale.y, 1.0, 8.0 * delta)
	if state != State.ATTACK:
		body_polygon.scale.x = lerp(body_polygon.scale.x, 1.0, 8.0 * delta)
