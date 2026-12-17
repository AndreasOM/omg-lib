class_name Dialog
extends MarginContainer

signal on_opening( dialog: Dialog )
signal on_opened( dialog: Dialog )
signal on_closing( dialog: Dialog )
signal on_closed( dialog: Dialog )
signal state_changed( new_state: Dialog.State, old_state: Dialog.State )

enum State {
	UNINITIALISED,
	CLOSED,
	OPENING,
	OPEN,
	CLOSING,
}

enum Layer {
	NORMAL,
	FRONT,
}

enum AutoClose {
	KEEP,
	CLOSE,
	REFUSE,
}

enum Lifetime {
	FREED_WHEN_CLOSED,
	KEPT_WHEN_CLOSED,
}

@export var layer: Dialog.Layer = Layer.NORMAL
@export var lifetime: Dialog.Lifetime = Lifetime.FREED_WHEN_CLOSED

var id: int = -1

var _state: Dialog.State = State.UNINITIALISED
var _dialog_manager: DialogManager = null

func set_dialog_manager( dialog_manager: DialogManager ) -> void:
	self._dialog_manager = dialog_manager

func get_state() -> Dialog.State:
	return self._state

# Returns true while the dialog is open or opening.
func is_open() -> bool:
	match self._state:
		State.OPENING:
			return true
		State.OPEN:
			return true
		State.CLOSING:
			return false
		State.CLOSED:
			return false
		State.UNINITIALISED:
			return false
	return false

# Returns true while the dialog can be interacted with.
func is_interactable() -> bool:
	return self.is_open()

# Lifecycle step: takes the dialog from uninitialised to closed. Runs before the dialog enters the tree.
func initialise() -> void:
	match self._state:
		State.UNINITIALISED:
			pass
		State.CLOSED:
			self._warn_unexpected_step( "initialise" )
		State.OPENING:
			self._warn_unexpected_step( "initialise" )
		State.OPEN:
			self._warn_unexpected_step( "initialise" )
		State.CLOSING:
			self._warn_unexpected_step( "initialise" )
		_:
			self._warn_unexpected_step( "initialise" )
	self.visible = false
	self._initialise()
	self._set_state( State.CLOSED )

# Lifecycle step: takes the dialog from closed to uninitialised. Runs after the dialog left the tree.
func shutdown() -> void:
	match self._state:
		State.CLOSED:
			pass
		State.UNINITIALISED:
			self._warn_unexpected_step( "shutdown" )
		State.OPENING:
			self._warn_unexpected_step( "shutdown" )
		State.OPEN:
			self._warn_unexpected_step( "shutdown" )
		State.CLOSING:
			self._warn_unexpected_step( "shutdown" )
		_:
			self._warn_unexpected_step( "shutdown" )
	self._shutdown()
	self._set_state( State.UNINITIALISED )

# Hook: the dialog is initialised, and is not in the tree yet.
func _initialise() -> void:
	pass

# Hook: the dialog is shut down, and is not in the tree anymore.
func _shutdown() -> void:
	pass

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

# Lifecycle step: the dialog started to open. Does nothing when it is opening or open already.
func opening() -> void:
	match self._state:
		State.CLOSED:
			pass
		State.CLOSING:
			pass
		State.OPENING:
			return
		State.OPEN:
			return
		State.UNINITIALISED:
			self._warn_unexpected_step( "opening" )
		_:
			self._warn_unexpected_step( "opening" )
	self._set_state( State.OPENING )
	self.on_opening.emit( self )

# Lifecycle step: the dialog is fully open. Does nothing when it is open already.
func opened() -> void:
	match self._state:
		State.OPENING:
			pass
		State.CLOSED:
			self._warn_unexpected_step( "opened" )
		State.OPEN:
			return
		State.CLOSING:
			self._warn_unexpected_step( "opened" )
		State.UNINITIALISED:
			self._warn_unexpected_step( "opened" )
		_:
			self._warn_unexpected_step( "opened" )
	self._set_state( State.OPEN )
	self.on_opened.emit( self )

# Lifecycle step: the dialog started to close. Does nothing when it is closing or closed already.
func closing() -> void:
	match self._state:
		State.OPEN:
			pass
		State.OPENING:
			pass
		State.CLOSED:
			return
		State.CLOSING:
			return
		State.UNINITIALISED:
			self._warn_unexpected_step( "closing" )
		_:
			self._warn_unexpected_step( "closing" )
	self._set_state( State.CLOSING )
	self.on_closing.emit( self )

# Lifecycle step: the dialog is fully closed. Does nothing when it is closed already.
func closed() -> void:
	match self._state:
		State.CLOSING:
			pass
		State.CLOSED:
			return
		State.OPENING:
			self._warn_unexpected_step( "closed" )
		State.OPEN:
			self._warn_unexpected_step( "closed" )
		State.UNINITIALISED:
			self._warn_unexpected_step( "closed" )
		_:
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

# Returns what the dialog wants when all dialogs are asked to close.
func get_auto_close() -> Dialog.AutoClose:
	return AutoClose.KEEP
