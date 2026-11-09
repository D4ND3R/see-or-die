/*
	render.mjs — rasteriza a PNG el arte de tools/art (kit.js + icons_*.js) con Edge en modo
	headless, controlado por el protocolo de DevTools. No necesita dependencias.

	Uso:
	  node tools/art/render.mjs                    todas las piezas → assets/images/nuevos/
	  node tools/art/render.mjs Ability Mode       solo las que empiezan por esos prefijos
	  node tools/art/render.mjs --sheet hoja.png Ability   además, una hoja de contacto para revisar
	  node tools/art/render.mjs --no-png --sheet hoja.png  solo la hoja
	  node tools/art/render.mjs --out <carpeta>    otra carpeta de salida
*/
import { spawn } from "node:child_process";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";

const ART = import.meta.dirname;
const ROOT = path.resolve(ART, "..", "..");
const EDGE_PATHS = [
	"C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe",
	"C:\\Program Files\\Microsoft\\Edge\\Application\\msedge.exe",
	"C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe",
];

// Argumentos
const args = process.argv.slice(2);
let outDir = path.join(ROOT, "assets", "images", "nuevos");
let sheetPath = null;
let writePng = true;
const prefixes = [];
for (let i = 0; i < args.length; i++) {
	if (args[i] === "--out") outDir = path.resolve(args[++i]);
	else if (args[i] === "--sheet") sheetPath = path.resolve(args[++i]);
	else if (args[i] === "--no-png") writePng = false;
	else prefixes.push(args[i]);
}

// Servidor estático de tools/art (el HTML carga los scripts por http)
const server = http.createServer((req, res) => {
	const file = path.join(ART, decodeURIComponent(new URL(req.url, "http://x").pathname));
	if (!file.startsWith(ART) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) {
		res.writeHead(404).end();
		return;
	}
	const type = file.endsWith(".html") ? "text/html" : "text/javascript";
	res.writeHead(200, { "Content-Type": type + "; charset=utf-8", "Cache-Control": "no-store" });
	fs.createReadStream(file).pipe(res);
});
await new Promise((ok) => server.listen(0, "127.0.0.1", ok));
const port = server.address().port;

// Edge sin ventana con el puerto de depuración en un perfil temporal
const edge = EDGE_PATHS.find((p) => fs.existsSync(p));
if (!edge) throw new Error("No encuentro Edge ni Chrome");
const profile = fs.mkdtempSync(path.join(os.tmpdir(), "art-edge-"));
const browser = spawn(edge, [
	"--headless=new",
	"--disable-gpu",
	"--no-first-run",
	"--no-default-browser-check",
	"--disable-extensions",
	"--remote-debugging-port=0",
	`--user-data-dir=${profile}`,
	"about:blank",
]);

async function waitFor(fn, ms = 20000) {
	const t0 = Date.now();
	for (;;) {
		const v = await fn();
		if (v) return v;
		if (Date.now() - t0 > ms) throw new Error("tiempo agotado esperando a Edge");
		await new Promise((r) => setTimeout(r, 100));
	}
}

let ws;
let exitCode = 0;
try {
	const portFile = path.join(profile, "DevToolsActivePort");
	const devPort = await waitFor(() => fs.existsSync(portFile) && fs.readFileSync(portFile, "utf8").split("\n")[0].trim());
	const target = await waitFor(async () => {
		const list = await fetch(`http://127.0.0.1:${devPort}/json/list`).then((r) => r.json()).catch(() => []);
		return list.find((t) => t.type === "page");
	});

	ws = new WebSocket(target.webSocketDebuggerUrl);
	await new Promise((ok, fail) => {
		ws.onopen = ok;
		ws.onerror = fail;
	});
	let nextId = 0;
	const pending = new Map();
	const events = [];
	ws.onmessage = (msg) => {
		const data = JSON.parse(msg.data);
		if (data.id && pending.has(data.id)) {
			const { ok, fail } = pending.get(data.id);
			pending.delete(data.id);
			if (data.error) fail(new Error(data.error.message));
			else ok(data.result);
		} else if (data.method) {
			events.push(data);
			if (data.method === "Runtime.exceptionThrown") console.error("[página]", data.params.exceptionDetails.exception?.description || data.params.exceptionDetails.text);
			if (data.method === "Runtime.consoleAPICalled") console.log("[página]", data.params.args.map((a) => a.value ?? a.description).join(" "));
		}
	};
	const send = (method, params = {}) =>
		new Promise((ok, fail) => {
			const id = ++nextId;
			pending.set(id, { ok, fail });
			ws.send(JSON.stringify({ id, method, params }));
		});
	const evaluate = async (expression) => {
		const r = await send("Runtime.evaluate", { expression, awaitPromise: true, returnByValue: true });
		if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text);
		return r.result.value;
	};

	await send("Runtime.enable");
	await send("Page.enable");
	await send("Page.navigate", { url: `http://127.0.0.1:${port}/index.html` });
	await waitFor(async () => (await evaluate("document.readyState === 'complete' && !!window.ART").catch(() => false)));

	const all = await evaluate("ART.list()");
	const chosen = all.filter((it) => !prefixes.length || prefixes.some((p) => it.name.startsWith(p)));
	if (!chosen.length) throw new Error("ninguna pieza coincide con " + prefixes.join(", "));

	if (writePng) {
		fs.mkdirSync(outDir, { recursive: true });
		for (const it of chosen) {
			const b64 = await evaluate(`ART.render(${JSON.stringify(it.name)})`);
			fs.writeFileSync(path.join(outDir, it.name + ".png"), Buffer.from(b64, "base64"));
		}
		console.log(`${chosen.length} PNG en ${path.relative(ROOT, outDir) || outDir}`);
	}
	if (sheetPath) {
		const b64 = await evaluate(`ART.sheet(${JSON.stringify(chosen.map((it) => it.name))})`);
		fs.mkdirSync(path.dirname(sheetPath), { recursive: true });
		fs.writeFileSync(sheetPath, Buffer.from(b64, "base64"));
		console.log("hoja:", sheetPath);
	}
} catch (err) {
	console.error(err.message || err);
	exitCode = 1;
} finally {
	ws?.close();
	browser.kill();
	server.close();
	await new Promise((r) => setTimeout(r, 300));
	fs.rmSync(profile, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 });
}
process.exit(exitCode);
