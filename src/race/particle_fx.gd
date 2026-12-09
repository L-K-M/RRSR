class_name ParticleFx
extends Node2D
## All race particles in one batched canvas item. Cosmetic only: its seeded RNG and particles never feed
## back into the race simulation.

enum Kind { PUFF, BOOM, DEBRIS, DROPLET, STAIN }

const MAX_PARTICLES := 800
const ALPHA_STEPS := 8.0
const DUST_SPEED_REF := 260.0
const DUST_SLIDE_REF := 130.0
const LOOSE_SURFACES := ["dirt", "sand", "grass", "snow", "packed_snow"]
## Tints over the mid-grey puff sprite, so they are brighter than the dust should look: sunlit clouds read
## lighter than the ground they come from.
const DUST_COLORS := {
	"dirt": Color(1.3, 1.08, 0.82),
	"sand": Color(1.36, 1.24, 0.96),
	"grass": Color(1.12, 1.08, 0.84),
	"snow": Color(1.36, 1.38, 1.4),
	"packed_snow": Color(1.28, 1.32, 1.36),
}
const CONCRETE_DUST := Color("a9a49a")
const SMOKE := Color(0.16, 0.15, 0.15, 0.72)
const DEBRIS_DARK := Color(0.09, 0.085, 0.08, 0.95)
const DEBRIS_HOT := Color(0.95, 0.42, 0.12, 0.95)
const BLOOD := Color(0.62, 0.025, 0.045, 0.92)
const BLOOD_DARK := Color(0.32, 0.01, 0.02, 0.9)

class Particle:
	var kind := 0
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var life := 0.0
	var max_life := 1.0
	var size0 := 1.0
	var size1 := 1.0
	var color := Color.WHITE
	var drag := 1.0
	var rotation := 0.0
	var spin := 0.0

var particles: Array[Particle] = []
var rng := RandomNumberGenerator.new()
var active := true


func _init() -> void:
	rng.seed = 602210


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


static func loose(surface: String) -> bool:
	return surface in LOOSE_SURFACES


static func dust_color(surface: String) -> Color:
	return DUST_COLORS.get(surface, CONCRETE_DUST)


static func dust_intensity(forward: Vector2, velocity: Vector2) -> float:
	var speed := absf(velocity.dot(forward))
	var slide := absf(velocity.dot(forward.orthogonal()))
	var speed_k := clampf(speed / DUST_SPEED_REF, 0.0, 1.0)
	var slide_k := clampf(slide / DUST_SLIDE_REF, 0.0, 1.0)
	return clampf(speed_k * 0.75 + slide_k * 0.65, 0.0, 1.0)


func spawn(kind: int, pos: Vector2, vel: Vector2, life: float, size0: float, size1: float, color: Color, drag := 1.2) -> void:
	if not active or life <= 0.0:
		return
	if particles.size() >= MAX_PARTICLES:
		particles.remove_at(0)
	var p := Particle.new()
	p.kind = kind
	p.pos = pos
	p.vel = vel
	p.life = life
	p.max_life = life
	p.size0 = size0
	p.size1 = size1
	p.color = color
	p.drag = drag
	p.rotation = rng.randf() * TAU
	p.spin = rng.randf_range(-1.2, 1.2)
	particles.append(p)


func step(dt: float) -> void:
	if not active:
		return
	for i in range(particles.size() - 1, -1, -1):
		var p := particles[i]
		p.life -= dt
		if p.life <= 0.0:
			particles.remove_at(i)
			continue
		p.pos += p.vel * dt
		p.vel *= exp(-p.drag * dt)
		p.rotation += p.spin * dt
	queue_redraw()


func clear() -> void:
	particles.clear()
	queue_redraw()


