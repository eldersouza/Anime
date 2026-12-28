<#
.SYNOPSIS
    Exemplo 2: Download de episódios específicos
.DESCRIPTION
    Exemplos para baixar episódios específicos ou intervalos numéricos.
#>

# AnimesOnlineCC - Episódios específicos
.\animesdl.ps1 -Anime "Bleach" `
    -URL "https://animesonlinecc.to/bleach" `
    -Season 1 `
    -Episode 1,2,3,4,5

# AnimesOnlineCC - Faixa inclusiva (1, 2 e 3; também aceita "1..3")
.\animesdl.ps1 -Anime "Bleach" `
    -URL "https://animesonlinecc.to/bleach" `
    -Season 1 `
    -Episode 1..3

# AnimesDigital - Episódio único
.\animesdl.ps1 -Anime "My Hero Academia" `
    -URL "https://animesdigital.org/my-hero-academia" `
    -Season 1 `
    -Episode 10

# AnimesOnlineCC - Todas as temporadas
.\animesdl.ps1 -Anime "Attack on Titan" `
    -URL "https://animesonlinecc.to/attack-on-titan" `
    -Season All