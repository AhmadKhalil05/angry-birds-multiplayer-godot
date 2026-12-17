extends Node2D
## Distant layers and weather are visual only. Both forts use identical physics.
enum { MEADOW, SPORES, DUNES, RAIN, CINDER, MESA, FROST, AURORA }
const BACKS := [
	preload("res://assets/backgrounds/colored_grass.png"),
	preload("res://assets/backgrounds/blue_shroom.png"),
	preload("res://assets/backgrounds/colored_desert.png"),
	preload("res://assets/backgrounds/blue_land.png"),
	preload("res://assets/backgrounds/colored_shroom.png"),
	preload("res://assets/backgrounds/blue_desert.png"),
	preload("res://assets/backgrounds/colored_land.png"),
	preload("res://assets/backgrounds/blue_grass.png"),
]
const ZENITH := [Color("59bcf0"),Color("3f377d"),Color("ec8956"),Color("507e9c"),Color("73334d"),Color("dd6059"),Color("618bb5"),Color("17234e")]
const HORIZON := [Color("fff6cb"),Color("dda0ed"),Color("ffdf87"),Color("a6dacc"),Color("ffa567"),Color("ffbf7e"),Color("e0feff"),Color("55c2c3")]
const FLOOR := [Color.WHITE,Color("b4a3ec"),Color("ffdfac"),Color("acccce"),Color("f1a183"),Color("ffd396"),Color("dafbff"),Color("85a7cb")]
const TILE := [0, 0, 5, 0, 2, 5, 6, 6]
const PROPS := [preload("res://assets/props/bush.png"),preload("res://assets/props/cactus.png"),preload("res://assets/props/frozenBush.png"),preload("res://assets/props/rock.png")]
var biome := 0
var menu_landscape := false
var _clock := 0.0
var _frame := 0.0


func _process(delta: float) -> void:
	_clock += delta
	_frame += delta
	if _frame >= 1.0/30.0:
		_frame = 0.0
		queue_redraw()


func _draw() -> void:
	var sky: Color = ZENITH[biome]
	var haze: Color = HORIZON[biome]
	draw_rect(Rect2(-960,-2100,3400,2900),sky)
	_fade(-440,590,sky,haze)
	var tint: Color = FLOOR[biome].lerp(haze,0.26)
	var opacity := 0.82 if biome in [MEADOW,DUNES] else 0.38
	draw_texture_rect(BACKS[biome], Rect2(-44,190,1410,570),false,Color(tint,opacity))
	# Fade the top edge of the painted hills into the open sky.
	_fade(190,430,sky.lerp(haze,630.0 / 1030.0),Color(haze,0.0))
	var night := biome == SPORES or biome == AURORA
	if night:
		for i in range(82):
			var s := Vector2((i*317)%1377, (i*439)%1024-700)
			draw_circle(s, 1.8+sin(i), Color(1,1,0.95,0.5+0.3*sin(_clock+i)))
	if biome == AURORA:
		for strip in range(3):
			for i in range(89):
				var x := i*16.0 - 64
				var y := 74 + 54*strip + sin(i*0.12+_clock*0.24+strip)*72
				var c := Color("5af8c8") if strip != 1 else Color("bc96f0")
				draw_polygon([Vector2(x,y),Vector2(x+16,y+6),Vector2(x+32,y-170),Vector2(x+16,y-170)],
					PackedColorArray([Color(c,0.34),Color(c,0.32),Color(c,0),Color(c,0)]))
	var sun := Vector2(440 + (biome*123)%200, 174 + (biome%3)*15)
	if biome != RAIN:
		var light := Color("e1fbff") if night or biome == FROST else Color("fff2aa")
		for size_px in [120,86,63]:
			draw_circle(sun,size_px,Color(light,0.13))
		draw_circle(sun,46,light,true,-1,true)
		if night: draw_circle(sun+Vector2(-17,-9),40,sky.lerp(haze,0.47),true,-1,true)
	_clouds(night)
	var mountain := biome in [FROST, AURORA, CINDER]
	if mountain or biome == MESA: _ridge(mountain,sky.lerp(haze,0.38))
	if menu_landscape:
		_foothills()
		_weather()
		return
	draw_rect(Rect2(-920,624,3150,132),FLOOR[biome].darkened(0.61))
	var prop: int = [0,0,1,3,3,1,2,2][biome]
	for x in [162,538,1194]:
		draw_texture_rect(PROPS[prop],Rect2(x,561,66,66),false,Color(FLOOR[biome],0.75))
	_weather()


