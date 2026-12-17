extends SceneTree
## Builds the GARUDA STRIKE emblem and every icon from one vector design:
##   res://icon.svg                     project / window icon
##   res://assets/icons/emblem.png      transparent emblem for the menus
##   res://assets/icons/splash.png      boot splash (emblem centred, transparent)
##   res://assets/icons/icon_192.png    Android launcher icon
##   res://assets/icons/icon_fg.png     adaptive icon foreground (432 px)
##   res://assets/icons/icon_bg.png     adaptive icon background (432 px)
##   res://assets/icons/icon_mono.png   themed (monochrome) icon (432 px)
## Run: godot --headless --path . -s res://scripts/debug/make_icons.gd
## The eagle is an original design (a stylised head in profile), not a
## state emblem.

const HEAD := "M150 440 L120 378 L160 372 L104 312 L158 304 L96 246 L166 240 L120 178 L196 196 L232 150 L300 128 L360 136 L402 156 Q446 176 460 224 L462 262 L440 244 Q426 232 404 236 L384 240 L410 256 L366 272 L336 304 L312 356 L300 440 Z"
const BEAK := "M360 138 L402 156 Q446 176 460 224 L462 262 L440 244 Q426 232 404 236 L384 240 L410 256 L366 272 L354 238 Z"
const CERE := "M352 136 L368 141 L362 238 L348 232 Z"
const CHEEK := "M226 206 L300 214 L352 236 L366 272 L336 304 L292 262 Z"
const NECK := "M158 372 L236 318 L292 262 L336 304 L312 356 L300 440 L150 440 Z"
const CROWN := "M196 196 L232 150 L300 128 L360 136 L300 152 L246 178 Z"
const BROW := "M258 190 L350 162 L364 176 L298 200 Z"
const EYE := "M290 204 Q310 182 342 186 Q336 206 310 211 Z"
const MOUTH := "M384 240 L410 256 L392 246 Z"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/icons"))
	var eagle := _eagle(1.0)
	_write_text("res://icon.svg", _svg(512, _background(512, true) + _place(eagle, 512, 0.9)))
	_save_png(_svg(512, _place(eagle, 512, 1.0)), 1024, "res://assets/icons/emblem.png")
	# boot splash: the emblem small in the middle of a square, scaled to the screen height
	_save_png(_svg(512, _place(eagle, 512, 0.4)), 1024, "res://assets/icons/splash.png")
	_save_png(_svg(512, _background(512, true) + _place(eagle, 512, 0.9)), 192, "res://assets/icons/icon_192.png")
	# adaptive icons: the launcher crops to the inner ~61 % (72 of 108 dp)
	_save_png(_svg(512, _place(eagle, 512, 0.56)), 432, "res://assets/icons/icon_fg.png")
	_save_png(_svg(512, _background(512, false)), 432, "res://assets/icons/icon_bg.png")
	_save_png(_svg(512, _place(_eagle_mono(), 512, 0.56)), 432, "res://assets/icons/icon_mono.png")
	print("icons written")
	quit()


func _svg(size: int, body: String) -> String:
	return "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"%d\" height=\"%d\" viewBox=\"0 0 %d %d\">%s</svg>" % [size, size, size, size, body]


func _place(inner: String, size: int, k: float) -> String:
	## Fit the 512-unit eagle design (bounding box ~96..462 x 128..440) centred
	## in the canvas at scale k.
	var cx := 279.0
	var cy := 284.0
	var s := k * float(size) / 512.0
	return "<g transform=\"translate(%.2f %.2f) scale(%.4f) translate(%.2f %.2f)\">%s</g>" % [size * 0.5, size * 0.5, s, -cx, -cy, inner]


