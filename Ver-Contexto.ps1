param(
    [string]$ConversationId = '',
    [switch]$NoGui
)

$ErrorActionPreference = 'SilentlyContinue'

$cOacute = [char]0x00F3 # ó
$cAacute = [char]0x00E1 # á
$cEacute = [char]0x00E9 # é
$cIacute = [char]0x00ED # í
$cUacute = [char]0x00FA # ú
$cOcap   = [char]0x00D3 # Ó
$cDot    = [char]0x00B7 # ·
$cArrow  = [char]0x2192 # →

$brainDir = if ($env:USERPROFILE) { Join-Path $env:USERPROFILE '.gemini\antigravity\brain' } else { 'C:\Users\Josep\.gemini\antigravity\brain' }
$transcriptPath = $null

if ($ConversationId) {
    $candidate = Join-Path $brainDir "$ConversationId\.system_generated\logs\transcript.jsonl"
    if (Test-Path $candidate) { $transcriptPath = $candidate }
} else {
    $latest = Get-ChildItem -Path $brainDir -Filter 'transcript.jsonl' -Recurse -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -match '\\\.system_generated\\logs\\transcript\.jsonl$' } |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1
    if ($latest) { $transcriptPath = $latest.FullName }
}

if (-not $transcriptPath -or -not (Test-Path $transcriptPath)) {
    Write-Output "No se encontro transcript.jsonl en $brainDir"
    exit 1
}

$convName = (Split-Path (Split-Path (Split-Path $transcriptPath -Parent) -Parent) -Parent) | Split-Path -Leaf
$fileInfo = Get-Item $transcriptPath
$lines = Get-Content -Path $transcriptPath -Encoding UTF8
$totalLines = $lines.Count

$lastStep = -1
$lastModel = 'desconocido'
$lastInput = 0
$lastCache = 0
$lastTotal = 0
$peakTotal = 0
$peakStep = -1
$compacted = $false

foreach ($line in $lines) {
    if ($line -match 'CONTEXT_SUMMARY') { $compacted = $true }
    if ($line -match '"input_tokens"\s*:') {
        try {
            $obj = $line | ConvertFrom-Json
            $inTok = [int64]($obj.input_tokens)
            $caTok = [int64]($obj.cache_read_tokens)
            $sumTok = $inTok + $caTok
            if ($sumTok -gt 0) {
                $lastStep = [int]$obj.step_index
                if ($obj.model) { $lastModel = [string]$obj.model }
                $lastInput = $inTok
                $lastCache = $caTok
                $lastTotal = $sumTok
                if ($sumTok -gt $peakTotal) {
                    $peakTotal = $sumTok
                    $peakStep = $lastStep
                }
            }
        } catch {}
    }
}

$geminiLimit = 1000000
$opusLimit   = 200000
$geminiPct   = [math]::Min(100, [math]::Round(($lastTotal / $geminiLimit) * 100, 1))
$opusPct     = [math]::Min(100, [math]::Round(($lastTotal / $opusLimit) * 100, 1))
$fileKB      = [math]::Round($fileInfo.Length / 1KB, 1)

if ($lastTotal -lt 100000) {
    $statusLabel = "${cOcap}ptimo (ligero y r${cAacute}pido)"
    $statusColor = '#15803d'
    $advice = "Puedes seguir trabajando normalmente en este chat."
} elseif ($lastTotal -lt 150000) {
    $statusLabel = "Moderado (atento si cambias a Opus 5.5)"
    $statusColor = '#b45309'
    $advice = "Bien en Gemini (${geminiPct}%), pero en Opus 5.5 ya ocupa ${opusPct}%. Usa /compact si notas lentitud."
} elseif ($lastTotal -lt 350000) {
    $statusLabel = "Cargado para Opus 5.5 (bien en Gemini)"
    $statusColor = '#c2410c'
    $advice = "En Gemini sigue c${cOacute}modo (${geminiPct}%). Si usas Opus 5.5, usa /compact o abre chat nuevo con ESTADO-PROYECTO.md."
} else {
    $statusLabel = "Saturado (conviene compactar o cambiar de chat)"
    $statusColor = '#b91c1c'
    $advice = "Usa /compact ahora o inicia un chat nuevo pegando ESTADO-PROYECTO.md."
}

$compactText = if ($compacted) { "S${cIacute} (ya se compact${cOacute} historial previo)" } else { "No" }

$summary = [PSCustomObject]@{
    ConversationId  = $convName
    TranscriptKB    = $fileKB
    TotalLines      = $totalLines
    LastStep        = $lastStep
    Model           = $lastModel
    InputTokens     = $lastInput
    CacheReadTokens = $lastCache
    ActiveTokens    = $lastTotal
    PeakTokens      = $peakTotal
    PeakStep        = $peakStep
    GeminiPct       = $geminiPct
    OpusPct         = $opusPct
    Compacted       = $compacted
    Status          = ($statusLabel -replace '[\u00D3]','O' -replace '[\u00E1]','a' -replace '[\u00F3]','o')
}

