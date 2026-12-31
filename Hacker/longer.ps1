# tcp-multi.ps1
# 5430 弹窗 | 5431 文件操作 | 5432 Base64 传输 | 5433 执行命令
# 5434-5437 空置 | 5438 关机/重启 | 5439 自我关闭/重启
# 命名管道 AliveCheck -> 等 2 秒 -> 向 AliveCheckBack 发送 "I am alive!"

$ports = 5430..5439
$listeners    = @{}
$asyncResults = @{}
$startedPorts = @()
$script:shouldExit    = $false
$script:shouldRestart = $false

# =========================================================
# 异步弹窗队列（STA runspace，字符串脚本）
# =========================================================
$popupQueue = New-Object System.Collections.Queue
$popupLock  = New-Object System.Object

$popupRunspace = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace()
$popupRunspace.ApartmentState = [System.Threading.ApartmentState]::STA
$popupRunspace.Open()
$popupPS = [System.Management.Automation.PowerShell]::Create()
$popupPS.Runspace = $popupRunspace

$popupScript = @'
param($queue, $lock)
while ($true) {
    $msg = $null
    [System.Threading.Monitor]::Enter($lock)
    try {
        if ($queue.Count -gt 0) { $msg = $queue.Dequeue() }
    } finally {
        [System.Threading.Monitor]::Exit($lock)
    }
    if ($msg -ne $null) {
        try {
            $w = New-Object -ComObject WScript.Shell
            $w.Popup([string]$msg, 0, "接受", 64) | Out-Null
        } catch {}
    } else {
        Start-Sleep -Milliseconds 100
    }
}
'@

$null = $popupPS.AddScript($popupScript).AddArgument($popupQueue).AddArgument($popupLock)
$popupAsync = $popupPS.BeginInvoke()

function Show-PopupAsync($message) {
    [System.Threading.Monitor]::Enter($popupLock)
    try { $popupQueue.Enqueue([string]$message) }
    finally { [System.Threading.Monitor]::Exit($popupLock) }
}

# =========================================================
# 命名管道 AliveCheck runspace（MTA，字符串脚本）
# =========================================================
$pipeRunspace = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace()
$pipeRunspace.ApartmentState = [System.Threading.ApartmentState]::MTA
$pipeRunspace.Open()
$pipePS = [System.Management.Automation.PowerShell]::Create()
$pipePS.Runspace = $pipeRunspace

$pipeScript = @'
Add-Type -AssemblyName System.Core -ErrorAction SilentlyContinue