## Dust from both rear wheels. Speed governs the base quantity; sideways sliding makes each cloud larger
## and thicker, so a drifting pack leaves a solid wall.
func dust(pos: Vector2, forward: Vector2, velocity: Vector2, car_size: Vector2, surface: String) -> void:
	if not loose(surface):
		return
	var slide := absf(velocity.dot(forward.orthogonal()))
	var slide_k := clampf(slide / DUST_SLIDE_REF, 0.0, 1.0)
	var intensity := dust_intensity(forward, velocity)
	if intensity <= 0.05:
		return
	var color: Color = dust_color(surface)
	color.a = rng.randf_range(0.62, 0.8)
	var side := forward.orthogonal()
	var rear := pos - forward * car_size.y * 0.48
	for sign_side in [-1.0, 1.0]:
		var count: int = 1 + (1 if rng.randf() < intensity else 0) + (1 if rng.randf() < slide_k else 0)
		for n in count:
			var origin: Vector2 = rear + side * car_size.x * 0.32 * float(sign_side)
			origin += forward * rng.randf_range(-2.0, 2.0) + side * rng.randf_range(-1.5, 1.5)
			var drift := velocity * rng.randf_range(0.3, 0.52)
			drift += -forward * rng.randf_range(6.0, 22.0) + side * rng.randf_range(-18.0, 18.0)
			var life := rng.randf_range(1.5, 2.55) + intensity * 0.4
			var size0 := rng.randf_range(4.5, 7.5) * (0.75 + intensity * 0.65)
			var size1 := size0 * rng.randf_range(3.2, 4.4) + slide_k * 8.0
			spawn(Kind.PUFF, origin, drift, life, size0, size1, color, rng.randf_range(1.05, 1.6))


## Damage smoke and rocket trails.
func puff(pos: Vector2, color: Color) -> void:
	var vel := Vector2(rng.randf_range(-9.0, 9.0), rng.randf_range(-9.0, 9.0))
	spawn(Kind.PUFF, pos, vel, rng.randf_range(0.65, 1.15), rng.randf_range(4.0, 6.5), rng.randf_range(12.0, 18.0), color, 1.3)


## A wide burst on loose ground, used when a jump lands.
func landing(pos: Vector2, velocity: Vector2, surface: String) -> void:
	if loose(surface):
		burst_dust(pos, velocity, surface, 1.25)


## A hard wall hit: surface-coloured dust. The fragments come from impact_debris, drawn over the cars.
func impact(pos: Vector2, normal: Vector2, strength: float, surface: String) -> void:
	var color := dust_color(surface) if loose(surface) else CONCRETE_DUST
	color.a = 0.7
	var tangent := normal.orthogonal()
	var count := int(clampf(7.0 + strength / 13.0, 10.0, 22.0))
	for i in count:
		var dir := (normal * rng.randf_range(0.35, 1.0) + tangent * rng.randf_range(-0.8, 0.8)).normalized()
		var vel := dir * rng.randf_range(35.0, 105.0)
		var life := rng.randf_range(0.8, 1.7)
		var size0 := rng.randf_range(4.0, 8.0)
		spawn(Kind.PUFF, pos + dir * rng.randf_range(1.0, 7.0), vel, life, size0, size0 * rng.randf_range(2.0, 3.0), color, 1.7)


## A few chunky fragments thrown off a hard wall hit.
func impact_debris(pos: Vector2, normal: Vector2, strength: float) -> void:
	var tangent := normal.orthogonal()
	for i in int(clampf(strength / 45.0, 3.0, 7.0)):
		var dir := (normal + tangent * rng.randf_range(-0.7, 0.7)).normalized()
		var vel := dir * rng.randf_range(60.0, 150.0)
		spawn(Kind.DEBRIS, pos, vel, rng.randf_range(0.45, 0.9), rng.randf_range(2.0, 3.5), 1.0, DEBRIS_DARK, 2.4)


