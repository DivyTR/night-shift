extends RefCounted
## Palette, hand-authored pixel sprites and a tiny 3x5 pixel font for the office.
## Sprites are rows of characters; each character maps to a palette colour ("." = empty).

const PAL := {
	"wall": Color("323b55"), "wall_dark": Color("2c344c"), "ceiling": Color("1c2130"),
	"trim": Color("232a3c"), "floor": Color("5a4636"), "floor_line": Color("4c3b2e"),
	"tile_a": Color("4a5063"), "tile_b": Color("424859"),
	"cabinet": Color("6b7387"), "cabinet_dark": Color("596075"), "counter_top": Color("9aa3b5"),
	"metal": Color("b8c0cc"), "machine": Color("2b2f38"), "machine_dark": Color("1a1d24"),
	"mug": Color("e9edf2"), "fridge": Color("c9d1d9"), "fridge_dark": Color("9aa3b0"),
	"frame": Color("1f2534"), "sky": Color("101a33"), "sky_high": Color("15234a"),
	"building": Color("1a2440"), "window_lit": Color("c9a45a"), "moon": Color("ece7c8"),
	"chair": Color("262d3b"), "chair_dark": Color("1c222d"), "desk_top": Color("8a6a4f"),
	"desk_leg": Color("6b513c"), "laptop": Color("8b94a3"), "plant_pot": Color("8a5a3c"),
	"leaf": Color("3f8f5f"), "lamp": Color("2b2f38"), "monitor": Color("1d222c"),
	"screen_off": Color("0b0f16"), "paper": Color("e3e0d6"), "poster": Color("1d2a3a"),
	"sign": Color("8b94a3"), "sign_green": Color("3fb68b"), "cooler": Color("c9d1d9"),
	"water": Color("6fa8dc"), "door": Color("5b4434"), "door_panel": Color("4e3a2c"),
	"keypad": Color("2b2f38"),
}

const PLAYER_PAL := {
	"H": Color("2a1d17"), "S": Color("c68a62"), "s": Color("a8714f"), "E": Color("161d29"),
	"T": Color("2a7f70"), "t": Color("22665a"), "L": Color("e0a43a"), "B": Color("e9edf2"),
	"P": Color("262c3a"), "O": Color("12141a"), "W": Color("161d29"),
}
const PLAYER_BODY := [
	"....HHHH....",
	"...HHHHHH...",
	"..HHHHHHHH..",
	"..HHSSSSSH..",
	"..HSSSSESS..",
	"..HSSSSSSS..",
	"...SSSSsS...",
	"....SSSS....",
	"...WTTTTW...",
	"..TTTLLTTT..",
	".TTTTLLTTTT.",
	".TTTTBBTTTT.",
	".TT.TBBT.TT.",
	".TT.TTTT.TT.",
	".SS.TTTT.SS.",
	"....tttt....",
	"....PPPP....",
	"....PPPP....",
]
const PLAYER_LEGS := [
	["....PP.PP...", "....PP.PP...", "....PP.PP...", "...OOO.OOO.."],
	["...PP...PP..", "..PP....PP..", "..PP.....PP.", ".OOO.....OOO"],
	["....PPPP....", "....PPPP....", "....PPPP....", "....OOOO...."],
]

const DEV_PAL := {
	"H": Color("1d1814"), "S": Color("8d5a3c"), "E": Color("120f0d"), "b": Color("2a211b"),
	"D": Color("2b2f38"), "Y": Color("e8c547"), "G": Color("d6dde6"), "P": Color("2a3140"),
	"O": Color("12141a"),
}
const DEV := [
	"....HHHH....",
	"...HHHHHH...",
	"..HSSSSSSH..",
	"..SSSSSESS..",
	"..SSSSSSSS..",
	"..SbbbbbbS..",
	"...bbbbbb...",
	"....SSSS....",
	"..YYDDDDYY..",
	".YYYDDDDYYY.",
	".YGGGGGGGGY.",
	".YYYDDDDYYY.",
	".YY.DDDD.YY.",
	".YGGGGGGGGY.",
	".SS.DDDD.SS.",
	"....DDDD....",
	"....PPPP....",
	"....PPPP....",
	"....PP.PP...",
	"....PP.PP...",
	"....PP.PP...",
	"....PP.PP...",
	"...OOO.OOO..",
	"...OOO.OOO..",
	"............",
]


