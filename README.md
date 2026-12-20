# Ice-boat-Roblox-IBR

Juego de Roblox en desarrollo. El repositorio guarda el lugar como carpetas de texto (`src/`) para que los
cambios se vean en Git y se puedan probar en CI.

## Empezar

```bash
python3 tools/place.py build build/IceBoat.rbxlx   # genera el lugar; ábrelo en Studio (File → Open from File)
python3 tools/place.py export MiLugar.rbxlx --clean # extrae un lugar guardado desde Studio
```

Necesitas solo Python 3. Para las pruebas, el [CLI de Luau](https://github.com/luau-lang/luau/releases) 0.748.

## Automatización (GitHub Actions)

| Workflow | Qué hace |
|---|---|
| **Build Roblox Studio place** | Reconstruye el lugar desde `src/`, lo valida y lo sube como artefacto `.rbxlx`. |
| **Tests** | Comprueba los archivos sellados, compila cada script con Luau, ejecuta `tests/luau/run-*.luau` y reconstruye el lugar. |
| **Convert .rbxl to .rbxlx** | Manual: convierte un `.rbxl` binario del repo a `.rbxlx`. |

Más detalle en [AGENTS.md](AGENTS.md).
