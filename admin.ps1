# Admin
# tcp-multi-client.ps1
# GUI client for tcp-multi.ps1 server
# Compatible with Windows 7 / PowerShell 2.0
# Save as UTF-8 with BOM

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$script:TargetHost = "127.0.0.1"

# =========================================================
# Network helpers
# =========================================================
function Send-TcpCommand {
    param(
        [int]$Port,
        [string]$Payload,
        [int]$TimeoutMs = 10000,
        [switch]$NoRead
    )
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $client.ReceiveTimeout = $TimeoutMs
        $client.SendTimeout   = $TimeoutMs
        $client.Connect($script:TargetHost, $Port)
        $stream = $client.GetStream()
        $bytes  = [System.Text.Encoding]::UTF8.GetBytes([string]$Payload)
        if ($bytes.Length -gt 0) {
            $stream.Write($bytes, 0, $bytes.Length)
            $stream.Flush()
        }
        if ($NoRead) { return "" }
        $ms  = New-Object System.IO.MemoryStream
        $buf = New-Object byte[] 4096
        while ($true) {
            try {
                $n = $stream.Read($buf, 0, $buf.Length)
                if ($n -le 0) { break }
                $ms.Write($buf, 0, $n)
            } catch { break }
        }
        $respBytes = $ms.ToArray()
        if ($respBytes.Length -eq 0) { return "" }
        $text = [System.Text.Encoding]::UTF8.GetString($respBytes)
        if ($text.IndexOf([char]0xFFFD) -ge 0) {
            try { $text = [System.Text.Encoding]::GetEncoding(936).GetString($respBytes) } catch {}
        }
        return $text
    } catch {
        return "ERR " + $_.Exception.Message
    } finally {
        try { $client.Close() } catch {}
    }
}

function Test-AliveCheck {
    $encoding = New-Object System.Text.UTF8Encoding -ArgumentList $false
    $server = New-Object System.IO.Pipes.NamedPipeServerStream `
        -ArgumentList "AliveCheckBack", ([System.IO.Pipes.PipeDirection]::In), 1, ([System.IO.Pipes.PipeOptions]::Asynchronous)
    $async = $server.BeginWaitForConnection($null, $null)

    $pipe = $null
    try {
        $pipe = New-Object System.IO.Pipes.NamedPipeClientStream `
            -ArgumentList ".", "AliveCheck", ([System.IO.Pipes.PipeDirection]::Out)
        $pipe.Connect(3000)
        $writer = New-Object System.IO.StreamWriter -ArgumentList $pipe, $encoding
        $writer.WriteLine("AliveCheck")
        $writer.Flush()
        $writer.Dispose()
    } catch {
        try { $server.Dispose() } catch {}
        return "错误: 无法连接 AliveCheck 管道 - " + $_.Exception.Message
    } finally {
        if ($pipe) { try { $pipe.Dispose() } catch {} }
    }

    if (-not $async.AsyncWaitHandle.WaitOne(8000)) {
        try { $server.Dispose() } catch {}
        return "超时: 未收到 AliveCheckBack 响应"
    }
    try {
        $server.EndWaitForConnection($async)
        $reader = New-Object System.IO.StreamReader -ArgumentList $server, $encoding
        $line = $reader.ReadLine()
        $reader.Dispose()
        return $line
    } catch {
        return "错误: " + $_.Exception.Message
    } finally {
        try { $server.Dispose() } catch {}
    }
}

function Set-Status($text, $color) {
    $script:lblStatus.Text = $text
    if ($color) { $script:lblStatus.ForeColor = $color }
    [System.Windows.Forms.Application]::DoEvents()
}

# =========================================================
# GUI
# =========================================================
$form = New-Object System.Windows.Forms.Form
$form.Text = "TCP Multi 客户端"
$form.Size = New-Object System.Drawing.Size 780, 630
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "FixedSingle"
$form.MaximizeBox = $false
$form.MinimizeBox = $false
$form.Font = New-Object System.Drawing.Font -ArgumentList "Microsoft YaHei", 9

# ---- Top bar ----
$lblHost = New-Object System.Windows.Forms.Label
$lblHost.Text = "主机:"
$lblHost.Location = New-Object System.Drawing.Point 10, 15
$lblHost.Size = New-Object System.Drawing.Size 45, 20
$form.Controls.Add($lblHost)

