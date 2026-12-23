# ESTADO DEL PROYECTO — Optimización Laptop & Router (Joseph)

Última actualización: `2026-12-23`

## 1. Usuario y Hardware
- **Nombre:** Joseph (carpeta física de Windows: `C:\Users\Josep`, **no** renombrar rutas).
- **Equipo:** `JOSEPHBRITO` — `Intel Core Ultra 5 225U` (14 hilos), iGPU `Intel(R) Graphics` (driver `32.0.101.8826`, `128 MiB` dedicados + `3,788 MiB` compartidos).
- **RAM usable:** `7,576 MB` (`7.40 GiB`) + pagefile `16,384 MB` (`C:\pagefile.sys`).
- **Seguridad (NO tocar nunca):** `Cynet*`, `vanta*`, `osquery*`, servicio `Netbird`, `Teramind` durante horario laboral.
- **Permisos:** explicar siempre en 1 línea corta en español para qué sirve cualquier permiso antes de pedirlo.

## 2. Router (`Nokia G-0126G-A` + Mini UPS 10,000 mAh) y Modo Router (Mew & Mewtwo)
- Panel `http://192.168.0.1` en modo actual **`UltraLigero`**: banda `5 GHz` (160 MHz) desactivada, `2.4 GHz` SSID `Friday` activo al **`25%` TX** en modo **`802.11g/n`** (`MU-MIMO OFF`, `WPS OFF`, quita el `6` de Wi-Fi 6 en móviles), `LEDs OFF` y `UPnP/DLNA OFF`.
- Consumo reducido de ~`7.8 W` → ~`5.2 W` → **~`4.8–5.0 W`** (~6.3–6.6 h de autonomía en Mini UPS nuevo; ~8.0–8.5 h si se apaga `2.4 GHz` usando Ethernet `100 Mbps`).
- **Lanzador visual `Modo Router v5` (Mew & Mewtwo animados + Auto-Chat `Gemini Helium (Low)` + Auto-Limpieza + Arranque en frío):** `modo-router.ps1` + `Abrir-ModoRouter.vbs` + acceso directo `C:\Users\Josep\OneDrive\Desktop\Modo Router.lnk` (`mew-mewtwo-router.ico`).
  - **Auto-Chat oficial (`modo-router-trigger`):** sidecar `"command"` de Antigravity (`watch-trigger.ps1`) que espera en frío hasta `12 s` a que arranque `LanguageServer`, crea el chat via `ConversationService/CreateConversation` con **`gemini-helium-low`** y **elimina automáticamente el chat temporal ~8 s después de completarse sin errores** (via `.router-chat-done.json`; si hubo error, lo conserva).
  - **Arranque desde Antigravity cerrado:** `modo-router.ps1` lanza `Antigravity.exe`, invoca `antigravity://open` para abrir la ventana Hub visible y espera dinámicamente hasta **`20 s`** el ACK de `watch-trigger.ps1`.
  - **Login en 1 clic sin perder tiempo:** al despachar un perfil, deja la clave copiada automáticamente al portapapeles (`StagePass90s`, auto-borrado a los `90 s`) y abre una barra flotante compacta (`Show-QuickLoginHelper`, `75 s`) con botones **`1. Copiar Usuario`** y **`2. Copiar Clave`**.
  - **Verificación sandboxed sin popups:** `MintTicket` escribe una prueba pública sin secretos (`.router-ticket-grant.json`, ignorada en Git) para que `VerifyAndBurnTicket` valide y queme (`Burn-on-Read`) el ticket dentro del sandbox sin pedir `BypassSandbox: true`.
  - **1. `UltraLigero` (Mew):** `5 GHz OFF`, `2.4 GHz 25% TX`, `802.11g/n` (`MU-MIMO OFF`) + red `Friday` en uso medido (`cost=Fixed`) para frenar descargas automáticas de fondo en Windows.
  - **2. `Medio` (Equilibrio):** `5 GHz OFF`, `2.4 GHz 50% TX`, `802.11b/g/n/ax` (reactiva el **`6`** de Wi-Fi 6 en móviles, `MU-MIMO OFF`) + `cost=Unrestricted`.
  - **3. `UltraRapido` (Mewtwo):** `2.4 GHz` + `5 GHz` (`160 MHz` Wi-Fi 6) al **`100%` TX** con `MU-MIMO ON` + `cost=Unrestricted`.
