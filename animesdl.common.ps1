# PowerShell Script 5.1 - Módulo comum do animesdl.ps1 (dot-source)
# Codificação: UTF-8 com BOM
#
# Este arquivo contém APENAS definições de funções reutilizáveis do núcleo.
# NÃO deve conter código de execução, chamadas de rede nem alteração de estado
# durante o carregamento: o dot-source em animesdl.ps1 apenas registra funções.
#
# Funções do núcleo (implementadas nas etapas indicadas no TODO.md):
#   - Etapa 4 : Get-NomeArquivoEpisodio, Test-ArquivoEpisodioValido,
#               Get-CaminhoDiretorioTemporario, Criar-Diretorio,
#               Criar-EstruturaDeDiretorios, Remove-PastasTemporarias
#   - Etapa 5 : Initialize-Log, Write-Log
#   - Etapa 6 : Instalar-Chocolatey, Instalar-Aria2c, Get-Aria2cPath,
#               Test-Aria2cAvailable, Test-FFmpegAvailable,
#               Test-CurlAvailable, Resolve-Dependencias
#   - Etapa 7 : New-HeaderSet, perfis de headers por site, Get-CurlHeaderArgs,
#               Invoke-CurlToTempFile, ConvertFrom-UnicodeEscape,
#               ConvertFrom-HtmlEntities
#   - Etapa 8 : Invoke-Aria2cDownload, Download-Video-PowerShell
#   - Etapa 9 : Invoke-FfmpegConcat
#   - Etapa 10: Download-SegmentosEmParalelo, Processar-M3u8
#
# ==============================================================================
# CONTRATO DE VARIÁVEIS COMPARTILHADAS (escopo do script principal)
# ==============================================================================
# O script principal (animesdl.ps1) define, antes de chamar as funções:
#   $Tema, $URL, $Temporada, $Site, $keepTempDir, $parallelLimit,
#   $DownloadEngine, $LogLevel, $LogFile,
#   $FirefoxUserAgent, $CurlExe, $BaseDir, $ConnectionsPerServer, $ChunkSize
#
# Regras:
#   1. Funções comuns recebem os dados necessários por parâmetros explícitos
#      sempre que forem independentes de site (ex.: -Url, -OutputPath, -Headers,
#      -Connections, -ChunkSize, -KeepTempDir, -ParallelLimit).
#   2. Configurações globais de ambiente/execução ($FirefoxUserAgent, $CurlExe,
#      $LogLevel, $LogFile) podem ser lidas do escopo do chamador, mas NÃO devem
#      ser modificadas por funções deste módulo.
#   3. Nenhuma função deste módulo conhece regras específicas de um site;
#      particularidades (headers, seleção de qualidade, parsing de HTML) ficam
#      nas estratégias de cada site.
#
# ==============================================================================
# CONTRATO PARA ADICIONAR NOVOS SITES (evolução futura)
# ==============================================================================
# Cada site novo pode ser implementado em um arquivo separado
#   animesdl.site.<nome>.ps1 (dot-source condicional),
#   seguindo o mesmo padrão dos módulos atuais e registrando o host/override
#   em Resolve-Site / -Site.
#
# Contrato mínimo de cada estratégia:
#   - Descoberta de episódios: retorna objetos normalizados
#       [pscustomobject]@{ Url = <string>; Episode = <int>; NumeroTemporada = <int> }
#   - Extração de vídeo: retorna objeto normalizado
#       [pscustomobject]@{ Tipo = 'Direct' | 'Hls'; Url = <string> }
#   - Nome final do arquivo: sempre via Get-NomeArquivoEpisodio
#       (S{Temporada:D2}E{Episodio:D2}.mp4)
#   - Download: reutilizar Invoke-Aria2cDownload (Direct) ou Processar-M3u8/Invoke-FfmpegConcat
#       (HLS/Segments), sem duplicar o núcleo.
#
# ==============================================================================
# FUNÇÕES COMUNS — Etapa 4: utilitários de naming, arquivos e diretórios
# ==============================================================================

# Nomenclatura única de arquivo de vídeo para todos os sites: S{Temporada:D2}E{Episodio:D2}.mp4
function Get-NomeArquivoEpisodio {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateRange(0, 9999)]
        [int]$Temporada,

        [Parameter(Mandatory = $true)]
        [ValidateRange(0, 9999)]
        [int]$Episodio
    )

    return ("S{0:D2}E{1:D2}.mp4" -f $Temporada, $Episodio)
}

