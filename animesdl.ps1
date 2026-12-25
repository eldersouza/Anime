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
    [string]$LogFile            # Arquivo de log (exige -LogLevel Info ou Debug)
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
$ConnectionsPerServer = $parallelLimit # Conexões paralelas por URL (aria2c -x), alinhado a -parallelLimit
$ChunkSize = 1048576                   # Tamanho do chunk (1 MB)
