# AnimesDL - Download de Vídeos de Animes para Estudo

Script PowerShell para download de vídeos de episódios de animes de plataformas como **AnimesOnlineCC** e **AnimesDigital**.

## Requisitos

- PowerShell 5.1 ou superior
- aria2c (instalado automaticamente via Chocolatey ou manualmente)
- FFmpeg (instalado automaticamente para AnimesDigital)
- curl.exe (já incluso no Windows)

> ⚠️ Instale o Chocolatey com permissões de administrador para instalação automática de dependências.

## Instalação

```powershell
# Clonar ou baixar o script
git clone https://github.com/seu-repositorio/animesdl.git
cd animesdl
```

## Uso Básico

```powershell
# Sintaxe
.\animesdl.ps1 -Anime "<nome>" -URL "<url>" -Season <número>

# Exemplo: Download de Overgeared (Temporada 1)
.\animesdl.ps1 -Anime "Overgeared" -URL "https://animesonlinecc.to/anime/overgeared" -Season 1
```

## Parâmetros

| Parâmetro | Tipo | Padrão | Descrição |
|-----------|------|--------|-----------|
| `-Anime` | string | obrigatório | Nome da pasta do anime |
| `-URL` | string | obrigatório | URL do anime (auto-detecta o site) |
| `-Season` | string | obrigatório | Número da temporada ou "All". No AnimesDigital, a busca de episódios no site ignora o valor (usa apenas a URL), mas ele define a pasta/nome dos arquivos (ex.: `-Season 2` → `Temporada 2\S02E10.mp4`); `All` → `1` |
| `-Site` | enum | "Auto" | `Auto` (auto-detecção pela URL), `AnimesOnlineCC` ou `AnimesDigital` |
| `-Episode` | object[] | 0 | `0` = todos; `N`, `N,M,...` ou faixa inclusiva `A..B` (ex.: `1..3`, `3..1`, `"1..3"`, `"1..3,7"`) = episódios específicos (duplicados removidos e ordenados) |
| `-OutputDir` | string | - | Pasta final exata para saída (sem anexar `<Anime>\Temporada X`) |
| `-OutputFile` | string | - | Nome customizado do arquivo (somente nome, sem caminho; exige um único episódio em `-Episode`; `.mp4` adicionado se omitido) |
| `-KeepTempDir` | bool | $true | Manter pasta temporária (`<Episódio>-TEMP`); ignorado no AnimesOnlineCC (download direto, sem `-TEMP`) |
| `-ParallelLimit` | int | 5 | Downloads paralelos máximos |
| `-DownloadEngine` | enum | "Segments" | "Segments" ou "Aria2c" |
| `-LogLevel` | enum | "None" | "None", "Info", "Debug" |
| `-LogFile` | string | - | Arquivo para salvar logs (exige `-LogLevel Info` ou `Debug`) |

## Exemplos de Uso

### AnimesOnlineCC (Download Direto MP4)

```powershell
# Baixar todos os episódios de uma temporada
.\animesdl.ps1 -Anime "Overgeared" -URL "https://animesonlinecc.to/anime/overgeared" -Season 1

# Baixar episódios específicos (lista ou faixa)
.\animesdl.ps1 -Anime "Overgeared" -URL "https://animesonlinecc.to/anime/overgeared" -Season 1 -Episode 1,2,3,4,5
.\animesdl.ps1 -Anime "Bleach" -URL "https://animesonlinecc.to/bleach" -Season 1 -Episode 1,2 -LogLevel Debug -ParallelLimit 16
.\animesdl.ps1 -Anime "Bleach" -URL "https://animesonlinecc.to/bleach" -Season 1 -Episode 1..3 -LogLevel Debug

# Baixar com limite de paralelismo e logs de debug
.\animesdl.ps1 -Anime "Solo Leveling" -URL "https://animesonlinecc.to/solo-leveling" -Season 1 -ParallelLimit 3 -LogLevel Debug
```

### AnimesDigital (Streaming HLS/DASH)

```powershell
# AnimesDigital requer FFmpeg para concatenação de segmentos
.\animesdl.ps1 -Anime "Rebirth of the Urban Battalion" -URL "https://animesdigital.org/rebirth-of-the-urban-battalion" -Season 1

# Remover pasta temporária após download
.\animesdl.ps1 -Anime "Rebirth of the Urban Battalion" -URL "https://animesdigital.org/rebirth-of-the-urban-battalion" -Season 1 -KeepTempDir $false

# -Season define a pasta/nome dos arquivos (a busca no site continua usando só a URL)
.\animesdl.ps1 -Anime "Fukigen na Mononokean" -URL "https://animesdigital.org/anime/a/fukigen-na-mononokean-tsuzuki" -Season 2 -Episode 10..11 -KeepTempDir $false
# => Temporada 2\S02E10.mp4 e Temporada 2\S02E11.mp4
```

