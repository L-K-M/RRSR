class_name Controls
extends RefCounted
## What a driver (human or computer) asks the car to do this tick.

var steer := 0.0        ## -1 left … 1 right
var throttle := 0.0     ## 0 … 1
var brake := 0.0        ## 0 … 1 (reverses when stopped)
var fire_front := false
var fire_rear := false
var item := false       ## turbo / oil, whatever the car carries
var drift := false      ## held: slide through the bend and charge a short boost


func clear() -> void:
	steer = 0.0
	throttle = 0.0
	brake = 0.0
	fire_front = false
	fire_rear = false
	item = false
	drift = false


func copy_from(o: Controls) -> void:
	steer = o.steer
	throttle = o.throttle
	brake = o.brake
	fire_front = o.fire_front
	fire_rear = o.fire_rear
	item = o.item
	drift = o.drift
