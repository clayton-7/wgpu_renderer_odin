package main

import lmath "core:math/linalg"
import "vendor:box3d"

TIME_STEP :: 1.0 / 60.0
SUB_STEP_COUNT :: 4
MAX_STEPS_PER_FRAME :: 5

// TODO: move to src/types.odin
@(private="file") PhysicObjState :: struct {
	body_id:  box3d.BodyId,
	shape_id: box3d.ShapeId,
	obj_id:   id_t,

	prev_position: vec3,
	prev_rotation: quat,
}

@(private="file") world_id: box3d.WorldId
@(private="file") phys_objs: [dynamic]PhysicObjState
@(private="file") physics_accumulator := 0.0
@(private="file") physics_steps := 0

physics_init :: proc() {
	// TODO: move to src/types.odin
	reserve(&phys_objs, 1024)
	world_def := box3d.DefaultWorldDef()
	world_def.gravity = { 0, -9.8, 0 }
	world_id = box3d.CreateWorld(world_def)
}

physics_destroy :: proc() {
	for ids in phys_objs {
		shape_id := cast(^box3d.ShapeId) box3d.Body_GetUserData(ids.body_id)
		free(shape_id)
	}
	box3d.DestroyWorld(world_id)
	delete(phys_objs)
}

physics_update :: proc(delta_time: f64) {
	// kinematics
	for &ids in phys_objs {
		if box3d.Body_GetType(ids.body_id) != .kinematicBody do continue

		obj := get_game_obj(ids.obj_id)
		if obj == nil do continue

		target := box3d.WorldTransform{ p = obj.position.xyz, q = lmath.normalize(obj.rotation) }
		box3d.Body_SetTargetTransform(ids.body_id, target, TIME_STEP, true)
	}

	physics_accumulator += min(delta_time, 0.25)
	physics_steps = 0

	// steps
	for physics_accumulator >= TIME_STEP && physics_steps < MAX_STEPS_PER_FRAME {
		game_physics_update()

		for &ids in phys_objs {
			if box3d.Body_GetType(ids.body_id) != .dynamicBody do continue

			previous := box3d.Body_GetTransform(ids.body_id)
			ids.prev_position = previous.p.xyz
			ids.prev_rotation = previous.q
		}

		box3d.World_Step(world_id, TIME_STEP, SUB_STEP_COUNT)

		physics_accumulator -= TIME_STEP
		physics_steps += 1
	}

	if physics_steps >= MAX_STEPS_PER_FRAME do physics_accumulator = 0.0
	alpha := f32(physics_accumulator / TIME_STEP)

	// dynamics
	for &ids in phys_objs {
		if box3d.Body_GetType(ids.body_id) != .dynamicBody do continue

		obj := get_game_obj(ids.obj_id)
		if obj == nil do continue

		current := box3d.Body_GetTransform(ids.body_id)
		obj.position = ids.prev_position * (1.0 - alpha) + current.p.xyz * alpha

		set_rotation_quat(obj.id, current.q)
	}
}

create_box_collider :: proc(
	obj_id: id_t,
	body_type: box3d.BodyType = .staticBody,
	shape: ^box3d.ShapeDef = nil,
	size: vec3 = vec3_one,
	loc := #caller_location
) -> (box3d.BodyId, box3d.ShapeId) {
	obj := get_game_obj(obj_id, loc=loc)
	if obj == nil do return {}, {}

	body_def := box3d.DefaultBodyDef()
	body_def.position = obj.position.xyz
	body_def.rotation = obj.rotation
	body_def.type = body_type
	body_user_data := new(box3d.ShapeId)
	body_def.userData = body_user_data

	hull_size := obj.scale
	if size.x != 1 || size.y != 1 || size.z != 1 do hull_size = size

	box_hull := box3d.MakeBoxHull(hull_size.x, hull_size.y, hull_size.z)
	shape_def: box3d.ShapeDef
	if shape == nil {
		shape_def = box3d.DefaultShapeDef()
	} else {
		shape_def = shape^
	}

	body_id := box3d.CreateBody(world_id, body_def)
	shape_id := box3d.CreateHullShape(body_id, shape_def, &box_hull.base)
	body_user_data^ = shape_id

	append(&phys_objs, {
		obj_id = obj.id,
		body_id = body_id,
		shape_id = shape_id,
		prev_position = obj.position,
		prev_rotation = obj.rotation,
	})

	return body_id, shape_id
}

physics_is_player_on_ground :: proc(body_id: box3d.BodyId) -> bool {
	contacts := make(
		[]box3d.ContactData,
		box3d.Body_GetContactCapacity(body_id),
		allocator = context.temp_allocator
	)
	count := box3d.Body_GetContactData(body_id, raw_data(contacts), i32(len(contacts)))
	grounded := false

	for i in 0 ..< count {
		data := contacts[i]
		for j in 0 ..< data.manifoldCount {
			manifold := data.manifolds[j]

			up_dot := manifold.normal.y
			shape_id := cast(^box3d.ShapeId) box3d.Body_GetUserData(body_id)

			if data.shapeIdA == shape_id^ {
				up_dot = -manifold.normal.y // player is A, flip A to B normal
			} else if data.shapeIdB == shape_id^ {
				up_dot = manifold.normal.y  // player is B, normal points toward player
			} else {
				continue // this contact doesn't involve the player
			}

			grounded = up_dot > 0.7
		}
	}

	return grounded
}
