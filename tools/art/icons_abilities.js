/*
	icons_abilities.js — iconos de habilidades (bloque D de prompt.md), 512×512 transparentes.
	El juego los pone sobre una tarjeta del color de la rareza.
*/
(function () {
	"use strict";
	const K = window.Kit;
	const { fill, line, deco, glow, rect, box, circle, ellipse, ring, poly, star, sparkle, ngon, arc, heart, bolt, note, rot, move, scale, flipX } = K;
	const G = { group: "abilities" };
	const brown = K.tri("#B5774A");
	const brick = K.tri("#E07A4E");
	const tan = ["#FFE7CF", "#F2B784", "#8A4A20"];

	// Espada vertical (punta arriba) centrada en x, con la cruz en guardY
	function sword(x, guardY, len, blade = "steel", hilt = "gold") {
		return [
			fill(poly([[x - 22, guardY], [x - 22, guardY - len + 46], [x, guardY - len], [x + 22, guardY - len + 46], [x + 22, guardY]], 6), blade, { hl: "rim" }),
			deco(`M${x} ${guardY - 12}L${x} ${guardY - len + 40}`, null, { stroke: "#FFFFFF", sw: 7, opacity: 0.7 }),
			fill(box(x, guardY + 12, 128, 30, 15), hilt, { hl: "rim" }),
			fill(rect(x - 14, guardY + 26, 28, 76, 9), "wood", { hl: "rim" }),
			fill(circle(x, guardY + 112, 20), hilt, { hl: "rim" }),
		];
	}

	//--------------------------------------------------------------------------------
	// Superviviente
	//--------------------------------------------------------------------------------
	K.icon("AbilityDecoy", G, () => ({
		ink: "#2A1660",
		parts: [
			fill(rect(96, 130, 236, 320, 44), "purple"),
			fill(circle(214, 348, 78), "navy", { hl: "rim" }),
			fill(circle(214, 348, 42), "slate", { hl: "spot" }),
			fill(circle(214, 222, 38), "navy", { hl: "rim" }),
			fill(circle(214, 222, 17), "slate", { hl: false }),
			fill(note(404, 168, 170, 10), "pink", { pop: true }),
			fill(note(402, 372, 118, -12), "sky", { pop: true }),
		],
	}));

	K.icon("AbilityLeap", G, () => ({
		ink: "#0E3E6E",
		parts: [
			// Ala en el talón
			fill("M128 236C80 168 20 160 8 196C-6 214 12 238 34 244C4 258 6 290 40 296C18 316 40 344 76 334L132 302Z", "white"),
			deco("M120 250L40 210M118 272L40 268M118 292L58 314", null, { stroke: "#9AA8D6", sw: 8 }),
			// Zapatilla
			fill("M104 344L108 214Q110 190 134 190L210 194Q226 196 234 210L280 262Q310 280 366 284Q440 290 440 334L440 348L104 348Z", "sky"),
			fill("M366 284Q440 290 440 334L440 348L344 348Q338 304 366 284Z", "white", { hl: "rim" }),
			fill(rect(88, 334, 368, 54, 27), "white", { hl: "rim" }),
			deco(rect(100, 356, 344, 10, 5), "#E22832", { opacity: 0.85 }),
			deco("M220 236L248 222M240 260L270 246M262 282L292 268", null, { stroke: "#FFFFFF", sw: 10 }),
			line("M150 430L250 430", 18, "white"),
			line("M290 430L340 430", 18, "white"),
		],
	}));

	K.icon("AbilityStealth", G, () => {
		// Huella de zapatilla: puntera y talón
		const sole = (cx, cy, deg) => [
			fill(rot(move(ellipse(0, -62, 66, 92), cx, cy), deg, cx, cy), "slate", { hl: "rim" }),
			fill(rot(move(ellipse(0, 86, 52, 58), cx, cy), deg, cx, cy), "slate", { hl: "rim" }),
		];
		return {
			ink: "#3C1020",
			parts: [
				sole(196, 270, -14),
				sole(330, 236, 12),
				fill(box(256, 256, 312, 44, 0, -45), "red", { pop: true, hl: "rim" }),
				fill(ring(256, 256, 206, 160), "red", { rule: "evenodd", pop: true }),
			],
		};
	});

	K.icon("AbilityAdrenaline", G, () => ({
		ink: "#5A0E1A",
		parts: [
			fill(heart(236, 270, 400), "red"),
			fill(bolt(306, 250, 330, 8), "gold", { pop: true }),
		],
	}));

	K.icon("AbilityHeal", G, () => {
		const holes = [];
		for (const t of [-1, 1]) {
			for (const [dx, dy] of [[-150, -18], [-150, 18], [-120, 0], [-176, 0]]) {
				const [x, y] = [256 + t * dx, 256 + t * dy];
				holes.push(deco(rot(circle(x, y, 8), -40, 256, 256), "#C98656", { opacity: 0.8 }));
			}
		}
		return {
			ink: "#6A2E10",
			parts: [
				fill(box(256, 256, 470, 160, 80, -40), tan),
				holes,
				fill(box(256, 256, 170, 124, 22, -40), ["#FFFFFF", "#FFF0DE", "#8A4A20"], { hl: "rim" }),
				fill(poly([[226, 176], [286, 176], [286, 226], [336, 226], [336, 286], [286, 286], [286, 336], [226, 336], [226, 286], [176, 286], [176, 226], [226, 226]], 10), "green", { pop: true }),
			],
		};
	});

	K.icon("AbilityGrapple", G, () => {
		const P = (d) => rot(d, 32, 256, 256);
		return {
			ink: "#1E2650",
			parts: [
				line(P("M256 360C250 430 170 420 140 470C120 500 80 500 60 480"), 24, "wood"),
				line(P("M256 170C196 160 156 200 166 258"), 30, "steel"),
				line(P("M256 170C316 160 356 200 346 258"), 30, "steel"),
				fill(P(poly([[140, 262], [166, 214], [190, 262]], 6)), "steel", { hl: "rim" }),
				fill(P(poly([[322, 262], [346, 214], [372, 262]], 6)), "steel", { hl: "rim" }),
				fill(P(rect(238, 120, 36, 230, 14)), "steel"),
				fill(P(poly([[232, 128], [256, 64], [280, 128]], 6)), "steel", { hl: "rim" }),
				fill(P(ring(256, 366, 30, 13)), "slate", { rule: "evenodd", hl: "rim" }),
			],
		};
	});

	K.icon("AbilityBlink", G, () => {
		const ghost = Char.silhouette(150, 186, 40, { la: 20, ra: 20 });
		const solid = Char.r6({ cx: 368, ny: 186, u: 40, shirt: "purple", pants: "navy", pose: { la: 30, ra: 150 }, face: "smile" });
		return {
			ink: "#2A1660",
			parts: [
				ghost.map((d) => deco(d, "#CD96FF", { opacity: 0.45 })),
				ghost.map((d) => deco(d, null, { stroke: "#8246EB", sw: 8, dash: [18, 16], opacity: 0.9 })),
				deco(arc(259, 210, 120, 205, 335), null, { stroke: "#FFFFFF", sw: 14, dash: [2, 30] }),
				solid.parts,
				fill(sparkle(450, 120, 44), "gold", { pop: true, hl: false }),
				fill(sparkle(272, 356, 30), "gold", { pop: true, hl: false }),
				fill(sparkle(80, 120, 28), "pink", { pop: true, hl: false }),
			],
		};
	});

	K.icon("AbilityShield", G, () => {
		const shield = "M256 60C330 104 392 106 436 94C448 262 386 384 256 456C126 384 64 262 76 94C120 106 182 104 256 60Z";
		return {
			ink: "#18206E",
			parts: [
				glow(shield, "#82E6FF", 26, { opacity: 0.7 }),
				fill(shield, "blue"),
				fill(scale(shield, 0.74, 0.74, 256, 250), "sky"),
				fill(sparkle(256, 246, 104), "white", { pop: true, hl: false }),
			],
		};
	});

	K.icon("AbilityParry", G, () => ({
		ink: "#2A2450",
		parts: [
			sword(256, 330, 270).map((p) => ({ ...p, d: rot(p.d, -38, 256, 200) })),
			sword(256, 330, 270).map((p) => ({ ...p, d: rot(p.d, 38, 256, 200) })),
			fill(star(256, 168, 104, 52, 8, -90, 6), "gold", { pop: true }),
			fill(star(256, 168, 52, 26, 8, -68, 3), "white", { hl: false, inner: false }),
		],
	}));

	K.icon("AbilityGhost", G, () => {
		const lav = ["#FFFFFF", "#E2DAFF", "#4E3794"];
		const bodyD =
			"M136 400L136 220C136 128 192 72 256 72C320 72 376 128 376 220L376 400Q356 436 330 408Q306 380 282 410Q256 440 230 410Q206 380 182 408Q156 436 136 400Z";
		return {
			ink: "#3D2A7A",
			parts: [
				glow(bodyD, "#CD96FF", 20, { opacity: 0.55 }),
				fill(ellipse(118, 262, 44, 28, -30), lav, { hl: "rim" }),
				fill(ellipse(394, 262, 44, 28, 30), lav, { hl: "rim" }),
				fill(rot(bodyD, 6, 256, 256), lav),
				deco(rot(ellipse(214, 212, 22, 32), 6, 256, 256), "#2A1660"),
				deco(rot(ellipse(298, 212, 22, 32), 6, 256, 256), "#2A1660"),
				deco(rot(circle(206, 200, 8), 6, 256, 256), "#FFFFFF"),
				deco(rot(circle(290, 200, 8), 6, 256, 256), "#FFFFFF"),
				deco(rot(ellipse(256, 280, 22, 26), 6, 256, 256), "#6B1430"),
				deco(rot(ellipse(184, 262, 22, 12), 6, 256, 256), "#FF8FC8", { opacity: 0.7 }),
				deco(rot(ellipse(330, 262, 22, 12), 6, 256, 256), "#FF8FC8", { opacity: 0.7 }),
				fill(sparkle(430, 100, 36), "gold", { pop: true, hl: false }),
			],
		};
	});

	//--------------------------------------------------------------------------------
	// Ciego
	//--------------------------------------------------------------------------------
	K.icon("AbilityLunge", G, () => ({
		ink: "#5A0E1A",
		parts: [
			line("M24 196L96 196", 26, "white"),
			line("M6 262L84 262", 26, "white"),
			line("M24 328L96 328", 26, "white"),
			fill(rect(110, 196, 140, 132, 22), "red"),
			fill(rect(216, 160, 170, 204, 54), "skin"),
			fill(rect(336, 160, 92, 54, 26), "skin", { hl: "rim" }),
			fill(rect(340, 210, 96, 54, 26), "skin", { hl: "rim" }),
			fill(rect(340, 260, 96, 54, 26), "skin", { hl: "rim" }),
			fill(rect(332, 310, 90, 52, 26), "skin", { hl: "rim" }),
			fill(box(318, 336, 132, 54, 27, -8), "skin", { hl: "rim", pop: true }),
			fill(rect(196, 182, 40, 160, 16), "red", { hl: "rim" }),
		],
	}));

	K.icon("AbilityMine", G, () => ({
		ink: "#1B1F33",
		parts: [
			glow(circle(256, 186, 60), "#FF3B3B", 24, { opacity: 0.9 }),
			fill(ellipse(256, 372, 200, 62), "slate"),
			fill("M86 360C86 226 426 226 426 360Z", "dark"),
			fill(rect(90, 334, 332, 42, 20), "gold", { hl: "rim" }),
			deco("M128 340L112 372M176 340L160 372M224 340L208 372M272 340L256 372M320 340L304 372M368 340L352 372M408 340L396 364", null, { stroke: "#2B2B36", sw: 14 }),
			fill(rect(224, 222, 64, 40, 10), "slate", { hl: "rim" }),
			fill(circle(256, 196, 44), "red", { pop: true }),
			line("M256 112L256 86", 16, "gold"),
			line("M190 138L172 120", 16, "gold"),
			line("M322 138L340 120", 16, "gold"),
		],
	}));

	K.icon("AbilityScream", G, () => ({
		ink: "#4A0C1E",
		parts: [
			line(arc(256, 256, 214, 145, 215), 22, "white"),
			line(arc(256, 256, 214, -35, 35), 22, "white"),
			line(arc(256, 256, 262, 155, 205), 20, "white"),
			line(arc(256, 256, 262, -25, 25), 20, "white"),
			fill(ellipse(256, 256, 150, 128), "red"),
			fill(ellipse(256, 266, 112, 92), K.tri("#5A1428"), { hl: false }),
			fill(rect(170, 180, 172, 36, 14), "white", { hl: "rim" }),
			fill(ellipse(256, 328, 70, 34), "pink", { hl: "rim" }),
		],
	}));

	K.icon("AbilityStomp", G, () => ({
		ink: "#2E1A10",
		parts: [
			fill(rect(30, 388, 452, 72, 24), brown),
			deco("M256 392L230 430L262 446M256 392L300 424L286 452M256 392L180 410", null, { stroke: "#4A2A14", sw: 9 }),
			fill(ngon(86, 336, 26, 5, -10, 6), "slate", { pop: true }),
			fill(ngon(440, 320, 22, 5, 20, 5), "slate", { pop: true }),
			fill(ngon(400, 250, 16, 5, 0, 4), "slate", { pop: true }),
			fill(ngon(116, 262, 14, 5, 0, 4), "slate", { pop: true }),
			fill("M176 96L306 96L306 248Q386 250 420 290Q440 312 432 350L154 350Q146 330 154 300L176 252Z", K.tri("#9A5A3A")),
			fill(rect(170, 82, 150, 44, 14), K.tri("#7A4428"), { hl: "rim" }),
			deco("M210 150L270 150M210 190L270 190M214 230L274 230", null, { stroke: "#FFE7CF", sw: 10 }),
			fill(rect(146, 342, 300, 40, 16), "dark", { hl: "rim" }),
		],
	}));

	K.icon("AbilityReveal", G, () => {
		const mortar = [];
		for (let i = 0; i < 6; i++) {
			const y = 120 + i * 52;
			mortar.push(`M268 ${y}L454 ${y}`);
			const off = i % 2 ? 300 : 344;
			mortar.push(`M${off} ${y - 52}L${off} ${y}M${off + 88} ${y - 52}L${off + 88} ${y}`);
		}
		return {
			ink: "#3A1208",
			parts: [
				fill(rect(262, 80, 200, 352, 18), brick),
				deco(mortar.join(""), null, { stroke: "#8A3A1A", sw: 8, opacity: 0.8 }),
				line("M300 216L470 168", 18, "gold", { pop: true }),
				line("M300 256L490 256", 18, "gold", { pop: true }),
				line("M300 296L470 344", 18, "gold", { pop: true }),
				fill("M30 256Q156 112 306 256Q156 400 30 256Z", "white", { pop: true }),
				fill(circle(168, 256, 66), "red", { hl: "rim" }),
				deco(circle(168, 256, 30), "#1B1F44"),
				deco(circle(150, 236, 14), "#FFFFFF"),
			],
		};
	});

	K.icon("AbilitySelfDestruct", G, () => ({
		ink: "#141833",
		parts: [
			glow(circle(440, 58, 50), "#FF8028", 18),
			line("M346 132C372 92 416 104 430 64", 18, "wood"),
			fill(star(438, 58, 50, 20, 8, -90, 3), "gold", { pop: true, hl: false }),
			fill(box(334, 154, 86, 64, 12, 42), "slate"),
			fill(circle(236, 296, 168), "dark"),
			fill(circle(228, 306, 86), "white", { hl: "rim", pop: true }),
			deco("M228 306L228 220A86 86 0 0 1 302 349Z", "#FF5F5F", { opacity: 0.85 }),
			deco("M228 306L228 236M228 306L270 330", null, { stroke: "#1B1F44", sw: 12 }),
			deco(circle(228, 306, 10), "#1B1F44"),
		],
	}));

	K.icon("AbilityTerminator", G, () => ({
		ink: "#5A0610",
		parts: [
			glow(ring(256, 256, 200, 160), "#FF3B3B", 18, { opacity: 0.6, rule: "evenodd" }),
			fill(ring(256, 256, 198, 158), "red", { rule: "evenodd" }),
			fill(box(256, 70, 34, 116, 12), "red", { hl: "rim" }),
			fill(box(256, 442, 34, 116, 12), "red", { hl: "rim" }),
			fill(box(70, 256, 116, 34, 12), "red", { hl: "rim" }),
			fill(box(442, 256, 116, 34, 12), "red", { hl: "rim" }),
			fill(ring(256, 256, 74, 48), "red", { rule: "evenodd" }),
			fill(circle(256, 256, 18), "red", { hl: false }),
		],
	}));

	//--------------------------------------------------------------------------------
	// Juggernaut (más agresivos, con borde dorado)
	//--------------------------------------------------------------------------------
	const J = { ink: "#3A1006", rim: "#FFC438" };
	// Llama con la punta hacia arriba (deg la gira), centrada en (cx, cy) con alto h
	const FLAME = "M50 0C70 30 100 46 100 72C100 92 78 108 50 108C22 108 0 92 0 72C0 50 24 40 30 18C38 34 44 36 50 0Z";
	const flame = (cx, cy, h, deg) => move(rot(scale(FLAME, h / 108, h / 108, 50, 54), deg, 50, 54), cx - 50, cy - 54);

	K.icon("AbilityJuggernautCharge", G, () => ({
		...J,
		parts: [
			fill(flame(120, 300, 220, -90), "lava"),
			fill(flame(150, 200, 150, -80), "orange"),
			fill(flame(150, 390, 140, -100), "orange"),
			fill("M180 352L180 230C180 150 246 106 318 106C398 106 452 166 452 240L452 352Z", "steel"),
			fill("M236 136C204 84 150 70 112 92C152 104 184 136 196 178Z", "gold", { pop: true }),
			fill("M394 128C420 74 470 62 500 82C462 96 440 128 430 170Z", "gold", { pop: true }),
			fill(rect(330, 216, 116, 32, 14), "dark", { hl: false }),
			fill(rect(176, 320, 280, 56, 18), "red", { hl: "rim" }),
			deco(circle(214, 348, 9), "#FFE7CF"),
			deco(circle(420, 348, 9), "#FFE7CF"),
		],
	}));

	K.icon("AbilityJuggernautSmash", G, () => {
		const fist = (x) => [
			fill(rect(x + 18, 40, 104, 140, 22), "red"),
			fill(rect(x + 6, 150, 128, 50, 18), "gold", { hl: "rim" }),
			fill(rect(x, 186, 140, 156, 40), "red"),
			fill(rect(x + 8, 304, 30, 48, 14), "red", { hl: "rim" }),
			fill(rect(x + 40, 308, 30, 48, 14), "red", { hl: "rim" }),
			fill(rect(x + 72, 308, 30, 48, 14), "red", { hl: "rim" }),
			fill(rect(x + 104, 304, 30, 48, 14), "red", { hl: "rim" }),
		];
		return {
			...J,
			parts: [
				fill(star(256, 372, 150, 76, 10, -90, 6), "orange"),
				fill(rect(20, 372, 472, 80, 26), brown),
				deco("M256 376L226 420L262 446M256 376L300 410L286 446M120 380L100 430M400 380L420 430", null, { stroke: "#4A2A14", sw: 10 }),
				fist(98),
				fist(274),
				fill(ngon(56, 300, 28, 5, -10, 6), "slate", { pop: true }),
				fill(ngon(462, 286, 26, 5, 20, 6), "slate", { pop: true }),
				fill(ngon(40, 210, 18, 5, 0, 4), "slate", { pop: true }),
				fill(ngon(474, 196, 16, 5, 0, 4), "slate", { pop: true }),
			],
		};
	});

	K.icon("AbilityJuggernautRoar", G, () => ({
		...J,
		parts: [
			line(arc(256, 270, 214, 140, 220), 24, "orange"),
			line(arc(256, 270, 214, -40, 40), 24, "orange"),
			line(arc(256, 270, 260, 150, 210), 22, "gold"),
			line(arc(256, 270, 260, -30, 30), 22, "gold"),
			fill(rect(124, 96, 264, 300, 86), "skin"),
			fill("M124 196L124 170C124 120 170 84 256 84C342 84 388 120 388 170L388 196Z", "steel"),
			fill(poly([[204, 92], [226, 30], [248, 88]], 6), "steel", { hl: "rim" }),
			fill(poly([[264, 88], [286, 30], [308, 92]], 6), "steel", { hl: "rim" }),
			fill(box(256, 214, 290, 54, 18, -3), "red", { pop: true, hl: "rim" }),
			fill("M176 270L336 270Q340 366 256 372Q172 366 176 270Z", K.tri("#5A1428"), { hl: false, pop: true }),
			fill(poly([[190, 268], [214, 268], [202, 300]], 3), "white", { hl: false, inner: false }),
			fill(poly([[298, 268], [322, 268], [310, 300]], 3), "white", { hl: false, inner: false }),
			fill(ellipse(256, 344, 46, 20), "pink", { hl: false }),
		],
	}));
})();
