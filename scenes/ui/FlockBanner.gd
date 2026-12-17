extends Control
## Layered portraits. Curves are rasterized once at twice the largest display size.
const Draft = preload("res://scenes/game/network/DuelDraft.gd")
const ORDER := [Draft.TITAN, Draft.GALE, Draft.ARC, Draft.COMET, Draft.TRIO, Draft.NOVA]
const CENTERS := [Vector2(291,281),Vector2(109,389),Vector2(482,352),Vector2(166,141),Vector2(337,91),Vector2(509,157)]
const SIZES := [1.22,0.82,0.85,0.70,0.60,0.65]
const TILTS := [-0.06,-0.18,0.17,-0.16,0.04,0.17]
const HIGHLIGHT := ["ff9963", "87edff", "fff28a", "bccddd", "e7b4ff", "96ffbc"]
const LOW := ["ca2450", "137bc3", "ed752a", "394976", "6443c7", "108079"]
const HATS := [
	"M94 80 Q64 52 65 27 Q89 32 103 45 Q107 22 130 8 Q126 30 144 47 Q157 63 149 81Z",
	"M72 81 Q47 58 46 36 Q73 39 90 50 L84 19 Q124 23 144 68Z",
	"M63 88 L8 43 L79 53 L69 24 Q123 25 140 67Z",
	"M50 107 L35 29 L75 53 Q117 36 155 51 L185 24 L185 112Z",
	"M75 79 L111 40 L92 38 L155 5 L140 33 L164 35 L126 82Z",
	"M60 101 Q33 26 134 17 L111 42 Q140 33 162 37 L131 80Z",
]
const MASKS := [
	"M75 111 Q87 72 117 99 L143 113 Q176 77 185 119 L175 151 L137 147 L96 164Z",
	"M72 97 L131 107 L177 90 Q205 163 144 164 Q72 162 72 97",
	"M49 86 L142 109 L182 94 L170 150 L114 153Z",
	"M45 94 Q101 63 139 94 Q174 72 189 92 L172 151 L90 158Z",
	"M63 77 L139 105 L180 84 L163 144 L109 166Z",
	"M69 83 Q77 114 139 101 L178 85 L177 145 L90 160Z"
]
const INK := Color("191e40")
static var bodies: Array[Texture2D] = []
static var wings: Array[Texture2D] = []
var clock := 0.0
var energy := 0.0
var accent := Color("fff0a0")


func _ready() -> void:
	if bodies.is_empty():
		for kind in range(6):
			bodies.append(_sprite(kind, false))
			wings.append(_sprite(kind, true))


func _sprite(kind: int, wing: bool) -> Texture2D:
	var paint := """<svg xmlns="http://www.w3.org/2000/svg" width="240" height="240" viewBox="0 0 240 240">
<defs>
<linearGradient id="plume" x1="0" y1="0" x2="0.2" y2="1"><stop stop-color="#LIGHT"/><stop offset=".47" stop-color="#BASE"/><stop offset="1" stop-color="#DARK"/></linearGradient>
<linearGradient id="belly" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fffbe1"/><stop offset="1" stop-color="#ffcd86"/></linearGradient>
</defs><g stroke="#191e40" stroke-width="6.5" stroke-linecap="round" stroke-linejoin="round">"""
	if wing:
		paint += """<path d="M108 143 Q51 77 8 91 Q10 112 31 126 L14 127 Q18 149 46 157 L32 169 Q77 187 108 159Z" fill="url(#plume)"/>
<path d="M20 101 Q60 108 91 143 Q47 131 20 101" fill="#LIGHT" stroke="none"/>
<path d="M30 128 Q45 136 63 140 M45 158 L66 157" fill="none" stroke="#DARK" stroke-width="5"/>"""
	else:
		paint += """<path d="M80 135 L10 140 L33 160 L15 174 L79 174Z" fill="#DARK"/>
<path d="HAT" fill="url(#plume)"/>
<path d="M47 131 Q54 61 121 57 Q181 53 196 125 Q210 158 187 183 Q159 213 98 202 Q29 189 47 131Z" fill="url(#plume)"/>
<path d="M50 145 Q91 194 196 143 Q191 209 97 198 Q58 189 50 145Z" fill="#DARK" stroke="none"/>
<path d="M64 108 Q73 63 126 64 Q81 79 64 108" fill="#fff" opacity=".5" stroke="none"/>
<path d="M86 180 Q117 139 182 156 L184 175 Q160 205 108 198Z" fill="url(#belly)" stroke="none"/>
<path d="MASK" fill="#DARK" stroke="none"/>
<path d="M71 129 L84 125 M75 139 L87 134" stroke="#LIGHT" stroke-width="5"/>
<path d="M127 149 Q143 193 174 150 L157 136Z" fill="#ed7438"/>
<path d="M116 148 Q148 108 193 146 Q163 166 116 148Z" fill="#ffbd38"/>
<path d="M134 143 Q151 129 170 142" fill="none" stroke="#ffed8e" stroke-width="4"/>"""
		if kind == Draft.TITAN:
			paint += """<path d="M53 108 Q76 46 144 60 Q182 69 190 99 L136 87Z" fill="#364573"/><path d="M108 63 L125 87 L143 61" fill="#ffbf38" stroke-width="3"/>"""
		if kind == Draft.ARC:
			paint += """<path d="M114 65 L152 23 L136 51 L159 51 L120 91 L130 66Z" fill="#fff095" stroke-width="3.5"/>"""
		if kind == Draft.NOVA:
			paint += """<path d="M96 67 Q84 52 82 46 L103 54 L119 33 L130 61Z" fill="#ffe569" stroke="none"/>"""
	paint += "</g></svg>"
	paint = paint.replace("MASK",MASKS[kind]).replace("HAT",HATS[kind]).replace("LIGHT",HIGHLIGHT[kind]).replace("DARK",LOW[kind]).replace("BASE",Draft.COLORS[kind].to_html(false))
	var img := Image.new()
	if img.load_svg_from_string(paint, 3.0) != OK:
		push_error("Failed to draw menu portrait")
		return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _process(delta: float) -> void:
	clock += delta
	energy = maxf(0, energy - delta * 1.4)
	queue_redraw()


