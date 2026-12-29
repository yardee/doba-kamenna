extends "res://scripts/ui/menu.gd"
const Art = preload("res://scripts/ui/cave_art.gd")
const Video = preload("res://scripts/ui/video.gd")

class Painting extends Control:
	func _draw() -> void:
		Art.figure(self, "bison", Vector2(66, 0), 0.78, Color(0.62, 0.26, 0.14, 0.95))
		Art.figure(self, "hunter", Vector2(268, 22), 0.78, Color(0.85, 0.54, 0.24, 0.95), true)
		Art.figure(self, "hunter", Vector2(338, 32), 0.78, Color(0.85, 0.54, 0.24, 0.95), true)

var _note: Label
var _picture: Button
var _full: Button

func _init() -> void:
	state = "paused"
	hides_hud = true
	dim = 0.55

func build() -> void:
	var box := panel(Vector2(470, 680), 42)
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
	_picture = Kit.button("", _next_picture, 23, px)
	_picture.tooltip_text = "Na velké obrazovce ulehčí grafické kartě. Rychlý obraz vynechá jemné stíny."
	box.add_child(_picture)
	_full = Kit.button("", _toggle_full, 23, px)
	box.add_child(_full)
	box.add_child(Kit.button("Konec do menu", hud.leave_to_title, 23, px))
	_note = Kit.label("Odchodem do menu se hra uloží.", 17, Kit.BONE_DIM)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_note)

func refresh() -> void:
	_picture.text = "Obraz: " + Video.NAMES[Video.mode()]
	_full.text = "Zmenšit do okna" if Video.is_fullscreen() else "Na celou obrazovku"

func _next_picture() -> void:
	Video.set_mode((Video.mode() + 1) % Video.NAMES.size(), get_window())
	refresh()

func _toggle_full() -> void:
	Video.set_fullscreen(not Video.is_fullscreen())
	refresh()

func _save() -> void:
	var ok: bool = Game.save_game()
	_note.text = "Hra je uložená." if ok else "Hru se nepodařilo uložit."
	_note.add_theme_color_override("font_color", Kit.MOSS if ok else Kit.BLOOD)
