# Roadmap

## Siguiente
- [ ] Probar en el juego lo que falta (ver cada sección):
  - Waypoint a un NPC de la zona 10074 (Reinos del Este, zona propia de QuestieDB) ("Fase 3").
  - Botones de las recompensas detrás del marco del nombre ("Mejoras 4").
- [ ] Comprobar en el juego si Deliana ofrece "Una propuesta seria" a un chamán enano (¿datos de QuestieDB?).
      Bloqueado (2026-12-02): el personaje aún no tiene el nivel, así que no se la ofrecen.
- [ ] Wago (opcional): crear el proyecto, `## X-Wago-ID` y el secreto `WAGO_API_TOKEN` (`docs/PUBLICAR.md`).
- [ ] Probar en el juego el zip de `v0.1.0-beta1` y esperar la aprobación de CurseForge.

## Fase 0 — Verificación (hacer primero)
- [x] Fuente de datos sin problemas de licencia: se usa la librería **QuestieDB** (addon aparte, API pública documentada) en vez de los módulos internos de Questie. No se copia ningún dato.
- [x] Confirmar en la doc/tipos de QuestieDB:
  - lectura: `LibQuestieDB.Quest.GetAll(id, campos)` (empaquetado con `.n`, nil si el ID no existe)
  - nombres exactos de los campos (`src/types/Quest.t.lua`)
  - iterar todos los IDs: `Quest.GetAllIds()`
  - nombre localizado: QuestieDB detecta el idioma con `GetLocale()`
  - Skyborne: raza 95 = bit 32, 96 = bit 33 (`Enum.raceMaskById`, contrato 3)
- [x] `Data/QuestieDBProvider.lua` reescrito con lo verificado (sustituye a `QuestieProvider.lua`), con tests.
- [x] Probar en el juego que QuestieDB para Forever carga y expone `LibQuestieDB` (verificado 2026-12-01: `LibQuestieDB` existe y `RequireContract(3)` → true).
- [x] Confirmar en warcraft.wiki.gg las funciones usadas en `Game/PlayerState.lua` para mainline/Forever (todas existen y no están deprecadas).
  - [x] En el juego: `currentStanding` usa la escala bruta de QuestieDB (Venerado = 21000…42000).
  - [x] En el juego: Primeros Auxilios existe en Forever.
  - [x] En el juego: `GetProfessions()` la devuelve en el 3.er hueco (skillLine 129), así que se evalúa como cualquier profesión.
- [x] Evaluar `C_QuestLine` (API del juego) como respaldo para cadenas de misiones que falten en QuestieDB → **no sirve para prerrequisitos** (solo pertenencia a una línea); ver `docs/C_QuestLine.md`. Probado en el juego: devuelve nil fuera de la zona → **descartado**.

## Fase 1 — MVP (comando de chat)
- [x] `/qp <nombre>` imprime en el chat los requisitos y si se cumplen (`/qp id <ID>` y `/qp <ID>` también).
- [x] Búsqueda insensible a mayúsculas/acentos (incl. ã œ æ…), apóstrofos ignorados ("hoggers" = "Hogger's"), coincidencia parcial, varias coincidencias → listado + pista `/qp id`.
- [x] Árbol de prerrequisitos recursivo con estado completada/pendiente. En el chat no se despliegan las ramas completadas y las misiones repetidas se marcan "(ver arriba)".
- [x] Tests de `Logic/` en verde (55 tests: lógica, búsqueda, proveedores —incluido QuestieDB falso—, salida y carga completa con mock).
- [x] Probado en el juego real con QuestieDB instalado (2026-12-01).

## Fase 2 — Interfaz
- [x] Ventana movible con buscador y autocompletado (`/qp` sin argumentos; busca a partir de 3 letras tras 0,25 s sin teclear).
- [x] Árbol plegable de la cadena ([+]/[−]); clic en una misión previa → ver sus requisitos, botón "<" para volver. Filas de `Output.ToRows` (puro, testeado).
- [x] Botón en el minimapa: propio, sin LibDBIcon (cero dependencias y sin dudas de licencia). Clic abre/cierra la ventana,
  se arrastra alrededor del minimapa (ángulo guardado) y `/qp minimap` lo oculta/muestra.
  - [x] Icono propio: pergamino de misión con "!" y una cadena de previas (dos hechas en verde, una disponible en
        azul). Imagen aportada por el usuario en `art/icon-source.png`; `scripts/convert-icon.py` la convierte en
        `Media/icon.tga` (cuadrado, lista de addons con `## IconTexture`) y `Media/icon-round.tga` (minimapa).
    - [x] Probado en el juego (2026-12-02).
  - [x] Probado en el juego (2026-12-01): borde, arrastre y tooltip funcionan.
