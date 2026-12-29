extends RefCounted
## Body needs shared by the player and the tribe. All values run 0..100, higher is better.
const Items = preload("res://scripts/core/items.gd")

signal died(cause: String)

const HUNGER_PER_SECOND := 100.0 / 900.0
const THIRST_PER_SECOND := 100.0 / 600.0
const COMFORT_TEMPERATURE := 12.0

var health := 100.0
var food := 100.0
var water := 100.0
var warmth := 100.0
var stamina := 100.0
var insulation := 0.0
var dead := false
var last_cause := ""

## temperature is what the body feels: air plus fire plus shelter. exertion 0 rest, 1 sprint.
func tick(delta: float, temperature: float, wet := false, exertion := 0.0, need_rate := 1.0) -> void:
	if dead:
		return
	food = maxf(0.0, food - HUNGER_PER_SECOND * need_rate * delta * (1.0 + exertion * 0.5))
	water = maxf(0.0, water - THIRST_PER_SECOND * need_rate * delta * (1.0 + exertion * 0.7))
	var felt := temperature + insulation - (12.0 if wet else 0.0)
	var rate := clampf((felt - COMFORT_TEMPERATURE) * 0.045, -1.4, 2.5)
	warmth = clampf(warmth + rate * delta, 0.0, 100.0)
	if exertion > 0.5:
		stamina = maxf(0.0, stamina - 14.0 * delta)
	else:
		stamina = minf(100.0, stamina + (16.0 if food > 15.0 and water > 15.0 else 6.0) * delta)
	if food <= 0.0:
		hurt(0.55 * delta, "hlad")
	if water <= 0.0:
		hurt(0.8 * delta, "žízeň")
	if warmth <= 0.0:
		hurt(1.2 * delta, "zima")
	if food > 40.0 and water > 40.0 and warmth > 40.0:
		health = minf(100.0, health + 0.35 * delta)

func hurt(amount: float, cause: String) -> void:
	if dead or amount <= 0.0:
		return
	health = maxf(0.0, health - amount)
	last_cause = cause
	if health <= 0.0:
		dead = true
		died.emit(cause)

## Applies the effects of eating; the caller removes the item from its inventory.
func eat(id: String) -> bool:
	var value: float = Items.prop(id, "food", 0.0)
	if value <= 0.0 or dead:
		return false
	food = minf(100.0, food + value)
	water = minf(100.0, water + float(Items.prop(id, "water", 0.0)))
	hurt(float(Items.prop(id, "harm", 0.0)), "zkažené jídlo")
	return true

func drink(amount := 35.0) -> void:
	water = minf(100.0, water + amount)

func save_data() -> Dictionary:
	return {"health": health, "food": food, "water": water, "warmth": warmth, "stamina": stamina, "dead": dead}

func load_data(d: Dictionary) -> void:
	health = d.get("health", 100.0)
	food = d.get("food", 100.0)
	water = d.get("water", 100.0)
	warmth = d.get("warmth", 100.0)
	stamina = d.get("stamina", 100.0)
	dead = d.get("dead", false)
