# QuestPrereq

Addon para **World of Warcraft: Forever** que te dice qué necesitas para aceptar una misión: nivel, cadena previa, raza/clase, profesión, reputación y misiones excluyentes, comparado con tu personaje.

## Qué hace
- **Buscador** con autocompletado: por nombre (español o inglés), zona, mazmorra, banda o clase. Resultados en
  tarjetas con su estado: ✔ hecha · ! se puede aceptar · ? en curso · ✘ no cumples los requisitos.
- **Requisitos** de la misión, marcados como cumplidos o no, y quién la da (zona y coordenadas).
- **Árbol** de misiones previas: zoom (botones y Ctrl+rueda), se mueve libremente y se centra con "C", agrupa
  variantes por clase/raza y tiene un modo "solo ruta sugerida". Clic: abrir la misión; clic derecho: su ficha.
- **¿Qué falta?**: orden sugerido de misiones para desbloquearla.
- **Ficha**: dónde se consigue y dónde se entrega, objetivos y recompensas (XP, dinero, objetos con tooltip),
  con un enlace de Wowhead para cada cosa.
- Resumen de requisitos al pinchar un enlace de misión del chat y botón en el minimapa.

## Uso
```
/qp                           abre/cierra la ventana
/qp <nombre de la misión>     busca y muestra requisitos en el chat
/qp id <questID>              por ID
/qp plan <nombre o ID>        qué te falta, en orden
/qp wowhead <nombre o ID>     enlace de Wowhead para copiar
/qp all                       mostrar/ocultar misiones de otra raza o clase
/qp tooltip                   activar/desactivar el resumen en los enlaces del chat
/qp minimap                   mostrar/ocultar el botón del minimapa
/qp debug                     activa/desactiva trazas
```

## Requisitos
- WoW: Forever (Interface 16001)
- Recomendado: el addon **QuestieDB** (aporta la base de datos de misiones; se instala aparte, este addon no incluye sus datos)

## Desarrollo
Ver [CLAUDE.md](CLAUDE.md) y [docs/ROADMAP.md](docs/ROADMAP.md).

```bash
# Herramientas (una vez)
luarocks install luacheck
luarocks install busted

luacheck QuestPrereq tests
busted
```

Enlazar al juego para probar en vivo:
- Windows: `pwsh scripts/link-addon.ps1 -WowPath "C:\Program Files (x86)\World of Warcraft"`
- macOS: `./scripts/link-addon.sh "/Applications/World of Warcraft"`
