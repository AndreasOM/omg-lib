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
		self._open_closed_dialog( d, duration )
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

# Opens the dialog when it is closed. Does nothing in every other state.
func _open_closed_dialog( dialog: Dialog, duration: float ) -> void:
	match dialog.get_state():
		Dialog.State.CLOSED:
			dialog.open( duration )
		Dialog.State.CLOSING:
			pass
		Dialog.State.OPENING:
			pass
		Dialog.State.OPEN:
			pass
		Dialog.State.UNINITIALISED:
			pass
		_:
			pass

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
		Dialog.Layer.NORMAL:
			return self.dialog_container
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
	var offer: Callable = self._offer_request_to_child.bind( request )
	var result: ChildWalker.Result = ChildWalker.walk( container, ChildWalker.Direction.BACKWARD, offer )
	match result:
		ChildWalker.Result.STOPPED:
			return true
		ChildWalker.Result.COMPLETED:
			return false
		ChildWalker.Result.GAVE_UP:
			return false
		_:
			return false

# Offers the request to the child when it is a dialog. Stops the walk when the dialog took it.
func _offer_request_to_child( child: Node, request: DialogManager.Request ) -> ChildWalker.Next:
	var dialog: Dialog = child as Dialog
	if dialog == null:
		return ChildWalker.Next.CONTINUE
	if self._offer_request_to_dialog( dialog, request ):
		return ChildWalker.Next.STOP
	return ChildWalker.Next.CONTINUE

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
	var result: ChildWalker.Result = ChildWalker.walk( container, ChildWalker.Direction.BACKWARD, self._stop_at_auto_close_refuser )
	match result:
		ChildWalker.Result.STOPPED:
			return true
		ChildWalker.Result.COMPLETED:
			return false
		ChildWalker.Result.GAVE_UP:
			return false
		_:
			return false

# Stops the walk when the child is a dialog that refuses the auto close.
func _stop_at_auto_close_refuser( child: Node ) -> ChildWalker.Next:
	var dialog: Dialog = child as Dialog
	if dialog == null:
		return ChildWalker.Next.CONTINUE
	var answer: Dialog.AutoClose = self._get_auto_close_of_dialog( dialog )
	match answer:
		Dialog.AutoClose.REFUSE:
			return ChildWalker.Next.STOP
		Dialog.AutoClose.CLOSE:
			return ChildWalker.Next.CONTINUE
		Dialog.AutoClose.KEEP:
			return ChildWalker.Next.CONTINUE
		_:
			return ChildWalker.Next.CONTINUE

# Closes the dialogs of the container that agree to be closed, last child first.
func _auto_close_in_container( container: MarginContainer, duration: float ) -> void:
	var close: Callable = self._auto_close_child.bind( duration )
	ChildWalker.walk( container, ChildWalker.Direction.BACKWARD, close )

# Closes the child when it is a dialog that agrees to be closed.
func _auto_close_child( child: Node, duration: float ) -> ChildWalker.Next:
	var dialog: Dialog = child as Dialog
	if dialog == null:
		return ChildWalker.Next.CONTINUE
	var answer: Dialog.AutoClose = self._get_auto_close_of_dialog( dialog )
	match answer:
		Dialog.AutoClose.CLOSE:
			dialog.close( duration )
		Dialog.AutoClose.KEEP:
			pass
		Dialog.AutoClose.REFUSE:
			pass
		_:
			pass
	return ChildWalker.Next.CONTINUE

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

# Hook: a dialog is fully closed. Unless it is kept when closed, it is removed, shut down and freed right after.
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
	match dialog.lifetime:
		Dialog.Lifetime.FREED_WHEN_CLOSED:
			self._free_dialog( dialog )
		Dialog.Lifetime.KEPT_WHEN_CLOSED:
			pass
		_:
			pass

# Removes the dialog from the manager and the tree, shuts it down and frees it.
func _free_dialog( dialog: Dialog ) -> void:
	self._dialogs.erase( dialog.id )
	dialog.get_parent().remove_child( dialog )
	dialog.shutdown()
	dialog.queue_free()
