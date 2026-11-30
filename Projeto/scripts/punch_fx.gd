extends Node2D

## Efeito visual desenhado por codigo (sem texturas), usado pelo Pantera Negra:
##  - SWING : rastro de velocidade + onda de choque + estrela de impacto no punho
##  - IMPACT: explosao de faiscas no ponto onde o golpe acerta o inimigo
##  - GLINT : brilho rapido na mao ao lancar a shuriken
## O proprio no se remove ao terminar. Uso:
##   var fx := PunchFx.new(); fx.setup(PunchFx.Mode.IMPACT, 1.4); parent.add_child(fx)

enum Mode { SWING, IMPACT, GLINT }

var mode: int = Mode.SWING
var power: float = 1.0
var life: float = 0.34
var t: float = 0.0
var spark_angles: Array = []

func setup(new_mode: int, new_power: float = 1.0) -> void:
	mode = new_mode
	# Efeito discreto: menor e translucido.
	power = new_power * 0.3
	modulate.a = 0.28
	match mode:
		Mode.SWING:
			life = 0.34
		Mode.IMPACT:
			life = 0.30
		Mode.GLINT:
			life = 0.22
	var count: int = 4 if mode == Mode.IMPACT else 3
	for i in count:
		spark_angles.append(float(i) * TAU / float(count) + randf_range(-0.28, 0.28))

func _process(delta: float) -> void:
	t += delta
	queue_redraw()
	if t >= life:
		queue_free()

func _draw() -> void:
	var k: float = clamp(t / life, 0.0, 1.0)
	match mode:
		Mode.SWING:
			_draw_swing(k)
		Mode.IMPACT:
			_draw_impact(k)
		Mode.GLINT:
			_draw_glint(k)

# ---------------------------------------------------------------- helpers

static func _ease_out(x: float) -> float:
	return 1.0 - pow(1.0 - clamp(x, 0.0, 1.0), 3.0)

func _star(center: Vector2, r_out: float, r_in: float, points: int, rot: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in points * 2:
		var a: float = rot + float(i) * PI / float(points)
		var r: float = r_out if i % 2 == 0 else r_in
		pts.append(center + Vector2(cos(a), sin(a)) * r)
	return pts

func _streak(y: float, length: float, width: float, color: Color) -> void:
	# triangulo afilado: grosso perto do punho (x = 0), fino na ponta (x = -length)
	var pts := PackedVector2Array([Vector2(0, y - width), Vector2(0, y + width), Vector2(-length, y)])
	draw_colored_polygon(pts, color)

func _burst(center: Vector2, size: float, a: float, rot: float, points: int) -> void:
	draw_colored_polygon(_star(center, size, size * 0.42, points, rot), Color(1.0, 0.45, 0.1, a))
	draw_colored_polygon(_star(center, size * 0.72, size * 0.3, points, rot), Color(1.0, 0.85, 0.2, a))
	draw_colored_polygon(_star(center, size * 0.4, size * 0.18, points, rot), Color(1.0, 1.0, 0.9, a))

# ---------------------------------------------------------------- SWING

func _draw_swing(k: float) -> void:
	var p := power
	# 1) linhas de velocidade atras do punho
	if k < 0.7:
		var a: float = 1.0 - k / 0.7
		var lens := [64.0, 46.0, 58.0, 40.0]
		for i in 2:
			var y: float = (float(i) - 0.5) * 10.0 * p
			var shift: float = -k * 26.0 * p
			var streak_len: float = lens[i] * p * (0.7 + 0.5 * _ease_out(k * 2.0))
			draw_set_transform(Vector2(shift, 0), 0.0, Vector2.ONE)
			_streak(y, streak_len, 2.6 * p * (1.0 - k), Color(0.95, 0.97, 1.0, a * 0.85))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 2) onda de choque em arco (meia-lua) saindo do punho
	if k < 0.85:
		var e: float = _ease_out(k / 0.85)
		var r: float = (22.0 + 48.0 * e) * p
		var a2: float = 1.0 - k / 0.85
		var c := Vector2(-16.0 * p, 0.0)
		draw_arc(c, r, -0.95, 0.95, 28, Color(1.0, 0.5, 0.1, a2 * 0.8), (7.0 * (1.0 - e) + 1.5) * p)
		draw_arc(c, r - 2.0 * p, -0.9, 0.9, 28, Color(1.0, 0.88, 0.3, a2), (4.0 * (1.0 - e) + 1.0) * p)
		draw_arc(c, r - 4.0 * p, -0.8, 0.8, 28, Color(1.0, 1.0, 1.0, a2), (2.0 * (1.0 - e) + 0.8) * p)
	# 3) estrela de impacto no punho (aparece quando o braco estica)
	if k > 0.16:
		var k2: float = (k - 0.16) / 0.84
		var size: float = (9.0 + 20.0 * _ease_out(k2 * 1.6)) * p
		var a3: float = 1.0 - pow(k2, 1.6)
		_burst(Vector2(8.0 * p, 0.0), size, a3, 0.3, 6)
		# faiscas
		for ang in spark_angles:
			var d0: float = 10.0 * p + 6.0 * p * k2
			var d1: float = d0 + (10.0 + 30.0 * _ease_out(k2)) * p
			var dir := Vector2(cos(ang), sin(ang))
			draw_line(Vector2(8.0 * p, 0) + dir * d0, Vector2(8.0 * p, 0) + dir * d1, Color(1.0, 0.9, 0.35, a3), 2.0 * p, true)

