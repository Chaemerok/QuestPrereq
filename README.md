# QuestPrereq

Addon para **World of Warcraft: Forever** que te dice qué necesitas para aceptar una misión: nivel, cadena previa, raza/clase, profesión, reputación y misiones excluyentes, comparado con tu personaje.

## Uso
```
/qp <nombre de la misión>     busca y muestra requisitos
/qp id <questID>              por ID
/qp                           abre/cierra la ventana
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
