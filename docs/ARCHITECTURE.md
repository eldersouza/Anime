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
│  │ Detecta site    │  │ Normaliza temporada │                │ │
│  └─────────────────┘  └─────────────────┘  └────────────────────┘ │
│           │                       │                    │         │
│           ▼                       ▼                    ▼         │
│  ┌─────────────────┐  ┌─────────────────┐  ┌────────────────────┐ │
│  │ Resolve-Dependencias │              │  │ Validações         │ │
│  │ (Chocolatey,    │  │                 │  │                    │ │
│  │  aria2c, FFmpeg)│  │                 │  │                    │ │
│  └─────────────────┘  └─────────────────┘  └────────────────────┘ │
│           │                                                    │    │
│           ▼                                                    │    │
│  ┌─────────────────┐  ┌─────────────────────────────────────┐  │    │
│  │ Headers por Site│──│  Funções de Download                │  │    │
│  │ (User-Agent,    │  │  ───────────────────────────────    │  │    │
│  │  Referer, etc.) │  │  • Invoke-AnimesOnlineCcDownload   │  │    │
│  └─────────────────┘  │  • Invoke-AnimesDigitalDownload    │  │    │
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

## Fluxo de Dados

### AnimesOnlineCC (Direct Download MP4)

```
URL → Resolve-Site → AnimesOnlineCC
        ↓
Obter-SeasonsEAcoes → Descoberta temporadas/episódios
        ↓
Filtrar-Seasons → Filtra por -Season
        ↓
Get-HighestQualityVideoLink → iframe Blogger → Token → URL MP4
        ↓
Invoke-Aria2cDownload / Download-Video-PowerShell → Arquivo MP4
        ↓
Nome: S{Temporada:D2}E{Episodio:D2}.mp4
```

### AnimesDigital (Streaming HLS/DASH)

```
URL → Resolve-Site → AnimesDigital
        ↓
Obter-Episodes → Descoberta episódios na página
        ↓
Obter-VideoM3u8 → iframe JWPlayer → Playlist URL
        ↓
Select-MelhorM3u8 → HEAD request → seleciona melhor qualidade
        ↓
Processar-M3u8 → Download segmentos (curl) → concatenação (FFmpeg)
        ↓
Nome: S{Temporada:D2}E{Episodio:D2}.mp4
[TempDir: <Episode>-TEMP mantido por padrão]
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
| Arquivo | `S{Temporada:D2}E{Episodio:D2}.mp4` | `S01E01.mp4` |
| Pasta Anime | `<Anime>` | `Overgeared` |
| Pasta Temporada | `Temporada X` | `Temporada 1` |
| Pasta Temp | `<NomeBase>-TEMP` | `S01E01-TEMP` |

## Políticas

### Log Levels

| Nível | Console | Arquivo | Uso |
|-------|---------|---------|-----|
| None | Erros + resumo | - | Execução normal |
| Info | Progresso | ✓ | Debug geral |
| Debug | Detalhado | ✓ | Desenvolvimento |

### KeepTempDir

| Site | Padrão | Comportamento |
|------|--------|---------------|
| AnimesOnlineCC | ignorado | Não cria -TEMP |
| AnimesDigital | `$true` | Mantém `<Episode>-TEMP` |
| `$false` | - | Remove pasta ao final |

### Season Resolution

| Site | Valor | Comportamento |
|------|-------|---------------|
| AnimesOnlineCC | `N` | Apenas temporada N |
| AnimesOnlineCC | `All` | Todas as temporadas |
| AnimesDigital | qualquer | Sempre `Temporada 1` |