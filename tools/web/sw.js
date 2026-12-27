// Without a network the game starts from what is kept here. build.py fills in the names; those of the
// large files change with what is in them, so a kept one is never out of date.
const FILES = {{files}}, KEPT = "chromatic-flow {{version}}";

addEventListener("install", e => {
	skipWaiting();
	e.waitUntil(caches.open(KEPT).then(kept => kept.addAll(FILES)));
});
addEventListener("activate", e => {
	// The other pages of this address have theirs too
	const old = name => name.startsWith("chromatic-flow ") && name !== KEPT;
	e.waitUntil(caches.keys().then(names => Promise.all(names.filter(old).map(name => caches.delete(name)))));
});
addEventListener("fetch", e => {
	const kept = () => caches.open(KEPT).then(c => c.match(e.request.mode === "navigate" ? "./" : e.request));
	if (e.request.mode === "navigate") e.respondWith(fetch(e.request, { cache: "no-cache" }).catch(kept));
	else e.respondWith(kept().then(found => found || fetch(e.request)));
});
