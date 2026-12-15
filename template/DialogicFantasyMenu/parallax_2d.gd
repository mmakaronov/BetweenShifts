extends Parallax2D

# Скорость вращения фона (чем больше число, тем быстрее крутится)
@export var rotation_speed: float = 1.0

# Радиус/амплитуда движения в пикселях (на сколько фон смещается от центра)
@export var movement_radius: float = 25.0

# Переменная для подсчета прошедшего времени
var time_passed: float = 0.0
# Начальная позиция узла
var start_position: Vector2

func _ready() -> void:
	# Запоминаем исходное положение фона на экране
	start_position = position

func _process(delta: float) -> void:
	# Накапливаем время с учетом скорости
	time_passed += delta * rotation_speed
	
	# Вычисляем смещение по кругу с помощью синуса и косинуса
	var offset_x = cos(time_passed) * movement_radius
	var offset_y = sin(time_passed) * movement_radius
	
	# Применяем новую позицию относительно начальной точки
	position = start_position + Vector2(offset_x, offset_y)