func _background(size: int, rounded: bool) -> String:
	var r := 112 if rounded else 0
	var s := "<defs>"
	s += "<radialGradient id=\"bg\" cx=\"50%\" cy=\"38%\" r=\"75%\"><stop offset=\"0\" stop-color=\"#46592f\"/><stop offset=\"0.55\" stop-color=\"#26331a\"/><stop offset=\"1\" stop-color=\"#10160b\"/></radialGradient>"
	s += "<clipPath id=\"clip\"><rect width=\"%d\" height=\"%d\" rx=\"%d\"/></clipPath>" % [size, size, r]
	s += "</defs>"
	s += "<g clip-path=\"url(#clip)\">"
	s += "<rect width=\"%d\" height=\"%d\" fill=\"url(#bg)\"/>" % [size, size]
	# red and white strike slash behind the head
	s += "<g transform=\"rotate(-38 256 256)\" opacity=\"0.92\">"
	s += "<rect x=\"-120\" y=\"232\" width=\"760\" height=\"34\" fill=\"#c8102e\"/>"
	s += "<rect x=\"-120\" y=\"266\" width=\"760\" height=\"34\" fill=\"#f1eee6\"/>"
	s += "</g>"
	# fine contour rings
	s += "<circle cx=\"256\" cy=\"256\" r=\"222\" fill=\"none\" stroke=\"#e8c065\" stroke-opacity=\"0.28\" stroke-width=\"5\"/>"
	s += "<circle cx=\"256\" cy=\"256\" r=\"206\" fill=\"none\" stroke=\"#e8c065\" stroke-opacity=\"0.14\" stroke-width=\"2\"/>"
	s += "</g>"
	return s


func _eagle(_k: float) -> String:
	var s := "<defs>"
	s += "<linearGradient id=\"gold\" x1=\"0\" y1=\"0\" x2=\"0.35\" y2=\"1\"><stop offset=\"0\" stop-color=\"#ffe397\"/><stop offset=\"0.5\" stop-color=\"#e9b24a\"/><stop offset=\"1\" stop-color=\"#b77a22\"/></linearGradient>"
	s += "<linearGradient id=\"beak\" x1=\"0\" y1=\"0\" x2=\"0.6\" y2=\"1\"><stop offset=\"0\" stop-color=\"#fff6d6\"/><stop offset=\"1\" stop-color=\"#e2b55a\"/></linearGradient>"
	s += "</defs>"
	# dark outline for contrast on any background
	s += "<path d=\"%s\" fill=\"#1b1206\" stroke=\"#1b1206\" stroke-width=\"18\" stroke-linejoin=\"round\"/>" % HEAD
	s += "<path d=\"%s\" fill=\"url(#gold)\"/>" % HEAD
	s += "<path d=\"%s\" fill=\"#a86d1c\" opacity=\"0.55\"/>" % NECK
	s += "<path d=\"%s\" fill=\"#c98d2a\" opacity=\"0.55\"/>" % CHEEK
	s += "<path d=\"%s\" fill=\"#fff0b8\" opacity=\"0.6\"/>" % CROWN
	s += "<path d=\"%s\" fill=\"url(#beak)\"/>" % BEAK
	s += "<path d=\"%s\" fill=\"#8f5a16\" opacity=\"0.85\"/>" % CERE
	s += "<path d=\"%s\" fill=\"#3a2408\"/>" % MOUTH
	# feather lines on the neck
	for l in [[176, 392, 262, 336], [196, 424, 280, 360], [214, 356, 270, 306]]:
		s += "<line x1=\"%d\" y1=\"%d\" x2=\"%d\" y2=\"%d\" stroke=\"#7a4c12\" stroke-opacity=\"0.55\" stroke-width=\"6\" stroke-linecap=\"round\"/>" % l
	# fierce brow and eye
	s += "<path d=\"%s\" fill=\"#6e420c\"/>" % BROW
	s += "<path d=\"%s\" fill=\"#160d04\"/>" % EYE
	s += "<circle cx=\"318\" cy=\"197\" r=\"7.5\" fill=\"#ffb21a\"/>"
	s += "<circle cx=\"319\" cy=\"197\" r=\"3.6\" fill=\"#120a02\"/>"
	s += "<circle cx=\"315\" cy=\"194\" r=\"1.8\" fill=\"#ffffff\"/>"
	return s


func _eagle_mono() -> String:
	# themed icons only use the alpha channel: eye and mouth are cut out
	return "<path d=\"%s %s %s\" fill=\"#ffffff\" fill-rule=\"evenodd\"/>" % [HEAD, EYE, MOUTH]


func _write_text(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text + "\n")
	f.close()


func _save_png(svg: String, px: int, path: String) -> void:
	var img := Image.new()
	var err := img.load_svg_from_string(svg, float(px) / 512.0)
	if err != OK:
		push_error("svg failed for " + path)
		return
	if img.get_width() != px:
		img.resize(px, px, Image.INTERPOLATE_LANCZOS)
	img.save_png(path)
