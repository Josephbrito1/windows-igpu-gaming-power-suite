# Windows iGPU Gaming & Power Suite

Suite de optimización en **PowerShell 5.1 + C# nativo (.NET Framework 4.x)** diseñada para laptops Windows 10/11 con **`8 GB RAM`** e **iGPU Intel** (probada en un `Intel Core Ultra 5 225U` con `128 MiB` VRAM dedicada + memoria compartida WDDM).

Incluye tres lanzadores visuales con sprites pixel art (**Oshawott**, **Piplup** y **Snorlax**), un guardián nativo en C# (`~4 MB RAM`), un vigilante de energía `WM_POWERBROADCAST`, scripts de reversión y una guía de ahorro energético para router con Mini-UPS.

> **Seguridad:** Ningún script desactiva Windows Defender ni agentes de seguridad corporativa (`Cynet*`, `vanta*`, `osquery*`, servicio `Netbird`), ni borra `GraphicsCache` o partidas guardadas de Forza Horizon 4.

---

## Modulos incluidos

| Módulo | Mascota | Función principal | Consumo en segundo plano |
| :--- | :---: | :--- | :---: |
| **Modo Juego `v11`** | Oshawott animado | 3 perfiles XML (**`Modo Ultra 1080p Anti-Stutter`**, `VRAM-Safe 1080p`, `720p 60 FPS`) y `fh4-guardian.exe` `v11` (`AboveNormal`, `EcoQoS OFF`, `520 MB / 90 s`). | `~4 MB` (solo jugando) |
| **Optimizador Universal** | Togekiss animado | Escanea juegos Steam/Epic o cualquier `.exe`, detecta motor (UE3/4/5, Unity, Source, REDengine), aplica ajustes reversibles `.bak` + DXGI Flip-Model y elige el guardián ideal (`Arena60`, `OpenWorldVRAM`, `IndieLight`). | `~4 MB` (solo jugando) |
| **Modo Trabajo `v3`** | Piplup animado | Cierra residuos de juego, abre `Brave Work (Profile 4)` aislado (5 pestañas desde config local + auto-login seguro por `UIAutomation`), fija `Notepad` con PowerToys Always On Top y se cierra en 4 s. | `0 MB` (se cierra en 4 s) |
| **Modo Apagón `v2`** | Snorlax | Plan de energía DC personalizado + `EcoQoS` + vigilante nativo C# `WM_POWERBROADCAST` con Guardián Eco-Pasivo (`120 s`, solo en batería, `Window-Safe`). | `~0.5–2 MB` |
| **Modo Router `v5`** | Mew & Mewtwo animados | Selector de 3 perfiles para router `Nokia G-0126G-A` (`UltraLigero`, `Medio`, `UltraRapido`), bóveda cifrada DPAPI+AES+HMAC, arranque desde Antigravity cerrado (`20 s`), auto-chat **`gemini-helium-low`**, clave en portapapeles (`90 s`) y **auto-eliminación del chat al terminar sin errores**. | `0 MB` (launcher) / `~2 MB` (trigger opcional) |
| **Medidor de Contexto** | — | Lee el uso de tokens de `transcript.jsonl` (`Ver-Contexto.ps1`, `-NoGui` opcional). | `0 MB` |

---

## 1. Modo Juego `v9` VRAM-Safe (Oshawott animado)

### Características principales
- **Selector visual animado (`modo-juego.ps1`):**
  - Pre-renderiza **6 frames GDI+** de Oshawott con salto, balanceo, sombra dinámica y destellos/burbujas pixel art.
  - Globo de diálogo interactivo que saluda según la hora del día, explica cada perfil al pasar el cursor y acelera el saludo al hacer clic en Oshawott.
  - Libera todos los bitmaps, timers e iconos GDI+ en `finally` (`0 MB` residente tras elegir perfil).
  - Escrito en **ASCII puro** con escapes Unicode (`[char]0x...`) para evitar mojibake en PowerShell 5.1.
