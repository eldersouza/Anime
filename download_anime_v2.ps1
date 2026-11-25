# PowerShell Script 5.1 - Download de Vídeos de Aulas (V2 - Download Paralelo)
# Fukigen na Mononokean - Temporadas 1 e 2 (vídeos aulas)
#
# Este script:
# 1. Cria pastas para cada temporada (Temporada 1 e Temporada 2)
# 2. Extrai os links de vídeo mais altas qualidades disponíveis
# 3. Faz download paralelo de 3 streams por vídeo e concatena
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

# Número máximo de streams paralelos por download
$MaxParallelStreams = 3

# Timeout para downloads (em segundos)
$DownloadTimeout = 600

# Função para decodificar sequências de escape Unicode (\u003d, \u0026, etc.)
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

# Função para decodificar entidades HTML (&quot;, &amp;, etc.)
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

# Função para obter todos os URLs de segmentos de um vídeo (Range requests)
function Get-VideoSegmentUrls {
    param(
        [string]$VideoUrl,
        [int]$SegmentCount = 3
    )

    $headers = @{
        "User-Agent" = $FirefoxUserAgent
        "Accept" = "*/*"
    }

    try {
        # Primeiro, obter o tamanho do arquivo usando HEAD
        $headRequest = Invoke-WebRequest -Uri $VideoUrl -Headers $headers -Method HEAD
        if (-not $headRequest.Headers["Content-Length"]) {
            # Se não houver Content-Length, tentar obter do redirect
            $headRequest = Invoke-WebRequest -Uri $VideoUrl -Headers $headers -Method HEAD -MaximumRedirection 5
        }

        $fileSize = 0
        if ($headRequest.Headers["Content-Length"]) {
            $fileSize = [long]$headRequest.Headers["Content-Length"][0]
        }
        else {
            # Tentar com outra abordagem
            $response = Invoke-WebRequest -Uri $VideoUrl -Headers $headers -Method HEAD -MaximumRedirection 10
            $fileSize = $response.Headers["Content-Length"]
            if (-not $fileSize) {
                $fileSize = 0
            }
            else {
                $fileSize = [long]$fileSize
            }
        }

        if ($fileSize -le 0) {
            Write-Warning "Não foi possível determinar o tamanho do arquivo"
            return @()
        }

        Write-Host "      Tamanho do arquivo: $([math]::Round($fileSize / 1MB, 2)) MB" -ForegroundColor Gray

        # Dividir o arquivo em segmentos
        $segmentSize = [math]::Floor($fileSize / $SegmentCount)
        $urls = @()

        for ($i = 0; $i -lt $SegmentCount; $i++) {
            $startByte = $i * $segmentSize
            $endByte = if ($i -eq $SegmentCount - 1) { $fileSize - 1 } else { ($i + 1) * $segmentSize - 1 }

            $segmentUrl = "$VideoUrl"
            $headersCopy = $headers.Clone()
            $headersCopy["Range"] = "bytes=$startByte-$endByte"

            $urls += @{
                Url = $segmentUrl
                StartByte = $startByte
                EndByte = $endByte
                Headers = $headersCopy
            }
        }

        return $urls
    }
    catch {
        Write-Warning "Erro ao obter segmentos: $_"
        return @()
    }
}

