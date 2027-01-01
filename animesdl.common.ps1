# PowerShell Script 5.1 - Módulo comum do animesdl.ps1 (dot-source)
# Codificação: UTF-8 com BOM
#
# Este arquivo contém APENAS definições de funções reutilizáveis do núcleo.
# NÃO deve conter código de execução, chamadas de rede nem alteração de estado
# durante o carregamento: o dot-source em animesdl.ps1 apenas registra funções.
#
# Funções do núcleo (implementadas nas etapas indicadas no TODO.md):
#   - Etapa 4 : Get-NomeArquivoEpisode, Test-ArquivoEpisodeValido,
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
#   $Anime, $URL, $Season, $Site, $keepTempDir, $parallelLimit,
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
#       [pscustomobject]@{ Url = <string>; Episode = <int>; NumeroSeason = <int> }
#   - Extração de vídeo: retorna objeto normalizado
#       [pscustomobject]@{ Tipo = 'Direct' | 'Hls'; Url = <string> }
#   - Nome final do arquivo: sempre via Get-NomeArquivoEpisode
#       (S{Season:D2}E{Episode:D2}.mp4)
#   - Download: reutilizar Invoke-Aria2cDownload (Direct) ou Processar-M3u8/Invoke-FfmpegConcat
#       (HLS/Segments), sem duplicar o núcleo.
#
# ==============================================================================
# FUNÇÕES COMUNS — Etapa 4: utilitários de naming, arquivos e diretórios
# ==============================================================================

# Nomenclatura única de arquivo de vídeo para todos os sites: S{Season:D2}E{Episode:D2}.mp4
function Get-NomeArquivoEpisode {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateRange(0, 9999)]
        [int]$Season,

        [Parameter(Mandatory = $true)]
        [ValidateRange(0, 9999)]
        [int]$Episode
    )

    return ("S{0:D2}E{1:D2}.mp4" -f $Season, $Episode)
}

