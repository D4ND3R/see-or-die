/*
	kit.js — utilidades para dibujar el arte 2D del juego en SVG (lo rasteriza render.mjs con Edge).

	Estilo de prompt.md: contorno oscuro grueso (4 % del lado), sombreado de 2–3 tonos con la luz
	arriba a la izquierda y brillo de caramelo blanco. Las piezas se describen como trazados en
	coordenadas absolutas (lienzo de 512×512 salvo banners); el kit las encaja dentro del margen del
	6 % y les pone la silueta, el sombreado y los brillos.

	Piezas:
	  fill(d, color, o)   relleno sombreado con contorno
	  line(d, w, color, o) trazo grueso (cuerdas, ondas) con contorno
	  deco(d, color, o)   relleno plano sin contorno (ojos, detalles); o.sw/o.stroke para trazos
	  glow(d, color, blur, o) halo difuminado detrás de todo
	  raw(svg, o)         marcado SVG tal cual (en coordenadas de diseño)
	Opciones de fill: outline, inner, shade, hl ("rim" | "spot" | "both" | false), pop (contorno
	completo por encima de lo anterior), ink (color de su línea), rule ("evenodd").
*/
(function () {
	"use strict";
	const NS = "http://www.w3.org/2000/svg";

	//--------------------------------------------------------------------------------
	// Colores
	//--------------------------------------------------------------------------------
	function hex(c) {
		const n = parseInt(c.slice(1), 16);
		return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
	}
	function toHex(rgb) {
		return "#" + rgb.map((v) => Math.round(Math.max(0, Math.min(255, v))).toString(16).padStart(2, "0")).join("").toUpperCase();
	}
	function mix(a, b, t) {
		const A = hex(a);
		const B = hex(b);
		return toHex(A.map((v, i) => v + (B[i] - v) * t));
	}
	const light = (c, t) => mix(c, "#FFFFFF", t);
	const dark = (c, t) => mix(c, "#140F2A", t);
	// [claro arriba, base abajo, contorno] a partir de un color base
	const tri = (base) => [light(base, 0.42), base, dark(base, 0.62)];

	// Paleta de prompt.md (arriba, abajo, contorno) y materiales extra con el mismo esquema
	const PAL = {
		green: ["#8CF578", "#1EB04A", "#10622C"],
		blue: ["#78AFFF", "#465CF0", "#242C96"],
		sky: ["#82E6FF", "#1EA0EB", "#0E5A96"],
		orange: ["#FFCD5A", "#FF8028", "#AA4614"],
		red: ["#FF786E", "#E22832", "#82121E"],
		purple: ["#CD96FF", "#8246EB", "#461E96"],
		teal: ["#82FFDC", "#1EBEA5", "#0E6E5F"],
		gold: ["#FFEC78", "#F0AA1E", "#965F0A"],
		pink: ["#FFA0DC", "#EB3CA0", "#8C195F"],
		slate: ["#CDD7F0", "#7884AF", "#3C446E"],
		navy: ["#6A74BC", "#2C3268", "#1B1F44"],
		white: ["#FFFFFF", "#DDE5F7", "#3C446E"],
		cream: ["#FFFFFF", "#FFE9BE", "#8A5A2B"],
		skin: ["#FFF08E", "#F7C82C", "#8A5A00"],
		wood: ["#F2BE7E", "#B8702E", "#5C3412"],
		steel: ["#FFFFFF", "#A9B6D3", "#3C446E"],
		dark: ["#70779C", "#383D5C", "#191C30"],
		coal: ["#6A6A78", "#2B2B36", "#121218"],
		flesh: ["#FFD9C2", "#F2A27E", "#7A3A1E"],
		lime: ["#E6FF8C", "#9BD62A", "#4A6E0E"],
		zombie: ["#D8FFB0", "#7FCB5A", "#2F5E1E"],
		ice: ["#F2FFFF", "#9BE3FF", "#2A6A9E"],
		lava: ["#FFE07A", "#FF6A1A", "#7A1E06"],
	};
	const RARITY = { Common: "#B0B8CC", Uncommon: "#60D678", Rare: "#5096FF", Epic: "#B86EFF", Legendary: "#FFC438" };
	const INK = "#1B1F44";

	function colorsOf(col) {
		if (Array.isArray(col)) return col;
		if (PAL[col]) return PAL[col];
		if (typeof col === "string" && col[0] === "#") return tri(col);
		throw new Error("color desconocido: " + col);
	}

	//--------------------------------------------------------------------------------
	// Trazados (solo comandos absolutos) y transformaciones
	//--------------------------------------------------------------------------------
	const ARGS = { M: 2, L: 2, H: 1, V: 1, C: 6, S: 4, Q: 4, T: 2, A: 7, Z: 0 };
	const fmt = (n) => String(Math.round(n * 100) / 100);

	function parse(d) {
		const tokens = d.match(/[A-Za-z]|-?(?:\d+\.?\d*|\.\d+)(?:e[-+]?\d+)?/g) || [];
		const segs = [];
		let i = 0;
		let cmd = null;
		while (i < tokens.length) {
			const tk = tokens[i];
			if (/[A-Za-z]/.test(tk)) {
				if (tk !== tk.toUpperCase()) throw new Error("solo comandos absolutos: " + tk);
				cmd = tk;
				i++;
				if (cmd === "Z") {
					segs.push({ k: "Z", v: [] });
					continue;
				}
			} else if (cmd === "M") {
				cmd = "L"; // pares extra tras M = L
			}
			if (cmd === null) throw new Error("trazado sin comando: " + d);
			const n = ARGS[cmd];
			const v = tokens.slice(i, i + n).map(Number);
			if (v.length < n) throw new Error("faltan argumentos en " + d);
			segs.push({ k: cmd, v });
			i += n;
			if (cmd === "M") cmd = "L";
		}
		return segs;
	}

	const Mx = {
		id: [1, 0, 0, 1, 0, 0],
		mul(m1, m2) {
			const [a1, b1, c1, d1, e1, f1] = m1;
			const [a2, b2, c2, d2, e2, f2] = m2;
			return [a1 * a2 + c1 * b2, b1 * a2 + d1 * b2, a1 * c2 + c1 * d2, b1 * c2 + d1 * d2, a1 * e2 + c1 * f2 + e1, b1 * e2 + d1 * f2 + f1];
		},
		tr: (x, y) => [1, 0, 0, 1, x, y],
		rot(deg, cx = 0, cy = 0) {
			const r = (deg * Math.PI) / 180;
			const co = Math.cos(r);
			const si = Math.sin(r);
			return Mx.mul(Mx.tr(cx, cy), Mx.mul([co, si, -si, co, 0, 0], Mx.tr(-cx, -cy)));
		},
		sc(sx, sy = sx, cx = 0, cy = 0) {
			return Mx.mul(Mx.tr(cx, cy), Mx.mul([sx, 0, 0, sy, 0, 0], Mx.tr(-cx, -cy)));
		},
	};

	function xf(d, m) {
		if (!m) return d;
		const [a, b, c, e4, e, f] = m;
		const P = (x, y) => fmt(a * x + c * y + e) + " " + fmt(b * x + e4 * y + f);
		const det = a * e4 - b * c;
		const sc = Math.sqrt(Math.abs(det));
		const ang = (Math.atan2(b, a) * 180) / Math.PI;
		let cx = 0;
		let cy = 0;
		let sx = 0;
		let sy = 0;
		let out = "";
		for (const { k, v } of parse(d)) {
			switch (k) {
				case "M":
					out += "M" + P(v[0], v[1]);
					cx = sx = v[0];
					cy = sy = v[1];
					break;
				case "L":
				case "T":
					out += k + P(v[0], v[1]);
					cx = v[0];
					cy = v[1];
					break;
				case "H":
					out += "L" + P(v[0], cy);
					cx = v[0];
					break;
				case "V":
					out += "L" + P(cx, v[0]);
					cy = v[0];
					break;
				case "C":
					out += "C" + P(v[0], v[1]) + " " + P(v[2], v[3]) + " " + P(v[4], v[5]);
					cx = v[4];
					cy = v[5];
					break;
				case "S":
				case "Q":
					out += k + P(v[0], v[1]) + " " + P(v[2], v[3]);
					cx = v[2];
					cy = v[3];
					break;
				case "A": {
					const sweep = det < 0 ? 1 - v[4] : v[4];
					out += "A" + fmt(v[0] * sc) + " " + fmt(v[1] * sc) + " " + fmt(v[2] + ang) + " " + v[3] + " " + sweep + " " + P(v[5], v[6]);
					cx = v[5];
					cy = v[6];
					break;
				}
				case "Z":
					out += "Z";
					cx = sx;
					cy = sy;
					break;
			}
		}
		return out;
	}

	const rot = (d, deg, cx = 0, cy = 0) => xf(d, Mx.rot(deg, cx, cy));
	const move = (d, dx, dy) => xf(d, Mx.tr(dx, dy));
	const scale = (d, sx, sy = sx, cx = 0, cy = 0) => xf(d, Mx.sc(sx, sy, cx, cy));
	const flipX = (d, cx) => xf(d, Mx.sc(-1, 1, cx, 0));

	//--------------------------------------------------------------------------------
	// Formas
	//--------------------------------------------------------------------------------
	function rect(x, y, w, h, r = 0) {
		r = Math.min(r, w / 2, h / 2);
		if (r <= 0) return `M${x} ${y}H${x + w}V${y + h}H${x}Z`;
		return (
			`M${x + r} ${y}H${x + w - r}A${r} ${r} 0 0 1 ${x + w} ${y + r}V${y + h - r}` +
			`A${r} ${r} 0 0 1 ${x + w - r} ${y + h}H${x + r}A${r} ${r} 0 0 1 ${x} ${y + h - r}V${y + r}A${r} ${r} 0 0 1 ${x + r} ${y}Z`
		);
	}
	// Rectángulo centrado en (cx, cy) y girado
	const box = (cx, cy, w, h, r = 0, deg = 0) => rot(rect(cx - w / 2, cy - h / 2, w, h, r), deg, cx, cy);
	const circle = (cx, cy, r) => `M${cx - r} ${cy}A${r} ${r} 0 1 1 ${cx + r} ${cy}A${r} ${r} 0 1 1 ${cx - r} ${cy}Z`;
	const ellipse = (cx, cy, rx, ry, deg = 0) =>
		rot(`M${cx - rx} ${cy}A${rx} ${ry} 0 1 1 ${cx + rx} ${cy}A${rx} ${ry} 0 1 1 ${cx - rx} ${cy}Z`, deg, cx, cy);
	// Anillo (usar con rule: "evenodd")
	const ring = (cx, cy, ro, ri) => circle(cx, cy, ro) + circle(cx, cy, ri);

	function poly(pts, r = 0) {
		const n = pts.length;
		if (!r) return "M" + pts.map((p) => fmt(p[0]) + " " + fmt(p[1])).join("L") + "Z";
		let d = "";
		for (let i = 0; i < n; i++) {
			const p0 = pts[(i - 1 + n) % n];
			const p1 = pts[i];
			const p2 = pts[(i + 1) % n];
			const l1 = Math.hypot(p0[0] - p1[0], p0[1] - p1[1]);
			const l2 = Math.hypot(p2[0] - p1[0], p2[1] - p1[1]);
			const rr = Math.min(Array.isArray(r) ? r[i] : r, l1 / 2, l2 / 2);
			const a = [p1[0] + ((p0[0] - p1[0]) / l1) * rr, p1[1] + ((p0[1] - p1[1]) / l1) * rr];
			const b = [p1[0] + ((p2[0] - p1[0]) / l2) * rr, p1[1] + ((p2[1] - p1[1]) / l2) * rr];
			d += (i ? "L" : "M") + fmt(a[0]) + " " + fmt(a[1]) + "Q" + fmt(p1[0]) + " " + fmt(p1[1]) + " " + fmt(b[0]) + " " + fmt(b[1]);
		}
		return d + "Z";
	}
	function starPts(cx, cy, ro, ri, n = 5, deg = -90) {
		const pts = [];
		for (let i = 0; i < n * 2; i++) {
			const a = ((deg + (i * 180) / n) * Math.PI) / 180;
			const r = i % 2 ? ri : ro;
			pts.push([cx + Math.cos(a) * r, cy + Math.sin(a) * r]);
		}
		return pts;
	}
	const star = (cx, cy, ro, ri, n = 5, deg = -90, r = 0) => poly(starPts(cx, cy, ro, ri, n, deg), r);
	// Destello de 4 puntas
	const sparkle = (cx, cy, r, deg = 0) => star(cx, cy, r, r * 0.3, 4, deg - 90, r * 0.06);
	// Polígono regular
	function ngon(cx, cy, r, n, deg = -90, rr = 0) {
		const pts = [];
		for (let i = 0; i < n; i++) {
			const a = ((deg + (i * 360) / n) * Math.PI) / 180;
			pts.push([cx + Math.cos(a) * r, cy + Math.sin(a) * r]);
		}
		return poly(pts, rr);
	}
	// Arco abierto (para líneas): centro, radio, ángulos en grados (0 = derecha, sentido horario)
	function arc(cx, cy, r, a0, a1) {
		const p = (a) => [cx + Math.cos((a * Math.PI) / 180) * r, cy + Math.sin((a * Math.PI) / 180) * r];
		const [x0, y0] = p(a0);
		const [x1, y1] = p(a1);
		const large = Math.abs(a1 - a0) > 180 ? 1 : 0;
		const sweep = a1 > a0 ? 1 : 0;
		return `M${fmt(x0)} ${fmt(y0)}A${r} ${r} 0 ${large} ${sweep} ${fmt(x1)} ${fmt(y1)}`;
	}
	// Corazón centrado en (cx, cy) con ancho w
	function heart(cx, cy, w) {
		const s = w / 200;
		const d =
			"M100 178C60 150 6 116 6 66C6 34 30 12 58 12C78 12 92 24 100 40C108 24 122 12 142 12C170 12 194 34 194 66C194 116 140 150 100 178Z";
		return xf(d, Mx.mul(Mx.tr(cx - 100 * s, cy - 95 * s), Mx.sc(s)));
	}
	// Rayo centrado en (cx, cy) con alto h
	function bolt(cx, cy, h, deg = 0) {
		const s = h / 200;
		const d = poly(
			[
				[118, 0],
				[40, 112],
				[94, 112],
				[70, 200],
				[160, 76],
				[104, 76],
				[134, 0],
			],
			6,
		);
		return rot(xf(d, Mx.mul(Mx.tr(cx - 98 * s, cy - 100 * s), Mx.sc(s))), deg, cx, cy);
	}
	// Nota musical (corchea) con alto h
	function note(cx, cy, h, deg = 0) {
		const s = h / 200;
		const d =
			"M80 20L170 0L170 140C170 164 148 180 124 180C102 180 88 168 88 152C88 134 108 120 130 120C138 120 144 122 150 124L150 52L100 64L100 162C100 186 78 202 54 202C32 202 18 190 18 174C18 156 38 142 60 142C68 142 74 144 80 146Z";
		return rot(xf(d, Mx.mul(Mx.tr(cx - 94 * s, cy - 101 * s), Mx.sc(s))), deg, cx, cy);
	}
	// Moneda (círculo) — el canto se dibuja aparte con fill
	const coinFace = (cx, cy, r) => circle(cx, cy, r);
	// Gota
	function drop(cx, cy, h) {
		const s = h / 100;
		const d = "M50 0C50 0 90 46 90 66C90 88 72 100 50 100C28 100 10 88 10 66C10 46 50 0 50 0Z";
		return xf(d, Mx.mul(Mx.tr(cx - 50 * s, cy - 50 * s), Mx.sc(s)));
	}
	// Flecha gruesa hacia la derecha desde (x0,cy) hasta x1
	function arrow(x0, cy, x1, shaft, head, headLen, deg = 0, pivot) {
		const d = poly(
			[
				[x0, cy - shaft / 2],
				[x1 - headLen, cy - shaft / 2],
				[x1 - headLen, cy - head / 2],
				[x1, cy],
				[x1 - headLen, cy + head / 2],
				[x1 - headLen, cy + shaft / 2],
				[x0, cy + shaft / 2],
			],
			shaft * 0.18,
		);
		const p = pivot || [(x0 + x1) / 2, cy];
		return rot(d, deg, p[0], p[1]);
	}

	//--------------------------------------------------------------------------------
	// Piezas
	//--------------------------------------------------------------------------------
	const fill = (d, col, o = {}) => ({ kind: "fill", d, col, o });
	const line = (d, w, col, o = {}) => ({ kind: "line", d, w, col, o });
	const deco = (d, color, o = {}) => ({ kind: "deco", d, color, o });
	const glow = (d, color, blur = 20, o = {}) => ({ kind: "glow", d, color, blur, o });
	const raw = (markup, o = {}) => ({ kind: "raw", markup, o });

	//--------------------------------------------------------------------------------
	// Medidas (SVG oculto en el documento)
	//--------------------------------------------------------------------------------
	let meterPath = null;
	function bbox(d) {
		if (!meterPath) {
			const svg = document.createElementNS(NS, "svg");
			svg.setAttribute("style", "position:absolute;left:-10000px;top:0;width:10px;height:10px");
			meterPath = document.createElementNS(NS, "path");
			svg.appendChild(meterPath);
			document.body.appendChild(svg);
		}
		meterPath.setAttribute("d", d);
		const b = meterPath.getBBox();
		return { x: b.x, y: b.y, w: b.width, h: b.height };
	}
	const clamp = (v, a, b) => Math.max(a, Math.min(b, v));

	//--------------------------------------------------------------------------------
	// Composición del SVG final
	//--------------------------------------------------------------------------------
	let uid = 0;
	const flat = (list) => list.flat(Infinity).filter(Boolean);

	function build(spec, W, H) {
		const parts = flat(spec.parts);
		const ink = spec.ink || INK;
		const side = Math.min(W, H);
		const OW = spec.ow ?? Math.round(0.04 * side);
		const IW = spec.iw ?? Math.max(3, OW * 0.5);
		const SH = spec.shadow === false ? 0 : spec.sh ?? Math.round(OW * 0.65);

		// Encaje en el margen del 6 %
		let m = null;
		let s = 1;
		if (spec.fit !== false) {
			let x0 = Infinity;
			let y0 = Infinity;
			let x1 = -Infinity;
			let y1 = -Infinity;
			for (const p of parts) {
				if (!p.d || p.o.fit === false || p.kind === "glow") continue;
				const b = bbox(p.d);
				const pad = p.kind === "line" ? p.w / 2 : p.kind === "deco" && p.o.sw ? p.o.sw / 2 : 0;
				x0 = Math.min(x0, b.x - pad);
				y0 = Math.min(y0, b.y - pad);
				x1 = Math.max(x1, b.x + b.w + pad);
				y1 = Math.max(y1, b.y + b.h + pad);
			}
			const margin = (spec.margin ?? 0.06) * side;
			const boxW = (W - 2 * margin) * (spec.zoom ?? 1);
			const boxH = (H - 2 * margin) * (spec.zoom ?? 1);
			s = Math.min((boxW - 2 * OW) / (x1 - x0), (boxH - 2 * OW - SH) / (y1 - y0));
			const tx = W / 2 - s * (x0 + x1) / 2 + (spec.dx ?? 0);
			const ty = (H - SH) / 2 - s * (y0 + y1) / 2 + (spec.dy ?? 0);
			m = [s, 0, 0, s, tx, ty];
		}

		const defs = [];
		const sil = []; // [k, ancho del trazo o null para rellenos, color]
		const under = [];
		const body = [];
		const R = `x="${-W}" y="${-H}" width="${3 * W}" height="${3 * H}"`;
		const silUse = ([k, w, cap], color, extra) =>
			w == null
				? `<use href="#s${k}" fill="${color}" stroke="${color}" stroke-width="${2 * extra}"/>`
				: `<use href="#s${k}" fill="none" stroke="${color}" stroke-width="${w + 2 * extra}" stroke-linecap="${cap}"/>`;

		for (const p of parts) {
			const k = ++uid;
			if (p.kind === "raw") {
				const g = m ? `<g transform="matrix(${m.join(" ")})">${p.markup}</g>` : p.markup;
				(p.o.under ? under : body).push(g);
				continue;
			}
			const d = xf(p.d, m);
			const rule = p.o.rule ? ` fill-rule="${p.o.rule}" clip-rule="${p.o.rule}"` : "";
			defs.push(`<path id="s${k}" d="${d}"${rule}/>`);
			const pink = p.o.ink || ink;

			if (p.kind === "glow") {
				defs.push(`<filter id="f${k}" ${R} filterUnits="userSpaceOnUse"><feGaussianBlur stdDeviation="${p.blur * s}"/></filter>`);
				under.push(`<use href="#s${k}" fill="${p.color}" opacity="${p.o.opacity ?? 0.8}" filter="url(#f${k})"/>`);
				continue;
			}
			if (p.kind === "deco") {
				const o = p.o;
				const fillAttr = o.stroke && !p.color ? "none" : p.color || "none";
				const dash = o.dash ? ` stroke-dasharray="${o.dash.map((v) => v * s).join(" ")}"` : "";
				const st = o.stroke ? ` stroke="${o.stroke}" stroke-width="${(o.sw ?? 8) * s}" stroke-linecap="round" stroke-linejoin="round"${dash}` : "";
				const op = o.opacity != null ? ` opacity="${o.opacity}"` : "";
				const blur = o.blur ? (defs.push(`<filter id="f${k}" ${R} filterUnits="userSpaceOnUse"><feGaussianBlur stdDeviation="${o.blur * s}"/></filter>`), ` filter="url(#f${k})"`) : "";
				let el = `<use href="#s${k}" fill="${fillAttr}"${st}${op}${blur}${rule}/>`;
				// o.clip: recorta el detalle a otra forma (vetas, rayas o grietas dentro de una pieza)
				if (o.clip) {
					defs.push(`<clipPath id="k${k}"><path d="${xf(o.clip, m)}"/></clipPath>`);
					el = `<g clip-path="url(#k${k})">${el}</g>`;
				}
				(o.under ? under : body).push(el);
				continue;
			}
			if (p.kind === "line") {
				const w = p.w * s;
				const [top, bot] = colorsOf(p.col);
				const cap = p.o.cap || "round";
				if (p.o.outline !== false) {
					if (p.o.pop) body.push(silUse([k, w, cap], pink, OW));
					else sil.push([k, w, cap, pink]);
				}
				let g = `<use href="#s${k}" fill="none" stroke="${bot}" stroke-width="${w}" stroke-linecap="${cap}"/>`;
				if (p.o.hl !== false && w > 6) {
					defs.push(`<mask id="m${k}" maskUnits="userSpaceOnUse" ${R}><use href="#s${k}" fill="none" stroke="#fff" stroke-width="${w}" stroke-linecap="${cap}"/></mask>`);
					g += `<g mask="url(#m${k})"><use href="#s${k}" fill="none" stroke="${top}" stroke-width="${w * 0.5}" stroke-linecap="${cap}" transform="translate(${-w * 0.12} ${-w * 0.2})"/></g>`;
				}
				body.push(g);
				continue;
			}

			// Relleno sombreado
			const o = p.o;
			const b = bbox(d);
			const [top, bot, dk] = colorsOf(p.col);
			if (o.outline !== false) {
				if (o.pop) body.push(silUse([k, null], pink, OW));
				else sil.push([k, null, null, pink]);
			}
			let paint = top;
			if (top !== bot) {
				paint = `url(#g${k})`;
				defs.push(
					`<linearGradient id="g${k}" x1="0" y1="0" x2="${o.gx ?? 0.15}" y2="1">` +
						`<stop offset="${o.g0 ?? 0.1}" stop-color="${top}"/><stop offset="${o.g1 ?? 0.85}" stop-color="${bot}"/></linearGradient>`,
				);
			}
			defs.push(`<clipPath id="c${k}"><use href="#s${k}"/></clipPath>`);
			let g = `<g clip-path="url(#c${k})"><use href="#s${k}" fill="${paint}"/>`;
			const size = Math.min(b.w, b.h);
			if (o.shade !== false) {
				const sz = clamp(size * (o.shadeSize ?? 0.12), 4, 30);
				g += `<use href="#s${k}" fill="${dk}" opacity="${o.shadeOp ?? 0.32}"/>`;
				g += `<use href="#s${k}" fill="${paint}" transform="translate(${fmt(-sz * 0.6)} ${fmt(-sz)})"/>`;
			}
			const hl = o.hl ?? "both";
			if (hl === "rim" || hl === "both") {
				const t = clamp(size * 0.1, 4, 16);
				defs.push(
					`<mask id="m${k}" maskUnits="userSpaceOnUse" ${R}><use href="#s${k}" fill="#fff"/>` +
						`<use href="#s${k}" fill="#000" transform="translate(${fmt(t * 0.55)} ${fmt(t)})"/></mask>`,
				);
				g += `<use href="#s${k}" fill="#fff" opacity="${o.hlOp ?? 0.55}" mask="url(#m${k})"/>`;
			}
			if ((hl === "spot" || hl === "both") && b.w > 56 && b.h > 44) {
				const cx = b.x + b.w * (o.spotX ?? 0.27);
				const cy = b.y + b.h * (o.spotY ?? 0.24);
				const rx = clamp(b.w * 0.085, 5, 30);
				const ry = clamp(b.h * 0.05, 4, 18);
				g += `<ellipse cx="${fmt(cx)}" cy="${fmt(cy)}" rx="${fmt(rx)}" ry="${fmt(ry)}" transform="rotate(-32 ${fmt(cx)} ${fmt(cy)})" fill="#fff" opacity="0.85"/>`;
			}
			g += "</g>";
			if (o.inner !== false) g += `<use href="#s${k}" fill="none" stroke="${pink}" stroke-width="${IW}"/>`;
			body.push(g);
		}

		const silMarkup = sil.map((it) => silUse(it, it[3], OW)).join("");
		const shadow = SH && sil.length ? `<g transform="translate(0 ${SH})" opacity="${spec.shadowOpacity ?? 0.3}">${silMarkup}</g>` : "";
		// Borde de color por dentro del contorno (p. ej. dorado en las habilidades del juggernaut)
		const rim = spec.rim ? sil.map((it) => silUse(it, spec.rim, OW * (spec.rimWidth ?? 0.55))).join("") : "";
		return (
			`<svg xmlns="${NS}" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">` +
			`<defs>${defs.join("")}</defs>${spec.bg || ""}${under.join("")}` +
			`<g stroke-linejoin="round" stroke-linecap="round">${shadow}${silMarkup}${rim}</g>` +
			`<g stroke-linejoin="round" stroke-linecap="round">${body.join("")}</g>${spec.over || ""}</svg>`
		);
	}

	//--------------------------------------------------------------------------------
	// Registro y rasterizado
	//--------------------------------------------------------------------------------
	const REG = new Map();
	// opts: w, h (lienzo de diseño, 512 por defecto), out (lado de salida o [w, h]), opaque, group
	function icon(name, opts, fn) {
		const w = opts.w ?? 512;
		const h = opts.h ?? w;
		let out = opts.out ?? [w, h];
		if (!Array.isArray(out)) out = [out, Math.round((out * h) / w)];
		REG.set(name, { name, w, h, out, fn, group: opts.group || "", opaque: !!opts.opaque });
	}

	async function raster(svg, w, h) {
		const img = new Image();
		img.src = "data:image/svg+xml;charset=utf-8," + encodeURIComponent(svg);
		await img.decode();
		const cv = document.createElement("canvas");
		cv.width = w;
		cv.height = h;
		const ctx = cv.getContext("2d");
		ctx.imageSmoothingQuality = "high";
		ctx.drawImage(img, 0, 0, w, h);
		return cv;
	}

	function svgOf(name) {
		const it = REG.get(name);
		if (!it) throw new Error("no existe el icono " + name);
		return build(it.fn(), it.w, it.h);
	}

	async function render(name) {
		const it = REG.get(name);
		const cv = await raster(svgOf(name), it.out[0], it.out[1]);
		return cv.toDataURL("image/png").split(",")[1];
	}

	// Hoja de contacto para revisar: cada pieza a `cell` px sobre tarjetas alternas + versión a 48 px
	async function sheet(names, cell = 150, cols = 8) {
		const pad = 10;
		const label = 16;
		const rows = Math.ceil(names.length / cols);
		const cw = cell * 1.5 + pad;
		const cv = document.createElement("canvas");
		cv.width = cols * cw + pad;
		cv.height = rows * (cell + label + pad) + pad;
		const ctx = cv.getContext("2d");
		ctx.fillStyle = "#1B1F44";
		ctx.fillRect(0, 0, cv.width, cv.height);
		const cards = ["#FFF6E1", "#2C3268", "#5096FF", "#B86EFF"];
		for (let i = 0; i < names.length; i++) {
			const it = REG.get(names[i]);
			const x = pad + (i % cols) * cw;
			const y = pad + Math.floor(i / cols) * (cell + label + pad);
			const big = await raster(svgOf(names[i]), it.w, it.h);
			const ratio = it.h / it.w;
			const bw = ratio > 1 ? cell / ratio : cell;
			const bh = ratio > 1 ? cell : cell * ratio;
			ctx.fillStyle = cards[i % 2];
			ctx.fillRect(x, y, cell, cell);
			ctx.drawImage(big, x + (cell - bw) / 2, y + (cell - bh) / 2, bw, bh);
			const sw = ratio > 1 ? 48 / ratio : 48;
			const shh = ratio > 1 ? 48 : 48 * ratio;
			ctx.fillStyle = cards[2 + (i % 2)];
			ctx.fillRect(x + cell + 4, y, 56, 56);
			ctx.drawImage(big, x + cell + 8 + (48 - sw) / 2, y + 4 + (48 - shh) / 2, sw, shh);
			ctx.fillStyle = "#EBF0FF";
			ctx.font = "12px sans-serif";
			ctx.fillText(names[i], x, y + cell + 13);
		}
		return cv.toDataURL("image/png").split(",")[1];
	}

	window.Kit = {
		PAL, RARITY, INK, hex, mix, light, dark, tri, colorsOf,
		Mx, xf, rot, move, scale, flipX,
		rect, box, circle, ellipse, ring, poly, starPts, star, sparkle, ngon, arc, heart, bolt, note, coinFace, drop, arrow,
		fill, line, deco, glow, raw,
		bbox, build, icon, REG,
	};
	window.ART = {
		list: () => [...REG.values()].map((it) => ({ name: it.name, group: it.group, out: it.out })),
		svg: svgOf,
		render,
		sheet,
	};
})();
