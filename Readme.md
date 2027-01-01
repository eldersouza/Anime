# AnimesDL - Download de Animes pra fins de Backup

Script PowerShell para download de episódios de animes de plataformas como **AnimesOnlineCC**, **AnimesDigital** e **MeusAnimes** com o intuito de fazer backup para assistir posteriormente para evitar que o site saia do ar e não seja possível assistir os animes desejados.

## 1. Pré-requisitos

### A) Obrigatórios:

- PowerShell 5.1 ou superior
- aria2c (instalado automaticamente via Chocolatey ou manualmente)
- FFmpeg (instalado automaticamente para AnimesDigital)
- curl.exe (já incluso no Windows)

> ⚠️ Instale o Chocolatey com permissões de administrador para instalação automática de dependências.

### B) Opcionais:

- git

## 2. Instalação

### 2.1. Scripts

#### 2.1.1. Através do Git

```powershell
# Clonar ou baixar o script
git clone https://github.com/eldersouza/AnimesDL.git
cd animesdl
```
> ⚠️ Se o Git não estiver instalado, então instale ele seguindo os passos indicados no Site Oficial: https://git-scm.com/install/windows.

#### 2.1.2. Através do pacote de instalação

- Baixar o repositório
    1. Acesse a página do repositório no GitHub: [https://github.com/eldersouza/Anime](https://github.com/eldersouza/Anime).
    2. Clique no botão verde **`<> Code`** (localizado acima da lista de arquivos).
    3. No menu que abrir, clique em **`Download ZIP`**.
    4. Aguarde o download do arquivo `Anime-main.zip` terminar (ele geralmente fica salvo na sua pasta **Downloads**).

- Descompactar os arquivos
    1. Abra o gerenciador de arquivos do seu sistema e vá até a pasta onde o arquivo foi salvo.
    2. Localize o arquivo **`Anime-main.zip`**.
    3. Extraia o conteúdo para o diretório desejado:
        * **Windows:** Clique com o botão direito sobre o arquivo, selecione **Extrair Tudo...**, escolha a pasta de destino e clique em **Extrair**.
        * **Linux / macOS:** Dê um duplo clique no arquivo ou clique com o botão direito e selecione **Extrair aqui** (ou **Extrair para...**).
    4. Abra a pasta descompactada (`Anime-main`) para acessar os arquivos do projeto.

- Desbloquear a execução dos scripts (**Windows**)

    Para todos os scripts (***.ps1**), execute o passo abaixo:

    1. Clicar com botão direito → Propriedades → Marcar a opção **Desbloquear** e clicar em **OK**



### 2.2. Pré-requisitos 

```powershell
# Verificar dependências
.\setup.ps1

# Ou instalar tudo automaticamente
.\setup.ps1 -AutoInstall
```

## 3. Uso Básico

Uso básico do script animesdl.ps1:

```powershell
# Sintaxe
.\animesdl.ps1 -Anime "<nome>" -URL "<url>" -Season <número>

# Exemplo: Download de Overgeared (Temporada 1)
.\animesdl.ps1 -Anime "Overgeared" -URL "https://animesonlinecc.to/anime/tempal-item-no-chikara/" -Season 1
```

## 4. Parâmetros

| Parâmetro | Tipo | Padrão | Descrição |
|-----------|------|--------|-----------|
| `-Anime` | string | obrigatório | Nome da pasta do anime |
| `-URL` | string | obrigatório | URL do anime (auto-detecta o site) |
| `-Season` | string | obrigatório | Número da temporada ou "All". No AnimesDigital, a busca de episódios no site ignora o valor (usa apenas a URL), mas ele define a pasta/nome dos arquivos (ex.: `-Season 2` → `Temporada 2\S02E10.mp4`); `All` → `1` |
| `-Site` | enum | "Auto" | `Auto` (auto-detecção pela URL), `AnimesOnlineCC`, `AnimesDigital` ou `MeusAnimes` |
| `-Episode` | object[] | 0 | `0` = todos; `N`, `N,M,...` ou faixa inclusiva `A..B` (ex.: `1..3`, `3..1`, `"1..3"`, `"1..3,7"`) = episódios específicos (duplicados removidos e ordenados) |
| `-OutputDir` | string | - | Pasta **base** para saída: o script sempre anexa `<Anime>\Temporada X` (ex.: `-OutputDir "Z:\Animes" -Anime "Bleach" -Season 1` → `Z:\Animes\Bleach\Temporada 1\`). Se omitido, usa o diretório atual como base. Se uma letra de unidade de rede mapeada for informada, mas não existir no contexto atual (ex.: script rodando como Administrador/outro usuário), o script tenta resolver para o caminho UNC correspondente em `HKCU:\Network` |
| `-OutputFile` | string | - | Nome customizado do arquivo (somente nome, sem caminho; exige um único episódio em `-Episode`; `.mp4` adicionado se omitido) |
| `-KeepTempDir` | bool | $true | Manter pasta temporária (`<Episódio>-TEMP`); ignorado no AnimesOnlineCC e no MeusAnimes (download direto, sem `-TEMP`) |
| `-ParallelLimit` | int | 5 | Downloads paralelos máximos |
| `-DownloadEngine` | enum | "Segments" | "Segments" ou "Aria2c" |
| `-LogLevel` | enum | "None" | "None", "Info", "Debug" |
| `-LogFile` | string | - | Arquivo para salvar logs (exige `-LogLevel Info` ou `Debug`) |

## 5. Exemplos de Uso

### 5.1. AnimesOnlineCC (Download Direto MP4)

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

### 5.2. AnimesDigital (Streaming HLS/DASH)

```powershell
# AnimesDigital requer FFmpeg para concatenação de segmentos
.\animesdl.ps1 -Anime "Rebirth of the Urban Battalion" -URL "https://animesdigital.org/rebirth-of-the-urban-battalion" -Season 1

# Remover pasta temporária após download
.\animesdl.ps1 -Anime "Rebirth of the Urban Battalion" -URL "https://animesdigital.org/rebirth-of-the-urban-battalion" -Season 1 -KeepTempDir $false

# -Season define a pasta/nome dos arquivos (a busca no site continua usando só a URL)
.\animesdl.ps1 -Anime "Fukigen na Mononokean" -URL "https://animesdigital.org/anime/a/fukigen-na-mononokean-tsuzuki" -Season 2 -Episode 10..11 -KeepTempDir $false
# => Temporada 2\S02E10.mp4 e Temporada 2\S02E11.mp4
```

### 5.3. MeusAnimes (Blogger / Embed multi-servidor)

```powershell
# Download via Blogger (MP4 direto)
.\animesdl.ps1 -Anime "Sudachi no Maoujou" -URL "https://meusanimes.blog/a/sudachi-no-maoujou/" -Season 1 -Episode 1

# Lista esparsa: -Episode usa o número REAL do episódio exibido no site (não o índice sequencial)
.\animesdl.ps1 -Anime "One Piece" -URL "https://meusanimes.blog/a/one-piece/" -Season 1 -Episode 1180

# Embed multi-servidor (resolve automaticamente o melhor MP4 disponível)
.\animesdl.ps1 -Anime "Avatar Aang the Last Airbender 2026 Dublado" -URL "https://meusanimes.blog/a/avatar-aang-the-last-airbender-2026-dublado/" -Season 1 -Episode 1
```

> No MeusAnimes, `-Episode` sempre usa o **número real do episódio** (como exibido no site), o que é essencial para animes com numeração esparsa (ex.: One Piece, com 255 episódios listados numerados até 1180). Não há pasta `-TEMP` (download direto).

### 5.4. Downloads Personalizados

```powershell
# Usar pasta base de saída personalizada
# => C:\Vídeos\Animes\My Hero Academia\Temporada 1\
.\animesdl.ps1 -Anime "My Hero Academia" -URL "https://animesdigital.org/my-hero-academia" -Season 1 -OutputDir "C:\Vídeos\Animes"

# Baixar episódio específico com engine Aria2c (quando disponível)
.\animesdl.ps1 -Anime "My Hero Academia" -URL "https://animesonlinecc.to/my-hero-academia" -Season 1 -Episode 10 -DownloadEngine Aria2c
```

## 6. Estrutura de Pastas Gerada

### 6.1. **AnimesOnlineCC** (padrão, sem `-OutputDir`):

```
<Anime>\
└── Temporada 1\
    ├── S01E01.mp4
    ├── S01E02.mp4
    └── S01E03.mp4
```

### 6.2. **AnimesDigital** (padrão, sem `-OutputDir`): 

- `<Anime>\Temporada N\S{NN}E<Episódio>.mp4`, onde `N` é o valor de `-Season` (ou `1` quando `-Season All`). 

Ex.: Utilizando o parâmetro `-Season 2 -Episode 10..11`:

```
<Anime>\
└── Temporada 2\
    ├── S02E10.mp4
    ├── S02E11.mp4
```

  - A busca/listagem de episódios no site ignora `-Season` (usa somente a URL).
  - Com `-OutputDir`, a pasta informada é a base: os arquivos são salvos em `<OutputDir>\<Anime>\Temporada N\`.

### 6.3. **MeusAnimes** (padrão, sem `-OutputDir`):

Mesmo padrão do AnimesOnlineCC: `<Anime>\Temporada N\S{NN}E<Episódio>.mp4`, onde `N` é o valor de `-Season` (`All` → `1`). Sem pasta `-TEMP`.

```
<Anime>\
└── Temporada 1\
    ├── S01E01.mp4
    ├── S01E02.mp4
    └── ...
```

> O número `<Episódio>` é o número real do episódio no site (ex.: One Piece → `S01E1180.mp4`).

> Com `-OutputDir`, a estrutura `<Anime>\Temporada N\` é mantida dentro da pasta base informada, nos três sites.

## 7. Funcionalidades

### 7.1. Auto-detecção de Site
O script detecta automaticamente se a URL pertence a AnimesOnlineCC, AnimesDigital ou MeusAnimes (`meusanimes.blog` e subdomínios).

### 7.2. Fallback automático
Para AnimesDigital, o script tenta várias estratégias:
1. Tenta baixar via Player FHD padrão
2. Se falhar, usa fallback Player 2 (Blogger) automaticamente

### 7.3. Dependências Automáticas
O script detecta e instala automaticamente:
- **aria2c** (via Chocolatey) - para downloads rápidos em AnimesOnlineCC e MeusAnimes
- **FFmpeg** - para concatenação de segmentos em AnimesDigital (e fallback HLS no MeusAnimes)
- **curl.exe** - para requisições HTTP (já incluso no Windows)

## 8. Logs

```powershell
# Gerar log em arquivo
.\animesdl.ps1 -Anime "Overgeared" -URL "..." -Season 1 -LogFile "download.log" -LogLevel Debug
```

Níveis de log disponíveis:
- `None` (padrão) - Nome do arquivo de cada episódio, erros fatais (incluindo erros do FFmpeg/aria2c) e resumo final; saída normal do FFmpeg/aria2c suprimida
- `Info` - Tudo o anterior + progresso dos downloads (incluindo saída ao vivo do FFmpeg/aria2c)
- `Debug` - URLs, headers, itags e detalhes técnicos

## 9. Documentação Adicional

| Arquivo | Descrição |
|---------|-------------|
| `QUICKSTART.md` | Guia rápido para iniciantes |
| `setup.ps1` | Script para verificar/instalar dependências |
| `docs/ARCHITECTURE.md` | Documentação da arquitetura |
| `docs/SITES.md` | Detalhes de cada site suportado |
| `docs/DEPENDENCIES.md` | Guia de dependências |

## 10. Guia de Início Rápido

### 10.1. Ler guia rápido

- notepad .\QUICKSTART.md

## 10.2. Arquivos do Projeto

```
animesdl.ps1          → Script principal unificado
animesdl.common.ps1   → Módulo comum reutilizável
examples/             → Exemplos de uso
docs/                 → Documentação técnica detalhada
```

## 11. Licença

MIT License

## 12. Contribuições

Abram issues para bugs ou solicitações de novos sites suportados.

## 13. Exemplos

Arquivos de exemplo na pasta `examples/`:

| Arquivo | Uso |
|---------|-----|
| `01-basic-download.ps1` | Download básico de temporada única |
| `02-selective-download.ps1` | Download de episódios específicos |
| `03-advanced-download.ps1` | Downloads com logs, paralelismo, pastas |
| `04-mixed-strategies.ps1` | Override de site e estratégias avançadas |