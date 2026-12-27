// Wyłącznik starego service workera (PWA wyłączone od wersji 0.5).
// Stare wersje gry instalowały service workera, który podawał z pamięci starą wersję.
// Ten plik zastępuje go: czyści pamięć podręczną, wyrejestrowuje się i przeładowuje kartę z nową wersją.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => {
	event.waitUntil((async () => {
		const keys = await caches.keys();
		await Promise.all(keys.map((k) => caches.delete(k)));
		await self.registration.unregister();
		const clients = await self.clients.matchAll({ type: 'window' });
		for (const c of clients) {
			try { c.navigate(c.url); } catch (e) { /* ignore */ }
		}
	})());
});
self.addEventListener('fetch', () => { /* sieć – bez pamięci podręcznej */ });