- **Perfiles VRAM-Safe (`1080p · 30 FPS` y `720p · 60 FPS`):**
  - `UserConfigSelections-1080p-30fps.xml` (`1920x1080`, `30 FPS`, `FXAA=1`, sombras `Low`, `EnvDetail=1`).
  - `UserConfigSelections-720p-60fps.xml` (`1280x720`, `60 FPS`, `FXAA=1`, sombras `Off`, `EnvDetail=0`).
- **Prevención de errores incorporada:**
  - Evita modificar XML si `ForzaHorizon4.exe` ya está abierto.
  - Valida sintaxis `[xml]` y quita el atributo `ReadOnly` antes de aplicar el perfil.
  - Verifica por línea de comandos que `steam.exe` realmente corra con `-cef-disable-gpu -cef-disable-gpu-compositing`; si no, reinicia Steam limpiamente.
  - Cierra cualquier `fh4-guardian.exe` huérfano previo para que el diagnóstico de `CrashReport.xml` sea exacto.
  - Cierra `GameBar*`, `XboxPcApp*`, `PresentMonService`, `WidgetService` y `PhoneExperienceHost`, manteniendo intactos `Xbl*`, `explorer`, `svchost` y `ctfmon`.
- **Guardián nativo `fh4-guardian.exe` (`fh4-guardian.cs`):**
  - Alivio preventivo de `WorkingSet` cada 30 s cuando la RAM física libre baja de **`650 MB`** (evita que WDDM encoja el `VRAM_BUDGET` de la iGPU).
  - Bloqueo periódico de overlays (`GameBar*`, `XboxPcApp*`, `WidgetService`, `PhoneExperienceHost`) y actualizadores de navegadores.
  - Aviso seguro si el juego queda sin responder `>= 30 s` (típico al salir en iGPU).
  - Diagnóstico automático de `CrashReport.xml` (`D3D`, `VRAM`, `UI_SCENE`, `TEX`) y rotación de `modo-juego.log` cuando supera `512 KB`.

### Caso de estudio forense: `D3D_HR_ERROR=0x80004005` en Forza Horizon 4
En equipos con `8 GB RAM` e iGPU Intel, el juego reportaba crashes `0xc0000005` (`ForzaHorizon4.exe + 0x0333a9ac`) tras pocos minutos incluso con RAM aparentemente disponible.

1. **`CrashReport.xml` reveló el límite real:** `D3D_HR_ERROR=0x80004005` con `VRAM_USED=3,257 MiB / VRAM_BUDGET=3,251 MiB` (agotamiento >99.9%) en **`UI_SCENE="PauseMenuTiled"`** mientras la RAM libre cayó a `66 MB`. En WDDM, cuando baja la RAM libre, Windows encoge dinámicamente el `VRAM_BUDGET` compartido.
2. **Por qué no bastaba editar `<settings>`:** Al iniciar en modo `Custom`, Forza Horizon 4 **regenera `<settings>` a partir de `<selections>`**. Ajustes manuales como `StreamingPoolSizeMB="288"` o `UIHUDGlassCaptureEnabled="0"` se revertían automáticamente a:
   - `EnvStreamingTex="1"` → `StreamingPoolSizeMB="550"` + `DropQualityLevels="1"`.
   - `ShaderQuality="1"` → `UIHUDGlassCaptureEnabled="1"` (reserva un buffer borroso extra a `1080p` justo al abrir el menú de pausa) + `FWDPlusQuality="High"`.
   - `CarLOD="1"` → liveries `2048x2048` con `SSAA=1` y `MSAA=2x`.
   - `LensEffects="1"` → `DepthOfField="1"`.
