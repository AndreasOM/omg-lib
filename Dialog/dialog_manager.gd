class_name DialogManager
extends Node

enum Request {
	CANCEL,
	CONFIRM,
}

@export var dialog_container: MarginContainer = null
@export var front_dialog_container: MarginContainer = null

var _dialog_scenes: Dictionary[ int, PackedScene ] = {}
var _dialogs: Dictionary[ int, Dialog ] = {}

func _ready() -> void:
	for c in dialog_container.get_children():
		c.get_parent().remove_child( c )
		c.queue_free()

func preload_dialog( id: int, path: String ) -> bool:
	var ds = ResourceLoader.load( path ) as PackedScene
	if ds == null:
		print_rich("[color=red][DialogManager] Failed to load %d -> %s" % [ id, path ] )
		return false
	
	self.register_dialog_scene( id, ds )

	return true

# Registers an already loaded scene as the scene of the dialog id.
func register_dialog_scene( id: int, scene: PackedScene ) -> void:
	if scene == null:
		push_error( "[DialogManager] No scene given for dialog %d" % [ id ] )
		return
	if self._dialog_scenes.has( id ):
		push_warning( "[DialogManager] Scene for dialog %d was already registered, replacing it" % [ id ] )
	self._dialog_scenes[ id ] = scene

func open_dialog( id: int, duration: float ) -> Dialog:
		
	var d = self._dialogs.get( id, null )
	if d != null:
		return d

	if !self._dialog_scenes.has( id ):
		return null
		
	var ps: PackedScene = self._dialog_scenes.get( id, null )
	d = ps.instantiate() as Dialog
	d.id = id
	d.set_dialog_manager( self )
	d.on_opening.connect( self._on_dialog_opening )
	d.on_opened.connect( self._on_dialog_opened )
	d.on_closing.connect( self._on_dialog_closing )
	d.on_closed.connect( self._on_dialog_closed )
	var on_state_changed: Callable = self._on_dialog_state_changed.bind( d )
	d.state_changed.connect( on_state_changed )
	self._setup_dialog( d )
	self._dialogs[ id ] = d
	d.initialise()
	var container: MarginContainer = self._container_for_dialog( d )
	container.add_child( d )
	d.open( duration )
		
	return d

func close_dialog( id: int, duration: float ) -> void:
	var d = self._dialogs.get( id, null )
	if d == null:
		return
		
	d.close( duration )

# Returns true while an instance of the dialog exists.
func has_dialog( id: int ) -> bool:
	return self._dialogs.has( id )

# Returns true while the dialog is fully open or closing.
func is_dialog_open( id: int ) -> bool:
	var d: Dialog = self._dialogs.get( id, null )
	if d == null:
		return false
	match d.get_state():
		Dialog.State.OPEN:
			return true
		Dialog.State.CLOSING:
			return true
		Dialog.State.CLOSED:
			return false
		Dialog.State.OPENING:
			return false
		Dialog.State.UNINITIALISED:
			return false
		_:
			return false

# Returns the container for the layer of the dialog.
func _container_for_dialog( dialog: Dialog ) -> MarginContainer:
	match dialog.layer:
		Dialog.Layer.FRONT:
			if self.front_dialog_container == null:
				push_error( "[DialogManager] No front dialog container for %d, using the dialog container" % [ dialog.id ] )
				return self.dialog_container
			return self.front_dialog_container
		_:
			return self.dialog_container

# Opens the dialog when it is closed or closing, closes it when it is open or opening.
func toggle_dialog( id: int, duration: float ) -> void:
	var d: Dialog = self._dialogs.get( id, null )
	if d == null:
		self.open_dialog( id, duration )
		return
	match d.get_state():
		Dialog.State.CLOSED:
			d.open( duration )
		Dialog.State.CLOSING:
			d.open( duration )
		Dialog.State.OPENING:
			d.close( duration )
		Dialog.State.OPEN:
			d.close( duration )
		Dialog.State.UNINITIALISED:
			d.open( duration )
		_:
			pass

# Offers a cancel request to the dialogs, front to back. Returns true when a dialog took it.
func cancel_dialogs() -> bool:
	return self._offer_request( Request.CANCEL )

# Offers a confirm request to the dialogs, front to back. Returns true when a dialog took it.
func confirm_dialogs() -> bool:
	return self._offer_request( Request.CONFIRM )

# Closes every dialog that agrees to be closed, unless a dialog refuses.
# Returns false when a dialog refused, then no dialog is closed.
func auto_close_dialogs( duration: float ) -> bool:
	if self.front_dialog_container != null:
		if self._has_auto_close_refuser( self.front_dialog_container ):
			return false
	if self._has_auto_close_refuser( self.dialog_container ):
		return false
	if self.front_dialog_container != null:
		self._auto_close_in_container( self.front_dialog_container, duration )
	self._auto_close_in_container( self.dialog_container, duration )
	return true

# Offers the request to the dialogs, front container first. Stops at the first dialog that takes it.
func _offer_request( request: DialogManager.Request ) -> bool:
	if self.front_dialog_container != null:
		if self._offer_request_in_container( self.front_dialog_container, request ):
			return true
	return self._offer_request_in_container( self.dialog_container, request )

