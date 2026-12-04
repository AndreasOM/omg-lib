class_name Dialog
extends MarginContainer

signal on_opening( dialog: Dialog )
signal on_opened( dialog: Dialog )
signal on_closing( dialog: Dialog )
signal on_closed( dialog: Dialog )
signal state_changed( new_state: Dialog.State, old_state: Dialog.State )

enum State {
	CLOSED,
	OPENING,
	OPEN,
	CLOSING,
}

enum Layer {
	NORMAL,
	FRONT,
}

@export var layer: Dialog.Layer = Layer.NORMAL

var id: int = -1

var _state: Dialog.State = State.CLOSED
var _dialog_manager: DialogManager = null

func set_dialog_manager( dialog_manager: DialogManager ) -> void:
	self._dialog_manager = dialog_manager

func get_state() -> Dialog.State:
	return self._state

# Opens the dialog at once.
func open( _duration: float ) -> void:
	self.opening()
	self.visible = true
	self.opened()

# Closes the dialog at once.
func close( _duration: float ) -> void:
	self.closing()
	self.visible = false
	# :TODO: Do for all children?
	# self.mouse_filter = Control.MOUSE_FILTER_IGNORE
	self.closed()

# Lifecycle step: the dialog started to open.
func opening() -> void:
	match self._state:
		State.CLOSED:
			pass
		State.CLOSING:
			pass
		State.OPENING:
			self._warn_unexpected_step( "opening" )
		State.OPEN:
			self._warn_unexpected_step( "opening" )
	self._set_state( State.OPENING )
	self.on_opening.emit( self )

# Lifecycle step: the dialog is fully open.
func opened() -> void:
	match self._state:
		State.OPENING:
			pass
		State.CLOSED:
			self._warn_unexpected_step( "opened" )
		State.OPEN:
			self._warn_unexpected_step( "opened" )
		State.CLOSING:
			self._warn_unexpected_step( "opened" )
	self._set_state( State.OPEN )
	self.on_opened.emit( self )

# Lifecycle step: the dialog started to close.
func closing() -> void:
	match self._state:
		State.OPEN:
			pass
		State.OPENING:
			pass
		State.CLOSED:
			self._warn_unexpected_step( "closing" )
		State.CLOSING:
			self._warn_unexpected_step( "closing" )
	self._set_state( State.CLOSING )
	self.on_closing.emit( self )

# Lifecycle step: the dialog is fully closed.
func closed() -> void:
	match self._state:
		State.CLOSING:
			pass
		State.CLOSED:
			self._warn_unexpected_step( "closed" )
		State.OPENING:
			self._warn_unexpected_step( "closed" )
		State.OPEN:
			self._warn_unexpected_step( "closed" )
	self._set_state( State.CLOSED )
	self.on_closed.emit( self )

func _set_state( new_state: Dialog.State ) -> void:
	var old_state: Dialog.State = self._state
	if new_state == old_state:
		return
	self._state = new_state
	self.state_changed.emit( new_state, old_state )

func _warn_unexpected_step( step: String ) -> void:
	var state_name: String = State.keys()[ self._state ]
	push_warning( "[Dialog] %d: Step %s in state %s" % [ self.id, step, state_name ] )

# Handles a cancel request. Returns true when the dialog took it.
func cancel() -> bool:
	return false

# Handles a confirm request. Returns true when the dialog took it.
func confirm() -> bool:
	return false