# Considera válido somente arquivo existente e não vazio (Length > 0)
function Test-ArquivoEpisodioValido {
    param(
        [Parameter(Mandatory = $true)]
        [string]$CaminhoArquivo
    )

    if (-not (Test-Path -LiteralPath $CaminhoArquivo -PathType Leaf)) {
        return $false
    }

    $item = Get-Item -LiteralPath $CaminhoArquivo -ErrorAction SilentlyContinue
    return ($null -ne $item -and $item.Length -gt 0)
}

# Retorna <NomeBaseDoEpisodio>-TEMP ao lado do arquivo final (ex.: S01E01-TEMP)
function Get-CaminhoDiretorioTemporario {
    param(
        [Parameter(Mandatory = $true)]
        [string]$CaminhoArquivo
    )

    $diretorio = [System.IO.Path]::GetDirectoryName($CaminhoArquivo)
    if ([string]::IsNullOrEmpty($diretorio)) { $diretorio = '.' }

    $nomeBase = [System.IO.Path]::GetFileNameWithoutExtension($CaminhoArquivo)
    return Join-Path $diretorio ("$nomeBase-TEMP")
}

# Cria diretório se não existir; retorna $true se criou, $false se já existia
function Criar-Diretorio {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Caminho
    )

    if (Test-Path -LiteralPath $Caminho -PathType Container) {
        return $false
    }

    New-Item -ItemType Directory -Path $Caminho -Force | Out-Null
    return $true
}

# Cria pasta do Tema e, quando informada, a subpasta da Temporada
function Criar-EstruturaDeDiretorios {
    param(
        [Parameter(Mandatory = $true)]
        [string]$TemaDir,

        [string]$TemporadaDir
    )

    [void](Criar-Diretorio -Caminho $TemaDir)

    if (-not [string]::IsNullOrWhiteSpace($TemporadaDir)) {
        [void](Criar-Diretorio -Caminho $TemporadaDir)
    }
}

# Limpeza final de pastas *-TEMP:
# só remove quando -KeepTempDir é $false E o fluxo utiliza segmentos (HLS).
function Remove-PastasTemporarias {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Diretorio,

        [Parameter(Mandatory = $true)]
        [bool]$KeepTempDir,

        [switch]$FluxoComSegmentos
    )

    if ($KeepTempDir -or -not $FluxoComSegmentos) { return }
    if (-not (Test-Path -LiteralPath $Diretorio -PathType Container)) { return }

    $pastasTemporarias = Get-ChildItem -LiteralPath $Diretorio -Directory -Filter '*-TEMP' -ErrorAction SilentlyContinue
    foreach ($pasta in $pastasTemporarias) {
        Remove-Item -LiteralPath $pasta.FullName -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# ==============================================================================
# FUNÇÕES COMUNS — Etapa 5: infraestrutura de logging (-LogLevel / -LogFile)
# ==============================================================================
# Estado de logging (escopo do script principal após dot-source)
$AnimesDlLogLevel = 'None'
$AnimesDlLogFile = $null

# Inicializa o nível de log e, quando -LogFile for informado, cria o arquivo (UTF-8 com BOM).
# Cada execução recria o arquivo de log com um cabeçalho de início.
function Initialize-Log {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('None', 'Info', 'Debug')]
        [string]$LogLevel,

        [string]$LogFile
    )

    $script:AnimesDlLogLevel = $LogLevel
    $script:AnimesDlLogFile = $null

    if ([string]::IsNullOrWhiteSpace($LogFile)) {
        return
    }

    # Defesa em profundidade: a validação principal acontece em Test-ParametrosLog (Etapa 3)
    if ($LogLevel -eq 'None') {
        throw "O parâmetro -LogFile exige -LogLevel 'Info' ou 'Debug'; 'None' não é aceito."
    }

    $caminhoLog = $LogFile
    if (-not [System.IO.Path]::IsPathRooted($caminhoLog)) {
        $caminhoLog = Join-Path (Get-Location) $caminhoLog
    }

    $pastaLog = [System.IO.Path]::GetDirectoryName($caminhoLog)
    if (-not [string]::IsNullOrEmpty($pastaLog)) {
        [void](Criar-Diretorio -Caminho $pastaLog)
    }

    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $cabecalho = "[$timestamp] [INFO] Log iniciado (animesdl.ps1)`r`n"
    [System.IO.File]::WriteAllText($caminhoLog, $cabecalho, (New-Object System.Text.UTF8Encoding($true)))

    $script:AnimesDlLogFile = $caminhoLog
}