### Downloads Personalizados

```powershell
# Usar pasta de saída personalizada
.\animesdl.ps1 -Anime "My Hero Academia" -URL "https://animesdigital.org/my-hero-academia" -Season 1 -OutputDir "C:\Vídeos\Studies"

# Baixar episódio específico com engine Aria2c (quando disponível)
.\animesdl.ps1 -Anime "My Hero Academia" -URL "https://animesonlinecc.to/my-hero-academia" -Season 1 -Episode 10 -DownloadEngine Aria2c
```

## Estrutura de Pastas Gerada

AnimesOnlineCC (padrão, sem `-OutputDir`):

```
<Anime>\
└── Temporada 1\
    ├── S01E01.mp4
    ├── S01E02.mp4
    └── S01E03.mp4
```

AnimesDigital (padrão, sem `-OutputDir`): `<Anime>\Temporada N\S{NN}E<Episódio>.mp4`, onde `N` é o valor de `-Season` (ou `1` quando `-Season All`). Ex.: `-Season 2 -Episode 10..11` → `Temporada 2\S02E10.mp4` e `Temporada 2\S02E11.mp4`. A busca/listagem de episódios no site continua ignorando `-Season` (usa somente a URL).
Com `-OutputDir`, os arquivos são salvos diretamente na pasta informada.

## Funcionalidades

### Auto-detecção de Site
O script detecta automaticamente se a URL pertence a AnimesOnlineCC ou AnimesDigital.

### Fallback automático
Para AnimesDigital, o script tenta várias estratégias:
1. Tenta baixar via Player FHD padrão
2. Se falhar, usa fallback Player 2 (Blogger) automaticamente

### Dependências Automáticas
O script detecta e instala automaticamente:
- **aria2c** (via Chocolatey) - para downloads rápidos em AnimesOnlineCC
- **FFmpeg** - para concatenação de segmentos em AnimesDigital
- **curl.exe** - para requisições HTTP (já incluso no Windows)

## Logs

```powershell
# Gerar log em arquivo
.\animesdl.ps1 -Anime "Overgeared" -URL "..." -Season 1 -LogFile "download.log" -LogLevel Debug
```

Níveis de log disponíveis:
- `None` - Apenas erros e resumo final
- `Info` - Progresso dos downloads e timestamps
- `Debug` - URLs, headers, itags e detalhes técnicos

## Testes

```powershell
# Executar testes unitários (offline, sem acesso a sites)
.\tests\Test-AnimesDL.ps1
```

> ⚠️ Conforme `MEMORY.md`, antes de executar **qualquer** teste é obrigatório informar o comando e parâmetros completos, pedir permissão e informar a URL quando o teste envolver acesso real a sites.

## Documentação Adicional

| Arquivo | Descrição |
|---------|-------------|
| `QUICKSTART.md` | Guia rápido para iniciantes |
| `setup.ps1` | Script para verificar/instalar dependências |
| `docs/ARCHITECTURE.md` | Documentação da arquitetura |
| `docs/SITES.md` | Detalhes de cada site suportado |
| `docs/DEPENDENCIES.md` | Guia de dependências |

### Guia de Início Rápido

```powershell
# Verificar dependências
.\setup.ps1

# Ou instalar tudo automaticamente
.\setup.ps1 -AutoInstall

# Ler guia rápido
notepad .\QUICKSTART.md
```

## Arquivos do Projeto

```
animesdl.ps1          → Script principal unificado
animesdl.common.ps1   → Módulo comum reutilizável
animesonlinecc.ps1    → Módulo legado AnimesOnlineCC
animesdigital.ps1     → Módulo legado AnimesDigital
tests/                → Testes unitários
examples/             → Exemplos de uso
docs/                 → Documentação técnica detalhada
```

## Licença

MIT License

## Contribuições

Abram issues para bugs ou solicitações de novos sites suportados.

## Exemplos

Arquivos de exemplo na pasta `examples/`:

| Arquivo | Uso |
|---------|-----|
| `01-basic-download.ps1` | Download básico de temporada única |
| `02-selective-download.ps1` | Download de episódios específicos |
| `03-advanced-download.ps1` | Downloads com logs, paralelismo, pastas |
| `04-mixed-strategies.ps1` | Override de site e estratégias avançadas |