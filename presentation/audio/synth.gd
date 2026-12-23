class_name Synth
extends RefCounted
## Sons e músicas gerados por código (PCM 16 bits), a partir de config.audio.

const RATE := 22050


## Efeito: lista de notas [frequência, início, duração].
static func sfx(recipe: Dictionary) -> AudioStreamWAV:
	var notes: Array = recipe.get("notes", [])
	var length: float = 0.0
	for note: Variant in notes:
		length = maxf(length, float((note as Array)[1]) + float((note as Array)[2]))
	var samples := PackedFloat32Array()
	samples.resize(int(length * RATE) + 1)
	for note: Variant in notes:
		var data: Array = note
		_tone(samples, str(recipe.get("wave", "sine")), float(data[0]), float(data[1]), float(data[2]),
				float(recipe.get("volume", 0.4)), float(recipe.get("smooth", 0.0)))
	return _wave(samples, false)


## Trilha em laço: baixo, acorde de fundo e melodia (0 = pausa).
static func music(station: Dictionary) -> AudioStreamWAV:
	var beat: float = float(station.get("beat", 0.5))
	var melody: Array = station.get("melody", [])
	var chords: Array = station.get("chords", [])
	var bass: Array = station.get("bass", [])
	var volume: float = float(station.get("volume", 0.2))
	var wave: String = str(station.get("wave", "sine"))
	var samples := PackedFloat32Array()
	samples.resize(int(melody.size() * beat * RATE))
	var per_chord: int = maxi(melody.size() / maxi(chords.size(), 1), 1)
	for i: int in chords.size():
		var start: float = i * per_chord * beat
		for frequency: Variant in chords[i] as Array:
			_tone(samples, "sine", float(frequency), start, per_chord * beat, volume * 0.35, 0.0)
	for i: int in melody.size():
		if float(melody[i]) > 0.0:
			_tone(samples, wave, float(melody[i]), i * beat, beat * 0.95, volume, 0.0)
		if i % 2 == 0 and not bass.is_empty():
			@warning_ignore("integer_division")
			var note: float = float(bass[(i / per_chord) % bass.size()])
			_tone(samples, "triangle", note, i * beat, beat * 1.4, volume * 0.8, 0.0)
	return _wave(samples, true)


## Uma "palavra" do idioma inventado: uma sílaba por vogal, na altura da voz.
static func speech(text: String, pitch: float, syllable: float, volume: float) -> AudioStreamWAV:
	var vowels: Array[String] = []
	for letter: String in text.to_lower():
		if letter in "aeiou":
			vowels.append(letter)
	vowels = vowels.slice(0, 8)
	if vowels.is_empty():
		vowels.append("a")
	const FORMANTS: Dictionary = {"a": 3.0, "e": 4.2, "i": 5.5, "o": 2.3, "u": 1.8}
	var samples := PackedFloat32Array()
	samples.resize(int(vowels.size() * syllable * RATE) + 1)
	for i: int in vowels.size():
		var start: int = int(i * syllable * RATE)
		var count: int = int(syllable * 0.85 * RATE)
		var base: float = pitch * (1.0 + 0.12 * sin(i * 2.1 + text.length()))
		var color: float = FORMANTS[vowels[i]]
		var phase: float = 0.0
		for n: int in count:
			var t: float = float(n) / count
			phase += TAU * base * (1.0 + 0.06 * sin(t * PI)) / RATE
			var envelope: float = sin(t * PI)
			samples[start + n] += (sin(phase) + 0.45 * sin(phase * roundf(color))) * envelope * volume * 0.6
	return _wave(samples, false)


static func _tone(samples: PackedFloat32Array, wave: String, frequency: float, start: float, duration: float,
		volume: float, smooth: float) -> void:
	var first: int = int(start * RATE)
	var count: int = mini(int(duration * RATE), samples.size() - first)
	var random := RandomNumberGenerator.new()
	random.seed = int(frequency) + first
	var last: float = 0.0
	var step: float = frequency / RATE
	var attack: float = 0.008 * RATE
	for n: int in count:
		var cycle: float = fmod(n * step, 1.0)
		var value: float
		match wave:
			"triangle":
				value = 1.0 - 4.0 * absf(cycle - 0.5)
			"square":
				value = 1.0 if cycle < 0.5 else -1.0
			"noise":
				last = lerpf(random.randf_range(-1.0, 1.0), last, smooth)
				value = last
			_:
				value = sin(cycle * TAU)
		var fade: float = minf(n / attack, 1.0) * (1.0 - float(n) / count)
		samples[first + n] += value * fade * volume


static func _wave(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i: int in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = bytes
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = samples.size()
	return stream