# Registra mensagens conforme -LogLevel e -LogFile:
#   Fatal   : sempre na console (Write-Host) — erros fatais
#   Summary : sempre na console (Write-Host) — resumo final
#   Info    : console em Info/Debug — andamento dos downloads
#   Debug/Warn/Error : console somente em Debug — URLs, headers, qualidades,
#                      argumentos externos, warnings e detalhes de exceções
# Com -LogFile ativo, as mensagens permitidas também são gravadas no arquivo.
function Write-Log {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('Fatal', 'Summary', 'Info', 'Debug', 'Warn', 'Error')]
        [string]$Level,

        [Parameter(Mandatory = $true)]
        [string]$Message,

        [Nullable[ConsoleColor]]$Color
    )

    $nivelAtual = if ($null -ne $script:AnimesDlLogLevel) { $script:AnimesDlLogLevel } else { 'None' }

    $exibirConsole = $false
    switch ($Level) {
        'Fatal'   { $exibirConsole = $true }
        'Summary' { $exibirConsole = $true }
        'Info'    { $exibirConsole = ($nivelAtual -eq 'Info' -or $nivelAtual -eq 'Debug') }
        'Debug'   { $exibirConsole = ($nivelAtual -eq 'Debug') }
        'Warn'    { $exibirConsole = ($nivelAtual -eq 'Debug') }
        'Error'   { $exibirConsole = ($nivelAtual -eq 'Debug') }
    }

    $corPadrao = switch ($Level) {
        'Fatal'   { [ConsoleColor]::Red }
        'Summary' { [ConsoleColor]::Yellow }
        'Info'    { [ConsoleColor]::White }
        'Debug'   { [ConsoleColor]::DarkGray }
        'Warn'    { [ConsoleColor]::Yellow }
        'Error'   { [ConsoleColor]::Red }
    }
    $cor = if ($null -ne $Color) { $Color } else { $corPadrao }

    if (-not [string]::IsNullOrWhiteSpace($script:AnimesDlLogFile)) {
        $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        $linha = "[$timestamp] [$($Level.ToUpperInvariant())] $Message`r`n"
        try {
            [System.IO.File]::AppendAllText($script:AnimesDlLogFile, $linha, (New-Object System.Text.UTF8Encoding($false)))
        }
        catch {
            # Falha de escrita no arquivo não interrompe o processamento
        }
    }

    if ($exibirConsole) {
        Write-Host $Message -ForegroundColor $cor
    }
}

# ==============================================================================
# FUNÇÕES COMUNS — Etapa 6: dependências condicionais
# ==============================================================================

# Instala Chocolatey se necessário e garante que seu bin esteja no PATH da sessão
function Instalar-Chocolatey {
    try {
        $null = Get-Command choco -ErrorAction Stop
        Write-Log -Level Debug -Message "Chocolatey já está instalado."
        return $true
    }
    catch {
        Write-Log -Level Debug -Message "Chocolatey não encontrado. Instalando..."

        $policy = Get-ExecutionPolicy -Scope CurrentUser
        if ($policy -eq 'Restricted' -or $policy -eq 'Undefined' -or $policy -eq 'Undetermined') {
            Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned -Force -ErrorAction SilentlyContinue
        }

        $installCmd = "Set-ExecutionPolicy Bypass -Scope Process -Force; [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072; iex ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))"
        try {
            powershell -NoProfile -ExecutionPolicy Bypass -Command $installCmd | Out-Null
            Write-Log -Level Debug -Message "Chocolatey instalado com sucesso."
        }
        catch {
            Write-Log -Level Error -Message "Falha ao instalar o Chocolatey: $_"
            return $false
        }

        $chocoBin = 'C:\ProgramData\chocolatey\bin'
        if ($env:Path -notlike "*$chocoBin*") {
            $env:Path = "$chocoBin;$env:Path"
        }
        return $true
    }
}