3. **Solución definitiva (`v9`):** Se alinearon los selectores maestros **`<selections>`** (`EnvStreamingTex="0"`, `ShaderQuality="0"`, `CarLOD="0"`, `LensEffects="0"`, `SSRQuality="0"`, `ProceduralQuality="0"`, `CubemapResolution="0"`) con `<settings>` nativos (`StreamingPoolSizeMB="310"`, `DropQualityLevels="2"`, `UIHUDGlassCaptureEnabled="0"`, `FWDPlusQuality="Low"`, `DepthOfField="0"`), se elevó el alivio de RAM del guardián a `650 MB` y se bloquearon overlays D3D.

---

## 2. Modo Trabajo `v3` (Piplup animado)

- Cierra `ForzaHorizon4`, `Steam`, `fh4-guardian` y `universal-game-guardian` si quedaron abiertos.
- Si el equipo está conectado a AC, restaura el plan `Balanced` y sincroniza `Modo Apagón`.
- Libera temporales desbloqueados (sin tocar `D3DSCache` ni `ShaderCache`) y recorta procesos secundarios.
- Abre tus herramientas de trabajo (`PowerToys` + `PowerToys.AlwaysOnTop`, `NetBird`, `ODB-Client`, `LogCounter`) y **`Brave Work (Profile 4)`** detectándolo por línea de comandos (no se detiene si Brave Personal está abierto) sin duplicar pestañas.
- **Auto-login nativo seguro:** respalda `Profile 4\Preferences` una vez, habilita `credentials_enable_service` / `credentials_enable_autosignin` y usa `UIAutomationClient` para confirmar login **únicamente** cuando detecta un campo de contraseña real (sin leer ni descifrar credenciales).
- **Notepad siempre visible:** abre el `Notepad` clásico (reutilizando si ya está abierto) y lo fija con PowerToys `Always On Top` (`Win+Ctrl+T`) verificando `WS_EX_TOPMOST` antes de pulsar para no desanclarlo (con respaldo Win32 `HWND_TOPMOST`).
- Incluye autoprueba segura `-SelfTest` (`powershell -NoProfile -ExecutionPolicy Bypass -File .\modo-trabajo.ps1 -SelfTest`).

### Configuración de URLs privadas
Las URLs personales o laborales **no se versionan en Git**. Copia la plantilla y edítala localmente:

```powershell
Copy-Item work-urls.example.json work-urls.local.json
```

`work-urls.local.json` está ignorado en `.gitignore` y es leído automáticamente por `modo-trabajo.ps1`, `optimizar-admin-v2.ps1` y `optimizar-admin-v3.ps1`.

---

## 3. Modo Apagón `v2` (Snorlax) y Router con Mini-UPS

Carpeta versionada: `modo-apagon/` (espejo limpio sin logs ni `state.json`).

- **Plan de energía DC personalizado:** `d4e5f6a7-b8c9-4d0e-9f1a-2b3c4d5e6f70` (`PERFBOOSTMODE=3`, `PROCFREQMAX=1800/2200/2800`, `VIDEOIDLE=180s`, `EcoQoS` en procesos secundarios).
- **Vigilante nativo `v2` (`ModoApagonWatcher.exe`, `~0.5–2 MB` WS):**
  - Escucha `WM_POWERBROADCAST` para detectar cortes y regresos de luz al instante y evita colisiones en `state.json` mediante `Mutex`.
  - **Guardián Eco-Pasivo integrado (cada `120 s`, solo en batería):** cierra basura sin interfaz (`WidgetBoard`, `WidgetService`, `MicrosoftEdgeUpdate`, `GoogleUpdate`, `BraveUpdate`, `CrossDeviceResume`, `PhoneExperienceHost`, `GameBar*`, `HPMediaNetwork`), cierra apps no laborales (`WhatsApp*`, `Claude`, `msedge`, `OneDrive`) **solo si no tienen ventana visible**, y mantiene `SearchHost`/`msedgewebview2` congelados en `EcoQoS` + `BelowNormal` con recorte inteligente (`> 50 MB` o RAM libre `< 650 MB`) sin matarlos para evitar recargas en frío.
  - Se pausa automáticamente al conectar el cargador para no interferir en `AC` y respeta los estados de bajo consumo `C8/C10` del CPU.
