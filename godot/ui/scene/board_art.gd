class_name BoardArt
## Grafiki planszy (starówka) z assets/board/manifest.json: atlas dekoracji + osobne tekstury (tło, bruk, taśma).
## Jedno źródło nazw, regionów i kotwic – podmiana grafiki = nowy PNG w assets/board/src/sprites/ + `python3 pack.py`.

const DIR := "res://assets/board/"

static var _man := {}
static var _atlas: Texture2D
static var _cache := {}

static func man() -> Dictionary:
	if _man.is_empty():
		var txt := FileAccess.get_file_as_string(DIR + "manifest.json")
		var d = JSON.parse_string(txt)
		_man = d if d is Dictionary else {"sprites": {}, "files": {}}
	return _man

## Tekstura sprite'a z atlasu (AtlasTexture, cache).
static func tex(name: String) -> Texture2D:
	if _cache.has(name):
		return _cache[name]
	var m := man()
	var sp: Dictionary = m.sprites.get(name, {})
	if sp.is_empty():
		push_warning("BoardArt: brak sprite'a " + name)
		return null
	if _atlas == null:
		_atlas = load(DIR + str(m.atlas.file))
	var r: Array = sp.region
	var at := AtlasTexture.new()
	at.atlas = _atlas
	at.region = Rect2(r[0], r[1], r[2], r[3])
	at.filter_clip = true
	_cache[name] = at
	return at

## Kotwica (punkt postawienia) w px sprite'a.
static func anchor(name: String) -> Vector2:
	var sp: Dictionary = man().sprites.get(name, {})
	var a: Array = sp.get("anchor", [0, 0])
	return Vector2(a[0], a[1])

static func file_tex(key: String) -> Texture2D:
	var k := "file:" + key
	if not _cache.has(k):
		var f: Dictionary = man().files.get(key, {})
		_cache[k] = load(DIR + str(f.get("file", key + ".png")))
	return _cache[k]

## Kotwice elementów na elewacji (px obrazka facades.png).
static func facade_anchor(key: String):
	return man().files.get("facades", {}).get("anchors", {}).get(key)

## Sprite ustawiony kotwicą w (0,0) węzła.
static func sprite(name: String, parent: Node = null, pos := Vector2.ZERO) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex(name)
	s.centered = false
	s.offset = -anchor(name)
	s.position = pos
	if parent:
		parent.add_child(s)
	return s

## Materiał addytywny – NIEUŻYWANY celowo: osobny materiał przerywa łączenie sprite'ów atlasu w jedno wywołanie
## rysowania (łuny rysujemy zwykłym mieszaniem alfa – na ciemnym tle wygląda prawie tak samo).
static var _add_mat: CanvasItemMaterial
static func additive() -> CanvasItemMaterial:
	if _add_mat == null:
		_add_mat = CanvasItemMaterial.new()
		_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _add_mat
