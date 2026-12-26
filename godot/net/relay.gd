class_name NetRelay
extends RefCounted
## Abstrakcyjny przekaźnik wiadomości tekstowych w „temacie” (pokoju). Wszystko, co ktoś opublikuje, dostają wszyscy
## subskrybenci (łącznie z nadawcą) – także zaległe wiadomości po połączeniu / ponownym połączeniu.
## Implementacje: NtfyRelay (ntfy.sh – web i Android), LoopbackRelay (testy, symulowana sieć).
## Bez węzłów sceny: właściciel woła poll(now_ms) co klatkę.

var status := "off"            # off | connecting | online | error
var error_text := ""
var history_loaded := false     # zaległe wiadomości (historia tematu) już odczytane
var topic := ""
var throttled_until := 0        # ms – serwer kazał zwolnić (HTTP 429)
var rate_limited := true        # limit publikacji serwera (ntfy.sh: seria 60, potem 1/5 s) – NetChannel liczy żetony
var interval_ms := 1000         # jak często odpytywać serwer (transporty z odpytywaniem – Firestore); ustawia NetSession

func open(t: String) -> void:
	topic = t

func close() -> void:
	status = "off"

## Publikacja tekstu (≤ 3500 bajtów – pilnuje NetChannel). Ponowienia przy błędach robi implementacja.
func publish(_body: String) -> void:
	pass

## Odebrane treści (w kolejności przyjścia). now_ms – zegar właściciela.
func poll(_now_ms: int) -> Array:
	return []

## Czy można teraz wysłać (brak publikacji w toku / w kolejce).
func can_publish() -> bool:
	return true