- [x] Tooltip: al pinchar un enlace de misión del chat, resumen de requisitos que faltan. `/qp tooltip` lo activa/desactiva.
  Probado en el juego 2026-12-01 con Questie. Con Questie el clic no pasa por `TooltipDataProcessor`,
  `ItemRefTooltip:SetHyperlink` ni `SetItemRef`: se engancha `OnHyperlinkClick` de las ventanas de chat
  (detalles en `UI/Tooltip.lua`). Al pasar el ratón por el registro de misiones el tipo es 24
  (`QuestPartyProgress`), no 23; no se usa porque esas misiones ya están aceptadas.
- [x] Probado en el juego la Fase 2: ventana (arrastrar, Escape, autocompletado, [+]/[−], clic y "<") y tooltip
  en enlaces de misión del chat.

## Fase 3 — Extras
- [x] "¿Qué me falta?": orden sugerido de misiones para desbloquear la objetivo (`Logic/Plan.lua`, puro y testeado).
  `/qp plan <nombre|ID>` en el chat y botón "¿Qué falta?" en la ventana. En los "UNA de" elige la alternativa
  con menos pasos (empate: la que está en el registro). Incluye los requisitos que no son misiones (nivel, profesión…).
  - [x] Probado en el juego (2026-12-01).
- [x] Quién da cada misión (NPC, objeto del mundo o ítem) con zona y coordenadas: sección "Se consigue de:" en los
  requisitos y una subfila por paso en "¿Qué me falta?" (`Logic/Starters.lua`, puro y testeado).
  - [x] Probado en el juego (2026-12-01): coordenadas 0–100 y nombres de zona (`C_Map.GetAreaInfo` con AreaId) correctos.
- [x] Waypoints (TomTom o chincheta del juego), 2026-12-02. Investigado 2026-12-01:
  - QuestieDB público: `QuestDB.startedBy(id)` = `{[1]=npcIds, [2]=objectIds, [3]=itemIds}` (siempre tabla),
    `NpcDB.name/subName/zoneID/spawns`; `spawns` = `{[AreaId] = {{x, y[, fase]}, ...}}` (coordenadas 0–100, sin confirmar).
  - Problema: las zonas son **AreaId**, y TomTom necesita **UiMapID**. QuestieDB no expone conversor público
    (solo `Support.Get("ZoneDB").private.areaIdToUiMapId`, privado). API de TomTom sin verificar (repo 404).
  - Estudio 2026-12-02 en `docs/TomTom.md`: la chincheta nativa (`C_Map.SetUserWaypoint` + `C_SuperTrack`)
    está verificada y no necesita dependencias; TomTom ("All Rights Reserved", sin repo público) solo como opcional.
    No hay API ni contrato de QuestieDB para AreaId → UiMapID: propuesta de índice por nombre en tiempo de
    ejecución (`C_Map.GetMapChildrenInfo` + `C_Map.GetAreaInfo`).
  - [x] En el juego (2026-12-02): Forever usa los UiMapID de Classic; nombres de mapa = nombres de AreaId;
        raíces 947 Azeroth, 1463, 1464 y 2665 Isla de Zephras (zona nueva fuera de Azeroth) → índice
        probando IDs 1..5000 una vez por sesión. Decisión completa en `docs/TomTom.md`.
  - [x] Implementado: `Logic/Waypoint.lua` (índice por nombre, desempate, cobertura), `PlayerState.GetAllMaps` /
        `SetWaypoints` (TomTom: toda la ruta del seguimiento con la flecha en el siguiente; si no, chincheta del
        juego en el siguiente). `/qp way [nombre|ID]` (sin nada: siguiente paso del seguimiento), `/qp mapcheck`,
        clic en las filas "Se consigue de" (Requisitos, ¿Qué falta?, Ficha) y waypoint automático al avanzar en el
        seguimiento (`db.trackWaypoint`).
  - [x] `/qp mapcheck` en el juego (2026-12-02): 5511 de 5534 quienes dan misiones con mapa (99,6 %); las 23
        restantes eran zonas propias de QuestieDB (10074 Reinos del Este, 10089 Azeroth) → `Overrides.MapForArea`.
  - [x] Botones de waypoint por fila en Requisitos, ¿Qué falta?, Ficha y panel lateral (`ns:WaypointForLink`):
        se ven en el juego (2026-12-02). Detalle en `docs/TomTom.md` §4.
  - [x] Opción para elegir TomTom o la chincheta del juego aunque TomTom esté instalado (2026-12-02):
        casilla en Opciones → AddOns → QuestPrereq (`UI/Options.lua`, Settings API) y `/qp waymode [tomtom|juego]`;
        `/qp opciones` abre la página. Probado en el juego (2026-12-02).
  - [x] `/qp way` y los botones con y sin TomTom (flecha y ruta). Probado en el juego (2026-12-02).
  - [ ] Probar en el juego un NPC de la zona 10074.
  - [x] API de TomTom v4.5.0 leída de la copia instalada (README "Supported Addon API"): `AddWaypoint(uiMapID, x0-1, y0-1, opts)` → uid, `RemoveWaypoint(uid)`; soporta Forever (16001).
