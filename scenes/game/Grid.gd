extends Node2D

@export var rows := 4
@export var cols := 2
@export var block_size := Vector2(40, 40)

func _ready() -> void:
	build_tower()

func build_tower() -> void:
	for r in range(rows):
		for c in range(cols):
			var block := RigidBody2D.new()
			block.add_to_group("target") # مهم جداً لاحتساب الفوز

			# إضافة شكل تصادم
			var col := CollisionShape2D.new()
			var shape := RectangleShape2D.new()
			shape.size = block_size
			col.shape = shape
			block.add_child(col)

			# إضافة شكل مرئي (مربع ملون)
			var rect := ColorRect.new()
			rect.size = block_size
			rect.position = -block_size / 2.0
			rect.color = Color(0.8, 0.5, 0.2) # لون بني خشبي
			block.add_child(rect)

			# ترتيب البلوكات فوق بعض
			block.position = Vector2(c * (block_size.x + 5), -r * (block_size.y + 2))
			add_child(block)
