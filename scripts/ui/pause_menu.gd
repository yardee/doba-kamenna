extends "res://scripts/ui/menu.gd"
const Art = preload("res://scripts/ui/cave_art.gd")

class Painting extends Control:
	func _draw() -> void:
		Art.figure(self, "bison", Vector2(66, 0), 0.78, Color(0.62, 0.26, 0.14, 0.95))
		Art.figure(self, "hunter", Vector2(268, 22), 0.78, Color(0.85, 0.54, 0.24, 0.95), true)
		Art.figure(self, "hunter", Vector2(338, 32), 0.78, Color(0.85, 0.54, 0.24, 0.95), true)

var _note: Label

func _init() -> void:
	state = "paused"
	hides_hud = true
	dim = 0.55

func build() -> void:
	var box := panel(Vector2(470, 540), 42)
	var h := Kit.heading("Pauza", 42)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(h)
	var art := Painting.new()
	art.custom_minimum_size = Vector2(380, 116)
	box.add_child(art)
	var px := Vector2(0, 54)
	box.add_child(Kit.button("Pokračovat", close, 23, px))
	box.add_child(Kit.button("Uložit", _save, 23, px))
	box.add_child(Kit.button("Ovládání", hud.open_controls, 23, px))
	box.add_child(Kit.button("Konec do menu", hud.leave_to_title, 23, px))
	_note = Kit.label("Neuložený postup se odchodem ztratí.", 17, Kit.BONE_DIM)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_note)

func _save() -> void:
	var ok: bool = Game.save_game()
	_note.text = "Hra je uložená." if ok else "Hru se nepodařilo uložit."
	_note.add_theme_color_override("font_color", Kit.MOSS if ok else Kit.BLOOD)
