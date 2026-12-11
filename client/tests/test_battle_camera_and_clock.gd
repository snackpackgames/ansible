extends GutTest

## Headless GUT test suite for BattlePlaybackClock, BattleCameraRig staging, and Z-staggered Swarm Arena.

func test_battle_playback_clock_speeds() -> void:
	var clock := BattlePlaybackClock.new()
	add_child(clock)
	
	clock.set_speed_mode(BattlePlaybackClock.SpeedMode.SPEED_1X)
	assert_eq(clock.playback_scale, 1.0, "1x speed scale is 1.0")
	
	clock.set_speed_mode(BattlePlaybackClock.SpeedMode.Speed_2X)
	assert_eq(clock.playback_scale, 2.0, "2x speed scale is 2.0")
	
	clock.set_speed_mode(BattlePlaybackClock.SpeedMode.FAST)
	assert_eq(clock.playback_scale, 2.5, "FAST speed scale is 2.5")
	
	clock.is_paused = true
	assert_eq(clock.get_scaled_delta(1.0), 0.0, "Paused clock returns 0.0 delta")
	
	clock.is_paused = false
	clock.trigger_hit_stop(0.05, false)
	assert_eq(clock.hit_stop_multiplier, 0.06, "Hit stop applies freeze multiplier 0.06")
	
	clock.free()


func test_battle_camera_rig_modes() -> void:
	var rig := BattleCameraRig.new()
	add_child(rig)
	
	assert_eq(rig.current_mode, BattleCameraRig.Mode.ESTABLISHING_SWEEP, "Starts in establishing sweep")
	
	rig.set_mode_idle_orbit()
	assert_eq(rig.current_mode, BattleCameraRig.Mode.IDLE_ORBIT, "Switches to idle orbit")
	
	rig.set_mode_command_over_shoulder(Vector3(-4.5, 0, 0), Vector3(4.5, 0, 0))
	assert_eq(rig.current_mode, BattleCameraRig.Mode.COMMAND_OVER_SHOULDER, "Switches to over shoulder")
	
	rig.apply_targeting_nudge(1.0, 0.5)
	assert_eq(rig._target_nudge_elevation, 1.0, "Targeting nudge elevation applied")
	
	rig.reset_targeting_nudges()
	assert_eq(rig._target_nudge_elevation, 0.0, "Targeting nudges reset on commit")
	
	rig.free()
