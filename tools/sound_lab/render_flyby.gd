extends SceneTree
## Render the same EXT pass three ways through the Sound Lab bus.
const Rig = preload("res://tools/sound_lab/rig.gd")

func _initialize() -> void:
	call_deferred("render")

func render() -> void:
	Engine.max_fps = 120
	AudioServer.add_bus()
	var bus := AudioServer.bus_count-1
	AudioServer.set_bus_name(bus,"Lab")
	var rig := Rig.new(root)
	rig.setup_pass()
	AudioServer.add_bus_effect(bus,AudioEffectHardLimiter.new())
	var rec := AudioEffectRecord.new()
	rec.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(bus,rec)
	var comparison := AudioStreamWAV.new()
	comparison.format = AudioStreamWAV.FORMAT_16_BITS
	comparison.stereo = true
	comparison.mix_rate = int(AudioServer.get_mix_rate())
	var pcm := PackedByteArray()
	for version in 3:
		rig.directional = version != 0
		rig.reverse = version == 2
		var t := 0.0
		var state := Rig.profile(Rig.FLYBY,0,10700,Vector2.ZERO)
		rig.update(.1,state,Rig.FLYBY,0,"outside",1,"",1,false)
		rec.set_recording_active(true)
		while t < 6.0:
			await process_frame
			var dt := root.get_process_delta_time()
			rig.update(dt,state,Rig.FLYBY,t,"outside",1,"",1,true)
			t += dt
		rig.update(.1,state,Rig.FLYBY,6,"outside",1,"",1,false)
		await create_timer(.1).timeout
		rec.set_recording_active(false)
		var audio := rec.get_recording()
		print("EXT pass ",version," duration ",audio.get_length())
		assert(audio.get_length() > 5 and audio.get_length() < 7)
		pcm.append_array(audio.data)
		pcm.resize((version+1)*7*comparison.mix_rate*4)
	comparison.data = pcm
	var err := comparison.save_to_wav(Rig.OUT+"Directional EXT.wav")
	print("EXT comparison ",error_string(err))
	quit(err)
