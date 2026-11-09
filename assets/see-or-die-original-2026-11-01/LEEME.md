# SEE OR DIE — paquete visual original

Creado desde cero para la lista del 1 de noviembre de 2026. No se reutilizó arte, imágenes ni referencias visuales del proyecto anterior.

## Revisar el arte

Abre `index.html`. La galería funciona sin conexión y permite cambiar el fondo de revisión. `previews/` contiene hojas de contacto y un informe técnico. Las imágenes de revisión no se suben como recursos del juego.

## Contenido

- 21 iconos de habilidades, incluyendo las habilidades de Juggernaut y los seis iconos opcionales de la lista.
- 6 iconos de armas y 13 iconos de skins.
- 7 iconos de modos de juego.
- 28 piezas de interfaz: silbido, dos personajes, reloj, barras, fondos, botones y símbolos. Algunos símbolos de armas comparten el nuevo dibujo correspondiente del arma.
- 7 imágenes de pases y 23 imágenes de productos, incluidos los ocho precios de la tienda diaria.
- Icono de experiencia de 512 × 512, tres miniaturas de 1920 × 1080 y cuatro ilustraciones de mapas de 1920 × 1080.
- 5 armas 3D: espada, bastón, martillo, escopeta y RPG.

Los iconos se entregan a 512 × 512 con transparencia real. Los personajes son recortes de 1024 × 1024. Los elementos alargados de interfaz conservan las proporciones indicadas en el manifiesto. Los originales generados se conservan sin modificar en `source/originals/`; los PNG de entrega se normalizan a las medidas finales con margen interior. Los SVG de interfaz son dibujos originales editables.

## Usar en Roblox

1. Sube los PNG necesarios desde `png/` a tu cuenta o grupo de Roblox.
2. Anota cada identificador devuelto en `asset-map.csv`. El nombre de archivo es la clave del recurso.
3. Usa `integration-map.json` para relacionar los nombres alternativos de la lista: Super Jump/Leap, Brutal Charge/Charge, Earthquake/Quake, RPG/Bazooka, Default/Original, Charcoal/Coal, Pure Blindness/FreeForAll y Team Blindness/Teams.
4. Asigna los identificadores de imagen a `AssetIds.Images` y a los campos `Icon` de las configuraciones correspondientes. Para las skins, la interfaz debe leer su icono propio en lugar de teñir el arma.
5. Los pases y productos tienen imágenes separadas: se seleccionan al crearlos en Creator Dashboard. Los identificadores de pase o producto son distintos de los identificadores de imagen.
6. Las ilustraciones de mapas representan los cuatro temas de la lista. No son capturas del mapa jugable. Selecciona las que correspondan en la votación.

Este paquete entrega archivos; no sube, publica ni modifica la experiencia. El cambio del nombre publicado de Test a See or Die se realiza en Creator Dashboard. Las armas son recursos visuales; el daño, disparos, animaciones y demás comportamiento siguen siendo responsabilidad de los sistemas del juego.

## Modelos 3D

`models/obj/` contiene mallas originales de baja complejidad con biseles y materiales MTL. Importa el OBJ junto a su MTL. No necesitan texturas externas.

`models/roblox/models/` contiene modelos nativos de Roblox formados por piezas, anclados para poder revisarlos. `models/roblox/tools/` contiene variantes Tool con Handle, piezas sin colisión y uniones WeldConstraint. Estas variantes no contienen scripts de combate. Antes de sustituir un arma, conserva sus scripts y ajusta el agarre a las animaciones del juego.

Nombres de las Tools: Espada, Baston, Martillo, Shotgun y RPG. El tamaño se expresa en studs en las fuentes. El mango está centrado en el origen; las armas cuerpo a cuerpo apuntan hacia +Y y las de distancia hacia -Z. Los OBJ tienen biseles; las variantes nativas reproducen el diseño con primitivas editables.

## Procedencia y fuentes

Las ilustraciones y los iconos complejos se crearon con la herramienta integrada de generación de imágenes. El conjunto exacto de prompts está en `source/prompts.json` y `source/character-prompts.json`; no se incluyeron imágenes de referencia. Los recibos de generación están en `source/generated/`.

Las piezas geométricas de interfaz se dibujaron desde cero en SVG. Los modelos 3D se construyeron desde especificaciones nuevas en `source/models.json`.

`manifest.json` enumera los archivos, sus medidas y su procedencia. `previews/validation.json` registra tamaños, transparencia y huellas de archivo. El paquete queda completo cuando el informe indica cero incidencias.
