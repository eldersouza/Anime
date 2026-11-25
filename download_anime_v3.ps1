# PowerShell Script 5.1 - Download de Vídeos de Aulas (aria2c Multi-threaded)
# Site: https://animesonlinecc.to
#
# Este script:
# 1. Instala o Chocolatey (se necessário) e o aria2c
# 2. Recebe o nome do Tema (-Tema) e a URL principal (-URL)
# 3. Cria a pasta do Tema e subpastas para cada Temporada
# 4. Descobre automaticamente as temporadas e aulas da página informada
# 5. Extrai o link de vídeo da mais alta qualidade de cada aula
# 6. Faz download usando aria2c (multi-threaded)
# 7. Nomeia como S01E01.mp4, S01E02.mp4, etc.
#
# Requisitos: PowerShell 5.1
#
# Exemplo de uso:
#   .\download_anime_v3.ps1 -Tema "fukigen na mononokean" -URL "https://animesonlinecc.to/anime/fukigen-na-mononokean/"
#
# O diretório do Tema criado NÃO será incluído no git (veja .gitignore)

# ==============================================================================
# PARÂMETROS
# ==============================================================================
param(
    [Parameter(Mandatory = $true)]
    [string]$Tema,          # Nome do diretório do tema, ex: "fukigen na mononokean"

    [Parameter(Mandatory = $true)]
    [string]$URL            # URL principal do tema, ex: https://animesonlinecc.to/anime/fukigen-na-mononokean/

)

# ==============================================================================
# CONFIGURAÇÕES
# ==============================================================================
$ConnectionsPerServer = 5   # Conexões paralelas por URL (aria2c -x)
$ChunkSize = 1048576        # Tamanho do chunk (1MB)

# User-Agent do Firefox (versão mais atual)
$FirefoxUserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:135.0) Gecko/20100101 Firefox/135.0"

# Diretório base (pasta atual do projeto)
$BaseDir = Get-Location

# Diretório do Tema (criado dentro da pasta atual)
$TemaDir = Join-Path $BaseDir $Tema

# ==============================================================================
# FUNÇÃO: Instalar Chocolatey (se não estiver instalado)
# ==============================================================================
function Instalar-Chocolatey {
    try {
        $chocoCmd = Get-Command choco -ErrorAction Stop
        Write-Host "Chocolatey já está instalado." -ForegroundColor Green
        return $true
    } catch {
        Write-Host "Chocolatey não encontrado. Instalando..." -ForegroundColor Yellow

        # Verifica se o PowerShell pode executar scripts
        $policy = Get-ExecutionPolicy -Scope CurrentUser
        if ($policy -eq "Restricted" -or $policy -eq "Undefined") {
            Write-Host "Ajustando política de execução do PowerShell para o usuário atual..." -ForegroundColor Gray
            Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned -Force
        }

        # Comando oficial de instalação do Chocolatey
        $installCmd = @"
Set-ExecutionPolicy Bypass -Scope Process -Force; [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072; iex ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))
"@

        try {
            powershell -NoProfile -ExecutionPolicy Bypass -Command $installCmd
            Write-Host "Chocolatey instalado com sucesso." -ForegroundColor Green
            return $true
        } catch {
            Write-Error "Falha ao instalar o Chocolatey: $_"
            return $false
        }
    }
}

# ==============================================================================
# FUNÇÃO: Instalar aria2c via Chocolatey
# ==============================================================================
function Instalar-Aria2c {
    try {
        $aria2cCmd = Get-Command aria2c -ErrorAction Stop
        Write-Host "aria2c já está instalado." -ForegroundColor Green
        return $true
    } catch {
        Write-Host "aria2c não encontrado. Instalando via Chocolatey..." -ForegroundColor Yellow

        try {
            choco install aria2 -y
            Write-Host "aria2c instalado com sucesso." -ForegroundColor Green
            return $true
        } catch {
            Write-Error "Falha ao instalar o aria2c: $_"
            return $false
        }
    }
}

