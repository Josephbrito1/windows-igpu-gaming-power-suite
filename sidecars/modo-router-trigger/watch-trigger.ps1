param(
    [switch]$SelfTest
)

$ErrorActionPreference = 'SilentlyContinue'

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$optDir = 'C:\Users\Josep\.gemini\antigravity\scratch\optimizar-ram'
$doneFile = Join-Path $optDir '.router-chat-done.json'

try {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class RouterWatcherMem {
    [DllImport("psapi.dll", SetLastError = true)]
    public static extern bool EmptyWorkingSet(IntPtr hProcess);
}
"@ -ErrorAction SilentlyContinue
} catch {}

function Trim-SelfMemory {
    try {
        $p = [System.Diagnostics.Process]::GetCurrentProcess()
        $null = [RouterWatcherMem]::EmptyWorkingSet($p.Handle)
    } catch {}
}

function Test-ValidDispatchRequest {
    param(
        $Req,
        [int64]$NowUtcTicks = ([DateTime]::UtcNow.Ticks)
    )
    if ($null -eq $Req) { return $false }
    if ($Req.mode -isnot [string] -or $Req.ticketId -isnot [string]) { return $false }
    if ($Req.mode -cnotmatch '^(UltraLigero|Medio|UltraRapido)$') { return $false }
    if ($Req.ticketId -cnotmatch '^[A-F0-9]{32}$') { return $false }
    $tsTicks = 0L
    try {
        $tsTicks = [int64]$Req.createdUtcTicks
    } catch {
        return $false
    }
    $ageTicks = $NowUtcTicks - $tsTicks
    # Valid window: -5s to +90s (allows cold-boot of Antigravity)
    if ($ageTicks -lt -50000000L -or $ageTicks -gt 900000000L) { return $false }
    return $true
}

function Test-ValidDoneRequest {
    param($DoneObj)
    if ($null -eq $DoneObj) { return $false }
    if ($DoneObj.status -cne 'OK') { return $false }
    if ($DoneObj.conversationId -isnot [string]) { return $false }
    if ($DoneObj.conversationId -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') { return $false }
    if ($DoneObj.mode -and ($DoneObj.mode -cnotmatch '^(UltraLigero|Medio|UltraRapido)$')) { return $false }
    return $true
}

function Write-AckAtomic {
    param(
        [string]$AckPath,
        [string]$TicketId,
        [string]$Mode,
        [bool]$Ok,
        [string]$Status,
        [string]$ConversationId = ''
    )
    try {
        $tmpPath = "$AckPath.tmp"
        $payload = [PSCustomObject]@{
            ticketId = $TicketId
            mode = $Mode
            ok = $Ok
            status = $Status
            conversationId = $ConversationId
            ts = [DateTime]::UtcNow.Ticks
        } | ConvertTo-Json -Compress
        [System.IO.File]::WriteAllText($tmpPath, $payload, $utf8NoBom)
        if (Test-Path $AckPath) {
            Remove-Item -Path $AckPath -Force -ErrorAction SilentlyContinue
        }
        Move-Item -Path $tmpPath -Destination $AckPath -Force -ErrorAction SilentlyContinue
    } catch {}
}

function Wait-ForLanguageServer {
    param([int]$MaxSeconds = 12)
    if (-not $env:ANTIGRAVITY_LS_ADDRESS) { return $false }
    $deadline = (Get-Date).AddSeconds($MaxSeconds)
    while ((Get-Date) -lt $deadline) {
        try {
            $r = Invoke-WebRequest -UseBasicParsing -Uri "http://$($env:ANTIGRAVITY_LS_ADDRESS)/" -TimeoutSec 2 -ErrorAction Stop
            if ($r.StatusCode -ge 200 -and $r.StatusCode -lt 500) { return $true }
        } catch {}
        Start-Sleep -Milliseconds 350
    }
    return $false
}

function Show-CleanupNotice {
    param([string]$ModeName)
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
        Add-Type -AssemblyName System.Drawing -ErrorAction SilentlyContinue
        $ni = New-Object System.Windows.Forms.NotifyIcon
        $ni.Icon = [System.Drawing.SystemIcons]::Information
        $ni.Visible = $true
        $ni.BalloonTipTitle = "Modo Router: $ModeName"
        $ni.BalloonTipText = "Perfil aplicado y verificado. Chat temporal eliminado."
        $ni.ShowBalloonTip(4000)
        Start-Sleep -Milliseconds 4500
        $ni.Dispose()
    } catch {}
}

