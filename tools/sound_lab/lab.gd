extends Control
const Rig = preload("res://tools/sound_lab/rig.gd")
const INK := Color("0b121e")
const PANEL := Color("152334")
const MUTED := Color("a3b8cf")
const MINT := Color("51e3bb")
const GOLD := Color("ffbf64")
var rig: Rig
var bus: int
var spectrum: AudioEffectSpectrumAnalyzerInstance
var recorder := AudioEffectRecord.new()
var preview := AudioStreamPlayer.new()
var graph := Control.new()
var test := OptionButton.new()
var view := OptionButton.new()
var bank := OptionButton.new()
var blend_slider := HSlider.new()
var blend_row: BoxContainer
var pass_row: BoxContainer
var pass_offset := HSlider.new()
var pass_caption: Label
var pass_reverse := CheckBox.new()
var pass_rush := CheckBox.new()
var blend_label: Label
var files := OptionButton.new()
var base := SpinBox.new()
var rpm := HSlider.new()
var load_slider := HSlider.new()
var match_level := CheckBox.new()
var loop := CheckBox.new()
var range_check := CheckBox.new()
var a: Button
var b: Button
var play: Button
var record: Button
var info: Label
var reading: Label
var layers: Label
var status: Label
var progress := ProgressBar.new()
var playing := false
var alternative := false
var t := 0.0
var check := false
var use_single: Button
var elapsed: Label
var manual := Vector2(9500,1)

func box(parent: Control, horizontal := false, gap := 10) -> BoxContainer:
	var node: BoxContainer = HBoxContainer.new() if horizontal else VBoxContainer.new()
	node.add_theme_constant_override("separation", gap)
	parent.add_child(node)
	return node

func panel(parent: Control) -> BoxContainer:
	var card := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.set_corner_radius_all(10)
	style.set_content_margin_all(18)
	card.add_theme_stylebox_override("panel",style)
	card.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(card)
	return box(card)

func label(parent: Control, caption: String, pixels := 15, colour := MUTED) -> Label:
	var node := Label.new()
	node.text = caption
	node.add_theme_font_size_override("font_size",pixels)
	node.add_theme_color_override("font_color",colour)
	parent.add_child(node)
	return node

func button(parent: Control, caption: String, action: Callable) -> Button:
	var node := Button.new()
	node.text = caption
	node.custom_minimum_size.y = 36
	node.size_flags_horizontal = SIZE_EXPAND_FILL
	node.pressed.connect(action)
	parent.add_child(node)
	return node

func options(parent: Control, node: OptionButton, items: Array) -> void:
	for item in items: node.add_item(item)
	node.size_flags_horizontal = SIZE_EXPAND_FILL
	node.custom_minimum_size.y = 34
	parent.add_child(node)

func slider(parent: Control, node: HSlider, low: int, high: int, initial: int) -> void:
	node.min_value = low
	node.max_value = high
	node.value = initial
	node.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(node)

