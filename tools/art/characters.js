/*
	characters.js — personaje R6 (cuerpo de bloques clásico) de frente, para emotes, roles y botones.

	Char.r6(o) devuelve { parts, hands: { l, r }, head: [x, y] }:
	  o.cx, o.ny   centro del cuello (borde de arriba del torso) · o.u = 1 stud en px
	  o.pose       { la, ra, ll, rl, head, lean } en grados
	                 la/ra: brazo izquierdo/derecho de la pantalla (0 colgando, 90 horizontal hacia fuera, 180 arriba;
	                        negativo = cruzado por delante del cuerpo)
	                 ll/rl: piernas (positivo hacia fuera) · head: inclinación de la cabeza · lean: del cuerpo sobre la cadera
	  o.skin/shirt/pants  colores del kit · o.sleeves: mangas cortas
	  o.face: "smile" | "grin" | "laugh" | "wow" | "angry" | "shh" | "none"
	  o.blind: venda (color, por defecto rojo) · o.band: cinta de equipo en la frente (color)
*/
(function () {
	"use strict";
	const K = window.Kit;
	const FACE = "#1B1F44";
	const MOUTH = "#6B1430";

	function r6(o) {
		const u = o.u;
		const cx = o.cx;
		const ny = o.ny;
		const p = Object.assign({ la: 0, ra: 0, ll: 0, rl: 0, head: 0, lean: 0 }, o.pose || {});
		const skin = o.skin || "skin";
		const shirt = o.shirt || "blue";
		const pants = o.pants || "navy";
		const r = u * 0.2;
		const B = K.Mx.rot(p.lean, cx, ny + 2 * u);
		const body = (d) => K.xf(d, B);
		const pt = (x, y) => [B[0] * x + B[2] * y + B[4], B[1] * x + B[3] * y + B[5]];
		const limb = { hl: "rim" };
		const parts = [];

		// Piernas (giran sobre la cadera; empiezan un poco por debajo del torso para que no se vea la unión)
		parts.push(K.fill(K.rot(K.rect(cx - u, ny + 2 * u - r, u, 2 * u + r, r), p.ll, cx - 0.5 * u, ny + 2 * u), pants, limb));
		parts.push(K.fill(K.rot(K.rect(cx, ny + 2 * u - r, u, 2 * u + r, r), -p.rl, cx + 0.5 * u, ny + 2 * u), pants, limb));
		// Torso
		parts.push(K.fill(body(K.rect(cx - u, ny, 2 * u, 2 * u, r)), shirt, { hl: "both", spotX: 0.22, spotY: 0.18 }));
		if (o.belt !== false) parts.push(K.deco(body(K.rect(cx - u + 4, ny + 2 * u - 0.24 * u, 2 * u - 8, 0.16 * u)), K.colorsOf(pants)[2], { opacity: 0.35 }));

		// Brazos (sobre el hombro)
		const shoulderL = [cx - 1.5 * u, ny + 0.5 * u];
		const shoulderR = [cx + 1.5 * u, ny + 0.5 * u];
		const arm = (x, ang, pivot) => body(K.rot(K.rect(x, ny, u, 2 * u, r), ang, pivot[0], pivot[1]));
		const sleeve = (x, ang, pivot) => body(K.rot(K.rect(x - 2, ny - 2, u + 4, 0.78 * u, r), ang, pivot[0], pivot[1]));
		const armParts = (side) => {
			const left = side === "l";
			const ang = left ? p.la : -p.ra;
			const x = left ? cx - 2 * u : cx + u;
			const pivot = left ? shoulderL : shoulderR;
			const list = [K.fill(arm(x, ang, pivot), skin, limb)];
			if (o.sleeves !== false) list.push(K.fill(sleeve(x, ang, pivot), shirt, { hl: "rim", shade: false }));
			return list;
		};
		const front = o.front || [];
		if (!front.includes("l")) parts.push(...armParts("l"));
		if (!front.includes("r")) parts.push(...armParts("r"));

		// Cabeza
		const hx = cx;
		const hy = ny - 0.62 * u;
		const headTx = (d) => body(K.rot(d, p.head, cx, ny));
		parts.push(K.fill(headTx(K.rect(hx - 0.66 * u, hy - 0.6 * u, 1.32 * u, 1.24 * u, 0.4 * u)), skin, { hl: "both", spotX: 0.25, spotY: 0.2 }));
		parts.push(...face(o, hx, hy, u, headTx));

		if (front.includes("l")) parts.push(...armParts("l"));
		if (front.includes("r")) parts.push(...armParts("r"));

		const L = 1.5 * u;
		const handL = pt(shoulderL[0] - L * Math.sin((p.la * Math.PI) / 180), shoulderL[1] + L * Math.cos((p.la * Math.PI) / 180));
		const handR = pt(shoulderR[0] + L * Math.sin((p.ra * Math.PI) / 180), shoulderR[1] + L * Math.cos((p.ra * Math.PI) / 180));
		return { parts, hands: { l: handL, r: handR }, head: pt(hx, hy) };
	}

	function face(o, hx, hy, u, tx) {
		const parts = [];
		const kind = o.face || "smile";
		const eye = (x, y) => K.deco(tx(K.ellipse(x, y, 0.075 * u, 0.13 * u)), FACE);
		const stroke = (d, w = 0.075) => K.deco(tx(d), null, { stroke: FACE, sw: w * u });
		const smile = () => stroke(`M${hx - 0.27 * u} ${hy + 0.16 * u}Q${hx} ${hy + 0.42 * u} ${hx + 0.27 * u} ${hy + 0.16 * u}`);
		const grin = (w = 0.3, h = 0.34) =>
			K.deco(
				tx(`M${hx - w * u} ${hy + 0.1 * u}L${hx + w * u} ${hy + 0.1 * u}Q${hx + w * u} ${hy + (0.1 + h) * u} ${hx} ${hy + (0.1 + h) * u}Q${hx - w * u} ${hy + (0.1 + h) * u} ${hx - w * u} ${hy + 0.1 * u}Z`),
				MOUTH,
				{ stroke: FACE, sw: 0.06 * u },
			);

		if (o.blind) {
			// Venda alrededor de los ojos con el nudo a un lado
			const col = o.blind === true ? "red" : o.blind;
			parts.push(K.fill(tx(K.box(hx, hy - 0.1 * u, 1.5 * u, 0.36 * u, 0.12 * u, -4)), col, { pop: true, hl: "rim" }));
			parts.push(K.fill(tx(K.box(hx + 0.86 * u, hy - 0.02 * u, 0.42 * u, 0.17 * u, 0.08 * u, 28)), col, { hl: false, inner: false }));
			parts.push(K.fill(tx(K.box(hx + 0.84 * u, hy + 0.16 * u, 0.36 * u, 0.15 * u, 0.07 * u, 62)), col, { hl: false, inner: false }));
		} else if (kind === "laugh") {
			parts.push(stroke(`M${hx - 0.32 * u} ${hy - 0.02 * u}L${hx - 0.21 * u} ${hy - 0.16 * u}L${hx - 0.1 * u} ${hy - 0.02 * u}`, 0.07));
			parts.push(stroke(`M${hx + 0.1 * u} ${hy - 0.02 * u}L${hx + 0.21 * u} ${hy - 0.16 * u}L${hx + 0.32 * u} ${hy - 0.02 * u}`, 0.07));
		} else if (kind === "angry") {
			parts.push(eye(hx - 0.22 * u, hy - 0.02 * u), eye(hx + 0.22 * u, hy - 0.02 * u));
			parts.push(stroke(`M${hx - 0.36 * u} ${hy - 0.26 * u}L${hx - 0.1 * u} ${hy - 0.16 * u}`, 0.08));
			parts.push(stroke(`M${hx + 0.36 * u} ${hy - 0.26 * u}L${hx + 0.1 * u} ${hy - 0.16 * u}`, 0.08));
		} else if (kind !== "none") {
			parts.push(eye(hx - 0.22 * u, hy - 0.06 * u), eye(hx + 0.22 * u, hy - 0.06 * u));
		}
		if (o.band) {
			parts.push(K.fill(tx(K.box(hx, hy - 0.42 * u, 1.38 * u, 0.2 * u, 0.08 * u, -3)), o.band, { hl: "rim", inner: true }));
		}
		const mouth = o.mouth || kind;
		if (mouth === "smile") parts.push(smile());
		else if (mouth === "grin" || mouth === "laugh") parts.push(grin());
		else if (mouth === "wow") parts.push(K.deco(tx(K.ellipse(hx, hy + 0.27 * u, 0.12 * u, 0.15 * u)), MOUTH, { stroke: FACE, sw: 0.06 * u }));
		else if (mouth === "grit" || mouth === "angry") {
			parts.push(K.deco(tx(K.rect(hx - 0.28 * u, hy + 0.14 * u, 0.56 * u, 0.2 * u, 0.06 * u)), "#FFFFFF", { stroke: FACE, sw: 0.06 * u }));
			parts.push(stroke(`M${hx - 0.28 * u} ${hy + 0.24 * u}L${hx + 0.28 * u} ${hy + 0.24 * u}`, 0.04));
		} else if (mouth === "roar") parts.push(grin(0.36, 0.44));
		return parts;
	}

	// Silueta simple (cabeza + torso + piernas + brazos) como un solo trazado, para iconos pequeños
	function silhouette(cx, ny, u, pose = {}) {
		return r6({ cx, ny, u, pose, face: "none", sleeves: false, belt: false }).parts.filter((p) => p.kind === "fill").map((p) => p.d);
	}

	window.Char = { r6, silhouette };
})();
