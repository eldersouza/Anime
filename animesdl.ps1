# PowerShell Script 5.1 - Download unificado de vídeos de aulas (animesdl.ps1)
# Sites suportados nesta versão:
#   - AnimesOnlineCC : https://animesonlinecc.to
#   - AnimesDigital  : https://animesdigital.org
#
# Este script:
# 1. Resolve automaticamente o site pela URL (ou via -Site) e normaliza -Temporada
# 2. Verifica/instala dependências conforme o site (Chocolatey/aria2c, curl.exe, FFmpeg)
# 3. Cria a estrutura de pastas: <Tema>\Temporada X\S01E01.mp4
# 4. Descobre temporadas/episódios e extrai o link de vídeo específico de cada site
# 5. Baixa o arquivo final (direto via aria2c ou por segmentos m3u8 + FFmpeg)
# 6. Mantém a pasta <Episódio>-TEMP por padrão (somente para fluxos com segmentos)
#
# Arquivos do projeto (implementação por etapas, vide TODO.md):
#   - animesdl.ps1          : script principal (parâmetros, resolução, orquestração e estratégias por site)
#   - animesdl.common.ps1   : módulo comum dot-sourced (núcleo reutilizável: naming, logging, HTTP,
#                             dependências, aria2c, ffmpeg, segmentos, diretórios)
#   - tests/Test-AnimesDL.ps1 : testes unitários isolados (a criar na Etapa 11)
#
# Para adicionar novos sites futuramente:
#   criar animesdl.site.<nome>.ps1 seguindo o contrato documentado em
#   animesdl.common.ps1 (descoberta normalizada, extração { Tipo, Url } e
#   reutilização das funções genéricas do núcleo), sem alterar o núcleo.
#
# Dependências (condicionais, conforme o site):
#   - AnimesOnlineCC : Chocolatey + aria2c (com fallback para Invoke-WebRequest)
#   - AnimesDigital  : curl.exe (System32) + FFmpeg
#
# Convenção de nomenclatura (única para todos os sites):
#   S{Temporada:D2}E{Episodio:D2}.mp4  (ex.: S01E01.mp4)
#
# Regra de -Temporada:
#   - AnimesOnlineCC : número baixa apenas aquela temporada; "All" baixa todas da URL
#   - AnimesDigital  : qualquer valor é normalizado para 1 (sempre "Temporada 1")
#
# Regra de -keepTempDir (apenas para sites com download por segmentos):
#   - Padrão $true : mantém a pasta "<NomeDoEpisódio>-TEMP" ao final
#   - $false       : remove a pasta "<NomeDoEpisódio>-TEMP" ao final
#   - No AnimesOnlineCC o parâmetro é ignorado (download direto, sem segmentos)
#
# Regra de -Episodio (Etapa 21):
#   - Padrão 0 : baixa todos os episódios/aulas das temporadas selecionadas
#   - N > 0    : baixa somente o episódio/aula N
#       * AnimesOnlineCC : índice sequencial 1..N de cada temporada selecionada
#         (com -Temporada All, aplica o mesmo número a cada temporada);
#       * AnimesDigital  : número real do episódio descoberto na página.
#
# Regra de -DiretorioSaida (Etapa 21):
#   - Vazio (padrão) : <BaseDir>\<Tema>\Temporada X\S{Temporada:D2}E{Episodio:D2}.mp4
#   - Informado      : pasta final exata dos arquivos (mesma semântica de
#     tests\Test-AnimesDL-Player2.ps1), sem anexar <Tema>\Temporada X;
#     no AnimesOnlineCC com -Temporada All cria subpastas "Temporada N" para
#     evitar colisão de nomes. Caminho relativo resolvido a partir do diretório atual.
#
# Regra de -OutputFile (Etapa 22):
#   - Somente em conjunto com -Episodio (N > 0); sem -Episodio, erro fatal:
#     "O parâmetro -OutputFile só pode ser utilizado em conjunto com -Episodio."
#   - Aceita apenas o nome do arquivo (sem caminho/separadores); o diretório
#     continua sendo o padrão (<BaseDir>\<Tema>\Temporada X\) ou o de -DiretorioSaida.
#   - Extensão informada é preservada; se omitida, '.mp4' é acrescentado
#     automaticamente com aviso na console (visível mesmo em -LogLevel None).
#   - Substitui S{Temporada:D2}E{Episodio:D2}.mp4; a pasta -TEMP segue o nome
#     base informado (<NomeBase>-TEMP), conforme MEMORY.md, e -keepTempDir
#     continua sendo respeitado.
#   - Com -Temporada All + -Episodio N no AnimesOnlineCC, se existirem diversas
#     temporadas na URL, informa que o respectivo episódio N de cada temporada
#     será baixado com o mesmo nome e pede confirmação Yes/No antes de iniciar.
#
# Política de log:
#   - -LogLevel None  (padrão) : exibe apenas erros fatais e resumo final via Write-Host
#   - -LogLevel Info           : + mensagens de andamento dos downloads
#   - -LogLevel Debug          : + URLs, headers, qualidades, argumentos, warnings e exceções
#   - -LogFile "arquivo.log"   : exige -LogLevel Info ou Debug; grava no arquivo e na console
#
# Atenção: parâmetros booleanos devem ser passados como $true / $false
#   (ex.: -keepTempDir $false; não usar "false" sem o cifrão, pois PowerShell o converte para $true).
#
# Exemplos de uso:
#   .\animesdl.ps1 -Tema "fukigen na mononokean" -URL "https://animesonlinecc.to/anime/fukigen-na-mononokean/" -Temporada All
#   .\animesdl.ps1 -Tema "fukigen na mononokean" -URL "https://animesonlinecc.to/anime/fukigen-na-mononokean/" -Temporada 1
#   .\animesdl.ps1 -Tema "Overgeared" -Temporada 1 -URL "https://animesdigital.org/anime/a/tempal-item-no-chikara00457"
#   .\animesdl.ps1 -Tema "Overgeared" -Temporada 10 -URL "https://animesdigital.org/anime/a/tempal-item-no-chikara00457" -keepTempDir $false -parallelLimit 10
#   .\animesdl.ps1 -Tema "Overgeared" -Temporada 1 -URL "..." -Site AnimesDigital -LogLevel Info -LogFile "animesdl.log"
#   .\animesdl.ps1 -Tema "fukigen na mononokean" -URL "..." -Temporada 1 -DownloadEngine Aria2c -LogLevel Debug
#   .\animesdl.ps1 -Tema "Cyberpunk" -URL "https://animesdigital.org/anime/a/cyberpunk-edgerunners-2-2" -Temporada 10 -Episodio 6 -DiretorioSaida ".\Cyberpunk\Player2" -LogLevel Info
#   .\animesdl.ps1 -Tema "Cyberpunk" -URL "https://animesdigital.org/anime/a/cyberpunk-edgerunners-2-2" -Temporada 1 -Episodio 6 -OutputFile "Aula06"

# ==============================================================================
# PARÂMETROS
# ==============================================================================
param(
    [Parameter(Mandatory = $true)]
    [string]$Tema,          # Nome do diretório do tema, ex.: "Overgeared"

    [Parameter(Mandatory = $true)]
    [string]$URL,           # URL principal do tema/temporada

    [Parameter(Mandatory = $true)]
    [string]$Temporada,     # Número da temporada ou "All" (AnimesOnlineCC)

    [Parameter(Mandatory = $false)]
    [ValidateSet('Auto', 'AnimesOnlineCC', 'AnimesDigital')]
    [string]$Site = 'Auto', # Detecção automática ou override manual

    [Parameter(Mandatory = $false)]
    [bool]$keepTempDir = $true, # Manter pasta <Episódio>-TEMP ao final (sites com segmentos)

    [Parameter(Mandatory = $false)]
    [ValidateRange(1, 2147483647)]
    [int]$parallelLimit = 5, # Segmentos/conexões em paralelo

    [Parameter(Mandatory = $false)]
    [ValidateSet('Segments', 'Aria2c')]
    [string]$DownloadEngine = 'Segments', # Motor preparado para uso futuro/expansão

    [Parameter(Mandatory = $false)]
    [ValidateSet('None', 'Info', 'Debug')]
    [string]$LogLevel = 'None', # Política de log na console

    [Parameter(Mandatory = $false)]
    [string]$LogFile,           # Arquivo de log (exige -LogLevel Info ou Debug)

    [Parameter(Mandatory = $false)]
    [ValidateRange(0, 9999)]
    [int]$Episodio = 0,         # 0 = todos; N > 0 = apenas aquele episódio/aula (Etapa 21)

    [Parameter(Mandatory = $false)]
    [string]$DiretorioSaida,    # Pasta final exata dos arquivos (Etapa 21)

    [Parameter(Mandatory = $false)]
    [string]$OutputFile         # Nome do arquivo final (Etapa 22; somente com -Episodio)
)

