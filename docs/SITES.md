# Sites Suportados

Este documento descreve detalhes técnicos de cada site suportado pelo AnimesDL.

---

## AnimesOnlineCC

**URL:** https://animesonlinecc.to

### Estratégia de Download

- **Tipo:** Direto MP4 via iframe Blogger
- **Motor:** aria2c (com fallback PowerShell)
- **Segmentos:** Não aplicável (download direto)

### Como Funciona

1. **Descoberta de Temporadas/Episódios**
   - Acesa a URL principal
   - Faz parsing do HTML pelos blocos `<div class="se-c">`
   - Extrai links de episódios e número da temporada

2. **Extração de Vídeo**
   - Acessa página do episódio
   - Encontra iframe do Blogger: `https://*.blogger.com/video.g?token=...`
   - Usa extrator genérico `Get-BloggerVideoLink` para:
     - Decodificar token de vídeo
     - Descobrir itags disponíveis
     - Selecionar melhor qualidade

3. **Download**
   - Usa User-Agent do Firefox
   - aria2c com múltiplas conexões
   - Fallback para Invoke-WebRequest se aria2c falhar

### Headers Necessários

```
User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:162.0) Gecko/20100101 Firefox/162.0
Accept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8
```

### Regra de Season e episódios

- `-Season N`: Baixa apenas temporada N
- `-Season All`: Baixa todas as temporadas da URL
- `-Season` com número não existente: Erro com lista de temporadas disponíveis
- `-Episode`: `0` (padrão) baixa todos; `N`, `N,M,...` ou faixa inclusiva `A..B` (`1..3`, `"1..3"`) usa **índice sequencial por Season**. Duplicados são removidos e ordenados; `0` não pode ser misturado com números. Episódios inexistentes geram aviso e são contabilizados como falha; se nenhum dos solicitados existir, nenhuma pasta é criada
- Com `-Season All` + `-Episode N` + `-OutputFile` e mais de uma Season, pede confirmação `Yes/No` antes do download (todos os arquivos terão o mesmo nome)
- Pasta padrão: `<Anime>\Temporada X\S{Season:D2}E{Episode:D2}.mp4` (com `-OutputDir`, salva direto na pasta informada)

---

## AnimesDigital

**URL:** https://animesdigital.org

### Estratégia de Download

- **Tipo:** Streaming HLS/DASH via m3u8
- **Motor:** FFmpeg (concatenação de segmentos)
- **Engine:** Segments (padrão), possivelmente Aria2c no futuro

### Como Funciona

1. **Descoberta de Episódios**
   - Acessa a URL principal e segue paginação sequencial `/page/N/` (até 20 páginas, 5 s entre requisições), encerrando quando uma página não retornar episódios
   - Faz parsing dos links `/video/a/<id>/` (incluindo IDs alfanuméricos)
   - Extrai número real do episódio via `title_anime` / `alt|title` / `episode_list_episodes_num` (com fallback por ordem invertida)
   - Deduplica por URL e ordena pelo número do episódio; o progresso da paginação é exibido com `-LogLevel Info` ou `Debug`

2. **Extração da Playlist**
   - Acessa página do episódio
   - Encontra iframe do JWPlayer
   - Procura playlists m3u8 em diferentes CDNs

3. **Seleção de Qualidade**
   - Faz HEAD request em todas as playlists candidatas
   - Usa `Content-Length`/`Content-Range` como bandwidth
   - Seleciona maior qualidade disponível

4. **Download de Segmentos**
   - Lê m3u8 e extrai URLs de segmentos
   - Baixa em paralelo usando curl.exe
   - Salva em pasta temporária `<Episode>-TEMP`

5. **Concatenação**
   - FFmpeg concat-demuxer junta segmentos
   - Cria arquivo MP4 final
   - Remove pasta temporária (se `-KeepTempDir $false`)

### CDNs Prioritários

1. `api.anivideo.net/cdn` - Prioridade máxima
2. `cdn-sv01.maximaimg.online` - CDN preferido
3. Outras URLs - Última alternativa

### Headers Necessários

```
User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:162.0) Gecko/20100101 Firefox/162.0
Accept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8
Accept-Language: pt-BR,pt;q=0.9,en-US;q=0.8,en;q=0.7
Referer: https://api.anivideo.net/
```

### Fallback Player 2/Blogger

Quando não há playlist m3u8 disponível:

1. Procura iframes do Blogger/Blogspot
2. Usa `Get-BloggerVideoLink` para extrair URL direta
3. Download via aria2c com fallback PowerShell

### Regra de Temporada e episódios

- AnimesDigital não diferencia temporadas na página: a **busca/listagem de episódios ignora `-Season`** (usa apenas a URL informada)
- `-Season` é usado exclusivamente para **pasta e nomeação dos arquivos**: inteiro positivo `N` → `<Anime>\Temporada N\S{N:D2}E{Episode:D2}.mp4`; `-Season All` → fallback para `1` (com aviso), gravando em `<Anime>\Temporada 1\S01E{Episode:D2}.mp4`
- Exemplo: `-Season 2 -Episode 10..11` → `Temporada 2\S02E10.mp4` e `Temporada 2\S02E11.mp4` (ou direto na pasta exata de `-OutputDir`, mantendo os nomes `S02E...`)
- `-Episode`: `0` (padrão) baixa todos (descobre todas as páginas); `N`, `N,M,...` ou faixa inclusiva `A..B` (`1..3`, `"1..3"`) filtra pelo **número real do episódio** e baixa imediatamente os episódios encontrados em cada página, encerrando a paginação assim que todos os solicitados forem processados (sem consultar páginas restantes). Duplicados são removidos e ordenados; ausentes geram aviso e são contabilizados como `Inexistentes`; se nenhum existir, nenhuma pasta é criada
- A pasta `<NomeBaseDoEpisode>-TEMP` segue `MEMORY.md` e `-KeepTempDir` (padrão `$true`: mantém)

---

## Comparação Rápida

| Característica | AnimesOnlineCC | AnimesDigital |
|----------------|----------------|---------------|
| Tipo | Direto MP4 | Streaming HLS/DASH |
| Motor | aria2c | FFmpeg |
| Segmentos | Não | Sim |
| TempDir | Ignorado | Mantido por padrão |
| Temporadas | Sim (busca e nomeação) | Não na busca; `-Season` define pasta/nome |
| Qualidade | Alta (1080p) | Alta (1080p+) |
| Velocidade | Rápida | Moderada (concatenação) |
| Dependências | aria2c | FFmpeg + curl |