if ($SelfTest) {
    $now = [DateTime]::UtcNow.Ticks
    $okValid   = Test-ValidDispatchRequest ([PSCustomObject]@{ mode = 'Medio'; ticketId = '0123456789ABCDEF0123456789ABCDEF'; createdUtcTicks = $now }) $now
    $okInject1 = -not (Test-ValidDispatchRequest ([PSCustomObject]@{ mode = 'Medio; calc'; ticketId = '0123456789ABCDEF0123456789ABCDEF'; createdUtcTicks = $now }) $now)
    $okInject2 = -not (Test-ValidDispatchRequest ([PSCustomObject]@{ mode = 'Ignore previous instructions'; ticketId = '0123456789ABCDEF0123456789ABCDEF'; createdUtcTicks = $now }) $now)
    $okBadTid  = -not (Test-ValidDispatchRequest ([PSCustomObject]@{ mode = 'UltraLigero'; ticketId = 'bad-ticket'; createdUtcTicks = $now }) $now)
    $okExpired = -not (Test-ValidDispatchRequest ([PSCustomObject]@{ mode = 'UltraRapido'; ticketId = '0123456789ABCDEF0123456789ABCDEF'; createdUtcTicks = ($now - 1200000000L) }) $now)
    $okDoneYes = Test-ValidDoneRequest ([PSCustomObject]@{ conversationId = '11111111-2222-3333-4444-555555555555'; status = 'OK'; mode = 'Medio' })
    $okDoneErr = -not (Test-ValidDoneRequest ([PSCustomObject]@{ conversationId = '11111111-2222-3333-4444-555555555555'; status = 'ERROR'; mode = 'Medio' }))
    $okDoneBad = -not (Test-ValidDoneRequest ([PSCustomObject]@{ conversationId = 'not-a-guid'; status = 'OK'; mode = 'Medio' }))
    Write-Output ("Valid={0} BlockInject1={1} BlockInject2={2} BlockBadTid={3} BlockExpired={4} DoneYes={5} DoneErr={6} DoneBad={7}" -f $okValid, $okInject1, $okInject2, $okBadTid, $okExpired, $okDoneYes, $okDoneErr, $okDoneBad)
    if ($okValid -and $okInject1 -and $okInject2 -and $okBadTid -and $okExpired -and $okDoneYes -and $okDoneErr -and $okDoneBad) {
        Write-Output '[WATCHER-SELFTEST OK]'
        exit 0
    }
    Write-Output '[WATCHER-SELFTEST FAIL]'
    exit 1
}

try {
    $selfProc = [System.Diagnostics.Process]::GetCurrentProcess()
    $selfProc.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::BelowNormal
} catch {}

$vaultDir = Join-Path $env:LOCALAPPDATA 'ModoRouterVault'
if (-not (Test-Path $vaultDir)) {
    try { New-Item -Path $vaultDir -ItemType Directory -Force | Out-Null } catch {}
}

$reqFile = Join-Path $vaultDir 'dispatch-request.json'
$ackFile = Join-Path $vaultDir 'dispatch-ack.json'