- **Skill global `/modo-router`** (`C:\Users\Josep\.gemini\config\skills\modo-router\SKILL.md`, espejo en `skills\modo-router\SKILL.md`): delega al navegador con **`Model: "Gemini Helium (Low)"`**, prohíbe `ask_custom_permission` y navega el SPA `web_whw` por menú lateral/hash.
- **Estado actual del router (`2026-12-21`):** sigue en **`UltraLigero`** (`25%` TX, `802.11g/n`, `5 GHz OFF`) a la espera de iniciar sesión en el panel Browser integrado de Antigravity (`#/login`) para aplicar `Modo Medio` (`cost=Unrestricted` ya restaurado en Windows).
- **Bóveda cifrada `RouterVault.ps1` (cero contraseñas en texto plano ni en Git):**
  - Ubicación aislada `%LOCALAPPDATA%\ModoRouterVault` con ACL NTFS exclusiva del usuario y `SYSTEM`.
  - Cifrado `AES-256-CBC` + `DPAPI CurrentUser` + entropía aleatoria de `256 bits` + `HMAC-SHA256` (+ PIN opcional `PBKDF2-HMAC-SHA256` `210,000` iteraciones).
  - Huella física ARP (`gateway.sha256` de `192.168.0.1`, Anti-Evil-Twin), tickets `Burn-on-Read` de `180 s` emitidos solo por clic humano (`-InteractiveUiProof`, Anti-Prompt-Injection) y bloqueo por fuerza bruta (`3` fallos → `15 min`).
  - Verificado con `Test-RouterSecurity.ps1`: **`8 PASS / 0 FAIL`**; `-SelfTest` visual: **`[SELF-TEST OK]`**.

