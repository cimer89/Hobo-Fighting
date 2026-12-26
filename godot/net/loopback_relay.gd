class_name LoopbackRelay
extends NetRelay
## Przekaźnik w pamięci do testów: wspólny Hub = „serwer” z historią tematów, każdy klient ma własne opóźnienia.
## Symuluje: opóźnienie + rozrzut (czyli zmienioną kolejność dostarczania), nieudane publikacje, rozłączenie
## (brak odbioru i wysyłki), po powrocie – zaległe wiadomości (jak ntfy ?since=<ostatnie id>).

class Hub extends RefCounted:
	var topics := {}          # topic -> [{id, body, t}]
	var next_id := 1
	var publishes := 0
	var rng := RandomNumberGenerator.new()
	func _init(seed_ := 1) -> void:
		rng.seed = seed_
	func post(t: String, body: String, at: int) -> void:
		if not topics.has(t):
			topics[t] = []
		topics[t].append({"id": next_id, "body": body, "t": at})
		next_id += 1
		publishes += 1

var hub: Hub
var latency := 40          # ms (stałe)
var jitter := 0            # ms (losowe 0..jitter na każdą wiadomość i odbiorcę → zmieniona kolejność)
var fail_rate := 0.0       # szansa, że publikacja przepadnie (klient o tym nie wie – NetChannel ponawia)
var offline := false       # rozłączony: nic nie przychodzi i nic nie wychodzi
var _delivered := {}       # id -> true
var _due := {}             # id -> czas dostarczenia
var _out := []             # [{body, at}] – publikacje w drodze do serwera
var _now := 0

func _init(h: Hub, lat := 40, jit := 0) -> void:
	hub = h
	latency = lat
	jitter = jit

func open(t: String) -> void:
	topic = t
	status = "connecting"
	history_loaded = false
	_delivered.clear()
	_due.clear()

func close() -> void:
	status = "off"
	topic = ""

func publish(body: String) -> void:
	assert(body.to_utf8_buffer().size() <= 3500, "loopback: za długa wiadomość")
	if offline or status == "off":
		return
	if fail_rate > 0.0 and hub.rng.randf() < fail_rate:
		return
	_out.append({"body": body, "at": _now + latency + (hub.rng.randi_range(0, jitter) if jitter > 0 else 0)})

func poll(now_ms: int) -> Array:
	_now = now_ms
	var got := []
	if status == "off":
		return got
	# publikacje docierają do serwera
	var keep := []
	for o in _out:
		if o.at <= now_ms:
			hub.post(topic, o.body, o.at)
		else:
			keep.append(o)
	_out = keep
	if offline:
		status = "connecting"
		return got
	var first := not history_loaded
	var list: Array = hub.topics.get(topic, [])
	for msg in list:
		if _delivered.has(msg.id):
			continue
		if not _due.has(msg.id):
			# historia przy pierwszym połączeniu przychodzi od razu, nowe wiadomości z opóźnieniem i rozrzutem
			_due[msg.id] = now_ms if first else maxi(now_ms, int(msg.t)) + latency + (hub.rng.randi_range(0, jitter) if jitter > 0 else 0)
		if _due[msg.id] <= now_ms:
			_delivered[msg.id] = true
			got.append(msg.body)
	if first:
		history_loaded = true
	status = "online"
	# losowa kolejność w obrębie jednej porcji (ostrzejsza próba niż prawdziwy serwer)
	if jitter > 0 and got.size() > 1:
		for i in range(got.size() - 1, 0, -1):
			var j := hub.rng.randi_range(0, i)
			var tmp = got[i]
			got[i] = got[j]
			got[j] = tmp
	return got

func can_publish() -> bool:
	return not offline
