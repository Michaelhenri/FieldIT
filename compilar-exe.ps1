# ============================================================
#  Field IT - Gerador do arquivo unico + compilador do .exe
#  Autor: Michael Henrique
#
#  O que este script faz (rodar UMA vez, no seu Windows):
#    1. Le o servidor.ps1 e o index.html que estiverem NESTA pasta
#    2. Gera o FieldIT.ps1 (arquivo unico, HTML embutido em base64)
#    3. Instala o modulo gratuito PS2EXE (se ainda nao tiver)
#    4. Compila FieldIT.ps1 -> FieldIT.exe
#
#  Depois disso, e so copiar o FieldIT.exe para o pendrive.
#  Para atualizar no futuro: troque servidor.ps1/index.html e
#  rode este script de novo.
# ============================================================

$ErrorActionPreference = 'Stop'
$pasta = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $pasta) { $pasta = (Get-Location).Path }

$servidorPath = Join-Path $pasta 'servidor.ps1'
$indexPath    = Join-Path $pasta 'index.html'
$unicoPath    = Join-Path $pasta 'FieldIT.ps1'
$exePath      = Join-Path $pasta 'FieldIT.exe'

Write-Host ''
Write-Host '=== Field IT: gerando arquivo unico e compilando o .exe ===' -ForegroundColor Cyan
Write-Host ''

# ------------------------------------------------------------
# ETAPA 1 - Gerar o FieldIT.ps1 (servidor + HTML embutido)
# ------------------------------------------------------------
if ((Test-Path $servidorPath) -and (Test-Path $indexPath)) {

    Write-Host '[1/3] Embutindo o index.html dentro do servidor...' -ForegroundColor Yellow

    # Le o HTML como bytes e converte para base64 (robusto: nao
    # sofre com aspas, acentos nem caracteres especiais)
    $htmlBytes  = [System.IO.File]::ReadAllBytes($indexPath)
    $htmlBase64 = [Convert]::ToBase64String($htmlBytes)

    # Conferencia: o base64 precisa decodificar identico ao original
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $hashOriginal  = [BitConverter]::ToString($sha.ComputeHash($htmlBytes))
    $hashDecodificado = [BitConverter]::ToString($sha.ComputeHash([Convert]::FromBase64String($htmlBase64)))
    if ($hashOriginal -ne $hashDecodificado) {
        throw 'Falha na conferencia do HTML embutido (hash diferente). Nada foi gerado.'
    }
    Write-Host '      HTML embutido e conferido (hash identico ao original).' -ForegroundColor Green

    # Le o servidor linha a linha e faz apenas 3 ajustes cirurgicos,
    # sem mudar nenhum endpoint nem comportamento:
    #   a) servir o HTML embutido em vez de ler o arquivo index.html
    #   b) avisar com mensagem clara se a porta 8080 estiver ocupada
    #   (o navegador ja abre sozinho no servidor original)
    $linhas = [System.IO.File]::ReadAllLines($servidorPath, [System.Text.Encoding]::UTF8)
    $saida  = New-Object System.Collections.Generic.List[string]

    $saida.Add('# ============================================================')
    $saida.Add('#  Field IT - arquivo unico (servidor + interface embutida)')
    $saida.Add('#  Gerado automaticamente a partir de servidor.ps1 + index.html')
    $saida.Add('#  Nao edite este arquivo na mao: altere os originais e')
    $saida.Add('#  rode o compilar-exe.ps1 de novo.')
    $saida.Add('# ============================================================')
    $saida.Add('')
    $saida.Add("# Interface (index.html) embutida em base64:")
    $saida.Add("`$script:HtmlBase64 = '$htmlBase64'")
    $saida.Add('')

    $trocasHtml  = 0
    $trocasPorta = 0
    $pularFechaChave = $false

    foreach ($linha in $linhas) {

        # a) Remove a montagem do caminho do index.html
        if ($linha -match 'Join-Path' -and $linha -match 'index\.html') { continue }

        # a) Remove o "if (Test-Path ...)" que protegia a leitura do arquivo
        if ($linha -match 'Test-Path' -and $linha -match '\$path') {
            $pularFechaChave = $true
            continue
        }

        # a) Troca a leitura do arquivo pelo HTML embutido
        if ($linha -match 'ReadAllBytes') {
            $saida.Add('            $buffer = [Convert]::FromBase64String($script:HtmlBase64)')
            $saida.Add('            $response.ContentType = "text/html; charset=utf-8"')
            $trocasHtml++
            continue
        }

        # a) Remove a chave que fechava aquele "if"
        if ($pularFechaChave -and $linha.Trim() -eq '}') {
            $pularFechaChave = $false
            continue
        }

        # b) Porta ocupada: mensagem clara em vez de erro tecnico
        if ($linha -match '\$listener\.Start\(\)') {
            $saida.Add('try {')
            $saida.Add('    $listener.Start()')
            $saida.Add('} catch {')
            $saida.Add('    Write-Host ""')
            $saida.Add('    Write-Host "ERRO: a porta 8080 ja esta em uso neste computador." -ForegroundColor Red')
            $saida.Add('    Write-Host "Provavelmente o Field IT ja esta aberto em outra janela," -ForegroundColor Yellow')
            $saida.Add('    Write-Host "ou outro programa esta usando a porta 8080." -ForegroundColor Yellow')
            $saida.Add('    Write-Host "Feche a outra janela/programa e abra o Field IT de novo." -ForegroundColor Yellow')
            $saida.Add('    Read-Host "Pressione ENTER para sair"')
            $saida.Add('    exit 1')
            $saida.Add('}')
            $trocasPorta++
            continue
        }

        $saida.Add($linha)
    }

    if ($trocasHtml -ne 1 -or $trocasPorta -ne 1) {
        throw "O servidor.ps1 esta diferente do esperado (ajustes HTML=$trocasHtml, porta=$trocasPorta). Nada foi gerado; confira se os arquivos sao os originais do repositorio."
    }

    # UTF-8 com BOM: necessario para o Windows PowerShell 5.1
    # ler os acentos corretamente
    $utf8Bom = New-Object System.Text.UTF8Encoding($true)
    [System.IO.File]::WriteAllLines($unicoPath, $saida, $utf8Bom)
    Write-Host "      FieldIT.ps1 gerado: $unicoPath" -ForegroundColor Green

} elseif (Test-Path $unicoPath) {
    Write-Host '[1/3] servidor.ps1/index.html nao encontrados; usando o FieldIT.ps1 existente.' -ForegroundColor Yellow
} else {
    throw "Nao encontrei servidor.ps1 + index.html (nem um FieldIT.ps1 pronto) nesta pasta: $pasta"
}