func _ready() -> void:
	Engine.max_fps = 60
	RenderingServer.set_default_clear_color(INK)
	if not FileAccess.file_exists(Rig.OUT+"catalog.json"):
		label(self,"Launch Engine Sound Lab.cmd to analyse the recordings first.",22)
		return
	AudioServer.add_bus()
	bus = AudioServer.bus_count-1
	AudioServer.set_bus_name(bus,"Lab")
	rig = Rig.new(self)
	rig.setup_pass()
	AudioServer.set_bus_volume_db(bus,-14)
	AudioServer.add_bus_effect(bus,AudioEffectHardLimiter.new())
	AudioServer.add_bus_effect(bus,AudioEffectSpectrumAnalyzer.new())
	recorder.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(bus,recorder)
	spectrum = AudioServer.get_bus_effect_instance(bus,1)
	preview.bus = "Lab"
	add_child(preview)
	var margin := MarginContainer.new()
	margin.name = "Layout"
	add_child(margin)
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for edge in ["left","right","top","bottom"]: margin.add_theme_constant_override("margin_"+edge,20)
	var page := box(margin,false,12)
	var head := box(page,true,18)
	label(head,"ENGINE  /  SOUND LAB",25,Color.WHITE)
	label(head,"2001 IRL     •     V8     /     PHASE 01",14,MINT).size_flags_horizontal = SIZE_EXPAND_FILL
	label(head,"Monitor")
	var volume := HSlider.new()
	slider(head,volume,-48,0,-14)
	volume.size_flags_horizontal = SIZE_FILL
	volume.custom_minimum_size.x = 130
	volume.value_changed.connect(func(v): AudioServer.set_bus_volume_db(bus,v))
	button(head,"Open results",func(): OS.shell_open(ProjectSettings.globalize_path(Rig.OUT))).size_flags_horizontal = SIZE_FILL
	var row := box(page,true,12)
	row.size_flags_vertical = SIZE_EXPAND_FILL
	var left := panel(row)
	var right := panel(row)
	var modes := box(left,true)
	a = button(modes,"A    Current game",choose.bind(false))
	b = button(modes,"B    Candidate",choose.bind(true))
	var inputs := box(left,true)
	options(inputs,view,["Cockpit","Exterior"])
	view.item_selected.connect(func(_i): sync_banks())
	options(inputs,bank,["B   /   EXT power","B   /   Indy 2 power","B   /   Single loop","B   /   EXT + cockpit"])
	bank.select(Rig.EXT_COCKPIT-1)
	bank.item_selected.connect(func(_i): choose(true))
	blend_row = box(left,true)
	blend_label = label(blend_row,"",15,GOLD)
	blend_label.custom_minimum_size.x = 195
	slider(blend_row,blend_slider,0,50,Rig.DEFAULT_COCKPIT_PERCENT)
	blend_slider.value_changed.connect(change_blend)
	change_blend(blend_slider.value)
	button(blend_row,"Reset",func(): blend_slider.value = Rig.DEFAULT_COCKPIT_PERCENT).size_flags_horizontal = SIZE_FILL
	pass_row = box(left,true)
	pass_caption = label(pass_row,"Camera 15 m",15,GOLD)
	pass_caption.custom_minimum_size.x = 110
	slider(pass_row,pass_offset,10,45,15)
	pass_offset.value_changed.connect(func(v):
		rig.offset_m = v
		pass_caption.text = "Camera %d m" % v)
	pass_reverse.text = "Reverse"
	pass_reverse.toggled.connect(func(on): rig.reverse = on)
	pass_row.add_child(pass_reverse)
	pass_rush.text = "Air rush"
	pass_rush.button_pressed = true
	pass_rush.toggled.connect(func(on): rig.rush = on)
	pass_row.add_child(pass_rush)
	reading = label(left,"",26,Color.WHITE)
	var rev_row := box(left,true)
	label(rev_row,"RPM").custom_minimum_size.x = 78
	slider(rev_row,rpm,2500,10700,9500)
	var pedal := box(left,true)
	label(pedal,"Throttle").custom_minimum_size.x = 78
	slider(pedal,load_slider,0,100,100)
	var checks := box(left,true)
	match_level.text = "Match RMS"
	match_level.button_pressed = true
	checks.add_child(match_level)
	range_check.text = "Extend to 13,800 RPM"
	checks.add_child(range_check)
	range_check.toggled.connect(func(on): rpm.max_value = 13800 if on else 10700)
	label(left,"POWER SHARE     /     PITCH     /     LEAD CAR",13,MINT)
	layers = label(left,"",15,MUTED)
	layers.custom_minimum_size.y = 88
	label(right,"SOURCE ARCHIVE     /     %d WAVs" % rig.rows.size(),14,MINT)
	var source := box(right,true)
	options(source,files,[])
	for kind in ["candidate","game","other"]:
		for key in rig.rows:
			var r: Dictionary = rig.rows[key]
			if r.kind == kind:
				files.add_item(r.file)
				files.set_item_metadata(files.item_count-1,key)
	files.select(0)
	files.item_selected.connect(select_file)
	button(source,"Play original",original)
	var tuning := box(right,true)
	label(tuning,"Single loop   /   base RPM")
	base.min_value = 1000
	base.max_value = 16000
	base.step = 5
	tuning.add_child(base)
	use_single = button(tuning,"Use as B",func(): bank.select(2); choose(true))
	info = label(right,"",14)
	info.custom_minimum_size.y = 80
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label(right,"LIVE SPECTRUM      40 Hz                                             16 kHz",13,MUTED)
	graph.custom_minimum_size.y = 80
	graph.size_flags_vertical = SIZE_EXPAND_FILL
	graph.draw.connect(draw_graph)
	right.add_child(graph)
	var deck := panel(page)
	var transport := box(deck,true)
	options(transport,test,Rig.TESTS)
	test.item_selected.connect(reset_test)
	play = button(transport,"Play",toggle)
	button(transport,"Stop",stop)
	loop.text = "Repeat"
	loop.button_pressed = true
	transport.add_child(loop)
	record = button(transport,"Record WAV",capture)
	progress.show_percentage = false
	progress.custom_minimum_size.y = 7
	deck.add_child(progress)
	var footer := box(deck,true)
	status = label(footer,"",14)
	status.size_flags_horizontal = SIZE_EXPAND_FILL
	elapsed = label(footer,"",14,MINT)
	select_file(0)
	choose(true)
	test.select(Rig.FLYBY)
	reset_test(Rig.FLYBY)
	check = "--lab-test" in OS.get_cmdline_user_args()
	if check: call_deferred("verify")

