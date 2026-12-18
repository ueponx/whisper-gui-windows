# WhisperGui.ps1
# whisper.cpp(Vulkan版)をGUIから使うための簡易ツール
# このファイルは D:\whisper\ などの作業フォルダの直下に置く。bin、models、out、temp の各フォルダを使う。
# 起動は StartWhisperGui.bat をダブルクリックする。

# STAで動いていない場合は、STAで起動し直す(ファイル選択ダイアログに必要)
if ([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') {
    Start-Process powershell.exe -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -STA -File "' + $PSCommandPath + '"') -WindowStyle Hidden
    exit
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$Root       = $PSScriptRoot
$BinDir     = Join-Path $Root 'bin'
$ModelDir   = Join-Path $Root 'models'
$OutDir     = Join-Path $Root 'out'
$TempDir    = Join-Path $Root 'temp'
$WhisperExe = Join-Path $BinDir 'whisper-cli.exe'
$FfmpegExe  = Join-Path $BinDir 'ffmpeg.exe'
$AppTitle   = 'Whisper GUI'

function Show-Message([string]$text, [string]$icon = 'Information') {
    [void][System.Windows.Forms.MessageBox]::Show($text, $AppTitle, 'OK', $icon)
}

# ---- 事前チェック ----
if (-not (Test-Path -LiteralPath $WhisperExe)) {
    Show-Message ("bin\whisper-cli.exe が見つかりません。`r`n" + $WhisperExe) 'Error'
    exit 1
}
if (-not (Test-Path -LiteralPath $FfmpegExe)) {
    $found = Get-Command ffmpeg.exe -ErrorAction SilentlyContinue
    if ($found) { $FfmpegExe = $found.Source }
}
foreach ($d in @($OutDir, $TempDir)) {
    if (-not (Test-Path -LiteralPath $d)) { [void](New-Item -ItemType Directory -Path $d) }
}

$models = @(Get-ChildItem -LiteralPath $ModelDir -Filter 'ggml-*.bin' -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -notmatch 'silero' } | Sort-Object Name)
if ($models.Count -eq 0) {
    Show-Message ("models フォルダにWhisperのモデルがありません。`r`n" + $ModelDir) 'Error'
    exit 1
}
$vadModel = Get-ChildItem -LiteralPath $ModelDir -Filter 'ggml-silero*.bin' -ErrorAction SilentlyContinue |
    Sort-Object Name -Descending | Select-Object -First 1

# ---- 画面 ----
$form = New-Object System.Windows.Forms.Form
$form.Text = $AppTitle
$form.Size = New-Object System.Drawing.Size(780, 720)
$form.MinimumSize = New-Object System.Drawing.Size(780, 600)
$form.StartPosition = 'CenterScreen'
$form.Font = New-Object System.Drawing.Font('Yu Gothic UI', 9)
$form.AllowDrop = $true

function Add-Label([string]$text, [int]$x, [int]$y, [int]$w = 90) {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text
    $l.Location = New-Object System.Drawing.Point($x, $y)
    $l.Size = New-Object System.Drawing.Size($w, 23)
    $l.TextAlign = 'MiddleLeft'
    $form.Controls.Add($l)
}

Add-Label '入力ファイル' 12 14
$txtFile = New-Object System.Windows.Forms.TextBox
$txtFile.Location = New-Object System.Drawing.Point(110, 14)
$txtFile.Size = New-Object System.Drawing.Size(540, 23)
$txtFile.Anchor = 'Top,Left,Right'
$form.Controls.Add($txtFile)

$btnBrowse = New-Object System.Windows.Forms.Button
$btnBrowse.Text = '参照...'
$btnBrowse.Location = New-Object System.Drawing.Point(660, 12)
$btnBrowse.Size = New-Object System.Drawing.Size(90, 27)
$btnBrowse.Anchor = 'Top,Right'
$form.Controls.Add($btnBrowse)

Add-Label 'モデル' 12 50
$cmbModel = New-Object System.Windows.Forms.ComboBox
$cmbModel.DropDownStyle = 'DropDownList'
$cmbModel.Location = New-Object System.Drawing.Point(110, 50)
$cmbModel.Size = New-Object System.Drawing.Size(330, 23)
foreach ($m in $models) { [void]$cmbModel.Items.Add($m.Name) }
$pick = 0
for ($i = 0; $i -lt $models.Count; $i++) {
    if ($models[$i].Name -eq 'ggml-large-v3.bin') { $pick = $i; break }
}
$cmbModel.SelectedIndex = $pick
$form.Controls.Add($cmbModel)

Add-Label '言語' 460 50 40
$cmbLang = New-Object System.Windows.Forms.ComboBox
$cmbLang.DropDownStyle = 'DropDownList'
$cmbLang.Location = New-Object System.Drawing.Point(505, 50)
$cmbLang.Size = New-Object System.Drawing.Size(100, 23)
foreach ($code in @('ja', 'en', 'auto')) { [void]$cmbLang.Items.Add($code) }
$cmbLang.SelectedIndex = 0
$form.Controls.Add($cmbLang)

$chkVad = New-Object System.Windows.Forms.CheckBox
$chkVad.Text = 'VADで無音や雑音を除く'
$chkVad.Location = New-Object System.Drawing.Point(110, 86)
$chkVad.Size = New-Object System.Drawing.Size(500, 23)
if ($vadModel) {
    $chkVad.Checked = $true
} else {
    $chkVad.Checked = $false
    $chkVad.Enabled = $false
    $chkVad.Text = 'VADで無音や雑音を除く(models にVADモデルがありません)'
}
$form.Controls.Add($chkVad)

$chkTest = New-Object System.Windows.Forms.CheckBox
$chkTest.Text = '先頭から指定した分だけ処理する(テスト用)'
$chkTest.Location = New-Object System.Drawing.Point(110, 114)
$chkTest.Size = New-Object System.Drawing.Size(330, 23)
$form.Controls.Add($chkTest)

$numMin = New-Object System.Windows.Forms.NumericUpDown
$numMin.Location = New-Object System.Drawing.Point(445, 114)
$numMin.Size = New-Object System.Drawing.Size(60, 23)
$numMin.Minimum = 1
$numMin.Maximum = 600
$numMin.Value = 5
$form.Controls.Add($numMin)
Add-Label '分' 510 114 30

$chkMc = New-Object System.Windows.Forms.CheckBox
$chkMc.Text = '繰り返しを抑える(用語リストがあれば -mc 64、なければ -mc 0)'
$chkMc.Location = New-Object System.Drawing.Point(110, 142)
$chkMc.Size = New-Object System.Drawing.Size(560, 23)
$form.Controls.Add($chkMc)

Add-Label '用語リスト' 12 176
$txtPrompt = New-Object System.Windows.Forms.TextBox
$txtPrompt.Multiline = $true
$txtPrompt.ScrollBars = 'Vertical'
$txtPrompt.Location = New-Object System.Drawing.Point(110, 176)
$txtPrompt.Size = New-Object System.Drawing.Size(640, 60)
$txtPrompt.Anchor = 'Top,Left,Right'
$form.Controls.Add($txtPrompt)
Add-Label '社名、製品名、略語などを、読点か改行で区切って入れると、誤認識が減ります。' 110 238 640

Add-Label '出力形式' 12 268
$chkTxt = New-Object System.Windows.Forms.CheckBox
$chkTxt.Text = 'txt(本文のみ)'
$chkTxt.Checked = $true
$chkTxt.Location = New-Object System.Drawing.Point(110, 268)
$chkTxt.Size = New-Object System.Drawing.Size(130, 23)
$form.Controls.Add($chkTxt)
$chkSrt = New-Object System.Windows.Forms.CheckBox
$chkSrt.Text = 'srt(時刻つき)'
$chkSrt.Checked = $true
$chkSrt.Location = New-Object System.Drawing.Point(250, 268)
$chkSrt.Size = New-Object System.Drawing.Size(130, 23)
$form.Controls.Add($chkSrt)

$btnStart = New-Object System.Windows.Forms.Button
$btnStart.Text = '文字起こし開始'
$btnStart.Location = New-Object System.Drawing.Point(110, 304)
$btnStart.Size = New-Object System.Drawing.Size(150, 34)
$form.Controls.Add($btnStart)

$btnCancel = New-Object System.Windows.Forms.Button
$btnCancel.Text = '中止'
$btnCancel.Enabled = $false
$btnCancel.Location = New-Object System.Drawing.Point(270, 304)
$btnCancel.Size = New-Object System.Drawing.Size(80, 34)
$form.Controls.Add($btnCancel)

$btnOpenTxt = New-Object System.Windows.Forms.Button
$btnOpenTxt.Text = '結果を開く'
$btnOpenTxt.Enabled = $false
$btnOpenTxt.Location = New-Object System.Drawing.Point(360, 304)
$btnOpenTxt.Size = New-Object System.Drawing.Size(110, 34)
$form.Controls.Add($btnOpenTxt)

$btnOpenOut = New-Object System.Windows.Forms.Button
$btnOpenOut.Text = '出力フォルダ'
$btnOpenOut.Location = New-Object System.Drawing.Point(480, 304)
$btnOpenOut.Size = New-Object System.Drawing.Size(110, 34)
$form.Controls.Add($btnOpenOut)

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Text = '待機中です。入力ファイルを選んで、開始を押してください。'
$lblStatus.Location = New-Object System.Drawing.Point(110, 344)
$lblStatus.Size = New-Object System.Drawing.Size(640, 40)
$lblStatus.Anchor = 'Top,Left,Right'
$form.Controls.Add($lblStatus)

$txtLog = New-Object System.Windows.Forms.TextBox
$txtLog.Multiline = $true
$txtLog.ReadOnly = $true
$txtLog.ScrollBars = 'Vertical'
$txtLog.BackColor = [System.Drawing.Color]::White
$txtLog.Font = New-Object System.Drawing.Font('Consolas', 9)
$txtLog.Location = New-Object System.Drawing.Point(12, 392)
$txtLog.Size = New-Object System.Drawing.Size(738, 270)
$txtLog.Anchor = 'Top,Bottom,Left,Right'
$form.Controls.Add($txtLog)

# ---- 処理の状態 ----
$script:Proc      = $null
$script:Stage     = 'Idle'
$script:Job       = $null
$script:OutFile   = $null
$script:ErrFile   = $null
$script:OutReader = $null
$script:ErrReader = $null
$script:Cancelled = $false
$script:LastTxt   = $null

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 500

function Add-Log([string]$text) {
    if ([string]::IsNullOrEmpty($text)) { return }
    $txtLog.AppendText($text)
}

function Open-Tail([string]$path) {
    try {
        $fs = New-Object System.IO.FileStream($path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        return (New-Object System.IO.StreamReader($fs, [System.Text.Encoding]::UTF8))
    } catch {
        return $null
    }
}

# 外部プログラムが出力したログファイルの新しい部分を、画面のログ欄に足す
function Update-Log {
    if (-not $script:OutReader -and $script:OutFile -and (Test-Path -LiteralPath $script:OutFile)) {
        $script:OutReader = Open-Tail $script:OutFile
    }
    if (-not $script:ErrReader -and $script:ErrFile -and (Test-Path -LiteralPath $script:ErrFile)) {
        $script:ErrReader = Open-Tail $script:ErrFile
    }
    foreach ($r in @($script:OutReader, $script:ErrReader)) {
        if ($r) {
            $t = $r.ReadToEnd()
            if ($t) { Add-Log ($t -replace "\r\n|\r|\n", "`r`n") }
        }
    }
}

function Close-Readers {
    foreach ($r in @($script:OutReader, $script:ErrReader)) {
        if ($r) { $r.Dispose() }
    }
    $script:OutReader = $null
    $script:ErrReader = $null
}

function Set-Running([bool]$running) {
    $btnStart.Enabled  = -not $running
    $btnCancel.Enabled = $running
    foreach ($c in @($txtFile, $btnBrowse, $cmbModel, $cmbLang, $chkTest, $numMin, $chkMc, $txtPrompt, $chkTxt, $chkSrt)) {
        $c.Enabled = -not $running
    }
    $chkVad.Enabled = ((-not $running) -and [bool]$vadModel)
    if ($running) { $timer.Start() } else { $timer.Stop() }
}

function Start-Native([string]$exe, [string]$argLine, [string]$tag) {
    $script:OutFile = Join-Path $TempDir ($tag + '.out.log')
    $script:ErrFile = Join-Path $TempDir ($tag + '.err.log')
    foreach ($f in @($script:OutFile, $script:ErrFile)) {
        if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force }
    }
    Add-Log ('> ' + (Split-Path $exe -Leaf) + ' ' + $argLine + "`r`n")
    $script:Proc = Start-Process -FilePath $exe -ArgumentList $argLine -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput $script:OutFile -RedirectStandardError $script:ErrFile
    $null = $script:Proc.Handle
}

function Stop-Transcribe([string]$message) {
    Close-Readers
    $script:Stage = 'Idle'
    if ($script:Job -and $script:Job.Wav) {
        Remove-Item -LiteralPath $script:Job.Wav -Force -ErrorAction SilentlyContinue
    }
    Set-Running $false
    $lblStatus.Text = $message
    Add-Log ("`r`n" + $message + "`r`n")
}

function Start-WhisperStage {
    $j = $script:Job
    $a = '-m "' + $j.Model + '" -f "' + $j.Wav + '" -l ' + $j.Lang + ' -pp'
    if ($j.Txt) { $a += ' -otxt' }
    if ($j.Srt) { $a += ' -osrt' }
    $a += ' -of "' + $j.OutBase + '"'
    if ($j.Vad) { $a += ' --vad -vm "' + $j.VadModel + '"' }
    if ($j.Mc) {
        # -mc 0 を指定すると --prompt の用語リストが捨てられるため、用語リストがあるときは 64 にする
        if ($j.Prompt) { $a += ' -mc 64' } else { $a += ' -mc 0' }
    }
    if ($j.Prompt) { $a += ' --prompt "' + $j.Prompt + '"' }
    $script:Stage = 'whisper'
    $lblStatus.Text = '文字起こし中です。しばらくお待ちください。'
    Start-Native $WhisperExe $a ('whisper_' + $j.Stamp)
}

function Complete-Transcribe {
    $j = $script:Job
    $suffix = ''
    if ($j.Test) { $suffix = '_test' }
    $saved = @()
    foreach ($ext in @('txt', 'srt')) {
        $src = $j.OutBase + '.' + $ext
        if (Test-Path -LiteralPath $src) {
            $dest = Join-Path $OutDir ($j.Name + $suffix + '.' + $ext)
            if (Test-Path -LiteralPath $dest) {
                $dest = Join-Path $OutDir ($j.Name + $suffix + '_' + $j.Stamp + '.' + $ext)
            }
            Move-Item -LiteralPath $src -Destination $dest -Force
            $saved += $dest
        }
    }
    Remove-Item -LiteralPath $j.Wav -Force -ErrorAction SilentlyContinue
    $script:Stage = 'Idle'
    Set-Running $false

    # 起動ログから、使われたGPUの行を探す
    $gpu = [regex]::Match($txtLog.Text, '(?m)^ggml_vulkan: \d+ = [^\r\n]*')
    $gpuText = 'GPUの使用を示す行が見つかりません。CPUで動いた可能性があります。'
    if ($gpu.Success) { $gpuText = $gpu.Value }

    if ($saved.Count -eq 0) {
        $lblStatus.Text = '終了しましたが、出力ファイルが見つかりません。ログを確認してください。'
        return
    }
    $script:LastTxt = $saved | Where-Object { $_ -like '*.txt' } | Select-Object -First 1
    $btnOpenTxt.Enabled = [bool]$script:LastTxt
    $lblStatus.Text = ('完了しました。出力先は ' + ($saved -join ' / ') + ' です。') + "`r`n" + $gpuText
    Add-Log ("`r`n" + '完了しました。' + "`r`n")
}

function Start-Transcribe {
    $inFile = $txtFile.Text.Trim().Trim('"')
    if (-not (Test-Path -LiteralPath $inFile -PathType Leaf)) {
        Show-Message '入力ファイルが見つかりません。' 'Warning'
        return
    }
    if (-not (Test-Path -LiteralPath $FfmpegExe)) {
        Show-Message 'ffmpeg.exe が見つかりません。bin フォルダに置くか、PATHを通してください。' 'Warning'
        return
    }
    if (-not ($chkTxt.Checked -or $chkSrt.Checked)) {
        Show-Message '出力形式を1つ以上選んでください。' 'Warning'
        return
    }

    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
    $prompt = ($txtPrompt.Text -replace '"', '' -replace "\r\n|\r|\n", ', ').Trim().Trim(',').Trim()
    $vadPath = ''
    if ($vadModel) { $vadPath = $vadModel.FullName }
    $script:Job = @{
        Input    = $inFile
        Name     = [System.IO.Path]::GetFileNameWithoutExtension($inFile)
        Stamp    = $stamp
        Wav      = Join-Path $TempDir ('work_' + $stamp + '.wav')
        OutBase  = Join-Path $TempDir ('work_' + $stamp)
        Model    = Join-Path $ModelDir $cmbModel.SelectedItem
        Lang     = $cmbLang.SelectedItem
        Vad      = ($chkVad.Checked -and [bool]$vadModel)
        VadModel = $vadPath
        Mc       = $chkMc.Checked
        Txt      = $chkTxt.Checked
        Srt      = $chkSrt.Checked
        Test     = $chkTest.Checked
        Prompt   = $prompt
    }

    $script:Cancelled = $false
    $btnOpenTxt.Enabled = $false
    $txtLog.Clear()
    $lblStatus.Text = '音声を変換しています。'
    Set-Running $true

    # 音声を16kHzのモノラルWAVに変換する
    $ff = '-hide_banner -loglevel warning -nostdin -y'
    if ($script:Job.Test) { $ff += ' -ss 0 -t ' + ([int]$numMin.Value * 60) }
    $ff += ' -i "' + $inFile + '" -ar 16000 -ac 1 -c:a pcm_s16le "' + $script:Job.Wav + '"'
    $script:Stage = 'ffmpeg'
    try {
        Start-Native $FfmpegExe $ff ('ffmpeg_' + $stamp)
    } catch {
        Stop-Transcribe ('起動に失敗しました。' + $_.Exception.Message)
    }
}

# ---- イベント ----
$timer.Add_Tick({
    Update-Log
    if ($script:Proc -and $script:Proc.HasExited) {
        Update-Log
        $code = $script:Proc.ExitCode
        $stage = $script:Stage
        $script:Proc = $null
        Close-Readers
        if ($script:Cancelled) { return }
        if ($code -ne 0) {
            Stop-Transcribe ('処理が失敗しました。終了コードは ' + $code + ' です。ログを確認してください。')
            return
        }
        try {
            if ($stage -eq 'ffmpeg') { Start-WhisperStage } else { Complete-Transcribe }
        } catch {
            Stop-Transcribe ('次の処理に進めませんでした。' + $_.Exception.Message)
        }
    }
})

$btnBrowse.Add_Click({
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Filter = '音声ファイル|*.m4a;*.mp3;*.wav;*.aac;*.flac;*.ogg;*.mp4;*.mkv|すべてのファイル|*.*'
    $audioDir = Join-Path $Root 'audio'
    if (Test-Path -LiteralPath $audioDir) { $dlg.InitialDirectory = $audioDir }
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { $txtFile.Text = $dlg.FileName }
})

$form.Add_DragEnter({
    param($sender, $e)
    if ($e.Data.GetDataPresent([System.Windows.Forms.DataFormats]::FileDrop)) { $e.Effect = 'Copy' }
})
$form.Add_DragDrop({
    param($sender, $e)
    $files = $e.Data.GetData([System.Windows.Forms.DataFormats]::FileDrop)
    if ($files -and $files.Count -gt 0) { $txtFile.Text = $files[0] }
})

$btnStart.Add_Click({ Start-Transcribe })

$btnCancel.Add_Click({
    $script:Cancelled = $true
    if ($script:Proc) {
        Stop-Process -Id $script:Proc.Id -Force -ErrorAction SilentlyContinue
        $script:Proc = $null
    }
    Stop-Transcribe '中止しました。'
})

$btnOpenTxt.Add_Click({
    if ($script:LastTxt -and (Test-Path -LiteralPath $script:LastTxt)) {
        Start-Process notepad.exe -ArgumentList ('"' + $script:LastTxt + '"')
    }
})

$btnOpenOut.Add_Click({
    Start-Process explorer.exe -ArgumentList ('"' + $OutDir + '"')
})

$form.Add_FormClosing({
    if ($script:Proc) { Stop-Process -Id $script:Proc.Id -Force -ErrorAction SilentlyContinue }
    Close-Readers
})

[void]$form.ShowDialog()
$timer.Dispose()
