class_name ForgeLooks
extends RefCounted
## M61: how Jarnfell's enemies look (EnemyView asks here after FenLooks). The iron brutes are big
## bodies sealed in black plate with a great maul; the ash crawlers small grey dead that go on
## all fours; the forge thralls soot-black dead with ember eyes that throw slag. Ember is the
## danger color: only eyes and slag glow warm. The forge king (task 4) is a giant of the brutes'
## plate with a crown and a great maul.

const ASH_SKIN := Color(0.34, 0.33, 0.31)
const THRALL_SKIN := Color(0.16, 0.14, 0.13)
## The brutes' plate: blacker than the Warden's iron.
const PLATE := Color(0.1, 0.1, 0.11)
const CRAWLER_CLIPS := {
	"idle": &"Crouch_Idle",
	"walk": &"Crouch_Fwd",
	"hit": &"Hit_Chest",
	"down": &"Death01",
	"down_time": 1.2
}
const THRALL_CLIPS := {
	"idle": &"Spell_Simple_Idle",
	"walk": &"Walk",
	"hit": &"Hit_Chest",
	"down": &"Death01",
	"down_time": 1.6
}


## [model, clips] for a Jarnfell look, [] for any other.
static func model(enemy: Enemy) -> Array:
	match enemy.def.look:
		&"iron_brute":
			var maul := Gear.make(&"mace", {"haft": 0.9, "head": 0.16, "role": "iron"})
			var held := {
				"maul": ["RightHand", maul],
				"helm": ["Head", Gear.helm({"role": "iron"})],
				"pauldrons": ["UpperChest", Gear.pauldrons({"role": "iron"})],
				"eyes": ["Head", Gear.eyes(Gear.EMBER, 8.0)],
			}
			var brute := Gear.armored(held, enemy.height / SimPlayer.HEIGHT, PLATE)
			return [brute, EnemyView.ELITE_CLIPS]
		&"ash_crawler":
			var held := {"eyes": ["Head", Gear.eyes(Gear.EMBER, 5.0)]}
			var look := {"skin": ASH_SKIN, "hair": &"hair_d"}
			var path := CharacterModel.body_path(&"dead_skull")
			return [CharacterModel.new(path, held, 0.8, look), CRAWLER_CLIPS]
		&"forge_thrall":
			var held := {"eyes": ["Head", Gear.eyes(Gear.EMBER, 9.0)]}
			var look := {"skin": THRALL_SKIN, "hair": &"hair_a"}
			var path := CharacterModel.body_path(&"dead_male")
			return [CharacterModel.new(path, held, 1.05, look), THRALL_CLIPS]
		&"forge_king":
			var held := {
				"maul":
				["RightHand", Gear.make(&"mace", {"haft": 1.0, "head": 0.2, "role": "iron"})],
				"helm": ["Head", Gear.helm({"role": "iron"})],
				"crown": ["Head", Gear.crown()],
				"eyes": ["Head", Gear.eyes(Gear.EMBER, 16.0)],
				"cape": ["UpperChest", Gear.cape()],
				"pauldrons": ["UpperChest", Gear.pauldrons({"role": "iron"})],
			}
			var king := Gear.armored(held, enemy.height / SimPlayer.HEIGHT, PLATE)
			return [king, EnemyView.WARDEN_CLIPS]
	return []