$txtHost = New-Object System.Windows.Forms.TextBox
$txtHost.Text = "127.0.0.1"
$txtHost.Location = New-Object System.Drawing.Point 55, 12
$txtHost.Size = New-Object System.Drawing.Size 150, 20
$form.Controls.Add($txtHost)

$btnSetHost = New-Object System.Windows.Forms.Button
$btnSetHost.Text = "应用主机"
$btnSetHost.Location = New-Object System.Drawing.Point 210, 10
$btnSetHost.Size = New-Object System.Drawing.Size 80, 25
$form.Controls.Add($btnSetHost)

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Text = "就绪"
$lblStatus.Location = New-Object System.Drawing.Point 300, 15
$lblStatus.Size = New-Object System.Drawing.Size 460, 20
$lblStatus.ForeColor = [System.Drawing.Color]::DarkGreen
$form.Controls.Add($lblStatus)

# ---- TabControl ----
$tab = New-Object System.Windows.Forms.TabControl
$tab.Location = New-Object System.Drawing.Point 10, 45
$tab.Size = New-Object System.Drawing.Size 755, 540
$form.Controls.Add($tab)

# =========================================================
# Tab 1: 弹窗 (5430)
# =========================================================
$tpPopup = New-Object System.Windows.Forms.TabPage
$tpPopup.Text = "弹窗 (5430)"
$tpPopup.BackColor = [System.Drawing.Color]::White
$tab.Controls.Add($tpPopup)

$lbl = New-Object System.Windows.Forms.Label
$lbl.Text = "弹窗内容:"
$lbl.Location = New-Object System.Drawing.Point 10, 15
$lbl.Size = New-Object System.Drawing.Size 70, 20
$tpPopup.Controls.Add($lbl)

$txtPopup = New-Object System.Windows.Forms.TextBox
$txtPopup.Multiline = $true
$txtPopup.ScrollBars = "Vertical"
$txtPopup.Location = New-Object System.Drawing.Point 10, 40
$txtPopup.Size = New-Object System.Drawing.Size 720, 120
$tpPopup.Controls.Add($txtPopup)

$btnPopup = New-Object System.Windows.Forms.Button
$btnPopup.Text = "发送弹窗"
$btnPopup.Location = New-Object System.Drawing.Point 10, 170
$btnPopup.Size = New-Object System.Drawing.Size 120, 32
$tpPopup.Controls.Add($btnPopup)

# =========================================================
# Tab 2: 文件操作 (5431)
# =========================================================
$tpFile = New-Object System.Windows.Forms.TabPage
$tpFile.Text = "文件 (5431)"
$tpFile.BackColor = [System.Drawing.Color]::White
$tab.Controls.Add($tpFile)

$lbl = New-Object System.Windows.Forms.Label
$lbl.Text = "操作:"
$lbl.Location = New-Object System.Drawing.Point 10, 15
$lbl.Size = New-Object System.Drawing.Size 50, 20
$tpFile.Controls.Add($lbl)

$cmbFileOp = New-Object System.Windows.Forms.ComboBox
$cmbFileOp.DropDownStyle = "DropDownList"
$cmbFileOp.Location = New-Object System.Drawing.Point 60, 12
$cmbFileOp.Size = New-Object System.Drawing.Size 110, 20
$cmbFileOp.Items.Add("WRITE")  | Out-Null
$cmbFileOp.Items.Add("READ")   | Out-Null
$cmbFileOp.Items.Add("DELETE") | Out-Null
$cmbFileOp.Items.Add("LIST")   | Out-Null
$cmbFileOp.SelectedIndex = 0
$tpFile.Controls.Add($cmbFileOp)

$lbl = New-Object System.Windows.Forms.Label
$lbl.Text = "远程路径:"
$lbl.Location = New-Object System.Drawing.Point 180, 15
$lbl.Size = New-Object System.Drawing.Size 70, 20
$tpFile.Controls.Add($lbl)

$txtFilePath = New-Object System.Windows.Forms.TextBox
$txtFilePath.Location = New-Object System.Drawing.Point 250, 12
$txtFilePath.Size = New-Object System.Drawing.Size 480, 20
$tpFile.Controls.Add($txtFilePath)

$lbl = New-Object System.Windows.Forms.Label
$lbl.Text = "内容 (仅 WRITE):"
$lbl.Location = New-Object System.Drawing.Point 10, 45
$lbl.Size = New-Object System.Drawing.Size 110, 20
$tpFile.Controls.Add($lbl)