# ==============================================================================
# FUNÇÃO: Obter caminho do aria2c (incluindo caminhos do Chocolatey)
# ==============================================================================
function Get-Aria2cPath {
    try {
        $cmd = Get-Command aria2c -ErrorAction Stop
        return $cmd.Source
    } catch {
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

# ==============================================================================
# FUNÇÃO: Verificar se aria2c está disponível
# ==============================================================================
function Test-Aria2cAvailable {
    $path = Get-Aria2cPath
    return ($path -ne $null)
}

# ==============================================================================
# FUNÇÃO: Decodificar sequências de escape Unicode
# ==============================================================================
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

# ==============================================================================
# FUNÇÃO: Decodificar entidades HTML
# ==============================================================================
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

# ==============================================================================
# FUNÇÃO: Extrair o link de vídeo mais alta qualidade do iframe do Blogger
# ==============================================================================
function Get-HighestQualityVideoLink {
    param(
        [string]$EpisodePageUrl
    )

    try {
        Write-Host "    Buscando conteúdo da aula..." -ForegroundColor Gray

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

        # ========================================================================
        # Descobrir TODOS os itags disponíveis na resposta do Blogger (dinâmico)
        # Não se limita a uma lista fixa — detecta 1080p (itag 137), 4K (itag 138), etc.
        # ========================================================================
        $AvailableItags = @()
        foreach ($m in [regex]::Matches($DecodedContent, '&itag=(\d+)')) {
            $itagVal = $m.Groups[1].Value
            if ($AvailableItags -notcontains $itagVal) {
                $AvailableItags += $itagVal
            }
        }

        if ($AvailableItags.Count -eq 0) {
            Write-Warning "Nenhum itag de vídeo encontrado na resposta do Blogger para: $EpisodePageUrl"
            return $null
        }

        # Mapa de prioridade de qualidade (menor número = maior prioridade / melhor qualidade)
        # Valores comuns do YouTube/Google Video:
        #   138 = 4K (2160p) MP4, 137 = 1080p MP4, 136 = 720p MP4 (DASH)
        #   22  = 720p MP4, 18 = 360p MP4, 34 = 360p FLV, 5 = 240p FLV
        $QualityRank = @{
            "138" = 1;  # 4K
            "137" = 2;  # 1080p
            "136" = 3;  # 720p DASH
            "22"  = 4;  # 720p MP4
            "135" = 5;  # 480p DASH
            "59"  = 6;  # 480p MP4
            "35"  = 7;  # 480p FLV
            "134" = 8;  # 360p DASH
            "18"  = 9;  # 360p MP4
            "34"  = 10; # 360p FLV
            "43"  = 11; # 360p WebM
            "133" = 12; # 240p DASH
            "5"   = 13; # 240p FLV
            "36"  = 14; # 240p 3GP
            "17"  = 15; # 144p 3GP
            "160" = 16; # 144p MP4 DASH
        }

        # Ordena itags disponíveis por qualidade (melhor primeiro)
        # Itags não mapeados ficam por último, ordenados numericamente decrescente
        $SortedItags = $AvailableItags | Sort-Object {
            if ($QualityRank.ContainsKey($_)) {
                $QualityRank[$_]
            } else {
                999 - [int]$_  # itag desconhecido: número maior = melhor tentativa
            }
        }

        $VideoUrl = $null
        $selectedItag = $null

        foreach ($itag in $SortedItags) {
            $pattern = 'https://[^"]*googlevideo\.com/videoplayback\?[^"]*&itag=' + $itag + '[^"]*'
            $urlMatch = [regex]::Match($DecodedContent, $pattern)

            if ($urlMatch.Success) {
                $VideoUrl = $urlMatch.Groups[0].Value
                $VideoUrl = $VideoUrl.TrimEnd('"', ',', ']', '}', ' ')
                $selectedItag = $itag
                break
            }
        }

        if (-not $VideoUrl) {
            Write-Warning "Não foi possível extrair URL de vídeo para nenhum itag disponível em: $EpisodePageUrl"
            return $null
        }

        # Label legível para exibição
        $qualityLabel = switch ($selectedItag) {
            "138" { "4K (2160p) MP4" }
            "137" { "1080p MP4" }
            "136" { "720p MP4 (DASH)" }
            "22"  { "720p MP4" }
            "135" { "480p MP4 (DASH)" }
            "59"  { "480p MP4" }
            "35"  { "480p FLV" }
            "134" { "360p MP4 (DASH)" }
            "18"  { "360p MP4" }
            "34"  { "360p FLV" }
            "43"  { "360p WebM" }
            "133" { "240p MP4 (DASH)" }
            "5"   { "240p FLV" }
            "36"  { "240p 3GP" }
            "17"  { "144p 3GP" }
            "160" { "144p MP4 (DASH)" }
            default { "itag $selectedItag" }
        }

        Write-Host "    Itags disponíveis: $($AvailableItags -join ', ')" -ForegroundColor Gray
        Write-Host "    Qualidade selecionada: $qualityLabel (itag $selectedItag)" -ForegroundColor Green
        return $VideoUrl
    }
    catch {
        Write-Error "Erro ao processar $EpisodePageUrl : $_"
        return $null
    }
}

# ==============================================================================
# FUNÇÃO: Download usando aria2c (multi-threaded)
# ==============================================================================
function Download-Video-Aria2c {
    param(
        [string]$VideoUrl,
        [string]$OutputPath
    )

    try {
        Write-Host "  Baixando vídeo (aria2c multi-threaded)..." -ForegroundColor Yellow

        $aria2cPath = Get-Aria2cPath
        if (-not $aria2cPath) {
            Write-Error "  aria2c não encontrado."
            return $false
        }

        $arguments = @(
            "-x", $ConnectionsPerServer.ToString(),
            "-j", "1",
            "-k", "$ChunkSize",
            "--user-agent=`"$FirefoxUserAgent`"",
            "-d", "`"$([System.IO.Path]::GetDirectoryName($OutputPath))`"",
            "-o", "`"$([System.IO.Path]::GetFileName($OutputPath))`"",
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

# ==============================================================================
# FUNÇÃO: Download direto usando Invoke-WebRequest (fallback)
# ==============================================================================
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

# ==============================================================================
# FUNÇÃO: Download principal (usa aria2c se disponível)
# ==============================================================================
function Download-Video {
    param(
        [string]$VideoUrl,
        [string]$OutputPath
    )

    if (Test-Aria2cAvailable) {
        return Download-Video-Aria2c -VideoUrl $VideoUrl -OutputPath $OutputPath
    }
    else {
        Write-Warning "aria2c não disponível, usando download PowerShell simples..."
        return Download-Video-PowerShell -VideoUrl $VideoUrl -OutputPath $OutputPath
    }
}

# ==============================================================================
# FUNÇÃO: Descobrir temporadas e episódios a partir da URL principal
# ==============================================================================
function Obter-TemporadasEAcoes {
    param(
        [string]$UrlPrincipal
    )

    try {
        Write-Host "Acessando URL principal para descobrir temporadas e aulas: $UrlPrincipal" -ForegroundColor Cyan

        $Headers = @{
            "User-Agent" = $FirefoxUserAgent
            "Accept" = "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8"
            "Accept-Language" = "pt-BR,pt;q=0.9,en-US;q=0.8,en;q=0.7"
        }

        $WebRequest = Invoke-WebRequest -Uri $UrlPrincipal -Headers $Headers -UseBasicParsing
        $Html = $WebRequest.Content

        # Divide o HTML pelos blocos de temporada (<div class="se-c">)
        # Cada parte após o índice 0 corresponde ao conteúdo de uma temporada
        $partes = $Html -split '<div class="se-c">'

        $resultado = @()

        for ($i = 1; $i -lt $partes.Count; $i++) {
            $tempHtml = $partes[$i]

            # Número da temporada: <span class="se-t ...">N</span>
            $numMatch = [regex]::Match($tempHtml, '<span class="se-t[^"]*">(\d+)</span>')
            $numeroTemporada = if ($numMatch.Success) { $numMatch.Groups[1].Value } else { "0" }

            # Título da temporada: <span class="title">Temporada N</span>
            $tituloMatch = [regex]::Match($tempHtml, '<span class="title">([^<]+)</span>')
            $tituloTemporada = if ($tituloMatch.Success) { $tituloMatch.Groups[1].Value.Trim() } else { "Temporada $numeroTemporada" }

            # Detectar episódios: <a href="URL">Episodio N</a>
            # (o link da imagem vem antes, mas não contém "Episodio" no texto, então é ignorado)
            $epRegex = '<a href="([^"]+)">Episodio[^<]*</a>'
            $episodios = [regex]::Matches($tempHtml, $epRegex)

            $listaEpisodios = @()
            foreach ($epMatch in $episodios) {
                $urlEp = $epMatch.Groups[1].Value
                $listaEpisodios += $urlEp
            }

            $resultado += [PSCustomObject]@{
                Numero     = $numeroTemporada
                Titulo     = $tituloTemporada
                UrlTemporada = $UrlPrincipal
                Episodios  = $listaEpisodios
            }
        }

        return $resultado
    }
    catch {
        Write-Error "Erro ao descobrir temporadas e episódios: $_"
        return $null
    }
}

# ==============================================================================
# EXECUÇÃO PRINCIPAL
# ==============================================================================

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  Script de Download - Vídeos Aulas (aria2c)" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Tema: $Tema" -ForegroundColor White
Write-Host "URL : $URL" -ForegroundColor White
Write-Host ""

# 1) Instalar Chocolatey (se necessário)
Write-Host "=== Passo 1: Verificando/Instalando Chocolatey ===" -ForegroundColor Cyan
$chocoOk = Instalar-Chocolatey
if (-not $chocoOk) {
    Write-Error "Não foi possível instalar o Chocolatey. Encerrando."
    exit 1
}
Write-Host ""

# 2) Instalar aria2c via Chocolatey
Write-Host "=== Passo 2: Verificando/Instalando aria2c ===" -ForegroundColor Cyan
$aria2cOk = Instalar-Aria2c
if (-not $aria2cOk) {
    Write-Warning "aria2c não pôde ser instalado. O script continuará usando PowerShell (mais lento)."
}
Write-Host ""

$hasAria2c = Test-Aria2cAvailable
if ($hasAria2c) {
    Write-Host "aria2c encontrado - download multi-threaded HABILITADO" -ForegroundColor Green
} else {
    Write-Host "aria2c NÃO disponível - usando download sequencial do PowerShell" -ForegroundColor Yellow
}
Write-Host ""

# 3) Criar diretório do Tema (não será incluído no git)
Write-Host "=== Passo 3: Criando diretório do Tema ===" -ForegroundColor Cyan
if (-not (Test-Path $TemaDir)) {
    New-Item -ItemType Directory -Path $TemaDir -Force | Out-Null
    Write-Host "Criada pasta do Tema: $TemaDir" -ForegroundColor Green
} else {
    Write-Host "Pasta do Tema já existe: $TemaDir" -ForegroundColor Gray
}
Write-Host ""

# 4) Descobrir temporadas e episódios
Write-Host "=== Passo 4: Descobrindo temporadas e aulas ===" -ForegroundColor Cyan
$temporadas = Obter-TemporadasEAcoes -UrlPrincipal $URL
if (-not $temporadas -or $temporadas.Count -eq 0) {
    Write-Error "Nenhuma temporada encontrada na URL informada. Verifique o link."
    exit 1
}

Write-Host "Encontradas $($temporadas.Count) temporada(s)." -ForegroundColor Green
Write-Host ""

# 5) Processar cada temporada
$totalAulas = 0
$totalSucesso = 0
$totalFalha = 0

foreach ($temporada in $temporadas) {
    $numTemp = $temporada.Numero.PadLeft(2, "0")
    $temporadaDir = Join-Path $TemaDir "Temporada $($temporada.Numero)"
    $qtdEpisodios = $temporada.Episodios.Count

    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  $($temporada.Titulo) ($qtdEpisodios aula(s))" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan

    # Criar subdiretório da temporada dentro do Tema
    if (-not (Test-Path $temporadaDir)) {
        New-Item -ItemType Directory -Path $temporadaDir -Force | Out-Null
        Write-Host "Criada pasta: $temporadaDir" -ForegroundColor Green
    }
    Write-Host ""

    $totalAulas += $qtdEpisodios

    $idx = 0
    foreach ($urlEp in $temporada.Episodios) {
        $idx++
        $epNum = "{0:D2}" -f $idx
        $filename = "S${numTemp}E${epNum}.mp4"
        $filepath = Join-Path $temporadaDir $filename

        Write-Host ""
        Write-Host "Aula $idx/$qtdEpisodios - $filename" -ForegroundColor White

        if (Test-Path $filepath) {
            Write-Host "  Arquivo já existe, pulando..." -ForegroundColor Gray
            $totalSucesso++
            continue
        }

        $videoUrl = Get-HighestQualityVideoLink -EpisodePageUrl $urlEp

        if ($videoUrl) {
            $success = Download-Video -VideoUrl $videoUrl -OutputPath $filepath
            if ($success) {
                $totalSucesso++
            } else {
                $totalFalha++
                Write-Warning "Falha ao baixar aula $idx da $($temporada.Titulo)"
            }
        }
        else {
            $totalFalha++
            Write-Warning "Não foi possível obter URL do vídeo para a aula $idx da $($temporada.Titulo)"
        }
    }
    Write-Host ""
}

# ==============================================================================
# RESUMO FINAL
# ==============================================================================
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  Download concluído!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Tema: $Tema" -ForegroundColor White
Write-Host "Diretório: $TemaDir" -ForegroundColor White
Write-Host "Total de aulas encontradas: $totalAulas" -ForegroundColor White
Write-Host "Downloads com sucesso: $totalSucesso" -ForegroundColor Green
Write-Host "Falhas: $totalFalha" -ForegroundColor Red
Write-Host ""
Write-Host "Verifique as pastas dentro de '$Tema' para os arquivos baixados." -ForegroundColor Yellow
