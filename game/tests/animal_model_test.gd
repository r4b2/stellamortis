extends GdUnitTestSuite
## The generated animals (M76 task 1, tools/make_animals.py): every kind loads with its four
## looping clips and stays inside the animal triangle budget.


func test_every_kind_has_its_clips_and_budget() -> void:
	var limit := Budgets.data().limit("animal", Budgets.FULL)
	for kind: StringName in AnimalModel.LOOKS:
		var animal := auto_free(AnimalModel.new(kind)) as AnimalModel
		for clip in AnimalModel.CLIPS:
			assert_bool(animal.animation.has_animation(clip)).is_true()
			var found := animal.animation.get_animation(clip)
			assert_int(found.loop_mode).is_equal(Animation.LOOP_LINEAR)
			assert_float(found.length).is_between(0.4, 4.5)
		var triangles := 0
		for node in animal.find_children("*", "MeshInstance3D", true, false):
			var mesh := (node as MeshInstance3D).mesh
			for surface in mesh.get_surface_count():
				var arrays := mesh.surface_get_arrays(surface)
				triangles += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		assert_int(triangles).is_between(100, limit)