func burst_dust(pos: Vector2, velocity: Vector2, surface: String, strength: float) -> void:
	var color: Color = dust_color(surface)
	color.a = 0.74
	var count := int(clampf(14.0 + strength * 8.0, 16.0, 30.0))
	for i in count:
		var dir := Vector2.RIGHT.rotated(rng.randf() * TAU)
		var vel := velocity * rng.randf_range(0.15, 0.34) + dir * rng.randf_range(28.0, 92.0) * strength
		var life := rng.randf_range(1.5, 2.7)
		var size0 := rng.randf_range(6.0, 11.0)
		spawn(Kind.PUFF, pos + dir * rng.randf_range(2.0, 10.0), vel, life, size0, size0 * rng.randf_range(2.7, 4.0), color, rng.randf_range(1.25, 1.8))


func explosion(pos: Vector2) -> void:
	spawn(Kind.BOOM, pos, Vector2.ZERO, 0.42, 24.0, 64.0, Color.WHITE, 0.0)
	for i in 7:
		var dir := Vector2.RIGHT.rotated(rng.randf() * TAU)
		spawn(Kind.PUFF, pos + dir * rng.randf_range(2.0, 12.0), dir * rng.randf_range(18.0, 55.0), rng.randf_range(0.9, 1.7), rng.randf_range(7.0, 11.0), rng.randf_range(20.0, 32.0), SMOKE, 1.5)
	for i in 5:
		var dir := Vector2.RIGHT.rotated(rng.randf() * TAU)
		spawn(Kind.DEBRIS, pos, dir * rng.randf_range(70.0, 170.0), rng.randf_range(0.45, 0.9), rng.randf_range(2.0, 3.5), 1.0, DEBRIS_HOT if i < 2 else DEBRIS_DARK, 2.5)


## Wrecking a car throws debris first, then leaves a dark smoke cloud hanging over the wreck.
## Combat adds a brief directional spray of blood and hot metal without changing ordinary wreck effects.
func wreck(pos: Vector2, velocity: Vector2, combat := false) -> void:
	spawn(Kind.BOOM, pos, Vector2.ZERO, 0.55, 28.0, 78.0, Color.WHITE, 0.0)
	for i in 18:
		var dir := Vector2.RIGHT.rotated(rng.randf() * TAU)
		var vel := velocity * 0.16 + dir * rng.randf_range(65.0, 190.0)
		var color := DEBRIS_HOT if i < 5 else DEBRIS_DARK
		spawn(Kind.DEBRIS, pos + dir * rng.randf_range(0.0, 7.0), vel, rng.randf_range(0.65, 1.35), rng.randf_range(2.0, 4.0), 1.0, color, 2.2)
	for i in 16:
		var dir := Vector2.RIGHT.rotated(rng.randf() * TAU)
		var vel := velocity * 0.12 + dir * rng.randf_range(12.0, 48.0)
		var size0 := rng.randf_range(8.0, 14.0)
		spawn(Kind.PUFF, pos + dir * rng.randf_range(1.0, 10.0), vel, rng.randf_range(1.8, 3.0), size0, size0 * rng.randf_range(2.4, 3.6), SMOKE, rng.randf_range(0.9, 1.5))
	if combat:
		_wreck_blood(pos, velocity)


## A short, chunky spray thrown along the wreck's travel, with a little sideways scatter.
func _wreck_blood(pos: Vector2, velocity: Vector2) -> void:
	var forward := velocity.normalized() if velocity.length_squared() > 1.0 else Vector2.RIGHT.rotated(rng.randf() * TAU)
	var side := forward.orthogonal()
	for i in 24:
		var scatter := rng.randf_range(-0.65, 0.65)
		var dir := (forward * rng.randf_range(0.45, 1.0) + side * scatter).normalized()
		var speed := velocity.length() * rng.randf_range(0.18, 0.42) + rng.randf_range(70.0, 210.0)
		var color := BLOOD if i % 4 != 0 else BLOOD_DARK
		var size := roundf(rng.randf_range(2.0, 4.0))
		spawn(Kind.DROPLET, pos + dir * rng.randf_range(1.0, 8.0), dir * speed, rng.randf_range(0.28, 0.75), size, size, color, rng.randf_range(2.0, 3.4))
	for i in 6:
		var dir := (forward * rng.randf_range(0.2, 1.0) + side * rng.randf_range(-0.9, 0.9)).normalized()
		var speed := velocity.length() * rng.randf_range(0.12, 0.3) + rng.randf_range(55.0, 145.0)
		var size := roundf(rng.randf_range(2.0, 4.0))
		spawn(Kind.DEBRIS, pos, dir * speed, rng.randf_range(0.35, 0.8), size, 1.0, DEBRIS_HOT if i < 3 else DEBRIS_DARK, 2.4)


