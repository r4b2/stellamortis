class_name GroundAreas
extends RefCounted
## M60: the ground areas an enemy's attacks leave (AttackDef.area_*), kept in the enemy's rolled
## back slots (Enemy.AREAS, fixed like its bolts, never spawned). A shot leaves one where it lands,
## a melee attack where its hit area is centered as the strike begins; each lasts area_time. Players
## read them in their own tick (Mire). Static helpers, no state of their own.


## Gives an enemy area slots (World._add_pool: as many as the kind that needs most).
static func make(enemy: Enemy, slots: int) -> void:
	for i in slots:
		enemy.area_pos.append(Vector3.ZERO)
		enemy.area_life.append(0)
		enemy.area_attack.append(0)


## Areas its kind can leave, within the slot's room.
static func slots(enemy: Enemy) -> int:
	return mini(enemy.def.area_slots, enemy.area_life.size())


## The attack that left area i.
static func def_of(enemy: Enemy, i: int) -> AttackDef:
	if enemy.area_attack[i] == Enemy.SHOT_AREA:
		return enemy.shot_def()
	var attacks := enemy.def.attacks
	return Combat.attack(attacks[mini(enemy.area_attack[i], attacks.size() - 1)])


## How far area i reaches now: its radius, or for a wave (AttackDef.area_wave) how far the ring
## has spread since it began.
static func reach(enemy: Enemy, i: int) -> float:
	var swing := def_of(enemy, i)
	if swing.area_wave <= 0.0:
		return swing.area_radius
	var age_ticks := Combat.ticks(swing.area_time) - enemy.area_life[i]
	return swing.area_wave * age_ticks / float(Combat.TICKRATE)


## Leaves an area of an attack (an index into def.attacks, or Enemy.SHOT_AREA) at a point: a free
## slot, else the one closest to its end.
static func leave(enemy: Enemy, at: Vector3, which: int, swing: AttackDef) -> void:
	var slot := -1
	for i in slots(enemy):
		if slot < 0 or enemy.area_life[i] < enemy.area_life[slot]:
			slot = i
	if slot < 0:
		return
	enemy.area_pos[slot] = at
	enemy.area_life[slot] = mini(Enemy.AREA_LIFE_MAX, Combat.ticks(swing.area_time))
	enemy.area_attack[slot] = which


## One tick older (with the bolts, Enemy._fly_bolts).
static func age(enemy: Enemy) -> void:
	for i in slots(enemy):
		enemy.area_life[i] = maxi(0, enemy.area_life[i] - 1)


## The launch velocity that covers `to` in `seconds` under a constant `gravity` (a lob).
static func lob(to: Vector3, gravity: Vector3, seconds: float) -> Vector3:
	if seconds <= 0.0:
		return Vector3.ZERO
	return to / seconds - gravity * (seconds / 2.0)


## The areas that last, for net_combat after the bolts: a count byte (0: none), then slot,
## position, life and attack of each.
static func pack(enemy: Enemy) -> PackedByteArray:
	var lasting := 0
	for i in slots(enemy):
		if enemy.area_life[i] > 0:
			lasting += 1
	if lasting == 0:
		return PackedByteArray([0])
	var buffer := StreamPeerBuffer.new()
	buffer.put_u8(lasting)
	for i in slots(enemy):
		if enemy.area_life[i] <= 0:
			continue
		buffer.put_u8(i)
		var at := enemy.area_pos[i]
		for value in [at.x, at.y, at.z]:
			buffer.put_float(value as float)
		buffer.put_u8(clampi(enemy.area_life[i], 0, Enemy.AREA_LIFE_MAX))
		buffer.put_u8(enemy.area_attack[i])
	return buffer.data_array


## Reads what pack wrote: areas not in the bytes are over.
static func unpack(enemy: Enemy, bytes: PackedByteArray) -> void:
	if bytes.is_empty():
		return
	enemy.area_life.fill(0)
	var buffer := StreamPeerBuffer.new()
	buffer.data_array = bytes
	for n in buffer.get_u8():
		var slot := buffer.get_u8()
		enemy.area_pos[slot] = Vector3(buffer.get_float(), buffer.get_float(), buffer.get_float())
		enemy.area_life[slot] = buffer.get_u8()
		enemy.area_attack[slot] = buffer.get_u8()