# Considera válido somente arquivo existente e não vazio (Length > 0)
function Test-ArquivoEpisodeValido {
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

# Retorna <NomeBaseDoEpisode>-TEMP ao lado do arquivo final (ex.: S01E01-TEMP)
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

# Cria pasta do Anime e, quando informada, a subpasta da Season
function Criar-EstruturaDeDiretorios {
    param(
        [Parameter(Mandatory = $true)]
        [string]$AnimeDir,

        [string]$SeasonDir
    )

    [void](Criar-Diretorio -Caminho $AnimeDir)

    if (-not [string]::IsNullOrWhiteSpace($SeasonDir)) {
        [void](Criar-Diretorio -Caminho $SeasonDir)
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
#   Progress: sempre na console (Write-Host) — nome do arquivo do episódio em processamento
#   Fatal   : sempre na console (Write-Host) — erros fatais e falhas de processos externos
#   Summary : sempre na console (Write-Host) — resumo final
#   Info    : console em Info/Debug — andamento dos downloads
#   Debug/Warn/Error : console somente em Debug — URLs, headers, qualidades,
#                      argumentos externos, warnings e detalhes de exceções
# Com -LogFile ativo, as mensagens permitidas também são gravadas no arquivo.
function Write-Log {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('Progress', 'Fatal', 'Summary', 'Info', 'Debug', 'Warn', 'Error')]
        [string]$Level,

        [Parameter(Mandatory = $true)]
        [string]$Message,

        [Nullable[ConsoleColor]]$Color
    )

    $nivelAtual = if ($null -ne $script:AnimesDlLogLevel) { $script:AnimesDlLogLevel } else { 'None' }

    $exibirConsole = $false
    switch ($Level) {
        'Progress'{ $exibirConsole = $true }
        'Fatal'   { $exibirConsole = $true }
        'Summary' { $exibirConsole = $true }
        'Info'    { $exibirConsole = ($nivelAtual -eq 'Info' -or $nivelAtual -eq 'Debug') }
        'Debug'   { $exibirConsole = ($nivelAtual -eq 'Debug') }
        'Warn'    { $exibirConsole = ($nivelAtual -eq 'Debug') }
        'Error'   { $exibirConsole = ($nivelAtual -eq 'Debug') }
    }

    $corPadrao = switch ($Level) {
        'Progress'{ [ConsoleColor]::White }
        'Fatal'   { [ConsoleColor]::Red }
        'Summary' { [ConsoleColor]::Yellow }
        'Info'    { [ConsoleColor]::White }
        'Debug'   { [ConsoleColor]::DarkGray }
        'Warn'    { [ConsoleColor]::Yellow }
        'Error'   { [ConsoleColor]::Red }
    }
    $cor = if ($null -ne $Color) { $Color } else { $corPadrao }

    # O arquivo segue a mesma política da console: somente níveis permitidos por -LogLevel.
    if ($exibirConsole -and -not [string]::IsNullOrWhiteSpace($script:AnimesDlLogFile)) {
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
        Write-Log -Level Debug -Message "FFmpeg não encontrado no sisAnime."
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
        [ValidateSet('AnimesOnlineCC', 'AnimesDigital', 'MeusAnimes')]
        [string]$Site,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Segments', 'Aria2c')]
        [string]$DownloadEngine
    )

    if ($Site -eq 'AnimesOnlineCC') {
    if ( -eq 'AnimesOnlineCC' -or  -eq 'MeusAnimes') {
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

# Executa um processo externo (aria2c/FFmpeg), controlando a saída conforme -LogLevel:
#   - None : captura stdout/stderr sem exibi-los na tela; somente em caso de
#            falha (ExitCode <> 0) exibe a saída capturada via Write-Log Fatal.
#   - Info/Debug: mantém a saída ao vivo no console (Start-Process -NoNewWindow),
#            preservando o comportamento tradicional.
# Retorna um objeto com ExitCode (compatível com o uso de $process.ExitCode).
function Invoke-ProcessoExterno {
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath,

        [Parameter(Mandatory = $true)]
        [string[]]$ArgumentList
    )

    if ($script:AnimesDlLogLevel -ne 'None') {
        return Start-Process -FilePath $FilePath -ArgumentList $ArgumentList -NoNewWindow -Wait -PassThru
    }

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $FilePath
    $psi.Arguments = ($ArgumentList -join ' ')
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true

    $processo = New-Object System.Diagnostics.Process
    $processo.StartInfo = $psi
    [void]$processo.Start()

    # Leitura assíncrona dos dois fluxos evita deadlock quando um buffer enche
    $tarefaStdout = $processo.StandardOutput.ReadToEndAsync()
    $tarefaStderr = $processo.StandardError.ReadToEndAsync()
    $processo.WaitForExit()

    $stdout = $tarefaStdout.GetAwaiter().GetResult()
    $stderr = $tarefaStderr.GetAwaiter().GetResult()
    $codigoSaida = $processo.ExitCode
    $processo.Dispose()

    if ($codigoSaida -ne 0) {
        $saida = @($stdout.Trim(), $stderr.Trim()) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
        if ($saida.Count -gt 0) {
            Write-Log -Level Fatal -Message ($saida -join "`r`n")
        }
    }

    return [pscustomobject]@{ ExitCode = $codigoSaida }
}

# Download direto multi-threaded com aria2c, independente de site.
# Headers são passados como --header="Nome: Valor"; -Connections vem de
# $ConnectionsPerServer (que por sua vez reflete -parallelLimit).
# Importante: aria2c só abre mais conexões se -s (--split) acompanhar -x
# (--max-connection-per-server); o padrão de -s é 5 e o limite de -x é 16.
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

        # aria2c aceita no máximo 16 conexões por servidor (-x) e usa -s=5 por padrão;
        # alinhar ambos a -parallelLimit (limitado a 16) permite escalar além de 5 splits.
        $conexoesAria2 = [Math]::Min([Math]::Max($Connections, 1), 16)
        $arguments = @(
            '-x', $conexoesAria2.ToString(),
            '-s', $conexoesAria2.ToString(),
            '-j', '1',
            '-k', "$ChunkSize",
            '--check-certificate=false'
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

        Write-Log -Level Debug -Message "aria2c: $Url -> $OutputPath (conexões/splits: $conexoesAria2)"
        $process = Invoke-ProcessoExterno -FilePath $aria2cPath -ArgumentList $arguments

        if ($process.ExitCode -eq 0 -and (Test-ArquivoEpisodeValido -CaminhoArquivo $OutputPath)) {
            return $true
        }

        Write-Log -Level Fatal -Message "Falha no download aria2c de $Url (código: $($process.ExitCode))"
        return $false
    }
    catch {
        Write-Log -Level Fatal -Message "Erro no download aria2c de $Url : $_"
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

        # Ignora validação de certificado SSL no Windows (Schannel).
        # Necessário quando revocation servers estão offline (erro 80092013).
        [System.Net.ServicePointManager]::ServerCertificateValidationCallback = {[System.Net.Security.RemoteCertificateValidationCallback] { $true }}

        Write-Log -Level Debug -Message "Download PowerShell: $Url -> $OutputPath (SSL validation bypassed)"
        Invoke-WebRequest -Uri $Url -Headers $compatibleHeaders -OutFile $OutputPath -UseBasicParsing

        return (Test-ArquivoEpisodeValido -CaminhoArquivo $OutputPath)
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
            if (-not (Test-ArquivoEpisodeValido -CaminhoArquivo $caminho)) {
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

            if (-not (Test-ArquivoEpisodeValido -CaminhoArquivo $tempConcatTs)) {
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
        $process = Invoke-ProcessoExterno -FilePath 'ffmpeg' -ArgumentList $ffmpegArgs

        if ($process.ExitCode -eq 0 -and (Test-ArquivoEpisodeValido -CaminhoArquivo $OutputPath)) {
            return $true
        }

        Write-Log -Level Fatal -Message "Falha ao converter/concatenar com FFmpeg (código: $($process.ExitCode)) -> $OutputPath"
        return $false
    }
    catch {
        Write-Log -Level Fatal -Message "Erro na concatenação com FFmpeg: $_"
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

# ==============================================================================
# FUNÇÕES COMUNS — Etapa 10: motor genérico de segmentos HLS (Segments)
# ==============================================================================

# Baixa segmentos em paralelo (pool de runspaces), preservando a ordem do m3u8.
# Retorna [pscustomobject]@{ CaminhosOrdenados; Sucesso; Total }.
function Download-SegmentosEmParalelo {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$SegmentLines,

        [Parameter(Mandatory = $true)]
        [string]$BaseUrl,

        [Parameter(Mandatory = $true)]
        [string]$DiretorioTemporario,

        [Parameter(Mandatory = $true)]
        [hashtable]$Headers,

        [Parameter(Mandatory = $true)]
        [string]$CurlPath,

        [int]$ParallelLimit = 5
    )

    # Garante limite de conexões simultâneas por host (padrão .NET = 2)
    [System.Net.ServicePointManager]::DefaultConnectionLimit = [Math]::Max(
        [System.Net.ServicePointManager]::DefaultConnectionLimit, ($ParallelLimit * 2)
    )

    $segmentTasks = @()
    for ($i = 0; $i -lt $SegmentLines.Count; $i++) {
        $linha = $SegmentLines[$i]
        if ($linha -match '^https?://') {
            $segmentUrl = $linha
        }
        elseif ($linha -match '^//') {
            $segmentUrl = "https:$linha"
        }
        else {
            $segmentUrl = "$BaseUrl/$linha"
        }

        $urlPath = ($segmentUrl -split '[?#]')[0]
        $extension = [System.IO.Path]::GetExtension($urlPath)
        if ([string]::IsNullOrEmpty($extension)) { $extension = '.ts' }

        $segmentName = 'segment_{0:D5}{1}' -f ($i + 1), $extension
        $segmentTasks += [pscustomobject]@{
            Name = $segmentName
            Url  = $segmentUrl
            Path = (Join-Path $DiretorioTemporario $segmentName)
        }
    }

    $workerScript = {
        param($SegmentUrl, $OutputPath, $HeaderArgs, $CurlPath)
        try {
            $curlArgs = @('-s', '-L', '--compressed', '--max-time', '120', '-o', $OutputPath)
            $curlArgs += $HeaderArgs
            $curlArgs += $SegmentUrl
            & $CurlPath @curlArgs 2>$null | Out-Null

            if ((Test-Path -LiteralPath $OutputPath -PathType Leaf) -and ((Get-Item -LiteralPath $OutputPath).Length -gt 0)) {
                return [pscustomobject]@{ Path = $OutputPath; Ok = $true }
            }
            return [pscustomobject]@{ Path = $OutputPath; Ok = $false; Error = 'curl não gerou arquivo.' }
        }
        catch {
            return [pscustomobject]@{ Path = $OutputPath; Ok = $false; Error = $_.Exception.Message }
        }
    }

    $curlHeaderArgs = Get-CurlHeaderArgs -Headers $Headers
    $runspacePool = [runspacefactory]::CreateRunspacePool(1, $ParallelLimit)
    $runspacePool.Open()
    $pending = New-Object System.Collections.ArrayList

    try {
        foreach ($task in $segmentTasks) {
            $ps = [powershell]::Create()
            $ps.RunspacePool = $runspacePool
            [void]$ps.AddScript($workerScript).
                AddArgument($task.Url).
                AddArgument($task.Path).
                AddArgument($curlHeaderArgs).
                AddArgument($CurlPath)
            $handle = $ps.BeginInvoke()
            [void]$pending.Add([pscustomobject]@{ PS = $ps; Handle = $handle; Task = $task })
        }

        while ($pending.Count -gt 0) {
            for ($i = $pending.Count - 1; $i -ge 0; $i--) {
                $item = $pending[$i]
                if (-not $item.Handle.IsCompleted) { continue }

                $results = $null
                try { $results = $item.PS.EndInvoke($item.Handle) } catch { $results = $null }
                $item.PS.Dispose()

                $taskOk = $false
                if ($results -and $results.Count -gt 0) {
                    $taskOk = [bool]$results[0].Ok
                }
                if (-not $taskOk) {
                    Write-Log -Level Warn -Message "Falha ao baixar segmento: $($item.Task.Name) ($($item.Task.Url))"
                }
                [void]$pending.RemoveAt($i)
            }
            if ($pending.Count -gt 0) { Start-Sleep -Milliseconds 150 }
        }
    }
    finally {
        $runspacePool.Close()
        $runspacePool.Dispose()
    }

    $caminhosOrdenados = @()
    foreach ($task in $segmentTasks) {
        if (Test-ArquivoEpisodeValido -CaminhoArquivo $task.Path) {
            $caminhosOrdenados += $task.Path
        }
    }

    return [pscustomobject]@{
        CaminhosOrdenados = $caminhosOrdenados
        Sucesso           = $caminhosOrdenados.Count
        Total             = $segmentTasks.Count
    }
}

# Processa uma playlist m3u8 genérica: baixa segmentos em paralelo e remuxa para MP4.
# -PreferirWebClient usa WebClient antes de curl para CDNs que exigem essa ordem.
# -KeepTempDir $true (padrão) mantém <Episode>-TEMP; $false remove ao final.
function Processar-M3u8 {
    param(
        [Parameter(Mandatory = $true)]
        [string]$M3u8Url,

        [Parameter(Mandatory = $true)]
        [string]$OutputPath,

        [Parameter(Mandatory = $true)]
        [hashtable]$Headers,

        [string]$RefererUrl = '',

        [int]$ParallelLimit = 5,

        [bool]$KeepTempDir = $true,

        [switch]$PreferirWebClient,

        [switch]$UsarConcatDemuxer,

        [switch]$AacAdtstoAsc,

        [switch]$FastStart
    )

    $tempSegmentsDir = $null

    try {
        if ([string]::IsNullOrWhiteSpace($M3u8Url) -or $M3u8Url -eq 'manual') {
            Write-Log -Level Error -Message 'URL m3u8 não disponível automaticamente.'
            return $false
        }

        Write-Log -Level Debug -Message "Baixando m3u8: $M3u8Url"

        $headersM3u8 = @{}
        foreach ($key in $Headers.Keys) { $headersM3u8[$key] = $Headers[$key] }
        if (-not [string]::IsNullOrWhiteSpace($RefererUrl)) {
            $headersM3u8['Referer'] = $RefererUrl
        }

        $tempM3u8 = $null
        $m3u8Content = $null

        if ($PreferirWebClient) {
            [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
            $webClient = New-Object System.Net.WebClient
            try {
                foreach ($key in $headersM3u8.Keys) {
                    if ($key -eq 'Accept-Encoding' -or $key -eq 'Connection') { continue }
                    try { $webClient.Headers.Add($key, [string]$headersM3u8[$key]) } catch { }
                }
                $m3u8Content = $webClient.DownloadString($M3u8Url)
            }
            catch {
                Write-Log -Level Debug -Message "WebClient falhou para $M3u8Url ($($_.Exception.Message)); tentando curl..."
            }
            finally {
                $webClient.Dispose()
            }
        }

        if ([string]::IsNullOrEmpty($m3u8Content)) {
            $tempM3u8 = Invoke-CurlToTempFile -Url $M3u8Url -Headers $headersM3u8 -Suffix '.m3u8' -TimeoutSec 30
            if ([string]::IsNullOrEmpty($tempM3u8)) {
                Write-Log -Level Info -Message "Falha ao baixar arquivo m3u8: $M3u8Url"
                return $false
            }
            try {
                $m3u8Content = Get-Content -LiteralPath $tempM3u8 -Raw -Encoding UTF8
            }
            finally {
                Remove-Item -LiteralPath $tempM3u8 -Force -ErrorAction SilentlyContinue
            }
        }

        $normalizedContent = $m3u8Content -replace "`r`n", "`n" -replace "`r", "`n"

        # Valida que a resposta é uma playlist HLS real (evita tratar HTML/erro 520 como segmentos)
        $conteudoTrim = $normalizedContent.TrimStart()
        if ($conteudoTrim -notmatch '(?m)^#EXTM3U\b') {
            $amostra = ($conteudoTrim -replace '\s+', ' ')
            if ($amostra.Length -gt 160) { $amostra = $amostra.Substring(0, 160) + '...' }
            Write-Log -Level Info -Message "Resposta não é playlist m3u8 válida (possível stream indisponível/erro do CDN): $M3u8Url"
            Write-Log -Level Debug -Message "Amostra da resposta m3u8 inválida: $amostra"
            return $false
        }

        $segmentLines = @()
        foreach ($linha in ($normalizedContent -split "`n")) {
            $trimmed = $linha.Trim()
            if ($trimmed -and -not $trimmed.StartsWith('#')) {
                $segmentLines += $trimmed
            }
        }

        if ($segmentLines.Count -eq 0) {
            Write-Log -Level Info -Message "Nenhum segmento encontrado no m3u8: $M3u8Url"
            return $false
        }

        Write-Log -Level Info -Message "Encontrados $($segmentLines.Count) segmentos em $M3u8Url"

        $tempSegmentsDir = Get-CaminhoDiretorioTemporario -CaminhoArquivo $OutputPath
        [void](Criar-Diretorio -Caminho $tempSegmentsDir)
        Write-Log -Level Debug -Message "Diretório temporário dos segmentos: $tempSegmentsDir"

        $baseUrl = (($M3u8Url -split '\?')[0]) -replace '/index\.m3u8$', ''

        $resultado = Download-SegmentosEmParalelo -SegmentLines $segmentLines -BaseUrl $baseUrl `
            -DiretorioTemporario $tempSegmentsDir -Headers $headersM3u8 `
            -CurlPath $CurlExe -ParallelLimit $ParallelLimit

        if ($resultado.Sucesso -eq 0) {
            Write-Log -Level Info -Message 'Nenhum segmento foi baixado com sucesso.'
            return $false
        }
        if ($resultado.Sucesso -ne $resultado.Total) {
            Write-Log -Level Warn -Message "Baixados $($resultado.Sucesso) de $($resultado.Total) segmentos (alguns falharam)."
        }
        else {
            Write-Log -Level Info -Message "Baixados $($resultado.Sucesso) de $($resultado.Total) segmentos."
        }

        $ok = Invoke-FfmpegConcat -InputPaths $resultado.CaminhosOrdenados -OutputPath $OutputPath `
            -UsarConcatDemuxer:$UsarConcatDemuxer -AacAdtstoAsc:$AacAdtstoAsc -FastStart:$FastStart

        if ($ok) {
            $tamanho = [math]::Round(((Get-Item -LiteralPath $OutputPath).Length / 1MB), 2)
            Write-Log -Level Info -Message "Download concluído: $OutputPath ($tamanho MB)"
        }
        return $ok
    }
    catch {
        Write-Log -Level Info -Message "Erro ao processar m3u8 ($M3u8Url): $_"
        return $false
    }
    finally {
        # Por padrão (-KeepTempDir $true) a pasta <Episode>-TEMP permanece (MEMORY.md).
        if (-not $KeepTempDir -and -not [string]::IsNullOrEmpty($tempSegmentsDir) -and (Test-Path -LiteralPath $tempSegmentsDir -PathType Container)) {
            Remove-Item -LiteralPath $tempSegmentsDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

# ==============================================================================
# FUNÇÕES COMUNS - Etapa 20: extrator genérico de Player Blogspot/Blogger
# ==============================================================================
# Contrato reutilizável por qualquer site (sem dependência de host específico):
#   - Entrada aceita: URL de post Blogspot/Blogger, URL de iframe com segmento
#     base64 que codifica a URL do blog (ex.: .../aHR0cHM6Ly9.../5/bg.mp4?p=2),
#     ou diretamente um token https://<subdominio>.blogger.com/video.g?token=...
#   - Posts com vários vídeos: seleção por rótulo "EpNN"/"Episódio N" ou,
#     na ausência de rótulo, pelo índice 1-based informado em -Episode.
#   - Saída normalizada: { Tipo = 'Direct'; Url; Itag; Qualidade } ou $null.
#   - Seleção de qualidade dinâmica por itags + $QualityRank (mesma regra do
#     AnimesOnlineCC), reaproveitando ConvertFrom-UnicodeEscape/HtmlEntities.

# Mapa de prioridade de qualidade (menor número = maior prioridade)
function Get-BloggerQualityRank {
    return @{
        '138' = 1;  '137' = 2;  '136' = 3;  '22'  = 4;
        '135' = 5;  '59'  = 6;  '35'  = 7;  '134' = 8;
        '18'  = 9;  '34'  = 10; '43'  = 11; '133' = 12;
        '5'   = 13; '36'  = 14; '17'  = 15; '160' = 16
    }
}

function Get-BloggerQualidadeLabel {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Itag
    )

    $qualidade = switch ($Itag) {
        '138' { '4K (2160p) MP4' }
        '137' { '1080p MP4' }
        '136' { '720p MP4 (DASH)' }
        '22'  { '720p MP4' }
        '135' { '480p MP4 (DASH)' }
        '59'  { '480p MP4' }
        '35'  { '480p FLV' }
        '134' { '360p MP4 (DASH)' }
        '18'  { '360p MP4' }
        '34'  { '360p FLV' }
        '43'  { '360p WebM' }
        '133' { '240p MP4 (DASH)' }
        '5'   { '240p FLV' }
        '36'  { '240p 3GP' }
        '17'  { '144p 3GP' }
        '160' { '144p MP4 (DASH)' }
        default { "itag $Itag" }
    }
    return $qualidade
}

# Se algum segmento do caminho for uma URL http(s) codificada em base64/base64url,
# devolve a URL decodificada; caso contrário devolve a entrada inalterada.
function ConvertFrom-BlogspotEncodedUrl {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Url
    )

    $semQuery = ($Url.Trim() -split '[?#]')[0]
    foreach ($segmento in ($semQuery -split '/')) {
        if ($segmento -notmatch '^[A-Za-z0-9_\-=+]{16,}$') { continue }
        $base64 = $segmento.Replace('-', '+').Replace('_', '/')
        switch ($base64.Length % 4) {
            2 { $base64 += '==' }
            3 { $base64 += '=' }
        }
        try {
            $decodificado = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($base64))
            if ($decodificado -match '^https?://') { return $decodificado.Trim() }
        }
        catch {
            # Segmento não é base64 válido; tenta o próximo
        }
    }
    return $Url.Trim()
}

# Varre iframes de um HTML e devolve as URLs Blogspot/Blogger (inclusive as
# codificadas em base64 no caminho), sem duplicatas.
function Get-BlogspotUrlsFromHtml {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Html
    )

    $htmlDecodificado = ConvertFrom-HtmlEntities -InputString $Html
    $encontradas = @()

    $iframes = [regex]::Matches($htmlDecodificado, '(?is)<iframe[^>]*?\bsrc=["'']([^"'']+)["'']')
    foreach ($iframe in $iframes) {
        $src = $iframe.Groups[1].Value.Trim()
        if ($src -match '^//') { $src = "https:$src" }
        if (-not ($src -match '^https?://')) { continue }

        $resolvida = ConvertFrom-BlogspotEncodedUrl -Url $src
        if ($resolvida -match '(?i)(?:blogspot\.com|blogger\.com)') {
            $encontradas += $resolvida
        }
    }

    return @($encontradas | Select-Object -Unique)
}

# Devolve a URL do token blogger.com/video.g?token=... de um post Blogspot,
# selecionando pelo rótulo do episódio ("EpNN"/"Episódio N") ou pelo índice.
function Get-BlogspotVideoTokenUrl {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Html,

        [int]$Episode = 0
    )

    $htmlDecodificado = [System.Net.WebUtility]::HtmlDecode($Html)
    $pattern = '(?is)(?<pre>.*?)<iframe[^>]*?\bsrc=["''](?<src>https?://[^"'']*blogger\.com/video\.g\?token=[^"'']+)["'']'
    $matches = @([regex]::Matches($htmlDecodificado, $pattern))
    if ($matches.Count -eq 0) { return $null }
    if ($Episode -le 0) { return (ConvertFrom-HtmlEntities -InputString $matches[0].Groups['src'].Value) }

    $itens = @()
    $ordem = 0
    foreach ($m in $matches) {
        $ordem++
        $textoAnterior = ($m.Groups['pre'].Value -replace '<[^>]+>', ' ' -replace '\s+', ' ').Trim()
        $epMatch = [regex]::Matches($textoAnterior, '(?i)(?:Ep|Epis[oó]dio)\s*0*(\d+)') | Select-Object -Last 1
        $numeroEpisode = if ($null -ne $epMatch -and $epMatch.Success) { [int]$epMatch.Groups[1].Value } else { 0 }
        $itens += [pscustomobject]@{
            Ordem    = $ordem
            Episode = $numeroEpisode
            Url      = (ConvertFrom-HtmlEntities -InputString $m.Groups['src'].Value)
        }
    }

    $porRotulo = @($itens | Where-Object { $_.Episode -eq $Episode })
    if ($porRotulo.Count -gt 0) { return $porRotulo[0].Url }

    $porOrdem = @($itens | Where-Object { $_.Ordem -eq $Episode })
    if ($porOrdem.Count -gt 0) { return $porOrdem[0].Url }

    return $null
}

# Extrator genérico: do post/token Blogspot/Blogger ao melhor link direto de vídeo.
# -Headers: hashtable opcional (padrão: User-Agent do Firefox + Accept).
# -Episode: 1-based, usado para escolher o vídeo correto em posts com vários iframes.
function Get-BloggerVideoLink {
    param(
        [Parameter(Mandatory = $true)]
        [string]$BloggerOrBlogspotUrl,

        [hashtable]$Headers,

        [int]$Episode = 0,

        [string]$Referer = ''
    )

    try {
        $ua = if (-not [string]::IsNullOrWhiteSpace($script:FirefoxUserAgent)) { $script:FirefoxUserAgent } else { 'Mozilla/5.0' }
        if ($null -eq $Headers -or $Headers.Count -eq 0) {
            $Headers = @{ 'User-Agent' = $ua; 'Accept' = 'application/json, text/plain, */*' }
        }
        $headersRequisicao = @{}
        foreach ($chave in $Headers.Keys) { $headersRequisicao[$chave] = $Headers[$chave] }
        if (-not [string]::IsNullOrWhiteSpace($Referer) -and -not $headersRequisicao.ContainsKey('Referer')) {
            $headersRequisicao['Referer'] = $Referer
        }

        $urlResolvida = ConvertFrom-BlogspotEncodedUrl -Url $BloggerOrBlogspotUrl
        $tokenUrl = $null

        if ($urlResolvida -match '(?i)blogger\.com/video\.g\?token=') {
            $tokenUrl = $urlResolvida
        }
        elseif ($urlResolvida -match '(?i)(?:blogspot\.com|blogger\.com)') {
            Write-Log -Level Debug -Message "Blogger/Blogspot: lendo post de vídeos: $urlResolvida"
            $respostaPost = Invoke-WebRequest -Uri $urlResolvida -Headers $headersRequisicao -UseBasicParsing
            $tokenUrl = Get-BlogspotVideoTokenUrl -Html $respostaPost.Content -Episode $Episode
            if ([string]::IsNullOrWhiteSpace($tokenUrl)) {
                Write-Log -Level Warn -Message "Blogger/Blogspot: nenhum iframe de vídeo encontrado no post (episódio $Episode): $urlResolvida"
                return $null
            }
        }
        else {
            Write-Log -Level Warn -Message "Blogger/Blogspot: URL não reconhecida como post ou token: $urlResolvida"
            return $null
        }

        Write-Log -Level Debug -Message "Blogger/Blogspot: token de vídeo: $tokenUrl"
        $respostaToken = Invoke-WebRequest -Uri $tokenUrl -Headers $headersRequisicao -UseBasicParsing
        $conteudoDecodificado = ConvertFrom-HtmlEntities -InputString (ConvertFrom-UnicodeEscape -InputString $respostaToken.Content)

        $itagsDisponiveis = @()
        foreach ($m in [regex]::Matches($conteudoDecodificado, '&itag=(\d+)')) {
            $itagVal = $m.Groups[1].Value
            if ($itagsDisponiveis -notcontains $itagVal) { $itagsDisponiveis += $itagVal }
        }
        if ($itagsDisponiveis.Count -eq 0) {
            Write-Log -Level Warn -Message 'Blogger/Blogspot: nenhum itag de vídeo encontrado na resposta do token.'
            return $null
        }

        $qualityRank = Get-BloggerQualityRank
        $itagsOrdenados = @($itagsDisponiveis | Sort-Object {
            if ($qualityRank.ContainsKey($_)) { $qualityRank[$_] } else { 999 - [int]$_ }
        })

        # Isola cada URL candidata (delimitada por aspas/espaço/escape) antes de
        # filtrar pelo itag, evitando capturar trechos entre URLs consecutivas.
        $urlsVideoplayback = @(
            [regex]::Matches($conteudoDecodificado, 'https://[^"''\s\\<>\[\]]*googlevideo\.com/videoplayback\?[^"''\s\\<>\[\]]*') |
                ForEach-Object { $_.Groups[0].Value }
        )

        foreach ($itag in $itagsOrdenados) {
            $padraoItag = '[?&]itag=' + $itag + '(?![0-9])'
            $videoUrl = @($urlsVideoplayback | Where-Object { $_ -match $padraoItag } | Select-Object -First 1)
            if ($videoUrl.Count -gt 0) {
                $qualidade = Get-BloggerQualidadeLabel -Itag $itag
                Write-Log -Level Debug -Message "Blogger/Blogspot: qualidade selecionada: $qualidade (itag $itag)"
                return [pscustomobject]@{
                    Tipo      = 'Direct'
                    Url       = $videoUrl[0]
                    Itag      = $itag
                    Qualidade = $qualidade
                }
            }
        }

        Write-Log -Level Warn -Message 'Blogger/Blogspot: nenhuma URL googlevideo.com encontrada para os itags disponíveis.'
        return $null
    }
    catch {
        Write-Log -Level Error -Message "Blogger/Blogspot: erro ao extrair vídeo de $BloggerOrBlogspotUrl : $_"
        return $null
    }
}