## A stepped pixel splat for the ground layer. It stays put and fades over a few seconds.
func wreck_stain(pos: Vector2, velocity: Vector2) -> void:
	var forward := velocity.normalized() if velocity.length_squared() > 1.0 else Vector2.RIGHT.rotated(rng.randf() * TAU)
	var side := forward.orthogonal()
	var size := roundf(rng.randf_range(18.0, 28.0))
	var color := BLOOD_DARK if rng.randf() < 0.45 else BLOOD
	color.a = rng.randf_range(0.7, 0.88)
	spawn(Kind.STAIN, pos, Vector2.ZERO, rng.randf_range(2.8, 4.2), size, size, color, 0.0)
	for i in 7:
		var offset := forward * rng.randf_range(-size, size) + side * rng.randf_range(-size * 0.7, size * 0.7)
		var speck_size := roundf(rng.randf_range(2.0, 5.0))
		var speck_color := BLOOD if i % 3 != 0 else BLOOD_DARK
		speck_color.a = color.a * rng.randf_range(0.65, 1.0)
		spawn(Kind.STAIN, pos + offset, Vector2.ZERO, rng.randf_range(2.2, 3.8), speck_size, speck_size, speck_color, 0.0)


func _draw() -> void:
	var puff := Art.tex("puff")
	var boom := Art.tex("boom")
	for p in particles:
		var t := 1.0 - p.life / p.max_life
		var size_now := maxf(1.0, round(lerpf(p.size0, p.size1, 1.0 - pow(1.0 - t, 2.0))))
		var alpha := p.color.a * (1.0 - t)
		alpha = floor(alpha * ALPHA_STEPS + 0.5) / ALPHA_STEPS
		if alpha <= 0.0:
			continue
		var color := p.color
		color.a = alpha
		var pos := p.pos.round()
		if p.kind == Kind.DEBRIS:
			draw_set_transform(pos, p.rotation, Vector2.ONE)
			draw_rect(Rect2(Vector2(-size_now, -size_now) * 0.5, Vector2(size_now, size_now)), color)
			continue
		if p.kind == Kind.DROPLET:
			draw_set_transform(Vector2.ZERO)
			var half := Vector2(size_now, maxf(1.0, roundf(size_now * 0.5))) * 0.5
			draw_rect(Rect2((pos - half).round(), half * 2.0), color)
			continue
		if p.kind == Kind.STAIN:
			draw_set_transform(Vector2.ZERO)
			var half := size_now * 0.5
			var splat := Rect2((pos - Vector2(half, half * 0.65)).round(), Vector2(size_now, roundf(size_now * 0.65)))
			draw_rect(splat, color)
			var lobe := maxf(1.0, roundf(size_now * 0.3))
			draw_rect(Rect2((pos - Vector2(half * 1.2, half * 0.15)).round(), Vector2(lobe, lobe)), color)
			draw_rect(Rect2((pos + Vector2(half * 0.55, -half * 0.8)).round(), Vector2(lobe, lobe)), color)
			continue
		var tex := boom if p.kind == Kind.BOOM else puff
		var tex_size := Vector2(tex.get_size())
		draw_set_transform(pos, p.rotation, Vector2(size_now / tex_size.x, size_now / tex_size.y))
		draw_texture(tex, -tex_size * 0.5, color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
