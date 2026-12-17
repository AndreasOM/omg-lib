extends Node
class_name OmgCanvasItemAlphaFader

enum StartState {
	FROM_TARGET,
	FADED_OUT,
}

@export var target_path: NodePath = ".."
# State the fader puts its target into when it gets ready.
@export var start_state: OmgCanvasItemAlphaFader.StartState = StartState.FROM_TARGET
var _target: CanvasItem = null
var _control_target: Control = null
var _initial_mouse_filter: int = Control.MOUSE_FILTER_IGNORE

signal fading_in(duration: float)
signal faded_in()
signal fading_out(duration: float)
signal faded_out()

var _alpha: float = 1.0
var _alpha_speed: float = 0.0

func _ready() -> void:
	_target = get_node_or_null(target_path) as CanvasItem
	if _target == null:
		push_error("%s: OmgCanvasItemAlphaFader target not found: %s" % [name, target_path])
		set_process(false)
		return
	# if the target is a Control, record its original mouse filter
	_control_target = _target if _target is Control else null
	if _control_target:
		_initial_mouse_filter = _control_target.mouse_filter
	match self.start_state:
		StartState.FROM_TARGET:
			self._alpha = self._target.modulate.a
		StartState.FADED_OUT:
			self._alpha = 0.0
			self._target.modulate.a = self._alpha
			self._target.visible = false
			if self._control_target:
				self._control_target.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_:
			push_error( "%s: OmgCanvasItemAlphaFader unknown start state: %d" % [ self.name, self.start_state ] )
	set_process(true)

func _process(delta: float) -> void:
	if _alpha_speed == 0.0 or _target == null:
		return
	_alpha += _alpha_speed * delta
	if _alpha_speed > 0.0 and _alpha >= 1.0:
		_alpha = 1.0
		_alpha_speed = 0.0
		emit_signal("faded_in")
	elif _alpha_speed < 0.0 and _alpha <= 0.0:
		_alpha = 0.0
		_alpha_speed = 0.0
		# once fully faded out, hide and block input
		_target.visible = false
		if _control_target:
			_control_target.mouse_filter = Control.MOUSE_FILTER_IGNORE
		emit_signal("faded_out")
	# always apply computed alpha
	_target.modulate.a = _alpha

func fade_in(duration: float) -> void:
	if _target == null:
		return
	# make visible and restore input
	_target.visible = true
	if _control_target:
		_control_target.mouse_filter = _initial_mouse_filter
		# :TODO: Match old FadeableContainer behavior for now.
		# Sets all children to STOP without remembering their initial values.
		# This needs more consideration - should we track initial values per child?
		# Problem: Dynamic children added after _ready() won't be tracked.
#		for c in _control_target.get_children():
#			if c is Control:
#				c.mouse_filter = Control.MOUSE_FILTER_STOP
	if duration > 0.0 && self._alpha < 1.0:
		_alpha_speed = (1.0 - _alpha) / duration
		emit_signal("fading_in", duration)
	else:
		_alpha_speed = 0.0
		_alpha = 1.0
		_target.modulate.a = _alpha
		emit_signal("fading_in", duration)
		emit_signal("faded_in")

func fade_out(duration: float) -> void:
	if _target == null:
		return
	# immediately block input
	if _control_target:
		_control_target.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# :TODO: Match old FadeableContainer behavior - see fade_in()
#		for c in _control_target.get_children():
#			if c is Control:
#				c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if duration > 0.0 && self._alpha > 0.0:
		self._alpha_speed = self._get_fade_out_speed( duration )
		emit_signal("fading_out", duration)
	else:
		_alpha_speed = 0.0
		_alpha = 0.0
		_target.modulate.a = _alpha
		_target.visible = false
		emit_signal("fading_out", duration)
		emit_signal("faded_out")

# Returns the alpha speed for a fade out with the duration. A fade out that is already running is never slowed down.
func _get_fade_out_speed( duration: float ) -> float:
	if self._alpha_speed >= 0.0:
		return -self._alpha / duration
	var full_range_speed: float = -1.0 / duration
	return minf( self._alpha_speed, full_range_speed )

func toggle(duration: float) -> void:
	if _alpha <= 0.0 or _alpha_speed < 0.0:
		fade_in(duration)
	else:
		fade_out(duration)
