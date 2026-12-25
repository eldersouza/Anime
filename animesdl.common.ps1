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
