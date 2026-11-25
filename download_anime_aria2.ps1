# PowerShell Script 5.1 - Download de Vídeos de Aulas (aria2c Multi-threaded)
# Fukigen na Mononokean - Temporadas 1 e 2 (vídeos aulas)
#
# Este script:
# 1. Cria pastas para cada temporada (Temporada 1 e Temporada 2)
# 2. Extrai os links de vídeo mais altas qualidades disponíveis
# 3. Faz download usando aria2c (multi-threaded, ~3-5x mais rápido)
# 4. Nomeia como S01E01.mp4, S01E02.mp4, etc.
#
# Requisitos: PowerShell 5.1, aria2c (opcional - script funciona sem ele)
#
# Instalar aria2c:
#   choco install aria2
#   scoop install aria2
#
# Ou baixar em: https://github.com/aria2/aria2/releases

# Parâmetros configuráveis (pode ser ignorado se for executado sem parâmetros)
param(
    [int]$ConnectionsPerServer = 5,    # Conexões paralelas por URL
    [int]$MaxOverallConnections = 10,  # Máximo total de conexões
    [int]$ChunkSize = 1048576,         # Tamanho do chunk (1MB)
    [switch]$UseAria2c = $true         # Usar aria2c se disponível
)

# Valores padrão se parâmetros não forem passados
if (-not $ConnectionsPerServer) { $ConnectionsPerServer = 5 }
if (-not $MaxOverallConnections) { $MaxOverallConnections = 10 }
if (-not $ChunkSize) { $ChunkSize = 1048576 }
if (-not $UseAria2c) { $UseAria2c = $true }

# User-Agent do Firefox (versão 130 em 2024)
$FirefoxUserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:130.0) Gecko/20100101 Firefox/130.0"

# URLs dos episódios - Temporada 1 (13 episódios - Matemática)
$Season1Urls = @(
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-episodio-1/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-episodio-2/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-episodio-3/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-episodio-4/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-episodio-5/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-episodio-6/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-episodio-7/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-episodio-8/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-episodio-9/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-episodio-10/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-episodio-11/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-episodio-12/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-episodio-13/"
)

# URLs dos episódios - Temporada 2 (13 episódios - Português)
$Season2Urls = @(
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-tsuzuki-episodio-1/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-tsuzuki-episodio-2/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-tsuzuki-episodio-3/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-tsuzuki-episodio-4/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-tsuzuki-episodio-5/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-tsuzuki-episodio-6/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-tsuzuki-episodio-7/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-tsuzuki-episodio-8/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-tsuzuki-episodio-9/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-tsuzuki-episodio-10/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-tsuzuki-episodio-11/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-tsuzuki-episodio-12/",
    "https://animesonlinecc.to/episodio/fukigen-na-mononokean-tsuzuki-episodio-13/"
)

# Função para obter o caminho completo do aria2c (incluindo caminhos do Chocolatey)
function Get-Aria2cPath {
    try {
        $cmd = Get-Command aria2c -ErrorAction Stop
        return $cmd.Source
    } catch {
        # Verificar caminhos comuns do Chocolatey (às vezes não estão no PATH da sessão)
        $chocolateyPaths = @(
            "C:\ProgramData\chocolatey\bin\aria2c.exe",
            "C:\ProgramData\chocolatey\lib\aria2\tools\aria2-*-win-64bit-build1\aria2c.exe"
        )
        foreach ($path in $chocolateyPaths) {
            $matches = Get-Item $path -ErrorAction SilentlyContinue
            if ($matches) {
                return $matches.FullName
            }
        }
        return $null
    }
}

# Função para verificar se aria2c está disponível
function Test-Aria2cAvailable {
    $path = Get-Aria2cPath
    return ($path -ne $null)
}

# Função para decodificar sequências de escape Unicode
function ConvertFrom-UnicodeEscape {
    param([string]$InputString)

    $result = $InputString
    $result = $result -replace '\\u003d', '='
    $result = $result -replace '\\u0026', '&'
    $result = $result -replace '\\u0027', "'"
    $result = $result -replace '\\"', '"'
    $result = $result -replace '\\\\', '\'

    return $result
}

# Função para decodificar entidades HTML
function ConvertFrom-HtmlEntities {
    param([string]$InputString)

    $result = $InputString
    $result = $result -replace '&quot;', '"'
    $result = $result -replace '&amp;', '&'
    $result = $result -replace '&#39;', "'"
    $result = $result -replace '&lt;', '<'
    $result = $result -replace '&gt;', '>'

    return $result
}