$txtFileContent = New-Object System.Windows.Forms.TextBox
$txtFileContent.Multiline = $true
$txtFileContent.ScrollBars = "Both"
$txtFileContent.Location = New-Object System.Drawing.Point 10, 70
$txtFileContent.Size = New-Object System.Drawing.Size 720, 130
$tpFile.Controls.Add($txtFileContent)

$btnFileExec = New-Object System.Windows.Forms.Button
$btnFileExec.Text = "执行"
$btnFileExec.Location = New-Object System.Drawing.Point 10, 210
$btnFileExec.Size = New-Object System.Drawing.Size 100, 32
$tpFile.Controls.Add($btnFileExec)

$btnFileLoadLocal = New-Object System.Windows.Forms.Button
$btnFileLoadLocal.Text = "从本地文件加载内容"
$btnFileLoadLocal.Location = New-Object System.Drawing.Point 120, 210
$btnFileLoadLocal.Size = New-Object System.Drawing.Size 170, 32
$tpFile.Controls.Add($btnFileLoadLocal)

$lbl = New-Object System.Windows.Forms.Label
$lbl.Text = "结果:"
$lbl.Location = New-Object System.Drawing.Point 10, 255
$lbl.Size = New-Object System.Drawing.Size 50, 20
$tpFile.Controls.Add($lbl)

$txtFileResult = New-Object System.Windows.Forms.TextBox
$txtFileResult.Multiline = $true
$txtFileResult.ScrollBars = "Both"
$txtFileResult.ReadOnly = $true
$txtFileResult.Location = New-Object System.Drawing.Point 10, 280
$txtFileResult.Size = New-Object System.Drawing.Size 720, 210
$tpFile.Controls.Add($txtFileResult)

# =========================================================
# Tab 3: Base64 (5432)
# =========================================================
$tpB64 = New-Object System.Windows.Forms.TabPage
$tpB64.Text = "Base64 (5432)"
$tpB64.BackColor = [System.Drawing.Color]::White
$tab.Controls.Add($tpB64)

$lbl = New-Object System.Windows.Forms.Label
$lbl.Text = "操作:"
$lbl.Location = New-Object System.Drawing.Point 10, 15
$lbl.Size = New-Object System.Drawing.Size 50, 20
$tpB64.Controls.Add($lbl)

$cmbB64Op = New-Object System.Windows.Forms.ComboBox
$cmbB64Op.DropDownStyle = "DropDownList"
$cmbB64Op.Location = New-Object System.Drawing.Point 60, 12
$cmbB64Op.Size = New-Object System.Drawing.Size 110, 20
$cmbB64Op.Items.Add("UPLOAD")   | Out-Null
$cmbB64Op.Items.Add("DOWNLOAD") | Out-Null
$cmbB64Op.SelectedIndex = 0
$tpB64.Controls.Add($cmbB64Op)

$lbl = New-Object System.Windows.Forms.Label
$lbl.Text = "远程路径:"
$lbl.Location = New-Object System.Drawing.Point 180, 15
$lbl.Size = New-Object System.Drawing.Size 70, 20
$tpB64.Controls.Add($lbl)

$txtB64Remote = New-Object System.Windows.Forms.TextBox
$txtB64Remote.Location = New-Object System.Drawing.Point 250, 12
$txtB64Remote.Size = New-Object System.Drawing.Size 480, 20
$tpB64.Controls.Add($txtB64Remote)

$lbl = New-Object System.Windows.Forms.Label
$lbl.Text = "本地路径:"
$lbl.Location = New-Object System.Drawing.Point 10, 45
$lbl.Size = New-Object System.Drawing.Size 70, 20
$tpB64.Controls.Add($lbl)

$txtB64Local = New-Object System.Windows.Forms.TextBox
$txtB64Local.Location = New-Object System.Drawing.Point 85, 42
$txtB64Local.Size = New-Object System.Drawing.Size 615, 20
$tpB64.Controls.Add($txtB64Local)

$btnB64Browse = New-Object System.Windows.Forms.Button
$btnB64Browse.Text = "..."
$btnB64Browse.Location = New-Object System.Drawing.Point 705, 42
$btnB64Browse.Size = New-Object System.Drawing.Size 30, 20
$tpB64.Controls.Add($btnB64Browse)

$btnB64Exec = New-Object System.Windows.Forms.Button
$btnB64Exec.Text = "执行"
$btnB64Exec.Location = New-Object System.Drawing.Point 10, 75
$btnB64Exec.Size = New-Object System.Drawing.Size 100, 32
$tpB64.Controls.Add($btnB64Exec)