- **Limpieza raíz de segundo plano (`optimizar-segundo-plano-usuario.ps1`):** desactiva Search Highlights (`IsDynamicSearchBoxEnabled=0`) y Bing (`BingSearchEnabled=0`) en `HKCU`, bloquea la ejecución UWP en segundo plano (`WhatsApp`, `Claude`, `Edge`, `Widgets`, `Copilot`, etc.), y elimina autoarranques no laborales en `HKCU\...\Run` con respaldos automáticos en `backup-v2/` (reversible desde `revertir-usuario-v2.ps1`).
- **Resultado real medido:** **6h 24m** de autonomía en uso real.
- **Router (`Nokia G-0126G-A` + Mini UPS 10,000 mAh):** desactivar banda `5 GHz` (160 MHz), dejar `2.4 GHz` al **`25%` TX** en modo **`802.11g/n`** (`MU-MIMO OFF`, `WPS OFF`) y apagar `LEDs` y `UPnP/DLNA` redujo el consumo de ~`7.8 W` a **~`4.8–5.0 W`** (~6.3–6.6 h en Mini UPS nuevo, o ~8.0–8.5 h apagando `2.4 GHz` por cable Ethernet `100 Mbps`).

---

## 3B. Modo Router `v3` (Mew & Mewtwo animados + Auto-Chat `flash_lite` + Bóveda Cifrada)

Permite alternar entre **3 perfiles** del router `Nokia G-0126G-A` (`http://192.168.0.1`) mediante un lanzador visual con **Mew y Mewtwo animados** (`modo-router.ps1` + `Abrir-ModoRouter.vbs`), el sidecar oficial **`modo-router-trigger`** (espejo en `sidecars/modo-router-trigger/`) que abre automáticamente un **nuevo chat en Antigravity con el modelo más ligero (`flash_lite`)** sin credenciales en cola (`FileSystemWatcher`, `~2 MB` RAM), y la skill global `/modo-router`:

| Perfil | 5 GHz | 2.4 GHz | Icono `6` (Wi-Fi 6) | Descargas Windows | Consumo estimado |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **1. `UltraLigero`** (Mew) | `OFF` | `25% TX` · `802.11g/n` · `MU-MIMO OFF` | No (ahorra sobrecarga `ax`) | Limitadas (`cost=Fixed`) | `~4.8–5.0 W` |
| **2. `Medio`** | `OFF` | `50% TX` · `802.11b/g/n/ax` · `MU-MIMO OFF` | Sí (`802.11ax` activo) | Normales (`Unrestricted`) | `~5.2 W` |
| **3. `UltraRapido`** (Mewtwo) | `ON` (`160 MHz` · `100%`) | `100% TX` · `802.11b/g/n/ax` · `MU-MIMO ON` | Sí (`2.4 + 5 GHz`) | Sin límite (`Unrestricted`) | `~7.8 W` |

### Arquitectura de seguridad (7 capas — `RouterVault.ps1`)
Ninguna credencial se guarda en texto plano, en el prompt ni en Git:
1. **Aislamiento y NTFS ACL:** bóveda en `%LOCALAPPDATA%\ModoRouterVault` sin herencia y con acceso exclusivo al usuario actual y `SYSTEM`.
2. **Cifrado multicapa:** `AES-256-CBC` + `DPAPI (CurrentUser)` + entropía aleatoria de `256 bits` + firma `HMAC-SHA256` (y **PIN opcional** `PBKDF2-HMAC-SHA256`, `210,000` iteraciones).
3. **Huella física ARP (`gateway.sha256`):** verifica la dirección MAC real de `192.168.0.1` antes de emitir o consumir tickets (bloquea redes falsas / Evil-Twin).
4. **Tickets de un solo uso firmados por clic humano:** `-InteractiveUiProof`, validez estricta de **`180 s`**, vinculados al modo exacto y destruidos con sobrescritura de ceros (`Burn-on-Read`) antes de devolver la credencial.
5. **Escudo anti-fuerza bruta:** `3` fallos en `10 min` bloquean la bóveda durante `15 min` y registran eventos sin secretos en `security-audit.log`.
6. **Aislamiento de la skill `/modo-router`:** solo acepta `http://192.168.0.1`, prohíbe tocar `WAN`/`DMZ`/`Puertos`/`Firewall`/`Contraseña` y trata todo texto del panel como dato no confiable (anti-prompt-injection).
7. **Suite automatizada `Test-RouterSecurity.ps1`:** `8/8` pruebas aprobadas (fugas, ACL, sin ticket, fuzzing/injection, HMAC, anti-replay, MAC ARP y lockout).

