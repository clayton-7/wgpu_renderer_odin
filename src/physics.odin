package main

import lmath "core:math/linalg"
import "vendor:box3d"

TIME_STEP:	f32: 1.0 / 60.0
SUB_STEP_COUNT: i32: 4

@(private="file") ObjIds :: struct {
	body_id:  box3d.BodyId,
	shape_id: box3d.ShapeId,
	obj_id:   id_t,
}

@(private="file") world_id: box3d.WorldId
@(private="file") obj_ids: [dynamic]ObjIds

physics_init :: proc() {
	reserve(&obj_ids, 1024)
	world_def := box3d.DefaultWorldDef()
	world_def.gravity = { 0, -9.8, 0 }
	world_id = box3d.CreateWorld(world_def)
}

physics_destroy :: proc() {
	for ids in obj_ids {
		shape_id := cast(^box3d.ShapeId) box3d.Body_GetUserData(ids.body_id)
		free(shape_id)
	}
	box3d.DestroyWorld(world_id)
	delete(obj_ids)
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

	append(&obj_ids, {
		obj_id = obj.id,
		body_id = body_id,
		shape_id = shape_id
	})

	return body_id, shape_id
}

physics_update :: proc() {
	box3d.World_Step(world_id, TIME_STEP, SUB_STEP_COUNT)

	for ids in obj_ids {
		obj := get_game_obj(ids.obj_id)

		if obj == nil do continue
		body_type := box3d.Body_GetType(ids.body_id)

		#partial switch body_type {
		case .dynamicBody:
			transform := box3d.Body_GetTransform(ids.body_id)
			obj.position = transform.p.xyz
			set_rotation_quat(obj.id, transform.q)

		case .kinematicBody:
			target := box3d.WorldTransform{ p = obj.position.xyz, q = lmath.normalize(obj.rotation) }
			box3d.Body_SetTargetTransform(ids.body_id, target, TIME_STEP, true)
		}
	}
}

physics_is_player_on_ground :: proc(body_id: box3d.BodyId) -> bool {
	contacts := make(
		[]box3d.ContactData,
		box3d.Body_GetContactCapacity(body_id),
		allocator = context.temp_allocator
	)
	count := box3d.Body_GetContactData(body_id, raw_data(contacts), i32(len(contacts)))

	grounded := false
	for i in 0..<count {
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
