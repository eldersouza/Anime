<#
.SYNOPSIS
    Exemplo 3: Downloads avançados com configurações personalizadas
.DESCRIPTION
    Exemplos com parâmetros avançados: logs, paralelismo, pastas personalizadas.
#>

# Configuração básica com limite de paralelismo
.\animesdl.ps1 -Anime "Demon Slayer" `
    -URL "https://animesdigital.org/demon-slayer" `
    -Season 1 `
    -ParallelLimit 3

# Debug completo com log
.\animesdl.ps1 -Anime "Jujutsu Kaisen" `
    -URL "https://animesdigital.org/jujutsu-kaisen" `
    -Season 1 `
    -LogLevel Debug `
    -LogFile "jujutsu-kaisen-debug.log"

# Pasta de saída personalizada
.\animesdl.ps1 -Anime "Chainsaw Man" `
    -URL "https://animesonlinecc.to/chainsaw-man" `
    -Season 1 `
    -OutputDir "C:\Meus Downloads\Vídeos"

# Remover pasta temporária
.\animesdl.ps1 -Anime "Spy x Family" `
    -URL "https://animesdigital.org/spy-x-family" `
    -Season 1 `
    -KeepTempDir $false

# Nome de arquivo customizado
.\animesdl.ps1 -Anime "Cyberpunk Edgerunners" `
    -URL "https://animesdigital.org/cyberpunk-edgerunners" `
    -Season 1 `
    -Episode 6 `
    -OutputFile "Aula06"