# Instala aria2c via Chocolatey se ainda não estiver disponível
function Instalar-Aria2c {
    try {
        $null = Get-Command aria2c -ErrorAction Stop
        Write-Log -Level Debug -Message "aria2c já está instalado."
        return $true
    }
    catch {
        Write-Log -Level Debug -Message "aria2c não encontrado. Instalando via Chocolatey..."
        try {
            choco install aria2 -y | Out-Null
            Write-Log -Level Debug -Message "aria2c instalado com sucesso."
            return $true
        }
        catch {
            Write-Log -Level Error -Message "Falha ao instalar o aria2c: $_"
            return $false
        }
    }
}

# Retorna o caminho do aria2c.exe (PATH ou pastas do Chocolatey), ou $null
function Get-Aria2cPath {
    try {
        $cmd = Get-Command aria2c -ErrorAction Stop
        return $cmd.Source
    }
    catch {
        $chocolateyPaths = @(
            'C:\ProgramData\chocolatey\bin\aria2c.exe',
            'C:\ProgramData\chocolatey\lib\aria2\tools\aria2-*-win-64bit-build1\aria2c.exe'
        )
        foreach ($caminho in $chocolateyPaths) {
            $itens = @(Get-Item $caminho -ErrorAction SilentlyContinue)
            if ($itens.Count -gt 0) {
                return $itens[0].FullName
            }
        }
        return $null
    }
}

function Test-Aria2cAvailable {
    return ((Get-Aria2cPath) -ne $null)
}

function Test-FFmpegAvailable {
    try {
        $cmd = Get-Command ffmpeg -ErrorAction Stop
        Write-Log -Level Debug -Message "FFmpeg encontrado: $($cmd.Source)"
        return $true
    }
    catch {
        Write-Log -Level Debug -Message "FFmpeg não encontrado no sistema."
        return $false
    }
}

function Test-CurlAvailable {
    param([string]$CaminhoCurl = $CurlExe)

    if (-not [string]::IsNullOrWhiteSpace($CaminhoCurl) -and (Test-Path -LiteralPath $CaminhoCurl -PathType Leaf)) {
        return $true
    }
    return ($null -ne (Get-Command curl.exe -ErrorAction SilentlyContinue))
}

# Verifica/instala somente as dependências necessárias ao site e ao motor selecionados.
# - AnimesOnlineCC: Chocolatey/aria2c para download direto; se indisponível, usa fallback PowerShell.
# - AnimesDigital : curl.exe + FFmpeg obrigatórios (HLS/Segments); aria2c NÃO é usado agora.
function Resolve-Dependencias {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('AnimesOnlineCC', 'AnimesDigital')]
        [string]$Site,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Segments', 'Aria2c')]
        [string]$DownloadEngine
    )

    if ($Site -eq 'AnimesOnlineCC') {
        if (Instalar-Chocolatey) {
            $null = Instalar-Aria2c
        }
        if (Test-Aria2cAvailable) {
            Write-Log -Level Debug -Message "aria2c disponível: download direto multi-threaded habilitado."
        }
        else {
            Write-Log -Level Debug -Message "aria2c indisponível: o download direto usará o fallback PowerShell."
        }
        return
    }

    # Fluxo HLS/Segments (AnimesDigital e futuros sites): não exige Chocolatey nem aria2c
    if (-not (Test-CurlAvailable -CaminhoCurl $CurlExe)) {
        throw "curl.exe não encontrado em '$CurlExe'. Verifique a instalação do Windows."
    }
    if (-not (Test-FFmpegAvailable)) {
        throw "FFmpeg não encontrado. Instale o FFmpeg em https://ffmpeg.org/download.html e adicione-o ao PATH para baixar vídeos HLS."
    }
    Write-Log -Level Debug -Message "Dependências do fluxo de segmentos OK (curl.exe + FFmpeg)."
}

# ==============================================================================
# FUNÇÕES COMUNS — Etapa 7: HTTP e headers
# ==============================================================================

