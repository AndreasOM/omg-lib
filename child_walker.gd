class_name ChildWalker

enum Direction {
	FORWARD,
	BACKWARD,
}

enum Next {
	CONTINUE,
	STOP,
}

enum Result {
	COMPLETED,
	STOPPED,
	GAVE_UP,
}

const VISIT_LIMIT_FACTOR: int = 5
const VISIT_LIMIT_MINIMUM: int = 100

# Calls visit for every child of the parent, once each.
# Always takes the first child in the given direction that was not visited yet.
# Children may come and go while it walks.
# Gives up when it visited far more children than the parent had at the start.
# Returns whether the walk reached the end, a visit stopped it, or it gave up.
static func walk( parent: Node, direction: ChildWalker.Direction, visit: Callable ) -> ChildWalker.Result:
	var visited_ids: Dictionary[ int, bool ] = {}
	var start_count: int = parent.get_child_count()
	var visit_limit: int = ChildWalker._visit_limit_for_count( start_count )
	var visit_count: int = 0
	while true:
		if !is_instance_valid( parent ):
			return Result.COMPLETED
		var child: Node = ChildWalker._find_first_unvisited_child( parent, direction, visited_ids )
		if child == null:
			return Result.COMPLETED
		if visit_count >= visit_limit:
			push_error( "[ChildWalker] Gave up after %d visits, parent had %d children at the start" % [ visit_count, start_count ] )
			return Result.GAVE_UP
		visit_count += 1
		var id: int = child.get_instance_id()
		visited_ids[ id ] = true
		var next: ChildWalker.Next = visit.call( child )
		match next:
			Next.CONTINUE:
				pass
			Next.STOP:
				return Result.STOPPED
	return Result.COMPLETED

# Returns how many visits a walk over a parent with count children may take before it gives up.
static func _visit_limit_for_count( count: int ) -> int:
	var scaled: int = count * ChildWalker.VISIT_LIMIT_FACTOR
	return maxi( scaled, ChildWalker.VISIT_LIMIT_MINIMUM )

# Returns the first child in the given direction that was not visited yet, null when there is none.
static func _find_first_unvisited_child( parent: Node, direction: ChildWalker.Direction, visited_ids: Dictionary[ int, bool ] ) -> Node:
	var count: int = parent.get_child_count()
	var step: int = 0
	while step < count:
		var index: int = ChildWalker._index_for_step( step, count, direction )
		var child: Node = parent.get_child( index )
		var id: int = child.get_instance_id()
		if !visited_ids.has( id ):
			return child
		step += 1
	return null

# Returns the child index of the given step of a walk over count children in the given direction.
static func _index_for_step( step: int, count: int, direction: ChildWalker.Direction ) -> int:
	match direction:
		Direction.FORWARD:
			return step
		Direction.BACKWARD:
			return count - 1 - step
	return step