- [x] Integración con Wowhead: URL verificada `https://www.wowhead.com/forever/quest=<ID>` (p.ej. 3528 = The God Hakkar).
  Botón "Wowhead" en la ventana y `/qp wowhead <nombre|ID>`: la URL sale seleccionada en un cuadro de solo lectura
  (WoW no deja escribir en el portapapeles) para copiarla con Ctrl+C.
  - [x] Probado en el juego (2026-12-01).
- [ ] Datos propios para misiones que falten en QuestieDB.

## Mejoras (antes de la Fase 4)
- [x] Resultados de búsqueda con icono de completada / pendiente (ventana y chat).
- [x] Buscar por zona, mazmorra, banda o clase (`zoneOrSort`, `requiredClasses`): p.ej. "chaman", "profundidades roca negra".
  Las coincidencias por nombre salen antes que las de categoría.
- [x] Buscar en español o inglés: alias con el nombre base de QuestieDB (`GetRaw`), símbolos de `Enum.zoneIDs`
  para zonas y token de clase de `GetClassInfo`.
- [x] Ventana nueva de dos paneles (resultados | misión) con pestañas Requisitos / Árbol / ¿Qué falta?.
- [x] Diagrama de misiones previas (cajas y líneas, previas arriba, objetivo abajo; "UNA DE" como nodo de unión).
  Se abre solo al elegir una misión pendiente con previas. Arrastrar para moverse, rueda para subir/bajar,
  clic en una caja para abrirla, tooltip con quién la da.
- [x] Ventana redimensionable (esquina inferior derecha) y separador móvil entre los paneles; tamaño, posición y
  separador se guardan en `QuestPrereqDB.window`.
- [x] Letra un punto más grande (cada texto copia la fuente del juego con +1; sin `CreateFont`, que crea globales).
- [x] Ocultar en la búsqueda las misiones de otra raza o clase (índice con `requiredRaces`/`requiredClasses`).
  Botón en la ventana y `/qp all` en el chat; el chat dice cuántas se han ocultado.
- [x] Probado en el juego (2026-12-01): búsqueda por zona/clase/inglés, ✔/✘, ventana de dos paneles y diagrama.
- [x] Probado en el juego (2026-12-01): redimensionar, separador, letra +1 y filtro de raza/clase.

## Mejoras 2 (antes de la Fase 4)
- [x] Cuatro estados en lista, título y cajas del árbol (`Requirements.Status`, sin construir el árbol):
  ✔ completada · ! se puede aceptar · ? en el registro · ✘ no cumple requisitos (gris: no se sabe).
  Atlas del juego si existen (`QuestNormal`, `QuestActive`/`QuestTurnin`, sin verificar en la wiki); si no, texto.
