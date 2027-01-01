extends RefCounted

## One imported stereo reel per bank. Offsets count complete frames; don't
## retain a second copy of the full reel after slicing it.
const RATE := 48000
const FRAME_BYTES := 4

var takes: Dictionary[String, Array] = {}
var _turn: Dictionary[String, int] = {}

func load_reel(path: String, index: JSON) -> void:
	var reel := load(path) as AudioStreamWAV
	if not reel or reel.format != AudioStreamWAV.FORMAT_16_BITS or not reel.stereo or reel.mix_rate != RATE:
		push_error("Import %s as uncompressed 48 kHz stereo PCM without trimming" % path)
		return
	var pcm := reel.data
	for key: String in index.data:
		var group: Array[AudioStreamWAV] = []
		for span: Array in index.data[key]:
			var first := int(span[0]) * FRAME_BYTES
			var end := first + int(span[1]) * FRAME_BYTES
			if first < 0 or first >= end or end > pcm.size():
				push_error("Invalid Foley frame range: " + key)
				return
			var clip := AudioStreamWAV.new()
			clip.resource_name = key
			clip.format = AudioStreamWAV.FORMAT_16_BITS
			clip.stereo = true
			clip.mix_rate = RATE
			clip.data = pcm.slice(first, end)
			group.append(clip)
		takes[key] = group

func choose(cue: String, base: AudioStream = null) -> AudioStream:
	# Even sequential AudioStreamRandomizer playback consumes game RNG.
	if not takes.has(cue):
		return base
	var group := takes[cue]
	if group.size() == 1:
		return base if base else group[0]
	var index: int = _turn.get(cue, 0)
	_turn[cue] = (index + 1) % group.size()
	return group[index]