func selected() -> String:
	return files.get_item_metadata(files.selected)

func select_file(_i: int) -> void:
	var r: Dictionary = rig.rows[selected()]
	base.value = r.mapped_rpm if r.mapped_rpm else (r.order2_rpm if r.order2_rpm else 1000)
	base.editable = r.loop_rms != null
	use_single.disabled = not base.editable or test.selected == Rig.FLYBY
	bank.set_item_disabled(2,not base.editable)
	if not base.editable and bank.selected == 2:
		bank.select(0)
		choose(false)
	info.text = "%.2f s    /    %d Hz    /    %d ch    /    %.1f dB RMS    /    %d rail samples\nPeak %.1f Hz    •    Drift %.1f Hz    •    Seam %.1f × typical step\n%s    •    %s" % [
		r.seconds,r.rate,r.channels,r.rms_db,r.rail_samples,r.peak_hz,r.drift_hz,r.seam_vs_step,
		"Order 2 estimate %d RPM" % r.order2_rpm if r.order2_rpm else "Original playback only",
		"Identical to "+r.duplicate if r.duplicate else "Closest spectrum "+r.nearest]

func change_blend(percent: float) -> void:
	rig.cockpit_share = percent/100.0
	blend_label.text = "EXT %d%%   /   Cockpit %d%%" % [100-percent,percent]

func choose(use_b: bool) -> void:
	if use_b and bank.selected == 2 and not base.editable:
		status.text = "Select an engine loop to use single-loop mode."
		bank.select(0)
		return
	alternative = use_b
	blend_row.visible = test.selected != Rig.FLYBY and use_b and bank.selected+1 == Rig.EXT_COCKPIT
	rig.directional = use_b
	for node in [a,b]:
		var active: bool = (node == b) == use_b
		var colour := GOLD if use_b else MINT
		var style := StyleBoxFlat.new()
		style.bg_color = colour if active else INK
		style.set_corner_radius_all(5)
		for mode in ["normal","hover","pressed"]:
			node.add_theme_stylebox_override(mode,style)
			node.add_theme_color_override("font_"+("color" if mode == "normal" else mode+"_color"),INK if active else Color.WHITE)

# Read only the PCM chunk. Some old editors appended sampler metadata that
# triggers short-read warnings in Godot's general-purpose WAV loader.
func source_stream(row: Dictionary) -> AudioStreamWAV:
	var file := FileAccess.open("res://audio/engine/"+str(row.file),FileAccess.READ)
	if not file: return null
	file.seek(12)
	while file.get_position()+8 <= file.get_length():
		var tag := file.get_buffer(4).get_string_from_ascii()
		var length := file.get_32()
		if tag == "data":
			var audio := AudioStreamWAV.new()
			audio.format = AudioStreamWAV.FORMAT_16_BITS
			audio.mix_rate = int(row.rate)
			audio.stereo = row.channels == 2
			audio.data = file.get_buffer(length)
			return audio
		file.seek(file.get_position()+length+length%2)
	return null

func original() -> void:
	playing = false
	play.text = "Play"
	t = 0
	preview.stream = source_stream(rig.rows[selected()])
	if not preview.stream:
		status.text = "Source unavailable. Re-run the analyser."
		return
	preview.play()
	status.text = "Original at native pitch    /    "+str(rig.rows[selected()].file)