- [x] Zoom del árbol: botones + / − / 1:1 / ajustar a la derecha y Ctrl+rueda (35 %–200 %); al abrir se ajusta al panel.
- [x] Árbol ordenado para cadenas grandes (`UI/TreeLayout.lua`):
  - oculta las alternativas "UNA de" que la raza/clase no permite (botón "Ver otras variantes (N)");
  - líneas largas con puntos intermedios por fila (no atraviesan cajas);
  - reducción de cruces por baricentro y centrado sin solapes;
  - modo "Solo ruta sugerida" (la alternativa que elige `Plan`).
- [x] Planner (las cuatro propuestas, 2026-12-02; `Logic/Plan.lua`, puro y testeado):
  - [x] Bloqueos que no son misiones con cuánto falta ("te faltan 4"), arriba del plan y en cada paso
        intermedio (`Plan.Blockers`, `Requirements.Checks`); raza/clase/facción → "este personaje no puede".
  - [x] Paso siguiente marcado ("<< siguiente"): el primero con sus previas hechas, mejor si ya se puede aceptar.
  - [x] Agrupar por zona sin romper el orden de requisitos (`Plan.OrderByZone`, botón y `db.planByZone`).
  - [x] Seguimiento por personaje (`db.tracking["Nombre-Reino"]`): botón "Seguir", `/qp track [nombre|ID]`,
        `/qp untrack`. Los pasos hechos se quedan tachados en la lista (`opts.keep`). Al entregar una misión
        avisa en el chat del paso, del siguiente, de cuándo ya se puede aceptar la objetivo y del final.
        Eventos QUEST_TURNED_IN / QUEST_ACCEPTED / QUEST_REMOVED (comprobación 1 s después; en combate espera
        a PLAYER_REGEN_ENABLED). La ventana abierta se repinta sin cambiar de pestaña.
  - [ ] Probado en el juego.
- [x] Lista de resultados con tarjetas (botón "Lista/Tarjetas", se guarda en `listStyle`):
  icono de estado + nombre · nivel con color de dificultad (`GetQuestDifficultyColor`) y "desde N" en rojo si no
  llegas · zona, clase (con su color) si es de clase, nº de previas pendientes (`Requirements.PendingPrereqs`) y
  la primera recompensa de reputación. Borde dorado en la misión que se está viendo.
- [x] Probado en el juego (2026-12-01): tarjetas, zoom y árbol ordenado.
- [x] Arreglado: "Mea Culpa, Lord Valthalak" colgaba el juego 10–15 s (el árbol se construía por caminos:
  crecimiento exponencial). Ahora nodos compartidos + caché de misiones en el proveedor; test de regresión con
  una cadena de 2^20 caminos.
- [x] Tarjetas: sin el motivo de búsqueda repetido; sin reputación de facciones aún no descubiertas ("#270").
- [x] Probado en el juego: "Mea Culpa, Lord Valthalak" ya carga.
- [x] Árbol: las variantes con el mismo nombre (por clase/raza) de un "UNA de" se agrupan en una caja "(xN)"
      que avisa si ninguna es para tu raza/clase. "Ver otras variantes" las separa.
- [x] Reputación en las tarjetas aunque el personaje no conozca la facción (nombres de respaldo en Locales).
- [x] Probado en el juego: árbol agrupado de Valthalak y reputación de la Tribu Zandalar.
- [ ] "Una propuesta seria": ninguna variante es para un chamán enano. Probable causa: datos de Classic (chamán
  solo Horda). Si en Forever se la ofrecen, corregirlo en `Data/Overrides.lua`. Pendiente de tener el nivel.

## Seguimiento 2 (2026-12-02)
El seguimiento anterior solo avisaba en el chat y no se veía nada en pantalla. Ahora:
- [x] Varias misiones a la vez (máx. 5, `Tracking.MAX`): `db.tracking["Nombre-Reino"] = { list = {...} }`; el
      formato antiguo (una sola misión) se migra solo (`Tracking.Normalize`). Lógica pura en `Logic/Tracking.lua`.
- [x] Panel en pantalla (`UI/Tracker.lua`, `db.tracker`): por misión, progreso X/Y, bloqueos (nivel, profesión…),
      paso siguiente con quién lo da y dónde (clic → waypoint) y, si ese paso está en el registro, sus objetivos
      con progreso y "Entregar a" cuando están hechos. Clic en el título o en el paso siguiente → su Ficha; clic derecho →
      dejar de seguir. Se arrastra, se pliega ("−") y se oculta ("x" o `/qp tracker`). Se repinta con
      UNIT_QUEST_LOG_CHANGED / PLAYER_LEVEL_UP (verificados en la wiki), nunca en combate.