# Função para extrair o link de vídeo mais alta qualidade do iframe do Blogger
function Get-HighestQualityVideoLink {
    param(
        [string]$EpisodePageUrl
    )

    try {
        Write-Host "    Buscando conteúdo do episódio..." -ForegroundColor Gray

        $Headers = @{
            "User-Agent" = $FirefoxUserAgent
            "Accept" = "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8"
            "Accept-Language" = "pt-BR,pt;q=0.9,en-US;q=0.8,en;q=0.7"
        }

        $WebRequest = Invoke-WebRequest -Uri $EpisodePageUrl -Headers $Headers -UseBasicParsing

        $IframeMatch = [regex]::Match($WebRequest.Content, 'src="https://www\.blogger\.com/video\.g\?token=([^"&]+)"')
        if (-not $IframeMatch.Success) {
            Write-Warning "Iframe do Blogger não encontrado em: $EpisodePageUrl"
            return $null
        }

        $VideoTokenUrl = "https://www.blogger.com/video.g?token=" + $IframeMatch.Groups[1].Value

        Write-Host "    Token de vídeo encontrado, obtendo stream..." -ForegroundColor Gray

        $BloggerHeaders = @{
            "User-Agent" = $FirefoxUserAgent
            "Accept" = "application/json, text/plain, */*"
        }

        $BloggerResponse = Invoke-WebRequest -Uri $VideoTokenUrl -Headers $BloggerHeaders -UseBasicParsing

        $VideoContent = $BloggerResponse.Content

        $DecodedContent = ConvertFrom-UnicodeEscape -InputString $VideoContent
        $DecodedContent = ConvertFrom-HtmlEntities -InputString $DecodedContent

        $PreferredItags = @(18, 34, 5)

        foreach ($itag in $PreferredItags) {
            $pattern = 'https://[^"]*googlevideo\.com/videoplayback\?[^"]*&itag=' + $itag + '[^"]*'
            $urlMatch = [regex]::Match($DecodedContent, $pattern)

            if ($urlMatch.Success) {
                $VideoUrl = $urlMatch.Groups[0].Value
                $VideoUrl = $VideoUrl.TrimEnd('"', ',', ']', '}', ' ')

                $qualityLabel = switch ($itag) {
                    18 { "360p MP4" }
                    34 { "360p FLV" }
                    5  { "240p FLV" }
                    default { "itag $itag" }
                }

                Write-Host "    Encontrada qualidade: $qualityLabel (itag $itag)" -ForegroundColor Green
                return $VideoUrl
            }
        }

        Write-Warning "Não foi possível encontrar vídeo para: $EpisodePageUrl"
        return $null
    }
    catch {
        Write-Error "Erro ao processar $EpisodePageUrl : $_"
        return $null
    }
}

# Função para download usando aria2c (multi-threaded)
function Download-Video-Aria2c {
    param(
        [string]$VideoUrl,
        [string]$OutputPath
    )

    try {
        Write-Host "  Baixando vídeo (aria2c multi-threaded)..." -ForegroundColor Yellow

        # Construir argumentos do aria2c
        # -x: conexões por servidor
        # -j: jobs paralelos
        # -k: tamanho do chunk
        # --user-agent: user agent
        # -o: arquivo de saída
        $aria2cPath = Get-Aria2cPath
        if (-not $aria2cPath) {
            Write-Error "  aria2c não encontrado."
            return $false
        }

        $arguments = @(
            "-x", $ConnectionsPerServer.ToString(),
            "-j", "3",  # 3 downloads paralelos (uma temporada de cada vez)
            "-k", "$ChunkSize",
            "--user-agent=`"$FirefoxUserAgent`"",
            "-o", "`"$OutputPath`"",
            $VideoUrl
        )

        $startParams = @{
            FilePath = $aria2cPath
            ArgumentList = $arguments
            NoNewWindow = $true
            Wait = $true
        }

        $process = Start-Process @startParams -PassThru

        if ($process.ExitCode -eq 0) {
            if (Test-Path $OutputPath) {
                $fileSize = [math]::Round(((Get-Item $OutputPath).Length / 1MB), 2)
                Write-Host "  Download concluído: $OutputPath" -ForegroundColor Green
                Write-Host "  Tamanho: $fileSize MB" -ForegroundColor Gray
                return $true
            }
        }

        Write-Error "  Falha no download aria2c. Código: $($process.ExitCode)"
        return $false
    }
    catch {
        Write-Error "  Erro no download aria2c: $_"
        return $false
    }
}

# Função para download direto usando Invoke-WebRequest (fallback)
function Download-Video-PowerShell {
    param(
        [string]$VideoUrl,
        [string]$OutputPath
    )

    try {
        Write-Host "  Baixando vídeo (PowerShell)..." -ForegroundColor Yellow
        Write-Host "  URL: $VideoUrl" -ForegroundColor Gray

        $Headers = @{
            "User-Agent" = $FirefoxUserAgent
            "Accept" = "*/*"
            "Accept-Language" = "pt-BR,pt;q=0.9,en-US;q=0.8,en;q=0.7"
        }

        Invoke-WebRequest -Uri $VideoUrl -Headers $Headers -OutFile $OutputPath

        if (Test-Path $OutputPath) {
            $fileSize = [math]::Round(((Get-Item $OutputPath).Length / 1MB), 2)
            Write-Host "  Download concluído: $OutputPath" -ForegroundColor Green
            Write-Host "  Tamanho: $fileSize MB" -ForegroundColor Gray
            return $true
        }
        else {
            Write-Error "  Falha no download: arquivo não foi criado."
            return $false
        }
    }
    catch {
        Write-Error "  Erro no download: $_"
        return $false
    }
}