# Offers the request to the dialogs of the container, last child first.
# Stops at the first dialog that takes it.
func _offer_request_in_container( container: MarginContainer, request: DialogManager.Request ) -> bool:
	var d: Dialog = self._find_last_dialog( container )
	while d != null:
		var before: Dialog = self._find_dialog_before( container, d )
		if self._offer_request_to_dialog( d, request ):
			return true
		if d.get_parent() == container:
			d = self._find_dialog_before( container, d )
			continue
		# The dialog removed itself while it was asked.
		if before == null:
			return false
		if before.get_parent() != container:
			return false
		d = before
	return false

# Offers the request to the dialog. Returns true when the dialog took it.
# A dialog that is not interactable is not asked.
func _offer_request_to_dialog( dialog: Dialog, request: DialogManager.Request ) -> bool:
	if !dialog.is_interactable():
		return false
	match request:
		Request.CANCEL:
			return dialog.cancel()
		Request.CONFIRM:
			return dialog.confirm()
		_:
			return false

# Returns what the dialog answers to an auto close. Dialogs that are not opening or open are kept.
func _get_auto_close_of_dialog( dialog: Dialog ) -> Dialog.AutoClose:
	match dialog.get_state():
		Dialog.State.OPENING:
			return dialog.get_auto_close()
		Dialog.State.OPEN:
			return dialog.get_auto_close()
		Dialog.State.CLOSING:
			return Dialog.AutoClose.KEEP
		Dialog.State.CLOSED:
			return Dialog.AutoClose.KEEP
		Dialog.State.UNINITIALISED:
			return Dialog.AutoClose.KEEP
		_:
			return Dialog.AutoClose.KEEP

# Returns true when a dialog of the container refuses the auto close.
func _has_auto_close_refuser( container: MarginContainer ) -> bool:
	var d: Dialog = self._find_last_dialog( container )
	while d != null:
		var answer: Dialog.AutoClose = self._get_auto_close_of_dialog( d )
		match answer:
			Dialog.AutoClose.REFUSE:
				return true
			Dialog.AutoClose.CLOSE:
				pass
			Dialog.AutoClose.KEEP:
				pass
			_:
				pass
		d = self._find_dialog_before( container, d )
	return false

# Closes the dialogs of the container that agree to be closed, last child first.
func _auto_close_in_container( container: MarginContainer, duration: float ) -> void:
	var d: Dialog = self._find_last_dialog( container )
	while d != null:
		var before: Dialog = self._find_dialog_before( container, d )
		var answer: Dialog.AutoClose = self._get_auto_close_of_dialog( d )
		match answer:
			Dialog.AutoClose.CLOSE:
				d.close( duration )
			Dialog.AutoClose.KEEP:
				pass
			Dialog.AutoClose.REFUSE:
				pass
			_:
				pass
		if d.get_parent() == container:
			d = self._find_dialog_before( container, d )
			continue
		# The dialog was removed while it closed.
		if before == null:
			return
		if before.get_parent() == container:
			d = before
			continue
		# The dialog before it is gone as well. Starts again, dialogs that are closing already are skipped.
		d = self._find_last_dialog( container )

# Returns the last dialog of the container, null when it has none.
func _find_last_dialog( container: MarginContainer ) -> Dialog:
	var count: int = container.get_child_count()
	if count == 0:
		return null
	return self._find_dialog_at_or_before( container, count - 1 )

# Returns the nearest dialog before the given one in the container, null when there is none.
func _find_dialog_before( container: MarginContainer, dialog: Dialog ) -> Dialog:
	if dialog.get_parent() != container:
		return null
	var index: int = dialog.get_index()
	if index == 0:
		return null
	return self._find_dialog_at_or_before( container, index - 1 )

# Returns the nearest dialog at or before the index, null when there is none.
func _find_dialog_at_or_before( container: MarginContainer, index: int ) -> Dialog:
	var i: int = index
	while i >= 0:
		var d: Dialog = container.get_child( i ) as Dialog
		if d != null:
			return d
		i -= 1
	return null

func find_dialog( id: int ) -> Dialog:
	return self._dialogs.get( id, null )

# Hook: a new dialog instance got its id and manager, and is not initialised and not in the tree yet.
func _setup_dialog( _dialog: Dialog ) -> void:
	pass

# Hook: a dialog started to open.
func _dialog_opening( _dialog: Dialog ) -> void:
	pass

# Hook: a dialog is fully open.
func _dialog_opened( _dialog: Dialog ) -> void:
	pass

# Hook: a dialog started to close.
func _dialog_closing( _dialog: Dialog ) -> void:
	pass

# Hook: a dialog is fully closed, and is removed, shut down and freed right after.
func _dialog_closed( _dialog: Dialog ) -> void:
	pass

# Hook: a dialog changed its state.
func _dialog_state_changed( _dialog: Dialog, _new_state: Dialog.State, _old_state: Dialog.State ) -> void:
	pass

func _on_dialog_opening( dialog: Dialog ) -> void:
	self._dialog_opening( dialog )

func _on_dialog_opened( dialog: Dialog ) -> void:
	self._dialog_opened( dialog )

func _on_dialog_closing( dialog: Dialog ) -> void:
	self._dialog_closing( dialog )

func _on_dialog_state_changed( new_state: Dialog.State, old_state: Dialog.State, dialog: Dialog ) -> void:
	self._dialog_state_changed( dialog, new_state, old_state )

func _on_dialog_closed( dialog: Dialog ) -> void:
	self._dialog_closed( dialog )
	self._dialogs.erase( dialog.id )
	dialog.get_parent().remove_child( dialog )
	dialog.shutdown()
	dialog.queue_free()