- [x] Menos chat: ya no se anuncia cada paso ni el estado al entrar; solo "ya puedes aceptarla", objetivo
      completada e imposible. `/qp untrack [nombre|ID]` (sin nada: todas). `/qp way` va al paso siguiente o, si
      está hecho, a quien lo recoge.
- [x] Probado en el juego (2026-12-02).

## Mejoras 3: ficha de misión
- [x] Pestaña "Ficha" y panel lateral en el Árbol (clic derecho en una caja; el clic izquierdo navegaba, desde
      el 2026-12-02 selecciona sin rehacer el árbol: ver "Mejoras 4").
- [x] Objetivos de QuestieDB (texto + criaturas/objetos/ítems/reputación) con botón "W" de Wowhead en cada uno;
      progreso real si la misión está en el registro.
- [x] Recompensas del juego: XP, dinero, objetos y opciones con su tooltip; reputación.
- [x] Probado en el juego: ficha, panel lateral y enlaces W. Fuera del registro dan XP, dinero y nº de objetos.
- [x] Dinero también fuera del registro; objetos sin datos aún → "cargando" y se vuelve a pedir (máx. 3 veces).
- [x] Ficha más grande: letra +2 (títulos +5), iconos 24 px, botón W junto al texto, panel lateral 380 px.
- [x] Probado: fuera del registro el juego no da los objetos de 89053 "Tu recompensa final".
- [x] Plan B: objetos de recompensa desde QuestieDB (índice inverso por tramos), con tooltip y W.
- [x] Probado el plan B con 89053: sale 1 de 3 objetos (QuestieDB solo conoce ese).
- [x] Iconos en todos los objetos de la ficha (C_Item.GetItemInfoInstant).
- [x] Ficha: "Dónde" — quién la da (y quién suelta el objeto que la inicia) y a quién se entrega, con zona,
      coordenadas y W.
- [x] Probado en el juego: iconos y sección "Dónde".
- [x] Árbol con desplazamiento libre (puede salir de la vista) y botón "C" para volver a centrar;
      "[ ]" ajusta el zoom y centra.
- [x] Probado en el juego: desplazamiento libre y botón "C".
- [ ] Objetos de recompensa que faltan en QuestieDB (89053 tiene 3 y solo conoce 1): ¿datos propios?

## Mejoras 4: aspecto
- [x] Resultados de búsqueda en bloques por cadena (`Logic/Chains.lua`, `ns:GroupMatches`): la misión final de
      cada cadena como está y, debajo y un poco a la derecha, las que llevan a ella (previas a cualquier distancia
      aunque no salgan en la búsqueda, y breadcrumbs), en orden de la cadena. Lista y tarjetas.
  - [x] Probado en el juego (2026-12-02).
- [x] Tema "libro de misiones": paleta parecida a la del registro de misiones del juego pero más actual.
  - [x] `UI/Theme.lua`: paleta, fuentes del juego (`QuestTitleFont`, `QuestFont`, `QuestFont_Huge`) y atlas
        (`QuestDetailsBackgrounds`, `questlog-reward-*`, `UI-QuestItemNameFrame`), con respaldo si no existen.
  - [x] Ficha y panel lateral del Árbol: pergamino, títulos oscuros con la fuente de misiones, texto marrón y
        banda oscura de recompensas con marco en los objetos (referencia: captura del registro de misiones).
  - [x] Probado en el juego (2026-12-02): pergamino, banda de recompensas y panel lateral.
  - [x] Segunda ronda (tras las capturas): texto sin sombra sobre el pergamino, letra +2 en Ficha y panel lateral,
        más separación entre secciones, iconos de recompensa de 38 px y recompensas pegadas abajo si sobra sitio.
  - [x] Botones de cada fila de la Ficha con icono del juego: Wowhead (catalejo; el logo de Wowhead no es nuestro)
        y waypoint (mapa) si hay sitio en el mapa: NPC/objeto del mundo donde está; objeto que se suelta → primer
        NPC/objeto que lo suelta (`ns:WaypointForLink`, un punto general).
  - [x] Lista: más sangría para las que cuelgan de la final de su cadena y líneas acodadas que las unen.
  - [x] Paleta común en `UI/Theme.lua` para el resto de la ventana: paneles de cuero oscuro con borde de bronce,
        pestaña activa en tono pergamino con resaltado al pasar el ratón, estados de tarjetas y cajas del árbol
        en tonos apagados (rojo teja en vez de rojo puro), zoom +/− con iconos del juego si existen.
  - [x] Probado en el juego (2026-12-02): lista con líneas acodadas, Ficha y árbol.
  - [x] Icono del waypoint: chincheta del juego (`Waypoint-MapPin-ChatIcon`) en vez del mapa (se confundía
        con una X). Probado en el juego (2026-12-02).
