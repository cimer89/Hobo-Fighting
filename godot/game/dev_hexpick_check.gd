extends SceneTree
## Sprawdza dotyk: heks -> pozycja -> heks (środek i punkty przy krawędziach) dla promienia 2 i 3.
func _initialize() -> void:
	var bad := 0
	for br in [2, 3]:
		var b := BoardView.new()
		b.setup(br, 704, 760)
		for h in Eng.board(br):
			var c := b.pos_of(h)
			for k in 12:
				var a := k * PI / 6.0 + 0.2
				var p := c + Vector2(cos(a) * b.s * 0.8, sin(a) * b.s * 0.8 * BoardView.SQ * 0.95)
				if not Eng.same(b.hex_at(p), h):
					bad += 1
		b.free()
	print("HEXPICK bledow: ", bad)
	quit(0)