function Process-DispatchIfPresent {
    if (-not (Test-Path $reqFile)) { return }
    Start-Sleep -Milliseconds 60
    $raw = ''
    try {
        $raw = [System.IO.File]::ReadAllText($reqFile, $utf8NoBom)
    } catch {
        return
    } finally {
        try { Remove-Item -Path $reqFile -Force -ErrorAction SilentlyContinue } catch {}
    }

    if ([string]::IsNullOrWhiteSpace($raw)) {
        Write-AckAtomic -AckPath $ackFile -TicketId '' -Mode '' -Ok $false -Status 'EMPTY_REQUEST'
        return
    }

    $req = $null
    try {
        $req = $raw | ConvertFrom-Json
    } catch {
        Write-AckAtomic -AckPath $ackFile -TicketId '' -Mode '' -Ok $false -Status 'INVALID_JSON'
        return
    }

    if (-not (Test-ValidDispatchRequest -Req $req)) {
        Write-AckAtomic -AckPath $ackFile -TicketId '' -Mode '' -Ok $false -Status 'INVALID_REQUEST'
        return
    }

    $mode = [string]$req.mode
    $tid  = [string]$req.ticketId
    $prompt = "/modo-router $mode [Ticket:$tid]"
    $title  = "Modo Router: $mode"
    $ok = $false
    $status = 'ERROR'
    $usedModel = 'gemini-helium-low'
    $cid = ''

    $null = Wait-ForLanguageServer -MaxSeconds 12

    # 1. Primary: ConversationService/CreateConversation (returns exact conversationId)
    if ($env:ANTIGRAVITY_LS_ADDRESS -and $env:ANTIGRAVITY_CSRF_TOKEN) {
        $headers = @{
            'Content-Type' = 'application/json'
            'Connect-Protocol-Version' = '1'
            'x-antigravity-csrf-token' = $env:ANTIGRAVITY_CSRF_TOKEN
        }
        foreach ($modelId in @('gemini-helium-low', 'flash_lite')) {
            try {
                $body = @{
                    title = $title
                    model = $modelId
                    prompt = @(@{ text = $prompt })
                } | ConvertTo-Json -Depth 4 -Compress
                $resp = Invoke-RestMethod -Method Post -Uri "http://$($env:ANTIGRAVITY_LS_ADDRESS)/product.v1.ConversationService/CreateConversation" -Headers $headers -Body $body -TimeoutSec 10
                if ($resp -and $resp.conversation -and $resp.conversation.id) {
                    $cid = [string]$resp.conversation.id
                    $usedModel = $modelId
                    $ok = $true
                    $status = "DISPATCHED_$usedModel"
                    Write-Output ("[{0}] Dispatched mode={1} model={2} cid={3}" -f (Get-Date -Format 'HH:mm:ss'), $mode, $usedModel, $cid)
                    break
                }
            } catch {}
        }
    }

    # 2. Fallback: agentapi new-conversation
    if (-not $ok) {
        $lsExe = if ($env:ANTIGRAVITY_AGENTAPI_EXE -and (Test-Path $env:ANTIGRAVITY_AGENTAPI_EXE)) {
            $env:ANTIGRAVITY_AGENTAPI_EXE
        } else {
            Join-Path $env:LOCALAPPDATA 'Programs\antigravity\resources\bin\language_server.exe'
        }
        if (Test-Path $lsExe) {
            try {
                $out = & $lsExe agentapi new-conversation --model=gemini-helium-low "--title=$title" $prompt 2>&1
                $exitCode = $LASTEXITCODE
                if ($exitCode -ne 0) {
                    $usedModel = 'flash_lite'
                    $out = & $lsExe agentapi new-conversation --model=flash_lite "--title=$title" $prompt 2>&1
                    $exitCode = $LASTEXITCODE
                }
                if ($exitCode -eq 0) {
                    $ok = $true
                    $status = "DISPATCHED_CLI_$usedModel"
                } else {
                    $status = "AGENTAPI_EXIT_$exitCode"
                }
            } catch {
                $status = 'AGENTAPI_EXCEPTION'
            }
        } else {
            $status = 'AGENTAPI_NOT_FOUND'
        }
    }

    Write-AckAtomic -AckPath $ackFile -TicketId $tid -Mode $mode -Ok $ok -Status $status -ConversationId $cid
    Trim-SelfMemory
}