# Constrói conjunto completo de headers no padrão navegador/CDN.
# -SemHeadersRestritos omite Accept-Encoding e Connection (não aceitos pelo Invoke-WebRequest do PS 5.1).
function New-HeaderSet {
    param(
        [string]$Accept = '*/*',
        [string]$AcceptLanguage = 'en-US,pt-BR;q=0.9',
        [string]$AcceptEncoding = 'gzip, deflate, br, zstd',
        [string]$Referer = 'https://api.anivideo.net/',
        [string]$Origin = 'https://api.anivideo.net',
        [string]$FetchDest = 'empty',
        [string]$FetchMode = 'cors',
        [string]$FetchSite = 'cross-site',
        [string]$UserAgent = $FirefoxUserAgent,
        [switch]$SemHeadersRestritos
    )

    $headers = @{
        'User-Agent'      = $UserAgent
        'Accept'          = $Accept
        'Accept-Language' = $AcceptLanguage
    }

    if (-not $SemHeadersRestritos) {
        $headers['Accept-Encoding'] = $AcceptEncoding
    }
    if (-not [string]::IsNullOrEmpty($Origin))  { $headers['Origin']  = $Origin }
    if (-not [string]::IsNullOrEmpty($Referer)) { $headers['Referer'] = $Referer }
    if (-not $SemHeadersRestritos) {
        $headers['Connection'] = 'keep-alive'
    }

    $headers['Sec-Fetch-Dest']  = $FetchDest
    $headers['Sec-Fetch-Mode']  = $FetchMode
    $headers['Sec-Fetch-Site']  = $FetchSite
    $headers['Sec-GPC']         = '1'
    return $headers
}

# Converte hashtable de headers em argumentos -H para curl.exe
function Get-CurlHeaderArgs {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Headers
    )

    $headerArgs = @()
    foreach ($key in $Headers.Keys) {
        if ([string]::IsNullOrWhiteSpace([string]$Headers[$key])) { continue }
        $headerArgs += @('-H', "$($key): $($Headers[$key])")
    }
    return $headerArgs
}

# Baixa uma URL via curl com os headers completos para um arquivo temporário.
# Fallback para Invoke-WebRequest (sem Connection/Accept-Encoding) se o site bloquear curl.
function Invoke-CurlToTempFile {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Url,

        [Parameter(Mandatory = $true)]
        [hashtable]$Headers,

        [string]$Suffix = '.tmp',
        [switch]$Head,
        [int]$TimeoutSec = 30
    )

    $tempFile = Join-Path $env:TEMP ("animesdl_" + [guid]::NewGuid().ToString('N') + $Suffix)
    $curlArgs = @('-s', '-L', '--compressed', '--max-time', "$TimeoutSec", '-o', $tempFile)
    if ($Head) { $curlArgs += @('-I') }
    $curlArgs += Get-CurlHeaderArgs -Headers $Headers
    $curlArgs += $Url

    Write-Log -Level Debug -Message "curl: $Url (temporário: $tempFile)"
    & $CurlExe @curlArgs 2>$null | Out-Null

    if (Test-Path -LiteralPath $tempFile -PathType Leaf) {
        return $tempFile
    }

    if (-not $Head) {
        try {
            $compatibleHeaders = @{}
            foreach ($key in $Headers.Keys) {
                if ($key -eq 'Connection' -or $key -eq 'Accept-Encoding') { continue }
                $compatibleHeaders[$key] = $Headers[$key]
            }
            Write-Log -Level Debug -Message "Fallback Invoke-WebRequest: $Url"
            Invoke-WebRequest -Uri $Url -Headers $compatibleHeaders -OutFile $tempFile -UseBasicParsing -TimeoutSec $TimeoutSec
            if (Test-Path -LiteralPath $tempFile -PathType Leaf) {
                return $tempFile
            }
        }
        catch {
            Write-Log -Level Debug -Message "Fallback Invoke-WebRequest falhou para $Url : $_"
        }
    }

    return $null
}

# Decodifica sequências de escape Unicode presentes em respostas JSON/HTML
function ConvertFrom-UnicodeEscape {
    param(
        [Parameter(Mandatory = $true)]
        [string]$InputString
    )

    $result = $InputString
    $result = $result -replace '\\u003d', '='
    $result = $result -replace '\\u0026', '&'
    $result = $result -replace '\\u0027', "'"
    $result = $result -replace '\\"', '"'
    $result = $result -replace '\\\\', '\'
    return $result
}

# Decodifica entidades HTML comuns
function ConvertFrom-HtmlEntities {
    param(
        [Parameter(Mandatory = $true)]
        [string]$InputString
    )

    $result = $InputString
    $result = $result -replace '&quot;', '"'
    $result = $result -replace '&amp;', '&'
    $result = $result -replace '&#39;', "'"
    $result = $result -replace '&lt;', '<'
    $result = $result -replace '&gt;', '>'
    return $result
}

# ==============================================================================
# FUNÇÕES COMUNS — Etapa 8: download direto genérico via aria2c (+ fallback)
# ==============================================================================