# ---------------------------------------------------------------- IMPACT

func _draw_impact(k: float) -> void:
	var p := power
	var e: float = _ease_out(k)
	var a: float = 1.0 - pow(k, 1.5)
	# clarao branco bem no inicio
	pass
	# anel que se expande
	draw_arc(Vector2.ZERO, (6.0 + 44.0 * e) * p, 0.0, TAU, 36, Color(1.0, 0.95, 0.7, a), (5.0 * (1.0 - e) + 1.0) * p)
	draw_arc(Vector2.ZERO, (3.0 + 30.0 * e) * p, 0.0, TAU, 32, Color(1.0, 0.55, 0.15, a * 0.8), (3.0 * (1.0 - e) + 0.8) * p)
	# estrela principal
	_burst(Vector2.ZERO, (12.0 + 26.0 * _ease_out(k * 1.5)) * p, a, k * 0.6, 8)
	# faiscas longas
	for ang in spark_angles:
		var d0: float = (10.0 + 8.0 * k) * p
		var d1: float = d0 + (12.0 + 42.0 * e) * p
		var dir := Vector2(cos(ang), sin(ang))
		draw_line(dir * d0, dir * d1, Color(1.0, 0.92, 0.4, a), 2.6 * p * (1.0 - k * 0.5), true)

# ---------------------------------------------------------------- GLINT

func _draw_glint(k: float) -> void:
	var p := power
	var a: float = 1.0 - k
	var s: float = (8.0 + 14.0 * _ease_out(k * 1.4)) * p
	# brilho em cruz (4 pontas)
	draw_colored_polygon(_star(Vector2.ZERO, s, s * 0.16, 4, 0.0), Color(0.85, 0.95, 1.0, a))
	draw_colored_polygon(_star(Vector2.ZERO, s * 0.55, s * 0.12, 4, PI / 4.0), Color(1.0, 1.0, 1.0, a * 0.9))
	# riscos de velocidade para tras
	for i in 3:
		var y: float = (float(i) - 1.0) * 6.0 * p
		_streak(y, (30.0 - 6.0 * absf(float(i) - 1.0)) * p * (0.6 + 0.6 * k), 1.6 * p * (1.0 - k), Color(0.9, 0.96, 1.0, a * 0.8))
