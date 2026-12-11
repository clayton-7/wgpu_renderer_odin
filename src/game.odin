package main

import lmath "core:math/linalg"

import "core:fmt"
import "vendor:sdl3"
import "vendor:box3d"

PLAYER_MAX_SPEED :: 6
JUMP_SPEED :: 5
MOUSE_SPEED :: 0.5

crosshair: ^GameObject
rotate_cube: ^GameObject
cam: ^GameObject
box_rot_btn: ^GameObject
font: ^GameObject
fps_txt: ^GameObject
ground: ^GameObject
player: ^GameObject
player_collider_id: box3d.BodyId
player_shape_id: box3d.ShapeId

cam_speed: f32 = 12.0
cube_speed: f32 = 1
cam_euler: vec3

game_init :: proc(camera: ^GameObject) {
	cam = camera
	cam.position.z = -12
	cam_euler = get_rotation_euler(cam.id)
	window_enable_cursor(false)

	mat := Material{
		diffuse_filepath = "assets/models/c.png",
		normal_filepath = "assets/models/cn.png",
		normal_strength = 1.0,
		texture_tilling = 2,
	}

	mat.diffuse_filepath = "assets/models/brick.jpg"
	mat.normal_filepath = "assets/models/brick_normal.jpg"

	rotate_cube = new_object("assets/models/cube.gltf", mat)
	rotate_cube.position.x = 3
	rotate_cube.position.y = 5
	create_box_collider(rotate_cube.id, .kinematicBody)

	mat.diffuse_filepath = "assets/models/c.png"
	mat.normal_filepath = "assets/models/cn.png"
	mat.texture_tilling = 350

	ground = new_object("assets/models/cube.gltf", mat)
	ground.scale.xz = 100
	ground.scale.y = 0.100
	ground.position.y = -2
	create_box_collider(ground.id)

	light := new_light_obj(.Directional, { 1, 1, 1, 1 })
	set_rotation_euler(light.id, { 45, 0, 0 })

	box_rot_btn = gui_create_quad("assets/btn/normal/Play@4x.png", proc(event: GuiEvent) {
		g := get_gui(event.id)

		if event.hovering {
			set_texture(event.id, "assets/btn/hover/Play@4x.png")
			g.color.rg = 0.7
			g.color.b = 1.0
		} else {
			set_texture(event.id, "assets/btn/normal/Play@4x.png")
			g.color.rgb = 1
		}
		if event.pressed {
			cube_speed += 3
		}
	})

	box_rot_btn.scale.z = 0.3
	box_rot_btn.position.x = -WIN_SIZE.x + box_rot_btn.scale.x
	box_rot_btn.position.y = WIN_SIZE.y - box_rot_btn.scale.y / 1.5

	fps_btn := gui_create_quad("assets/btn/normal/Play@4x.png", proc(event: GuiEvent) {
		g := get_gui(event.id)

		if event.hovering {
			set_texture(event.id, "assets/btn/hover/MediumArrow-Right@4x.png")
			g.color.rb = 0.7
			g.color.g = 1.0
		} else {
			set_texture(event.id, "assets/btn/normal/Play@4x.png")
			g.color.rgb = 1
		}

		fps_lock = !event.toggle
	})

	fps_btn.scale.z = 0.3
	fps_btn.position.x = -WIN_SIZE.x + fps_btn.scale.x / 2.7
	fps_btn.position.y = WIN_SIZE.y - fps_btn.scale.y / 1.5

	fps_bg := gui_create_quad(color = vec4{ 0, 0, 0, 0.75 })
	fps_bg.scale.x = 360
	fps_bg.scale.y = 32
	fps_bg.position.x = -WIN_SIZE.x + fps_bg.scale.x + 6
	fps_bg.position.y = WIN_SIZE.y - 35
	gui_set_render_index(fps_bg.id, 1)

	font = new_font_atlas("assets/fonts/JetBrainsMono-Regular.ttf", 0, 70)
	fps_txt = new_text(font.id, "")
	fps_txt.position.x = -330
	fps_txt.position.y = -20
	gui_set_render_index(fps_txt.id, 2)

	set_parent(fps_bg.id, fps_txt.id)

	player = new_object("assets/models/cube.gltf")
	player.position = { 2.5, -1.0, -3.5 }
	player_collider_id, player_shape_id = create_box_collider(player.id, .dynamicBody)
	box3d.Body_SetMotionLocks(player_collider_id, { angularX = true, angularY = true, angularZ = true })

	mat.diffuse_filepath = "assets/models/brick.jpg"
	mat.normal_filepath = "assets/models/brick_normal.jpg"
	mat.texture_tilling = 18

	wall_1 := new_object("assets/models/cube.gltf", mat)
	wall_1.position = { -3, 4.1, -2.5 }
	wall_1.rotation = vec3_to_quat({ 90, 0, 0 })
	wall_1.scale.yz = 6
	wall_1.scale.x = 0.2
	create_box_collider(wall_1.id, .staticBody)

	mat.texture_tilling = 160
	wall_2 := new_object("assets/models/cube.gltf", mat)
	wall_2.position = { 30, -57, -3 }
	wall_2.rotation = vec3_to_quat({ 90, 90, 0 })
	wall_2.scale.yz = 60
	wall_2.scale.x = 0.1
	create_box_collider(wall_2.id, .staticBody)
}