# ==============================================================================
# CARREGAMENTO DO MÓDULO COMUM (dot-source)
# ==============================================================================
# Usa $PSScriptRoot para localizar o módulo independentemente do diretório atual.
# animesdl.common.ps1 define apenas funções (sem execução no carregamento).
. (Join-Path $PSScriptRoot 'animesdl.common.ps1')

# ==============================================================================
# CONFIGURAÇÕES COMUNS
# ==============================================================================
# User-Agent do Firefox (versão mais atual)
$FirefoxUserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:162.0) Gecko/20100101 Firefox/162.0"

# Caminho do curl nativo do Windows
$CurlExe = "$env:SystemRoot\System32\curl.exe"

# Diretório base (pasta atual do projeto, onde serão criadas as pastas de download)
$BaseDir = Get-Location

# Configurações de download direto (aria2c)
$ConnectionsPerServer = $parallelLimit # Conexões/splits por URL (aria2c -x e -s), alinhado a -parallelLimit
$ChunkSize = 1048576                   # Tamanho do chunk (1 MB)

# ==============================================================================
# RESOLUÇÃO E NORMALIZAÇÃO DE PARÂMETROS
# ==============================================================================
# Estas funções ficam no principal porque conhecem as regras de cada site.
# Avisos/erros serão roteados por Write-Log na Etapa 5.
#
# Retorna 'AnimesOnlineCC' ou 'AnimesDigital':
#   - -Site diferente de 'Auto' tem prioridade (override manual);
#   - caso contrário, detecta pelo host da URL.
function Resolve-Site {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Url,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Auto', 'AnimesOnlineCC', 'AnimesDigital')]
        [string]$Site
    )

    if ($Site -ne 'Auto') {
        return $Site
    }

    $hostName = $null
    if ($Url -match '^https?://') {
        try { $hostName = ([System.Uri]$Url).Host } catch { }
    }
    # URL sem esquema (ex.: "animesonlinecc.to/anime/..."): [System.Uri] interpreta o
    # prefixo como esquema e retorna Host vazio; nesse caso extrai o host por regex.
    if ([string]::IsNullOrWhiteSpace($hostName)) {
        $hostMatch = [regex]::Match($Url, '^(?:https?://)?([^/:?#]+)', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        if ($hostMatch.Success) { $hostName = $hostMatch.Groups[1].Value }
    }

    if ([string]::IsNullOrWhiteSpace($hostName)) {
        throw "URL inválida informada (-URL): '$Url'."
    }

    $hostLower = $hostName.Trim().ToLowerInvariant()
    if ($hostLower -eq 'animesonlinecc.to' -or $hostLower.EndsWith('.animesonlinecc.to')) {
        return 'AnimesOnlineCC'
    }
    if ($hostLower -eq 'animesdigital.org' -or $hostLower.EndsWith('.animesdigital.org')) {
        return 'AnimesDigital'
    }

    throw "Não foi possível detectar o site automaticamente pela URL '$Url'. Informe -Site (AnimesOnlineCC ou AnimesDigital)."
}

# Retorna [int] (temporada específica / 1 no AnimesDigital) ou 'All' (todas no AnimesOnlineCC)
function Resolve-Temporada {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('AnimesOnlineCC', 'AnimesDigital')]
        [string]$Site,

        [Parameter(Mandatory = $true)]
        [string]$Temporada
    )

    $valor = $Temporada.Trim()

    if ($Site -eq 'AnimesDigital') {
        # O site não organiza temporadas na página: sempre grava em "Temporada 1"
        if ($valor -ne '1') {
            Write-Log -Level Warn -Message "O AnimesDigital não possui temporadas no site; o valor '$Temporada' foi convertido para 1 (pasta 'Temporada 1')."
        }
        return 1
    }

    # AnimesOnlineCC: número específico ou 'All'
    if ($valor -ieq 'All') {
        return 'All'
    }
    if ($valor -match '^\d+$') {
        $numero = [int]$valor
        if ($numero -lt 1) {
            throw "Número de temporada inválido em -Temporada '$Temporada'. Informe um inteiro positivo ou 'All'."
        }
        return $numero
    }

    throw "Valor inválido em -Temporada '$Temporada'. Para AnimesOnlineCC informe um número (ex.: 1) ou 'All'."
}

# No AnimesOnlineCC o parâmetro é desprezado (download direto, sem pasta -TEMP).
# Retorna $false para indicar "sem gestão de pasta -TEMP" nesse site.
function Resolve-KeepTempDir {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('AnimesOnlineCC', 'AnimesDigital')]
        [string]$Site,

        [Parameter(Mandatory = $true)]
        [bool]$KeepTempDir
    )

    if ($Site -eq 'AnimesOnlineCC') {
        return $false
    }
    return $KeepTempDir
}

# -LogFile exige -LogLevel Info ou Debug (não aceita None)
function Test-ParametrosLog {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('None', 'Info', 'Debug')]
        [string]$LogLevel,

        [string]$LogFile
    )

    if (-not [string]::IsNullOrWhiteSpace($LogFile) -and $LogLevel -eq 'None') {
        throw "O parâmetro -LogFile exige -LogLevel 'Info' ou 'Debug'; o valor 'None' não é aceito quando há arquivo de log."
    }
    return $true
}

# Etapa 22: Valida que -OutputFile depende de -Episodio e normaliza o nome do arquivo
function Test-ParametrosOutputFile {
    param(
        [string]$OutputFile,
        [int]$Episodio
    )

    if (-not [string]::IsNullOrWhiteSpace($OutputFile) -and $Episodio -le 0) {
        throw 'O parâmetro -OutputFile só pode ser utilizado em conjunto com -Episodio.'
    }
    return $true
}

function Resolve-OutputFile {
    param(
        [string]$OutputFile
    )

    # Se parâmetro não foi informado ($null) ou string vazia, retorna vazio (sinaliza usar nome padrão)
    if ($null -eq $OutputFile -or [string]::IsNullOrWhiteSpace($OutputFile)) { return '' }

    $nome = $OutputFile.Trim()

    # Rejeitar separadores que indicariam caminho completo
    if ($nome -match '[/\\:]') {
        throw "O parâmetro -OutputFile aceita apenas o nome do arquivo, sem separadores de caminho. Valor: '$OutputFile'"
    }

    # Caracteres inválidos para nome de arquivo Windows
    if ($nome -match '[*?"<>|]') {
        throw "O parâmetro -OutputFile contém caracteres inválidos para nome de arquivo: '$OutputFile'"
    }

    # Nomes especiais . / .. (após trim, já tratou separadores acima)
    if ($nome -eq '.' -or $nome -eq '..') {
        throw "O parâmetro -OutputFile não pode ser '.' ou '..'."
    }

    # Remove trailing dots/spaces que o Windows rejeita (não fazemos isso se houver extensão)
    $nome = $nome.TrimEnd('.')

    if ([string]::IsNullOrWhiteSpace($nome)) {
        throw "O parâmetro -OutputFile resulta em nome vazio."
    }

    $extensao = [System.IO.Path]::GetExtension($nome)
    if ([string]::IsNullOrWhiteSpace($extensao)) {
        $nome += '.mp4'
        Write-Log -Level Summary -Message "-OutputFile informado sem extensão: '.mp4' adicionado automaticamente. Arquivo final: $nome"
    }

    return $nome
}