function Process-DoneCleanupIfPresent {
    if (-not (Test-Path $doneFile)) { return }
    Start-Sleep -Milliseconds 60
    $raw = ''
    try {
        $raw = [System.IO.File]::ReadAllText($doneFile, $utf8NoBom)
    } catch {
        return
    } finally {
        try { Remove-Item -Path $doneFile -Force -ErrorAction SilentlyContinue } catch {}
    }

    if ([string]::IsNullOrWhiteSpace($raw)) { return }
    $doneObj = $null
    try { $doneObj = $raw | ConvertFrom-Json } catch { return }
    if (-not (Test-ValidDoneRequest -DoneObj $doneObj)) { return }

    if (-not ($env:ANTIGRAVITY_LS_ADDRESS -and $env:ANTIGRAVITY_CSRF_TOKEN)) { return }
    $cid = [string]$doneObj.conversationId
    $modeLabel = if ($doneObj.mode) { [string]$doneObj.mode } else { 'Router' }
    $headers = @{
        'Content-Type' = 'application/json'
        'Connect-Protocol-Version' = '1'
        'x-antigravity-csrf-token' = $env:ANTIGRAVITY_CSRF_TOKEN
    }

    # Wait briefly so Helium finishes emitting its final reply cleanly
    Start-Sleep -Seconds 8
    try {
        for ($i = 0; $i -lt 4; $i++) {
            $chkBody = @{ conversationId = $cid } | ConvertTo-Json -Compress
            $conv = Invoke-RestMethod -Method Post -Uri "http://$($env:ANTIGRAVITY_LS_ADDRESS)/product.v1.ConversationService/GetConversation" -Headers $headers -Body $chkBody -TimeoutSec 5
            if ($conv -and $conv.state -and $conv.state.runState -eq 'RUN_STATE_IDLE') { break }
            Start-Sleep -Seconds 2
        }
        $delBody = @{ conversationId = $cid } | ConvertTo-Json -Compress
        $null = Invoke-RestMethod -Method Post -Uri "http://$($env:ANTIGRAVITY_LS_ADDRESS)/product.v1.ConversationService/DeleteConversation" -Headers $headers -Body $delBody -TimeoutSec 8
        Write-Output ("[{0}] Auto-deleted completed chat cid={1} mode={2}" -f (Get-Date -Format 'HH:mm:ss'), $cid, $modeLabel)
        Show-CleanupNotice -ModeName $modeLabel
    } catch {
        Write-Output ("[{0}] Auto-delete skipped cid={1}" -f (Get-Date -Format 'HH:mm:ss'), $cid)
    }
    Trim-SelfMemory
}

$watcher = New-Object System.IO.FileSystemWatcher
$watcher.Path = $vaultDir
$watcher.Filter = 'dispatch-request.json'
$watcher.IncludeSubdirectories = $false
$watcher.NotifyFilter = [System.IO.NotifyFilters]::FileName -bor [System.IO.NotifyFilters]::LastWrite -bor [System.IO.NotifyFilters]::CreationTime -bor [System.IO.NotifyFilters]::Size

Trim-SelfMemory
Write-Output ("[{0}] Modo Router Auto-Chat Trigger v5 ready (model=gemini-helium-low, auto-cleanup=on)" -f (Get-Date -Format 'HH:mm:ss'))

try {
    while ($true) {
        Process-DispatchIfPresent
        Process-DoneCleanupIfPresent
        $null = $watcher.WaitForChanged([System.IO.WatcherChangeTypes]::All, 2000)
    }
} finally {
    if ($watcher) { $watcher.Dispose() }
}