## 3. Modo Apagón `v2` (Snorlax pixel art + Guardián Eco-Pasivo)
- Carpeta operativa: `C:\Users\Josep\.gemini\antigravity\scratch\modo-apagon\` (espejo limpio versionado en `optimizar-ram\modo-apagon\`).
- Plan de energía DC personalizado: `d4e5f6a7-b8c9-4d0e-9f1a-2b3c4d5e6f70` (`PERFBOOSTMODE=3`, `PROCFREQMAX=1800/2200/2800`, `VIDEOIDLE=180s`, `PowerToys.AlwaysOnTop` protegido).
- Vigilante nativo C#: `ModoApagonWatcher.exe` `v2` (`WM_POWERBROADCAST`, mutex en `state.json`, rotación de log `>512 KB`, `WorkingSet ~0.5–2 MB` en `BelowNormal`).
- **Guardián Eco-Pasivo integrado (solo en batería, cada `120 s`):**
  - Cierra basura sin interfaz (`WidgetBoard`, `WidgetService`, `MicrosoftEdgeUpdate`, `GoogleUpdate`, `BraveUpdate`, `CrossDeviceResume`, `PhoneExperienceHost`, `GameBar*`, `HPMediaNetwork`).
  - Cierra `WhatsApp`/`WhatsApp.Root`, `Claude`, `msedge` y `OneDrive` **solo si no tienen ventana visible** (`IsWindowVisible`).
  - Mantiene `SearchHost` y `msedgewebview2` congelados en `EcoQoS` + `BelowNormal` + `MEMORY_PRIORITY_VERY_LOW` y recorta su `WorkingSet` si superan `50 MB` juntos (o si RAM libre `< 650 MB`), sin matarlos para evitar recargas en frío.
- **Limpieza raíz de segundo plano (`2026-12-21`):**
  - Script usuario: `optimizar-segundo-plano-usuario.ps1` (`IsDynamicSearchBoxEnabled=0`, `BingSearchEnabled=0`, 10 apps UWP bloqueadas en segundo plano, 7 autoarranques no laborales eliminados de `HKCU\...\Run` dejando intactos `netbird` y `ODB-Client`; respaldos en `backup-v2/` y reversión en `revertir-usuario-v2.ps1`).
  - Script admin: `optimizar-admin-v3.ps1` (`CoworkVMServiceStore`, `vmcompute` y `edgeupdate` en `Stopped`/`Manual`, tareas de `CompatTelRunner` deshabilitadas).
- Acceso directo escritorio: `C:\Users\Josep\OneDrive\Desktop\Modo Apagón.lnk`.
- Validado en uso real el `2026-12-18` durante **6h 24m**.

## 4. Modo Trabajo `v3` (Piplup pixel art)
- Scripts: `C:\Users\Josep\.gemini\antigravity\scratch\optimizar-ram\modo-trabajo.ps1` + `Abrir-ModoTrabajo.vbs`.
- Acceso directo: `C:\Users\Josep\OneDrive\Desktop\Modo Trabajo.lnk`.
- Aísla el perfil **`Brave Work (Profile 4)`** por línea de comandos (no se bloquea si Brave Personal está abierto) y abre las **5 pestañas laborales** configuradas únicamente en `work-urls.local.json` (excluido de Git; plantilla en `work-urls.example.json`), sin duplicar si `Profile 4` ya está abierto.
- **Inicio de sesión seguro:** activa `credentials_enable_service` y `credentials_enable_autosignin` en `Profile 4\Preferences` (con respaldo previo en `backup-v2\brave-profile4-preferences.bak`) y usa `UIAutomationClient` para enviar login **solo si detecta un campo de contraseña visible** (nunca envía `Enter` a ciegas ni lee contraseñas).
- **Notas fijadas:** abre el `Notepad` clásico (`C:\Windows\System32\notepad.exe`, reutilizando ventana abierta) y lo fija con **PowerToys Always On Top** (`Win+Ctrl+T`) verificando `WS_EX_TOPMOST` primero para nunca desanclarlo (con respaldo Win32 `HWND_TOPMOST`).
- Cierra `universal-game-guardian` y `fh4-guardian`, abre `PowerToys` + `PowerToys.AlwaysOnTop`, `NetBird`, `ODB-Client.exe` (sin consola) y `LogCounter`; saluda a **Joseph** con Piplup animado y se cierra solo en 4 s (`0 MB` en segundo plano). Incluye `-SelfTest`.

## 5. Modo Juego `v11` (`Modo Ultra 1080p Anti-Stutter`, `VRAM-Safe 1080p`, `720p 60 FPS`)
- Carpeta: `C:\Users\Josep\.gemini\antigravity\scratch\optimizar-ram\`
- Acceso directo: `C:\Users\Josep\OneDrive\Desktop\Modo Juego.lnk` (`Abrir-ModoJuego.vbs` → `modo-juego.ps1`).
- Guardián nativo C#: `fh4-guardian.exe` `v11` (`fh4-guardian.cs`, ~4 MB RAM): eleva `ForzaHorizon4.exe` a **`AboveNormal` + `EcoQoS OFF`**, umbral ajustado a **`520 MB` con cooldown de `90 s`** (emergencia `< 320 MB`) tras detectar que `750 MB/30 s` disparó `90` recortes en `49.2 min` (`0` crashes).
- **Optimización Anti-Stutter en `Modo Ultra 1080p · 30 FPS`:** mantiene intactas texturas `Medium` (`550 MB`), `Anisotropic=2`, `ShadowQuality=1`, `SSAO=1`, `ShaderQuality=1` (`FWDPlusQuality=High`), `LensEffects=1` (`GodRays`, `SunFlare`, `Bloom`), `SSRQuality=1` y tu auto HD `2048p`, cambiando `CubemapResolution=0` (ahorra 6 cámaras dinámicas por frame), `UseScreenAreaTests=1`, `DepthOfField=0` y `CarLODThresholds lod1=0 lod2=1 lod3=2` para los 12 rivales.

## 5B. Optimizador Universal de Juegos (Togekiss pixel art animado)
- Carpeta: `C:\Users\Josep\.gemini\antigravity\scratch\optimizar-ram\optimizador-juegos\`
- Acceso directo: `C:\Users\Josep\OneDrive\Desktop\Optimizador de Juegos.lnk` (`Abrir-OptimizadorJuegos.vbs` → `optimizador-juegos.ps1`, icono `togekiss-optimizador.ico`).
- Escáner y motor `GameAnalyzer.ps1`: autodetecta Steam/Epic (ej. `Mortal Kombat 11` → `Unreal Engine 3`, perfil `Arena60`, crash dump `.dmp` de `362 MB`) y cualquier `.exe` manual; aplica y restaura backups `.togekiss.bak`, Flip-Model DXGI y optimizaciones por motor.
- Guardián nativo parametrizable `universal-game-guardian.exe` (`universal-game-guardian.cs`, ~4 MB RAM): perfiles `Arena60` (`450 MB / 90 s`), `OpenWorldVRAM` (`540 MB / 75 s`) e `IndieLight` (`380 MB / 120 s`), todos con `AboveNormal` + `EcoQoS OFF` en el juego.
- **Nuevo perfil `Modo Ultra 1080p · 30 FPS` (`UserConfigSelections-ultra-1080p-30fps.xml`):**
  - Basado en la telemetría real (`2026-12-19`, `TEX=High` 850 MB llenó `3345/3345MB` a los `28.9 min`, mientras `Medium` 550 MB ahorra **`300 MB`**).
  - Texturas **`Medium` (`550 MB` pool, `DropQualityLevels=1`)** + **Filtrado Anisotrópico (`Anisotropic=2`, `0 MB` VRAM)**, geometría `EnvDetail=2`, vegetación `ProceduralQuality=1`, sombras `Low` (`16 taps`, `CloudShadow=1`) + **`SSAO=1` (oclusión ambiental)**, iluminación **`ShaderQuality=1` (`FWDPlusQuality=High`, `TerrainParallax=Medium`) + `LensEffects=1` (`GodRays`, `SunFlare`, `Bloom`)**, reflejos **`CubemapResolution=1` + `SSRQuality=1` (`Low`)** y carro HD **`CarLOD=1` (`2048p`)** a **30 FPS bloqueados**, manteniendo `MSAA=0`, `FXAA=1`, `MirrorQuality=0`, `WindshieldReflectionQuality=0` y `DeformableSnowQuality=0`.
- **Causa raíz forense del crash `19:05:16` (`v8` → `v9`):**
  - `CrashReport.xml` confirmó `[CRASH D3D=0x80004005 VRAM=3257/3251MB]` en **`UI_SCENE="PauseMenuTiled"`** con `MinLibre=66MB` (`8.1 min`).
  - **Descubrimiento clave:** En modo `Custom`, Forza Horizon 4 **regenera `<settings>` desde `<selections>` al arrancar**, sobrescribiendo los recortes manuales de `v8`:
    - `EnvStreamingTex="1"` revirtió `StreamingPoolSizeMB` de `288` a **`550 MB`** (`DropQualityLevels="1"`).
    - `ShaderQuality="1"` reactivó **`UIHUDGlassCaptureEnabled="1"`** (buffer de cristal borroso a 1080p justo al abrir el menú de pausa) y **`FWDPlusQuality="High"`**.
    - `CarLOD="1"` revirtió vinilos a **`2048x2048` con `SSAA=1` y `MSAA=2x`**.
    - `LensEffects="1"` reactivó **`DepthOfField="1"`**.
- **Corrección `v9` aplicada:**
  1. Perfiles `UserConfigSelections-1080p-30fps.xml`, `UserConfigSelections-medio-30fps.xml` y `UserConfigSelections-720p-60fps.xml` alineados en **`<selections>`** y `<settings>` (y archivo vivo `UserConfigSelections` sincronizado): `EnvStreamingTex="0"` (`StreamingPoolSizeMB="310"`, `DropQualityLevels="2"`), `ShaderQuality="0"` (`UIHUDGlassCaptureEnabled="0"`, `FWDPlusQuality="Low"`), `CarLOD="0"` (`1024`, `MSAA=1`), `LensEffects="0"` (`DepthOfField="0"`), `ProceduralQuality="0"`, `SSRQuality="0"`, `CubemapResolution="0"`, `EnvDetail="1"` (`1080p`) / `"0"` (`720p`).
  2. `modo-juego.ps1` `v9`:
     - **Oshawott animado (6 frames GDI+)** con sombra dinámica de salto, burbujas/destellos pixel-art, globo de diálogo interactivo saludando a **Joseph** por hora del día, tooltips por perfil y clic para saludo acelerado; liberación GDI+ total en `finally`.
     - **Autoprueba segura `-SelfTest`** (sin cerrar apps ni lanzar Steam).
     - Prevención de errores: detecta si `ForzaHorizon4` ya corre antes de tocar XML, cierra guardián huérfano previo, valida XML y quita `ReadOnly`, y verifica la línea de comandos de `steam.exe` para asegurar `-cef-disable-gpu`.
  3. `fh4-guardian.exe` `v9`: ruta de log relativa a `BaseDirectory`, rotación preventiva (`>512 KB` → 400 líneas), umbral RAM **`650 MB`**, bloqueo periódico de overlays/actualizadores y diagnóstico enriquecido (`[CRASH D3D=... VRAM=.../...MB UI=... TEX=...]`).

## 6. Medidor de Ventana de Contexto
- Script: `C:\Users\Josep\.gemini\antigravity\scratch\optimizar-ram\Ver-Contexto.ps1` (`-NoGui` para consola rápida).

## 7. Respaldos, Privacidad y GitHub
- Respaldos XML y registro locales (excluidos de Git): `C:\Users\Josep\.gemini\antigravity\scratch\optimizar-ram\backup-v2\`
- Configuración laboral local (excluida de Git): `work-urls.local.json` (plantilla pública `work-urls.example.json`).
- Reversión usuario: `revertir-usuario-v2.ps1` | Reversión admin: `revertir-admin-v2.ps1`, `revertir-parche-fh4-admin.ps1`.
- Repositorio GitHub: `https://github.com/Josephbrito1/windows-igpu-gaming-power-suite`