if ($NoGui) {
    $summary | Format-List
    Write-Output ("Consejo: " + ($advice -replace '[\u00F3]','o'))
    exit 0
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$form = New-Object System.Windows.Forms.Form
$form.Text = "Ventana de Contexto ${cDot} Antigravity"
$form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
$form.MaximizeBox = $false
$form.MinimizeBox = $true
$form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
$form.ClientSize = New-Object System.Drawing.Size(470, 290)
$form.BackColor = [System.Drawing.Color]::White
$form.Font = New-Object System.Drawing.Font('Segoe UI', 9.5)

$lblTitle = New-Object System.Windows.Forms.Label
$lblTitle.Text = "Uso actual: {0:N0} tokens  (pico: {1:N0})" -f $lastTotal, $peakTotal
$lblTitle.Location = New-Object System.Drawing.Point(20, 16)
$lblTitle.Size = New-Object System.Drawing.Size(430, 26)
$lblTitle.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 11.5)
$lblTitle.ForeColor = [System.Drawing.Color]::FromArgb(15, 23, 42)
$form.Controls.Add($lblTitle)

$lblMeta = New-Object System.Windows.Forms.Label
$lblMeta.Text = "Chat: $convName  ${cDot}  Paso $lastStep ($totalLines l${cIacute}neas, $fileKB KB)  ${cDot}  Compactado: $compactText"
$lblMeta.Location = New-Object System.Drawing.Point(20, 44)
$lblMeta.Size = New-Object System.Drawing.Size(430, 20)
$lblMeta.Font = New-Object System.Drawing.Font('Segoe UI', 8.2)
$lblMeta.ForeColor = [System.Drawing.Color]::FromArgb(100, 116, 139)
$form.Controls.Add($lblMeta)

$lblGem = New-Object System.Windows.Forms.Label
$lblGem.Text = "Gemini (1,000,000 tokens): ${geminiPct}%"
$lblGem.Location = New-Object System.Drawing.Point(20, 78)
$lblGem.Size = New-Object System.Drawing.Size(430, 20)
$form.Controls.Add($lblGem)

$barGem = New-Object System.Windows.Forms.ProgressBar
$barGem.Location = New-Object System.Drawing.Point(20, 100)
$barGem.Size = New-Object System.Drawing.Size(428, 18)
$barGem.Minimum = 0
$barGem.Maximum = 100
$barGem.Value = [int][math]::Round($geminiPct)
$form.Controls.Add($barGem)

$lblOpus = New-Object System.Windows.Forms.Label
$lblOpus.Text = "Claude Opus 5.5 (200,000 tokens): ${opusPct}%"
$lblOpus.Location = New-Object System.Drawing.Point(20, 132)
$lblOpus.Size = New-Object System.Drawing.Size(430, 20)
$form.Controls.Add($lblOpus)

$barOpus = New-Object System.Windows.Forms.ProgressBar
$barOpus.Location = New-Object System.Drawing.Point(20, 154)
$barOpus.Size = New-Object System.Drawing.Size(428, 18)
$barOpus.Minimum = 0
$barOpus.Maximum = 100
$barOpus.Value = [int][math]::Round($opusPct)
$form.Controls.Add($barOpus)

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Text = "Estado: $statusLabel"
$lblStatus.Location = New-Object System.Drawing.Point(20, 186)
$lblStatus.Size = New-Object System.Drawing.Size(430, 22)
$lblStatus.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
$lblStatus.ForeColor = [System.Drawing.ColorTranslator]::FromHtml($statusColor)
$form.Controls.Add($lblStatus)

$lblAdvice = New-Object System.Windows.Forms.Label
$lblAdvice.Text = $advice
$lblAdvice.Location = New-Object System.Drawing.Point(20, 210)
$lblAdvice.Size = New-Object System.Drawing.Size(430, 34)
$lblAdvice.Font = New-Object System.Drawing.Font('Segoe UI', 8.5)
$lblAdvice.ForeColor = [System.Drawing.Color]::FromArgb(71, 85, 105)
$form.Controls.Add($lblAdvice)

$btnClose = New-Object System.Windows.Forms.Button
$btnClose.Text = 'Cerrar'
$btnClose.Location = New-Object System.Drawing.Point(348, 248)
$btnClose.Size = New-Object System.Drawing.Size(100, 30)
$btnClose.Add_Click({ $form.Close() })
$form.Controls.Add($btnClose)
$form.AcceptButton = $btnClose
$form.CancelButton = $btnClose

$null = $form.ShowDialog()
$form.Dispose()
