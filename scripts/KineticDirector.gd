extends Node
class_name KineticDirector

## Sequential Screen-Time Choreography & Camera Focus Director for Kinetic Crucible (Godot 4.7)
## Turns simultaneous intra-turn Rube Goldberg events into crisp, readable, clip-worthy beats:
##   - Plays tile-by-tile boulder rolling, 90-degree Prism bounces, cliff drop arcs & domino hits in order
##   - Ripples electrical conduction & fire wavefront visuals hop-by-hop across puddles & waterfalls
##   - Tracks camera focus smoothly toward active chains & glides back to the Hero on completion
##   - Supports 1x Cinematic / 2x Fast playback speed, instant fast-forward, & 0ms headless bypass!

var speed_mult: float = 1.0 # 1.0 = Cinematic 1x, 2.0 = Brisk 2x
var instant_mode: bool = false
var is_playing: bool = false
var has_focus: bool = false
var focus_world_pos: Vector2 = Vector2.ZERO

var _queue: Array[Dictionary] = []
var _timer: float = 0.0
var _on_idle_callbacks: Array[Callable] = []
var _active_chain_step: int = 0

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		instant_mode = true

func toggle_speed() -> float:
	speed_mult = 2.0 if speed_mult < 1.5 else 1.0
	return speed_mult

func get_speed_label() -> String:
	return "⚡ 2×" if speed_mult >= 1.5 else "🎬 1×"

func next_chain_pitch() -> float:
	# Gentle warm escalating chime pitch for successive domino hits (capped low so chains never get shrill)
	var p: float = clampf(1.0 + float(_active_chain_step) * 0.045, 1.0, 1.28)
	_active_chain_step += 1
	return p

func reset_chain_pitch() -> void:
	_active_chain_step = 0

func enqueue(fn: Callable, delay_after: float = 0.09, focus_pos: Variant = null) -> void:
	if instant_mode:
		if fn.is_valid():
			fn.call()
		return
	_queue.append({
		"fn": fn,
		"delay": maxf(0.0, delay_after),
		"focus": focus_pos,
	})
	if not is_playing:
		is_playing = true
		_timer = 0.0
		_advance_beats()

func enqueue_delay(delay_sec: float, focus_pos: Variant = null) -> void:
	if instant_mode or delay_sec <= 0.0:
		return
	_queue.append({
		"fn": Callable(),
		"delay": delay_sec,
		"focus": focus_pos,
	})
	if not is_playing:
		is_playing = true
		_timer = 0.0
		_advance_beats()

func on_idle(cb: Callable) -> void:
	if not is_playing and _queue.is_empty():
		if cb.is_valid():
			cb.call()
		return
	_on_idle_callbacks.append(cb)

func fast_forward() -> void:
	# Instantly drains remaining visual beats without losing any game-state sync!
	var guard: int = 0
	while not _queue.is_empty() and guard < 128:
		guard += 1
		var beat: Dictionary = _queue.pop_front()
		var fn: Callable = beat["fn"]
		if fn.is_valid():
			fn.call()
	_queue.clear()
	_timer = 0.0
	is_playing = false
	has_focus = false
	_flush_idle_callbacks()

func clear() -> void:
	_queue.clear()
	_on_idle_callbacks.clear()
	_timer = 0.0
	is_playing = false
	has_focus = false
	_active_chain_step = 0

func _process(delta: float) -> void:
	if not is_playing:
		return
	_timer -= delta
	if _timer <= 0.0:
		_advance_beats()

func _advance_beats() -> void:
	var safety: int = 0
	while _timer <= 0.0 and not _queue.is_empty() and safety < 32:
		safety += 1
		var beat: Dictionary = _queue.pop_front()
		if beat["focus"] != null and beat["focus"] is Vector2:
			focus_world_pos = beat["focus"]
			has_focus = true
		var fn: Callable = beat["fn"]
		if fn.is_valid():
			fn.call()
		var d: float = float(beat["delay"]) / maxf(0.5, speed_mult)
		if d > 0.001:
			_timer += d
			return
	if _queue.is_empty() and _timer <= 0.0:
		is_playing = false
		has_focus = false
		_flush_idle_callbacks()

func _flush_idle_callbacks() -> void:
	if _on_idle_callbacks.is_empty():
		return
	var cbs := _on_idle_callbacks.duplicate()
	_on_idle_callbacks.clear()
	for cb in cbs:
		if cb.is_valid():
			cb.call()
