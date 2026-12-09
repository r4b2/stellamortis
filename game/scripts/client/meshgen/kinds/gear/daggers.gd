class_name DaggersKind
extends RefCounted
## One of a pair of daggers (seaxes), worn one in each hand: `SwordKind` with a short broad blade,
## a stub guard and a short grip.

const DEFAULTS := {"length": 0.3, "width": 0.045, "guard": 0.09, "grip": 0.11, "pommel": "ball"}


static func total(params: Dictionary) -> float:
	return SwordKind.total(_merged(params))


static func build(rng: RandomNumberGenerator, palette: Palette, lod: int, params := {}) -> Array:
	return SwordKind.build(rng, palette, lod, _merged(params))


static func _merged(params: Dictionary) -> Dictionary:
	var p := DEFAULTS.duplicate()
	p.merge(params, true)
	return p
