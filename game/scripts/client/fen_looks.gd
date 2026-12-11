class_name FenLooks
extends RefCounted
## M60: how Myrkfen's enemies look (EnemyView asks here first). The drowned are dead bodies gone
## green-black in the water with rotten blades; the bog wights hunched dead women that spit; the
## wisp a pale core (WispCoreKind) with a cold light and motes, hovering, drawn like a dummy
## (no clips). The jotun is a giant of the heavy body in stone-grey (M60 task 4).

const DROWNED_SKIN := Color(0.26, 0.32, 0.27)
const WIGHT_SKIN := Color(0.42, 0.44, 0.36)
## The jotun: grey-green drowned skin, bog weed for hair.
const JOTUN_SKIN := Color(0.33, 0.37, 0.34)
## The wisp's light: its one meaning is "this one bursts".
const WISP_LIGHT := Color(0.62, 0.95, 0.82)
const WISP_HOVER := 0.75
const WIGHT_CLIPS := {
	"idle": &"Spell_Simple_Idle",
	"walk": &"Zombie_Walk_Fwd",
	"hit": &"Hit_Chest",
	"down": &"Death01",
	"down_time": 1.6
}


## [model, clips] for a Myrkfen look, [] for any other.
static func model(enemy: Enemy) -> Array:
	match enemy.def.look:
		&"drowned":
			var blade := Gear.sword({"role": "rot", "length": 0.55, "wear": 0.95})
			var held := {"weapon": ["RightHand", blade], "eyes": ["Head", Gear.eyes()]}
			var body := &"dead_skull" if enemy.index % 3 == 2 else &"dead_male"
			var look := {"skin": DROWNED_SKIN, "hair": &"hair_d"}
			var drowned := CharacterModel.new(CharacterModel.body_path(body), held, 1.0, look)
			return [drowned, EnemyView.UNDEAD_CLIPS]
		&"bog_wight":
			var held := {"eyes": ["Head", Gear.eyes(Gear.EMBER, 9.0)]}
			var look := {"skin": WIGHT_SKIN, "hair": &"hair_c"}
			var path := CharacterModel.body_path(&"dead_female")
			return [CharacterModel.new(path, held, 1.08, look), WIGHT_CLIPS]
		&"jotun":
			var held := {
				"eyes": ["Head", Gear.eyes(Gear.EMBER, 16.0)],
				"horns": ["Head", Gear.horns({"size": 1.2, "role": "rot"})],
			}
			var look := {"skin": JOTUN_SKIN, "hair": &"hair_a"}
			var path := CharacterModel.body_path(&"berserker")
			var giant := CharacterModel.new(path, held, enemy.height / SimPlayer.HEIGHT, look)
			return [giant, EnemyView.WARDEN_CLIPS]
	return []


## The wisp: its core as a dummy model, lifted off the ground, with a light and rising motes.
static func wisp(index: int) -> DummyModel:
	var core := DummyModel.new(index, &"wisp_core")
	for child in core.get_children():
		(child as Node3D).position.y = WISP_HOVER
	var light := OmniLight3D.new()
	light.light_color = WISP_LIGHT
	light.light_energy = 1.6
	light.omni_range = 5.0
	light.shadow_enabled = false
	light.position.y = WISP_HOVER
	core.add_child(light)
	var motes := GPUParticles3D.new()
	motes.amount = 14
	motes.lifetime = 1.4
	motes.position.y = WISP_HOVER
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.25
	process.gravity = Vector3(0, 0.4, 0)
	process.initial_velocity_min = 0.05
	process.initial_velocity_max = 0.2
	process.scale_min = 0.5
	process.scale_max = 1.0
	motes.process_material = process
	var dot := SphereMesh.new()
	dot.radius = 0.025
	dot.height = 0.05
	dot.radial_segments = 4
	dot.rings = 2
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = WISP_LIGHT
	dot.material = glow
	motes.draw_pass_1 = dot
	core.add_child(motes)
	return core