# Função principal de download (usa aria2c se disponível)
function Download-Video {
    param(
        [string]$VideoUrl,
        [string]$OutputPath
    )

    if ($UseAria2c -and (Test-Aria2cAvailable)) {
        return Download-Video-Aria2c -VideoUrl $VideoUrl -OutputPath $OutputPath
    }
    else {
        if ($UseAria2c) {
            Write-Warning "aria2c não encontrado, usando download PowerShell simples..."
            Write-Warning "Para melhorar velocidade, instale: choco install aria2"
        }
        return Download-Video-PowerShell -VideoUrl $VideoUrl -OutputPath $OutputPath
    }
}

# ==============================================================================
# EXECUÇÃO PRINCIPAL
# ==============================================================================

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  Script de Download - Fukigen na Mononokean (aria2c)" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

# Verificar aria2c
$hasAria2c = Test-Aria2cAvailable
if ($hasAria2c) {
    Write-Host "aria2c encontrado - download multi-threaded HABILITADO" -ForegroundColor Green
}
else {
    Write-Host "aria2c NÃO encontrado - usando download sequencial do PowerShell" -ForegroundColor Yellow
    Write-Host "Instale para melhorar velocidade: choco install aria2" -ForegroundColor Gray
}
Write-Host ""

# Configuração
Write-Host "Configurações:" -ForegroundColor Cyan
Write-Host "  Conexões por servidor: $ConnectionsPerServer" -ForegroundColor Gray
Write-Host "  Chunk size: $([math]::Round($ChunkSize / 1MB, 0)) MB" -ForegroundColor Gray
Write-Host ""

# Criar pastas das temporadas
$Season1Dir = "Temporada 1"
$Season2Dir = "Temporada 2"

if (-not (Test-Path $Season1Dir)) {
    New-Item -ItemType Directory -Path $Season1Dir -Force | Out-Null
    Write-Host "Criada pasta: $Season1Dir" -ForegroundColor Green
}

if (-not (Test-Path $Season2Dir)) {
    New-Item -ItemType Directory -Path $Season2Dir -Force | Out-Null
    Write-Host "Criada pasta: $Season2Dir" -ForegroundColor Green
}

Write-Host ""
Write-Host "Iniciando download da Temporada 1 (Episódios 1-13)..." -ForegroundColor Cyan
Write-Host "Observação: Estes são vídeos aulas de Matemática" -ForegroundColor Gray

# Baixar Temporada 1
for ($i = 0; $i -lt $Season1Urls.Count; $i++) {
    $seasonNum = "01"
    $episodeNum = "{0:D2}" -f ($i + 1)
    $filename = "S${seasonNum}E${episodeNum}.mp4"
    $filepath = Join-Path $Season1Dir $filename

    Write-Host ""
    Write-Host "Episódio $($i + 1)/13 - $filename" -ForegroundColor White

    $videoUrl = Get-HighestQualityVideoLink -EpisodePageUrl $Season1Urls[$i]

    if ($videoUrl) {
        if (Test-Path $filepath) {
            Write-Host "  Arquivo já existe, pulando..." -ForegroundColor Gray
        }
        else {
            $success = Download-Video -VideoUrl $videoUrl -OutputPath $filepath
            if (-not $success) {
                Write-Warning "Falha ao baixar episódio $($i + 1)"
            }
        }
    }
    else {
        Write-Warning "Não foi possível obter URL do vídeo para o episódio $($i + 1)"
    }
}

Write-Host ""
Write-Host "Iniciando download da Temporada 2 (Episódios 1-13)..." -ForegroundColor Cyan
Write-Host "Observação: Estes são vídeos aulas de Português" -ForegroundColor Gray

# Baixar Temporada 2
for ($i = 0; $i -lt $Season2Urls.Count; $i++) {
    $seasonNum = "02"
    $episodeNum = "{0:D2}" -f ($i + 1)
    $filename = "S${seasonNum}E${episodeNum}.mp4"
    $filepath = Join-Path $Season2Dir $filename

    Write-Host ""
    Write-Host "Episódio $($i + 1)/13 - $filename" -ForegroundColor White

    $videoUrl = Get-HighestQualityVideoLink -EpisodePageUrl $Season2Urls[$i]

    if ($videoUrl) {
        if (Test-Path $filepath) {
            Write-Host "  Arquivo já existe, pulando..." -ForegroundColor Gray
        }
        else {
            $success = Download-Video -VideoUrl $videoUrl -OutputPath $filepath
            if (-not $success) {
                Write-Warning "Falha ao baixar episódio $($i + 1)"
            }
        }
    }
    else {
        Write-Warning "Não foi possível obter URL do vídeo para o episódio $($i + 1)"
    }
}

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  Download concluído!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Verifique as pastas 'Temporada 1' e 'Temporada 2' para os arquivos baixados." -ForegroundColor Yellow