$lbl = New-Object System.Windows.Forms.Label
$lbl.Text = "结果:"
$lbl.Location = New-Object System.Drawing.Point 10, 115
$lbl.Size = New-Object System.Drawing.Size 50, 20
$tpB64.Controls.Add($lbl)

$txtB64Result = New-Object System.Windows.Forms.TextBox
$txtB64Result.Multiline = $true
$txtB64Result.ScrollBars = "Both"
$txtB64Result.Location = New-Object System.Drawing.Point 10, 140
$txtB64Result.Size = New-Object System.Drawing.Size 720, 340
$tpB64.Controls.Add($txtB64Result)

# =========================================================
# Tab 4: 执行命令 (5433)
# =========================================================
$tpExec = New-Object System.Windows.Forms.TabPage
$tpExec.Text = "执行命令 (5433)"
$tpExec.BackColor = [System.Drawing.Color]::White
$tab.Controls.Add($tpExec)

$lbl = New-Object System.Windows.Forms.Label
$lbl.Text = "命令:"
$lbl.Location = New-Object System.Drawing.Point 10, 15
$lbl.Size = New-Object System.Drawing.Size 50, 20
$tpExec.Controls.Add($lbl)

$txtCmd = New-Object System.Windows.Forms.TextBox
$txtCmd.Location = New-Object System.Drawing.Point 60, 12
$txtCmd.Size = New-Object System.Drawing.Size 670, 20
$tpExec.Controls.Add($txtCmd)

$btnCmdExec = New-Object System.Windows.Forms.Button
$btnCmdExec.Text = "执行"
$btnCmdExec.Location = New-Object System.Drawing.Point 10, 40
$btnCmdExec.Size = New-Object System.Drawing.Size 100, 32
$tpExec.Controls.Add($btnCmdExec)

$btnCmdClear = New-Object System.Windows.Forms.Button
$btnCmdClear.Text = "清空"
$btnCmdClear.Location = New-Object System.Drawing.Point 120, 40
$btnCmdClear.Size = New-Object System.Drawing.Size 100, 32
$tpExec.Controls.Add($btnCmdClear)

$lbl = New-Object System.Windows.Forms.Label
$lbl.Text = "输出:"
$lbl.Location = New-Object System.Drawing.Point 10, 80
$lbl.Size = New-Object System.Drawing.Size 50, 20
$tpExec.Controls.Add($lbl)

$txtCmdOut = New-Object System.Windows.Forms.TextBox
$txtCmdOut.Multiline = $true
$txtCmdOut.ScrollBars = "Both"
$txtCmdOut.ReadOnly = $true
$txtCmdOut.Location = New-Object System.Drawing.Point 10, 105
$txtCmdOut.Size = New-Object System.Drawing.Size 720, 370
$tpExec.Controls.Add($txtCmdOut)

# =========================================================
# Tab 5: 电源 / 自身 (5438/5439)
# =========================================================
$tpPower = New-Object System.Windows.Forms.TabPage
$tpPower.Text = "电源 / 自身"
$tpPower.BackColor = [System.Drawing.Color]::White
$tab.Controls.Add($tpPower)

$lbl = New-Object System.Windows.Forms.Label
$lbl.Text = "电源操作 (5438):"
$lbl.Location = New-Object System.Drawing.Point 10, 15
$lbl.Size = New-Object System.Drawing.Size 130, 20
$tpPower.Controls.Add($lbl)

$btnShutdown = New-Object System.Windows.Forms.Button
$btnShutdown.Text = "关机"
$btnShutdown.Location = New-Object System.Drawing.Point 10, 40
$btnShutdown.Size = New-Object System.Drawing.Size 120, 40
$tpPower.Controls.Add($btnShutdown)

$btnReboot = New-Object System.Windows.Forms.Button
$btnReboot.Text = "重启"
$btnReboot.Location = New-Object System.Drawing.Point 140, 40
$btnReboot.Size = New-Object System.Drawing.Size 120, 40
$tpPower.Controls.Add($btnReboot)

$lbl = New-Object System.Windows.Forms.Label
$lbl.Text = "自身操作 (5439):"
$lbl.Location = New-Object System.Drawing.Point 10, 100
$lbl.Size = New-Object System.Drawing.Size 130, 20
$tpPower.Controls.Add($lbl)

