<#
.SYNOPSIS
    Download unificado de vídeos de episódios de animes para estudo.
.DESCRIPTION
    Script PowerShell que baixa vídeos de plataformas AnimesOnlineCC (download direto MP4 via aria2c)
    e AnimesDigital (streaming HLS/DASH com concatenação de segmentos). Suporta múltiplas Seasons,
    download paralelo, logs detalhados e fallback automático para Player 2/Blogger.
.PARAMETER Anime
    Nome do diretório onde os vídeos serão salvos. Também usado como parte do nome do arquivo.
.PARAMETER URL
    URL principal do anime (página da lista de episódios ou Season). O script detecta
    automaticamente o site, ou use -Site para override manual.
.PARAMETER Season
    Número da Season a ser baixada, ou "All" para baixar todas as Seasons.
    No AnimesDigital, a Season NÃO é usada para buscar/listar episódios no site (o site não organiza Seasons na URL);
    porém o valor informado é usado para nomear/salvar os arquivos e a pasta (ex.: -Season 2 => Temporada 2 / S02E10.mp4).
    No AnimesDigital, -Season All é tratado como 1 para nomeação/pasta (com aviso).
.PARAMETER Site
    Site alvo: Auto (padrão - auto-detecção), AnimesOnlineCC, AnimesDigital ou MeusAnimes.
.PARAMETER Episode
    0 (padrão) = baixa todos os episódios; N, N,M,... ou faixa inclusiva A..B (ex.: 1..3, 3..1,
    "1..3", "1..3,7") = baixa somente os episódios especificados (valores duplicados são deduplicados
    e ordenados crescentemente; 0 não pode ser combinado com outros números). Para AnimesOnlineCC,
    usa índice sequencial por Season. Para AnimesDigital, usa o número real do episódio. Quando
    alguns números não existem, baixa os existentes e avisa os ausentes; se nenhum existir, não cria pastas.
.PARAMETER OutputDir
    Pasta BASE personalizada para salvamento dos arquivos. O script sempre anexa
    <Anime>\Temporada X ao caminho informado (ex.: -OutputDir "Z:\Animes" -Anime "Bleach"
    -Season 1 => "Z:\Animes\Bleach\Temporada 1\"). Se omitido, usa o diretório atual como base.
.PARAMETER OutputFile
    Nome customizado do arquivo final (apenas com um único número em -Episode). Substitui padrão S01E01.mp4.
.PARAMETER KeepTempDir
    $true (padrão) = mantém pasta temporária <Episode>-TEMP; $false = remove após download.
    Apenas afeta AnimesDigital (sites com download por segmentos).
.PARAMETER ParallelLimit
    Número máximo de downloads/conexões paralelas (padrão: 5).
.PARAMETER DownloadEngine
    Motor de download: "Segments" (padrão) ou "Aria2c". Aria2c não aplicável a AnimesDigital.
.PARAMETER LogLevel
    Nível de detalhe dos logs: "None" (padrão), "Info", ou "Debug".
.PARAMETER LogFile
    Arquivo para salvar logs. Requer -LogLevel Info ou Debug.
.EXAMPLE
    # Download de todos os episódios da Season 1
    .\animesdl.ps1 -Anime "Overgeared" -URL "https://animesonlinecc.to/anime/overgeared" -Season 1

.EXAMPLE
    # Download de Seasons múltiplas
    .\animesdl.ps1 -Anime "Solo Leveling" -URL "https://animesdigital.org/solo-leveling" -Season All

.EXAMPLE
    # Download de episódio específico com logs de debug
    .\animesdl.ps1 -Anime "Bleach" -URL "https://animesonlinecc.to/bleach" -Season 1 -Episode 5 -LogLevel Debug

.EXAMPLE
    # Download de múltiplos episódios da mesma Season
    .\animesdl.ps1 -Anime "Bleach" -URL "https://animesonlinecc.to/bleach" -Season 1 -Episode 1,2 -LogLevel Debug -ParallelLimit 16

.EXAMPLE
    # Download de uma faixa inclusiva de episódios (1, 2 e 3)
    .\animesdl.ps1 -Anime "Bleach" -URL "https://animesonlinecc.to/bleach" -Season 1 -Episode 1..3 -LogLevel Debug

.EXAMPLE
    # Download com pasta base de saída personalizada e limite de paralelismo
    # => C:\Vídeos\Studies\My Hero Academia\Temporada 1\
    .\animesdl.ps1 -Anime "My Hero Academia" -URL "https://animesdigital.org/my-hero-academia" -Season 1 -ParallelLimit 3 -OutputDir "C:\Vídeos\Studies"

.EXAMPLE
    # Download com nome de arquivo customizado
    .\animesdl.ps1 -Anime "Cyberpunk" -URL "https://animesdigital.org/cyberpunk" -Season 1 -Episode 6 -OutputFile "episódio06"

.EXAMPLE
    # Download removendo pasta temporária
    .\animesdl.ps1 -Anime "Rebirth of the Urban Battalion" -URL "https://animesdigital.org/..." -Season 1 -KeepTempDir $false

.LINK
    https://github.com/seu-repositorio/animesdl
#>
# PowerShell Script 5.1 - Download unificado de vídeos de episódios (animesdl.ps1)

# ==============================================================================
# PARÂMETROS
# ==============================================================================
param(
    [Parameter(Mandatory = $true)]
    [string]$Anime,          # Nome do diretório do Anime, ex.: "Overgeared"

    [Parameter(Mandatory = $true)]
    [string]$URL,           # URL principal do Anime/Season

    [Parameter(Mandatory = $true)]
    [string]$Season,     # Número da Season ou "All" (AnimesOnlineCC)

    [Parameter(Mandatory = $false)]
    [ValidateSet('Auto', 'AnimesOnlineCC', 'AnimesDigital', 'MeusAnimes')]
    [string]$Site = 'Auto', # Detecção automática ou override manual

    [Parameter(Mandatory = $false)]
    [bool]$KeepTempDir = $true, # Manter pasta <Episódio>-TEMP ao final (sites com segmentos)

    [Parameter(Mandatory = $false)]
    [ValidateRange(1, 2147483647)]
    [int]$ParallelLimit = 5, # Segmentos/conexões em paralelo

    [Parameter(Mandatory = $false)]
    [ValidateSet('Segments', 'Aria2c')]
    [string]$DownloadEngine = 'Segments', # Motor preparado para uso futuro/expansão

    [Parameter(Mandatory = $false)]
    [ValidateSet('None', 'Info', 'Debug')]
    [string]$LogLevel = 'None', # Política de log na console

    [Parameter(Mandatory = $false)]
    [string]$LogFile,           # Arquivo de log (exige -LogLevel Info ou Debug)

    [Parameter(Mandatory = $false)]
    [object[]]$Episode = @(0), # 0 = todos; N, N,M,... ou faixa A..B (array nativo ou string; Etapas 21, 23 e 24)

    [Parameter(Mandatory = $false)]
    [string]$OutputDir,    # Pasta BASE de saída; o script anexa <Anime>\Temporada X

    [Parameter(Mandatory = $false)]
    [string]$OutputFile         # Nome do arquivo final (Etapa 22; somente com -Episode)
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
$ConnectionsPerServer = $ParallelLimit # Conexões/splits por URL (aria2c -x e -s), alinhado a -ParallelLimit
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
        [ValidateSet('Auto', 'AnimesOnlineCC', 'AnimesDigital', 'MeusAnimes')]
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
    if ($hostLower -eq 'meusanimes.blog' -or $hostLower.EndsWith('.meusanimes.blog')) {
        return 'MeusAnimes'
    }

    throw "Não foi possível detectar o site automaticamente pela URL '$Url'. Informe -Site (AnimesOnlineCC, AnimesDigital ou MeusAnimes)." 
}

# Retorna [int] (Season específica) ou 'All' (todas no AnimesOnlineCC).
# AnimesDigital: -Season é ignorado na BUSCA no site, mas usado para nomeação/pasta.
#   - inteiro positivo -> usa esse número (ex.: 2 => Temporada 2 / S02E...)
#   - 'All' -> fallback para 1 (com aviso), mantendo padrão atual
function Resolve-Season {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('AnimesOnlineCC', 'AnimesDigital', 'MeusAnimes')]
        [string]$Site,

        [Parameter(Mandatory = $true)]
        [string]$Season
    )

    $valor = $Season.Trim()

    if ($Site -eq 'AnimesDigital') {
        # O site não organiza Seasons na página: a busca/listagem ignora -Season.
        # Porém o valor é usado para nomeação/pasta de saída.
        if ($valor -ieq 'All') {
            Write-Log -Level Warn -Message "O AnimesDigital não possui Temporadas no site; 'All' foi tratado como 1 para nomeação/pasta (pasta 'Temporada 1')."
            return 1
        }
        if ($valor -match '^\d+$') {
            $numero = [int]$valor
            if ($numero -lt 1) {
                throw "Número de Temporada inválido em -Season '$Season'. Informe um inteiro positivo ou 'All'."
            }
            if ($numero -ne 1) {
                Write-Log -Level Info -Message "AnimesDigital: -Season $numero será usado apenas para nomeação/pasta (Temporada $numero / S$('{0:D2}' -f $numero)E...). A busca de episódios no site continua ignorando a Temporada."
            }
            return $numero
        }
        throw "Valor inválido em -Season '$Season'. Para AnimesDigital informe um inteiro positivo (ex.: 1) ou 'All'."
    }

    # AnimesOnlineCC / MeusAnimes: número específico ou 'All'
    if ($valor -ieq 'All') {
        return 'All'
    }
    if ($valor -match '^\d+$') {
        $numero = [int]$valor
        if ($numero -lt 1) {
            throw "Número de Temporada inválido em -Season '$Season'. Informe um inteiro positivo ou 'All'."
        }
        return $numero
    }

    throw "Valor inválido em -Season '$Season'. Para $Site informe um número (ex.: 1) ou 'All'." 
}

