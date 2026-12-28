<#
.SYNOPSIS
    Exemplo 1: Download básico de temporada única
.DESCRIPTION
    Exemplo mais simples para baixar todos os episódios de uma temporada.
#>

# AnimesOnlineCC - Download direto MP4
.\animesdl.ps1 -Anime "Overgeared" `
    -URL "https://animesonlinecc.to/anime/overgeared" `
    -Season 1

# AnimesDigital - Download via streaming
.\animesdl.ps1 -Anime "Solo Leveling" `
    -URL "https://animesdigital.org/solo-leveling" `
    -Season 1