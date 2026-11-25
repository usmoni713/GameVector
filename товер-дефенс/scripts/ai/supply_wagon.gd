class_name SupplyWagon
extends Node2D
## Обоз с продовольствием: идёт с края карты к замку во время осады.
## Дошёл — гарнизон получает еду. Уничтожен рейдерами — еда потеряна.
## Нейтрален: юниты игрока его не атакуют (не в группе battle_units).

signal arrived(wagon: SupplyWagon)
signal destroyed(wagon: SupplyWagon)

var cargo_food := 35.0
var max_hp := 140.0
var hp := 140.0
var speed := 60.0
var destination := Vector2.ZERO
var game: Node2D = null
var dead := false


func configure(p_game: Node2D, p_destination: Vector2, p_food: float, p_hp: float, p_speed: float) -> void:
	game = p_game
	destination = p_destination
	cargo_food = p_food
	max_hp = p_hp
	hp = p_hp
	speed = p_speed
	queue_redraw()


func _process(delta: float) -> void:
	if dead:
		return
	var to_destination := destination - global_position
	if to_destination.length() <= 12.0:
		dead = true
		arrived.emit(self)
		queue_free()
		return
	global_position += to_destination.normalized() * speed * delta
	# лёгкое покачивание оси телеги
	rotation = sin(Time.get_ticks_msec() * 0.008) * 0.04
	queue_redraw()


func take_damage(amount: float, _source: Vector2 = Vector2.ZERO,
		_damage_kind: StringName = &"melee", _pierce: float = 0.0) -> void:
	if dead:
		return
	hp -= amount
	queue_redraw()
	if hp <= 0.0:
		dead = true
		destroyed.emit(self)
		queue_free()


func _draw() -> void:
	# телега: кузов, колёса, мешки зерна
	draw_rect(Rect2(-11.0, -7.0, 22.0, 10.0), Color(0.55, 0.38, 0.22))
	draw_rect(Rect2(-11.0, -7.0, 22.0, 2.0), Color(0.68, 0.5, 0.3))
	draw_rect(Rect2(-6.0, -10.0, 5.0, 3.0), Color(0.85, 0.72, 0.35))
	draw_rect(Rect2(0.0, -10.0, 5.0, 3.0), Color(0.85, 0.72, 0.35))
	draw_circle(Vector2(-6.0, 5.0), 3.0, Color(0.2, 0.15, 0.1))
	draw_circle(Vector2(6.0, 5.0), 3.0, Color(0.2, 0.15, 0.1))
	# полоска здоровья
	var ratio := clampf(hp / max_hp, 0.0, 1.0)
	draw_rect(Rect2(-11.0, -16.0, 22.0, 2.5), Color(0.12, 0.12, 0.12))
	draw_rect(Rect2(-11.0, -16.0, 22.0 * ratio, 2.5), Color(0.9, 0.75, 0.2))