# Download direto multi-threaded com aria2c, independente de site.
# Headers são passados como --header="Nome: Valor"; -Connections vem de
# $ConnectionsPerServer (que por sua vez reflete -parallelLimit).
function Invoke-Aria2cDownload {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Url,

        [Parameter(Mandatory = $true)]
        [string]$OutputPath,

        [hashtable]$Headers,

        [int]$Connections = 5,

        [int]$ChunkSize = 1048576,

        [string[]]$ExtraArgs
    )

    try {
        $aria2cPath = Get-Aria2cPath
        if ([string]::IsNullOrWhiteSpace($aria2cPath)) {
            Write-Log -Level Debug -Message "aria2c não encontrado para download de $Url"
            return $false
        }

        $diretorio = [System.IO.Path]::GetDirectoryName($OutputPath)
        if (-not [string]::IsNullOrEmpty($diretorio)) {
            [void](Criar-Diretorio -Caminho $diretorio)
        }

        $arguments = @(
            '-x', $Connections.ToString(),
            '-j', '1',
            '-k', "$ChunkSize"
        )

        if ($Headers) {
            foreach ($key in $Headers.Keys) {
                if ([string]::IsNullOrWhiteSpace([string]$Headers[$key])) { continue }
                $arguments += "--header=`"$($key): $($Headers[$key])`""
            }
        }

        $arguments += @(
            '-d', "`"$diretorio`"",
            '-o', "`"$([System.IO.Path]::GetFileName($OutputPath))`""
        )

        if ($ExtraArgs) {
            $arguments += $ExtraArgs
        }

        $arguments += $Url

        Write-Log -Level Debug -Message "aria2c: $Url -> $OutputPath (conexões: $Connections)"
        $process = Start-Process -FilePath $aria2cPath -ArgumentList $arguments -NoNewWindow -Wait -PassThru

        if ($process.ExitCode -eq 0 -and (Test-ArquivoEpisodioValido -CaminhoArquivo $OutputPath)) {
            return $true
        }

        Write-Log -Level Error -Message "Falha no download aria2c de $Url (código: $($process.ExitCode))"
        return $false
    }
    catch {
        Write-Log -Level Error -Message "Erro no download aria2c de $Url : $_"
        return $false
    }
}

# Fallback de download direto via Invoke-WebRequest (remove headers restritos no PS 5.1)
function Download-Video-PowerShell {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Url,

        [Parameter(Mandatory = $true)]
        [string]$OutputPath,

        [hashtable]$Headers
    )

    try {
        $diretorio = [System.IO.Path]::GetDirectoryName($OutputPath)
        if (-not [string]::IsNullOrEmpty($diretorio)) {
            [void](Criar-Diretorio -Caminho $diretorio)
        }

        $headersUsar = if ($Headers) { $Headers } else { @{
            'User-Agent'      = $FirefoxUserAgent
            'Accept'          = '*/*'
            'Accept-Language' = 'pt-BR,pt;q=0.9,en-US;q=0.8,en;q=0.7'
        } }

        $compatibleHeaders = @{}
        foreach ($key in $headersUsar.Keys) {
            if ($key -eq 'Connection' -or $key -eq 'Accept-Encoding') { continue }
            $compatibleHeaders[$key] = $headersUsar[$key]
        }

        Write-Log -Level Debug -Message "Download PowerShell: $Url -> $OutputPath"
        Invoke-WebRequest -Uri $Url -Headers $compatibleHeaders -OutFile $OutputPath -UseBasicParsing

        return (Test-ArquivoEpisodioValido -CaminhoArquivo $OutputPath)
    }
    catch {
        Write-Log -Level Error -Message "Erro no download PowerShell de $Url : $_"
        return $false
    }
}

# ==============================================================================
# FUNÇÕES COMUNS — Etapa 9: concatenação/remux genérico via FFmpeg
# ==============================================================================
# Une $InputPaths (na ordem informada) em $OutputPath usando FFmpeg.
#   - Sem -UsarConcatDemuxer: concatenação binária dos segmentos em um .ts
#     temporário + remux (comportamento comprovado para segmentos MPEG-TS).
#   - Com -UsarConcatDemuxer: usa o concat demuxer do FFmpeg (-f concat -safe 0).
#   - -AacAdtstoAsc / -FastStart habilitam, respectivamente,
#     -bsf:a aac_adtstoasc e -movflags +faststart (opcionais por site).
#   - -ExtraFfmpegArgs permite parâmetros adicionais para sites futuros.
function Invoke-FfmpegConcat {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$InputPaths,

        [Parameter(Mandatory = $true)]
        [string]$OutputPath,

        [switch]$UsarConcatDemuxer,

        [switch]$AacAdtstoAsc,

        [switch]$FastStart,

        [string[]]$ExtraFfmpegArgs,

        [switch]$ManterListaConcat
    )

    $tempConcatTs = $null
    $listaConcat = $null

    try {
        foreach ($caminho in $InputPaths) {
            if (-not (Test-ArquivoEpisodioValido -CaminhoArquivo $caminho)) {
                Write-Log -Level Error -Message "Segmento inválido ou ausente para concatenação: $caminho"
                return $false
            }
        }

        $diretorioSaida = [System.IO.Path]::GetDirectoryName($OutputPath)
        if (-not [string]::IsNullOrEmpty($diretorioSaida)) {
            [void](Criar-Diretorio -Caminho $diretorioSaida)
        }

        $ffmpegArgs = @()
        $entradaParaRemux = $null

        if ($UsarConcatDemuxer) {
            $pastaLista = [System.IO.Path]::GetDirectoryName($InputPaths[0])
            $listaConcat = Join-Path $pastaLista ("concat_" + [guid]::NewGuid().ToString('N') + ".txt")
            $linhas = foreach ($caminho in $InputPaths) {
                $escapado = $caminho.Replace("'", "'\''")
                "file '$escapado'"
            }
            [System.IO.File]::WriteAllLines($listaConcat, [string[]]$linhas, (New-Object System.Text.UTF8Encoding($false)))

            $ffmpegArgs += @('-f', 'concat', '-safe', '0', '-i', "`"$listaConcat`"")
        }
        else {
            $pastaTemp = [System.IO.Path]::GetDirectoryName($InputPaths[0])
            $tempConcatTs = Join-Path $pastaTemp ("concat_" + [guid]::NewGuid().ToString('N') + ".ts")
            Write-Log -Level Debug -Message "Concatenando $($InputPaths.Count) segmentos em $tempConcatTs"

            $outStream = [System.IO.File]::Create($tempConcatTs)
            try {
                foreach ($caminho in $InputPaths) {
                    $bytes = [System.IO.File]::ReadAllBytes($caminho)
                    $outStream.Write($bytes, 0, $bytes.Length)
                }
            }
            finally {
                $outStream.Close()
            }

            if (-not (Test-ArquivoEpisodioValido -CaminhoArquivo $tempConcatTs)) {
                Write-Log -Level Error -Message "Falha ao concatenar os segmentos."
                return $false
            }

            $entradaParaRemux = $tempConcatTs
            $ffmpegArgs += @('-i', "`"$entradaParaRemux`"")
        }

        $ffmpegArgs += @('-c', 'copy')
        if ($AacAdtstoAsc) { $ffmpegArgs += @('-bsf:a', 'aac_adtstoasc') }
        if ($FastStart)    { $ffmpegArgs += @('-movflags', '+faststart') }
        if ($ExtraFfmpegArgs) { $ffmpegArgs += $ExtraFfmpegArgs }
        $ffmpegArgs += @('-y', "`"$OutputPath`"")

        Write-Log -Level Debug -Message "ffmpeg: $($ffmpegArgs -join ' ')"
        $process = Start-Process -FilePath 'ffmpeg' -ArgumentList $ffmpegArgs -NoNewWindow -Wait -PassThru

        if ($process.ExitCode -eq 0 -and (Test-ArquivoEpisodioValido -CaminhoArquivo $OutputPath)) {
            return $true
        }

        Write-Log -Level Error -Message "Falha ao converter/concatenar com FFmpeg (código: $($process.ExitCode)) -> $OutputPath"
        return $false
    }
    catch {
        Write-Log -Level Error -Message "Erro na concatenação com FFmpeg: $_"
        return $false
    }
    finally {
        if (-not [string]::IsNullOrEmpty($tempConcatTs)) {
            Remove-Item -LiteralPath $tempConcatTs -Force -ErrorAction SilentlyContinue
        }
        if (-not [string]::IsNullOrEmpty($listaConcat) -and -not $ManterListaConcat) {
            Remove-Item -LiteralPath $listaConcat -Force -ErrorAction SilentlyContinue
        }
    }
}
