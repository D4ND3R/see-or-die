--[==[
================================================================================
	GUÍA DE SEE OR DIE — 14 · SONIDO Y EFECTOS
	AudioConfig · SoundLibrary · SfxController · MusicController · VfxController ·
	EffectService/EffectsConfig/EffectsClient · GroundFx · ExplosionFx · CameraShake ·
	WorldFxClient · UiVfxController
================================================================================

--------------------------------------------------------------------------------
1. DÓNDE ESTÁ CADA SONIDO (SoundLibrary + AudioConfig)
--------------------------------------------------------------------------------
	La idea: todo el audio propio va en 5 archivos grandes (SoundLibrary.Files) y
	cada efecto o canción es un TROZO de uno de ellos (Sound.PlaybackRegion). Así se
	suben 5 audios en vez de cientos.
	  · SoundLibrary (Shared > Modules) dice dónde está cada trozo. Lo GENERA
	    tools/assets/generate_modules.py: no lo edites a mano.
	  · AHORA MISMO los 5 Files tienen Id = "" (el audio propio aún no está subido).
	    Mientras tanto suenan los sonidos públicos de AudioConfig.Fallbacks y la
	    música de respaldo de AudioConfig.Music.FallbackPlaylists (biblioteca de
	    Roblox; los créditos los añaden solos). Sin errores.
	  · AudioConfig (Settings) es lo que se edita a mano: volúmenes, listas de
	    canciones, pasos por material del suelo (Footsteps), sonidos de reserva.

	Grupos (SoundService): Music, Ambience, SFX, UI. Se ajustan en Studio; el panel
	SETTINGS cambia el volumen de cada jugador encima (MusicVolume, SfxVolume).

--------------------------------------------------------------------------------
2. REPRODUCIR SONIDOS (SfxController, solo cliente)
--------------------------------------------------------------------------------
		local SfxController = require(Shared.Controllers.SfxController)
		SfxController.Play("UIPress", { Group = "Ui" })     -- 2D (interfaz)
		SfxController.PlayAt("Dash", personaje.HumanoidRootPart)  -- 3D en un sitio
	name = clave de SoundLibrary.Sfx (o de AudioConfig.Fallbacks). Opciones: Volume,
	Pitch, Group ("Sfx" | "Ui"), Looped, RollOffMax. Devuelve el Sound (se borra solo
	salvo Looped). SetGroupEnabled / SetGroupVolume / IsAvailable.
	El servidor NO reproduce sonidos: manda un ruido (NoiseService) o un efecto
	(EffectService) y cada cliente lo hace sonar.

--------------------------------------------------------------------------------
3. LA MÚSICA (MusicController, la arranca HudClient)
--------------------------------------------------------------------------------
	Elige la lista según tu situación y pasa de canción en canción con fundido:
	  Lobby (en el lobby o esperando) · Survivor (en partida o mirando) · Blind (en
	  partida como ciego) · Final (los últimos 30 s de la ronda).
	Cada canción suena entera y luego otra de la misma lista. El ambiente (lobby o
	mapa) es un bucle aparte (grupo Ambience).
	PlaySting() = fanfarria de victoria (la usa la cinemática). SetEnabled(bool) =
	botón de música. GetCurrentTitle() = título de lo que suena.

--------------------------------------------------------------------------------
4. PARTÍCULAS DEL JUEGO (VfxController, solo cliente)
--------------------------------------------------------------------------------
	Plantillas editables en ReplicatedStorage > Assets > VFX > Gameplay > <Efecto>:
	  una Part invisible con Attachments "Layer1", "Layer2"... y dentro
	  ParticleEmitters con los atributos EmitCount (cuántas) y EmitDelay (cuándo).
	  Atributo CleanupAfter de la Part = cuándo se borra.
		VfxController.Play("DashBurst", root, { Follow = true, Scale = 1, Direction = v })
	Clona la plantilla en el cliente, emite cada capa y la borra. Devuelve una función
	para cortarlo. Respeta el ajuste del jugador "Visual effects" (Vfx).
	Para retocar un efecto: cambia colores, tamaños o EmitCount en su plantilla.
	Vienen del pack ECHO (ReplicatedStorage > EchoFXPack, de terceros).

--------------------------------------------------------------------------------
5. EFECTOS QUE MANDA EL SERVIDOR (EffectService → EffectsClient)
--------------------------------------------------------------------------------
	Cuando algo del servidor tiene que verse en todos los clientes (un golpe, un
	escudo, una explosión...):
		EffectService.Play("ShieldBlock", parteOPosición, excepto?)
	→ EffectRemote → cada EffectsClient busca "ShieldBlock" en Settings >
	EffectsConfig y hace todo lo que diga:
	  Vfx = "ShieldActivate"   partículas (VfxController)
	  Sound = "ShieldBreak"    sonido (SfxController)
	  Follow = true            que siga a la parte
	  Scale = 1.8              tamaño
	  Ground = { Type = "Crater", Radius = 6, ... }   rocas del suelo (GroundFx)
	  Shake = { Radius = 55, Power = 0.5, Time? }      sacudida de cámara cercana
	"excepto" = un jugador que ya lo vio en local (quien usó la habilidad).
	EffectsClient también hace efectos que no pide nadie: eliminaciones, llegada al
	mapa (TeleportedAt), saltos y aterrizajes propios.

--------------------------------------------------------------------------------
6. ROCAS, EXPLOSIONES Y SACUDIDAS (todo local, nada replicado)
--------------------------------------------------------------------------------
	GroundFx (Shared > Controllers): rocas que salen del suelo copiando su material y
	color: Crater(posición, opciones) · Trail(parte, opciones) · Debris(...) ·
	FromEffect(nombre de EffectsConfig, objetivo). Con límite de piezas y nada lejos
	de la cámara.
	ExplosionFx: cohete y explosión del RPG y de la autodestrucción. El servidor
	manda ReplicatedStorage > RPG_GlobalFX ("Rocket", ...) / ("Explosion", ...) →
	ExplosionFxClient.
	CameraShake: Shake(fuerza, segundos) · ShakeAt(posición, radio, fuerza, s?). Se
	aplica después de la cámara del juego; varias a la vez: manda la más fuerte.
	Respeta el ajuste "Camera effects".
	¿Por qué local? Cientos de piezas y partículas creadas en el servidor se
	replican a todos y dan lag. Así el servidor solo calcula el daño.

--------------------------------------------------------------------------------
7. EFECTOS DE ESTADO EN EL MUNDO (WorldFxClient)
--------------------------------------------------------------------------------
	Dibuja, a partir de atributos y etiquetas que pone el servidor: monedas que giran
	y flotan (etiqueta MapCoin), el escudo (ShieldUntil), el fantasma (Ghost), las
	minas (parpadean y pitan) y la esfera de la autodestrucción (ChannelEnds).

--------------------------------------------------------------------------------
8. EFECTOS DE LA INTERFAZ
--------------------------------------------------------------------------------
	UiVfxController (parte 10): rebote, anillo y sonido en cada botón, entrada de
	paneles, partículas de UI (presets de UiEffectData, también generado: no lo edites
	a mano).

--------------------------------------------------------------------------------
9. CUANDO SUBAS TU AUDIO
--------------------------------------------------------------------------------
	1. Sube los archivos a Roblox (Creator Dashboard o Asset Manager) y apunta sus
	   ids en assets/audio-ids.json (carpeta del proyecto).
	2. Vuelve a generar SoundLibrary con tools/assets/generate_modules.py (o pon a
	   mano el Id de cada archivo en SoundLibrary.Files).
	3. Desde ese momento suenan los tuyos en vez de los de reserva.
]==]

return nil