# Função para download paralelo de segmentos com concatenação
function Download-VideoParallel {
    param(
        [string]$VideoUrl,
        [string]$OutputPath,
        [int]$NumStreams = 3
    )

    try {
        Write-Host "  Baixando vídeo com $NumStreams streams paralelos..." -ForegroundColor Yellow

        # Obter segmentos
        $segments = Get-VideoSegmentUrls -VideoUrl $VideoUrl -SegmentCount $NumStreams

        if ($segments.Count -eq 0) {
            Write-Warning "  Não foi possível obter segmentos, tentando download direto..."
            return Download-VideoDirect -VideoUrl $VideoUrl -OutputPath $OutputPath
        }

        # Criar diretório temporário para segmentos
        $tempDir = Join-Path $env:TEMP "anime_download_temp_" + [guid]::NewGuid().ToString()
        New-Item -ItemType Directory -Path $tempDir -Force | Out-Null

        try {
            # Download paralelo dos segmentos
            $jobs = @()

            for ($i = 0; $i -lt $segments.Count; $i++) {
                $segment = $segments[$i]
                $segmentPath = Join-Path $tempDir "segment_$i.bin"

                $job = Start-Job -ScriptBlock {
                    param($segUrl, $segHeaders, $segPath)

                    try {
                        $webClient = New-Object System.Net.WebClient
                        $webClient.Headers.Add("User-Agent", $segHeaders["User-Agent"])
                        $webClient.Headers.Add("Range", $segHeaders["Range"])

                        $webClient.DownloadFile($segUrl, $segPath)

                        return @{ Success = $true; Path = $segPath; Size = (Get-Item $segPath).Length }
                    }
                    catch {
                        return @{ Success = $false; Error = $_.Exception.Message; Path = $segPath }
                    }
                } -ArgumentList $segment.Url, $segment.Headers, $segmentPath

                $jobs += $job
            }

            # Aguardar conclusão dos jobs
            Write-Host "  Aguardando download dos segmentos..." -ForegroundColor Gray
            $results = $jobs | Wait-Job | Receive-Job

            # Verificar resultados e concatenar
            $allSuccess = $true
            $outputStream = [System.IO.File]::OpenWrite($OutputPath)

            for ($i = 0; $i -lt $results.Count; $i++) {
                $result = $results | Where-Object { $_.Path -eq (Join-Path $tempDir "segment_$i.bin") } | Select-Object -First 1

                if ($result -and $result.Success) {
                    $segmentPath = Join-Path $tempDir "segment_$i.bin"
                    $bytes = [System.IO.File]::ReadAllBytes($segmentPath)
                    $outputStream.Write($bytes, 0, $bytes.Length)
                    Write-Host "    Segmento $($i+1)/$($results.Count) baixado: $([math]::Round($bytes.Length / 1MB, 2)) MB" -ForegroundColor Green
                }
                else {
                    Write-Warning "  Falha no segmento $($i+1): $($result.Error)"
                    $allSuccess = $false
                }
            }

            $outputStream.Close()

            if ($allSuccess) {
                $fileSize = (Get-Item $OutputPath).Length / 1MB
                Write-Host "  Download concluído: $OutputPath" -ForegroundColor Green
                Write-Host "  Tamanho total: $($fileSize.ToString('F2')) MB" -ForegroundColor Gray
                return $true
            }
            else {
                Remove-Item $OutputPath -ErrorAction SilentlyContinue
                return $false
            }
        }
        finally {
            # Limpar arquivos temporários
            if (Test-Path $tempDir) {
                Remove-Item $tempDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }
    catch {
        Write-Error "  Erro no download paralelo: $_"
        return $false
    }
}

# Função auxiliar para download direto (fallback)
function Download-VideoDirect {
    param(
        [string]$VideoUrl,
        [string]$OutputPath
    )

    try {
        Write-Host "  Baixando vídeo (download direto)..." -ForegroundColor Yellow

        $Headers = @{
            "User-Agent" = $FirefoxUserAgent
            "Accept" = "*/*"
            "Accept-Language" = "pt-BR,pt;q=0.9,en-US;q=0.8,en;q=0.7"
        }

        Invoke-WebRequest -Uri $VideoUrl -Headers $Headers -OutFile $OutputPath

        if (Test-Path $OutputPath) {
            $fileSizeMB = [math]::Round(((Get-Item $OutputPath).Length / 1MB), 2)
            Write-Host "  Download concluído: $OutputPath" -ForegroundColor Green
            Write-Host "  Tamanho: $fileSizeMB MB" -ForegroundColor Gray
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

# Função principal para download de vídeo
function Download-Video {
    param(
        [string]$VideoUrl,
        [string]$OutputPath,
        [int]$NumStreams = 3
    )

    # Tentar download paralelo primeiro, fallback para direto
    $success = Download-VideoParallel -VideoUrl $VideoUrl -OutputPath $OutputPath -NumStreams $NumStreams

    if (-not $success) {
        Write-Warning "  Tentando download direto como fallback..."
        return Download-VideoDirect -VideoUrl $VideoUrl -OutputPath $OutputPath
    }

    return $success
}

# ==============================================================================
# EXECUÇÃO PRINCIPAL
# ==============================================================================

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  Script de Download - Fukigen na Mononokean (V2 - Paralelo)" -ForegroundColor Cyan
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
Write-Host "Configuração: $MaxParallelStreams streams paralelos por download" -ForegroundColor Cyan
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
            $success = Download-Video -VideoUrl $videoUrl -OutputPath $filepath -NumStreams $MaxParallelStreams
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
            $success = Download-Video -VideoUrl $videoUrl -OutputPath $filepath -NumStreams $MaxParallelStreams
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