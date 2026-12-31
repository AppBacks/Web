function Send-PipeMessage {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]
        [string]$PipeName,

        [Parameter(Mandatory=$true)]
        [string[]]$Message,

        [int]$TimeoutMs = 3000
    )

    Add-Type -AssemblyName System.Core -ErrorAction SilentlyContinue
    $encoding = New-Object System.Text.UTF8Encoding -ArgumentList $false

    $pipe   = $null
    $writer = $null
    try {
        # 客户端：只写方向
        $pipe = New-Object System.IO.Pipes.NamedPipeClientStream `
            -ArgumentList ".", $PipeName, ([System.IO.Pipes.PipeDirection]::Out)

        # 带超时连接，服务端未启动时会等待 TimeoutMs 后抛 TimeoutException
        $pipe.Connect($TimeoutMs)

        $writer = New-Object System.IO.StreamWriter -ArgumentList $pipe, $encoding
        foreach ($m in $Message) {
            $writer.WriteLine($m)   # 每条消息占一??
        }
        $writer.Flush()
    }
    finally {
        if ($writer) { $writer.Dispose() }   # 会关闭底??pipe
        if ($pipe)   { $pipe.Dispose() }
    }
}
function Receive-PipeMessage {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]
        [string]$PipeName,

        [switch]$Continuous,

        [scriptblock]$OnMessage,

        # 显式传入即启用超时模式，默认 5 ??
        [int]$TimeoutSeconds = 5
    )

    Add-Type -AssemblyName System.Core -ErrorAction SilentlyContinue
    $encoding = New-Object System.Text.UTF8Encoding -ArgumentList $false

    # 通过 PSBoundParameters 判断是否显式传了 -TimeoutSeconds
    $useTimeout = $PSBoundParameters.ContainsKey('TimeoutSeconds')

    # ================= 超时模式：单次等待，返回 bool =================
    if ($useTimeout) {
        $timeoutMs = [Math]::Max(0, $TimeoutSeconds * 1000)
        $pipe   = $null
        $reader = $null
        try {
            # 使用 Asynchronous 选项，保??BeginWaitForConnection 可用
            $pipe = New-Object System.IO.Pipes.NamedPipeServerStream `
                -ArgumentList $PipeName, ([System.IO.Pipes.PipeDirection]::In), 1, ([System.IO.Pipes.PipeOptions]::Asynchronous)

            $async = $pipe.BeginWaitForConnection($null, $null)
            if (-not $async.AsyncWaitHandle.WaitOne($timeoutMs)) {
                # 超时：finally 中释放管道，返回 false
                return $false
            }
            $pipe.EndWaitForConnection($async)

            # 连接成功：读完本次连接的所有消??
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

    # ================= 原行为：阻塞等待 =================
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
        }
    } while ($Continuous)
}
try {
    Send-PipeMessage -PipeName "AliveCheck" -Message "Check"
}
catch {
    Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"C:\Unlocker\main.ps1`""
    Start-Sleep 10
    Send-PipeMessage -PipeName "AliveCheck" -Message "Check"
}

$ok = Receive-PipeMessage -PipeName "AliveCheckBack" -TimeoutSeconds 5
if ($ok) {
    exit
} else {
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\Unlocker\longer.ps1
}