$btnSelfExit = New-Object System.Windows.Forms.Button
$btnSelfExit.Text = "退出服务端"
$btnSelfExit.Location = New-Object System.Drawing.Point 10, 125
$btnSelfExit.Size = New-Object System.Drawing.Size 120, 40
$tpPower.Controls.Add($btnSelfExit)

$btnSelfRestart = New-Object System.Windows.Forms.Button
$btnSelfRestart.Text = "重启服务端"
$btnSelfRestart.Location = New-Object System.Drawing.Point 140, 125
$btnSelfRestart.Size = New-Object System.Drawing.Size 120, 40
$tpPower.Controls.Add($btnSelfRestart)

$lbl = New-Object System.Windows.Forms.Label
$lbl.Text = "结果:"
$lbl.Location = New-Object System.Drawing.Point 10, 185
$lbl.Size = New-Object System.Drawing.Size 50, 20
$tpPower.Controls.Add($lbl)

$txtPowerResult = New-Object System.Windows.Forms.TextBox
$txtPowerResult.Multiline = $true
$txtPowerResult.ScrollBars = "Vertical"
$txtPowerResult.ReadOnly = $true
$txtPowerResult.Location = New-Object System.Drawing.Point 10, 210
$txtPowerResult.Size = New-Object System.Drawing.Size 720, 265
$tpPower.Controls.Add($txtPowerResult)

# =========================================================
# Tab 6: 健康检查 (命名管道)
# =========================================================
$tpHB = New-Object System.Windows.Forms.TabPage
$tpHB.Text = "健康检查 (管道)"
$tpHB.BackColor = [System.Drawing.Color]::White
$tab.Controls.Add($tpHB)

$lbl = New-Object System.Windows.Forms.Label
$lbl.Text = "测试命名管道 AliveCheck -> AliveCheckBack。服务端应在约 2 秒后回复。"
$lbl.Location = New-Object System.Drawing.Point 10, 15
$lbl.Size = New-Object System.Drawing.Size 600, 20
$tpHB.Controls.Add($lbl)

$btnHB = New-Object System.Windows.Forms.Button
$btnHB.Text = "测试"
$btnHB.Location = New-Object System.Drawing.Point 10, 45
$btnHB.Size = New-Object System.Drawing.Size 120, 40
$tpHB.Controls.Add($btnHB)

$txtHBResult = New-Object System.Windows.Forms.TextBox
$txtHBResult.Multiline = $true
$txtHBResult.ScrollBars = "Both"
$txtHBResult.ReadOnly = $true
$txtHBResult.Location = New-Object System.Drawing.Point 10, 100
$txtHBResult.Size = New-Object System.Drawing.Size 720, 375
$tpHB.Controls.Add($txtHBResult)

# =========================================================
# Event handlers
# =========================================================

$btnSetHost.Add_Click({
    $h = $txtHost.Text.Trim()
    if ($h -eq "") { return }
    $script:TargetHost = $h
    Set-Status ("主机: " + $script:TargetHost) ([System.Drawing.Color]::DarkBlue)
})

$btnPopup.Add_Click({
    $msg = $txtPopup.Text
    if ($msg -eq "") { return }
    Set-Status "发送弹窗..." ([System.Drawing.Color]::DarkOrange)
    Send-TcpCommand -Port 5430 -Payload $msg -NoRead | Out-Null
    Set-Status "弹窗已发送" ([System.Drawing.Color]::DarkGreen)
})

$btnFileExec.Add_Click({
    $op   = $cmbFileOp.SelectedItem.ToString()
    $path = $txtFilePath.Text.Trim()
    if ($path -eq "") { return }

    Set-Status ("执行 " + $op + " ...") ([System.Drawing.Color]::DarkOrange)

    $payload = ""
    switch ($op) {
        "WRITE"  { $payload = "WRITE " + $path + "`n" + $txtFileContent.Text }
        "READ"   { $payload = "READ "  + $path }
        "DELETE" { $payload = "DELETE " + $path }
        "LIST"   { $payload = "LIST "  + $path }
    }
    $r = Send-TcpCommand -Port 5431 -Payload $payload -TimeoutMs 30000
    $txtFileResult.Text = $r
    Set-Status "完成" ([System.Drawing.Color]::DarkGreen)
})

$btnFileLoadLocal.Add_Click({
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    if ($dlg.ShowDialog() -eq "OK") {
        try {
            $txtFileContent.Text = [System.IO.File]::ReadAllText($dlg.FileName, [System.Text.Encoding]::UTF8)
        } catch {
            [System.Windows.Forms.MessageBox]::Show("读取失败: " + $_.Exception.Message) | Out-Null
        }
    }
})