function Send-PipeMessage {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)] [string]$PipeName,
        [Parameter(Mandatory=$true)] [string[]]$Message,
        [int]$TimeoutMs = 3000
    )
    $encoding = New-Object System.Text.UTF8Encoding -ArgumentList $false
    $pipe   = $null
    $writer = $null
    try {
        $pipe = New-Object System.IO.Pipes.NamedPipeClientStream `
            -ArgumentList ".", $PipeName, ([System.IO.Pipes.PipeDirection]::Out)
        $pipe.Connect($TimeoutMs)
        $writer = New-Object System.IO.StreamWriter -ArgumentList $pipe, $encoding
        foreach ($m in $Message) { $writer.WriteLine($m) }
        $writer.Flush()
    }
    finally {
        if ($writer) { $writer.Dispose() }
        if ($pipe)   { $pipe.Dispose() }
    }
}

function Receive-PipeMessage {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)] [string]$PipeName,
        [switch]$Continuous,
        [scriptblock]$OnMessage,
        [int]$TimeoutSeconds = 5
    )
    $encoding = New-Object System.Text.UTF8Encoding -ArgumentList $false
    $useTimeout = $PSBoundParameters.ContainsKey('TimeoutSeconds')

    if ($useTimeout) {
        $timeoutMs = [Math]::Max(0, $TimeoutSeconds * 1000)
        $pipe   = $null
        $reader = $null
        try {
            $pipe = New-Object System.IO.Pipes.NamedPipeServerStream `
                -ArgumentList $PipeName, ([System.IO.Pipes.PipeDirection]::In), 1, ([System.IO.Pipes.PipeOptions]::Asynchronous)
            $async = $pipe.BeginWaitForConnection($null, $null)
            if (-not $async.AsyncWaitHandle.WaitOne($timeoutMs)) { return $false }
            $pipe.EndWaitForConnection($async)
            $reader = New-Object System.IO.StreamReader -ArgumentList $pipe, $encoding
            while ($true) {
                $line = $reader.ReadLine()
                if ($null -eq $line) { break }
                if ($OnMessage) { & $OnMessage $line } else { Write-Output $line }
            }
            return $true
        }
        finally {
            if ($reader) { $reader.Dispose() }
            if ($pipe)   { $pipe.Dispose() }
        }
    }

    do {
        $pipe   = $null
        $reader = $null
        try {
            $pipe = New-Object System.IO.Pipes.NamedPipeServerStream `
                -ArgumentList $PipeName, ([System.IO.Pipes.PipeDirection]::In)
            $pipe.WaitForConnection()
            $reader = New-Object System.IO.StreamReader -ArgumentList $pipe, $encoding
            while ($true) {
                $line = $reader.ReadLine()
                if ($null -eq $line) { break }
                if ($OnMessage) { & $OnMessage $line } else { Write-Output $line }
            }
        }
        finally {
            if ($reader) { $reader.Dispose() }
            if ($pipe)   { $pipe.Dispose() }
            Start-Sleep -Milliseconds 50
        }
    } while ($Continuous)
}

while ($true) {
    try {
        Receive-PipeMessage -PipeName "AliveCheck" -Continuous -OnMessage {
            param($line)
            if ($line -eq "AliveCheck") {
                Start-Sleep -Seconds 2
                try {
                    Send-PipeMessage -PipeName "AliveCheckBack" -Message "I am alive!"
                } catch {}
            }
        }
    } catch {
        Start-Sleep -Seconds 1
    }
}
'@

$null = $pipePS.AddScript($pipeScript)
$pipeAsync = $pipePS.BeginInvoke()

Start-Sleep -Milliseconds 500
if ($pipePS.Streams.Error.Count -gt 0) {
    Write-Host "管道 runspace 报错：" -ForegroundColor Red
    $pipePS.Streams.Error | ForEach-Object { Write-Host $_.ToString() -ForegroundColor Red }
}

# =========================================================
# 通用辅助
# =========================================================
function Read-AllBytes($stream) {
    $stream.ReadTimeout = 1000
    $ms  = New-Object System.IO.MemoryStream
    $buf = New-Object byte[] 8192
    while ($true) {
        try {
            $n = $stream.Read($buf, 0, $buf.Length)
            if ($n -le 0) { break }
            $ms.Write($buf, 0, $n)
        } catch { break }
    }
    return ,$ms.ToArray()
}

function Send-Text($stream, $text) {
    $bytes = [System.Text.Encoding]::UTF8.GetBytes([string]$text)
    $stream.Write($bytes, 0, $bytes.Length)
    $stream.Flush()
}

function Decode-Bytes($bytes) {
    $text = [System.Text.Encoding]::UTF8.GetString($bytes)
    if ($text.IndexOf([char]0xFFFD) -ge 0) {
        $text = [System.Text.Encoding]::GetEncoding(936).GetString($bytes)
    }
    return $text
}

function Split-Command($text) {
    $idx = $text.IndexOf("`n")
    if ($idx -lt 0) { $first = $text; $rest = "" }
    else { $first = $text.Substring(0, $idx); $rest = $text.Substring($idx + 1) }
    $first = $first.TrimEnd("`r")
    $sp = $first.IndexOf(" ")
    if ($sp -lt 0) { $cmd = $first.Trim().ToUpper(); $path = "" }
    else { $cmd = $first.Substring(0, $sp).Trim().ToUpper(); $path = $first.Substring($sp + 1).Trim() }
    return @{ Cmd = $cmd; Path = $path; Rest = $rest }
}

# =========================================================
# 5431 文件操作
# =========================================================
function Handle-FileOp($text, $stream) {
    $r = Split-Command $text
    switch ($r.Cmd) {
        "WRITE" {
            try {
                $dir = Split-Path -Parent $r.Path
                if ($dir -and -not (Test-Path -LiteralPath $dir)) {
                    New-Item -ItemType Directory -Path $dir -Force | Out-Null
                }
                [System.IO.File]::WriteAllText($r.Path, $r.Rest, [System.Text.Encoding]::UTF8)
                Send-Text $stream "OK"
            } catch { Send-Text $stream ("ERR " + $_.Exception.Message) }
        }
        "DELETE" {
            try {
                Remove-Item -LiteralPath $r.Path -Force
                Send-Text $stream "OK"
            } catch { Send-Text $stream ("ERR " + $_.Exception.Message) }
        }
        "READ" {
            try {
                $c = [System.IO.File]::ReadAllText($r.Path)
                Send-Text $stream $c
            } catch { Send-Text $stream ("ERR " + $_.Exception.Message) }
        }
        "LIST" {
            try {
                $items = Get-ChildItem -LiteralPath $r.Path | ForEach-Object {
                    "$($_.Mode) $($_.Length) $($_.Name)"
                }
                Send-Text $stream ($items -join "`r`n")
            } catch { Send-Text $stream ("ERR " + $_.Exception.Message) }
        }
        default { Send-Text $stream ("ERR unknown command: " + $r.Cmd) }
    }
}

# =========================================================
# 5432 Base64 传输
# =========================================================
function Handle-Base64($text, $stream) {
    $r = Split-Command $text
    switch ($r.Cmd) {
        "UPLOAD" {
            try {
                $b64 = ($r.Rest -replace "\s", "")
                $bytes = [Convert]::FromBase64String($b64)
                $dir = Split-Path -Parent $r.Path
                if ($dir -and -not (Test-Path -LiteralPath $dir)) {
                    New-Item -ItemType Directory -Path $dir -Force | Out-Null
                }
                [System.IO.File]::WriteAllBytes($r.Path, $bytes)
                Send-Text $stream "OK"
            } catch { Send-Text $stream ("ERR " + $_.Exception.Message) }
        }
        "DOWNLOAD" {
            try {
                $bytes = [System.IO.File]::ReadAllBytes($r.Path)
                Send-Text $stream ([Convert]::ToBase64String($bytes))
            } catch { Send-Text $stream ("ERR " + $_.Exception.Message) }
        }
        default { Send-Text $stream ("ERR unknown command: " + $r.Cmd) }
    }
}

# =========================================================
# 5433 执行命令
# =========================================================
function Handle-Exec($cmd, $stream) {
    try {
        $out = & cmd.exe /c $cmd 2>&1 | Out-String
        Send-Text $stream $out
    } catch { Send-Text $stream ("ERR " + $_.Exception.Message) }
}

# =========================================================
# 5438 关机/重启
# =========================================================
function Handle-Power($text, $stream) {
    $cmd = $text.Trim().ToUpper()
    switch ($cmd) {
        "SHUTDOWN" { Send-Text $stream "OK"; & shutdown.exe /s /t 0 }
        "REBOOT"   { Send-Text $stream "OK"; & shutdown.exe /r /t 0 }
        default    { Send-Text $stream ("ERR unknown command: " + $cmd) }
    }
}

# =========================================================
# 5439 自我关闭/重启
# =========================================================
function Handle-Self($text, $stream) {
    $cmd = $text.Trim().ToUpper()
    switch ($cmd) {
        "EXIT"    { Send-Text $stream "OK"; $script:shouldExit = $true }
        "RESTART" { Send-Text $stream "OK"; $script:shouldRestart = $true; $script:shouldExit = $true }
        default   { Send-Text $stream ("ERR unknown command: " + $cmd) }
    }
}

# =========================================================
# 启动 TCP 监听
# =========================================================
foreach ($p in $ports) {
    try {
        $l = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Any, $p)
        $l.Start()
        $listeners[$p]    = $l
        $asyncResults[$p] = $l.BeginAcceptTcpClient($null, $null)
        $startedPorts    += $p
        Write-Host "监听 0.0.0.0:$p" -ForegroundColor Green
    } catch {
        Write-Host "端口 $p 启动失败: $($_.Exception.Message)" -ForegroundColor Red
    }
}