func _draw() -> void:
	if bodies.is_empty(): return
	var focus := Vector2(309,261)
	var glow := Color(accent,0.15)
	for i in range(17):
		var angle := TAU * i / 17 + clock * 0.038
		var ray := Vector2.from_angle(angle)
		var edge := Vector2.from_angle(angle + 0.15)
		draw_polygon([focus + ray * 53,focus + ray * 342,focus + edge * 342,focus + edge * 53],
			PackedColorArray([Color(accent,0.6),Color(accent,0),Color(accent,0),glow]))
	for i in range(20):
		var a := TAU * i / 20 + clock * 0.05
		var dot := focus + Vector2.from_angle(a) * Vector2(297,235) * (0.98+0.08*sin(i*12.0+clock))
		var star := PackedVector2Array()
		for j in range(8):
			star.append(dot+Vector2.from_angle(j*PI/4.0) * (1.8 if j%2 else 6.0+3.0*sin(clock*2+i)))
		draw_colored_polygon(star,Color("fff9de",0.85))
	for kind in ORDER:
		var phase: float = clock * (1.9 + kind*0.1) + kind*1.4
		var center: Vector2 = CENTERS[kind] + Vector2(cos(phase*0.74)*6, sin(phase)*10)
		center += (center-focus).normalized() * sin(energy*PI)*19
		var scale_xy := Vector2.ONE * float(SIZES[kind])
		if kind in [Draft.GALE, Draft.COMET]: scale_xy.x *= -1
		var theta: float = TILTS[kind] + sin(phase)*0.055
		var icon := Rect2(-120,-120,240,240)
		draw_set_transform(center+Vector2(0,9),theta,scale_xy)
		draw_texture_rect(bodies[kind],icon,false,Color("171937",0.22))
		draw_set_transform(center,theta,scale_xy)
		draw_texture_rect(bodies[kind],icon,false)
		var closed := fposmod(clock+kind*0.79,3.65) < 0.105
		for side in [0,1]:
			var eye := Vector2(116 if side == 0 else 162, -3 if side == 0 else -6)
			eye.x -= 120
			var radius := 22.0 if side == 0 else 18.0
			if not closed:
				draw_circle(eye, radius+3, INK,true,-1,true)
				draw_circle(eye, radius-1,Color("fffcec"),true,-1,true)
				var iris := eye+Vector2(5+sin(phase)*1.7,1+cos(phase)*2)
				draw_circle(iris,radius*0.55,INK,true,-1,true)
				draw_circle(iris+Vector2(2,-4),3.8,Color.WHITE,true,-1,true)
			else:
				draw_arc(eye+Vector2(0,7),13,PI,TAU,18,INK,5,true)
			if kind in [Draft.NOVA,Draft.TITAN,Draft.ARC]:
				var lift := Vector2(16, -8 if side else 8)
				draw_line(eye-lift-Vector2(0,19),eye+lift-Vector2(0,19),INK,8,true)
		var pivot := Vector2(-21,31)
		var flap := 0.23*sin(phase*2.2)+0.36*energy
		draw_set_transform(center+(pivot*scale_xy).rotated(theta),theta+flap*signf(scale_xy.x),scale_xy)
		draw_texture_rect(wings[kind],Rect2(icon.position-pivot,icon.size),false)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
