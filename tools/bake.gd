extends SceneTree
## Sculpts every creature and rock into assets/*.res. Run after changing a sculpted model:
## godot --path . --windowed --audio-driver Dummy -s tools/bake.gd [-- only names containing this]
var arrays := []
func _initialize() -> void:
	var t := Time.get_ticks_msec()
	Art.setup()
	Art.baking = true
	for sp: String in Data.SPECIES:
		Art.critter(sp)
		Art.critter(sp, true)
	for h in ["wizard", "smith", "shop"]: Art.person({"wizard": Color("6a3fb0"), "smith": Color("b0603a"), "shop": Color("2f9a78")}[h], h)
	for v in 3: for k in ["stone", "boulder", "copper"]: Art.prop(k, v)
	for v in 2: Art.prop("stack", v)
	Art.prop("pot", 0)
	Art.prop("ship", 0)
	Art.orb()
	Art.pickup("heart")
	Art.hero()
	var want := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args() else ""
	var seen := {}
	for j in Art.jobs: if want == "" or want in j[0]: seen[j[0]] = j
	var jobs := seen.values()
	arrays.resize(jobs.size())
	var id := WorkerThreadPool.add_group_task(func(i): arrays[i] = Art.sculpt_arrays(jobs[i][1], jobs[i][2]), jobs.size())
	WorkerThreadPool.wait_for_group_task_completion(id)
	var tris := 0
	for i in jobs.size():
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays[i])
		im.generate_lods(60, 25, [])      # simpler versions for the distance and for shadows
		var m := im.get_mesh()
		tris += arrays[i][Mesh.ARRAY_INDEX].size() / 3
		ResourceSaver.save(m, "res://assets/%s.res" % jobs[i][0], ResourceSaver.FLAG_COMPRESS)
	print("baked %d models, %d triangles, %.1f s" % [jobs.size(), tris, (Time.get_ticks_msec() - t) / 1000.0])
	quit()
