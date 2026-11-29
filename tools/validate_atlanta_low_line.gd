extends SceneTree
var failures: Array[String] = []
var turn4_samples := 0
func check(ok: bool,message: String):
 if not ok and message not in failures: failures.append(message)
func _initialize(): call_deferred("run")
func run():
 Engine.physics_ticks_per_second=480
 Engine.time_scale=8
 root.set_meta("roster_selection",{"track_id":"atlanta","file":"res://content/rosters/icr2_test/manifest.json","seed":42,"session_mode":"practice","player_telemetry":false,"ai_telemetry":false})
 var main=load("res://game/main/main.tscn").instantiate()
 root.add_child(main)
 var overlap := Vector3(-252.5102,.961251,214.6149)
 check(not main.track_data.contains_pit_lane(overlap),"Turn 4 low groove is outside pit classification")
 check(not main.track_data.contains_speed_limit_zone(overlap),"Turn 4 low groove does not trigger limiter")
 var pit=main.track_data.pit_path
 check(main.track_data.contains_speed_limit_zone(pit[pit.size()/2]),"Real pit road still enforces speed limit")
 for name in ["reference_points","inside","outside"]:
  var profile: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/atlanta/ai/racing_corridor.json"))
  for point in profile[name]:
   check(not main.track_data.contains_pit_lane(Vector3(point[0],point[1],point[2])),"Racing grooves stay outside pit classification")
 var car=main.ai_cars[0]
 var d=car.get_node("Driver")
 main.ai_cars[1].process_mode=Node.PROCESS_MODE_DISABLED
 d.rivals.clear()
 d.practice_cycle=false
 d.mode=d.Mode.RACING
 d.index=920
 car.global_position=car.track.to_global(d.racecraft.inside[d.index])+Vector3.UP*.025
 var along=d.racecraft.inside[d.index+1]-d.racecraft.inside[d.index]
 car.rotation.y=atan2(-along.x,-along.z)
 car.reset_dynamics()
 car.speed_mps=100
 for i in range(2400):
  d.racecraft.lane=-1.0
  d.racecraft.target_lane=-1.0
  await physics_frame
  if car.global_position.x< -120 and car.global_position.z>120:
   turn4_samples+=1
   check(not car.player_state.is_in_pit_speed_zone,"No limiter activation on low Turn 4 exit")
   check(car.speed_mps>d.requested_speed*.8,"Low-line speed follows racing request through Turn 4")
 check(turn4_samples>60,"Low groove traverses Turn 4 at racing speed")
 for failure in failures: push_error(failure)
 print("ATLANTA LOW-LINE VALIDATION: ","PASS" if failures.is_empty() else failures)
 main.free()
 quit(0 if failures.is_empty() else 1)
