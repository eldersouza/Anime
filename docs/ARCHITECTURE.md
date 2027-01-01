# Arquitetura do AnimesDL

## Visão Geral

O AnimesDL é um sistema modular de download de vídeos baseado em PowerShell, dividido em:

```
animesdl.ps1          → Script principal (orquestração)
animesdl.common.ps1   → Módulo compartilhado (funções reutilizáveis)
animesonlinecc.ps1    → Módulo legado (compatibilidade)
animesdigital.ps1     → Módulo legado (compatibilidade)
tests/                → Testes unitários
```

## Diagrama de Arquitetura

```
┌─────────────────────────────────────────────────────────────────────┐
│                        animesdl.ps1                              │
│  (Script Principal - Orquestração)                                │
│                                                                     │
│  ┌─────────────────┐  ┌─────────────────┐  ┌────────────────────┐ │
│  │ Resolve-Site    │  │ Resolve-Season  │  │ Resolve-OutputFile │ │
│  │ Detecta site    │  │ Normaliza temporada │  Nome final     │ │
│  └─────────────────┘  └─────────────────┘  └────────────────────┘ │
│           │                       │                    │         │
│  ┌────────▼────────┐  ┌──────────▼──────┐  ┌──────────▼─────────┐ │
│  │ Resolve-Episodes│  │ Format-Episodes │  │ Validações         │ │
│  │ Expand-Episode- │  │ (logs/avisos)   │  │ • OutputFile       │ │
│  │ Tokens (A..B)   │  │                 │  │ • MultiSeason      │ │
│  └─────────────────┘  └─────────────────┘  └────────────────────┘ │
│           │                                                    │    │
│           ▼                                                    ▼    │
│  ┌─────────────────┐  ┌─────────────────┐  ┌────────────────────┐ │
│  │ Resolve-Dependencias │              │  │ Resolve-Caminhos   │ │
│  │ (Chocolatey,    │  │                 │  │ Base / OutputDir   │ │
│  │  aria2c, FFmpeg)│  │                 │  │ + Resolve-Output-  │ │
│  │                 │  │                 │  │   DirEfetiva (UNC) │ │
│  └─────────────────┘  └─────────────────┘  └────────────────────┘ │
│           │                                                    │    │
│           ▼                                                    │    │
│  ┌─────────────────┐  ┌─────────────────────────────────────┐  │    │
│  │ Headers por Site│──│  Funções de Download                │  │    │
│  │ (User-Agent,    │  │  ───────────────────────────────    │  │    │
│  │  Referer, etc.) │  │  • Invoke-AnimesOnlineCcDownload   │  │    │
│  └─────────────────┘  │  • Invoke-AnimesDigitalDownload    │  │    │
│                       │  • Invoke-MeusAnimesDownload       │  │    │
│                       │  • Invoke-Aria2cDownload           │  │    │
│                       │  • Processar-M3u8                  │  │    │
│                       └─────────────────────────────────────┘  │    │
└──────────────────────────────┬─────────────────────────────────┘    │
                                 │                                     │
                                 ▼                                     │
│  ┌────────────────────────────────────────────────────────────────┐ │
│  │                  animesdl.common.ps1                           │ │
│  │  (Módulo Comum - Dot-Sourced)                                 │ │
│  │                                                                │ │
│  │  ┌─────────────────────┐  ┌─────────────────────┐            │ │
│  │  │ Naming & Files      │  │ Logging             │            │ │
│  │  │ • Get-NomeArquivo...│  │ • Initialize-Log    │            │ │
│  │  │ • Test-Arquivo...   │  │ • Write-Log         │            │ │
│  │  │ • Criar-Diretorio   │  │                     │            │ │
│  │  └─────────────────────┘  └─────────────────────┘            │ │
│  │                                                                │ │
│  │  ┌─────────────────────┐  ┌─────────────────────┐            │ │
│  │  │ Dependencies        │  │ HTTP & Download     │            │ │
│  │  │ • Resolve-Dependen. │  │ • Invoke-Curl...    │            │ │
│  │  │ • Instalar-Chocaly  │  │ • Download-Video    │            │ │
│  │  │ • Test-FFmpeg...    │  │ • Invoke-Aria2c...  │            │ │
│  │  └─────────────────────┘  └─────────────────────┘            │ │
│  │                                                                │ │
│  │  ┌─────────────────────┐  ┌─────────────────────┐            │ │
│  │  │ Blogger/Blogspot    │  │ Segments (HLS/DASH) │            │ │
│  │  │ • Get-Blogger...  │  │ • Processar-M3u8    │            │ │
│  │  │ • ConvertFrom...  │  │ • Download-Segmentos│            │ │
│  │  └─────────────────────┘  └─────────────────────┘            │ │
│  └────────────────────────────────────────────────────────────────┘ │
│                                 │                                     │
└─────────────────────────────────────────────────────────────────────┘
```

