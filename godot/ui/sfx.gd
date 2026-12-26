class_name Sfx
extends Node
## Prosty menedżer dźwięku: pula odtwarzaczy efektów, muzyka, wyciszenie (zapamiętywane w user://).
## Nazwy efektów = pliki w res://assets/audio/<nazwa>.mp3 (jak w wersji przeglądarkowej, bez przedrostka sfxdata_).
## Nowe efekty ElevenLabs: res://assets/audio/sfx/<nazwa>_<1|2>.ogg (sfx_*, amb_*) – przy każdym
## odtworzeniu losowany jest jeden wariant (mniej powtarzalności). Opis: assets/audio/sfx/manifest.json.
## Głosy ElevenLabs: Sfx.voice("babcia_cisze") – losuje res://assets/audio/voice/<nazwa>_<n>.ogg (manifest.json obok).
## Muzyka: Sfx.music("menu"|"walka"|"wygrana"|"przegrana") – res://assets/audio/music/<nazwa>.ogg, płynne
## przejście (crossfade ~0,8 s); stare nazwy "music_menu"/"music_battle" kierowane na nowe pliki, gdy istnieją.

const DIR := "res://assets/audio/"
const SFX_DIR := "res://assets/audio/sfx/"
const VOICE_DIR := "res://assets/audio/voice/"
const MUSIC_DIR := "res://assets/audio/music/"
## utwory zapętlone (pozostałe, np. wygrana/przegrana, grają raz)
const MUSIC_LOOPED := ["menu", "walka"]
const MUSIC_ALIAS := {"music_menu": "menu", "music_battle": "walka"}
const MUSIC_DB := -14.0
const VOICE_DB := -1.0
const XFADE := 0.8
const VOICE_PLAYERS := 3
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
var _music_b: AudioStreamPlayer  # drugi odtwarzacz do crossfade
var _music_tw: Tween
var _voice_players: Array[AudioStreamPlayer] = []
var _voice_next := 0
var _voice_variants := {}
var _voice_last := {}  # nazwa -> indeks ostatnio granego wariantu (bez powtórzeń pod rząd)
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
	_music.volume_db = MUSIC_DB
	add_child(_music)
	_music_b = AudioStreamPlayer.new()
	_music_b.volume_db = MUSIC_DB
	add_child(_music_b)
	for i in VOICE_PLAYERS:
		var vp := AudioStreamPlayer.new()
		vp.volume_db = VOICE_DB
		add_child(vp)
		_voice_players.append(vp)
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

## strumień muzyki: najpierw assets/audio/music/<nazwa>.ogg (także przez alias starych nazw), potem stare mp3
func _music_stream(n: String) -> AudioStream:
	var key: String = MUSIC_ALIAS.get(n, n)
	var path := MUSIC_DIR + key + ".ogg"
	if ResourceLoader.exists(path):
		if _cache.has(path):
			return _cache[path]
		var s: AudioStream = load(path)
		if s is AudioStreamOggVorbis:
			s.loop = key in MUSIC_LOOPED
		_cache[path] = s
		return s
	return _stream(n)

## muzyka z płynnym przejściem; pusty napis = wycisz muzykę
static func music(n: String, fade := XFADE) -> void:
	if I == null:
		return
	I._music_name = n
	if n == "" or I.muted or not I.music_on:
		I._fade_out_music(0.0 if (I.muted or not I.music_on) else fade)
		return
	var s := I._music_stream(n)
	if s == null:
		return
	if I._music.stream == s and I._music.playing:
		return
	# zamiana ról: dotychczasowy odtwarzacz wycisza się, nowy wchodzi
	var old := I._music
	I._music = I._music_b
	I._music_b = old
	if I._music_tw != null and I._music_tw.is_valid():
		I._music_tw.kill()
	I._music.stream = s
	if fade <= 0.0 or not old.playing:
		old.stop()
		I._music.volume_db = MUSIC_DB
		I._music.play()
		return
	I._music.volume_db = -60.0
	I._music.play()
	I._music_tw = I.create_tween().set_parallel(true)
	I._music_tw.tween_property(I._music, "volume_db", MUSIC_DB, fade).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	I._music_tw.tween_property(old, "volume_db", -60.0, fade).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	I._music_tw.chain().tween_callback(old.stop)

func _fade_out_music(fade: float) -> void:
	if _music_tw != null and _music_tw.is_valid():
		_music_tw.kill()
	_music_b.stop()
	if fade <= 0.0 or not _music.playing:
		_music.stop()
		return
	_music_tw = create_tween()
	_music_tw.tween_property(_music, "volume_db", -60.0, fade)
	_music_tw.tween_callback(_music.stop)

## warianty głosu <nazwa>_1.ogg, <nazwa>_2.ogg … z assets/audio/voice/
func _voice_list(n: String) -> Array:
	if _voice_variants.has(n):
		return _voice_variants[n]
	var arr: Array = []
	for i in range(1, 9):
		var path := VOICE_DIR + n + "_" + str(i) + ".ogg"
		if ResourceLoader.exists(path):
			arr.append(load(path))
	_voice_variants[n] = arr
	return arr

## kwestia głosowa (np. "babcia_cisze", "okrzyk_byku"): losowy wariant, bez powtórzenia tego samego dwa razy pod rząd
static func voice(n: String, vol := 1.0) -> void:
	if I == null or I.muted:
		return
	var vs := I._voice_list(n)
	if vs.is_empty():
		return
	var idx := randi() % vs.size()
	if vs.size() > 1 and idx == I._voice_last.get(n, -1):
		idx = (idx + 1) % vs.size()
	I._voice_last[n] = idx
	var p := I._voice_players[I._voice_next]
	I._voice_next = (I._voice_next + 1) % VOICE_PLAYERS
	p.stream = vs[idx]
	p.volume_db = VOICE_DB + linear_to_db(clampf(vol, 0.01, 1.0))
	p.pitch_scale = 1.0 + randf_range(-0.02, 0.02)
	p.play()

static func set_muted(v: bool) -> void:
	if I == null:
		return
	I.muted = v
	if v:
		I._fade_out_music(0.0)
		I._ambient.stop()
		for vp in I._voice_players:
			vp.stop()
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