func sync_banks() -> void:
	var outside := view.selected == 1 or test.selected >= 10
	bank.set_item_disabled(1,outside)
	if outside and bank.selected == 1: bank.select(0)
	choose(alternative)

func reset_test(index: int) -> void:
	t = 0
	preview.stop()
	var fly := index == Rig.FLYBY
	pass_row.visible = fly
	view.get_parent().visible = not fly
	use_single.disabled = fly or not base.editable
	a.text = "A    Plain EXT" if fly else "A    Current game"
	b.text = "B    Directional EXT" if fly else "B    Candidate"
	sync_banks()
	view.disabled = index >= 10
	rpm.editable = index == 0
	load_slider.editable = index == 0
	if index == 0:
		rpm.value = manual.x
		load_slider.value = manual.y*100
	progress.max_value = maxf(1, Rig.LENGTH[index])
	status.text = "Space   Play / pause      •      A / B   Switch bank      •      Esc   Stop"
	if index >= 10: status.text = "Exterior simulation    /    "+Rig.TESTS[index]
	if fly: status.text = "220 mph    /    A   Plain EXT     •     B   Directional EXT     •     Space   Play / pause"
	if index == 0: status.text += "     •     Sliders   RPM / throttle"

func toggle() -> void:
	preview.stop()
	playing = not playing
	play.text = "Pause" if playing else ("Resume" if t > 0 else "Play")

func stop() -> void:
	preview.stop()
	playing = false
	play.text = "Play"
	t = 0
	if recorder.is_recording_active(): capture()
	else: status.text = "Stopped    /    Space to play"

func capture() -> void:
	if not recorder.is_recording_active():
		recorder.set_recording_active(true)
		record.text = "Save WAV"
		status.text = "Recording lab bus    /    pre-monitor level"
		return
	recorder.set_recording_active(false)
	record.text = "Record WAV"
	var name := "take_%d.wav" % int(Time.get_unix_time_from_system()*1000)
	var audio := recorder.get_recording()
	var err := audio.save_to_wav(Rig.OUT+name) if audio else ERR_CANT_CREATE
	status.text = "Saved   /   "+name if err == OK else error_string(err)

func _input(event: InputEvent) -> void:
	if not rig or not event is InputEventKey or not event.pressed or event.echo or get_viewport().gui_get_focus_owner() is LineEdit: return
	match event.keycode:
		KEY_SPACE: toggle()
		KEY_A: choose(false)
		KEY_B: choose(true)
		KEY_ESCAPE: stop()
		_: return
	get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not rig: return
	var index := test.selected
	var duration := float(Rig.LENGTH[index])
	if playing:
		t += delta
		if duration > 0 and t >= duration:
			if loop.button_pressed: t = fmod(t,duration)
			else: stop()
	progress.value = t if index else 0
	elapsed.text = ("REC    " if recorder.is_recording_active() else "") + ("%.1f / %d s" % [t,duration] if index else "%.1f s" % t)
	if index == 0: manual = Vector2(rpm.value,load_slider.value/100)
	var state := Rig.profile(index,t,rpm.max_value,manual)
	if index != 0:
		rpm.set_value_no_signal(state.x)
		load_slider.set_value_no_signal(state.y*100)
	var outside := view.selected == 1 or index >= 10
	reading.text = "%5d RPM     %3d%%     %s" % [state.x,state.y*100,"Exterior" if outside else "Cockpit"]
	rig.matched = match_level.button_pressed
	rig.update(delta,state,index,t,"outside" if outside else "inside",bank.selected+1 if alternative else 0,selected(),base.value,playing)
	var lines := PackedStringArray()
	for key in rig.levels:
		var w: Vector2 = rig.levels[key]
		lines.append("%3d%%     %.2f ×     %s" % [roundi(w.x*100),w.y,key])
	if index == Rig.FLYBY:
		var phase := "Alongside" if absf(rig.position_m) < rig.offset_m else ("Approaching" if rig.position_m < 0 else "Departing")
		reading.text = "220 mph    /    "+phase if playing else "220 mph    /    Trackside"
		lines.append("%d m away     •     %s" % [rig.distance_m,"Right to left" if rig.reverse else "Left to right"])
	layers.text = "\n".join(lines) if playing else ("Source playback" if preview.playing else "Ready    /    Press Play to hear the mix")
	graph.queue_redraw()