`Validações`: `-OutputFile` (somente com um episódio) e confirmação `Yes/No` para `-Season All` + `-Episode` + `-OutputFile` quando há mais de uma Season.

## Fluxo de Dados

### AnimesOnlineCC (Direct Download MP4)

```
URL → Resolve-Site → AnimesOnlineCC
        ↓
Obter-SeasonsEAcoes → Descoberta temporadas/episódios
        ↓
Filtrar-Seasons → Filtra por -Season
        ↓
Resolve-Episodes (`0` = todos; `N`, `N,M,...`, `A..B`) → valida existência antes de criar pastas
        ↓
[Se -Season All + -Episode + -OutputFile e >1 Season] → Confirmar-OutputFileMultiSeason (Yes/No)
        ↓
Get-HighestQualityVideoLink → iframe Blogger → Token → URL MP4
        ↓
Invoke-Aria2cDownload / Download-Video-PowerShell → Arquivo MP4
        ↓
Nome: S{Season:D2}E{Episode:D2}.mp4 (ou -OutputFile, com um único episódio)
```

### AnimesDigital (Streaming HLS/DASH)

```
URL → Resolve-Site → AnimesDigital
        ↓
Resolve-Season → -Season definido para nomeação/pasta (N ou All→1); ignorado na busca no site
        ↓
Obter-Episodes → Descoberta episódios na página (sem filtro de Season)
        ↓
Resolve-Episodes (`0` = todos; `N`, `N,M,...`, `A..B`) → filtra pelo número real ANTES de criar pastas
        ↓
Obter-VideoM3u8 → iframe JWPlayer → Playlist URL
        ↓
Select-MelhorM3u8 → HEAD request → seleciona melhor qualidade
        ↓
Processar-M3u8 → Download segmentos (curl) → concatenação (FFmpeg)
        ↓
Nome: Temporada N\S{N:D2}E{Episode:D2}.mp4 (ou -OutputFile, com um único episódio)
[TempDir: <NomeBase>-TEMP mantido por padrão, conforme -KeepTempDir]
```

### MeusAnimes (Direct Download MP4 — Blogger / Embed multi-servidor)

```
URL → Resolve-Site (meusanimes.blog) → MeusAnimes
        ↓
Obter-SeasonsEAcoes-MeusAnimes → Descoberta temporadas/episódios (número real via numerando)
        ↓
Filtrar-Seasons → Filtra por -Season (modelo AnimesOnlineCC)
        ↓
Resolve-Episodes (`0` = todos; `N`, `N,M,...`, `A..B`) → filtra pelo número real antes de criar pastas
        ↓
Resolve-MeusAnimesVideoUrl → cadeia com fallback:
  • Blogger (video.g?token=) → Get-BloggerVideoLink → URL MP4
  • API get-video.php (serv*.meusdoramas.club) → videoUrl (string/array)
  • Seletor de servidores (iframe.php a|b|c) → API ou embed
  • Embed video.meusdoramas.club → Get-MeusAnimesEmbedDirectUrl (prioriza MP4; HLS como fallback)
        ↓
Invoke-Aria2cDownload / Download-Video-PowerShell (MP4) ou Processar-M3u8 (fallback HLS)
        ↓
Nome: Temporada N\S{N:D2}E{Episode real}.mp4 (ou -OutputFile, com um único episódio)
[Sem pasta -TEMP: download direto; -KeepTempDir ignorado]
```