- [x] Árbol con la cadena ENTERA: también las misiones que van después de la elegida (`Logic/Followers.lua`: índice
      inverso de previas construido por tramos con `GetAllQuestIds`/`GetQuestPrereqs`, en pausa en combate;
      `ns:TreeChain` une los finales con una raíz virtual que no se dibuja; si la cadena hacia delante pasa de
      60 misiones u 8 finales, solo las previas, como antes).
- [x] Clic en una caja del árbol: la selecciona (borde dorado) y la cabecera y las pestañas pasan a esa misión,
      sin rehacer ni mover el árbol (`MainFrame:SelectInTree`); "<" vuelve. Clic derecho: ficha, como antes.
- [x] Fondo del árbol: pergamino del libro de misiones con un velo oscuro.
- [x] Requisitos y ¿Qué falta?: fondo de cuero (el de la banda de recompensas), letra +3, sangría de 24 px,
      títulos de sección con la fuente de misiones y raya, veredicto en una píldora de color, +/− del juego y
      botones de Wowhead y waypoint (misión → quien la da; quien la da → donde está).
- [x] Pestañas sin sombra y en orden Requisitos, ¿Qué falta?, Árbol, Ficha.
- [x] Probado en el juego (2026-12-02): cadena entera, selección, fondos, Requisitos/¿Qué falta? y pestañas.
- [x] Pestañas en orden Ficha, Requisitos, ¿Qué falta?, Árbol; clic en un paso de ¿Qué falta? abre su Ficha y
      "<" vuelve a la pestaña de antes (el historial guarda la pestaña). Probado en el juego (2026-12-02).
- [ ] Botones de las recompensas detrás del marco del nombre (antes se montaban encima); falta verlo en el juego.

Pendiente de aspecto:
- [x] Iconos propios: botón del minimapa (`Media/icon-round.tga`) y botones de ajustar/centrar dibujados con
      rectángulos (cuatro esquinas / punto de mira) en vez de "[ ]" y "C".
  - [x] Probado en el juego (2026-12-02).
- [x] Leyenda de colores del árbol (arriba a la izquierda, plegable con clic en el título; `QuestPrereqDB.treeLegend`).
  - [x] Muestras rellenas con el color de cada estado (con el borde de BACKDROP apenas se veía el color).
  - [x] Probado en el juego (2026-12-02).
- [x] Clic en una misión de la lista de la izquierda (tarjetas o lista compacta, y Intro con un solo resultado):
      siempre al Árbol. Antes dependía de la misión (Árbol si estaba pendiente con previas; si no, Requisitos).
  - [x] Probado en el juego (2026-12-02).
- [x] Diagrama: líneas en codo con esquinas achaflanadas (`TreeLayout.Route`, puro y testeado): las que llegan a
      la misma caja comparten el tramo horizontal, como un organigrama; las que se cruzarían van por carriles a
      distintas alturas del hueco. Cajas con sombra suave debajo.
  - [x] Probado en el juego (2026-12-02).
