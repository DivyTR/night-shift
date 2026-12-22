extends TextureRect
## Shows a 3D stage full size behind its parent's own drawing, at the resolution the machine
## can keep up with, with darker corners and a breath of film grain on top.

const Lens := preload("res://scripts/room3d/shaders/lens.gdshader")
## Steps for slower machines: scale, anti-aliasing.
const QUALITY := [[1.0, Viewport.MSAA_4X], [0.85, Viewport.MSAA_2X], [0.7, Viewport.MSAA_2X], [0.55, Viewport.MSAA_DISABLED]]
const WIDEST := 1920.0

static var quality := 0  ## Index into QUALITY; drops when frames are slow and stays down.
static var auto_quality := true

var stage: SubViewport
var _time := 0.0  # The stretch of frames being judged: how long, how many, how many too slow.
var _frames := 0
var _late := 0
var _rate_before := 0.0  # Frames per second before the last step down, 0 when there wasn't one.
var _step := 0


func _init(p_stage: SubViewport) -> void:
	stage = p_stage
	texture = stage.get_texture()
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	var m := ShaderMaterial.new()
	m.shader = Lens
	material = m


func vignette(v: float) -> void:
	(material as ShaderMaterial).set_shader_parameter("vignette", v)


## Call every frame it's seen: matches the picture to the window, and the quality to the speed.
func fit(delta: float) -> void:
	_judge(delta)
	var k: float = get_viewport().get_stretch_transform().get_scale().x if get_viewport() is Window else 1.0
	var px := (get_parent() as Control).size * k
	px *= minf(1.0, WIDEST / maxf(px.x, 1.0)) * float(QUALITY[quality][0])
	var want := Vector2i(px.round()).max(Vector2i(64, 36))
	if (want - stage.size).length() > 3.0:
		stage.size = want
	if stage.msaa_3d != QUALITY[quality][1]:
		stage.msaa_3d = QUALITY[quality][1]


## Every few seconds, steps the quality down if most frames were slow: a hiccup while loading
## doesn't count. If that didn't help (a screen that only runs at 30 a second, say), it goes
## back up and leaves it there.
func _judge(delta: float) -> void:
	if not auto_quality or delta <= 0.0:
		return
	_time += delta
	_frames += 1
	if delta > 1.0 / 38.0:
		_late += 1
	if _time < 2.5 or _frames < 5:
		return
	var rate := _frames / _time
	var slow := _late > _frames * 0.6
	_time = 0.0
	_frames = 0
	_late = 0
	if _rate_before > 0.0 and slow and rate < _rate_before * 1.1:
		quality -= _step
		auto_quality = false
		return
	_rate_before = 0.0
	if slow and quality < QUALITY.size() - 1:
		_step = mini(1 if rate > 20.0 else 2, QUALITY.size() - 1 - quality)
		_rate_before = rate
		quality += _step
