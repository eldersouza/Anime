# PowerShell Script 5.1 - Download de Vídeos de Aulas
# Fukigen na Mononokean - Temporadas 1 e 2 (vídeos aulas)
#
# Este script:
# 1. Cria pastas para cada temporada (Temporada 1 e Temporada 2)
# 2. Extrai os links de vídeo mais altas qualidades disponíveis
# 3. Faz o download dos vídeos
# 4. Nomeia como S01E01.mp4, S01E02.mp4, etc.
#
# Requisitos: PowerShell 5.1

# User-Agent do Firefox (versão 130 em 2024)
$FirefoxUserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:130.0) Gecko/20100101 Firefox/130.0"

# URLs dos episódios - Temporada 1 (13 episódios)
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

# URLs dos episódios - Temporada 2 (13 episódios)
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

# Função para decodificar sequências de escape Unicode (\u003d, \u0026, etc.)
function ConvertFrom-UnicodeEscape {
    param([string]$InputString)

    $result = $InputString
    # \u003d = =
    $result = $result -replace '\\u003d', '='
    # \u0026 = &
    $result = $result -replace '\\u0026', '&'
    # \u0027 = '
    $result = $result -replace '\\u0027', "'"
    # \" = "
    $result = $result -replace '\\"', '"'
    # \\ = \
    $result = $result -replace '\\\\', '\'

    return $result
}

# Função para decodificar entidades HTML (&quot;, &amp;, etc.)
function ConvertFrom-HtmlEntities {
    param([string]$InputString)

    $result = $InputString
    # &quot; = "
    $result = $result -replace '&quot;', '"'
    # &amp; = &
    $result = $result -replace '&amp;', '&'
    # &#39; = '
    $result = $result -replace '&#39;', "'"
    # &lt; = <
    $result = $result -replace '&lt;', '<'
    # &gt; = >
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

        # Cabeçalhos com User-Agent Firefox
        $Headers = @{
            "User-Agent" = $FirefoxUserAgent
            "Accept" = "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8"
            "Accept-Language" = "pt-BR,pt;q=0.9,en-US;q=0.8,en;q=0.7"
        }

        # Baixar a página do episódio
        $WebRequest = Invoke-WebRequest -Uri $EpisodePageUrl -Headers $Headers -UseBasicParsing

        # Procurar pelo iframe do Blogger que contém o vídeo
        $IframeMatch = [regex]::Match($WebRequest.Content, 'src="https://www\.blogger\.com/video\.g\?token=([^"&]+)"')
        if (-not $IframeMatch.Success) {
            Write-Warning "Iframe do Blogger não encontrado em: $EpisodePageUrl"
            return $null
        }

        $VideoTokenUrl = "https://www.blogger.com/video.g?token=" + $IframeMatch.Groups[1].Value

        Write-Host "    Token de vídeo encontrado, obtendo stream..." -ForegroundColor Gray

        # Cabeçalhos para a requisição do Blogger
        $BloggerHeaders = @{
            "User-Agent" = $FirefoxUserAgent
            "Accept" = "application/json, text/plain, */*"
        }

        # Baixar o conteúdo do Blogger (contém as URLs de vídeo)
        $BloggerResponse = Invoke-WebRequest -Uri $VideoTokenUrl -Headers $BloggerHeaders -UseBasicParsing

        $VideoContent = $BloggerResponse.Content

        # Decodificar sequências de escape Unicode e entidades HTML
        $DecodedContent = ConvertFrom-UnicodeEscape -InputString $VideoContent
        $DecodedContent = ConvertFrom-HtmlEntities -InputString $DecodedContent

        # Ordem de preferência de qualidade (itag):
        # 18 = 360p MP4 (melhor qualidade disponível)
        # 34 = 360p FLV
        # 5  = 240p FLV
        $PreferredItags = @(18, 34, 5)

        foreach ($itag in $PreferredItags) {
            # Procurar por URL do googlevideo.com contendo videoplayback e este itag
            # Após decodificação HTML, as URLs são delimitadas por aspas "
            $pattern = 'https://[^"]*googlevideo\.com/videoplayback\?[^"]*&itag=' + $itag + '[^"]*'
            $urlMatch = [regex]::Match($DecodedContent, $pattern)

            if ($urlMatch.Success) {
                $VideoUrl = $urlMatch.Groups[0].Value

                # Limpar possíveis caracteres finais indesejados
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

# Função para download do vídeo usando Invoke-WebRequest (PowerShell nativo)
function Download-Video {
    param(
        [string]$VideoUrl,
        [string]$OutputPath
    )

    try {
        Write-Host "  Baixando vídeo..." -ForegroundColor Yellow
        Write-Host "  URL: $VideoUrl" -ForegroundColor Gray

        # Cabeçalhos com User-Agent Firefox
        $Headers = @{
            "User-Agent" = $FirefoxUserAgent
            "Accept" = "*/*"
            "Accept-Language" = "pt-BR,pt;q=0.9,en-US;q=0.8,en;q=0.7"
        }

        # Faz o download seguindo redirecionamentos
        Invoke-WebRequest -Uri $VideoUrl -Headers $Headers -OutFile $OutputPath

        if (Test-Path $OutputPath) {
            $fileSizeMB = [math]::Round(((Get-Item $OutputPath).Length / 1MB), 2)
            Write-Host "  Download concluído: $OutputPath" -ForegroundColor Green
            Write-Host "  Tamanho: $fileSizeMB MB" -ForegroundColor Gray
            return $true
        }
        else {
            Write-Error "Falha no download: arquivo não foi criado."
            return $false
        }
    }
    catch {
        Write-Error "Erro no download: $_"
        return $false
    }
}

# ==============================================================================
# EXECUÇÃO PRINCIPAL
# ==============================================================================

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  Script de Download - Fukigen na Mononokean" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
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