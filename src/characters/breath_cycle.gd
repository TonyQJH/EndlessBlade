extends RefCounted

## One continuous oscillator per body. Sample *before* solving hands/feet:
## the pommel is carried by the palm, not animated in the socket frame.
var phase := 0.0
var chest := 0.0
var shoulder := 0.0
var wrist := 0.0
var point := 0.0
var transfer := 0.0

func identify(id: String) -> void:
	# Enemies waiting together in the castle shouldn't breathe in unison.
	phase = TAU * float(id.hash() % 997) / 997.0

static func _cycle(angle: float) -> float:
	# A shorter inhale, rounded crest, long exhale and a rest at the bottom.
	return sin(angle) + 0.14 * sin(2.0 * angle + 0.70)

func advance(dt: float, fighting: bool, paired: bool, mass: float, load: float) -> void:
	var rate := lerpf(2.30 if fighting else 1.70, 1.31, mass)
	if paired:
		rate *= 1.16
	phase += dt * rate * (1.0 + 0.065 * sin(phase * 0.41))
	var wave := phase + 0.07 * sin(0.53 * phase)
	chest = _cycle(wave)
	shoulder = _cycle(wave - 0.21)
	wrist = _cycle(wave - 0.40 - 0.17 * load)
	point = _cycle(wave - 0.66 - 0.36 * load) * (1.0 - 0.44 * load)
	transfer = sin(0.52 * phase - 0.45) * 0.71 + 0.29 * sin(wave - 1.10)
