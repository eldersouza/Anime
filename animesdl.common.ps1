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
# FUNÇÕES COMUNS
# ==============================================================================
# (As definições serão adicionadas aqui conforme as Etapas 4 a 10 do TODO.md.)