## Morgan Reyes, the shift lead: grey-streaked hair, navy blazer, amber lanyard.
const MORGAN_PAL := {
	"H": Color("2f3238"), "h": Color("8a8f99"), "S": Color("d9a37e"), "s": Color("b9845f"),
	"E": Color("161a20"), "J": Color("3a4a6b"), "j": Color("2e3b56"), "W": Color("e9edf2"),
	"L": Color("e0a43a"), "B": Color("e9edf2"), "P": Color("2a3140"), "O": Color("12141a"),
}
const MORGAN := [
	"...HHHHH....",
	"..HHHHHHH...",
	"..HhHHHHHH..",
	"..HSSSSSSH..",
	"..SSESSESS..",
	"..SSSSSSSS..",
	"...SSssSS...",
	"....SSSS....",
	"..JJWLLWJJ..",
	".JJJWLLWJJJ.",
	".JJJJLLJJJJ.",
	".JJJJBBJJJJ.",
	".JJ.JBBJ.JJ.",
	".JJ.JJJJ.JJ.",
	".SS.jjjj.SS.",
	"....jjjj....",
	"....PPPP....",
	"....PPPP....",
	"....PP.PP...",
	"....PP.PP...",
	"....PP.PP...",
	"....PP.PP...",
	"...OOO.OOO..",
	"...OOO.OOO..",
	"............",
]


## Dev walking: his top half over one of three leg poses (0 is standing).
const DEV_LEGS := [
	["....PP.PP...", "....PP.PP...", "....PP.PP...", "....PP.PP...", "...OOO.OOO..", "...OOO.OOO.."],
	["...PP...PP..", "..PP....PP..", "..PP.....PP.", "..PP.....PP.", ".OOO.....OOO", ".OOO.....OOO"],
	["....PPPP....", "....PPPP....", "....PPPP....", "....PPPP....", "....OOOO....", "....OOOO...."],
]


static func dev_frame(frame: int) -> Array:
	return DEV.slice(0, 18) + DEV_LEGS[frame % DEV_LEGS.size()] + ["............"]


static func player_frame(frame: int) -> Array:
	return PLAYER_BODY + PLAYER_LEGS[frame % PLAYER_LEGS.size()] + ["............", "............"]


## Draws a sprite with its top-left at `pos` (world px). Without a palette, the player's
## rows use PLAYER_PAL and Dev's use DEV_PAL.
static func draw_sprite(ci: CanvasItem, rows: Array, pos: Vector2i, flip: bool, palette: Dictionary = {}) -> void:
	var pal: Dictionary = palette if not palette.is_empty() else (DEV_PAL if rows == DEV else PLAYER_PAL)
	var w: int = (rows[0] as String).length()
	for y in rows.size():
		var row: String = rows[y]
		for x in w:
			var c := row[x]
			if c == ".":
				continue
			var px := (w - 1 - x) if flip else x
			ci.draw_rect(Rect2(pos.x + px, pos.y + y, 1, 1), pal[c])


