# FieldIT - Mini-Servidor e Ponte de Automação Local
$port = 8080
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://localhost:$port/")
$listener.Start()

Clear-Host
Write-Host "=====================================================" -ForegroundColor Green
Write-Host " FieldIT Portable Suite - Servidor Local Ativo      " -ForegroundColor Yellow
Write-Host " Ambiente 100% Offline | Pronto para Uso via Pen Drive" -ForegroundColor Cyan
Write-Host "=====================================================" -ForegroundColor Green

Start-Process "http://localhost:$port"

while ($listener.IsListening) {
    $context = $listener.GetContext()
    $request = $context.Request
    $response = $context.Response

    $url = $request.Url.LocalPath

    if ($url -eq "/api/varrer") {
        # 1. Leitura exata do disco C: isolado (Para o Laudo de Anomalias)
        $driveC = New-Object System.IO.DriveInfo("C")
        $totalBytesC = $driveC.TotalSize
        $livreBytesC = $driveC.AvailableFreeSpace

        $totalGB_C = [math]::Round($totalBytesC / 1024 / 1024 / 1024, 1)
        $livreRealGB_C = [math]::Round($livreBytesC / 1024 / 1024 / 1024, 1)
        $porcentagemLivre_C = [math]::Round(($livreBytesC / $totalBytesC) * 100, 1)

        # 1.1 Coleta universal de TODOS os discos conectados (Sem rótulos fixos, 100% segura para qualquer PC/pendrive)
        $logicalDisks = Get-CimInstance Win32_LogicalDisk -Filter "DriveType = 3"
        $listaDiscosJson = @()

        foreach ($d in $logicalDisks) {
            $dTotal = [math]::Round($d.Size / 1024 / 1024 / 1024, 1)
            $dLivre = [math]::Round($d.FreeSpace / 1024 / 1024 / 1024, 1)
            $dPorc = [math]::Round(($d.FreeSpace / $d.Size) * 100, 1)
            $dLetra = $d.DeviceID

            $listaDiscosJson += "{`"letra`": `"$dLetra`", `"totalGB`": $dTotal, `"livreGB`": $dLivre, `"porcentagem`": $dPorc}"
        }
        $discosJsonArray = "[" + ($listaDiscosJson -join ",") + "]"

        # 2. Coleta de Sistema Operacional, Processador, Placa-Mãe e GPU
        $os = Get-CimInstance Win32_OperatingSystem
        $sistemaOperacional = $os.Caption.Trim()

        $ramBytes = (Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory
        $ramTotalGB = [math]::Round($ramBytes / 1GB)

        $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
        $nomeCpu = $cpu.Name.Trim()

        $baseBoard = Get-CimInstance Win32_BaseBoard | Select-Object -First 1
        $nomePlacaMae = "$($baseBoard.Manufacturer) $($baseBoard.Product)".Trim()

        $gpu = Get-CimInstance Win32_VideoController | Select-Object -First 1
        $nomeGpu = $gpu.Name.Trim()

        # 3. Cálculo seguro dos arquivos temporários usando .NET Direto
            $tamanhoTempBytes = 0
            foreach ($pastaTemp in @($env:TEMP, "$env:SystemRoot\Temp")) {
                if ($pastaTemp -and [System.IO.Directory]::Exists($pastaTemp)) {
                    try {
                        $dirInfo = New-Object System.IO.DirectoryInfo($pastaTemp)
                        foreach ($file in $dirInfo.GetFiles("*", [System.IO.SearchOption]::AllDirectories)) {
                            $tamanhoTempBytes += $file.Length
                        }
                    } catch {}
                }
            }
            $tamanhoTempGB = [math]::Round($tamanhoTempBytes / 1GB, 2)

        # 4. Eventos Críticos do Event Viewer (ID 41) - Com filtro de 3 dias
        $dataLimite = (Get-Date).AddDays(-3)
        $eventosCriticos = Get-WinEvent -FilterHashtable @{LogName = 'System'; Id = 41; StartTime = $dataLimite } -ErrorAction SilentlyContinue | Select-Object TimeCreated -First 3
        $listaEventosJson = @()
        if ($eventosCriticos) {
            foreach ($ev in $eventosCriticos) {
                $dataStr = $ev.TimeCreated.ToString("dd/MM/yyyy HH:mm:ss")
                $listaEventosJson += "`"$dataStr`""
            }
        }
        $eventosJsonArray = "[" + ($listaEventosJson -join ",") + "]"

        # Retorna o JSON unificado
        $json = "{`"so`": `"$sistemaOperacional`", `"ram`": $ramTotalGB, `"cpu`": `"$nomeCpu`", `"placaMae`": `"$nomePlacaMae`", `"gpu`": `"$nomeGpu`", `"livreGB`": $livreRealGB_C, `"totalGB`": $totalGB_C, `"porcentagemLivre`": $porcentagemLivre_C, `"discos`": $discosJsonArray, `"tempGB`": $tamanhoTempGB, `"eventos41`": $eventosJsonArray}"
            
        $buffer = [System.Text.Encoding]::UTF8.GetBytes($json)
        $response.ContentType = "application/json"
        $response.ContentLength64 = $buffer.Length
        $response.OutputStream.Write($buffer, 0, $buffer.Length)
    }
    elseif ($url -eq "/api/remediar") {
        $acao = $request.QueryString["acao"]
        
        if ($acao -eq "temp") {
            Remove-Item -Path "$env:TEMP\*" -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -Path "C:\Windows\Temp\*" -Recurse -Force -ErrorAction SilentlyContinue
        }
        elseif ($acao -eq "net") {
            ipconfig /flushdns | Out-Null
            Restart-NetAdapter -Name "*" -Confirm:$false -ErrorAction SilentlyContinue
        }
        elseif ($acao -eq "defender") {
            Start-MpScan -ScanType QuickScan -ErrorAction SilentlyContinue
        }
        elseif ($acao -eq "sfc") {
            SFC /scannow | Out-Null
        }
        elseif ($acao -eq "dism") {
            DISM /Online /Cleanup-Image /RestoreHealth | Out-Null
        }

        $buffer = [System.Text.Encoding]::UTF8.GetBytes("SUCESSO")
        $response.ContentLength64 = $buffer.Length
        $response.OutputStream.Write($buffer, 0, $buffer.Length)
    }
    elseif ($url -eq "/api/desligar") {
        # Responde para o navegador antes de morrer
        $buffer = [System.Text.Encoding]::UTF8.GetBytes("BYE")
        $response.ContentLength64 = $buffer.Length
        $response.OutputStream.Write($buffer, 0, $buffer.Length)
        $response.Close()
        
        # Encerra o listener e o script atual
        $listener.Stop()
        Stop-Process -Id $PID -Force
    }
    else {
        $path = Join-Path $PSScriptRoot "index.html"
        if (Test-Path $path) {
            $buffer = [System.IO.File]::ReadAllBytes($path)
            $response.ContentLength64 = $buffer.Length
            $response.OutputStream.Write($buffer, 0, $buffer.Length)
        }
    }
    
    # Fecha a conexão HTTP para as outras rotas normais
    if ($url -ne "/api/desligar") {
        $response.Close()
    }
}