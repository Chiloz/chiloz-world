extends SceneTree
## Dev tool: decodes sound files Godot can play (ogg, mp3, wav) into 16-bit WAV by recording them through a bus.
##   godot --headless --path godot --script res://tools/audio_decode.gd -- /abs/in1.ogg /abs/out1.wav [/abs/in2 /abs/out2 ...]
## (No ffmpeg/sox on this machine; the CC0 footsteps in godot/audio/sfx were cut from recordings decoded this way.)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var idx := AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, "Rec")
	var rec := AudioEffectRecord.new()
	rec.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(idx, rec)
	AudioServer.set_bus_mute(idx, false)
	AudioServer.set_bus_volume_db(idx, -6.0)
	var player := AudioStreamPlayer.new()
	player.bus = "Rec"
	root.add_child(player)
	var i := 0
	while i + 1 < args.size():
		var src: String = args[i]
		var dst: String = args[i + 1]
		i += 2
		var stream: AudioStream = null
		if src.ends_with(".ogg"):
			stream = AudioStreamOggVorbis.load_from_file(src)
		elif src.ends_with(".mp3"):
			stream = AudioStreamMP3.load_from_file(src)
		elif src.ends_with(".wav"):
			stream = AudioStreamWAV.load_from_file(src)
		if stream == null:
			print("[decode] cannot read ", src)
			continue
		if "loop" in stream:
			stream.set("loop", false)
		var length := stream.get_length()
		player.stream = stream
		rec.set_recording_active(true)
		player.play()
		var t := 0.0
		while t < length + 0.15:
			await process_frame
			t += 1.0 / 60.0
			if not player.playing and t > length:
				break
		rec.set_recording_active(false)
		player.stop()
		var w := rec.get_recording()
		if w == null:
			print("[decode] nothing recorded for ", src)
			continue
		var err := w.save_to_wav(dst)
		print("[decode] %s -> %s (%.2f s, %d bytes, err %d)" % [src.get_file(), dst.get_file(), length, w.data.size(), err])
	quit()