# No AnimesOnlineCC o parâmetro é desprezado (download direto, sem pasta -TEMP).
# Retorna $false para indicar "sem gestão de pasta -TEMP" nesse site.
function Resolve-KeepTempDir {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('AnimesOnlineCC', 'AnimesDigital', 'MeusAnimes')]
        [string]$Site,

        [Parameter(Mandatory = $true)]
        [bool]$KeepTempDir
    )

    if ($Site -eq 'AnimesOnlineCC' -or $Site -eq 'MeusAnimes') {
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

# Etapa 24: converte um token numérico de -Episode com verificação de estouro
function Convert-EpisodeNumero {
    param(
        [string]$Texto
    )

    $numero = 0
    if (-not [int]::TryParse($Texto, [ref]$numero)) {
        throw "Número de episódio inválido em -Episode: $Texto. Informe valores entre 0 e 9999."
    }
    return $numero
}

# Etapa 24: expande listas e faixas inclusivas A..B de -Episode.
# Aceita arrays nativos do PowerShell (-Episode 1..3) e strings (-Episode "1..3",
# "1..3,7"), inclusive em chamadas via powershell.exe -File.
function Expand-EpisodeTokens {
    param(
        [object[]]$Entrada
    )

    $resultado = New-Object 'System.Collections.Generic.List[int]'
    foreach ($item in @($Entrada)) {
        if ($null -eq $item) {
            throw "Valor inválido em -Episode: ''. Informe N, N,M,... ou uma faixa A..B (ex.: 1..3)."
        }
        if ($item -is [System.Collections.IEnumerable] -and $item -isnot [string]) {
            foreach ($n in @(Expand-EpisodeTokens -Entrada @($item))) {
                [void]$resultado.Add([int]$n)
            }
            continue
        }

        $tokens = if ($item -is [string]) {
            @($item -split ',' | ForEach-Object { $_.Trim() })
        }
        else {
            @([string]$item)
        }

        foreach ($token in $tokens) {
            if ($token -match '^(-?\d+)(?:\.\.(-?\d+))?$') {
                $inicio = Convert-EpisodeNumero -Texto $Matches[1]
                $fim = if (-not [string]::IsNullOrEmpty($Matches[2])) {
                    Convert-EpisodeNumero -Texto $Matches[2]
                }
                else { $inicio }
                foreach ($limite in @($inicio, $fim)) {
                    if ($limite -lt 0 -or $limite -gt 9999) {
                        throw "Número de episódio inválido em -Episode: $limite. Informe valores entre 0 e 9999."
                    }
                }
                $menor = [Math]::Min($inicio, $fim)
                $maior = [Math]::Max($inicio, $fim)
                for ($n = $menor; $n -le $maior; $n++) {
                    [void]$resultado.Add($n)
                }
                continue
            }
            throw "Valor inválido em -Episode: '$token'. Informe N, N,M,... ou uma faixa A..B (ex.: 1..3)."
        }
    }
    return $resultado.ToArray()
}

# Etapas 23 e 24: normaliza -Episode (0 = todos; N, N,M,... ou faixa A..B).
# Deduplica e ordena crescentemente; 0 não pode ser combinado com números > 0.
# O retorno deve sempre ser capturado com @(...) para preservar o formato de lista.
function Resolve-Episodes {
    param(
        [object[]]$Episode = @(0)
    )

    $lista = @(Expand-EpisodeTokens -Entrada $Episode)
    if ($lista.Count -eq 0) { return @(0) }

    $temTodos = @($lista | Where-Object { $_ -eq 0 }).Count -gt 0
    $temEspecificos = @($lista | Where-Object { $_ -gt 0 }).Count -gt 0
    if ($temTodos -and $temEspecificos) {
        throw 'O valor 0 em -Episode significa "todos os episódios" e não pode ser combinado com números específicos.'
    }
    if ($temTodos) { return @(0) }

    return @($lista | Sort-Object -Unique)
}

# Etapa 23: formata a lista de episódios para logs e mensagens ao usuário
function Format-Episodes {
    param(
        [int[]]$Episode = @(0)
    )

    $lista = @($Episode)
    if ($lista.Count -eq 0 -or ($lista.Count -eq 1 -and [int]$lista[0] -eq 0)) {
        return 'todos'
    }
    return ($lista -join ', ')
}

# Etapa 22 (restrição na Etapa 23): valida que -OutputFile depende de um único -Episode
function Test-ParametrosOutputFile {
    param(
        [string]$OutputFile,
        [int[]]$Episode = @(0)
    )

    if (-not [string]::IsNullOrWhiteSpace($OutputFile)) {
        $lista = @($Episode | Sort-Object -Unique)
        if ($lista.Count -eq 1 -and [int]$lista[0] -le 0) {
            throw 'O parâmetro -OutputFile só pode ser utilizado em conjunto com -Episode.'
        }
        if ($lista.Count -ne 1 -or [int]$lista[0] -le 0) {
            throw 'O parâmetro -OutputFile só pode ser utilizado em conjunto com um único episódio em -Episode.'
        }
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

# Etapa 22 (lista na Etapa 23): confirmação para -Season All + -Episode + -OutputFile múltiplas Seasons
function Confirmar-OutputFileMultiSeason {
    param(
        [int]$QuantidadeSeasons,
        [int[]]$Episode = @(0),
        [string]$OutputFile
    )

    $rotuloEpisodios = Format-Episodes -Episode $Episode
    $mensagem = "Atenção: o AnimesOnlineCC possui $QuantidadeSeasons Temporadas(s) na URL. " +
        "Com -Season All e -Episode $rotuloEpisodios, o script fará o download do respectivo episódio $rotuloEpisodios " +
        "de cada Temporada e todos os arquivos terão o mesmo nome: '$OutputFile'."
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
        [ValidateSet('AnimesOnlineCC', 'AnimesDigital', 'MeusAnimes')]
        [string]$Site,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Segments', 'Aria2c')]
        [string]$DownloadEngine
    )

    if ($Site -eq 'AnimesDigital' -and $DownloadEngine -eq 'Aria2c') {
        Write-Log -Level Warn -Message "O AnimesDigital ainda não utiliza o motor 'Aria2c'; o download de segmentos seguirá em 'Segments'."
    }
}

# Resolve -OutputDir para um caminho utilizável no contexto atual.
# Se a letra de unidade informada não existir no perfil do usuário atual (ex.: script
# executando como Administrador) mas estiver mapeada como unidade de rede no HKCU,
# substitui a letra pelo caminho UNC correspondente.
function Resolve-OutputDirEfetiva {
    param(
        [string]$OutputDir
    )

    if ([string]::IsNullOrWhiteSpace($OutputDir)) {
        return ''
    }

    $outputDirNormalizado = $OutputDir.Trim()
    $outputDirResolvido = $outputDirNormalizado

    # a) Verifica se uma letra de unidade foi fornecida no path
    if ($outputDirNormalizado -match '^[a-zA-Z]:') {
        $unidadeOutputDir = $Matches[0].Substring(0, 1).ToUpperInvariant()
        $deviceId = "${unidadeOutputDir}:"

        # a.1) Verifica se a unidade aparece nos discos lógicos do perfil/ambiente atual
        $discoLocal = $null
        try {
            $discoLocal = Get-CimInstance -ClassName Win32_LogicalDisk -ErrorAction Stop |
                Where-Object { $_.DeviceID -ieq $deviceId } |
                Select-Object -First 1
        }
        catch {
            Write-Log -Level Warn -Message "Nao foi possivel consultar unidades locais (Win32_LogicalDisk): $_. Tentando verificar mapeamentos de rede."
        }

        if ($null -ne $discoLocal) {
            # a.1.1) Unidade local/perfil atual encontrada: segue processamento normal
            Write-Log -Level Debug -Message "OutputDir usa unidade local/perfil atual '$deviceId'; mantendo caminho informado."
        }
        else {
            # a.1.2) Unidade não encontrada localmente: verificar mapeamentos de rede do usuário
            $mapeamentoRede = $null
            try {
                if (Test-Path -LiteralPath 'HKCU:\Network') {
                    $mapeamentoRede = Get-ChildItem -Path 'HKCU:\Network' -ErrorAction Stop |
                        ForEach-Object {
                            $props = Get-ItemProperty -LiteralPath $_.PSPath -ErrorAction Stop
                            [pscustomobject]@{
                                Name       = [string]$_.PSChildName
                                RemotePath = [string]$props.RemotePath
                            }
                        } |
                        Where-Object { $_.Name -ieq $unidadeOutputDir } |
                        Select-Object -First 1
                }
            }
            catch {
                Write-Log -Level Warn -Message "Nao foi possivel consultar unidades de rede mapeadas (HKCU:\Network): $_"
            }

            if ($null -ne $mapeamentoRede -and -not [string]::IsNullOrWhiteSpace($mapeamentoRede.RemotePath)) {
                # a.1.2.1) Unidade de rede mapeada no perfil do usuário: usar caminho UNC
                $remotePath = $mapeamentoRede.RemotePath.TrimEnd('\')
                $outputDirResolvido = $outputDirNormalizado -replace '^[a-zA-Z]:', $remotePath
                Write-Log -Level Warn -Message "Unidade '$deviceId' nao foi encontrada no contexto atual, mas existe mapeamento de rede para '$remotePath'. Usando caminho UNC: $outputDirResolvido"
            }
            else {
                Write-Log -Level Warn -Message "Unidade '$deviceId' informada em -OutputDir nao foi encontrada no perfil atual nem em mapeamentos de rede HKCU. O caminho sera usado como informado: $outputDirNormalizado"
            }
        }
    }
    # a.2) Sem letra de unidade: segue processamento normal

    if ([System.IO.Path]::IsPathRooted($outputDirResolvido)) {
        return $outputDirResolvido
    }

    return (Join-Path (Get-Location) $outputDirResolvido)
}

# Retorna caminhos-base. Para AnimesOnlineCC/MeusAnimes, SeasonDir é $null até a descoberta das Seasons.
function Resolve-CaminhosBase {
    param(
        [Parameter(Mandatory = $true)]
        [string]$BaseDir,

        [Parameter(Mandatory = $true)]
        [string]$Anime,

        [Parameter(Mandatory = $true)]
        [ValidateSet('AnimesOnlineCC', 'AnimesDigital', 'MeusAnimes')]
        [string]$Site,

        [int]$SeasonNumero = 1
    )

    $AnimeDir = Join-Path $BaseDir $Anime
    $SeasonDir = $null
    $NomeSeason = "Temporada $SeasonNumero"

    if ($Site -eq 'AnimesDigital') {
        $CaminhosSeasonDir = Join-Path $AnimeDir $NomeSeason
        $SeasonDir = $CaminhosSeasonDir
    }
    elseif ($SeasonNumero -gt 0) {
        # AnimesOnlineCC / MeusAnimes: Season conhecida (número específico)
        $SeasonDir = Join-Path $AnimeDir $NomeSeason
    }
    # AnimesOnlineCC / MeusAnimes + All: SeasonDir fica $null;

    return [pscustomobject]@{
        AnimeDir  = $AnimeDir
        SeasonDir = $SeasonDir
    }
}

# Reaplica a regra de -OutputDir no contexto de um módulo (chamada direta):
# -OutputDir é pasta BASE, logo o destino final é <OutputDir>\<Anime>\Temporada N.
# O nome do Anime é obtido da folha de $AnimeDir, que já foi resolvido pelo chamador.
function Resolve-DiretoriosModulo {
    param(
        [Parameter(Mandatory = $true)]
        [string]$AnimeDir,

        [string]$SeasonDir = '',

        [Parameter(Mandatory = $true)]
        [ValidateSet('AnimesOnlineCC', 'AnimesDigital', 'MeusAnimes')]
        [string]$Site,

        [int]$SeasonNumero = 1,

        [string]$OutputDir = ''
    )

    if ([string]::IsNullOrWhiteSpace($OutputDir)) {
        return [pscustomobject]@{
            AnimeDir  = $AnimeDir
            SeasonDir = $SeasonDir
        }
    }

    $nomeAnime = Split-Path -Path $AnimeDir -Leaf
    return Resolve-CaminhosBase -BaseDir $OutputDir -Anime $nomeAnime -Site $Site -SeasonNumero $SeasonNumero
}

# ------------------------------------------------------------------------------
# Aplicação da resolução de parâmetros (somente cálculo local, sem rede/downloads)
# ------------------------------------------------------------------------------
try {
    Test-ParametrosLog -LogLevel $LogLevel -LogFile $LogFile | Out-Null
    Initialize-Log -LogLevel $LogLevel -LogFile $LogFile

    $EpisodeResolvido = @(Resolve-Episodes -Episode $Episode)
    Test-ParametrosOutputFile -OutputFile $OutputFile -Episode $EpisodeResolvido | Out-Null
    $OutputFileEfetivo = Resolve-OutputFile -OutputFile $OutputFile

    $SiteResolvido = Resolve-Site -Url $URL -Site $Site
    $SeasonResolvida = Resolve-Season -Site $SiteResolvido -Season $Season
    $KeepTempDirEfetivo = Resolve-KeepTempDir -Site $SiteResolvido -KeepTempDir $KeepTempDir

    Test-DownloadEngineCompativel -Site $SiteResolvido -DownloadEngine $DownloadEngine

    # -OutputDir é a pasta BASE dos downloads: o script SEMPRE anexa <Anime>\Temporada N,
    # mantendo a estrutura padrão exigida pelo MEMORY.md (ex.: Z:\Animes\Bleach\Temporada 1\).
    # Também resolve letra de unidade de rede mapeada (HKCU\Network) para UNC quando
    # a unidade não existe no contexto atual (ex.: execução como Administrador).
    $OutputDirEfetiva = ''
    $BaseDirEfetivo = $BaseDir
    if (-not [string]::IsNullOrWhiteSpace($OutputDir)) {
        $OutputDirEfetiva = Resolve-OutputDirEfetiva -OutputDir $OutputDir
        $BaseDirEfetivo = $OutputDirEfetiva
    }

    $SeasonNumeroParaCaminho = if ($SeasonResolvida -eq 'All') { 1 } else { [int]$SeasonResolvida }
    $CaminhosBase = Resolve-CaminhosBase -BaseDir $BaseDirEfetivo -Anime $Anime -Site $SiteResolvido -SeasonNumero $SeasonNumeroParaCaminho
    $AnimeDir = $CaminhosBase.AnimeDir
    $SeasonDir = $CaminhosBase.SeasonDir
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

# MeusAnimes - pagina do anime/episodio
function Get-Headers-MeusAnimes-Pagina {
    param([string]$Referer = 'https://meusanimes.blog/')

    return New-HeaderSet -Accept 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8' `
                         -AcceptLanguage 'pt-BR,pt;q=0.9,en-US;q=0.8,en;q=0.7' `
                         -Referer $Referer -FetchDest 'document' -FetchMode 'navigate' -FetchSite 'same-origin' `
                         -SemHeadersRestritos
}

# MeusAnimes - API get-video.php (serv*.meusdoramas.club)
function Get-Headers-MeusAnimes-Api {
    param([string]$Referer = 'https://serv01.meusdoramas.club/')

    return @{
        'User-Agent'      = $FirefoxUserAgent
        'Accept'          = 'application/json, text/plain, */*'
        'Accept-Language' = 'pt-BR,pt;q=0.9,en-US;q=0.8,en;q=0.7'
        'Referer'         = $Referer
    }
}

# MeusAnimes - paginas do player/embed (serv*/e/, iframe.php, video.meusdoramas.club)
function Get-Headers-MeusAnimes-Embed {
    param([string]$Referer = 'https://meusanimes.blog/')

    return New-HeaderSet -Accept 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8' `
                         -AcceptLanguage 'pt-BR,pt;q=0.9,en-US;q=0.8,en;q=0.7' `
                         -Referer $Referer -FetchDest 'iframe' -FetchMode 'navigate' -FetchSite 'cross-site' `
                         -SemHeadersRestritos
}

# ==============================================================================
# MÓDULO ANIMESONLINECC — Descoberta e filtro de Seasons (Etapa 12)
# ==============================================================================
# Descobre Seasons e episódios na página principal, preservando a descoberta
# automática do animesonlinecc.ps1 e normalizando o retorno para objetos:
#   { Numero = [int]; Titulo = [string]; UrlSeason = [string]; Episodes = [string[]] }
# Os episódios são mantidos em ordem sequencial (índice 1..N por Season),
# usados posteriormente com Get-NomeArquivoEpisode -Season <Numero> -Episode <indice>.
function Obter-SeasonsEAcoes {
    param(
        [Parameter(Mandatory = $true)]
        [string]$UrlPrincipal
    )

    try {
        Write-Log -Level Debug -Message "AnimesOnlineCC: acessando página principal: $UrlPrincipal"

        $webRequest = Invoke-WebRequest -Uri $UrlPrincipal -Headers (Get-Headers-AnimesOnlineCc-Pagina) -UseBasicParsing
        $html = $webRequest.Content

        # Divide o HTML pelos blocos de Season (<div class="se-c">);
        # cada parte após o índice 0 corresponde ao conteúdo de uma Season
        $partes = $html -split '<div class="se-c">'
        $resultado = @()

        for ($i = 1; $i -lt $partes.Count; $i++) {
            $tempHtml = $partes[$i]

            # Número da Season: <span class="se-t ...">N</span>
            $numMatch = [regex]::Match($tempHtml, '<span class="se-t[^"]*">(\d+)</span>')
            $numeroSeason = if ($numMatch.Success) { [int]$numMatch.Groups[1].Value } else { 0 }

            # Título da Season: <span class="title">Season N</span>
            $tituloMatch = [regex]::Match($tempHtml, '<span class="title">([^<]+)</span>')
            $tituloSeason = if ($tituloMatch.Success) { $tituloMatch.Groups[1].Value.Trim() } else { "Temporada $numeroSeason" }

            # Links de episódio: <a href="URL">Episode N</a>
            # (o link da imagem vem antes e não contém "Episode" no texto)
            $Episodes = [regex]::Matches($tempHtml, '<a href="([^"]+)">Episodio[^<]*</a>')
            $listaEpisodes = @()
            foreach ($epMatch in $Episodes) {
                $listaEpisodes += ConvertFrom-HtmlEntities -InputString $epMatch.Groups[1].Value
            }

            $resultado += [pscustomobject]@{
                Numero       = $numeroSeason
                Titulo       = $tituloSeason
                UrlSeason = $UrlPrincipal
                Episodes    = $listaEpisodes
            }
        }

        Write-Log -Level Debug -Message "AnimesOnlineCC: $($resultado.Count) Temporada(s) descoberta(s)."
        return $resultado
    }
    catch {
        Write-Log -Level Error -Message "Erro ao descobrir temporadas e episódios: $_"
        return @()
    }
}

# Aplica o filtro de -Season sobre a lista normalizada:
#   'All' → todas; número → apenas a Season correspondente.
# Lança erro claro se a Season solicitada não existir na página.
function Filtrar-Seasons {
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Seasons,

        [Parameter(Mandatory = $true)]
        [object]$Season
    )

    if ([string]$Season -ieq 'All') {
        Write-Log -Level Debug -Message "AnimesOnlineCC: processando todas as $($Seasons.Count) Temporada(s)."
        return $Seasons
    }

    $numeroDesejado = [int]$Season
    $filtradas = @($Seasons | Where-Object { [int]$_.Numero -eq $numeroDesejado })

    if ($filtradas.Count -eq 0) {
        $disponiveis = ($Seasons | ForEach-Object { $_.Numero }) -join ', '
        if ([string]::IsNullOrWhiteSpace($disponiveis)) { $disponiveis = 'nenhuma' }
        throw "A Temporada $numeroDesejado não foi encontrada na página. Temporadas disponíveis: $disponiveis."
    }

    Write-Log -Level Debug -Message "AnimesOnlineCC: Temporada $numeroDesejado selecionada ($($filtradas[0].Episodes.Count) episódio(s))."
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
        Write-Log -Level Debug -Message "AnimesOnlineCC: buscando conteúdo da episódio: $EpisodePageUrl"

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

# Fluxo completo do AnimesOnlineCC: descoberta -> filtro de Season ->
# pulo de arquivos válidos -> extração da melhor qualidade -> download direto
# (aria2c com fallback PowerShell). Não cria nem remove pastas -TEMP:
# -KeepTempDir não tem efeito neste site (vídeo MP4 direto, sem segmentos).
# Retorna { Total; Sucesso; Pulados; Falhas; Seasons }.
function Invoke-AnimesOnlineCcDownload {
    param(
        [Parameter(Mandatory = $true)]
        [string]$UrlPrincipal,

        [Parameter(Mandatory = $true)]
        [string]$AnimeDir,

        [Parameter(Mandatory = $true)]
        [object]$Season,

        [int]$Connections = 5,

        [int]$ChunkSize = 1048576,

        [int[]]$Episode = @(0),    # Etapa 23: 0 = todos; N, N,M,... = episódios selecionados

        [string]$OutputDir = '',  # Pasta BASE (ou '' para usar $AnimeDir já resolvido)

        [string]$OutputFile = ''     # Etapa 22: nome do arquivo final (ou '' para padrão)
    )

    $Seasons = @(Obter-SeasonsEAcoes -UrlPrincipal $UrlPrincipal)
    if ($Seasons.Count -eq 0) {
        throw "Nenhuma Temporada encontrada na URL informada ($UrlPrincipal). Verifique o link."
    }

    $selecionadas = @(Filtrar-Seasons -Seasons $Seasons -Season $Season)
    if ($selecionadas.Count -eq 0) {
        throw "Nenhuma Temporada corresponde a '$Season' na URL informada ($UrlPrincipal)."
    }

    # -OutputDir é pasta BASE: <OutputDir>\<Anime>\Temporada N (sempre preserva <Anime>)
    $diretorios = Resolve-DiretoriosModulo -AnimeDir $AnimeDir -SeasonDir '' -Site 'AnimesOnlineCC' -SeasonNumero 1 -OutputDir $OutputDir
    $AnimeDir = $diretorios.AnimeDir

    $episodiosDesejados = @($Episode | Sort-Object -Unique)
    $todosOsEpisodios = $episodiosDesejados.Count -eq 1 -and [int]$episodiosDesejados[0] -eq 0
    if (-not $todosOsEpisodios) {
        $episodiosDesejados = @($episodiosDesejados | Where-Object { $_ -gt 0 })
    }

    # Etapa 23: valida se algum dos episódios solicitados existe ANTES de criar qualquer pasta
    if (-not $todosOsEpisodios) {
        $existeAlgum = @($selecionadas | Where-Object {
            $qtd = @($_.Episodes).Count
            @($episodiosDesejados | Where-Object { $_ -le $qtd }).Count -gt 0
        }).Count -gt 0
        if (-not $existeAlgum) {
            # Nenhum dos episódios solicitados foi encontrado - contabiliza como inexistentes
            $numeroPrimeiraSeason = [int]$selecionadas[0].Numero
            $nomesInexistentes = @()
            if ($episodiosDesejados.Count -gt 0) {
                $nomesInexistentes = @($episodiosDesejados | ForEach-Object {
                    [System.IO.Path]::GetFileNameWithoutExtension((Get-NomeArquivoEpisode -Season $numeroPrimeiraSeason -Episode $_))
                })
            }
            Write-Log -Level Debug -Message "Inexistentes: $($episodiosDesejados.Count) (nenhum episódio encontrado)"
            return [pscustomobject]@{
                Total      = 1
                Sucesso    = 0
                Pulados    = 0
                Falhas     = 0
                Inexistentes = $episodiosDesejados.Count
                NomesInexistentes = $nomesInexistentes
                Seasons = $selecionadas.Count
            }
        }
    }

    # Só cria a pasta do Anime depois de confirmar que a Temporada/episódio solicitada existe
    [void](Criar-Diretorio -Caminho $AnimeDir)

    $total = 0
    $sucesso = 0
    $pulados = 0
    $falha = 0
    $inexistentes = 0
    $nomesFalhas = @()
    $nomesInexistentes = @()

    foreach ($temp in $selecionadas) {
        $numero = [int]$temp.Numero
        # Sempre usa <Anime>\Temporada N (também com -Season All e -OutputDir,
        # evitando colisão de nomes entre Temporadas e preservando a estrutura padrão).
        $SeasonDir = Join-Path $AnimeDir ("Temporada $numero")
        $Episodes = @($temp.Episodes)
        $qtdEpisodes = $Episodes.Count

        # Etapa 23: substitui o intervalo $inicio..$fim pela lista de números solicitados
        if ($todosOsEpisodios) {
            $indices = if ($qtdEpisodes -gt 0) { @(1..$qtdEpisodes) } else { @() }
            $ausentes = @()
        }
        else {
            $indices = @($episodiosDesejados | Where-Object { $_ -le $qtdEpisodes })
            $ausentes = @($episodiosDesejados | Where-Object { $_ -gt $qtdEpisodes })
            if ($ausentes.Count -gt 0) {
                $disponiveis = if ($qtdEpisodes -gt 0) { "1..$qtdEpisodes" } else { 'nenhum' }
                Write-Log -Level Warn -Message "AnimesOnlineCC: Temporada $numero não possui o(s) episódio(s) $(Format-Episodes -Episode $ausentes) (disponíveis: $disponiveis); ignorando."
                # Novidade: episodes ausentes são contabilizados como Inexistentes, não como Falhas
                foreach ($ep in $ausentes) {
                    $nomesInexistentes += [System.IO.Path]::GetFileNameWithoutExtension((Get-NomeArquivoEpisode -Season $numero -Episode $ep))
                }
                $inexistentes += $ausentes.Count
            }
        }

        $total += ($indices.Count + $ausentes.Count)
        if ($indices.Count -eq 0) { continue }
        [void](Criar-Diretorio -Caminho $SeasonDir)

        Write-Log -Level Info -Message "AnimesOnlineCC: $($temp.Titulo) ($qtdEpisodes episódio(s))"

        foreach ($idx in $indices) {
            $nomeArquivo = if (-not [string]::IsNullOrWhiteSpace($OutputFile)) {
                # Etapa 22: usa nome de arquivo customizado quando informado
                $OutputFile
            } else {
                Get-NomeArquivoEpisode -Season $numero -Episode $idx
            }
            $caminhoArquivo = Join-Path $SeasonDir $nomeArquivo
            $urlEpisode = $Episodes[$idx - 1]

            Write-Log -Level Progress -Message $nomeArquivo
            Write-Log -Level Info -Message "  episódio $idx/$qtdEpisodes - $nomeArquivo"

            if (Test-ArquivoEpisodeValido -CaminhoArquivo $caminhoArquivo) {
                Write-Log -Level Info -Message '    Arquivo já existe, pulando...'
                $pulados++
                $sucesso++
                continue
            }

            $video = Get-HighestQualityVideoLink -EpisodePageUrl $urlEpisode
            if ($null -eq $video -or [string]::IsNullOrWhiteSpace($video.Url)) {
                $falha++
                $nomeSemExt = [System.IO.Path]::GetFileNameWithoutExtension($nomeArquivo)
                $nomesFalhas += $nomeSemExt
                Write-Log -Level Warn -Message "    Não foi possível obter URL do vídeo para a episódio $idx ($($temp.Titulo))."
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
                $nomeSemExt = [System.IO.Path]::GetFileNameWithoutExtension($nomeArquivo)
                $nomesFalhas += $nomeSemExt
                Write-Log -Level Warn -Message "    Falha ao baixar episódio $idx da $($temp.Titulo)."
            }
        }
    }

    # Formatar listas para exibição (remover duplicatas, manter ordem)
    $nomesFalhasUnicos = $nomesFalhas | Sort-Object -Unique
    $nomesInexistentesUnicos = $nomesInexistentes | Sort-Object -Unique

    return [pscustomobject]@{
        Total      = $total
        Sucesso    = $sucesso
        Pulados    = $pulados
        Falhas     = $falha
        Inexistentes = $inexistentes
        NomesFalhas = $nomesFalhasUnicos
        NomesInexistentes = $nomesInexistentesUnicos
        Seasons = $selecionadas.Count
    }
}

# ==============================================================================
# MÓDULO ANIMESDIGITAL — Parsing de uma página de listagem (Etapas 14 e 28)
# ==============================================================================
# Extrai episódios do HTML de uma única página de listagem (principal ou /page/N/),
# preservando a lógica do animesdigital.ps1:
#   - blockRegex de /video/a/<id>/ (IDs numéricos ou alfanuméricos, barra final opcional);
#   - numberRegexes para ler o número real do HTML (a direção dos IDs varia);
#   - fallback pela ordem de aparição invertida quando o número não estiver visível.
# Retorna objetos normalizados: { Url; Episode = [int]; NumeroSeason = 1 }.
function Obter-Episodes-AnimesDigitalPagina {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Html
    )

    $Episodes = @()
    # IDs de episódio podem ser alfanuméricos (ex.: 139082ds, 1a3c9c4c5v4, 134754z001n)
    # e o último episódio pode vir sem barra final na URL.
    $blockRegex = '<a[^>]*href="(https://animesdigital\.org/video/a/([A-Za-z0-9]+)/?)"[^>]*>.*?</a>'
    $numberRegexes = @(
        '(?is)episode_list_episodes_num[^>]*>\s*(\d+)\s*<',
        '(?is)<div[^>]*class="[^"]*title_anime[^"]*"[^>]*>[^<]*?(\d+)\s*</div>',
        '(?is)(?:alt|title)="[^"]*Epis.{0,12}?(\d+)\s*"'
    )

    $epBlocks = @([regex]::Matches($Html, $blockRegex, [System.Text.RegularExpressions.RegexOptions]::Singleline))
    foreach ($block in $epBlocks) {
        # Normaliza a barra final para manter a mesma URL canônica em todo o fluxo
        $url = $block.Groups[1].Value.TrimEnd('/') + '/'
        $numeroEpisode = 0

        foreach ($pattern in $numberRegexes) {
            $numberMatch = [regex]::Match($block.Value, $pattern)
            if ($numberMatch.Success) {
                $numeroEpisode = [int]$numberMatch.Groups[1].Value
                break
            }
        }

        if ($numeroEpisode -lt 1) { continue }

        $Episodes += [pscustomobject]@{
            Url           = $url
            Episode       = $numeroEpisode
            NumeroSeason  = 1
        }
    }

    # Fallback: se o HTML não trouxer o número visível, usar a ordem de aparição
    # invertida (o site lista os episódios do mais novo para o mais antigo).
    if ($Episodes.Count -eq 0) {
        $episodeFallback = 1
        for ($i = $epBlocks.Count - 1; $i -ge 0; $i--) {
            $Episodes += [pscustomobject]@{
                Url           = $epBlocks[$i].Groups[1].Value.TrimEnd('/') + '/'
                Episode       = $episodeFallback
                NumeroSeason  = 1
            }
            $episodeFallback++
        }
    }

    return $Episodes
}

# ==============================================================================
# MÓDULO ANIMESDIGITAL — Descoberta de episódios com paginação (Etapas 14, 28 e 29)
# ==============================================================================
# Percorre a URL principal e as páginas seguintes (/page/2/, /page/3/, ...),
# parando quando uma página não trouxer episódios, ao atingir $MaxPaginas ou quando
# $ProcessarPagina retornar $true (todos os episódios solicitados foram processados).
# $ProcessarPagina recebe ($episodiosPagina, $pagina, @ArgumentosCallback) e permite
# baixar imediatamente os episódios da página, sem consultar páginas desnecessárias.
# O intervalo entre requisições evita sobrecarregar o site.
# Retorna objetos normalizados: { Url; Episode = [int]; NumeroSeason = 1 }.
function Obter-Episodes {
    param(
        [Parameter(Mandatory = $true)]
        [string]$UrlPrincipal,

        [int]$MaxPaginas = 20,

        [int]$IntervaloSegundos = 5,

        [scriptblock]$ProcessarPagina = $null,

        [object[]]$ArgumentosCallback = @()
    )

    try {
        $headersLista = Get-Headers-AnimesDigital-Lista
        $todasPaginas = @()
        $urlBase = $UrlPrincipal.TrimEnd('/')

        for ($pagina = 1; $pagina -le $MaxPaginas; $pagina++) {
            if ($pagina -gt 1) {
                Start-Sleep -Seconds $IntervaloSegundos
            }
            $urlPagina = if ($pagina -eq 1) { $UrlPrincipal } else { "$urlBase/page/$pagina/" }
            Write-Log -Level Debug -Message "AnimesDigital: acessando página $pagina : $urlPagina"

            try {
                $webRequest = Invoke-WebRequest -Uri $urlPagina -Headers $headersLista -UseBasicParsing
            }
            catch {
                if ($pagina -eq 1) { throw }
                Write-Log -Level Info -Message "AnimesDigital: não foi possível acessar a página $pagina; encerrando paginação."
                break
            }

            $episodiosPagina = @(Obter-Episodes-AnimesDigitalPagina -Html $webRequest.Content)
            if ($episodiosPagina.Count -eq 0) {
                if ($pagina -eq 1) {
                    Write-Log -Level Warn -Message 'AnimesDigital: nenhum episódio encontrado na página principal.'
                }
                else {
                    Write-Log -Level Info -Message "AnimesDigital: página $pagina sem episódios; encerrando paginação."
                }
                break
            }

            $todasPaginas += $episodiosPagina
            Write-Log -Level Info -Message "AnimesDigital: página $pagina — $($episodiosPagina.Count) episódio(s) encontrado(s)."

            if ($null -ne $ProcessarPagina) {
                $concluir = [bool](& $ProcessarPagina $episodiosPagina $pagina @ArgumentosCallback)
                if ($concluir) {
                    Write-Log -Level Info -Message "AnimesDigital: todos os episódios solicitados foram processados na página $pagina; encerrando paginação."
                    break
                }
            }
        }

        # Remover duplicados por URL e ordenar pelo número do episódio
        $Episodes = @($todasPaginas | Group-Object Url | ForEach-Object {
            $_.Group | Sort-Object Episode | Select-Object -First 1
        } | Sort-Object Episode | ForEach-Object {
            [pscustomobject]@{
                Url           = $_.Url
                Episode       = [int]$_.Episode
                NumeroSeason  = 1
            }
        })

        if ($Episodes.Count -eq 0) {
            Write-Log -Level Warn -Message 'AnimesDigital: nenhum episódio encontrado.'
            return @()
        }

        if ($null -eq $ProcessarPagina) {
            Write-Log -Level Info -Message "AnimesDigital: $($Episodes.Count) episódio(s) descoberto(s) no total."
        }
        else {
            Write-Log -Level Info -Message "AnimesDigital: $($Episodes.Count) episódio(s) verificados nas páginas consultadas."
        }
        return $Episodes
    }
    catch {
        Write-Log -Level Error -Message "Erro ao acessar URL principal ($UrlPrincipal): $_"
        return @()
    }
}

# Caminho final de um episódio do AnimesDigital: <SeasonDir>\S{Season:D2}E{Episode:D2}.mp4
# A Season é usada para nomeação/pasta (vem de -Season), mas a busca no site ignora a Season.
function Get-CaminhoEpisodeAnimesDigital {
    param(
        [Parameter(Mandatory = $true)]
        [string]$SeasonDir,

        [Parameter(Mandatory = $true)]
        [ValidateRange(1, 9999)]
        [int]$Episode,

        [Parameter(Mandatory = $false)]
        [ValidateRange(1, 9999)]
        [int]$Season = 1
    )

    return Join-Path $SeasonDir (Get-NomeArquivoEpisode -Season $Season -Episode $Episode)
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

            if ($ok -and (Test-ArquivoEpisodeValido -CaminhoArquivo $OutputPath)) {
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
# MÓDULO ANIMESDIGITAL - Integração com motor Segments e regra -KeepTempDir (Etapa 16)
# ==============================================================================
# Fluxo do AnimesDigital: descoberta -> pulo de arquivos válidos -> extração m3u8
# -> Processar-M3u8 (motor Segments). NÃO usa Invoke-Aria2cDownload.
# -KeepTempDir: padrão $true mantém <SxxExx>-TEMP; $false remove ao final (por episódio,
# dentro de Processar-M3u8; sem cleanup global de -TEMP neste fluxo).

# Baixa (ou pula) um único episódio do AnimesDigital e devolve o resultado:
# 'Pulado', 'Sucesso' ou 'Falha'. Compartilhado pela descoberta completa e pela
# descoberta página a página com parada antecipada (Etapa 29).
function Invoke-AnimesDigitalEpisodeDownload {
    param(
        [Parameter(Mandatory = $true)]
        [object]$ItemEpisode,

        [Parameter(Mandatory = $true)]
        [string]$OutputPath,

        [Parameter(Mandatory = $true)]
        [int]$NumeroEpisode,

        [int]$Indice = 1,

        [int]$TotalEpisodios = 1,

        [int]$ParallelLimit = 5,

        [bool]$KeepTempDir = $true,

        [int]$ChunkSize = 1048576
    )

    $episodeName = $ItemEpisode.Url.TrimEnd('/').Split('/')[-1]
    Write-Log -Level Progress -Message ([System.IO.Path]::GetFileName($OutputPath))
    Write-Log -Level Info -Message "  Episódio $NumeroEpisode ($Indice/$TotalEpisodios): $episodeName"

    if (Test-ArquivoEpisodeValido -CaminhoArquivo $OutputPath) {
        Write-Log -Level Info -Message '    Arquivo já existe, pulando...'
        return 'Pulado'
    }

    $ok = $false
    $videoUrl = Obter-VideoM3u8 -EpisodePageUrl $ItemEpisode.Url
    if ($videoUrl -eq 'manual' -or [string]::IsNullOrWhiteSpace($videoUrl)) {
        Write-Log -Level Debug -Message '    Playlist m3u8 não disponível; tentando Player 2 (Blogspot/Blogger).'
    }
    else {
        # Integração: Obter-VideoM3u8 -> Processar-M3u8 (motor Segments)
        # KeepTempDir/ParallelLimit/referer propagados explicitamente; sem aria2c.
        $ok = Processar-M3u8 -M3u8Url $videoUrl -OutputPath $OutputPath `
            -Headers (Get-Headers-AnimesDigital-Cdn) `
            -RefererUrl $ItemEpisode.Url `
            -ParallelLimit $ParallelLimit `
            -KeepTempDir $KeepTempDir `
            -PreferirWebClient
    }

    # Fallback (Etapa 20): Player 2 (Blogspot/Blogger) quando o Player FHD falhar
    if (-not $ok) {
        $ok = Invoke-AnimesDigitalBlogspotFallback -EpisodePageUrl $ItemEpisode.Url `
            -OutputPath $OutputPath -Episode $NumeroEpisode `
            -ParallelLimit $ParallelLimit -ChunkSize $ChunkSize
    }

    if ($ok) {
        Write-Log -Level Info -Message '    Download concluído.'
        return 'Sucesso'
    }

    Write-Log -Level Info -Message "    Falha ao processar episódio $NumeroEpisode."
    return 'Falha'
}

function Invoke-AnimesDigitalDownload {
    param(
        [Parameter(Mandatory = $true)]
        [string]$UrlPrincipal,

        [Parameter(Mandatory = $true)]
        [string]$AnimeDir,

        [Parameter(Mandatory = $true)]
        [string]$SeasonDir,

        [bool]$KeepTempDir = $true,

        [int]$ParallelLimit = 5,

        [int[]]$Episode = @(0),    # Etapa 23: 0 = todos; N, N,M,... = episódios selecionados

        [string]$OutputDir = '', # Pasta BASE (ou '' para usar $AnimeDir/$SeasonDir já resolvidos)

        [string]$OutputFile = '',     # Etapa 22: nome do arquivo final (ou '' para padrão)

        [int]$Season = 1 # Usado apenas para nomeação/pasta (a busca no site ignora a Season)
    )

    # -OutputDir é pasta BASE: <OutputDir>\<Anime>\Temporada N (sempre preserva <Anime>)
    $diretorios = Resolve-DiretoriosModulo -AnimeDir $AnimeDir -SeasonDir $SeasonDir -Site 'AnimesDigital' -SeasonNumero $Season -OutputDir $OutputDir

    $desejados = @($Episode | Where-Object { $_ -gt 0 } | Sort-Object -Unique)
    $destinoDir = $diretorios.SeasonDir

    # Estado mutável compartilhado entre o callback de paginação e o fluxo completo
    $estado = @{
        AnimeDir          = $diretorios.AnimeDir
        DestinoDir        = $destinoDir
        OutputFile        = $OutputFile
        Season            = $Season
        ParallelLimit     = $ParallelLimit
        KeepTempDir       = $KeepTempDir
        ChunkSize         = $ChunkSize
        TotalDesejados    = $desejados.Count
        Total             = 0
        Sucesso           = 0
        Pulados           = 0
        Falhas            = 0
        NomesFalhas       = @()
        DiretoriosCriados = $false
    }

    # Processa um episódio encontrado (cria pastas sob demanda e contabiliza o resultado)
    $processarItem = {
        param($item, $indice, $totalItens, $estadoLocal)

        if (-not $estadoLocal.DiretoriosCriados) {
            [void](Criar-Diretorio -Caminho $estadoLocal.AnimeDir)
            [void](Criar-Diretorio -Caminho $estadoLocal.DestinoDir)
            $estadoLocal.DiretoriosCriados = $true
        }

        $numeroEpisode = [int]$item.Episode
        if ($numeroEpisode -lt 1) { $numeroEpisode = $indice }

        $outputPath = if (-not [string]::IsNullOrWhiteSpace($estadoLocal.OutputFile)) {
            # Etapa 22: usa nome de arquivo customizado quando informado
            Join-Path $estadoLocal.DestinoDir $estadoLocal.OutputFile
        } else {
            Get-CaminhoEpisodeAnimesDigital -SeasonDir $estadoLocal.DestinoDir -Episode $numeroEpisode -Season $estadoLocal.Season
        }

        $estadoLocal.Total++
        $status = Invoke-AnimesDigitalEpisodeDownload -ItemEpisode $item -OutputPath $outputPath `
            -NumeroEpisode $numeroEpisode -Indice $indice -TotalEpisodios $totalItens `
            -ParallelLimit $estadoLocal.ParallelLimit -KeepTempDir $estadoLocal.KeepTempDir `
            -ChunkSize $estadoLocal.ChunkSize

        switch ($status) {
            'Pulado'  { $estadoLocal.Pulados++; $estadoLocal.Sucesso++ }
            'Sucesso' { $estadoLocal.Sucesso++ }
            'Falha'   {
                $estadoLocal.Falhas++
                $estadoLocal.NomesFalhas += [System.IO.Path]::GetFileNameWithoutExtension($outputPath)
            }
        }
    }

    $nomesInexistentes = @()
    $inexistentes = 0

    if ($desejados.Count -gt 0) {
        # Etapa 29: com episódios específicos, processa cada página assim que é lida e
        # encerra a paginação logo que todos os episódios desejados forem encontrados.
        $pendentes = New-Object 'System.Collections.Generic.HashSet[int]'
        foreach ($epNum in $desejados) { [void]$pendentes.Add([int]$epNum) }

        $processarPagina = {
            param($episodiosPagina, $pagina, $pendentesSet, $estadoLocal, $processarItemLocal)

            $vistosNaPagina = New-Object 'System.Collections.Generic.HashSet[int]'
            $encontrados = @()
            foreach ($item in $episodiosPagina) {
                $num = [int]$item.Episode
                if ($pendentesSet.Contains($num) -and $vistosNaPagina.Add($num)) {
                    $encontrados += $item
                }
            }
            $encontrados = @($encontrados | Sort-Object Episode)
            foreach ($item in $encontrados) {
                $num = [int]$item.Episode
                & $processarItemLocal $item ($estadoLocal.Total + 1) $estadoLocal.TotalDesejados $estadoLocal
                [void]$pendentesSet.Remove($num)
            }
            return ($pendentesSet.Count -eq 0)
        }

        $coletados = @(Obter-Episodes -UrlPrincipal $UrlPrincipal `
            -ProcessarPagina $processarPagina `
            -ArgumentosCallback @($pendentes, $estado, $processarItem))
        if ($coletados.Count -eq 0) {
            throw "Nenhum episódio encontrado na URL informada ($UrlPrincipal). Verifique o link."
        }

        # Episódios que não apareceram nas páginas consultadas são contabilizados como Inexistentes
        $ausentes = @($pendentes | Sort-Object)
        if ($ausentes.Count -gt 0) {
            Write-Log -Level Warn -Message "AnimesDigital: episódio(s) $(Format-Episodes -Episode $ausentes) não encontrado(s) na URL informada ($UrlPrincipal); ignorando."
            foreach ($ep in $ausentes) {
                $nomesInexistentes += [System.IO.Path]::GetFileNameWithoutExtension((Get-CaminhoEpisodeAnimesDigital -SeasonDir $destinoDir -Episode ([int]$ep) -Season $Season))
            }
            $inexistentes += $ausentes.Count
            $estado.Total += $ausentes.Count
        }
        if ($ausentes.Count -eq $desejados.Count) {
            Write-Log -Level Warn -Message "AnimesDigital: nenhum dos episódios solicitados ($(Format-Episodes -Episode $desejados)) foi encontrado na URL informada ($UrlPrincipal)."
        }
    }
    else {
        # -Episode 0 (padrão): descoberta completa e download de todos os episódios
        $Episodes = @(Obter-Episodes -UrlPrincipal $UrlPrincipal)
        if ($Episodes.Count -eq 0) {
            throw "Nenhum episódio encontrado na URL informada ($UrlPrincipal). Verifique o link."
        }

        $idx = 0
        foreach ($itemEpisode in $Episodes) {
            $idx++
            & $processarItem $itemEpisode $idx $Episodes.Count $estado
        }
    }

    # Regra -KeepTempDir (MEMORY.md): por padrão mantém <SxxExx>-TEMP.
    # Remove-PastasTemporarias só remove quando KeepTempDir=$false E FluxoComSegmentos.
    Remove-PastasTemporarias -Diretorio $estado.DestinoDir -KeepTempDir $KeepTempDir -FluxoComSegmentos

    # Formatar listas para exibição
    $nomesFalhasUnicos = $estado.NomesFalhas | Sort-Object -Unique
    $nomesInexistentesUnicos = $nomesInexistentes | Sort-Object -Unique

    return [pscustomobject]@{
        Total   = $estado.Total
        Sucesso = $estado.Sucesso
        Pulados = $estado.Pulados
        Falhas  = $estado.Falhas
        Inexistentes = $inexistentes
        NomesFalhas = $nomesFalhasUnicos
        NomesInexistentes = $nomesInexistentesUnicos
    }
}

# ==============================================================================
# CONTRATO PARA ADICIONAR NOVOS SITES (Etapa 17)

# ==============================================================================
# MODULO MEUSANIMES - Descoberta de Seasons/Episodios (Etapa 2.3)
# ==============================================================================
# Retorna: { Numero; Titulo; UrlSeason; Episodes[] } onde Episodes = { Url; Episode; NumeroSeason }
function Obter-SeasonsEAcoes-MeusAnimes {
    param([Parameter(Mandatory = $true)][string]$UrlPrincipal)
    try {
        Write-Log -Level Debug -Message "MeusAnimes: acessando pagina principal: $UrlPrincipal"
        $webRequest = Invoke-WebRequest -Uri $UrlPrincipal -Headers (Get-Headers-MeusAnimes-Pagina -Referer $UrlPrincipal) -UseBasicParsing
        $html = $webRequest.Content
        $partes = [regex]::Split($html, "<div[^>]+class=['""]se-c['""][^>]*>")
        $resultado = @()
        for ($i = 1; $i -lt $partes.Count; $i++) {
            $tempHtml = $partes[$i]
            $numMatch = [regex]::Match($tempHtml, "<span[^>]+class=['""][^'""]*se-t[^'""]*['""][^>]*>\s*(\d+)\s*</span>", [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            $numeroSeason = if ($numMatch.Success) { [int]$numMatch.Groups[1].Value } else { 0 }
            $tituloMatch = [regex]::Match($tempHtml, "<span[^>]+class=['""]title['""][^>]*>\s*([^<]+?)\s*(?:<|$)", [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            $tituloSeason = if ($tituloMatch.Success) { $tituloMatch.Groups[1].Value.Trim() } else { "Temporada $numeroSeason" }
            $itemMatches = [regex]::Matches($tempHtml, "(?is)<li[^>]*>.*?</li>")
            $listaEpisodes = @()
            $urlsVistas = @{}
            foreach ($item in $itemMatches) {
                $bloco = $item.Value
                $hrefMatch = [regex]::Match($bloco, "href=['""](https://meusanimes\.blog/e/[^'""]+)['""]", [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
                if (-not $hrefMatch.Success) { continue }
                $urlEp = ConvertFrom-HtmlEntities -InputString $hrefMatch.Groups[1].Value.Trim()
                if ($urlsVistas.ContainsKey($urlEp)) { continue }
                $numeroEpisode = 0
                $numMatchEp = [regex]::Match($bloco, "<div[^>]+class=['""]numerando['""][^>]*>\s*(\d+)\s*-\s*(\d+)\s*</div>", [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
                if ($numMatchEp.Success) {
                    $numeroEpisode = [int]$numMatchEp.Groups[2].Value
                    if ($numeroSeason -le 0) { $numeroSeason = [int]$numMatchEp.Groups[1].Value }
                }
                if ($numeroEpisode -le 0) {
                    $txtMatch = [regex]::Match($bloco, "(?i)Epis[oó]dio\s*(\d+)")
                    if ($txtMatch.Success) { $numeroEpisode = [int]$txtMatch.Groups[1].Value }
                }
                if ($numeroEpisode -le 0) { continue }
                $urlsVistas[$urlEp] = $true
                $listaEpisodes += [pscustomobject]@{ Url = $urlEp; Episode = $numeroEpisode; NumeroSeason = $numeroSeason }
            }
            if ($listaEpisodes.Count -eq 0) {
                    $linkMatches = [regex]::Matches($tempHtml, "(?i)Epis[oó]dio\s*(\d+).*?</a>", [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
                foreach ($lm in $linkMatches) {
                    $urlEp = ConvertFrom-HtmlEntities -InputString $lm.Groups[1].Value.Trim()
                    if ($urlsVistas.ContainsKey($urlEp)) { continue }
                    $urlsVistas[$urlEp] = $true
                    $listaEpisodes += [pscustomobject]@{ Url = $urlEp; Episode = [int]$lm.Groups[2].Value; NumeroSeason = $numeroSeason }
                }
            }
            if ($numeroSeason -le 0) { $numeroSeason = $i }
            $resultado += [pscustomobject]@{ Numero = $numeroSeason; Titulo = $tituloSeason; UrlSeason = $UrlPrincipal; Episodes = $listaEpisodes }
        }
        Write-Log -Level Debug -Message "MeusAnimes: $($resultado.Count) temporada(s) descoberta(s)."
        return $resultado
    } catch {
        Write-Log -Level Error -Message "Erro ao descobrir temporadas e episodios (MeusAnimes): $_"
        return @()
    }
}

function Get-MeusAnimesEmbedDirectUrl {
    param([Parameter(Mandatory = $true)][string]$EmbedUrl, [string]$Referer = 'https://serv01.meusdoramas.club/')
    try {
        Write-Log -Level Debug -Message "MeusAnimes: acessando embed: $EmbedUrl"
        $resp = Invoke-WebRequest -Uri $EmbedUrl -Headers (Get-Headers-MeusAnimes-Embed -Referer $Referer) -UseBasicParsing
        $html = $resp.Content
        $candidatos = @()
        $fileMatches = [regex]::Matches($html, '"file"\s*:\s*"(https?:\\/\\/[^"]+)"', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        foreach ($m in $fileMatches) {
            $u = ($m.Groups[1].Value -replace '\\/', '/') -replace '\\u0026', '&' -replace '\\u003d', '='
            if ([string]::IsNullOrWhiteSpace($u)) { continue }
            $tipo = if ($u -match '\.m3u8(\?|$)') { 'Hls' } else { 'Direct' }
            $candidatos += [pscustomobject]@{ Url = $u; Type = $tipo; Label = 'embed' }
        }
        if ($candidatos.Count -eq 0) {
            $mediaMatches = [regex]::Matches($html, 'https?://[^"''\s<>\\]+?\.(?:mp4|m3u8)(?:\?[^"''\s<>\\]*)?', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            foreach ($m in $mediaMatches) {
                $u = $m.Value -replace '\\/', '/'
                $tipo = if ($u -match '\.m3u8(\?|$)') { 'Hls' } else { 'Direct' }
                $candidatos += [pscustomobject]@{ Url = $u; Type = $tipo; Label = 'embed' }
            }
        }
        $candidatos = @($candidatos | Group-Object -Property Url | ForEach-Object { $_.Group[0] })
        if ($candidatos.Count -eq 0) { Write-Log -Level Debug -Message "MeusAnimes: sem midia no embed: $EmbedUrl"; return $null }
        $mp4 = @($candidatos | Where-Object { $_.Url -match '\.mp4(\?|$)' })
        if ($mp4.Count -gt 0) { return [pscustomobject]@{ Tipo = 'Direct'; Url = $mp4[0].Url; Qualidade = $mp4[0].Label; Fonte = 'MeusAnimes-Embed' } }
        $m3u8 = @($candidatos | Where-Object { $_.Url -match '\.m3u8(\?|$)' })
        if ($m3u8.Count -gt 0) { return [pscustomobject]@{ Tipo = 'Hls'; Url = $m3u8[0].Url; Qualidade = $m3u8[0].Label; Fonte = 'MeusAnimes-Embed' } }
        return [pscustomobject]@{ Tipo = 'Direct'; Url = $candidatos[0].Url; Qualidade = $candidatos[0].Label; Fonte = 'MeusAnimes-Embed' }
    } catch { Write-Log -Level Debug -Message "MeusAnimes: falha ao resolver embed ${EmbedUrl}: $_"; return $null }
}

function Resolve-MeusAnimesVideoUrl {
    param([Parameter(Mandatory = $true)][string]$VideoUrl, [string]$Referer = 'https://meusanimes.blog/', [string]$EpisodePageUrl = '', [int]$Depth = 0)
    if ($Depth -gt 3) { return $null }
    $url = ([string]$VideoUrl).Trim() -replace '\\/', '/'
    if ([string]::IsNullOrWhiteSpace($url)) { return $null }

    if ($url -match 'blogger\.com/video\.g\?token=' -or ($url -match 'blogspot\.' -and $url -match 'token=')) {
        $video = Get-BloggerVideoLink -BloggerOrBlogspotUrl $url -Headers (Get-Headers-AnimesOnlineCc-Blogger) -Referer $EpisodePageUrl
        if ($null -ne $video -and -not [string]::IsNullOrWhiteSpace($video.Url)) {
            return [pscustomobject]@{ Tipo = 'Direct'; Url = $video.Url; Itag = $video.Itag; Qualidade = $video.Qualidade; Fonte = 'Blogger' }
        }
        return $null
    }
    if ($url -match '\.mp4(\?|$)') { return [pscustomobject]@{ Tipo = 'Direct'; Url = $url; Qualidade = 'Direto'; Fonte = 'Direto' } }
    if ($url -match '\.m3u8(\?|$)') { return [pscustomobject]@{ Tipo = 'Hls'; Url = $url; Qualidade = 'HLS'; Fonte = 'Direto' } }

    if ($url -match '/e/\?' -or ($url -match 'serv\d*\.meusdoramas\.club/e/' -and $url -match '[?&][abc]=')) {
        try {
            $resp = Invoke-WebRequest -Uri $url -Headers (Get-Headers-MeusAnimes-Embed -Referer $Referer) -UseBasicParsing
            $html = $resp.Content
            $opcoes = @([regex]::Matches($html, "href=['""]([^'""]*iframe\.php\?[^'""]+)['""]", [System.Text.RegularExpressions.RegexOptions]::IgnoreCase) | ForEach-Object { $_.Groups[1].Value })
            if ($opcoes.Count -eq 0) { $opcoes = @([regex]::Matches($html, "href=['""]([^'""]*[?&][abc]=[^'""]+)['""]", [System.Text.RegularExpressions.RegexOptions]::IgnoreCase) | ForEach-Object { $_.Groups[1].Value }) }
            foreach ($op in $opcoes) {
                $opUrl = $op
                if ($opUrl -notmatch '^https?://') { $baseUri = [System.Uri]$url; $opUrl = (New-Object System.Uri($baseUri, $opUrl)).AbsoluteUri }
                try {
                    $opResp = Invoke-WebRequest -Uri $opUrl -Headers (Get-Headers-MeusAnimes-Embed -Referer $url) -UseBasicParsing
                    $opHtml = $opResp.Content
                    $iframeMatch = [regex]::Match($opHtml, "<iframe[^>]+src=['""]([^'""]+)['""]", [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
                    if (-not $iframeMatch.Success) { continue }
                    $dest = $iframeMatch.Groups[1].Value.Trim()
                    if ($dest -notmatch '^https?://') { $baseUri2 = [System.Uri]$opUrl; $dest = (New-Object System.Uri($baseUri2, $dest)).AbsoluteUri }
                    $videoRoute = [regex]::Match($dest, 'https?://([^/]+)/?#/video/(\d+)/(\d+)/(\d+)')
                    if ($videoRoute.Success) {
                        $hostDomain = $videoRoute.Groups[1].Value; $tmdb = $videoRoute.Groups[2].Value; $t = $videoRoute.Groups[3].Value; $e = $videoRoute.Groups[4].Value
                        $api = "https://$hostDomain/posts/get-video.php?episode_number=$e&season_number=$t&tmdb=$tmdb"
                        try {
                            $apiResp = Invoke-WebRequest -Uri $api -Headers (Get-Headers-MeusAnimes-Api -Referer "https://$hostDomain/") -UseBasicParsing
                            $json = $apiResp.Content | ConvertFrom-Json
                            if ($json -and $json.success -and $json.videoUrl) {
                                foreach ($vu in @($json.videoUrl)) {
                                    $r = Resolve-MeusAnimesVideoUrl -VideoUrl ([string]$vu) -Referer "https://$hostDomain/" -EpisodePageUrl $EpisodePageUrl -Depth ($Depth + 1)
                                    if ($null -ne $r) { return $r }
                                }
                            }
                        } catch { Write-Log -Level Debug -Message "MeusAnimes: falha API $api : $_" }
                        continue
                    }
                    if ($dest -match '/embed/') { $r = Get-MeusAnimesEmbedDirectUrl -EmbedUrl $dest -Referer $opUrl; if ($null -ne $r) { return $r }; continue }
                    $r2 = Resolve-MeusAnimesVideoUrl -VideoUrl $dest -Referer $opUrl -EpisodePageUrl $EpisodePageUrl -Depth ($Depth + 1)
                    if ($null -ne $r2) { return $r2 }
                } catch { Write-Log -Level Debug -Message "MeusAnimes: falha opcao servidor ${opUrl}: $_" }
            }
        } catch { Write-Log -Level Debug -Message "MeusAnimes: falha seletor ${url}: $_" }
        return $null
    }

    if ($url -match '/embed/') { return Get-MeusAnimesEmbedDirectUrl -EmbedUrl $url -Referer $Referer }

    try {
        $resp2 = Invoke-WebRequest -Uri $url -Headers (Get-Headers-MeusAnimes-Embed -Referer $Referer) -UseBasicParsing
        $html2 = $resp2.Content
        $iframeMatches = [regex]::Matches($html2, "<iframe[^>]+src=['""]([^'""]+)['""]", [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        foreach ($im in $iframeMatches) {
            $u2 = $im.Groups[1].Value
            if ($u2 -match 'blogger\.com/video\.g|/embed/|\.mp4|\.m3u8') {
                $r = Resolve-MeusAnimesVideoUrl -VideoUrl $u2 -Referer $url -EpisodePageUrl $EpisodePageUrl -Depth ($Depth + 1)
                if ($null -ne $r) { return $r }
            }
        }
    } catch { }
    return $null
}

function Get-MeusAnimesVideoLink {
    param([Parameter(Mandatory = $true)][string]$EpisodePageUrl)
    try {
        Write-Log -Level Debug -Message "MeusAnimes: buscando pagina do episodio: $EpisodePageUrl"
        $webRequest = Invoke-WebRequest -Uri $EpisodePageUrl -Headers (Get-Headers-MeusAnimes-Pagina -Referer $EpisodePageUrl) -UseBasicParsing
        $html = $webRequest.Content
        $iframeMatches = @([regex]::Matches($html, "<iframe[^>]+src=['""]([^'""]+)['""]", [System.Text.RegularExpressions.RegexOptions]::IgnoreCase))
        if ($iframeMatches.Count -eq 0) { Write-Log -Level Warn -Message "MeusAnimes: nenhum iframe de player encontrado em: $EpisodePageUrl"; return $null }

        foreach ($im in $iframeMatches) {
            $src = ConvertFrom-HtmlEntities -InputString $im.Groups[1].Value.Trim()
            $route = [regex]::Match($src, 'https?://([^/]+)/?#/video/(\d+)/(\d+)/(\d+)')
            if (-not $route.Success) { continue }
            $hostDomain = $route.Groups[1].Value; $tmdb = $route.Groups[2].Value; $season = $route.Groups[3].Value; $ep = $route.Groups[4].Value
            $api = "https://$hostDomain/posts/get-video.php?episode_number=$ep&season_number=$season&tmdb=$tmdb"
            Write-Log -Level Debug -Message "MeusAnimes: API do player: $api"
            try {
                $apiResp = Invoke-WebRequest -Uri $api -Headers (Get-Headers-MeusAnimes-Api -Referer "https://$hostDomain/") -UseBasicParsing
                $json = $apiResp.Content | ConvertFrom-Json
                if (-not $json -or -not $json.success -or -not $json.videoUrl) { continue }
                foreach ($vu in @($json.videoUrl)) {
                    $r = Resolve-MeusAnimesVideoUrl -VideoUrl ([string]$vu) -Referer "https://$host/" -EpisodePageUrl $EpisodePageUrl -Depth 0
                    if ($null -ne $r) { Write-Log -Level Debug -Message "MeusAnimes: fonte resolvida ($($r.Fonte), tipo $($r.Tipo))"; return $r }
                }
            } catch { Write-Log -Level Debug -Message "MeusAnimes: falha ao consultar API ${api}: $_" }
        }

        foreach ($im in $iframeMatches) {
            $src = ConvertFrom-HtmlEntities -InputString $im.Groups[1].Value.Trim()
            if ($src -match 'blogger\.com/video\.g\?token=') {
                $video = Get-BloggerVideoLink -BloggerOrBlogspotUrl $src -Headers (Get-Headers-AnimesOnlineCc-Blogger) -Referer $EpisodePageUrl
                if ($null -ne $video) { return $video }
            }
        }
        Write-Log -Level Warn -Message "MeusAnimes: nao foi possivel resolver video em: $EpisodePageUrl"
        return $null
    } catch { Write-Log -Level Error -Message "Erro ao processar episodio MeusAnimes ${EpisodePageUrl}: $_"; return $null }
}

function Invoke-MeusAnimesDownload {
    param(
        [Parameter(Mandatory = $true)][string]$UrlPrincipal,
        [Parameter(Mandatory = $true)][string]$AnimeDir,
        [Parameter(Mandatory = $true)][object]$Season,
        [int]$Connections = 5,
        [int]$ChunkSize = 1048576,
        [int[]]$Episode = @(0),
        [string]$OutputDir = '',
        [string]$OutputFile = ''
    )

    $Seasons = @(Obter-SeasonsEAcoes-MeusAnimes -UrlPrincipal $UrlPrincipal)
    if ($Seasons.Count -eq 0) { throw "Nenhuma temporada encontrada na URL informada ($UrlPrincipal). Verifique o link." }
    $selecionadas = @(Filtrar-Seasons -Seasons $Seasons -Season $Season)
    if ($selecionadas.Count -eq 0) { throw "Nenhuma temporada corresponde a '$Season' na URL informada ($UrlPrincipal)." }

    # -OutputDir é pasta BASE: <OutputDir>\<Anime>\Temporada N (sempre preserva <Anime>)
    $AnimeDir = (Resolve-DiretoriosModulo -AnimeDir $AnimeDir -SeasonDir '' -Site 'MeusAnimes' -SeasonNumero 1 -OutputDir $OutputDir).AnimeDir

    $episodiosDesejados = @($Episode | Sort-Object -Unique)
    $todosOsEpisodios = $episodiosDesejados.Count -eq 1 -and [int]$episodiosDesejados[0] -eq 0
    if (-not $todosOsEpisodios) { $episodiosDesejados = @($episodiosDesejados | Where-Object { [int]$_ -gt 0 } | Sort-Object -Unique) }

    $totalSucesso = 0; $totalPulados = 0; $totalFalhas = 0; $totalEpisodios = 0; $totalInexistentes = 0
    $nomesFalhas = @(); $nomesInexistentes = @()

    foreach ($temporada in $selecionadas) {
        $numeroSeason = [int]$temporada.Numero
        $episodios = @($temporada.Episodes)
        $totalNaSeason = $episodios.Count
        $tituloSeason = $temporada.Titulo
        $mapEpisodios = @{}
        foreach ($epItem in $episodios) { $n = [int]$epItem.Episode; if (-not $mapEpisodios.ContainsKey($n)) { $mapEpisodios[$n] = $epItem } }

        if ($todosOsEpisodios) {
            $numerosParaBaixar = @($episodios | ForEach-Object { [int]$_.Episode } | Sort-Object -Unique)
        } else {
            $numerosParaBaixar = @($episodiosDesejados | Where-Object { $mapEpisodios.ContainsKey([int]$_) } | Sort-Object -Unique)
            $ausentes = @($episodiosDesejados | Where-Object { -not $mapEpisodios.ContainsKey([int]$_) } | Sort-Object -Unique)
            if ($ausentes.Count -gt 0) {
                Write-Log -Level Warn -Message "Episodio(s) $(Format-Episodes -Episode $ausentes) nao encontrado(s) na $tituloSeason (MeusAnimes); ignorando."
                foreach ($epAusente in $ausentes) {
                    $nomeEpAusente = if (-not [string]::IsNullOrWhiteSpace($OutputFile)) { $OutputFile } else { Get-NomeArquivoEpisode -Season $numeroSeason -Episode ([int]$epAusente) }
                    $nomesInexistentes += [System.IO.Path]::GetFileNameWithoutExtension($nomeEpAusente)
                }
                $totalInexistentes += $ausentes.Count; $totalEpisodios += $ausentes.Count
            }
            if ($numerosParaBaixar.Count -eq 0) { Write-Log -Level Warn -Message "Nenhum dos episodios solicitados ($(Format-Episodes -Episode $episodiosDesejados)) foi encontrado na $tituloSeason (MeusAnimes)."; continue }
        }

        if ($totalNaSeason -eq 0 -and $todosOsEpisodios) { Write-Log -Level Warn -Message "Nenhum episodio encontrado na $tituloSeason."; continue }

        $outputDirectory = Join-Path $AnimeDir "Temporada $numeroSeason"
        Criar-Diretorio -Caminho $outputDirectory

        $totalSelecionados = $numerosParaBaixar.Count
        $labelEpisodios = if ($todosOsEpisodios) { "episodio(s)" } else { "episodio(s) solicitado(s)" }
        Write-Log -Level Info -Message "=== $tituloSeason : $totalSelecionados $labelEpisodios de $totalNaSeason ==="

        $indiceProcessado = 0
        foreach ($epNum in $numerosParaBaixar) {
            $indiceProcessado++; $totalEpisodios++
            $itemEp = $mapEpisodios[[int]$epNum]
            $episodeUrl = [string]$itemEp.Url
            $nomeArquivo = if (-not [string]::IsNullOrWhiteSpace($OutputFile)) { $OutputFile } else { Get-NomeArquivoEpisode -Season $numeroSeason -Episode ([int]$epNum) }
            $outputPath = Join-Path $outputDirectory $nomeArquivo
            $nomeBase = [System.IO.Path]::GetFileNameWithoutExtension($nomeArquivo)
            Write-Log -Level Info -Message "[$indiceProcessado/$totalSelecionados] $tituloSeason - Episodio $epNum"

            if (Test-ArquivoEpisodeValido -CaminhoArquivo $outputPath) {
                $tamanho = [math]::Round(((Get-Item -LiteralPath $outputPath).Length / 1MB), 2)
                Write-Log -Level Info -Message "Arquivo ja existe: $outputPath ($tamanho MB). Pulando."
                Write-Log -Level Progress -Message $nomeArquivo
                $totalPulados++; $totalSucesso++; continue
            }

            $video = Get-MeusAnimesVideoLink -EpisodePageUrl $episodeUrl
            if ($null -eq $video -or [string]::IsNullOrWhiteSpace($video.Url)) {
                Write-Log -Level Warn -Message "Falha ao obter link de video para episodio $epNum ($episodeUrl)"
                $nomesFalhas += $nomeBase; $totalFalhas++; continue
            }

            $qualidade = if ($video.Qualidade) { $video.Qualidade } else { 'Desconhecida' }
            Write-Log -Level Info -Message "Qualidade/fonte: $qualidade ($($video.Fonte))"
            Write-Log -Level Progress -Message $nomeArquivo

            $ok = $false
            if ($video.Tipo -eq 'Hls') {
                $tempDirEp = Get-CaminhoDiretorioTemporario -CaminhoArquivo $outputPath
                $nomeTs = [System.IO.Path]::GetFileNameWithoutExtension($nomeArquivo) + '.ts'
                $tempTs = Join-Path $tempDirEp $nomeTs
                try {
                    Criar-Diretorio -Caminho $tempDirEp
                    $headersHls = @{ 'User-Agent' = $FirefoxUserAgent; 'Referer' = $episodeUrl }
                    $okHls = Processar-M3u8 -M3u8Url $video.Url -OutputPath $outputPath -TempTsPath $tempTs -UseWebClient $false -ParallelLimit $Connections -Headers $headersHls -RefererUrl $episodeUrl
                    if ($okHls -and (Test-ArquivoEpisodeValido -CaminhoArquivo $outputPath)) { $ok = $true }
                } catch { Write-Log -Level Warn -Message "MeusAnimes: falha no download HLS do episodio ${epNum}: $_" }
                finally { if ((Test-Path -LiteralPath $tempDirEp) -and (-not $script:KeepTempDirEfetivo)) { Remove-Item -LiteralPath $tempDirEp -Recurse -Force -ErrorAction SilentlyContinue } }
            } else {
                $headersDownload = @{ 'User-Agent' = $FirefoxUserAgent }
                $ok = Invoke-Aria2cDownload -Url $video.Url -OutputPath $outputPath -Headers $headersDownload -Connections $Connections -ChunkSize $ChunkSize
                if (-not $ok) {
                    Write-Log -Level Debug -Message 'MeusAnimes: aria2c indisponivel ou falhou; tentando download via PowerShell...'
                    $ok = Download-Video-PowerShell -Url $video.Url -OutputPath $outputPath -Headers $headersDownload
                }
                if (-not ($ok -and (Test-ArquivoEpisodeValido -CaminhoArquivo $outputPath))) { $ok = $false }
            }

            if ($ok -and (Test-ArquivoEpisodeValido -CaminhoArquivo $outputPath)) {
                $tamanho = [math]::Round(((Get-Item -LiteralPath $outputPath).Length / 1MB), 2)
                Write-Log -Level Info -Message "Download concluido: $outputPath ($tamanho MB)"
                $totalSucesso++
            } else {
                $nomeArquivoFalha = [System.IO.Path]::GetFileName($outputPath)
                Write-Log -Level Warn -Message "Falha ao baixar $nomeArquivoFalha"
                $nomesFalhas += $nomeBase
                $totalFalhas++
            }
        }
    }

    return [pscustomobject]@{
        Total             = $totalEpisodios
        Sucesso           = $totalSucesso
        Pulados           = $totalPulados
        Falhas            = $totalFalhas
        Inexistentes      = $totalInexistentes
        NomesFalhas       = $nomesFalhas
        NomesInexistentes = $nomesInexistentes
    }
}
# ==============================================================================
# Para adicionar um novo site (ex.: MeuSite):
# 1) Crie funções de descoberta/extração (neste arquivo ou em animesdl.site.meusite.ps1
#    dot-sourced de forma condicional), sem duplicar o núcleo:
#    - Descoberta: retorna episódios normalizados
#        [pscustomobject]@{ Url = <string>; Episode = <int>; NumeroSeason = <int> }
#    - Extração: retorna [pscustomobject]@{ Tipo = 'Direct' | 'Hls'; Url = <string> }
#      (campos extras como Itag/Qualidade são opcionais).
# 2) Reutilize o núcleo comum:
#    - Nomenclatura: Get-NomeArquivoEpisode / Get-CaminhoDiretorioTemporario
#    - Validação/pulo: Test-ArquivoEpisodeValido
#    - Direto (MP4): Invoke-Aria2cDownload + Download-Video-PowerShell (fallback)
#    - HLS/segmentos: Processar-M3u8 / Download-SegmentosEmParalelo / Invoke-FfmpegConcat
#    - Player Blogspot/Blogger (genérico): Get-BlogspotUrlsFromHtml,
#      Get-BlogspotVideoTokenUrl e Get-BloggerVideoLink (aceita post com múltiplos
#      vídeos via -Episode, iframe base64-encapsulado ou token blogger.com/video.g;
#      devolve { Tipo='Direct'; Url; Itag; Qualidade })
#    - HTTP/headers: New-HeaderSet, Get-CurlHeaderArgs, Invoke-CurlToTempFile, perfis
#    - Logging: Write-Log (Progress/Fatal/Summary sempre visíveis; Info/Debug conforme -LogLevel)
#      e Invoke-ProcessoExterno (saída de FFmpeg/aria2c suprimida em None, exibida ao vivo em Info/Debug)
# 3) Registre o site:
#    - host em Resolve-Site (auto-detecção por URL);
#    - nome em [ValidateSet] de -Site e nos [ValidateSet] das funções Resolve-*;
#    - case no dispatch da orquestração principal abaixo.
# 4) Saída: sempre S{Season:D2}E{Episode:D2}.mp4 (Get-NomeArquivoEpisode).
# 5) -KeepTempDir: só afeta fluxos com segmentos/HLS; downloads diretos não criam -TEMP.
# 6) -Episode / -OutputDir: opcionais; -OutputDir é pasta BASE e já é aplicado na
#    resolução de $AnimeDir/$SeasonDir (anexando <Anime>\Temporada N), de modo que o
#    dispatch passa apenas os caminhos resolvidos; módulos novos devem aceitar
#    -Episode (padrão @(0), 0="todos" e listas [int[]]) e, se suportarem -OutputDir,
#    tratá-lo como pasta BASE via Resolve-DiretoriosModulo.

# ------------------------------------------------------------------------------
# ORQUESTRAÇÃO PRINCIPAL (Etapa 17)
# ------------------------------------------------------------------------------
function Write-ResumoFinal {
    param(
        [Parameter(Mandatory = $true)][string]$Site,
        [Parameter(Mandatory = $true)][string]$Anime,
        [Parameter(Mandatory = $true)][string]$AnimeDir,
        [Parameter(Mandatory = $true)]$Resultado
    )

    $total = if ($null -ne $Resultado.Total) { [int]$Resultado.Total } else { 0 }
    $sucesso = if ($null -ne $Resultado.Sucesso) { [int]$Resultado.Sucesso } else { 0 }
    $pulados = if ($null -ne $Resultado.Pulados) { [int]$Resultado.Pulados } else { 0 }
    $falhas = if ($null -ne $Resultado.Falhas) { [int]$Resultado.Falhas } else { 0 }
    $inexistentes = if ($null -ne $Resultado.Inexistentes) { [int]$Resultado.Inexistentes } else { 0 }
    $nomesFalhas = if ($null -ne $Resultado.NomesFalhas -and $Resultado.NomesFalhas.Count -gt 0) { @($Resultado.NomesFalhas | Where-Object { $_ }) } else { @() }
    $nomesInexistentes = if ($null -ne $Resultado.NomesInexistentes -and $Resultado.NomesInexistentes.Count -gt 0) { @($Resultado.NomesInexistentes | Where-Object { $_ }) } else { @() }

    Write-Log -Level Summary -Message '========================================'
    Write-Log -Level Summary -Message '  Resumo do Download:'
    Write-Log -Level Summary -Message '========================================'
    Write-Log -Level Summary -Message "Site: $Site"
    Write-Log -Level Summary -Message "Anime: $Anime"
    Write-Log -Level Summary -Message "Diretório: $AnimeDir"
    Write-Log -Level Summary -Message "Total de episódios: $total"
    Write-Log -Level Summary -Message "Com sucesso (inclui pulados): $sucesso"
    Write-Log -Level Summary -Message "Pulados (já existentes): $pulados"
    if ($nomesFalhas.Count -gt 0) {
        Write-Log -Level Summary -Message "Falhas: $falhas ($($nomesFalhas -join ', '))"
    }
    else {
        Write-Log -Level Summary -Message "Falhas: $falhas"
    }
    if ($inexistentes -gt 0) {
        Write-Log -Level Summary -Message "Inexistentes: $inexistentes ($($nomesInexistentes -join ', '))"
    }
}

try {
    Write-Log -Level Info -Message "Site: $SiteResolvido | Anime: $Anime | URL: $URL"
    Write-Log -Level Info -Message "Temporada: $SeasonResolvida | Episódio(s): $(Format-Episodes -Episode $EpisodeResolvido) (0=todos) | KeepTempDir efetivo: $KeepTempDirEfetivo | ParallelLimit: $ParallelLimit | DownloadEngine: $DownloadEngine"
    if (-not [string]::IsNullOrWhiteSpace($OutputDirEfetiva)) {
        Write-Log -Level Info -Message "Diretório base de saída customizado: $OutputDirEfetiva (destino: $AnimeDir)"
    }
    if (-not [string]::IsNullOrWhiteSpace($OutputFileEfetivo)) {
        Write-Log -Level Info -Message "Nome de arquivo de saída customizado: $OutputFileEfetivo"
    }

    # Etapa 22 (correção do Out-Null e lista na Etapa 23): -Season All + -Episode + -OutputFile múltiplas Seasons
    if (($SiteResolvido -eq 'AnimesOnlineCC' -or $SiteResolvido -eq 'MeusAnimes') -and -not [string]::IsNullOrWhiteSpace($OutputFileEfetivo) -and @($EpisodeResolvido | Where-Object { $_ -gt 0 }).Count -gt 0 -and $SeasonResolvida -ieq 'All') {
        try {
            $Seasons = if ($SiteResolvido -eq 'MeusAnimes') { @(Obter-SeasonsEAcoes-MeusAnimes -UrlPrincipal $URL) } else { @(Obter-SeasonsEAcoes -UrlPrincipal $URL) }
            if ($Seasons.Count -gt 1) {
                $continua = Confirmar-OutputFileMultiSeason -QuantidadeSeasons $Seasons.Count -Episode $EpisodeResolvido -OutputFile $OutputFileEfetivo
                if (-not $continua) {
                    Write-Log -Level Summary -Message 'Operação cancelada pelo usuário (conforme resposta No). Nenhum download foi iniciado.'
                    exit 0
                }
            }
        } catch {
            Write-Log -Level Warn -Message "Não foi possível verificar a quantidade de Temporadas para confirmação: $_"
        }
    }

    # Estrutura de diretórios: criada pelos módulos SOMENTE após confirmar que a
    # Season/conteúdo solicitado existe (evita criar pasta do Anime em falhas de validação).
    # -OutputDir já foi aplicado em $AnimeDir/$SeasonDir (pasta base + <Anime>\Temporada N).
    $resultado = $null
    switch ($SiteResolvido) {
        'AnimesOnlineCC' {
            # KeepTempDir não tem efeito (download direto, sem -TEMP)
            $resultado = Invoke-AnimesOnlineCcDownload -UrlPrincipal $URL -AnimeDir $AnimeDir `
                -Season $SeasonResolvida -Connections $ConnectionsPerServer -ChunkSize $ChunkSize `
                -Episode $EpisodeResolvido -OutputFile $OutputFileEfetivo
        }
        'AnimesDigital' {
            # Fluxo HLS/Segments; -KeepTempDir padrão mantém <SxxExx>-TEMP
            # -Season é usado para nomeação/pasta; a busca/listagem no site ignora a Season.
            $resultado = Invoke-AnimesDigitalDownload -UrlPrincipal $URL -AnimeDir $AnimeDir -SeasonDir $SeasonDir `
                -KeepTempDir $KeepTempDirEfetivo -ParallelLimit $ParallelLimit `
                -Episode $EpisodeResolvido -OutputFile $OutputFileEfetivo -Season $SeasonNumeroParaCaminho
        }
        'MeusAnimes' {
            # Download direto (Blogger ou embed MP4/HLS via serv*.meusdoramas.club), sem pasta -TEMP
            $resultado = Invoke-MeusAnimesDownload -UrlPrincipal $URL -AnimeDir $AnimeDir `
                -Season $SeasonResolvida -Connections $ConnectionsPerServer -ChunkSize $ChunkSize `
                -Episode $EpisodeResolvido -OutputFile $OutputFileEfetivo
        }
        default {
            throw "Site não suportado no dispatch: '$SiteResolvido'."
        }
    }

    Write-ResumoFinal -Site $SiteResolvido -Anime $Anime -AnimeDir $AnimeDir -Resultado $resultado
}
catch {
    Write-Log -Level Fatal -Message "Erro fatal: $_"
    exit 1
}
