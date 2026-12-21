# Aspecto visual (luz, cielo y efectos)

Roblox no permite shaders propios (GLSL/HLSL). El aspecto se consigue con lo que el motor ya trae:
iluminación `Future`, `Atmosphere`, `Sky`, efectos de pantalla, luces locales y partículas.

## Piezas

| Archivo | Qué hace |
|---|---|
| `src/Lighting/instance.json` | `Technology = Future`. Esa propiedad no se puede cambiar desde un script. Roblox baja solo a una técnica más ligera en dispositivos flojos. |
| `Shared/Atmosphere` | **Todos los valores**: las vistas Día y Atardecer, el ciclo, los tres niveles de calidad y la lógica de ajustes. Sin servicios de Roblox; lo prueba `tests/luau/run-atmosphere-tests.luau`. |
| `StarterPlayerScripts/AtmosphereClient` | Aplica la vista según la hora del servidor, activa o apaga efectos según el nivel y, en Auto, baja un nivel si los FPS son bajos. |
| `StarterPlayerScripts/GraphicsMenu` | Botón arriba a la derecha: Auto, Bajo, Medio, Alto. Dura la sesión. |
| `StarterPlayerScripts/BoatEffects` | Estelas al derrapar (cinta plana tras cada lado del bote). |
| `BoatBuilder` | Crea un `SpotLight` apagado en cada bote, con la etiqueta `BoatLight`. Lo enciende el cliente. |
| `TrackBuilder` | `Reflectance = 0.06` en el hielo (reflejo suave). |

## Ajustar el aspecto

- **Colores, brillo, niebla, bloom:** editar `DAY` y `SUNSET` en `Shared/Atmosphere`. Los dos deben tener los
  mismos campos y todos numéricos (una prueba lo comprueba). Los colores son `{ r, g, b }` de 0 a 255.
- **Duración del ciclo:** `Atmosphere.CycleSeconds` (480 s: día, atardecer y vuelta al día).
- **Reflejos del hielo:** `EnvironmentSpecularScale` en cada vista (más alto = más brillo) y `ICE_REFLECTANCE` en `TrackBuilder`.
- **Qué incluye cada nivel:** `Atmosphere.Tiers`. Con `Shadows = false` en bajo se ahorra lo más caro.
- **FPS que disparan la bajada automática:** `Atmosphere.MinFps`.

## Rendimiento

- El ciclo sale de `workspace:GetServerTimeNow()`: no se replica nada y el servidor no trabaja.
- Las propiedades solo se reescriben cuando la mezcla cambia `BlendStep` (más grande en niveles bajos).
- Los efectos desactivados no cuestan; se alternan con `Enabled`.
- Las estelas y los faros se calculan en el cliente. Los faros no proyectan sombras.

## Pendiente de ver en Studio

Los valores iniciales son una primera propuesta, elegidos sin ver el resultado. Hay que mirarlos en el juego
(PC y móvil) y ajustarlos. El ajuste del botón de gráficos no se guarda entre sesiones (haría falta un DataStore).
