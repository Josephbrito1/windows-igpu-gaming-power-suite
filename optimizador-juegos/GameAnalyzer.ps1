# Universal Game Analyzer & Config Optimizer (100% ASCII-safe for PowerShell 5.1)
# Detects installed games, graphics engine, API, best guardian profile, crash dumps, and applies reversible optimizations.

function Get-SteamLibraryFolders {
    $libs = @()
    $defaultSteam = 'C:\Program Files (x86)\Steam\steamapps'
    if (Test-Path $defaultSteam) { $libs += $defaultSteam }
    $vdf = Join-Path $defaultSteam 'libraryfolders.vdf'
    if (Test-Path $vdf) {
        try {
            $txt = Get-Content -Path $vdf -Raw -ErrorAction SilentlyContinue
            [regex]::Matches($txt, '"path"\s+"([^"]+)"') | ForEach-Object {
                $p = ($_.Groups[1].Value -replace '\\\\', '\') + '\steamapps'
                if ((Test-Path $p) -and ($libs -notcontains $p)) { $libs += $p }
            }
        } catch {}
    }
    return $libs
}

function Find-MainGameExecutable {
    param([string]$InstallDir)
    if (-not (Test-Path $InstallDir)) { return '' }
    $skipPattern = 'unins|crash|report|prereq|redist|setup|vc_redist|dxsetup|helper|updater|launcher'
    $candidates = Get-ChildItem -Path $InstallDir -Filter '*.exe' -Recurse -Depth 3 -ErrorAction SilentlyContinue | Where-Object {
        $_.Name -notmatch $skipPattern -and $_.Length -gt 500000
    } | Sort-Object Length -Descending
    if ($candidates) { return $candidates[0].FullName }
    return ''
}

function Get-GameProfileAnalysis {
    param(
        [string]$Name,
        [string]$InstallDir,
        [string]$ExePath = '',
        [string]$AppId = '',
        [string]$Source = 'Steam'
    )

    if (-not $ExePath -and $InstallDir) {
        $ExePath = Find-MainGameExecutable -InstallDir $InstallDir
    }
    $exeName = if ($ExePath) { [System.IO.Path]::GetFileNameWithoutExtension($ExePath) } else { ($Name -replace '[^a-zA-Z0-9]', '') }

    $engine = 'DirectX 11/12 (Generico)'
    $apiHint = 'DX11 / DX12'
    $guardianMode = 'OpenWorldVRAM'
    $guardianDesc = 'OpenWorld VRAM-Shield (540 MB / 75 s, AboveNormal, EcoQoS OFF)'
    $configFiles = @()
    $configKind = 'Generic'
    $notes = @()
    $dumpBytes = 0L
    $dumpPaths = @()

    # Engine detection by folder & known files
    if ($Name -match 'Mortal Kombat 11' -or $AppId -eq '976310' -or $exeName -match '^MK11') {
        $engine = 'Unreal Engine 3 (Custom NetherRealm)'
        $apiHint = 'DX11 recomendado (DX12 inestable en iGPU 8GB)'
        $guardianMode = 'Arena60'
        $guardianDesc = 'Arena 60 FPS Lock (450 MB / 90 s, AboveNormal, sin micro-stutter)'
        $configKind = 'MK11'
        $mkDir = Join-Path $env:LOCALAPPDATA 'MK11'
        foreach ($ini in @('UserSettings.ini', 'UserSettingsDX12.ini')) {
            $p = Join-Path $mkDir $ini
            if (Test-Path $p) { $configFiles += $p }
        }
        if (Test-Path $mkDir) {
            Get-ChildItem -Path $mkDir -Filter '*.dmp' -ErrorAction SilentlyContinue | ForEach-Object {
                $dumpBytes += $_.Length
                $dumpPaths += $_.FullName
            }
        }
        $notes += 'Detectado MK11: se optimizara MotionBlur=0, DynamicResolution=1 (60 FPS en Fatalities), SSAO, particulas y RGBPeripherals=off.'
        if ($dumpBytes -gt 0) {
            $notes += ("Crash dump detectado: {0:N0} MB recuperables en %LOCALAPPDATA%\MK11." -f ($dumpBytes / 1MB))
        }
    } elseif ($Name -match 'Forza Horizon 4' -or $AppId -eq '1293830' -or $exeName -match '^ForzaHorizon4') {
        $engine = 'ForzaTech (DX12)'
        $apiHint = 'DX12 (VRAM compartida ~3.3 GB)'
        $guardianMode = 'OpenWorldVRAM'
        $guardianDesc = 'Usa Modo Juego v11 (Oshawott) para perfil XML nativo'
        $configKind = 'ForzaTech'
        $notes += 'FH4 ya tiene un lanzador dedicado optimizado (Modo Juego v11 - Oshawott) con Modo Ultra Anti-Stutter.'
    } elseif ($Name -match 'Cyberpunk' -or (Test-Path (Join-Path $env:LOCALAPPDATA 'CD Projekt Red\Cyberpunk 2077\UserSettings.json'))) {
        if ($Name -match 'Cyberpunk') {
            $engine = 'REDengine 4 (DX12)'
            $apiHint = 'DX12 + FSR recomendado en iGPU'
            $guardianMode = 'OpenWorldVRAM'
            $configKind = 'Cyberpunk'
            $cpCfg = Join-Path $env:LOCALAPPDATA 'CD Projekt Red\Cyberpunk 2077\UserSettings.json'
            if (Test-Path $cpCfg) { $configFiles += $cpCfg }
            $notes += 'Detectado REDengine 4: se recomienda cerrar Antigravity (+1.6 GB RAM) y usar resolucion dinamica / FSR.'
        }
    }

    if ($configKind -eq 'Generic' -and $InstallDir -and (Test-Path $InstallDir)) {
        if (Get-ChildItem -Path $InstallDir -Filter 'UnityPlayer.dll' -Recurse -Depth 2 -ErrorAction SilentlyContinue) {
            $engine = 'Unity'
            $apiHint = 'DX11 / Vulkan'
            $guardianMode = 'IndieLight'
            $guardianDesc = 'Eco-Ligero Indie (380 MB / 120 s, conserva apps abiertas)'
            $notes += 'Motor Unity detectado: ideal modo DX11 Flip-Model y prioridad AboveNormal.'
        } elseif (Get-ChildItem -Path $InstallDir -Filter '*UE4*' -Recurse -Depth 3 -ErrorAction SilentlyContinue) {
            $engine = 'Unreal Engine 4'
            $apiHint = 'DX11 recomendado en iGPU'
            $guardianMode = 'OpenWorldVRAM'
            $configKind = 'UE'
            $notes += 'Unreal Engine 4 detectado: se optimizaran sombras, post-procesado y VSync.'
        } elseif (Get-ChildItem -Path $InstallDir -Filter '*UE5*' -Recurse -Depth 3 -ErrorAction SilentlyContinue) {
            $engine = 'Unreal Engine 5'
            $apiHint = 'DX11 / TSR / DX12 Low'
            $guardianMode = 'OpenWorldVRAM'
            $configKind = 'UE'
            $notes += 'Unreal Engine 5 detectado: se recomienda TSR/FXAA y cerrar apps de fondo pesadas.'
        } elseif (Get-ChildItem -Path $InstallDir -Filter 'tier0.dll' -Recurse -Depth 3 -ErrorAction SilentlyContinue) {
            $engine = 'Source / Source 2'
            $apiHint = 'DX11 / Vulkan'
            $guardianMode = 'Arena60'
            $guardianDesc = 'Arena 60 FPS Lock (450 MB / 90 s, baja latencia)'
            $notes += 'Motor Source detectado: ideal Flip-Model y baja latencia DXGI.'
        }
    }

    # Check Unreal GameUserSettings.ini if UE detected
    if ($configKind -eq 'UE' -and $Name) {
        $safeFolder = ($Name -replace '[^a-zA-Z0-9]', '')
        $guessIni = Get-ChildItem -Path $env:LOCALAPPDATA -Filter 'GameUserSettings.ini' -Recurse -Depth 5 -ErrorAction SilentlyContinue | Where-Object {
            $_.FullName -match [regex]::Escape($safeFolder)
        } | Select-Object -First 1
        if ($guessIni) { $configFiles += $guessIni.FullName }
    }

    if ($notes.Count -eq 0) {
        $notes += 'Se aplicaran optimizaciones globales DXGI (High-Perf GPU, Flip-Model, AutoHDR=0, GameDVR=0) + Guardian nativo.'
    }

    $hasBackup = $false
    foreach ($cf in $configFiles) {
        if (Test-Path "$cf.togekiss.bak") { $hasBackup = $true }
    }

    return [PSCustomObject]@{
        Name = $Name
        AppId = $AppId
        Source = $Source
        InstallDir = $InstallDir
        ExePath = $ExePath
        ExeName = $exeName
        Engine = $engine
        ApiHint = $apiHint
        GuardianMode = $guardianMode
        GuardianDesc = $guardianDesc
        ConfigKind = $configKind
        ConfigFiles = $configFiles
        Notes = ($notes -join ' ')
        DumpMB = [math]::Round($dumpBytes / 1MB, 1)
        DumpPaths = $dumpPaths
        HasBackup = $hasBackup
    }
}

function Get-InstalledGames {
    $games = @()
    $seenNames = @{}

    # 1. Steam manifests
    foreach ($lib in (Get-SteamLibraryFolders)) {
        Get-ChildItem -Path $lib -Filter 'appmanifest_*.acf' -ErrorAction SilentlyContinue | ForEach-Object {
            try {
                $txt = Get-Content -Path $_.FullName -Raw -ErrorAction SilentlyContinue
                $mId = [regex]::Match($txt, '"appid"\s+"(\d+)"')
                $mName = [regex]::Match($txt, '"name"\s+"([^"]+)"')
                $mDir = [regex]::Match($txt, '"installdir"\s+"([^"]+)"')
                if ($mId.Success -and $mName.Success -and $mDir.Success) {
                    $gName = $mName.Groups[1].Value
                    $gId = $mId.Groups[1].Value
                    if ($gName -match 'Steamworks|Redistributable|Proton|Steam Linux Runtime') { return }
                    $gPath = Join-Path (Join-Path $lib 'common') $mDir.Groups[1].Value
                    $games += Get-GameProfileAnalysis -Name $gName -InstallDir $gPath -AppId $gId -Source 'Steam'
                    $seenNames[$gName.ToLowerInvariant()] = $true
                }
            } catch {}
        }
    }

    # 2. Epic Games manifests
    $epicDir = 'C:\ProgramData\Epic\EpicGamesLauncher\Data\Manifests'
    if (Test-Path $epicDir) {
        Get-ChildItem -Path $epicDir -Filter '*.item' -ErrorAction SilentlyContinue | ForEach-Object {
            try {
                $obj = Get-Content -Path $_.FullName -Raw | ConvertFrom-Json
                if ($obj.DisplayName -and $obj.InstallLocation -and -not $seenNames.ContainsKey($obj.DisplayName.ToLowerInvariant())) {
                    $games += Get-GameProfileAnalysis -Name $obj.DisplayName -InstallDir $obj.InstallLocation -Source 'Epic'
                    $seenNames[$obj.DisplayName.ToLowerInvariant()] = $true
                }
            } catch {}
        }
    }

    return $games
}

function Set-IniKeyValue {
    param([string]$Text, [string]$Key, [string]$Value)
    $pattern = "(?m)^(\s*" + [regex]::Escape($Key) + "\s*=\s*).*$"
    if ([regex]::IsMatch($Text, $pattern)) {
        return [regex]::Replace($Text, $pattern, "`${1}$Value")
    }
    return $Text
}

function Apply-GameOptimization {
    param(
        [PSCustomObject]$Game,
        [ValidateSet('Balanced', 'Competitive')]
        [string]$Preset = 'Balanced',
        [switch]$CleanDumps
    )
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $changes = @()

    # 1. Global Windows DirectX / GameDVR tuning for this specific EXE
    if ($Game.ExePath -and (Test-Path $Game.ExePath)) {
        try {
            $dxPath = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
            if (-not (Test-Path $dxPath)) { New-Item -Path $dxPath -Force | Out-Null }
            Set-ItemProperty -Path $dxPath -Name $Game.ExePath -Value 'GpuPreference=2;AutoHDREnable=0;SwapEffectUpgradeEnable=1;' -Type String -ErrorAction SilentlyContinue
            $changes += 'DirectX Flip-Model + High-Perf GPU + AutoHDR=0'
        } catch {}
    }
    try {
        $gcsPath = 'HKCU:\System\GameConfigStore'
        if (-not (Test-Path $gcsPath)) { New-Item -Path $gcsPath -Force | Out-Null }
        Set-ItemProperty -Path $gcsPath -Name 'GameDVR_Enabled' -Value 0 -Type DWord -ErrorAction SilentlyContinue
        $gdvrPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'
        if (-not (Test-Path $gdvrPath)) { New-Item -Path $gdvrPath -Force | Out-Null }
        Set-ItemProperty -Path $gdvrPath -Name 'AppCaptureEnabled' -Value 0 -Type DWord -ErrorAction SilentlyContinue
    } catch {}

    # 2. Engine-specific config tuning with automatic .togekiss.bak backup
    if ($Game.ConfigKind -eq 'MK11') {
        $ssaoVal = if ($Preset -eq 'Competitive') { '0' } else { '1' }
        $anisoVal = if ($Preset -eq 'Competitive') { '2' } else { '4' }
        $lightVal = if ($Preset -eq 'Competitive') { '0' } else { '1' }
        $bloomVal = if ($Preset -eq 'Competitive') { '0' } else { '1' }
        foreach ($cf in $Game.ConfigFiles) {
            if (-not (Test-Path $cf)) { continue }
            $bak = "$cf.togekiss.bak"
            if (-not (Test-Path $bak)) { Copy-Item -Path $cf -Destination $bak -Force }
            $txt = [System.IO.File]::ReadAllText($cf, $utf8NoBom)
            $txt = Set-IniKeyValue -Text $txt -Key 'HDRSetting' -Value '0'
            $txt = Set-IniKeyValue -Text $txt -Key 'RGBPeripherals' -Value 'off'
            $txt = Set-IniKeyValue -Text $txt -Key 'RGBKeyLighting' -Value 'off'
            $txt = Set-IniKeyValue -Text $txt -Key 'DynamicResolution' -Value '1'
            $txt = Set-IniKeyValue -Text $txt -Key 'MotionBlur' -Value '0'
            $txt = Set-IniKeyValue -Text $txt -Key 'TextureQuality' -Value '1'
            $txt = Set-IniKeyValue -Text $txt -Key 'AAMode' -Value '1'
            $txt = Set-IniKeyValue -Text $txt -Key 'SSAOQuality' -Value $ssaoVal
            $txt = Set-IniKeyValue -Text $txt -Key 'BloomQuality' -Value $bloomVal
            $txt = Set-IniKeyValue -Text $txt -Key 'ParticleDensityMode' -Value '1'
            $txt = Set-IniKeyValue -Text $txt -Key 'ShadowQuality' -Value '1'
            $txt = Set-IniKeyValue -Text $txt -Key 'ScreenSpaceReflections' -Value '0'
            $txt = Set-IniKeyValue -Text $txt -Key 'AnisoFilteringLevel' -Value $anisoVal
            $txt = Set-IniKeyValue -Text $txt -Key 'LightingQuality' -Value $lightVal
            [System.IO.File]::WriteAllText($cf, $txt, $utf8NoBom)
            $changes += ("Optimizado " + (Split-Path $cf -Leaf))
        }
    } elseif ($Game.ConfigKind -eq 'UE') {
        $shadowVal = if ($Preset -eq 'Competitive') { '0' } else { '1' }
        $texVal = if ($Preset -eq 'Competitive') { '1' } else { '2' }
        foreach ($cf in $Game.ConfigFiles) {
            if (-not (Test-Path $cf)) { continue }
            $bak = "$cf.togekiss.bak"
            if (-not (Test-Path $bak)) { Copy-Item -Path $cf -Destination $bak -Force }
            $txt = [System.IO.File]::ReadAllText($cf, $utf8NoBom)
            $txt = Set-IniKeyValue -Text $txt -Key 'sg.ShadowQuality' -Value $shadowVal
            $txt = Set-IniKeyValue -Text $txt -Key 'sg.PostProcessQuality' -Value '1'
            $txt = Set-IniKeyValue -Text $txt -Key 'sg.EffectsQuality' -Value '1'
            $txt = Set-IniKeyValue -Text $txt -Key 'sg.TextureQuality' -Value $texVal
            $txt = Set-IniKeyValue -Text $txt -Key 'sg.ViewDistanceQuality' -Value '2'
            $txt = Set-IniKeyValue -Text $txt -Key 'sg.AntiAliasingQuality' -Value '1'
            $txt = Set-IniKeyValue -Text $txt -Key 'bUseVSync' -Value 'True'
            [System.IO.File]::WriteAllText($cf, $txt, $utf8NoBom)
            $changes += ("Optimizado " + (Split-Path $cf -Leaf))
        }
    }

    # 3. Optional cleanup of huge old crash dumps (.dmp only, never saves)
    if ($CleanDumps -and $Game.DumpPaths) {
        foreach ($dp in $Game.DumpPaths) {
            if ((Test-Path $dp) -and $dp.EndsWith('.dmp', [System.StringComparison]::OrdinalIgnoreCase)) {
                try {
                    Remove-Item -Path $dp -Force -ErrorAction SilentlyContinue
                    $changes += ("Crash dump borrado (" + (Split-Path $dp -Leaf) + ")")
                } catch {}
            }
        }
    }

    return ($changes -join ' | ')
}

function Restore-GameOptimization {
    param([PSCustomObject]$Game)
    $restored = 0
    foreach ($cf in $Game.ConfigFiles) {
        $bak = "$cf.togekiss.bak"
        if (Test-Path $bak) {
            Copy-Item -Path $bak -Destination $cf -Force
            $restored++
        }
    }
    return $restored
}
