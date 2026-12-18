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
                }
                catch {}
            }
        }
        $tamanhoTempGB = [math]::Round($tamanhoTempBytes / 1GB, 2)

        # 4. Eventos Críticos do Event Viewer (ID 41) - Com filtro de 3 dias
        $dataLimite = (Get-Date).AddDays(-3)
        # O evento 41 é registrado na religada; o "último sinal de vida" é uma
        # estimativa do desligamento, vinda do evento 6008 (que traz a hora do
        # desligamento inesperado) ou, na falta dele, do último evento do log
        # System registrado antes da queda.
        $eventosCriticos = Get-WinEvent -FilterHashtable @{LogName='System'; Id=41; StartTime=$dataLimite} -MaxEvents 3 -ErrorAction SilentlyContinue
        $eventos6008 = Get-WinEvent -FilterHashtable @{LogName='System'; Id=6008; StartTime=$dataLimite} -ErrorAction SilentlyContinue
        $listaEventosJson = @()
        $listaDetalhesJson = @()
        if ($eventosCriticos) {
            foreach ($ev in $eventosCriticos) {
                $dataStr = $ev.TimeCreated.ToString("dd/MM/yyyy HH:mm")
                $listaEventosJson += "`"$dataStr`""

                # Código de tela azul (BugcheckCode é a 1ª propriedade do ID 41)
                $bugcheckJson = "null"
                try {
                    if ($ev.Properties -and $ev.Properties.Count -gt 0 -and $ev.Properties[0].Value) {
                        $bugcheckJson = "`"0x{0:X}`"" -f [int64]$ev.Properties[0].Value
                    }
                } catch { }

                # Último sinal de vida: 1ª tentativa é o 6008 mais próximo no tempo
                $ultimoSinal = $null
                if ($eventos6008) {
                    $ev6008 = $eventos6008 | Sort-Object { [math]::Abs(($_.TimeCreated - $ev.TimeCreated).TotalMinutes) } | Select-Object -First 1
                    if ($ev6008 -and [math]::Abs(($ev6008.TimeCreated - $ev.TimeCreated).TotalMinutes) -le 120) {
                        try {
                            $props = @($ev6008.Properties | ForEach-Object { "$($_.Value)" -replace '[^0-9/: ]', '' })
                            $candidatos = @()
                            if ($props.Count -ge 2) { $candidatos += "$($props[1]) $($props[0])"; $candidatos += "$($props[0]) $($props[1])" }
                            if ($ev6008.Message -match '([0-9]{2}:[0-9]{2})[^0-9]*([0-9]{2}/[0-9]{2}/[0-9]{4})') {
                                $candidatos += "$($Matches[2]) $($Matches[1])"
                            }
                            foreach ($cand in $candidatos) {
                                $dt = [datetime]::MinValue
                                if ([datetime]::TryParse($cand, [ref]$dt) -and $dt -lt $ev.TimeCreated.AddMinutes(5) -and $dt -gt $ev.TimeCreated.AddDays(-90)) {
                                    $ultimoSinal = $dt
                                    break
                                }
                            }
                        } catch { }
                    }
                }

                # Fallback: último evento do log System de pelo menos 2 minutos
                # antes do 41 (evita pegar eventos da própria inicialização)
                if (-not $ultimoSinal) {
                    try {
                        $ultimoEv = Get-WinEvent -FilterHashtable @{LogName='System'; EndTime=$ev.TimeCreated.AddMinutes(-2)} -MaxEvents 1 -ErrorAction SilentlyContinue
                        if ($ultimoEv) { $ultimoSinal = $ultimoEv.TimeCreated }
                    } catch { }
                }

                $ultimoJson = "null"
                if ($ultimoSinal) { $ultimoJson = "`"$($ultimoSinal.ToString('dd/MM/yyyy HH:mm'))`"" }
                $listaDetalhesJson += "{`"religadoEm`": `"$dataStr`", `"ultimoSinalVida`": $ultimoJson, `"bugcheckCode`": $bugcheckJson}"
            }
        }
        $eventosJsonArray = "[" + ($listaEventosJson -join ",") + "]"
        $detalhesJsonArray = "[" + ($listaDetalhesJson -join ",") + "]"

        # 5. VARREDURA E DIAGNÓSTICO DE REDE
        $anomaliasRede = @()
        $listaAdaptaresJson = @()
        $adapters = Get-NetAdapter -ErrorAction SilentlyContinue

        foreach ($adapter in $adapters) {
            $nome = $adapter.Name
            $status = $adapter.Status
            $velocidade = if ($adapter.LinkSpeed) { $adapter.LinkSpeed } else { "N/A" }
    
            $ipObj = Get-NetIPAddress -InterfaceAlias $nome -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1
            $ip = if ($ipObj) { $ipObj.IPAddress } else { "Sem IP" }
    
            if ($ip -like "169.254.*") {
                $anomaliasRede += "`"IP Inválido (APIPA: $ip) no adaptador $nome (Falha DHCP)`""
            }
    
            if ($status -eq "Up" -and $velocidade -eq "10 Mbps") {
                $anomaliasRede += "`"Velocidade do cabo limitada a 10 Mbps em $nome (Cabo/Porta danificada)`""
            }
    
            $listaAdaptaresJson += "{`"nome`": `"$nome`", `"status`": `"$status`", `"ip`": `"$ip`", `"velocidade`": `"$velocidade`"}"
        }
        $adaptersJsonArray = "[" + ($listaAdaptaresJson -join ",") + "]"

        # Identificar Adaptador Cabeado Principal Ativo
        $caboAtivo = $adapters | Where-Object { $_.Status -eq 'Up' -and ($_.InterfaceDescription -match 'Ethernet|USB|Realtek|Gigabit|Asix|LAN') } | Select-Object -First 1

        $caboStatus = "Desconectado"
        if ($caboAtivo) {
            $caboStatus = "$($caboAtivo.Name) - $($caboAtivo.LinkSpeed)"
        }

        # 5.1 Teste Wi-Fi (Se existir)
        $ssid = "N/A"
        $sinalWifi = "N/A"
        $wlanOutput = netsh wlan show interfaces | Out-String
        if ($wlanOutput -match 'SSID\s*:\s*([^\r\n]+)') {
            $ssid = $matches[1].Trim()
        }
        if ($wlanOutput -match '(?:Sinal|Signal)\s*:\s*(\d+)%') {
            $sinalWifi = $matches[1].Trim()
            if ([int]$sinalWifi -lt 45 -and $ssid -ne "N/A") {
                $anomaliasRede += "`"Sinal Wi-Fi fraco ($sinalWifi%) na rede '$ssid'`""
            }
        }

        # 5.2 Teste de Conectividade e Latência
        $gateway = (Get-NetRoute -DestinationPrefix "0.0.0.0/0" -ErrorAction SilentlyContinue | Select-Object -First 1).NextHop
        $latenciaMs = -1

        if ($gateway) {
            $pingGw = Test-Connection -ComputerName $gateway -Count 1 -Quiet -ErrorAction SilentlyContinue
            if (-not $pingGw) {
                $anomaliasRede += "`"Sem comunicação com o Roteador/Gateway ($gateway)`""
            }
        }
        else {
            $anomaliasRede += "`"Nenhum Gateway Padrão configurado`""
        }

        $pingExt = Test-Connection -ComputerName "8.8.8.8" -Count 2 -ErrorAction SilentlyContinue
        if ($pingExt) {
            $latenciaMs = [math]::Round(($pingExt | Measure-Object -Property ResponseTime -Average).Average)
            if ($latenciaMs -gt 150) {
                $anomaliasRede += "`"Latência de rede muito alta ($latenciaMs ms)`""
            }
        }
        else {
            $anomaliasRede += "`"Sem acesso à Internet (Ping 8.8.8.8 falhou)`""
        }

        # 5.3 Teste DNS
        try {
            [System.Net.Dns]::GetHostAddresses("google.com") | Out-Null
        }
        catch {
            $anomaliasRede += "`"Falha de Resolução de Nomes (DNS não responde)`""
        }
        $anomaliasRedeJson = "[" + ($anomaliasRede -join ",") + "]"

        # Retorna o JSON unificado
        $json = "{`"so`": `"$sistemaOperacional`", `"ram`": $ramTotalGB, `"cpu`": `"$nomeCpu`", `"placaMae`": `"$nomePlacaMae`", `"gpu`": `"$nomeGpu`", `"livreGB`": $livreRealGB_C, `"totalGB`": $totalGB_C, `"porcentagemLivre`": $porcentagemLivre_C, `"discos`": $discosJsonArray, `"tempGB`": $tamanhoTempGB, `"eventos41`": $eventosJsonArray, `"eventosDetalhes`": $detalhesJsonArray, `"redeAdaptores`": $adaptersJsonArray, `"wifiSSID`": `"$ssid`", `"wifiSinal`": `"$sinalWifi`", `"latencia`": $latenciaMs, `"anomaliasRede`": $anomaliasRedeJson, `"caboStatus`": `"$caboStatus`"}"
            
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
        # 2. Reset Completo de Rede (Pilha, IP, DNS, Winsock e Adaptadores)
        elseif ($acao -eq "net_full") {
            ipconfig /release | Out-Null
            netsh winsock reset | Out-Null
            netsh int ip reset | Out-Null
            ipconfig /flushdns | Out-Null
            ipconfig /renew | Out-Null
            Restart-NetAdapter -Name "*" -Confirm:$false -ErrorAction SilentlyContinue
        }

        # 2.1 Reset de Wi-Fi e Serviços de Conexão Sem Fio
        elseif ($acao -eq "net_wifi") {
            Restart-Service -Name "WlanSvc", "dhcp", "dnscache" -Force -ErrorAction SilentlyContinue
            Restart-NetAdapter -Name "*Wi-Fi*", "*Wireless*" -Confirm:$false -ErrorAction SilentlyContinue
        }

        # 2.2 Correção de Economia de Energia (Evita desconexões aleatórias)
        elseif ($acao -eq "net_power") {
            Get-CimInstance -ClassName MSPower_DeviceEnable -Namespace root\wmi -ErrorAction SilentlyContinue | 
            Where-Object { $_.InstanceName -match "Network|Ethernet|Wi-Fi|Wireless" } | 
            Set-CimInstance -Property @{ Enable = $false } -ErrorAction SilentlyContinue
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
