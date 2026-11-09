# Backup — 24/10/2026, antes de los menús, pantallas de carga y el nuevo estilo de paneles

Copia de todo lo que había antes de la actualización de pantallas (carga, menú principal,
créditos, ajustes, espectear, paneles estilo Super Bomb Survival, barras nuevas, arreglos de mapas).

- `src/`, `tools/`, `assets/`, `README.md`, `default.project.json`, `sourcemap.json`:
  copia de la carpeta del proyecto tal cual estaba.
- `studio/*.rbxm`: el place "Test" exportado desde Studio, un archivo por servicio
  (Workspace sin terreno ni cámara, ReplicatedStorage, ServerScriptService,
  ServerStorage con los mapas, StarterGui, StarterPlayer, Lighting, SoundService).
  `Terrain.rbxm` tiene el terreno como `TerrainRegion`.

## Cómo restaurar en Studio

1. Borra (o mueve a otra carpeta) lo que quieras sustituir del servicio.
2. Clic derecho sobre el servicio → **Insert from File…** → elige su `.rbxm`
   (los hijos se insertan dentro del servicio que tengas seleccionado; si caen en
   Workspace, arrástralos a su sitio).
3. Terreno: inserta `Terrain.rbxm` y ejecuta en la barra de comandos
   `workspace.Terrain:PasteRegion(workspace.TerrainBackup, workspace.TerrainBackup.ExtentsMin, true)`
   y luego borra `TerrainBackup`.

Para volver al código anterior sin Studio, copia `src/` sobre el `src/` del proyecto y
súbelo con `tools/push_to_studio.luau`.