if ($startedPorts.Count -eq 0) {
    Write-Host "没有成功启动任何端口，退出。" -ForegroundColor Red
    [System.Environment]::Exit(1)
}

Write-Host "命名管道 AliveCheck 监听已启动" -ForegroundColor Green

# =========================================================
# 主循环
# =========================================================
while (-not $script:shouldExit) {
    $handles  = @()
    $portList = @()
    foreach ($p in $startedPorts) {
        $handles  += $asyncResults[$p].AsyncWaitHandle
        $portList += $p
    }

    [System.Threading.WaitHandle[]]$wh = $handles
    $idx = [System.Threading.WaitHandle]::WaitAny($wh, 100)

    if ($idx -ge 0 -and $idx -lt $portList.Count) {
        $p = $portList[$idx]
        $client = $listeners[$p].EndAcceptTcpClient($asyncResults[$p])
        try {
            $stream = $client.GetStream()
            $bytes  = Read-AllBytes $stream
            if ($bytes.Length -gt 0) {
                $text = Decode-Bytes $bytes
                switch ($p) {
                    5430 { Show-PopupAsync $text }
                    5431 { Handle-FileOp  $text $stream }
                    5432 { Handle-Base64  $text $stream }
                    5433 { Handle-Exec    $text $stream }
                    5434 { Send-Text $stream "unused" }
                    5435 { Send-Text $stream "unused" }
                    5436 { Send-Text $stream "unused" }
                    5437 { Send-Text $stream "unused" }
                    5438 { Handle-Power   $text $stream }
                    5439 { Handle-Self    $text $stream }
                }
            }
        } catch {} finally {
            $client.Close()
        }

        if (-not $script:shouldExit) {
            $asyncResults[$p] = $listeners[$p].BeginAcceptTcpClient($null, $null)
        }
    }
}

# =========================================================
# 清理 + 退出
# =========================================================
foreach ($p in $startedPorts) {
    try { $listeners[$p].Stop() } catch {}
}

if ($script:shouldRestart) {
    $scriptPath = $MyInvocation.MyCommand.Path
    if ($scriptPath) {
        Start-Process powershell.exe -ArgumentList "-ExecutionPolicy","Bypass","-File","`"$scriptPath`""
    }
}

# 直接退进程，跳过 runspace 的阻塞式 Stop/Close，避免卡住
[System.Environment]::Exit(0)