func draw_graph() -> void:
	var size_px := graph.size
	graph.draw_rect(Rect2(Vector2.ZERO,size_px),INK)
	for i in 80:
		var mag := spectrum.get_magnitude_for_frequency_range(40*pow(400,i/80.),40*pow(400,(i+1)/80.)).length()
		var height := clampf((linear_to_db(mag)+75)/75,0,1)*size_px.y
		graph.draw_rect(Rect2(i*size_px.x/80,size_px.y-height,size_px.x/80-2,height),GOLD if alternative else MINT)

func verify() -> void:
	assert(test.selected == Rig.FLYBY and pass_row.visible and alternative)
	assert(bank.is_item_disabled(1))
	for offset in [10,15,45]:
		pass_offset.value = offset
		for backwards in [false,true]:
			pass_reverse.button_pressed = backwards
			rig.update_pass(.1,2,true)
			assert(rig.doppler > 1 and (rig.pan.pan > 0) == backwards)
			rig.update_pass(.1,3,true)
			assert(is_equal_approx(rig.distance_m,offset) and is_equal_approx(rig.doppler,1))
			assert(rig.air.playing)
			rig.update_pass(.1,4,true)
			assert(rig.doppler < 1 and (rig.pan.pan < 0) == backwards)
	pass_reverse.button_pressed = false
	pass_offset.value = 15
	choose(false)
	rig.update_pass(.2,2,false)
	assert(rig.pan.pan == 0 and not rig.air.playing)
	choose(true)
	for key in rig.rows:
		var source := source_stream(rig.rows[key])
		assert(source != null and absf(source.get_length()-rig.rows[key].seconds) < .0001)
		if rig.rows[key].loop_rms:
			assert(rig.stream(key,false).get_length()>0)
	for view_name in ["inside","outside"]:
		for rev in range(2500,13801,100):
			for pedal in [0.0,.4,1.0]:
				for family in bank.item_count+1:
					var mix := rig.weights(view_name,Vector2(rev,pedal),family,selected(),base.value)
					var power := 0.0
					for w in mix.values():
						power += w.x*w.x
					assert(is_equal_approx(power,1.0))
	var full := Vector2(10000,1)
	for percent in [0,15,50]:
		blend_slider.value = percent
		var blend := rig.weights("inside",full,Rig.EXT_COCKPIT,"",1)
		assert(is_equal_approx(pow(blend.ext_max.x,2),1-percent/100.0))
		if percent == 0:
			assert(blend == rig.weights("inside",full,1,"",1))
		else:
			assert(is_equal_approx(pow(blend.internal_h5h.x,2),percent/100.0))
			assert(is_equal_approx(blend.internal_h5h.y,10000.0/10410))
		var coast := Vector2(10000,0)
		assert(rig.weights("inside",coast,Rig.EXT_COCKPIT,"",1) == rig.weights("inside",coast,1,"",1))
	blend_slider.value = Rig.DEFAULT_COCKPIT_PERCENT
	for i in Rig.TESTS.size():
		test.select(i)
		reset_test(i)
		for family in bank.item_count+1:
			bank.select(maxi(0,family-1))
			choose(family>0)
			playing = true
			t = Rig.LENGTH[i]*.5
			await get_tree().process_frame
			await get_tree().process_frame
			assert(not rig.levels.is_empty())
	stop()
	test.select(Rig.FLYBY)
	reset_test(Rig.FLYBY)
	bank.select(Rig.EXT_COCKPIT-1)
	choose(true)
	toggle()
	t = 2.5
	capture()
	await get_tree().create_timer(.7).timeout
	assert(spectrum.get_magnitude_for_frequency_range(40,16000).length() > 0)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(Rig.OUT+"check.png")
	stop()
	await get_tree().create_timer(.25).timeout
	print("LAB CHECK ",status.text," minimum ",$Layout.get_combined_minimum_size())
	assert($Layout.get_combined_minimum_size().y <= 720)
	assert(status.text.begins_with("Saved"))
	get_tree().quit()
