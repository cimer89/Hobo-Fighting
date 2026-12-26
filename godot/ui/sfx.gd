class_name Sfx
extends Node
## Prosty menedżer dźwięku: pula odtwarzaczy efektów, muzyka, wyciszenie (zapamiętywane w user://).
## Nazwy efektów = pliki w res://assets/audio/<nazwa>.mp3 (jak w wersji przeglądarkowej, bez przedrostka sfxdata_).

const DIR := "res://assets/audio/"
const VOICES := 8
const CFG := "user://dzwiek.cfg"
## zamienniki, gdy brak pliku (sfx_files.js: FB)
const FALLBACK := {"land": "step", "base": "hit", "click": "select"}

static var I: Sfx

var muted := false
var music_on := true
var _players: Array[AudioStreamPlayer] = []
var _music: AudioStreamPlayer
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
	var c := ConfigFile.new()
	if c.load(CFG) == OK:
		muted = c.get_value("dzwiek", "wycisz", false)
		music_on = c.get_value("dzwiek", "muzyka", true)

func _stream(n: String) -> AudioStream:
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
		for p in I._players:
			p.stop()
	else:
		music(I._music_name)
	var c := ConfigFile.new()
	c.set_value("dzwiek", "wycisz", I.muted)
	c.set_value("dzwiek", "muzyka", I.music_on)
	c.save(CFG)
