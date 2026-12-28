<#
.SYNOPSIS
    Exemplo 4: Estratégias mistas e force Override
.DESCRIPTION
    Exemplos com override de site, engine de download e outras estratégias.
#>

# Override manual do site (quando auto-detecção falha)
.\animesdl.ps1 -Anime "Teste Override" `
    -URL "https://exemplo.com/anime/teste" `
    -Season 1 `
    -Site AnimesDigital

# Usar engine Aria2c (quando disponível)
.\animesdl.ps1 -Anime "Overgeared" `
    -URL "https://animesonlinecc.to/anime/overgeared" `
    -Season 1 `
    -DownloadEngine Aria2c `
    -LogLevel Info

# Download com informações de progresso
.\animesdl.ps1 -Anime "My Hero Academia" `
    -URL "https://animesdigital.org/my-hero-academia" `
    -Season 1 `
    -Episode 1,2,3 `
    -LogLevel Info `
    -LogFile "progresso.log"

# Combinação avançada: múltiplas temporadas + limite + logs
.\animesdl.ps1 -Anime "Solo Leveling" `
    -URL "https://animesonlinecc.to/solo-leveling" `
    -Season All `
    -ParallelLimit 5 `
    -LogLevel Debug `
    -LogFile "solo-leveling-todas-temporadas.log"

# Uso comum para estudos: nome limpo + sem pasta temporária
.\animesdl.ps1 -Anime "Study Downloads" `
    -URL "https://animesdigital.org/anime/estudo" `
    -Season 1 `
    -Episode 5 `
    -OutputFile "Aula_05" `
    -KeepTempDir $false `
    -LogLevel Info