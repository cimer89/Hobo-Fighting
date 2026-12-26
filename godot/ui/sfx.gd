class_name Sfx
extends Node
## Prosty menedżer dźwięku: pula odtwarzaczy efektów, muzyka, wyciszenie (zapamiętywane w user://).
## Nazwy efektów = pliki w res://assets/audio/<nazwa>.mp3 (jak w wersji przeglądarkowej, bez przedrostka sfxdata_).
## Nowe efekty ElevenLabs: res://assets/audio/sfx/<nazwa>_<1|2>.ogg (sfx_*, amb_*) – przy każdym
## odtworzeniu losowany jest jeden wariant (mniej powtarzalności). Opis: assets/audio/sfx/manifest.json.

const DIR := "res://assets/audio/"
const SFX_DIR := "res://assets/audio/sfx/"
const MAX_VARIANTS := 4
## efekty zapętlone (grać przez Sfx.loop_start / Sfx.loop_stop albo Sfx.ambient)
const LOOPED := ["sfx_chrapanie", "sfx_kogut", "amb_starowka"]
const VOICES := 8
const CFG := "user://dzwiek.cfg"
## zamienniki, gdy brak pliku (sfx_files.js: FB)
const FALLBACK := {"land": "step", "base": "hit", "click": "select"}

static var I: Sfx

var muted := false
var music_on := true
var _players: Array[AudioStreamPlayer] = []
var _music: AudioStreamPlayer
var _ambient: AudioStreamPlayer
var _ambient_name := ""
var _loops := {}  # klucz -> AudioStreamPlayer
var _variants := {}  # nazwa -> Array[AudioStream]
var _cache := {}
var _next := 0
var _music_name := ""

func _ready() -> void:
	I = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.volume_db = -14.0
	add_child(_music)
	_ambient = AudioStreamPlayer.new()
	_ambient.volume_db = -10.0
	add_child(_ambient)
	var c := ConfigFile.new()
	if c.load(CFG) == OK:
		muted = c.get_value("dzwiek", "wycisz", false)
		music_on = c.get_value("dzwiek", "muzyka", true)

## warianty <nazwa>_1.ogg, <nazwa>_2.ogg … z assets/audio/sfx/
func _variant_list(n: String) -> Array:
	if _variants.has(n):
		return _variants[n]
	var arr: Array = []
	for i in range(1, MAX_VARIANTS + 1):
		var path := SFX_DIR + n + "_" + str(i) + ".ogg"
		if ResourceLoader.exists(path):
			var s: AudioStream = load(path)
			if s is AudioStreamOggVorbis:
				s.loop = n in LOOPED
			arr.append(s)
	if arr.is_empty() and ResourceLoader.exists(SFX_DIR + n + ".ogg"):
		arr.append(load(SFX_DIR + n + ".ogg"))
	_variants[n] = arr
	return arr

func _stream(n: String) -> AudioStream:
	var vs := _variant_list(n)
	if not vs.is_empty():
		return vs[randi() % vs.size()]
	if _cache.has(n):
		return _cache[n]
	var path := DIR + n + ".mp3"
	var s: AudioStream = null
	if ResourceLoader.exists(path):
		s = load(path)
	elif FALLBACK.has(n):
		s = _stream(FALLBACK[n])
	if s is AudioStreamMP3 and n.begins_with("music"):
		s.loop = true
	_cache[n] = s
	return s

static func play(n: String, vol := 1.0, pitch_var := 0.06) -> void:
	if I == null or I.muted:
		return
	var s := I._stream(n)
	if s == null:
		return
	var p := I._players[I._next]
	I._next = (I._next + 1) % VOICES
	p.stream = s
	p.volume_db = linear_to_db(clampf(vol, 0.01, 1.0)) - 4.0
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()

## zapętlony efekt pod kluczem (np. chrapanie śpiącego gościa); ponowne wywołanie z tym samym kluczem nic nie robi
static func loop_start(key: String, n: String, vol := 1.0) -> void:
	if I == null or I.muted:
		return
	var p: AudioStreamPlayer = I._loops.get(key)
	if p != null and p.playing:
		return
	var s := I._stream(n)
	if s == null:
		return
	if p == null:
		p = AudioStreamPlayer.new()
		I.add_child(p)
		I._loops[key] = p
	p.stream = s
	p.volume_db = linear_to_db(clampf(vol, 0.01, 1.0)) - 6.0
	p.play()

static func loop_stop(key: String) -> void:
	if I == null or not I._loops.has(key):
		return
	var p: AudioStreamPlayer = I._loops[key]
	p.stop()

## tło dźwiękowe planszy (np. "amb_starowka"); pusty napis = wyłącz
static func ambient(n: String) -> void:
	if I == null:
		return
	I._ambient_name = n
	if n == "" or I.muted:
		I._ambient.stop()
		return
	var s := I._stream(n)
	if s == null or (I._ambient.playing and I._ambient.stream == s):
		return
	I._ambient.stream = s
	I._ambient.play()

static func music(n: String) -> void:
	if I == null:
		return
	I._music_name = n
	if I.muted or not I.music_on:
		I._music.stop()
		return
	var s := I._stream(n)
	if s == null or (I._music.stream == s and I._music.playing):
		return
	I._music.stream = s
	I._music.play()

static func set_muted(v: bool) -> void:
	if I == null:
		return
	I.muted = v
	if v:
		I._music.stop()
		I._ambient.stop()
		for p in I._players:
			p.stop()
		for k in I._loops:
			I._loops[k].stop()
	else:
		music(I._music_name)
		ambient(I._ambient_name)
	var c := ConfigFile.new()
	c.set_value("dzwiek", "wycisz", I.muted)
	c.set_value("dzwiek", "muzyka", I.music_on)
	c.save(CFG)
