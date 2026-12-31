# ============================================================
# 兼容 PowerShell 2.0 / Windows 7
# 通过 GitHub Contents API 读取 AppBacks/FarCommands 仓库
#   1) 显示 Unlocker/readme.md 内容
#   2) 读取 Unlocker/cmd.ver 版本号
#   3) 若版本号比本地记录的新，则读取 Unlocker/cmd.txt 并执行
#
# 所有本地数据存放到: C:\Unlocker\Data\GIT-cmd\
# ============================================================

# ---------- 1. 启用 TLS 1.2（GitHub API 要求） ----------
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
} catch {
    # .NET 2.0/3.5 没有 Tls12 枚举，使用数值 3072
    [Net.ServicePointManager]::SecurityProtocol = 3072
}

# ---------- 2. 硬编码配置 ----------
$token  = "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"
$owner  = "AppBacks"
$repo   = "FarCommands"
$subDir = "Unlocker"   # 根据 URL 判断，Unlocker 可能是分支名或目录名

# ---------- 2.1 本地数据目录配置 ----------
$dataDir     = "C:\Unlocker\Data\GIT-cmd"
$versionFile = Join-Path $dataDir "last.ver"

# 确保目录存在（PS 2.0 支持 -Force）
if (-not (Test-Path $dataDir)) {
    try {
        New-Item -ItemType Directory -Path $dataDir -Force | Out-Null
    } catch {
        #Write-Error "无法创建数据目录 $dataDir : $($_.Exception.Message)"
        exit 1
    }
}

# ---------- 3. 通用读取函数（GET Contents API + 解码 Base64） ----------
function Get-UnlockerFile {
    param(
        [Parameter(Mandatory=$true)]
        [string]$FileName
    )

    # 两种情况都尝试：
    #   1) Unlocker 是目录:  contents/Unlocker/<file>
    #   2) Unlocker 是分支:  contents/<file>?ref=Unlocker
    $candidateUrls = @(
        "https://api.github.com/repos/$owner/$repo/contents/$subDir/$FileName",
        "https://api.github.com/repos/$owner/$repo/contents/$FileName?ref=$subDir"
    )

    $client = New-Object System.Net.WebClient
    $client.Headers.Add("Authorization", "Bearer $token")
    $client.Headers.Add("Accept", "application/vnd.github.v3+json")
    $client.Headers.Add("User-Agent", "PowerShell-2.0-Compat-Script")

    $json = $null
    foreach ($url in $candidateUrls) {
        try {
            #Write-Verbose "尝试: $url"
            $json = $client.DownloadString($url)
            if ($json) { break }
        } catch {
            #Write-Verbose "失败: $url -> $($_.Exception.Message)"
        }
    }

    if (-not $json) { return $null }

    # PS 2.0 没有 ConvertFrom-Json，使用 JavaScriptSerializer
    try {
        Add-Type -AssemblyName System.Web.Extensions -ErrorAction Stop
    } catch {
        [System.Reflection.Assembly]::LoadWithPartialName("System.Web.Extensions") | Out-Null
    }

    $serializer = New-Object System.Web.Script.Serialization.JavaScriptSerializer
    try {
        $data = $serializer.DeserializeObject($json)
    } catch {
        #Write-Warning "JSON 解析失败: $($_.Exception.Message)"
        return $null
    }

    if (-not $data.ContainsKey("content")) {
        #Write-Warning "响应中缺少 content 字段"
        return $null
    }

    $base64 = $data["content"] -replace "`n", "" -replace "`r", ""
    try {
        $bytes = [Convert]::FromBase64String($base64)
        return [System.Text.Encoding]::UTF8.GetString($bytes)
    } catch {
        #Write-Warning "Base64 解码失败: $($_.Exception.Message)"
        return $null
    }
}

# ---------- 4. 显示 readme.md ----------
#Write-Output "===== 读取 readme.md ====="
$readme = Get-UnlockerFile -FileName "readme.md"
if ($readme) {
    #Write-Output $readme
} else {
    #Write-Warning "无法读取 readme.md"
}

# ---------- 5. 版本号检查 ----------
#Write-Output ""
#Write-Output "===== 检查 cmd.ver 版本 ====="

$remoteVer = Get-UnlockerFile -FileName "cmd.ver"
if (-not $remoteVer) {
    #Write-Warning "无法读取 cmd.ver，跳过命令执行"
} else {

    $remoteVer = $remoteVer.Trim()

    $localVer = ""
    if (Test-Path $versionFile) {
        try {
            # PS 2.0 不支持 Get-Content -Raw，改用 .NET
            $localVer = [System.IO.File]::ReadAllText($versionFile).Trim()
        } catch {
            #Write-Warning "读取本地版本文件失败: $($_.Exception.Message)"
        }
    }

    #Write-Output "远端版本: $remoteVer"
    if ($localVer) {
        #Write-Output "本地版本: $localVer"
    } else {
        #Write-Output "本地版本: (尚未执行过)"
    }

    if ($remoteVer -eq $localVer) {
        #Write-Output "版本未更新，跳过命令执行。"
    } else {

        # ---------- 6. 读取并执行 cmd.txt ----------
        #Write-Output "检测到版本更新，开始读取 cmd.txt ..."

        $cmdContent = Get-UnlockerFile -FileName "cmd.txt"
        if (-not $cmdContent) {
            #Write-Warning "无法读取 cmd.txt"
        } else {

            # 逐行执行，跳过空行与注释
            $lines = $cmdContent -split "`r?`n"
            $hadError = $false

            foreach ($line in $lines) {
                $line = $line.Trim()
                if ($line -eq "") { continue }
                if ($line.StartsWith("#"))  { continue }
                if ($line.StartsWith("//")) { continue }

                #Write-Output ">>> $line"
                try {
                    Invoke-Expression $line
                } catch {
                    #Write-Warning "命令执行失败: $($_.Exception.Message)"
                    $hadError = $true
                }
            }

            # ---------- 7. 保存版本号 ----------
            # 只有全部命令成功才保存，避免失败后无法重试
            if (-not $hadError) {
                try {
                    # 使用 UTF-8 无 BOM 写入，避免下次读取时带 BOM
                    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
                    [System.IO.File]::WriteAllText($versionFile, $remoteVer, $utf8NoBom)
                    #Write-Output "已保存新版本号到: $versionFile"
                } catch {
                    #Write-Warning "保存版本号失败: $($_.Exception.Message)"
                }
            } else {
                #Write-Warning "部分命令执行失败，未保存版本号，下次运行会重新尝试。"
            }
        }
    }
}