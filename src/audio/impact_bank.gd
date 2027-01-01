extends "res://src/audio/pcm_bank.gd"

## The cuts, resonances and short stereo reflections are baked once by
## tools/import/prepare_impacts.py. Only gain, pitch and take selection
## depend on the exchange. Offsets count complete stereo frames.
const TECHNIQUES := ["slash", "blunt", "stab", "kick", "bash"]
const SURFACES := ["flesh", "plate", "stone", "bone", "machine", "spectral"]
const STRIKE_TAKES := 3
const SURFACE_TAKES := 2
const INDEX := preload("res://assets/audio/impacts.json")

func load_into(streams: Dictionary) -> void:
	load_reel("res://assets/audio/impacts.wav", INDEX)
	for key: String in takes:
		streams[key] = takes[key][0]