func _foothills() -> void:
	var grass: Color = [Color("8ecf41"), Color("7657ae"), Color("dc8644"), Color("387a78"),
		Color("a64242"), Color("d56640"), Color("a0dcec"), Color("33769b")][biome]
	for layer in range(3):
		var edge := PackedVector2Array()
		var fill := PackedColorArray()
		var dark := grass.darkened(layer * 0.18)
		for i in range(69):
			var x := i * 20.0 - 36
			var height := 567.0 + layer * 57 + sin(x*0.006 + layer * 2 + biome) * 28.0
			edge.append(Vector2(x, height))
			fill.append(dark)
		draw_polyline(edge,grass.lightened(0.25),7.0,true)
		edge.append_array(PackedVector2Array([Vector2(1324,730),Vector2(-36,730)]))
		fill.append_array(PackedColorArray([dark.darkened(0.25),dark.darkened(0.25)]))
		draw_polygon(edge,fill)
	for i in range(15):
		var anchor := Vector2(5+(i*337)%1280,693+(i*239)%40)
		var sway := sin(_clock*1.2+i*3)*3
		for j in range(3):
			var tip := anchor + Vector2((j-1)*14+sway,-15 if j!=1 else -26)
			draw_colored_polygon([anchor-Vector2(4,0), tip, anchor+Vector2(5,0)],grass.darkened(0.48))


func _fade(top: float, bottom: float, a: Color, b: Color) -> void:
	draw_polygon([Vector2(-960,top),Vector2(2440,top),Vector2(2440,bottom),Vector2(-960,bottom)],PackedColorArray([a,a,b,b]))


func _clouds(night: bool) -> void:
	var color := Color(1,1,1,0.10 if night else 0.26)
	if biome == RAIN: color = Color("475f83",0.38)
	for i in range(12):
		var pos := Vector2(fposmod(i*733.0+_clock*(7+i%3*7),1900)-240, (i*131)%782-545)
		draw_set_transform(pos,0,Vector2(1.65,0.64))
		draw_circle(Vector2(-35,2),35,color)
		draw_circle(Vector2(7,-15),53,color)
		draw_circle(Vector2(50,-2),31,color)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)


func _ridge(mountains: bool, base: Color) -> void:
	for i in range(7):
		var x := -120.0 + i*264
		var top := 202.0 + (i*193+biome*45)%180
		var w := 22.0 if mountains else 92.0
		var tint: Color = Color(base.lerp(HORIZON[biome],0.18+0.09*(i%3)), 0.62)
		draw_colored_polygon([Vector2(x-255,624),Vector2(x-w,top),Vector2(x+w,top),Vector2(x+244,624)],tint)
		draw_colored_polygon([Vector2(x-40,624),Vector2(x-w,top),Vector2(x+w,top),Vector2(x+244,624)],tint.darkened(0.08))
		if biome == FROST:
			draw_colored_polygon([Vector2(x-71,top+75),Vector2(x-w,top),Vector2(x+w,top),Vector2(x+65,top+72),Vector2(x+12,top+48),Vector2(x-13,top+66)], Color("ddf8fa"))


func _weather() -> void:
	for i in range(58):
		var speed := 0.7 + (i%7)*0.12
		var drift := _clock*speed
		var p := Vector2(fposmod(i*457+drift*22,1320), fposmod(i*133+drift*59,770)-150)
		match biome:
			FROST:
				draw_circle(p + Vector2(15*sin(i+_clock),0),2.8*speed, Color(1,1,1,0.87))
			RAIN:
				p.y = fposmod(p.y + drift*575,815)-165
				draw_line(p,p+Vector2(-6,24),Color(0.86,0.96,1,0.46),2)
			CINDER, SPORES, AURORA:
				p.y = 544 - p.y
				var c := Color("ff884c") if biome == CINDER else Color("b8ffd1")
				draw_circle(p,7,Color(c,0.17))
				draw_circle(p,2.7,Color(c,0.63+0.29*sin(i+drift*4)))
			DUNES, MESA:
				p.x = fposmod(p.x+drift*122,1320)
				draw_line(p,p+Vector2(21*speed,1),Color(1,0.92,0.68,0.38),2.5)
			MEADOW:
				if i%3==0:
					draw_set_transform(p,sin(i+drift*3),Vector2(1,0.45))
					draw_circle(Vector2.ZERO,6,Color("abd962",0.74))
					draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