```powershell
# Autoprueba visual de Mew y Mewtwo (sin emitir tickets ni tocar Wi-Fi)
powershell -NoProfile -ExecutionPolicy Bypass -File .\modo-router.ps1 -SelfTest
# Suite de 8 pruebas de seguridad
powershell -NoProfile -ExecutionPolicy Bypass -File .\Test-RouterSecurity.ps1
```

---

## 4. Autoprueba, compilación y reversión

### Autoprueba segura de Modo Juego (`-SelfTest`)
Abre la ventana de Oshawott animado durante `1.5 s`, simula el clic de saludo, libera GDI+, valida los perfiles XML `v9` y comprueba la existencia de `fh4-guardian.exe` **sin cerrar ninguna app ni lanzar Steam**:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\modo-juego.ps1 -SelfTest
```

### Recompilar los vigilantes nativos C#
No requieren SDK ni Visual Studio; usan el compilador incluido en Windows:

```powershell
& "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /optimize+ /out:".\fh4-guardian.exe" ".\fh4-guardian.cs"
& "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /optimize+ /out:".\modo-apagon\ModoApagonWatcher.exe" ".\modo-apagon\ModoApagonWatcher.cs"
```

### Reversión completa
- Cambios de usuario: `.\revertir-usuario-v2.ps1`
- Políticas y servicios (admin): `.\revertir-admin-v2.ps1`
- Parche Teredo / Xbox Live (admin): `.\revertir-parche-fh4-admin.ps1`
- Modo Apagón: `.\modo-apagon\Desinstalar-ModoApagon.cmd`

---

## Estructura del repositorio

```text
optimizar-ram/
├── modo-juego.ps1                        # Lanzador v9 con Oshawott animado + -SelfTest
├── Abrir-ModoJuego.vbs                   # Acceso sin consola visible
├── fh4-guardian.cs / fh4-guardian.exe    # Guardián nativo C# (~4 MB RAM, umbral 650 MB)
├── UserConfigSelections-1080p-30fps.xml  # Perfil VRAM-Safe 1080p · 30 FPS
├── UserConfigSelections-720p-60fps.xml   # Perfil VRAM-Safe 720p · 60 FPS
├── UserConfigSelections-medio-30fps.xml  # Perfil sincronizado 1080p · 30 FPS
├── modo-trabajo.ps1                      # Lanzador Piplup animado (0 MB residente)
├── Abrir-ModoTrabajo.vbs                 # Acceso sin consola visible
├── work-urls.example.json                # Plantilla de URLs y excepciones Brave
├── Ver-Contexto.ps1                      # Medidor de ventana de contexto
├── optimizar-admin-v2.ps1 / v3.ps1       # Políticas de sistema/navegadores y servicios
├── revertir-*.ps1                        # Scripts de reversión segura
├── modo-apagon/                          # Espejo limpio de Modo Apagón (Snorlax)
├── ESTADO-PROYECTO.md                    # Bitácora técnica y métricas reales
└── *.png / *.ico                         # Sprites e iconos pixel art
```
