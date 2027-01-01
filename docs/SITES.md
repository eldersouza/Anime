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
- Pasta padrão: `<Anime>\Temporada X\S{Season:D2}E{Episode:D2}.mp4` (com `-OutputDir`, salva em `<OutputDir>\<Anime>\Temporada X\`)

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
- Exemplo: `-Season 2 -Episode 10..11` → `Temporada 2\S02E10.mp4` e `Temporada 2\S02E11.mp4` (com `-OutputDir "Z:\Animes"`: `Z:\Animes\<Anime>\Temporada 2\S02E10.mp4` e `S02E11.mp4`)
- `-Episode`: `0` (padrão) baixa todos (descobre todas as páginas); `N`, `N,M,...` ou faixa inclusiva `A..B` (`1..3`, `"1..3"`) filtra pelo **número real do episódio** e baixa imediatamente os episódios encontrados em cada página, encerrando a paginação assim que todos os solicitados forem processados (sem consultar páginas restantes). Duplicados são removidos e ordenados; ausentes geram aviso e são contabilizados como `Inexistentes`; se nenhum existir, nenhuma pasta é criada
- A pasta `<NomeBaseDoEpisode>-TEMP` segue `MEMORY.md` e `-KeepTempDir` (padrão `$true`: mantém)

---

## MeusAnimes

**URL:** https://meusanimes.blog

### Estratégia de Download

- **Tipo:** Direto MP4 (via token Blogger ou embed multi-servidor); fallback HLS/m3u8 quando não houver MP4
- **Motor:** aria2c (com fallback PowerShell); FFmpeg apenas para fallback HLS
- **Segmentos:** Não aplicável (download direto; sem pasta `-TEMP`)

### Como Funciona

1. **Descoberta de Temporadas/Episódios** (`Obter-SeasonsEAcoes-MeusAnimes`)
   - Acessa a URL principal (`/a/<slug>/`)
   - Faz parsing tolerante a aspas simples/duplas e acentuação (`Episódio`/`Episodio`)
   - Extrai o **número real do episódio** pelo atributo `numerando` (formato `temporada - episodio`), com fallback pelo texto do link — nunca deriva temporada/episódio do slug
   - Deduplica por URL e preserva a ordem; suporta listas esparsas (ex.: One Piece, 255 episódios listados numerados até 1180)

2. **Resolução do Vídeo em Cadeia** (`Get-MeusAnimesVideoLink` + `Resolve-MeusAnimesVideoUrl`)
   - Acessa a página do episódio (`/e/<slug>/`)
   - Cadeia de candidatos com fallback, tentando em ordem até obter mídia válida:
     - **Blogger** (`video.g?token=...`) → extrator genérico `Get-BloggerVideoLink` (itags/qualidades, preferência MP4)
     - **API do player** (`serv*.meusdoramas.club/posts/get-video.php?episode_number=...&season_number=...&tmdb=...`) → normaliza `videoUrl` (string ou array)
     - **Seletor de servidores** (`Servidor 01/02/03` via `iframe.php?a|b|c`) → segue destino (`#/video/...` → API; `/embed/` → embed)
     - **Embed** (`video.meusdoramas.club/embed/...`) → `Get-MeusAnimesEmbedDirectUrl` extrai fontes JWPlayer, priorizando MP4
     - **URL direta** `.mp4`/`.m3u8` → retornada conforme o tipo
   - Proteções: try/catch por candidato, limite de profundidade (anti-loop), limite de candidatos

3. **Download**
   - MP4 direto via aria2c (múltiplas conexões), com fallback `Download-Video-PowerShell`
   - HLS (quando resolvido como m3u8): pipeline FFmpeg existente (`Processar-M3u8`); se falhar, tenta o próximo candidato/servidor antes de marcar falha

### Headers Necessários

```
User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:162.0) Gecko/20100101 Firefox/162.0
Accept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8
Accept-Language: pt-BR,pt;q=0.9,en-US;q=0.8,en;q=0.7
Referer: https://meusanimes.blog/
```

Perfis adicionais: JSON para a API `get-video.php` (Referer do host `serv*.meusdoramas.club`), headers de embed para `iframe.php` e `video.meusdoramas.club/embed/...`, e reuso do perfil Blogger para tokens `video.g`.

### Regra de Season e episódios

- Mesmo modelo do AnimesOnlineCC: `-Season N` baixa apenas a temporada N; `-Season All` baixa todas as temporadas da URL
- `-Episode` usa o **número real do episódio** (como exibido/listado no site via `numerando`/texto), **não** o índice sequencial — necessário por causa das listas esparsas e dos slugs inconsistentes
- Episódios solicitados e não encontrados são reportados como `Inexistentes` no resumo, sem criar pastas órfãs
- Pasta padrão: `<Anime>\Temporada X\S{Season:D2}E{Episode real}.mp4` (com `-OutputDir`, salva em `<OutputDir>\<Anime>\Temporada X\`)
- **Sem pasta `-TEMP`**: `-KeepTempDir` é ignorado (download direto)

---

## Comparação Rápida

| Característica | AnimesOnlineCC | AnimesDigital | MeusAnimes |
|----------------|----------------|---------------|------------|
| Tipo | Direto MP4 | Streaming HLS/DASH | Direto MP4 (Blogger/embed) + fallback HLS |
| Motor | aria2c | FFmpeg | aria2c (FFmpeg só no fallback HLS) |
| Segmentos | Não | Sim | Não |
| TempDir | Ignorado | Mantido por padrão | Ignorado |
| Temporadas | Sim (busca e nomeação) | Não na busca; `-Season` define pasta/nome | Sim (busca e nomeação) |
| `-Episode` | Índice sequencial por Season | Número real do episódio | Número real do episódio |
| Qualidade | Alta (1080p) | Alta (1080p+) | Alta (720p+ conforme fonte) |
| Velocidade | Rápida | Moderada (concatenação) | Rápida |
| Dependências | aria2c | FFmpeg + curl | aria2c + curl (FFmpeg opcional p/ HLS) |

## `-OutputDir` em unidade de rede mapeada (todos os sites)

Válido para AnimesOnlineCC, AnimesDigital e MeusAnimes. Em todos os sites, `-OutputDir` é a **pasta base** e o destino final é sempre `<OutputDir>\<Anime>\Temporada N\`. Quando `-OutputDir` começa com letra de unidade (ex.: `-OutputDir "Z:\Animes"`), o script:

1. Verifica se a unidade existe no contexto atual via `Get-CimInstance Win32_LogicalDisk`.
2. Se existir, mantém o caminho informado.
3. Se não existir (ex.: script executado como Administrador ou outro usuário), procura a letra nos mapeamentos de rede do perfil em `HKCU:\Network` e, quando encontrada, substitui a letra pelo `RemotePath` UNC correspondente antes do download.
4. Sem letra de unidade (caminho UNC ou relativo), segue o processamento normal.

Se a letra não for encontrada nem localmente nem em `HKCU:\Network`, um aviso é registrado no log e o caminho informado é usado como está.