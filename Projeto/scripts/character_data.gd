extends Resource
class_name CharacterData

## Recurso de dados de um personagem jogavel.
## Permite adicionar novos herois sem alterar codigo, apenas criando
## um novo arquivo .tres baseado neste script.

@export_category("Identidade")
@export var character_name: String = "Heroi"
@export var description: String = ""
@export var body_color: Color = Color(0.85, 0.2, 0.2)
@export var head_color: Color = Color(0.9, 0.75, 0.55)
@export var accent_color: Color = Color(1, 1, 1)

@export_category("Sprites animados (opcional)")
## Se `sprite_animations` estiver vazio, o heroi continua sendo desenhado
## com os poligonos coloridos (body_color / head_color).
## Cada animacao e uma tira horizontal de quadros do mesmo tamanho:
## { "idle": {"path": "res://...png", "frames": 4, "fps": 6.0, "loop": true}, ... }
@export var portrait_path: String = ""
@export var sprite_frame_size: Vector2i = Vector2i(168, 168)
@export var sprite_scale: float = 0.45
## Altura (px na tela) do conteudo do sprite. Usada p/ nome acima da cabeca e brilhos. 0 = 136 * sprite_scale.
@export var sprite_height: float = 0.0
@export var sprite_offset: Vector2 = Vector2(12, -69)
@export var sprite_animations: Dictionary = {}
## Projetil com sprite (opcional): tira horizontal de quadros (ex.: engrenagem do Puxa-Frango).
@export var projectile_sprite_path: String = ""
@export var projectile_sprite_frames: int = 1
@export var projectile_sprite_size: int = 32
@export var projectile_sprite_scale: float = 1.0
## Ajustes extras do projetil (opcionais; padrao = comportamento antigo).
@export var projectile_origin: Vector2 = Vector2(20, -26)   ## de onde sai o projetil (lado de frente, a partir dos pes)
@export var projectile_spawn_delay: float = 0.0              ## atraso (s) para sincronizar com o braco esticando
@export var projectile_hit_radius: float = 0.0               ## 0 = raio padrao da cena
@export var projectile_trail: bool = false                   ## rastro luminoso atras do projetil

@export_category("Tamanho e efeitos de combate (opcional)")
## Multiplicador de hitbox/hurtbox/sombra/etiqueta de nome quando o sprite do heroi e ampliado.
@export var combat_scale: float = 1.0
## Efeito visual no soco (rastro, onda de choque, faiscas) e no impacto.
@export var punch_fx: bool = false
@export var punch_fx_offset: Vector2 = Vector2(48, -62)      ## posicao do punho, a partir dos pes (lado de frente)

@export_category("Corrida e vitoria (opcional)")
## Depois de andar `sprint_after` segundos seguidos, a velocidade e multiplicada por `sprint_speed_mult`
## e um sprite de efeito (vento/poeira) aparece atras do heroi. 0 = desligado.
@export var sprint_after: float = 0.0
@export var sprint_speed_mult: float = 1.3
@export var sprint_fx_path: String = ""
@export var sprint_fx_frames: int = 4
@export var sprint_fx_frame_size: Vector2i = Vector2i(96, 64)
@export var sprint_fx_offset: Vector2 = Vector2(-52, -34)    ## atras do heroi (lado de tras = X negativo)
## Comemoracao ao derrotar o chefao (pulinhos com brilhos).
@export var victory_pose: bool = false

@export_category("Item de vida (opcional)")
## Se informado, o item que restaura vida usa este sprite em vez da cruz verde (ex.: queijo do Skinner).
@export var health_pack_sprite_path: String = ""
@export var health_pack_sprite_scale: float = 1.0

@export_category("Sprites dos inimigos e do chefao (opcional)")
## Cada capanga e um Dictionary:
## { "name": "Jacare", "scale": 0.45, "offset": Vector2(0, -69), "animations": {...mesmo formato do heroi...} }
## Os capangas sao sorteados entre as fases (veja GameManager.draw_henchman).
## Se a lista estiver vazia, os inimigos continuam usando os poligonos coloridos.
@export var enemy_sprite_frame_size: Vector2i = Vector2i(168, 168)
@export var enemy_sprite_sets: Array = []
## Chefao: mesmo formato de um capanga (aceita tambem a animacao "throw", usada no ataque a distancia).
@export var boss_sprite_frame_size: Vector2i = Vector2i(168, 168)
@export var boss_sprite: Dictionary = {}

@export_category("Atributos do jogador")
@export var max_health: float = 100.0
@export var move_speed: float = 220.0
@export var melee_damage: float = 12.0
@export var projectile_damage: float = 8.0

@export_category("Inimigos associados")
@export var enemy_name: String = "Capanga"
@export var enemy_body_color: Color = Color(0.25, 0.3, 0.55)
@export var enemy_head_color: Color = Color(0.5, 0.55, 0.75)

@export_category("Chefao associado")
@export var boss_name: String = "Chefao"
@export var boss_body_color: Color = Color(0.5, 0.1, 0.5)
@export var boss_head_color: Color = Color(0.75, 0.35, 0.75)
@export var boss_max_health: float = 300.0

func has_sprites() -> bool:
	return not sprite_animations.is_empty()

## Monta o SpriteFrames a partir das tiras de PNG. Retorna null se nenhuma
## animacao puder ser carregada (o jogo entao usa os poligonos).
func build_sprite_frames() -> SpriteFrames:
	return CharacterData.make_sprite_frames(sprite_animations, sprite_frame_size)

## Versao estatica (reutilizada por herois, capangas e chefoes).
static func make_sprite_frames(animations: Dictionary, frame_size: Vector2i) -> SpriteFrames:
	var frames := SpriteFrames.new()
	if frames.has_animation("default"):
		frames.remove_animation("default")
	var loaded := 0
	for anim_name in animations.keys():
		var info: Dictionary = animations[anim_name]
		var path: String = str(info.get("path", ""))
		if not ResourceLoader.exists(path):
			push_warning("Sprite nao encontrado: " + path)
			continue
		var tex := load(path) as Texture2D
		if tex == null:
			continue
		frames.add_animation(anim_name)
		frames.set_animation_speed(anim_name, float(info.get("fps", 8.0)))
		frames.set_animation_loop(anim_name, bool(info.get("loop", true)))
		var count: int = int(info.get("frames", 1))
		for i in count:
			var atlas := AtlasTexture.new()
			atlas.atlas = tex
			atlas.region = Rect2(i * frame_size.x, 0, frame_size.x, frame_size.y)
			frames.add_frame(anim_name, atlas)
		loaded += 1
	if loaded == 0:
		return null
	return frames