# Etapa 22: confirmação para -Temporada All + -Episodio + -OutputFile múltiplas temporadas
function Confirmar-OutputFileMultiTemporada {
    param(
        [int]$QuantidadeTemporadas,
        [int]$Episodio,
        [string]$OutputFile
    )

    $mensagem = "Atenção: o AnimesOnlineCC possui $QuantidadeTemporadas temporada(s) na URL. " +
        "Com -Temporada All e -Episodio $Episodio, o script fará o download do respectivo episódio $Episodio " +
        "de cada temporada e todos os arquivos terão o mesmo nome: '$OutputFile'."
    Write-Log -Level Summary -Message $mensagem

    while ($true) {
        $resposta = (Read-Host 'Deseja continuar mesmo assim? (Yes/No)').Trim()
        if ($resposta -ieq 'Yes' -or $resposta -ieq 'Y') { return $true }
        if ($resposta -ieq 'No' -or $resposta -ieq 'N') { return $false }
        Write-Log -Level Summary -Message "Resposta inválida '$resposta'. Informe Yes ou No."
    }
}

# Avisa (sem abortar) quando o motor solicitado ainda não é usado pelo site
function Test-DownloadEngineCompativel {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('AnimesOnlineCC', 'AnimesDigital')]
        [string]$Site,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Segments', 'Aria2c')]
        [string]$DownloadEngine
    )

    if ($Site -eq 'AnimesDigital' -and $DownloadEngine -eq 'Aria2c') {
        Write-Log -Level Warn -Message "O AnimesDigital ainda não utiliza o motor 'Aria2c'; o download de segmentos seguirá em 'Segments'."
    }
}

# Retorna caminhos-base. Para AnimesOnlineCC, TemporadaDir é $null até a descoberta das temporadas.
function Resolve-CaminhosBase {
    param(
        [Parameter(Mandatory = $true)]
        [string]$BaseDir,

        [Parameter(Mandatory = $true)]
        [string]$Tema,

        [Parameter(Mandatory = $true)]
        [ValidateSet('AnimesOnlineCC', 'AnimesDigital')]
        [string]$Site,

        [int]$TemporadaNumero = 1
    )

    $temaDir = Join-Path $BaseDir $Tema
    $temporadaDir = $null

    if ($Site -eq 'AnimesDigital') {
        $temporadaDir = Join-Path $temaDir 'Temporada 1'
    }

    return [pscustomobject]@{
        TemaDir      = $temaDir
        TemporadaDir = $temporadaDir
    }
}

# ------------------------------------------------------------------------------
# Aplicação da resolução de parâmetros (somente cálculo local, sem rede/downloads)
# ------------------------------------------------------------------------------
try {
    Test-ParametrosLog -LogLevel $LogLevel -LogFile $LogFile | Out-Null
    Initialize-Log -LogLevel $LogLevel -LogFile $LogFile

    Test-ParametrosOutputFile -OutputFile $OutputFile -Episodio $Episodio | Out-Null
    $OutputFileEfetivo = Resolve-OutputFile -OutputFile $OutputFile

    $SiteResolvido = Resolve-Site -Url $URL -Site $Site
    $TemporadaResolvida = Resolve-Temporada -Site $SiteResolvido -Temporada $Temporada
    $keepTempDirEfetivo = Resolve-KeepTempDir -Site $SiteResolvido -KeepTempDir $keepTempDir

    Test-DownloadEngineCompativel -Site $SiteResolvido -DownloadEngine $DownloadEngine

    $temporadaNumeroParaCaminho = if ($TemporadaResolvida -eq 'All') { 1 } else { [int]$TemporadaResolvida }
    $CaminhosBase = Resolve-CaminhosBase -BaseDir $BaseDir -Tema $Tema -Site $SiteResolvido -TemporadaNumero $temporadaNumeroParaCaminho
    $TemaDir = $CaminhosBase.TemaDir
    $TemporadaDir = $CaminhosBase.TemporadaDir

    # Etapa 21: -DiretorioSaida é a pasta final exata (sem anexar <Tema>\Temporada X),
    # alinhada a tests\Test-AnimesDL-Player2.ps1 e sem criar pasta do Tema órfã.
    $DiretorioSaidaEfetiva = ''
    if (-not [string]::IsNullOrWhiteSpace($DiretorioSaida)) {
        $DiretorioSaidaEfetiva = if ([System.IO.Path]::IsPathRooted($DiretorioSaida)) {
            $DiretorioSaida
        }
        else {
            Join-Path (Get-Location) $DiretorioSaida
        }
        $TemaDir = $DiretorioSaidaEfetiva
        $TemporadaDir = $DiretorioSaidaEfetiva
    }
}
catch {
    Write-Log -Level Fatal -Message "Falha na validação dos parâmetros: $_"
    exit 1
}

# ------------------------------------------------------------------------------
# Verificação condicional de dependências (Etapa 6)
# ------------------------------------------------------------------------------
try {
    Resolve-Dependencias -Site $SiteResolvido -DownloadEngine $DownloadEngine
}
catch {
    Write-Log -Level Fatal -Message "Dependência não atendida: $_"
    exit 1
}

# ==============================================================================
# PERFIS DE HEADERS POR SITE (Etapa 7)
# ==============================================================================
# Mantêm exatamente os headers que já funcionam em cada site atual.
# Novos sites devem adicionar seus perfis aqui (ou em animesdl.site.<nome>.ps1).

# AnimesOnlineCC — página principal e página do episódio
function Get-Headers-AnimesOnlineCc-Pagina {
    return @{
        'User-Agent'      = $FirefoxUserAgent
        'Accept'          = 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8'
        'Accept-Language' = 'pt-BR,pt;q=0.9,en-US;q=0.8,en;q=0.7'
    }
}

# AnimesOnlineCC — token de vídeo do Blogger
function Get-Headers-AnimesOnlineCc-Blogger {
    return @{
        'User-Agent' = $FirefoxUserAgent
        'Accept'     = 'application/json, text/plain, */*'
    }
}

# AnimesDigital — listagem de episódios
function Get-Headers-AnimesDigital-Lista {
    return @{ 'User-Agent' = $FirefoxUserAgent }
}

# AnimesDigital — página do episódio
function Get-Headers-AnimesDigital-Pagina {
    param([string]$Referer = '')

    return New-HeaderSet -Accept 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8' `
                         -AcceptLanguage 'pt-BR,pt;q=0.9,en-US;q=0.8,en;q=0.7' `
                         -Referer $Referer -FetchDest 'document' -FetchMode 'navigate' -FetchSite 'cross-site' `
                         -SemHeadersRestritos
}

# AnimesDigital — iframe do player
function Get-Headers-AnimesDigital-Iframe {
    param([Parameter(Mandatory = $true)][string]$Referer)

    return New-HeaderSet -Accept 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8' `
                         -AcceptLanguage 'en-US,pt-BR;q=0.9' `
                         -Referer $Referer -FetchDest 'iframe' -FetchMode 'navigate' -FetchSite 'cross-site' `
                         -SemHeadersRestritos
}

# AnimesDigital — CDN / m3u8 / segmentos (headers completos para curl)
function Get-Headers-AnimesDigital-Cdn {
    param([string]$Referer = 'https://api.anivideo.net/')

    return New-HeaderSet -Referer $Referer
}

