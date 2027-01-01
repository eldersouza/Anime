# Dependências

O AnimesDL requer diferentes dependências conforme o site e estratégia de download.

## Dependências por Site

| Site | Dependências | Instalação Automática |
|------|--------------|----------------------|
| AnimesOnlineCC | aria2c, curl.exe | Via Chocolatey |
| AnimesDigital | FFmpeg, curl.exe | Via Chocolatey |
| MeusAnimes | aria2c, curl.exe (FFmpeg opcional, fallback HLS) | Via Chocolatey |

---

## AnimesOnlineCC

### aria2c

**O que é:** Aria2 é um download manager leve de linha de comando.

**Uso:** Download direto de arquivos MP4 com múltiplas conexões.

**Instalação:**
```powershell
# Via Chocolatey (recomendado)
choco install aria2

# Ou download manual
# https://github.com/aria2/aria2/releases
```

**Verificação:**
```powershell
aria2c --version
```

**Fallback:** Se aria2c não estiver disponível, o script usa `Download-Video-PowerShell` com Invoke-WebRequest.

### curl.exe

**O que é:** Cliente HTTP da linha de comando (já incluso no Windows).

**Uso:** Requisições HTTP para headers e download de segmentos.

**Verificação:**
```powershell
$env:SystemRoot\System32\curl.exe --version
```

---

## MeusAnimes

Mesmas dependências do AnimesOnlineCC: **aria2c** (download direto de MP4 via token Blogger ou embed multi-servidor, com fallback PowerShell) e **curl.exe** (requisições HTTP de páginas, API do player e embed).

O **FFmpeg** é **opcional** para o MeusAnimes: só é necessário quando a fonte resolvida for HLS/m3u8 (fallback via `Processar-M3u8`), pois a prioridade é sempre MP4.

---

## AnimesDigital

### FFmpeg

**O que é:** Ferramenta de manipulação de mídia.

**Uso:** Concatenar segmentos HLS/DASH em arquivo MP4.

**Instalação:**
```powershell
# Via Chocolatey (recomendado)
choco install ffmpeg

# Ou via scoop
scoop install ffmpeg

# Manualmente: https://ffmpeg.org/download.html
```

**Verificação:**
```powershell
ffmpeg -version
```

### curl.exe

**O que é:** Cliente HTTP da linha de comando.

**Uso:** Download de segmentos em paralelo.

**Verificação:**
```powershell
$env:SystemRoot\System32\curl.exe --version
```

---

## Chocolatey (Opcional)

**O que é:** Gerenciador de pacotes para Windows.

**Uso:** Instalação automática de dependências.

**Instalação (como Administrador):**
```powershell
Set-ExecutionPolicy Bypass -Scope Process -Force
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072
iex ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))
```

---

## Verificação de Dependências Manual

```powershell
# Verificar aria2c
if (Get-Command aria2c -ErrorAction SilentlyContinue) {
    Write-Host "aria2c: OK" -ForegroundColor Green
} else {
    Write-Host "aria2c: NÃO ENCONTRADO" -ForegroundColor Red
}

# Verificar FFmpeg
if (Get-Command ffmpeg -ErrorAction SilentlyContinue) {
    Write-Host "FFmpeg: OK" -ForegroundColor Green
} else {
    Write-Host "FFmpeg: NÃO ENCONTRADO" -ForegroundColor Red
}

# Verificar curl
if (Test-Path "$env:SystemRoot\System32\curl.exe") {
    Write-Host "curl.exe: OK" -ForegroundColor Green
} else {
    Write-Host "curl.exe: NÃO ENCONTRADO" -ForegroundColor Red
}
```

## Variáveis de Ambiente

### PowerShell 5.1+

O script detecta automaticamente:
- `aria2c` via `Get-Command`
- `ffmpeg` via `Get-Command`
- `curl.exe` via `$env:SystemRoot\System32\curl.exe`

### PATH Recomendado

Para evitar problemas, adicione ao PATH:
```
C:\Program Files\aria2\
C:\ffmpeg\bin\
```

---

## Alternativas Sem Chocolatey

### Sem aria2c

O script continua funcionando com download via PowerShell, embora mais lento:
```powershell
.\animesdl.ps1 -Anime "Teste" -URL "..." -Season 1
# Usa Invoke-WebRequest como fallback automático
```

### Sem FFmpeg

Não é possível baixar via AnimesDigital sem FFmpeg, pois requer concatenação de segmentos.

### curl.exe Não Disponível

Para testes ou ambientes headless, instale curl manualmente:
```powershell
# Via winget
winget install --id=CurveDye.Curl

# Via Chocolatey
choco install curl
```