$btnB64Browse.Add_Click({
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    if ($dlg.ShowDialog() -eq "OK") {
        $txtB64Local.Text = $dlg.FileName
    }
})

$btnB64Exec.Add_Click({
    $op     = $cmbB64Op.SelectedItem.ToString()
    $remote = $txtB64Remote.Text.Trim()
    $local  = $txtB64Local.Text.Trim()
    if ($remote -eq "") { return }

    if ($op -eq "UPLOAD") {
        if ($local -eq "" -or -not (Test-Path -LiteralPath $local)) {
            [System.Windows.Forms.MessageBox]::Show("本地文件不存在") | Out-Null
            return
        }
        Set-Status "上传中..." ([System.Drawing.Color]::DarkOrange)
        try {
            $bytes = [System.IO.File]::ReadAllBytes($local)
            $b64   = [Convert]::ToBase64String($bytes)
            $payload = "UPLOAD " + $remote + "`n" + $b64
            $r = Send-TcpCommand -Port 5432 -Payload $payload -TimeoutMs 60000
            $txtB64Result.Text = $r
        } catch {
            $txtB64Result.Text = "ERR " + $_.Exception.Message
        }
    } else {
        Set-Status "下载中..." ([System.Drawing.Color]::DarkOrange)
        $r = Send-TcpCommand -Port 5432 -Payload ("DOWNLOAD " + $remote) -TimeoutMs 60000
        if ($r -like "ERR *") {
            $txtB64Result.Text = $r
        } else {
            $b64 = ($r -replace "\s", "")
            try {
                $bytes = [Convert]::FromBase64String($b64)
                if ($local -ne "") {
                    [System.IO.File]::WriteAllBytes($local, $bytes)
                    $txtB64Result.Text = "已保存到: " + $local + " (" + $bytes.Length + " 字节)"
                } else {
                    $txtB64Result.Text = "未指定本地路径。Base64:`r`n" + $b64
                }
            } catch {
                $txtB64Result.Text = "解码失败: " + $_.Exception.Message
            }
        }
    }
    Set-Status "完成" ([System.Drawing.Color]::DarkGreen)
})

$btnCmdExec.Add_Click({
    $cmd = $txtCmd.Text.Trim()
    if ($cmd -eq "") { return }
    Set-Status "执行中..." ([System.Drawing.Color]::DarkOrange)
    $r = Send-TcpCommand -Port 5433 -Payload $cmd -TimeoutMs 300000
    $txtCmdOut.Text = $r
    Set-Status "完成" ([System.Drawing.Color]::DarkGreen)
})

$btnCmdClear.Add_Click({
    $txtCmdOut.Text = ""
})

$btnShutdown.Add_Click({
    $ans = [System.Windows.Forms.MessageBox]::Show("确定要关机？", "确认", "YesNo", "Warning")
    if ($ans -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    $r = Send-TcpCommand -Port 5438 -Payload "SHUTDOWN" -TimeoutMs 5000
    $txtPowerResult.Text = $r
})

$btnReboot.Add_Click({
    $ans = [System.Windows.Forms.MessageBox]::Show("确定要重启？", "确认", "YesNo", "Warning")
    if ($ans -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    $r = Send-TcpCommand -Port 5438 -Payload "REBOOT" -TimeoutMs 5000
    $txtPowerResult.Text = $r
})

$btnSelfExit.Add_Click({
    $ans = [System.Windows.Forms.MessageBox]::Show("确定要关闭服务端？", "确认", "YesNo", "Warning")
    if ($ans -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    $r = Send-TcpCommand -Port 5439 -Payload "EXIT" -TimeoutMs 5000
    $txtPowerResult.Text = $r
})

$btnSelfRestart.Add_Click({
    $ans = [System.Windows.Forms.MessageBox]::Show("确定要重启服务端？", "确认", "YesNo", "Warning")
    if ($ans -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    $r = Send-TcpCommand -Port 5439 -Payload "RESTART" -TimeoutMs 5000
    $txtPowerResult.Text = $r
})

$btnHB.Add_Click({
    Set-Status "健康检查中 (约 2 秒)..." ([System.Drawing.Color]::DarkOrange)
    $r = Test-AliveCheck
    $txtHBResult.Text = $r
    Set-Status "健康检查完成" ([System.Drawing.Color]::DarkGreen)
})

# =========================================================
# Run
# =========================================================
[System.Windows.Forms.Application]::Run($form)