# ==============================================================================
# MÓDULO ANIMESONLINECC — Descoberta e filtro de temporadas (Etapa 12)
# ==============================================================================
# Descobre temporadas e episódios na página principal, preservando a descoberta
# automática do animesonlinecc.ps1 e normalizando o retorno para objetos:
#   { Numero = [int]; Titulo = [string]; UrlTemporada = [string]; Episodios = [string[]] }
# Os episódios são mantidos em ordem sequencial (índice 1..N por temporada),
# usados posteriormente com Get-NomeArquivoEpisodio -Temporada <Numero> -Episodio <indice>.
function Obter-TemporadasEAcoes {
    param(
        [Parameter(Mandatory = $true)]
        [string]$UrlPrincipal
    )

    try {
        Write-Log -Level Debug -Message "AnimesOnlineCC: acessando página principal: $UrlPrincipal"

        $webRequest = Invoke-WebRequest -Uri $UrlPrincipal -Headers (Get-Headers-AnimesOnlineCc-Pagina) -UseBasicParsing
        $html = $webRequest.Content

        # Divide o HTML pelos blocos de temporada (<div class="se-c">);
        # cada parte após o índice 0 corresponde ao conteúdo de uma temporada
        $partes = $html -split '<div class="se-c">'
        $resultado = @()

        for ($i = 1; $i -lt $partes.Count; $i++) {
            $tempHtml = $partes[$i]

            # Número da temporada: <span class="se-t ...">N</span>
            $numMatch = [regex]::Match($tempHtml, '<span class="se-t[^"]*">(\d+)</span>')
            $numeroTemporada = if ($numMatch.Success) { [int]$numMatch.Groups[1].Value } else { 0 }

            # Título da temporada: <span class="title">Temporada N</span>
            $tituloMatch = [regex]::Match($tempHtml, '<span class="title">([^<]+)</span>')
            $tituloTemporada = if ($tituloMatch.Success) { $tituloMatch.Groups[1].Value.Trim() } else { "Temporada $numeroTemporada" }

            # Links de episódio: <a href="URL">Episodio N</a>
            # (o link da imagem vem antes e não contém "Episodio" no texto)
            $episodios = [regex]::Matches($tempHtml, '<a href="([^"]+)">Episodio[^<]*</a>')
            $listaEpisodios = @()
            foreach ($epMatch in $episodios) {
                $listaEpisodios += ConvertFrom-HtmlEntities -InputString $epMatch.Groups[1].Value
            }

            $resultado += [pscustomobject]@{
                Numero       = $numeroTemporada
                Titulo       = $tituloTemporada
                UrlTemporada = $UrlPrincipal
                Episodios    = $listaEpisodios
            }
        }

        Write-Log -Level Debug -Message "AnimesOnlineCC: $($resultado.Count) temporada(s) descoberta(s)."
        return $resultado
    }
    catch {
        Write-Log -Level Error -Message "Erro ao descobrir temporadas e episódios: $_"
        return @()
    }
}

# Aplica o filtro de -Temporada sobre a lista normalizada:
#   'All' → todas; número → apenas a temporada correspondente.
# Lança erro claro se a temporada solicitada não existir na página.
function Filtrar-Temporadas {
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Temporadas,

        [Parameter(Mandatory = $true)]
        [object]$Temporada
    )

    if ([string]$Temporada -ieq 'All') {
        Write-Log -Level Debug -Message "AnimesOnlineCC: processando todas as $($Temporadas.Count) temporada(s)."
        return $Temporadas
    }

    $numeroDesejado = [int]$Temporada
    $filtradas = @($Temporadas | Where-Object { [int]$_.Numero -eq $numeroDesejado })

    if ($filtradas.Count -eq 0) {
        $disponiveis = ($Temporadas | ForEach-Object { $_.Numero }) -join ', '
        if ([string]::IsNullOrWhiteSpace($disponiveis)) { $disponiveis = 'nenhuma' }
        throw "A temporada $numeroDesejado não foi encontrada na página. Temporadas disponíveis: $disponiveis."
    }

    Write-Log -Level Debug -Message "AnimesOnlineCC: temporada $numeroDesejado selecionada ($($filtradas[0].Episodios.Count) episódio(s))."
    return $filtradas
}

# ==============================================================================
# MÓDULO ANIMESONLINECC — Extração e download direto (Etapa 13)
# ==============================================================================
# Extrai o link de maior qualidade do iframe do Blogger (qualquer subdomínio),
# com descoberta dinâmica de itags e seleção por $QualityRank.
# Retorna objeto normalizado: { Tipo = 'Direct'; Url; Itag; Qualidade } ou $null.
function Get-HighestQualityVideoLink {
    param(
        [Parameter(Mandatory = $true)]
        [string]$EpisodePageUrl
    )

    try {
        Write-Log -Level Debug -Message "AnimesOnlineCC: buscando conteúdo da aula: $EpisodePageUrl"

        $webRequest = Invoke-WebRequest -Uri $EpisodePageUrl -Headers (Get-Headers-AnimesOnlineCc-Pagina) -UseBasicParsing

        # Aceita qualquer subdomínio do Blogger (www, draft, etc.)
        $iframeMatch = [regex]::Match($webRequest.Content, 'src="(https://[^"]*blogger\.com/video\.g\?token=([^"&]+))"')
        if (-not $iframeMatch.Success) {
            Write-Log -Level Warn -Message "Iframe do Blogger não encontrado em: $EpisodePageUrl"
            return $null
        }

        # Usa o host exatamente como aparece na página (www ou draft)
        $videoTokenUrl = $iframeMatch.Groups[1].Value
        Write-Log -Level Debug -Message "AnimesOnlineCC: token de vídeo encontrado: $videoTokenUrl"

        # Reutiliza o extrator genérico de Blogger/Blogspot (Etapa 20)
        $video = Get-BloggerVideoLink -BloggerOrBlogspotUrl $videoTokenUrl -Headers (Get-Headers-AnimesOnlineCc-Blogger)

        if ($null -eq $video -or [string]::IsNullOrWhiteSpace($video.Url)) {
            return $null
        }

        Write-Log -Level Debug -Message "AnimesOnlineCC: qualidade selecionada: $($video.Qualidade) (itag $($video.Itag))"
        Write-Log -Level Debug -Message "AnimesOnlineCC: URL de vídeo: $($video.Url)"

        return $video
    }
    catch {
        Write-Log -Level Error -Message "Erro ao processar $EpisodePageUrl : $_"
        return $null
    }
}