game_destroy :: proc() {}

game_update :: proc(dt: f64) {
	delta := f32(dt)
	rotate_delta := vec3_to_quat({ 45 * delta * cube_speed, 45 * delta * cube_speed, 0 })
	rotate_cube.rotation = rotate_delta * rotate_cube.rotation
	rotate_cube.position.x += 2 * delta

	camera_follow_player(delta)

	if is_key_pressed(sdl3.K_TAB) do window_toggle_cursor()
	if is_key_pressed(sdl3.K_ESCAPE) do app_quit()
	// move_free_look_camera(delta)

	@static time: f64
	time += dt

	if time > 0.1 {
		str := fmt.tprintf("FPS:%.2f (%.6f ms)", 1 / dt, dt * 1000)
		set_text(fps_txt.id, str)
		time = 0
	}
}

game_physics_update :: proc() {
	move_player()
}

game_input :: proc(event: sdl3.KeyboardEvent) {
}

game_scroll :: proc(value: vec2) {
	cam_speed += value.y * 0.1 * cam_speed
	cam_speed = max(0.005, cam_speed)
}

game_resize :: proc(size: vec2) {
	// DEBUG(size)
}

rotate_camera :: proc(dt: f32) {
	motion := window_get_relative_mouse_motion()
	rotate := motion * MOUSE_SPEED * 0.1

	cam_euler.xy += rotate.yx
	cam_euler.x = lmath.clamp(cam_euler.x, -90, 90)
	set_rotation_euler(cam.id, cam_euler)
}

move_free_look_camera :: proc(dt: f32) {
	if !is_cursor_enabled() do rotate_camera(dt)

	@static acc: f32
	@static last_dir: vec3
	cam_dir := vec3{}
	forward_dir := get_object_forward_dir(cam.id)
	right_dir := get_object_right_dir(cam.id)

	if is_key_holding(sdl3.Scancode.W) do cam_dir += forward_dir
	if is_key_holding(sdl3.Scancode.S) do cam_dir -= forward_dir
	if is_key_holding(sdl3.Scancode.A) do cam_dir -= right_dir
	if is_key_holding(sdl3.Scancode.D) do cam_dir += right_dir

	if is_key_holding(sdl3.Scancode.E) || is_key_holding(sdl3.K_SPACE) do cam_dir += vec3_up
	if is_key_holding(sdl3.Scancode.Q) || is_key_holding(sdl3.K_LCTRL) do cam_dir -= vec3_up

	if lmath.dot(cam_dir, cam_dir) > lmath.F32_EPSILON {
		last_dir = cam_dir
		acc += 5 * dt
	} else {
		acc -= 6 * dt
		acc = max(acc, 0.0)
		cam_dir = last_dir
	}

	if lmath.dot(cam_dir, cam_dir) > lmath.F32_EPSILON {
		cam_dir = lmath.normalize(cam_dir)

		if is_key_holding(sdl3.K_LCTRL) {
			cam_dir *= 3.0 * cam_speed * dt
		} else {
			cam_dir *= cam_speed * dt
		}

		acc = min(acc, 1.0)
		cam.position += cam_dir * acc
	}
}

move_player :: proc() {
	dir: vec3
	if !physics_is_player_on_ground(player_collider_id) do return

	if is_key_holding(sdl3.Scancode.A) do dir -= vec3_right
	if is_key_holding(sdl3.Scancode.D) do dir += vec3_right
	if is_key_pressed(sdl3.Scancode.SPACE) do dir += vec3_up * JUMP_SPEED

	if lmath.dot(dir, dir) <= lmath.F32_EPSILON do return
	vel := box3d.Body_GetLinearVelocity(player_collider_id) + dir.xyz

	if speed := lmath.length(vel.xz); speed > PLAYER_MAX_SPEED {
		vel.xz *= PLAYER_MAX_SPEED / speed
	}

	box3d.Body_SetLinearVelocity(player_collider_id, vel)
}

camera_follow_player :: proc(dt: f32) {
	target := player.position.xy
	target.y += 1.2 // cam yoffset
	cam.position.xy = lmath.lerp(cam.position.xy, target, 1 - lmath.exp(-10 * dt))
}
