# Guia Rápido - AnimesDL

## 1. Preparação

### Verifique as dependências (opcional)

```powershell
# PowerShell - Verificar o que já está instalado
where.exe aria2c
ffmpeg -version
$env:SystemRoot\System32\curl.exe --version
```

### Instale o Chocolatey (opcional, mas recomendado)

```powershell
# Executar como Administrador
Set-ExecutionPolicy Bypass -Scope Process -Force
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072
iex ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))
```

---

## 2. Download Básico

### AnimesOnlineCC (Download Direto MP4)

```powershell
# Abra o PowerShell na pasta do projeto
cd "C:\Users\elder.souza\Documents\Projetos\Anime"

# Download de Overgeared - Temporada 1
.\animesdl.ps1 -Anime "Overgeared" -URL "https://animesonlinecc.to/anime/overgeared" -Season 1
```

**Resultado:**
```
Overgeared\
└── Temporada 1\
    ├── S01E01.mp4
    ├── S01E02.mp4
    └── ...
```

### AnimesDigital (Streaming HLS/DASH)

```powershell
# Download de Solo Leveling - Temporada 1
.\animesdl.ps1 -Anime "Solo Leveling" -URL "https://animesdigital.org/solo-leveling" -Season 1

# -Season define a pasta e o prefixo dos arquivos (a busca no site usa apenas a URL)
.\animesdl.ps1 -Anime "Fukigen na Mononokean" -URL "https://animesdigital.org/anime/a/fukigen-na-mononokean-tsuzuki" -Season 2 -Episode 10..11
# => Fukigen na Mononokean\Temporada 2\S02E10.mp4 e S02E11.mp4
```

> No AnimesDigital, `-Season` **não** filtra/busca episódios no site (o site não organiza temporadas na URL); ele define apenas a pasta `Temporada N` e o nome `S{NN}E<Episódio>.mp4`. Com `-Season All`, cai para `1` (`Temporada 1\S01E...`).

### MeusAnimes (Blogger / Embed multi-servidor)

```powershell
# Download de Sudachi no Maoujou - Temporada 1, Episódio 1
.\animesdl.ps1 -Anime "Sudachi no Maoujou" -URL "https://meusanimes.blog/a/sudachi-no-maoujou/" -Season 1 -Episode 1

# Número real do episódio (lista esparsa, ex.: One Piece 1180)
.\animesdl.ps1 -Anime "One Piece" -URL "https://meusanimes.blog/a/one-piece/" -Season 1 -Episode 1180
```

**Resultado:**
```
Sudachi no Maoujou\
└── Temporada 1\
    └── S01E01.mp4
```

> No MeusAnimes, `-Episode` usa o **número real do episódio** exibido no site (não o índice sequencial) — essencial para animes com numeração esparsa como One Piece. O download é direto (MP4), sem pasta `-TEMP`, no mesmo padrão do AnimesOnlineCC.

---

## 3. Downloads Parciais

### Baixar episódios específicos (lista ou faixa)

```powershell
# AnimesOnlineCC - Lista de episódios
.\animesdl.ps1 -Anime "Bleach" -URL "https://animesonlinecc.to/bleach" -Season 1 -Episode 1,2,3,4,5

# AnimesOnlineCC - Faixa inclusiva (1, 2 e 3; também aceita "1..3" ou 3..1)
.\animesdl.ps1 -Anime "Bleach" -URL "https://animesonlinecc.to/bleach" -Season 1 -Episode 1..3

# AnimesDigital - Episódio 10 apenas
.\animesdl.ps1 -Anime "My Hero Academia" -URL "https://animesdigital.org/my-hero-academia" -Season 1 -Episode 10

# MeusAnimes - Número real do episódio (lista esparsa)
.\animesdl.ps1 -Anime "One Piece" -URL "https://meusanimes.blog/a/one-piece/" -Season 1 -Episode 1180
```

`-Episode` aceita `0` (padrão = todos), números isolados, listas (`1,2,5`) e faixas inclusivas (`1..3`, `"1..3"`, `"1..3,7"`). Duplicados são removidos e a ordem é crescente; `0` não pode ser misturado com outros números.

### Baixar todas as temporadas

```powershell
# AnimesOnlineCC
.\animesdl.ps1 -Anime "Attack on Titan" -URL "https://animesonlinecc.to/attack-on-titan" -Season All
```

---

## 4. Configurações Avançadas

### Limite de downloads paralelos

```powershell
# Máximo de 3 downloads simultâneos
.\animesdl.ps1 -Anime "Demon Slayer" -URL "https://animesdigital.org/demon-slayer" -Season 1 -ParallelLimit 3
```

### Logs de debug

```powershell
# Gerar log em arquivo
.\animesdl.ps1 -Anime "Jujutsu Kaisen" -URL "..." -Season 1 -LogLevel Debug -LogFile "debug.log"
```

### Pasta de saída personalizada

```powershell
# Usar outra pasta base (o script cria <Anime>\Temporada N dentro dela)
# => C:\Meus Downloads\Vídeos\Chainsaw Man\Temporada 1\
.\animesdl.ps1 -Anime "Chainsaw Man" -URL "..." -Season 1 -OutputDir "C:\Meus Downloads\Vídeos"
```

> Se `-OutputDir` usar uma unidade de rede mapeada (ex.: `Z:\Animes`) e o script estiver rodando em outro contexto onde essa letra não existe (ex.: como Administrador), o script tenta resolver automaticamente para o caminho UNC da unidade mapeada (`HKCU:\Network`) antes de iniciar o download.

### Remover pasta temporária

```powershell
# Remove a pasta -TEMP após o download
.\animesdl.ps1 -Anime "Spy x Family" -URL "..." -Season 1 -KeepTempDir $false
```

### Nome de arquivo customizado

```powershell
# Episódio 6 com nome personalizado (somente com um único episódio em -Episode)
.\animesdl.ps1 -Anime "Chainsaw Man" -URL "https://animesdigital.org/..." -Season 1 -Episode 6 -OutputFile "Episódio06"
```

> `-OutputFile` aceita apenas o nome do arquivo (sem caminho), exige exatamente um episódio em `-Episode` e adiciona `.mp4` automaticamente quando a extensão é omitida. Com `-Season All` e mais de uma Season no AnimesOnlineCC, o script pede confirmação `Yes/No` antes de baixar (todos os arquivos receberão o mesmo nome).

---

## 5. Comandos Úteis

| Comando | Descrição |
|---------|-----------|
| `Get-Help .\animesdl.ps1 -Full` | Ver ajuda completa do script |
| `ls .\Overgeared\Temporada 1\` | Listar arquivos baixados |
| `Get-Content .\download.log` | Verificar logs |

---

## 6. Problemas Comuns

### "aria2c não encontrado"

```powershell
# Instalar via Chocolatey
choco install aria2
```

### "FFmpeg não encontrado"

```powershell
# Instalar via Chocolatey
choco install ffmpeg
```

### "Nenhuma temporada encontrada"

- Verifique se a URL está correta
- Tente com `-Site AnimesOnlineCC`, `-Site AnimesDigital` ou `-Site MeusAnimes` manualmente

### Download muito lento

- Reduza `-ParallelLimit` para conexões mais lentas
- Verifique sua conexão de internet

---

## 7. Próximos Passos

- Consulte `Readme.md` para documentação completa
- Veja `docs/SITES.md` para detalhes técnicos de cada site
- Consulte `docs/DEPENDENCIES.md` para instalação de dependências