# Fluxo completo do AnimesOnlineCC: descoberta -> filtro de temporada ->
# pulo de arquivos válidos -> extração da melhor qualidade -> download direto
# (aria2c com fallback PowerShell). Não cria nem remove pastas -TEMP:
# -keepTempDir não tem efeito neste site (vídeo MP4 direto, sem segmentos).
# Retorna { Total; Sucesso; Pulados; Falhas; Temporadas }.
function Invoke-AnimesOnlineCcDownload {
    param(
        [Parameter(Mandatory = $true)]
        [string]$UrlPrincipal,

        [Parameter(Mandatory = $true)]
        [string]$TemaDir,

        [Parameter(Mandatory = $true)]
        [object]$Temporada,

        [int]$Connections = 5,

        [int]$ChunkSize = 1048576,

        [int]$Episodio = 0,         # Etapa 21: 0 = todos; N > 0 = apenas a aula N

        [string]$DiretorioSaida = '',  # Etapa 21: pasta final exata (ou '' para padrão)

        [string]$OutputFile = ''     # Etapa 22: nome do arquivo final (ou '' para padrão)
    )

    $temporadas = @(Obter-TemporadasEAcoes -UrlPrincipal $UrlPrincipal)
    if ($temporadas.Count -eq 0) {
        throw "Nenhuma temporada encontrada na URL informada ($UrlPrincipal). Verifique o link."
    }

    $selecionadas = @(Filtrar-Temporadas -Temporadas $temporadas -Temporada $Temporada)
    if ($selecionadas.Count -eq 0) {
        throw "Nenhuma temporada corresponde a '$Temporada' na URL informada ($UrlPrincipal)."
    }

    # Etapa 21: valida a existência do episódio solicitado ANTES de criar qualquer pasta
    if ($Episodio -gt 0) {
        $existeEpisodio = @($selecionadas | Where-Object { @($_.Episodios).Count -ge $Episodio }).Count -gt 0
        if (-not $existeEpisodio) {
            Write-Log -Level Warn -Message "AnimesOnlineCC: aula/episódio $Episodio não encontrada nas temporadas selecionadas."
            return [pscustomobject]@{
                Total      = 1
                Sucesso    = 0
                Pulados    = 0
                Falhas     = 1
                Temporadas = $selecionadas.Count
            }
        }
    }

    # Só cria a pasta do Tema depois de confirmar que a temporada/aula solicitada existe
    [void](Criar-Diretorio -Caminho $TemaDir)

    $total = 0
    $sucesso = 0
    $pulados = 0
    $falha = 0

    foreach ($temp in $selecionadas) {
        $numero = [int]$temp.Numero
        # Etapa 21: com -DiretorioSaida e temporada única, grava direto na pasta informada;
        # com -Temporada All usa subpastas "Temporada N" para evitar colisão de nomes.
        $temporadaDir = if (-not [string]::IsNullOrWhiteSpace($DiretorioSaida) -and $Temporada -ne 'All') {
            $DiretorioSaida
        }
        else {
            Join-Path $TemaDir ("Temporada $numero")
        }
        [void](Criar-Diretorio -Caminho $temporadaDir)

        $episodios = @($temp.Episodios)
        $qtdEpisodios = $episodios.Count
        if ($Episodio -gt $qtdEpisodios) {
            Write-Log -Level Debug -Message "AnimesOnlineCC: temporada $numero possui menos de $Episodio aula(s); ignorando."
            continue
        }

        $inicio = if ($Episodio -gt 0) { $Episodio } else { 1 }
        $fim = if ($Episodio -gt 0) { $Episodio } else { $qtdEpisodios }
        $total += ($fim - $inicio + 1)

        Write-Log -Level Info -Message "AnimesOnlineCC: $($temp.Titulo) ($qtdEpisodios aula(s))"

        for ($idx = $inicio; $idx -le $fim; $idx++) {
            $nomeArquivo = if (-not [string]::IsNullOrWhiteSpace($OutputFile)) {
                # Etapa 22: usa nome de arquivo customizado quando informado
                $OutputFile
            } else {
                Get-NomeArquivoEpisodio -Temporada $numero -Episodio $idx
            }
            $caminhoArquivo = Join-Path $temporadaDir $nomeArquivo
            $urlEpisodio = $episodios[$idx - 1]

            Write-Log -Level Info -Message "  Aula $idx/$qtdEpisodios - $nomeArquivo"

            if (Test-ArquivoEpisodioValido -CaminhoArquivo $caminhoArquivo) {
                Write-Log -Level Info -Message '    Arquivo já existe, pulando...'
                $pulados++
                $sucesso++
                continue
            }

            $video = Get-HighestQualityVideoLink -EpisodePageUrl $urlEpisodio
            if ($null -eq $video -or [string]::IsNullOrWhiteSpace($video.Url)) {
                $falha++
                Write-Log -Level Warn -Message "    Não foi possível obter URL do vídeo para a aula $idx ($($temp.Titulo))."
                continue
            }

            # aria2c: usa User-Agent do navegador (equivalente ao --user-agent do script original)
            $ok = Invoke-Aria2cDownload -Url $video.Url -OutputPath $caminhoArquivo `
                -Headers @{ 'User-Agent' = $FirefoxUserAgent } `
                -Connections $Connections -ChunkSize $ChunkSize

            if (-not $ok) {
                Write-Log -Level Warn -Message '    aria2c indisponível ou falhou; tentando download via PowerShell...'
                $ok = Download-Video-PowerShell -Url $video.Url -OutputPath $caminhoArquivo `
                    -Headers (Get-Headers-AnimesOnlineCc-Pagina)
            }

            if ($ok) {
                $sucesso++
                $tamanho = [math]::Round(((Get-Item -LiteralPath $caminhoArquivo).Length / 1MB), 2)
                Write-Log -Level Info -Message "    Download concluído: $caminhoArquivo ($tamanho MB)"
            }
            else {
                $falha++
                Write-Log -Level Warn -Message "    Falha ao baixar aula $idx da $($temp.Titulo)."
            }
        }
    }

    return [pscustomobject]@{
        Total      = $total
        Sucesso    = $sucesso
        Pulados    = $pulados
        Falhas     = $falha
        Temporadas = $selecionadas.Count
    }
}

# ==============================================================================
# MÓDULO ANIMESDIGITAL — Descoberta de episódios (Etapa 14)
# ==============================================================================
# Descobre episódios na página principal, preservando a lógica do animesdigital.ps1:
#   - blockRegex de /video/a/<id>/ (IDs numéricos ou alfanuméricos, barra final opcional);
#   - numberRegexes para ler o número real do HTML (a direção dos IDs varia);
#   - fallback pela ordem de aparição invertida quando o número não estiver visível;
#   - remoção de duplicados por URL e ordenação por Episode.
# Retorna objetos normalizados: { Url; Episode = [int]; NumeroTemporada = 1 }.
function Obter-Episodios {
    param(
        [Parameter(Mandatory = $true)]
        [string]$UrlPrincipal
    )

    try {
        Write-Log -Level Debug -Message "AnimesDigital: acessando página principal: $UrlPrincipal"

        $webRequest = Invoke-WebRequest -Uri $UrlPrincipal -Headers (Get-Headers-AnimesDigital-Lista) -UseBasicParsing
        $html = $webRequest.Content

        $episodios = @()
        # IDs de episódio podem ser alfanuméricos (ex.: 139082ds, 1a3c9c4c5v4)
        # e o último episódio pode vir sem barra final na URL.
        $blockRegex = '<a[^>]*href="(https://animesdigital\.org/video/a/([A-Za-z0-9]+)/?)"[^>]*>.*?</a>'
        $numberRegexes = @(
            '(?is)episode_list_episodes_num[^>]*>\s*(\d+)\s*<',
            '(?is)<div[^>]*class="[^"]*title_anime[^"]*"[^>]*>[^<]*?(\d+)\s*</div>',
            '(?is)(?:alt|title)="[^"]*Epis.{0,12}?(\d+)\s*"'
        )

        $epBlocks = @([regex]::Matches($html, $blockRegex, [System.Text.RegularExpressions.RegexOptions]::Singleline))
        foreach ($block in $epBlocks) {
            # Normaliza a barra final para manter a mesma URL canônica em todo o fluxo
            $url = $block.Groups[1].Value.TrimEnd('/') + '/'
            $numeroEpisodio = 0

            foreach ($pattern in $numberRegexes) {
                $numberMatch = [regex]::Match($block.Value, $pattern)
                if ($numberMatch.Success) {
                    $numeroEpisodio = [int]$numberMatch.Groups[1].Value
                    break
                }
            }

            if ($numeroEpisodio -lt 1) { continue }

            $episodios += [pscustomobject]@{
                Url              = $url
                Episode          = $numeroEpisodio
                NumeroTemporada  = 1
            }
        }

        # Fallback: se o HTML não trouxer o número visível, usar a ordem de aparição
        # invertida (o site lista os episódios do mais novo para o mais antigo).
        if ($episodios.Count -eq 0) {
            $episodeFallback = 1
            for ($i = $epBlocks.Count - 1; $i -ge 0; $i--) {
                $episodios += [pscustomobject]@{
                    Url             = $epBlocks[$i].Groups[1].Value.TrimEnd('/') + '/'
                    Episode         = $episodeFallback
                    NumeroTemporada = 1
                }
                $episodeFallback++
            }
        }

        # Remover duplicados por URL e ordenar pelo número do episódio
        $episodios = @($episodios | Group-Object Url | ForEach-Object {
            $_.Group | Sort-Object Episode | Select-Object -First 1
        } | Sort-Object Episode | ForEach-Object {
            [pscustomobject]@{
                Url             = $_.Url
                Episode         = [int]$_.Episode
                NumeroTemporada = 1
            }
        })

        if ($episodios.Count -eq 0) {
            Write-Log -Level Warn -Message 'AnimesDigital: nenhum episódio encontrado na página principal.'
            return @()
        }

        Write-Log -Level Debug -Message "AnimesDigital: $($episodios.Count) episódio(s) descoberto(s)."
        return $episodios
    }
    catch {
        Write-Log -Level Error -Message "Erro ao acessar URL principal ($UrlPrincipal): $_"
        return @()
    }
}

# Caminho final de um episódio do AnimesDigital: sempre <TemporadaDir>\S01E<Episode>.mp4
function Get-CaminhoEpisodioAnimesDigital {
    param(
        [Parameter(Mandatory = $true)]
        [string]$TemporadaDir,

        [Parameter(Mandatory = $true)]
        [ValidateRange(1, 9999)]
        [int]$Episode
    )

    return Join-Path $TemporadaDir (Get-NomeArquivoEpisodio -Temporada 1 -Episodio $Episode)
}

# ==============================================================================
# MÓDULO ANIMESDIGITAL — Extração da melhor playlist m3u8 (Etapa 15)
# ==============================================================================
# Seleciona a melhor playlist de uma lista de URLs via HEAD (curl), usando
# Content-Range/Content-Length como bandwidth e a resolução da URL como
# desempate: Sort-Object Bandwidth, ResolutionNumber -Descending.
function Select-MelhorM3u8 {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Urls,

        [hashtable]$Headers
    )

    $urlsUnicas = @($Urls | Where-Object { $_ } | Select-Object -Unique)
    if ($urlsUnicas.Count -eq 0) { return $null }

    $allQualities = @()
    foreach ($m3u8Url in $urlsUnicas) {
        $bandwidth = 0
        $resolution = 'unknown'
        $resolutionNumber = 0

        if ($m3u8Url -match '(\d{3,4})p\.m3u8') {
            $resolution = $matches[1] + 'p'
            $resolutionNumber = [int]$matches[1]
        }
        elseif ($m3u8Url -match '/(\d{3,4})/index\.m3u8') {
            $resolution = $matches[1] + 'p'
            $resolutionNumber = [int]$matches[1]
        }

        # HEAD request com os cabeçalhos completos para descobrir bandwidth/tamanho
        try {
            $headFile = Invoke-CurlToTempFile -Url $m3u8Url -Headers $Headers -Suffix '.head' -Head -TimeoutSec 10
            if ($headFile) {
                $headContent = Get-Content -LiteralPath $headFile -Raw -Encoding UTF8
                Remove-Item -LiteralPath $headFile -ErrorAction SilentlyContinue

                if ($headContent -match '(?im)^Content-Range:\s*bytes\s+\d+-(\d+)/(\d+)') {
                    $bandwidth = [int]$matches[2]
                }
                elseif ($headContent -match '(?im)^Content-Length:\s*(\d+)') {
                    $bandwidth = [int]$matches[1]
                }
            }
        }
        catch {
            # HEAD falhou, mas a URL ainda pode ser válida
        }

        Write-Log -Level Debug -Message "AnimesDigital: candidato $resolution (bandwidth: $bandwidth) - $m3u8Url"
        $allQualities += [pscustomobject]@{
            Url              = $m3u8Url
            Bandwidth        = $bandwidth
            Resolution       = $resolution
            ResolutionNumber = $resolutionNumber
        }
    }

    $selected = $allQualities | Sort-Object Bandwidth, ResolutionNumber -Descending | Select-Object -First 1
    Write-Log -Level Debug -Message "AnimesDigital: melhor qualidade selecionada: $($selected.Resolution) (bandwidth: $($selected.Bandwidth)) - $($selected.Url)"
    return $selected.Url
}

# Extrai a melhor playlist m3u8 da página do episódio:
#   - prioriza iframes api.anivideo.net/cdn > api.anivideo.net > outros;
#   - exclui bg.mp4; usa curl para ler o HTML do player;
#   - limpa escapes (\, \u0026, \u003d), descarta URL falsa/background;
#   - preferência máxima por cdn-sv01.maximaimg.online;
#   - retorna "manual" quando não encontra playlist automaticamente, $null em erro.
function Obter-VideoM3u8 {
    param(
        [Parameter(Mandatory = $true)]
        [string]$EpisodePageUrl
    )

    try {
        Write-Log -Level Debug -Message "AnimesDigital: buscando link de vídeo: $EpisodePageUrl"

        $webRequest = Invoke-WebRequest -Uri $EpisodePageUrl -Headers (Get-Headers-AnimesDigital-Pagina -Referer $EpisodePageUrl) -UseBasicParsing
        $html = $webRequest.Content

        if ([string]::IsNullOrEmpty($html)) {
            Write-Log -Level Warn -Message "Página do episódio veio vazia: $EpisodePageUrl"
            return 'manual'
        }

        # Coleta TODOS os iframes, priorizando api.anivideo.net/cdn
        $allIframes = [regex]::Matches($html, '<iframe[^>]*src="([^"]+)"')
        $candidates = @()
        foreach ($ifm in $allIframes) {
            $src = [System.Net.WebUtility]::HtmlDecode($ifm.Groups[1].Value.Trim())
            if ($src -match '^//') { $src = "https:$src" }
            if ([string]::IsNullOrEmpty($src)) { continue }
            if ($src -match 'bg\.mp4') { continue }
            if (-not ($src -match '^https?://')) { continue }

            if ($src -match 'api\.anivideo\.net/cdn/') { $priority = 0 }
            elseif ($src -match 'api\.anivideo\.net') { $priority = 1 }
            else { $priority = 2 }

            $candidates += [pscustomobject]@{ Url = $src; Priority = $priority }
        }

        if ($candidates.Count -eq 0) {
            Write-Log -Level Warn -Message "Iframe do player não encontrado em: $EpisodePageUrl"
            return 'manual'
        }

        $candidates = @($candidates | Sort-Object Priority)
        $m3u8Regex = 'https?:\\?\/\\?\/[^"''\s\}]+m3u8'
        $cdnHeaders = Get-Headers-AnimesDigital-Cdn
        $allValidM3u8 = @()

        foreach ($candidate in $candidates) {
            Write-Log -Level Debug -Message "AnimesDigital: testando iframe: $($candidate.Url)"

            $iframeHeaders = Get-Headers-AnimesDigital-Iframe -Referer $EpisodePageUrl
            $tempIframe = Invoke-CurlToTempFile -Url $candidate.Url -Headers $iframeHeaders -Suffix '.html' -TimeoutSec 30
            if (-not $tempIframe) { continue }

            $iframeHtml = Get-Content -LiteralPath $tempIframe -Raw -Encoding UTF8
            Remove-Item -LiteralPath $tempIframe -ErrorAction SilentlyContinue
            if ([string]::IsNullOrEmpty($iframeHtml)) { continue }

            $m3u8Matches = [regex]::Matches($iframeHtml, $m3u8Regex)
            if ($m3u8Matches.Count -eq 0) { continue }

            $candidateM3u8 = @()
            foreach ($match in $m3u8Matches) {
                $m3u8Url = $match.Value
                # Decodificar escapes unicode e remover barras invertidas (JSON escaping)
                $m3u8Url = $m3u8Url -replace '\\u0026', '&' -replace '\\u003d', '='
                $m3u8Url = $m3u8Url -replace '\\', ''

                # Descartar URL falsa conhecida e playlists de background
                if ($m3u8Url -match 'cdn\.serverotaku01\.co' -or $m3u8Url -match 'bg\.mp4') { continue }
                $candidateM3u8 += $m3u8Url
            }

            if ($candidateM3u8.Count -eq 0) { continue }

            # Preferência máxima: CDN real usada pelo AnimesDigital
            $preferred = @($candidateM3u8 | Where-Object { $_ -match 'cdn-sv01\.maximaimg\.online' })
            if ($preferred.Count -gt 0) {
                Write-Log -Level Debug -Message 'AnimesDigital: CDN preferido encontrado: cdn-sv01.maximaimg.online'
                return Select-MelhorM3u8 -Urls $preferred -Headers $cdnHeaders
            }

            $allValidM3u8 += $candidateM3u8
        }

        $allValidM3u8 = @($allValidM3u8 | Select-Object -Unique)
        if ($allValidM3u8.Count -eq 0) {
            Write-Log -Level Warn -Message 'AnimesDigital: nenhuma playlist m3u8 válida encontrada nos iframes do player.'
            return 'manual'
        }

        return Select-MelhorM3u8 -Urls $allValidM3u8 -Headers $cdnHeaders
    }
    catch {
        Write-Log -Level Error -Message "Erro ao processar $EpisodePageUrl : $_"
        return $null
    }
}

# ==============================================================================
# MÓDULO ANIMESDIGITAL - Fallback Player 2 (Blogspot/Blogger) (Etapa 20)
# ==============================================================================
# Quando o Player FHD (m3u8/HLS) não estiver disponível, tenta os iframes
# Blogspot/Blogger da página do episódio usando o extrator genérico
# Get-BloggerVideoLink e o download direto (aria2c + fallback PowerShell).
function Invoke-AnimesDigitalBlogspotFallback {
    param(
        [Parameter(Mandatory = $true)]
        [string]$EpisodePageUrl,

        [Parameter(Mandatory = $true)]
        [string]$OutputPath,

        [Parameter(Mandatory = $true)]
        [int]$Episode,

        [int]$ParallelLimit = 5,

        [int]$ChunkSize = 1048576
    )

    try {
        $pagina = Invoke-WebRequest -Uri $EpisodePageUrl -Headers (Get-Headers-AnimesDigital-Pagina) -UseBasicParsing
        $blogspotUrls = @(Get-BlogspotUrlsFromHtml -Html $pagina.Content)
        if ($blogspotUrls.Count -eq 0) {
            Write-Log -Level Debug -Message "AnimesDigital: nenhum iframe Blogspot/Blogger encontrado em $EpisodePageUrl"
            return $false
        }

        $headersDownload = @{ 'User-Agent' = $FirefoxUserAgent }
        $headersBlogger = Get-Headers-AnimesOnlineCc-Blogger

        foreach ($blogspotUrl in $blogspotUrls) {
            Write-Log -Level Info -Message "AnimesDigital: tentando Player 2 (Blogspot/Blogger) para o episódio $Episode..."
            $video = Get-BloggerVideoLink -BloggerOrBlogspotUrl $blogspotUrl `
                -Headers $headersBlogger `
                -Episode $Episode `
                -Referer $EpisodePageUrl

            if ($null -eq $video -or [string]::IsNullOrWhiteSpace($video.Url)) {
                Write-Log -Level Debug -Message "AnimesDigital: falha ao extrair vídeo do Blogspot: $blogspotUrl"
                continue
            }

            Write-Log -Level Info -Message "AnimesDigital: Player 2 selecionado: $($video.Qualidade) (itag $($video.Itag))"
            $ok = Invoke-Aria2cDownload -Url $video.Url -OutputPath $OutputPath `
                -Headers $headersDownload -Connections $ParallelLimit -ChunkSize $ChunkSize

            if (-not $ok) {
                Write-Log -Level Debug -Message 'AnimesDigital: aria2c indisponível ou falhou no Player 2; tentando download via PowerShell...'
                $ok = Download-Video-PowerShell -Url $video.Url -OutputPath $OutputPath -Headers $headersDownload
            }

            if ($ok -and (Test-ArquivoEpisodioValido -CaminhoArquivo $OutputPath)) {
                $tamanho = [math]::Round(((Get-Item -LiteralPath $OutputPath).Length / 1MB), 2)
                Write-Log -Level Info -Message "Download concluído: $OutputPath ($tamanho MB)"
                return $true
            }
        }
        return $false
    }
    catch {
        Write-Log -Level Info -Message "Erro ao processar Player 2 (Blogspot/Blogger) em $EpisodePageUrl : $_"
        return $false
    }
}

# ==============================================================================
# MÓDULO ANIMESDIGITAL - Integração com motor Segments e regra -keepTempDir (Etapa 16)
# ==============================================================================
# Fluxo do AnimesDigital: descoberta -> pulo de arquivos válidos -> extração m3u8
# -> Processar-M3u8 (motor Segments). NÃO usa Invoke-Aria2cDownload.
# -keepTempDir: padrão $true mantém <SxxExx>-TEMP; $false remove ao final (por episódio,
# dentro de Processar-M3u8; sem cleanup global de -TEMP neste fluxo).
function Invoke-AnimesDigitalDownload {
    param(
        [Parameter(Mandatory = $true)]
        [string]$UrlPrincipal,

        [Parameter(Mandatory = $true)]
        [string]$TemaDir,

        [Parameter(Mandatory = $true)]
        [string]$TemporadaDir,

        [bool]$KeepTempDir = $true,

        [int]$ParallelLimit = 5,

        [int]$Episodio = 0,         # Etapa 21: 0 = todos; N > 0 = apenas o episódio N

        [string]$DiretorioSaida = '', # Etapa 21: pasta final exata (ou '' para padrão)

        [string]$OutputFile = ''     # Etapa 22: nome do arquivo final (ou '' para padrão)
    )

    $episodios = @(Obter-Episodios -UrlPrincipal $UrlPrincipal)
    if ($episodios.Count -eq 0) {
        throw "Nenhum episódio encontrado na URL informada ($UrlPrincipal). Verifique o link."
    }

    # Etapa 21: filtra pelo número real do episódio antes de criar qualquer pasta
    if ($Episodio -gt 0) {
        $episodios = @($episodios | Where-Object { [int]$_.Episode -eq $Episodio })
        if ($episodios.Count -eq 0) {
            Write-Log -Level Warn -Message "AnimesDigital: episódio $Episodio não encontrado na URL informada ($UrlPrincipal)."
            return [pscustomobject]@{ Total = 1; Sucesso = 0; Pulados = 0; Falhas = 1 }
        }
    }

    $destinoDir = if ([string]::IsNullOrWhiteSpace($DiretorioSaida)) { $TemporadaDir } else { $DiretorioSaida }
    if ([string]::IsNullOrWhiteSpace($DiretorioSaida)) {
        [void](Criar-Diretorio -Caminho $TemaDir)
    }
    [void](Criar-Diretorio -Caminho $destinoDir)

    $total = 0
    $sucesso = 0
    $pulados = 0
    $falha = 0

    $idx = 0
    foreach ($episode in $episodios) {
        $idx++
        $numeroEpisodio = [int]$episode.Episode
        if ($numeroEpisodio -lt 1) { $numeroEpisodio = $idx }

        $outputPath = if (-not [string]::IsNullOrWhiteSpace($OutputFile)) {
            # Etapa 22: usa nome de arquivo customizado quando informado
            Join-Path $destinoDir $OutputFile
        } else {
            Get-CaminhoEpisodioAnimesDigital -TemporadaDir $destinoDir -Episode $numeroEpisodio
        }
        $episodeName = $episode.Url.TrimEnd('/').Split('/')[-1]

        Write-Log -Level Info -Message "  Episódio $numeroEpisodio ($idx/$($episodios.Count)): $episodeName"

        if (Test-ArquivoEpisodioValido -CaminhoArquivo $outputPath) {
            Write-Log -Level Info -Message '    Arquivo já existe, pulando...'
            $pulados++
            $sucesso++
            $total++
            continue
        }

        $total++

        $ok = $false
        $videoUrl = Obter-VideoM3u8 -EpisodePageUrl $episode.Url
        if ($videoUrl -eq 'manual' -or [string]::IsNullOrWhiteSpace($videoUrl)) {
            Write-Log -Level Debug -Message '    Playlist m3u8 não disponível; tentando Player 2 (Blogspot/Blogger).'
        }
        else {
            # Integração: Obter-VideoM3u8 -> Processar-M3u8 (motor Segments)
            # keepTempDir/parallelLimit/referer propagados explicitamente; sem aria2c.
            $ok = Processar-M3u8 -M3u8Url $videoUrl -OutputPath $outputPath `
                -Headers (Get-Headers-AnimesDigital-Cdn) `
                -RefererUrl $episode.Url `
                -ParallelLimit $ParallelLimit `
                -KeepTempDir $KeepTempDir `
                -PreferirWebClient
        }

        # Fallback (Etapa 20): Player 2 (Blogspot/Blogger) quando o Player FHD falhar
        if (-not $ok) {
            $ok = Invoke-AnimesDigitalBlogspotFallback -EpisodePageUrl $episode.Url `
                -OutputPath $outputPath -Episode $numeroEpisodio `
                -ParallelLimit $ParallelLimit -ChunkSize $ChunkSize
        }
        if ($ok) {
            $sucesso++
            Write-Log -Level Info -Message '    Download concluído.'
        }
        else {
            $falha++
            Write-Log -Level Info -Message "    Falha ao processar episódio $numeroEpisodio."
        }
    }

    # Regra -keepTempDir (MEMORY.md): por padrão mantém <SxxExx>-TEMP.
    # Remove-PastasTemporarias só remove quando KeepTempDir=$false E FluxoComSegmentos.
    Remove-PastasTemporarias -Diretorio $destinoDir -KeepTempDir $KeepTempDir -FluxoComSegmentos

    return [pscustomobject]@{
        Total   = $total
        Sucesso = $sucesso
        Pulados = $pulados
        Falhas  = $falha
    }
}

# ==============================================================================
# CONTRATO PARA ADICIONAR NOVOS SITES (Etapa 17)
# ==============================================================================
# Para adicionar um novo site (ex.: MeuSite):
# 1) Crie funções de descoberta/extração (neste arquivo ou em animesdl.site.meusite.ps1
#    dot-sourced de forma condicional), sem duplicar o núcleo:
#    - Descoberta: retorna episódios normalizados
#        [pscustomobject]@{ Url = <string>; Episode = <int>; NumeroTemporada = <int> }
#    - Extração: retorna [pscustomobject]@{ Tipo = 'Direct' | 'Hls'; Url = <string> }
#      (campos extras como Itag/Qualidade são opcionais).
# 2) Reutilize o núcleo comum:
#    - Nomenclatura: Get-NomeArquivoEpisodio / Get-CaminhoDiretorioTemporario
#    - Validação/pulo: Test-ArquivoEpisodioValido
#    - Direto (MP4): Invoke-Aria2cDownload + Download-Video-PowerShell (fallback)
#    - HLS/segmentos: Processar-M3u8 / Download-SegmentosEmParalelo / Invoke-FfmpegConcat
#    - Player Blogspot/Blogger (genérico): Get-BlogspotUrlsFromHtml,
#      Get-BlogspotVideoTokenUrl e Get-BloggerVideoLink (aceita post com múltiplos
#      vídeos via -Episode, iframe base64-encapsulado ou token blogger.com/video.g;
#      devolve { Tipo='Direct'; Url; Itag; Qualidade })
#    - HTTP/headers: New-HeaderSet, Get-CurlHeaderArgs, Invoke-CurlToTempFile, perfis
#    - Logging: Write-Log (Fatal/Summary sempre visíveis; Info/Debug conforme -LogLevel)
# 3) Registre o site:
#    - host em Resolve-Site (auto-detecção por URL);
#    - nome em [ValidateSet] de -Site e nos [ValidateSet] das funções Resolve-*;
#    - case no dispatch da orquestração principal abaixo.
# 4) Saída: sempre S{Temporada:D2}E{Episodio:D2}.mp4 (Get-NomeArquivoEpisodio).
# 5) -keepTempDir: só afeta fluxos com segmentos/HLS; downloads diretos não criam -TEMP.
# 6) -Episodio / -DiretorioSaida (Etapa 21): opcionais, propagados pelo dispatch a
#    ambos os módulos; módulos novos devem aceitá-los (padrão 0 e '') para reuso.

# ------------------------------------------------------------------------------
# ORQUESTRAÇÃO PRINCIPAL (Etapa 17)
# ------------------------------------------------------------------------------
function Write-ResumoFinal {
    param(
        [Parameter(Mandatory = $true)][string]$Site,
        [Parameter(Mandatory = $true)][string]$Tema,
        [Parameter(Mandatory = $true)][string]$TemaDir,
        [Parameter(Mandatory = $true)]$Resultado
    )

    $total = if ($null -ne $Resultado.Total) { [int]$Resultado.Total } else { 0 }
    $sucesso = if ($null -ne $Resultado.Sucesso) { [int]$Resultado.Sucesso } else { 0 }
    $pulados = if ($null -ne $Resultado.Pulados) { [int]$Resultado.Pulados } else { 0 }
    $falhas = if ($null -ne $Resultado.Falhas) { [int]$Resultado.Falhas } else { 0 }

    Write-Log -Level Summary -Message '========================================'
    Write-Log -Level Summary -Message '  Download concluído!'
    Write-Log -Level Summary -Message '========================================'
    Write-Log -Level Summary -Message "Site: $Site"
    Write-Log -Level Summary -Message "Tema: $Tema"
    Write-Log -Level Summary -Message "Diretório: $TemaDir"
    Write-Log -Level Summary -Message "Total de episódios: $total"
    Write-Log -Level Summary -Message "Com sucesso (inclui pulados): $sucesso"
    Write-Log -Level Summary -Message "Pulados (já existentes): $pulados"
    Write-Log -Level Summary -Message "Falhas: $falhas"
}

try {
    Write-Log -Level Info -Message "Site: $SiteResolvido | Tema: $Tema | URL: $URL"
    Write-Log -Level Info -Message "Temporada: $TemporadaResolvida | Episodio: $Episodio (0=todos) | keepTempDir efetivo: $keepTempDirEfetivo | parallelLimit: $parallelLimit | DownloadEngine: $DownloadEngine"
    if (-not [string]::IsNullOrWhiteSpace($DiretorioSaidaEfetiva)) {
        Write-Log -Level Info -Message "Diretório de saída customizado: $DiretorioSaidaEfetiva"
    }
    if (-not [string]::IsNullOrWhiteSpace($OutputFileEfetivo)) {
        Write-Log -Level Info -Message "Nome de arquivo de saída customizado: $OutputFileEfetivo"
    }

    # Etapa 22: -Temporada All + -Episodio + -OutputFile múltiplas temporadas
    if ($SiteResolvido -eq 'AnimesOnlineCC' -and -not [string]::IsNullOrWhiteSpace($OutputFileEfetivo) -and $Episodio -gt 0 -and $TemporadaResolvida -ieq 'All') {
        try {
            $temporadas = @(Obter-TemporadasEAcoes -UrlPrincipal $URL) | Out-Null
            if ($temporadas.Count -gt 1) {
                $continua = Confirmar-OutputFileMultiTemporada -QuantidadeTemporadas $temporadas.Count -Episodio $Episodio -OutputFile $OutputFileEfetivo
                if (-not $continua) {
                    Write-Log -Level Summary -Message 'Operação cancelada pelo usuário (conforme resposta No). Nenhum download foi iniciado.'
                    exit 0
                }
            }
        } catch {
            Write-Log -Level Warn -Message "Não foi possível verificar a quantidade de temporadas para confirmação: $_"
        }
    }

    # Estrutura de diretórios: criada pelos módulos SOMENTE após confirmar que a
    # temporada/conteúdo solicitado existe (evita criar pasta do Tema em falhas de validação).
    $resultado = $null
    switch ($SiteResolvido) {
        'AnimesOnlineCC' {
            # keepTempDir não tem efeito (download direto, sem -TEMP)
            $resultado = Invoke-AnimesOnlineCcDownload -UrlPrincipal $URL -TemaDir $TemaDir `
                -Temporada $TemporadaResolvida -Connections $ConnectionsPerServer -ChunkSize $ChunkSize `
                -Episodio $Episodio -DiretorioSaida $DiretorioSaidaEfetiva -OutputFile $OutputFileEfetivo
        }
        'AnimesDigital' {
            # Fluxo HLS/Segments; -keepTempDir padrão mantém <SxxExx>-TEMP
            $resultado = Invoke-AnimesDigitalDownload -UrlPrincipal $URL -TemaDir $TemaDir -TemporadaDir $TemporadaDir `
                -KeepTempDir $keepTempDirEfetivo -ParallelLimit $parallelLimit `
                -Episodio $Episodio -DiretorioSaida $DiretorioSaidaEfetiva -OutputFile $OutputFileEfetivo
        }
        default {
            throw "Site não suportado no dispatch: '$SiteResolvido'."
        }
    }

    Write-ResumoFinal -Site $SiteResolvido -Tema $Tema -TemaDir $TemaDir -Resultado $resultado
}
catch {
    Write-Log -Level Fatal -Message "Erro fatal: $_"
    exit 1
}
