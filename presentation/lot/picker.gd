class_name Picker
extends RefCounted
## Descobre o que está sob o mouse sem física: raio contra caixas e o chão.


## {"type": "resident"|"object", "uid"}, {"type": "floor", "cell"} ou {}.
static func pick(camera: Camera3D, screen: Vector2, lot_view: LotView, residents: Array[ResidentView],
		lot: LotState, pets: Array[PetView] = []) -> Dictionary:
	var origin: Vector3 = camera.project_ray_origin(screen)
	var direction: Vector3 = camera.project_ray_normal(screen)
	var result: Dictionary = {}
	var best: float = INF
	for view: ResidentView in residents:
		var hit: Variant = view.click_box().intersects_ray(origin, direction)
		if hit != null and origin.distance_to(hit as Vector3) < best:
			best = origin.distance_to(hit as Vector3)
			result = {"type": "resident", "uid": view.uid}
	for view: PetView in pets:
		var hit: Variant = view.click_box().intersects_ray(origin, direction)
		if hit != null and origin.distance_to(hit as Vector3) < best:
			best = origin.distance_to(hit as Vector3)
			result = {"type": "pet", "uid": view.uid}
	for uid: int in lot_view.object_views:
		var view: ObjectView = lot_view.object_views[uid]
		if not lot_view.is_shown(uid) or (not lot.objects[uid].blocks and view.bounds().size.y < 0.04):
			continue  # tapetes contam como chão
		var inverse: Transform3D = view.transform.affine_inverse()
		var local_origin: Vector3 = inverse * origin
		var hit: Variant = view.bounds().intersects_ray(local_origin, inverse.basis * direction)
		if hit != null and local_origin.distance_to(hit as Vector3) < best:
			best = local_origin.distance_to(hit as Vector3)
			result = {"type": "object", "uid": uid}
	if not result.is_empty() or is_zero_approx(direction.y):
		return result
	var distance: float = (lot_view.level * LotGrid.FLOOR_HEIGHT - origin.y) / direction.y
	if distance <= 0.0:
		return {}
	var point: Vector3 = lot.grid.view_to_flat(origin + direction * distance, lot_view.level)
	var cell: Vector2i = lot.grid.world_to_cell(point)
	return {"type": "floor", "cell": cell} if lot.grid.in_bounds(cell) else {}


## Parede sob o ponto: {"edge", "side" (face virada para a câmera)} ou {}.
static func pick_wall(camera: Camera3D, screen: Vector2, lot_view: LotView) -> Dictionary:
	var origin: Vector3 = camera.project_ray_origin(screen)
	var direction: Vector3 = camera.project_ray_normal(screen)
	var best: float = INF
	var found: WallView = null
	for edge: Vector3i in lot_view.wall_views:
		var view: WallView = lot_view.wall_views[edge]
		# Só as paredes do andar que está à vista.
		if lot_view.built_lot.grid.level_of(Vector2i(edge.x, edge.y)) != lot_view.level:
			continue
		var inverse: Transform3D = view.transform.affine_inverse()
		var local_origin: Vector3 = inverse * origin
		var hit: Variant = view.bounds().intersects_ray(local_origin, inverse.basis * direction)
		if hit != null and local_origin.distance_to(hit as Vector3) < best:
			best = local_origin.distance_to(hit as Vector3)
			found = view
	if found == null:
		return {}
	return {"edge": found.edge, "side": side_facing(found.edge,
			lot_view.built_lot.grid.view_to_flat(camera.global_position, lot_view.level))}


static func side_facing(edge: Vector3i, from: Vector3) -> String:
	var center: Vector2 = LotEdges.center(edge)
	var before: bool = from.z < center.y if edge.z == LotEdges.HORIZONTAL else from.x < center.x
	return LotEdges.SIDE_A if before else LotEdges.SIDE_B
