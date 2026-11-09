--!strict
--[[
	TutorialConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > TutorialConfig

	Pasos del tutorial para jugadores nuevos (TutorialService en el servidor, TutorialClient
	en el cliente). La zona está en ServerStorage > Tutorial (editable en Studio): el
	servidor la pone en Workspace cuando alguien empieza el tutorial y la quita cuando ya
	no queda nadie.

	Cada paso se completa de una forma (Kind):
	  "Ring"     pisando el anillo Ring_<Id> de la zona
	  "Dash"     haciendo un dash
	  "Slide"    deslizándose (tecla C)
	  "Hit"      golpeando al muñeco de práctica con el arma (se te da en ese paso)
	  "Coins"    recogiendo todas las monedas (partes con el atributo TutorialCoin)
	El texto cambia según el dispositivo: teclado, táctil o mando.

	Premio al terminar: RewardsConfig.Tutorial. Durante el tutorial llevas las habilidades
	de Abilities (en este orden: Q, R...) aunque no las tengas equipadas.
]]

export type Step = {
	Id: string,
	Kind: string,
	Title: string,
	Keyboard: string,
	Touch: string,
	Gamepad: string,
}

local TutorialConfig = {}

TutorialConfig.Abilities = { "Leap", "Decoy" }
TutorialConfig.FallMargin = 25 -- studs por debajo de la zona: vuelves al último anillo
TutorialConfig.PromptDelay = 1.5 -- s tras pulsar JUGAR hasta que sale la pregunta

TutorialConfig.Steps = {
	{
		Id = "Move",
		Kind = "Ring",
		Title = "MOVE",
		Keyboard = "Use WASD to walk into the green ring.",
		Touch = "Use the joystick on the left to walk into the green ring.",
		Gamepad = "Use the left stick to walk into the green ring.",
	},
	{
		Id = "Jump",
		Kind = "Ring",
		Title = "JUMP",
		Keyboard = "Press SPACE to jump onto the blue block.",
		Touch = "Tap the jump button to jump onto the blue block.",
		Gamepad = "Press A to jump onto the blue block.",
	},
	{
		Id = "Sprint",
		Kind = "Ring",
		Title = "SPRINT",
		Keyboard = "Hold SHIFT to sprint to the next ring.",
		Touch = "Tap the sprint button and run to the next ring.",
		Gamepad = "Press the left stick (L3) to sprint to the next ring.",
	},
	{
		Id = "Dash",
		Kind = "Dash",
		Title = "DASH",
		Keyboard = "Press E to dash forward.",
		Touch = "Tap the DASH button to dash forward.",
		Gamepad = "Press B to dash forward.",
	},
	{
		Id = "Leap",
		Kind = "Ring",
		Title = "SUPER JUMP",
		Keyboard = "Press Q to use your Super Jump ability and reach the pink ring on the ledge.",
		Touch = "Tap the Super Jump button to reach the pink ring on the ledge.",
		Gamepad = "Press X to use your Super Jump and reach the pink ring on the ledge.",
	},
	{
		Id = "Slide",
		Kind = "Slide",
		Title = "SLIDE",
		Keyboard = "Press C to slide along the ground. Survivors whistle automatically every 30 seconds: keep moving!",
		Touch = "Tap SLIDE to slide along the ground. Survivors whistle automatically every 30 seconds: keep moving!",
		Gamepad = "Press Y to slide along the ground. Survivors whistle automatically every 30 seconds: keep moving!",
	},
	{
		Id = "Blind",
		Kind = "Ring",
		Title = "SNEAK PAST THE BLIND",
		Keyboard = "The Blind can't see you, but it HEARS you. Walk past it to the red ring: don't sprint or dash near it!",
		Touch = "The Blind can't see you, but it HEARS you. Walk past it to the red ring: don't sprint or dash near it!",
		Gamepad = "The Blind can't see you, but it HEARS you. Walk past it to the red ring: don't sprint or dash near it!",
	},
	{
		Id = "Weapon",
		Kind = "Hit",
		Title = "FIGHT",
		Keyboard = "Press F to take out your weapon, then click to hit the dummy.",
		Touch = "Tap the weapon button, then tap the screen to hit the dummy.",
		Gamepad = "Press D-pad left to take out your weapon, then RT to hit the dummy.",
	},
	{
		Id = "Coins",
		Kind = "Coins",
		Title = "COINS",
		Keyboard = "Collect the 3 coins. In rounds, coins buy abilities, skins and weapons in the shop.",
		Touch = "Collect the 3 coins. In rounds, coins buy abilities, skins and weapons in the shop.",
		Gamepad = "Collect the 3 coins. In rounds, coins buy abilities, skins and weapons in the shop.",
	},
	{
		Id = "Finish",
		Kind = "Ring",
		Title = "FINISH",
		Keyboard = "Step into the glowing ring by the portal to finish and claim your reward!",
		Touch = "Step into the glowing ring by the portal to finish and claim your reward!",
		Gamepad = "Step into the glowing ring by the portal to finish and claim your reward!",
	},
} :: { Step }

-- Tarjeta del tutorial: icono, tecla / botón / gesto de cada paso y botón del HUD
-- (HudGui > AbilityBar) que late en móvil y mando
TutorialConfig.Hints = {
	Move = { Icon = "🏃", Keyboard = "WASD", Gamepad = "LEFT STICK", Touch = "JOYSTICK" },
	Jump = { Icon = "⬆️", Keyboard = "SPACE", Gamepad = "A", Touch = "JUMP" },
	Sprint = { Icon = "⚡", Keyboard = "SHIFT", Gamepad = "L3", Touch = "SPRINT" },
	Dash = { Icon = "💨", Keyboard = "E", Gamepad = "B", Touch = "DASH", HudSlot = "DashSlot" },
	Leap = { Icon = "🚀", Keyboard = "Q", Gamepad = "X", Touch = "TAP SLOT 1", HudSlot = "Slot1" },
	Slide = { Icon = "🛝", Keyboard = "C", Gamepad = "Y", Touch = "SLIDE" },
	Blind = { Icon = "🙈", Keyboard = "WALK", Gamepad = "WALK", Touch = "WALK" },
	Weapon = { Icon = "⚔️", Keyboard = "CLICK", Gamepad = "RT", Touch = "TAP", HudSlot = "WeaponSlot" },
	Coins = { Icon = "🪙", Keyboard = "GO!", Gamepad = "GO!", Touch = "GO!" },
	Finish = { Icon = "🏁", Keyboard = "GO!", Gamepad = "GO!", Touch = "GO!" },
}

return TutorialConfig