# ------------------------------------------------------------
# ETAPA 2 - Instalar o PS2EXE (gratuito, uma unica vez)
# ------------------------------------------------------------
Write-Host '[2/3] Preparando o compilador PS2EXE (gratuito)...' -ForegroundColor Yellow

if (-not (Get-Module -ListAvailable -Name ps2exe)) {
    try {
        Install-PackageProvider -Name NuGet -Scope CurrentUser -Force -ErrorAction SilentlyContinue | Out-Null
    } catch { }
    try {
        Set-PSRepository -Name PSGallery -InstallationPolicy Trusted -ErrorAction SilentlyContinue
    } catch { }
    Install-Module ps2exe -Scope CurrentUser -Force -AllowClobber
}
Import-Module ps2exe -Force
Write-Host '      PS2EXE pronto.' -ForegroundColor Green

# ------------------------------------------------------------
# ETAPA 3 - Compilar FieldIT.ps1 -> FieldIT.exe
# ------------------------------------------------------------
# Escolha consciente: SEM -noConsole. O servidor precisa ficar
# rodando enquanto a ferramenta esta em uso, entao a janela do
# console fica visivel de proposito: ela mostra que o Field IT
# esta ativo e e so fechar a janela para encerrar tudo.
# (Sem janela, o processo ficaria escondido rodando para sempre.)
Write-Host '[3/3] Compilando o FieldIT.exe...' -ForegroundColor Yellow

$iconePath = Join-Path $pasta 'fieldit.ico'
$parametrosExe = @{
    inputFile   = $unicoPath
    outputFile  = $exePath
    title       = 'Field IT'
    description = 'Diagnostico e remediacao de TI para suporte de campo (Windows). Autor: Michael Henrique - linkedin.com/in/michaelhenriquedev'
    company     = 'Michael Henrique'
    copyright   = '(c) 2026 Michael Henrique - linkedin.com/in/michaelhenriquedev'
    product     = 'Field IT'
    version     = '1.0.0.0'
}
if (Test-Path $iconePath) {
    $parametrosExe['iconFile'] = $iconePath
    Write-Host '      Icone personalizado encontrado: fieldit.ico' -ForegroundColor Green
}
Invoke-ps2exe @parametrosExe

if (Test-Path $exePath) {
    $tamanhoKB = [math]::Round((Get-Item $exePath).Length / 1KB)
    Write-Host ''
    Write-Host '=====================================================' -ForegroundColor Green
    Write-Host ' PRONTO! FieldIT.exe gerado com sucesso.' -ForegroundColor Green
    Write-Host " Local : $exePath" -ForegroundColor Cyan
    Write-Host " Tamanho: $tamanhoKB KB" -ForegroundColor Cyan
    Write-Host ' Copie so o FieldIT.exe para o pendrive e use.' -ForegroundColor Green
    Write-Host '=====================================================' -ForegroundColor Green
} else {
    throw 'A compilacao terminou mas o FieldIT.exe nao foi encontrado. Veja as mensagens acima.'
}

Write-Host ''
Read-Host 'Pressione ENTER para fechar'
