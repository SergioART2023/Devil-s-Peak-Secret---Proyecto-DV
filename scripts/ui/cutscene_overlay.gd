class_name CutsceneOverlay
extends CanvasLayer
## Reproductor reutilizable de cinematicas (.ogv) en capa superior.
## Respeta la relacion de aspecto, hace fundido de imagen/audio y permite saltar manteniendo ESPACIO.

signal cutscene_finished

const HOLD_TO_SKIP_SECONDS := 1.15
const BAR_WIDTH := 196.0

var video_path: String = ""
var aspect_ratio: float = 16.0 / 9.0

var _video: VideoStreamPlayer = null
var _skip_panel: PanelContainer = null
var _skip_fill: ColorRect = null
var _skip_label: Label = null
var _fade: ColorRect = null

var _hold_time: float = 0.0
var _finishing: bool = false
var _wait_space_release: bool = false


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_wait_space_release = Input.is_key_pressed(KEY_SPACE)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)

	if video_path == "" or not ResourceLoader.exists(video_path):
		call_deferred("_emit_done")
		return

	var stream := load(video_path) as VideoStream
	if stream == null:
		call_deferred("_emit_done")
		return

	var aspect := AspectRatioContainer.new()
	aspect.set_anchors_preset(Control.PRESET_FULL_RECT)
	aspect.ratio = aspect_ratio
	aspect.stretch_mode = AspectRatioContainer.STRETCH_FIT
	root.add_child(aspect)

	_video = VideoStreamPlayer.new()
	_video.stream = stream
	_video.expand = true
	_video.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_video.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_video.finished.connect(_on_video_finished)
	aspect.add_child(_video)

	_build_skip_indicator(root)

	_fade = ColorRect.new()
	_fade.color = Color(0.0, 0.0, 0.0, 1.0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fade)

	_video.play()
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, 0.45).set_trans(Tween.TRANS_SINE)


func _build_skip_indicator(parent: Control) -> void:
	_skip_panel = PanelContainer.new()
	_skip_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_skip_panel.offset_left = -236.0
	_skip_panel.offset_top = -62.0
	_skip_panel.offset_right = -18.0
	_skip_panel.offset_bottom = -16.0
	_skip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.06, 0.04, 0.05, 0.72)
	st.border_color = Color(0.92, 0.72, 0.36, 0.75)
	st.set_border_width_all(1)
	st.set_corner_radius_all(6)
	st.set_content_margin_all(8)
	_skip_panel.add_theme_stylebox_override("panel", st)
	_skip_panel.modulate.a = 0.62
	parent.add_child(_skip_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skip_panel.add_child(vbox)

	_skip_label = Label.new()
	_skip_label.text = "Mantén ESPACIO para saltar"
	_skip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skip_label.add_theme_font_size_override("font_size", 13)
	_skip_label.add_theme_color_override("font_color", Color(0.96, 0.90, 0.76, 1.0))
	_skip_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_skip_label.add_theme_constant_override("outline_size", 3)
	vbox.add_child(_skip_label)

	var bar_bg := ColorRect.new()
	bar_bg.custom_minimum_size = Vector2(BAR_WIDTH, 6.0)
	bar_bg.color = Color(0.20, 0.14, 0.12, 0.92)
	bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(bar_bg)

	_skip_fill = ColorRect.new()
	_skip_fill.size = Vector2(0.0, 6.0)
	_skip_fill.color = Color(1.0, 0.80, 0.34, 1.0)
	_skip_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_bg.add_child(_skip_fill)


func _process(delta: float) -> void:
	if _finishing:
		return
	var space_down: bool = Input.is_key_pressed(KEY_SPACE)
	if _wait_space_release:
		if not space_down:
			_wait_space_release = false
		return
	if space_down:
		_hold_time = minf(_hold_time + delta, HOLD_TO_SKIP_SECONDS)
	else:
		_hold_time = maxf(_hold_time - delta * 2.4, 0.0)

	var ratio: float = clampf(_hold_time / HOLD_TO_SKIP_SECONDS, 0.0, 1.0)
	if _skip_fill != null:
		_skip_fill.size.x = BAR_WIDTH * ratio
	if _skip_panel != null:
		var target_alpha: float = 1.0 if space_down else 0.62
		_skip_panel.modulate.a = lerpf(_skip_panel.modulate.a, target_alpha, minf(delta * 10.0, 1.0))

	if _hold_time >= HOLD_TO_SKIP_SECONDS:
		_finish(0.32)


func _on_video_finished() -> void:
	_finish(0.50)


func _finish(fade_sec: float) -> void:
	if _finishing:
		return
	_finishing = true
	if _skip_label != null:
		_skip_label.text = "Saltando..." if _hold_time >= HOLD_TO_SKIP_SECONDS else ""
	if _fade != null:
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_fade, "color:a", 1.0, fade_sec).set_trans(Tween.TRANS_SINE)
		if _video != null:
			tw.tween_property(_video, "volume_db", -40.0, fade_sec)
		await tw.finished
	if _video != null and is_instance_valid(_video):
		_video.stop()
	_emit_done()


func _emit_done() -> void:
	cutscene_finished.emit()