- [x] Opciones de aspecto en Opciones → AddOns → QuestPrereq (deslizadores, `UI/Options.lua`): escala de la
      ventana (`QuestPrereqDB.scale`), escala y opacidad del fondo del panel de seguimiento
      (`QuestPrereqDB.tracker.scale/alpha`). Valores recortados a 0,6–1,5 y 0–1, en pasos de 0,05. Nunca en combate.
  - [x] Probado en el juego (2026-12-02).
  - [x] Engranaje en la barra de título de la ventana (junto a la X) con un menú PROPIO dentro de la ventana
        (no la cierra): casilla de TomTom y pasos −/+ para las escalas y la opacidad (`Options.CreateMenu`,
        solo widgets básicos). Mismas opciones que la página del juego (`Options.Get/Set`, sincronizadas a través
        del setting registrado) y un botón "Abrir en las opciones del juego" (ese sí cierra la ventana).
        Icono: atlas del registro de misiones si existe; si no, el de Ingeniería.
    - [x] Probado en el juego (2026-12-02).
  - [x] Tamaño de letra (−2 a +4 puntos, `QuestPrereqDB.fontSize`) en el menú del engranaje y la página del juego:
        textos de la ventana (los fijos se apuntan en `newText` y se rehacen con `MainFrame:ApplyFontSize`; las
        filas lo suman al pintarse con `Theme.FontDelta`) y del panel de seguimiento.
    - [x] Probado en el juego (2026-12-02).

## Fase 4 — Publicación
- [x] Misiones de ejemplo fuera del addon: `Data/StaticQuests.lua` vacío; las ficticias, en
      `tests/fixtures/static_quests.lua` (el mock las carga).
- [x] Licencia: GPL-3.0 (`LICENSE`). Autor: Chaemerok. QuestieDB, dependencia obligatoria (`## Dependencies`).
- [x] El addon pasa a la raíz del repositorio (lo que espera el empaquetador); `scripts/link-addon.*` cambian el
      enlace del juego si apuntaba a la antigua subcarpeta.
  - [x] Vuelto a enlazar y probado en el juego (2026-12-02).
- [x] `.pkgmeta` + `.github/workflows/release.yml` (tests y BigWigs packager al subir una etiqueta `v*`):
      GitHub Releases, CurseForge y Wago. Versión del `.toc` = `@project-version@` ("dev" sin empaquetar).