## Estratégias de Download

### Engine Segments (Padrão para AnimesDigital)

1. **Processar-M3u8** lê o arquivo m3u8
2. Usa **curl.exe** para baixar segmentos em paralelo
3. **FFmpeg** concatena segmentos usando concat-demuxer
4. Cria arquivo MP4 final

### Engine Aria2c (Aplicável a AnimesOnlineCC)

1. Extrai URL direta do vídeo MP4
2. **aria2c** faz download com suporte a:
   - Múltiplas conexões por arquivo
   - Download resumível
   - Partição de arquivos grandes
3. Fallback para PowerShell quando aria2c indisponível

### Fallback Player 2/Blogger (Etapa 20)

Quando o Player FHD falha:

1. **Get-BlogspotUrlsFromHtml** → extrai iframes Blogger
2. **Get-BloggerVideoLink** → resolva token e URL do vídeo
3. **Invoke-Aria2cDownload** → download direto
4. Repete para outros iframes caso falhe

## Nomenclatura Padrão

| Componente | Formato | Exemplo |
|------------|---------|---------|
| Arquivo | `S{Season:D2}E{Episode:D2}.mp4` (ou `-OutputFile`) | `S01E01.mp4` |
| Pasta Anime | `<Anime>` | `Overgeared` |
| Pasta Temporada | `Temporada N` (todos os sites; no AnimesDigital `N` vem de `-Season`, `All`→`1`) | `Temporada 1` / `Temporada 2` |
| Pasta Temp | `<NomeBase>-TEMP` | `S01E01-TEMP` |

`-OutputDir` define a pasta **base** e o script sempre anexa `<Anime>\Temporada N` (ex.: `-OutputDir "Z:\Animes" -Anime "Bleach" -Season 1` → `Z:\Animes\Bleach\Temporada 1\`). Quando o caminho começa com letra de unidade, o script valida a unidade no contexto atual (`Get-CimInstance Win32_LogicalDisk`); se a letra não existir localmente mas houver mapeamento em `HKCU:\Network`, a letra é substituída pelo `RemotePath` UNC antes do download. `-Episode` aceita `0` (todos), lista (`1,2,5`) ou faixa inclusiva (`1..3`, `"1..3"`, `"1..3,7"`), sempre deduplicada e ordenada; episódios ausentes geram aviso e contam como falha, sem criar pastas órfãs se nenhum existir.

## Políticas

### Log Levels

| Nível | Console | Arquivo | Uso |
|-------|---------|---------|-----|
| None | Nome do arquivo (`Progress`) + Fatal (erros de processos externos) + resumo | - | Execução normal (saída de FFmpeg/aria2c suprimida) |
| Info | Progresso | ✓ | Debug geral |
| Debug | Detalhado | ✓ | Desenvolvimento |

### KeepTempDir

| Site | Padrão | Comportamento |
|------|--------|---------------|
| AnimesOnlineCC | ignorado | Não cria -TEMP |
| AnimesDigital | `$true` | Mantém `<Episode>-TEMP` |
| MeusAnimes | ignorado | Não cria -TEMP (download direto) |
| `$false` | - | Remove pasta ao final |

### Season Resolution

| Site | Valor | Comportamento |
|------|-------|---------------|
| AnimesOnlineCC | `N` | Apenas temporada N (busca e nomeação) |
| AnimesOnlineCC | `All` | Todas as temporadas |
| AnimesDigital | `N` | Ignorado na busca de episódios no site; usado para pasta `Temporada N` e nome `S{N:D2}E{Episode:D2}.mp4` |
| AnimesDigital | `All` | Ignorado na busca; fallback para `1` (pasta `Temporada 1` / `S01E...`, com aviso) |
| MeusAnimes | `N` | Apenas temporada N (busca e nomeação, modelo AnimesOnlineCC) |
| MeusAnimes | `All` | Todas as temporadas |