## A sprite as a texture, for portraits in the UI (show it with nearest filtering).
static func sprite_texture(rows: Array, pal: Dictionary) -> ImageTexture:
	var w: int = (rows[0] as String).length()
	var img := Image.create(w, rows.size(), false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in rows.size():
		var row: String = rows[y]
		for x in w:
			if row[x] != ".":
				img.set_pixel(x, y, pal[row[x]])
	return ImageTexture.create_from_image(img)


const FONT := {
	"A": ["010", "101", "111", "101", "101"], "B": ["110", "101", "110", "101", "110"],
	"C": ["011", "100", "100", "100", "011"], "D": ["110", "101", "101", "101", "110"],
	"E": ["111", "100", "110", "100", "111"], "F": ["111", "100", "110", "100", "100"],
	"G": ["011", "100", "101", "101", "011"], "H": ["101", "101", "111", "101", "101"],
	"I": ["111", "010", "010", "010", "111"], "J": ["001", "001", "001", "101", "010"],
	"K": ["101", "101", "110", "101", "101"], "L": ["100", "100", "100", "100", "111"],
	"M": ["101", "111", "111", "101", "101"], "N": ["110", "101", "101", "101", "101"],
	"O": ["010", "101", "101", "101", "010"], "P": ["110", "101", "110", "100", "100"],
	"Q": ["010", "101", "101", "110", "011"], "R": ["110", "101", "110", "101", "101"],
	"S": ["011", "100", "010", "001", "110"], "T": ["111", "010", "010", "010", "010"],
	"U": ["101", "101", "101", "101", "111"], "V": ["101", "101", "101", "101", "010"],
	"W": ["101", "101", "111", "111", "101"], "X": ["101", "101", "010", "101", "101"],
	"Y": ["101", "101", "010", "010", "010"], "Z": ["111", "001", "010", "100", "111"],
	"0": ["111", "101", "101", "101", "111"], "1": ["010", "110", "010", "010", "111"],
	"2": ["110", "001", "010", "100", "111"], "3": ["110", "001", "010", "001", "110"],
	"4": ["101", "101", "111", "001", "001"], "5": ["111", "100", "110", "001", "110"],
	"6": ["011", "100", "111", "101", "111"], "7": ["111", "001", "010", "010", "010"],
	"8": ["111", "101", "111", "101", "111"], "9": ["111", "101", "111", "001", "110"],
	".": ["000", "000", "000", "000", "010"], ":": ["000", "010", "000", "010", "000"],
	"-": ["000", "000", "111", "000", "000"], "?": ["110", "001", "010", "000", "010"],
	" ": ["000", "000", "000", "000", "000"],
	",": ["000", "000", "000", "010", "100"], "'": ["010", "010", "000", "000", "000"],
	"&": ["010", "101", "010", "101", "011"], "/": ["001", "001", "010", "100", "100"],
	"!": ["010", "010", "010", "000", "010"],
}

## A 5x7 display face for titles (original glyphs). "#" = ink.
const BIG := {
	"A": [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
	"B": ["####.", "#...#", "#...#", "####.", "#...#", "#...#", "####."],
	"C": [".###.", "#...#", "#....", "#....", "#....", "#...#", ".###."],
	"D": ["####.", "#...#", "#...#", "#...#", "#...#", "#...#", "####."],
	"E": ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
	"F": ["#####", "#....", "#....", "####.", "#....", "#....", "#...."],
	"G": [".###.", "#...#", "#....", "#.###", "#...#", "#...#", ".####"],
	"H": ["#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
	"I": [".###.", "..#..", "..#..", "..#..", "..#..", "..#..", ".###."],
	"J": ["..###", "...#.", "...#.", "...#.", "#..#.", "#..#.", ".##.."],
	"K": ["#...#", "#..#.", "#.#..", "##...", "#.#..", "#..#.", "#...#"],
	"L": ["#....", "#....", "#....", "#....", "#....", "#....", "#####"],
	"M": ["#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#"],
	"N": ["#...#", "##..#", "#.#.#", "#..##", "#...#", "#...#", "#...#"],
	"O": [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
	"P": ["####.", "#...#", "#...#", "####.", "#....", "#....", "#...."],
	"Q": [".###.", "#...#", "#...#", "#...#", "#.#.#", "#..#.", ".##.#"],
	"R": ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
	"S": [".####", "#....", "#....", ".###.", "....#", "....#", "####."],
	"T": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
	"U": ["#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
	"V": ["#...#", "#...#", "#...#", "#...#", "#...#", ".#.#.", "..#.."],
	"W": ["#...#", "#...#", "#...#", "#.#.#", "#.#.#", "##.##", "#...#"],
	"X": ["#...#", "#...#", ".#.#.", "..#..", ".#.#.", "#...#", "#...#"],
	"Y": ["#...#", "#...#", ".#.#.", "..#..", "..#..", "..#..", "..#.."],
	"Z": ["#####", "....#", "...#.", "..#..", ".#...", "#....", "#####"],
	" ": [".....", ".....", ".....", ".....", ".....", ".....", "....."],
}


## Width in pixels of text in the 5x7 face at a scale.
static func big_width(s: String, scale := 1) -> int:
	return (s.length() * 6 - 1) * scale


## Paints 5x7 text into an image, optionally with a drop shadow.
static func big_img(img: Image, s: String, pos: Vector2i, color: Color, scale := 1, shadow := Color(0, 0, 0, 0)) -> void:
	var passes: Array = [1, 0] if shadow.a > 0.0 else [0]
	for pass_i: int in passes:
		var c: Color = shadow if pass_i == 1 else color
		var x: int = pos.x + pass_i * scale
		var y0: int = pos.y + pass_i * scale
		for ch in s.to_upper():
			var glyph: Array = BIG.get(ch, BIG[" "])
			for gy in 7:
				for gx in 5:
					if (glyph[gy] as String)[gx] == "#":
						img.fill_rect(Rect2i(x + gx * scale, y0 + gy * scale, scale, scale), c)
			x += 6 * scale


## Draws 5x7 text on a canvas item (world px).
static func big(ci: CanvasItem, s: String, pos: Vector2, color: Color, scale := 1) -> void:
	var x := pos.x
	for ch in s.to_upper():
		var glyph: Array = BIG.get(ch, BIG[" "])
		for gy in 7:
			for gx in 5:
				if (glyph[gy] as String)[gx] == "#":
					ci.draw_rect(Rect2(x + gx * scale, pos.y + gy * scale, scale, scale), color)
		x += 6 * scale


## Width in pixels of text in the 3x5 face.
static func text_width(s: String, scale := 1) -> int:
	return (s.length() * 4 - 1) * scale


## Draws pixel text on a canvas item (world px). `scale` makes chunkier digits.
static func text(ci: CanvasItem, s: String, pos: Vector2, color: Color, scale := 1) -> void:
	var x := pos.x
	for ch in s.to_upper():
		var glyph: Array = FONT.get(ch, FONT[" "])
		for gy in 5:
			for gx in 3:
				if (glyph[gy] as String)[gx] == "1":
					ci.draw_rect(Rect2(x + gx * scale, pos.y + gy * scale, scale, scale), color)
		x += 4 * scale


## Paints pixel text into an image (for static signs).
static func text_img(img: Image, s: String, pos: Vector2i, color: Color) -> void:
	var x := pos.x
	for ch in s.to_upper():
		var glyph: Array = FONT.get(ch, FONT[" "])
		for gy in 5:
			for gx in 3:
				if (glyph[gy] as String)[gx] == "1":
					img.set_pixel(x + gx, pos.y + gy, color)
		x += 4