- [x] Repositorio de GitHub (https://github.com/Chaemerok/QuestPrereq, rama `main`) y proyecto de CurseForge
      (ID 1847638, secreto `CF_API_KEY`) (2026-12-02).
- [ ] Proyecto de Wago (ID al `.toc`, secreto `WAGO_API_TOKEN`).
- [x] Primera versión `v0.1.0-beta1` publicada en CurseForge y GitHub Releases (2026-12-02).
  - [ ] Probar el zip descargado en el juego.
- [x] Actions a Node 24 (checkout v7, gh-actions-lua v13, gh-actions-luarocks v6).

## Idioma (2026-12-04)
- [x] Textos en inglés y español para todo el addon (las dos traducciones tienen las mismas claves: test).
- [x] Idioma automático: el del juego si es español (esES/esMX); cualquier otro, inglés.
- [x] Opción de idioma (`QuestPrereqDB.language` = auto/enUS/esES): menú del engranaje (−/+ y botón para
      recargar), página del juego (deslizador de 3 posiciones) y `/qp idioma [auto|en|es]`. Pide `/reload`.
- [x] Probado en el juego (2026-12-04).
- Los nombres de misiones, zonas, NPC y facciones descubiertas salen siempre en el idioma del juego (vienen
  del juego y de QuestieDB); las trazas de `/qp debug` siguen en español (solo para desarrollo).

## Rediseño "oscuro moderno" (2026-12-04)
Boceto elegido: estilo A (oscuro, plano, un acento dorado), manteniendo las líneas que unen la final de cada
cadena con sus previas.
- [x] Fase 1: marco propio con barra de título (icono, nombre, engranaje, cerrar), paneles sin borde con
      separador de 1 px, botones planos (`Theme.Button`), pestañas subrayadas, buscador con lupa, texto de ayuda
      y botón de borrar (`Theme.Input`), cabecera fija de la misión (nivel · zona · ID, etiqueta de estado
      `Output.HeaderStatus`, acciones Seguir / Waypoint / Wowhead), fondos lisos en filas y árbol, colores de
      estado nuevos, líneas de cadena en el acento con un punto al llegar a la misión, menú del engranaje plano.
  - [x] Probado en el juego (2026-12-04). `MainFrame:Create` se partió en funciones: Lua 5.1 no admite más de 60
        upvalues por función (test `upvalues_spec`).
- [x] Fase 2: Requisitos como lista de comprobación (casilla de color por requisito) con barra de progreso
      (`Output.ReqProgress` / `WithProgress`), "¿Qué falta?" con pasos en insignias numeradas unidas por una línea
      (verde hecho, dorado el siguiente; `step.num/plain/stepState` en `PlanRows`) y barra de pasos hechos, franja
      de color + icono en tarjetas, lista compacta y cajas del árbol, Ficha y panel lateral en oscuro (sin
      pergamino, fuentes GameFont*). El nombre de la misión ya no se repite encima de Requisitos / ¿Qué falta?.
  - [x] Probado en el juego (2026-12-04).
  - [x] Segunda ronda (tras la captura): más aire (subtítulos pequeños y atenuados, interlineado en el texto de
        objetivos, separación entre pasos, detalles de cada paso más pequeños), sin coordenadas en la ventana
        (`DescribeStarter(s, true)`: la zona atenuada; para ir está el waypoint), botones de Wowhead y waypoint en
        una columna a la derecha, en gris y apagados hasta pasar el ratón. Probado en el juego (2026-12-04).
- [x] Fase 3:
  - Filtros rápidos bajo el buscador (todas / disponibles o en curso / aún no / completadas, con cuántas hay):
    `Output.FilterMatches`, `QuestPrereqDB.listFilter`.
  - Teclado: flechas arriba/abajo recorren los resultados (`MainFrame:MoveCursor`, borde del acento) y Enter abre
    la elegida. `OnArrowPressed` figura en la wiki sin página propia: se pone con pcall (TODO verificar-api).
  - Pantalla de inicio sin misión abierta (`Output.HomeRows`): las que sigues, las vistas hace poco
    (`QuestPrereqDB.recent`, máx. 8) y consejos; "<" sin misión anterior vuelve a ella.
  - Árbol: al elegir una caja se ilumina su camino (previas y siguientes, `TreeLayout.PathEdges`) y el resto de
    líneas se apaga.
  - Panel de seguimiento con el tema: fondo liso, cabecera más clara con raya, botones planos, rayas entre misiones.
  - [x] Probado en el juego (2026-12-04), flechas del buscador incluidas (OnArrowPressed funciona en Forever).

## Registro de misiones del juego
- [x] Botón "Cadena" a la derecha de "Volver" en los detalles de una misión del registro (`UI/QuestLogButton.lua`):
      el tooltip dice en qué paso de su cadena está (`Plan.Build` con `opts.withDone`, `Output.ChainTip`) y cuántas
      vienen después; al pulsarlo abre la ventana en el Árbol de esa misión. Marcos sacados de la rama `forever`
      de wow-ui-source (Forever carga `Mainline/QuestMapFrame.xml`).
  - [x] Probado en el juego (2026-12-04).

- [x] El mismo botón en la ventana de la misión que ofrece un PNJ, entre "Aceptar" y "Rechazar"
      (`QuestFrameDetailPanel`, misión con `GetQuestID()`).
  - [x] Probado en el juego (2026-12-05).

## Búsqueda por PNJ
- [x] Buscar por el nombre del PNJ que da o recoge misiones: el índice de búsqueda lee `startedBy` / `finishedBy`
      (QuestieDB) y el nombre de cada PNJ una vez (`GetNpcName`); el resultado dice su papel
      ("Mariscal McBride (la da)" / "(la recoge)" / "(la da y la recoge)"). Las coincidencias por nombre de misión
      van antes.
  - [x] Probado en el juego (2026-12-05).
- [x] Buscar por objeto: recompensas (`questRewards`), objetos que pide la misión (`relatedQuests`, p.ej. Molleja
      de buitre) y objetos que la empiezan (`startQuest`). Sale del mismo recorrido por tramos que el índice de
      recompensas de la Ficha; mientras no termina, se busca sin objetos y al terminar la lista se repite sola.
  - [x] Probado en el juego (2026-12-05): la molleja sí; "Jarra de termitas vacía" no salía ("Una peste en la
        Cruzada"): `relatedQuests` está incompleto. Ahora también los objetos de la propia misión (índice de
        búsqueda: `objectives` [3] y [6], `sourceItemId`, `requiredSourceItems`).
  - [x] Probado en el juego (2026-12-05), jarra de termitas incluida.
