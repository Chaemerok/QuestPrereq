# QuestPrereq

Addon para **World of Warcraft: Forever** que te dice qué necesitas para aceptar una misión: nivel, cadena previa, raza/clase, profesión, reputación y misiones excluyentes, comparado con tu personaje.

## Qué hace
- **Buscador** con autocompletado: por nombre (español o inglés), zona, mazmorra, banda, clase, el PNJ que da o recoge la misión o un objeto (recompensa, objeto que pide o que la empieza). Resultados en
  tarjetas con su estado (✔ hecha · ! se puede aceptar · ? en curso · ✘ no cumples los requisitos), agrupados por
  cadena: la misión final arriba y, con sangría y líneas, las que llevan a ella. Filtros rápidos por estado
  (disponibles, aún no, completadas) y teclado: flechas arriba/abajo para elegir y Enter para abrir.
- **Requisitos** de la misión como lista de comprobación con barra de progreso, y quién la da.
- **¿Qué falta?**: orden sugerido de misiones para desbloquearla, lo que te bloquea y no es una misión ("te faltan
  3 niveles"), el paso siguiente, agrupar por zona y **seguimiento** con avisos en el chat al entregar misiones.
- **Árbol** de la cadena entera (las previas y también las que van después): zoom (botones y Ctrl+rueda), se mueve
  libremente y se centra con "C", agrupa variantes por clase/raza y tiene un modo "solo ruta sugerida".
  Clic: seleccionar una misión (las pestañas pasan a ella sin perder el árbol y se ilumina su camino); clic
  derecho: su ficha.
- **Ficha**: dónde se consigue y dónde se entrega, objetivos y recompensas (XP, dinero, objetos con tooltip).
- **Pantalla de inicio** con las misiones que sigues y las últimas que abriste.
- **Wowhead y waypoints** en cada fila donde aplique: enlace de Wowhead para copiar y marca en el mapa (con
  **TomTom** si lo tienes; si no, la chincheta del juego). Para objetos que se sueltan, donde están quienes los sueltan.
- **Registro de misiones y ventana del PNJ**: botón "Cadena" junto a "Volver" en los detalles de una misión y entre
  "Aceptar" y "Rechazar" cuando un PNJ te la ofrece: te dice en qué paso
  de su cadena estás y abre su Árbol.
- Resumen de requisitos al pinchar un enlace de misión del chat y botón en el minimapa.
- En **inglés y español**: usa el idioma del juego (inglés si no es ninguno de los dos) o el que elijas en las
  opciones o con `/qp idioma`. Los nombres de misiones, zonas y PNJ salen en el idioma del juego.

## Uso
```
/qp                           abre/cierra la ventana
/qp <nombre de la misión>     busca y muestra requisitos en el chat
/qp id <questID>              por ID
/qp plan <nombre o ID>        qué te falta, en orden
/qp track [nombre o ID]       seguir una misión (sin nada: cómo va el seguimiento)
/qp untrack                   dejar de seguir
/qp way [nombre o ID]         waypoint a quien la da (sin nada: al siguiente paso del seguimiento)
/qp mapcheck                  cuántos de quienes dan misiones tienen mapa para el waypoint
/qp wowhead <nombre o ID>     enlace de Wowhead para copiar
/qp all                       mostrar/ocultar misiones de otra raza o clase
/qp tooltip                   activar/desactivar el resumen en los enlaces del chat
/qp minimap                   mostrar/ocultar el botón del minimapa
/qp idioma [auto|en|es]       idioma del addon (auto: el del juego; inglés si no es español). Pide /reload
/qp debug                     activa/desactiva trazas
```

## Requisitos
- WoW: Forever (Interface 16001)
- **QuestieDB** (obligatorio): aporta la base de datos de misiones; se instala aparte y este addon no incluye sus datos
- Opcional: **TomTom** para los waypoints con flecha (sin él se usa la chincheta del mapa del juego)

## Desarrollo
Ver [CLAUDE.md](CLAUDE.md) y [docs/ROADMAP.md](docs/ROADMAP.md).

```bash
# Herramientas (una vez)
luarocks install luacheck
luarocks install busted

luacheck .
busted
```

Enlazar al juego para probar en vivo:
- Windows: `powershell -ExecutionPolicy Bypass -File scripts\link-addon.ps1 -WowPath "C:\Program Files (x86)\World of Warcraft"`
- macOS: `./scripts/link-addon.sh "/Applications/World of Warcraft"`

El addon es la raíz del repositorio (el `.toc` está en la raíz); el enlace apunta a ella.

Publicar en CurseForge, Wago y GitHub: [docs/PUBLICAR.md](docs/PUBLICAR.md).

## Licencia
[GPL-3.0](LICENSE). Los datos de misiones son de QuestieDB y se leen en el juego; no se incluyen aquí.
