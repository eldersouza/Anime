<#
.SYNOPSIS
    Script de verificação e instalação de dependências para o AnimesDL.
.DESCRIPTION
    Este script verifica se as dependências necessárias estão instaladas
    (aria2c, FFmpeg, curl.exe, git) e instala automaticamente através do
    Chocolatey se necessário.
.PARAMETER AutoInstall
    Instala automaticamente dependências ausentes via Chocolatey.
    Requer permissões de administrador.
.PARAMETER Force
    Força a instalação mesmo que tudo já esteja instalado.
.PARAMETER InstallGit
    Inclui a instalação do Git na lista de dependências a serem instaladas.
    O Git é opcional para o funcionamento do script, mas necessário para clonar o repositório.
.PARAMETER FFmpegGyanDev
    Instala o FFmpeg através do Gyan.dev (https://www.gyan.dev/ffmpeg/builds/)
    ao invés do Chocolatey. Será baixado o pacote "Latest Release" versão full
    (ffmpeg-release-full.7z), instalado em C:\ffmpeg e adicionado ao PATH do usuário.
    É mutuamente exclusivo com a instalação do FFmpeg via Chocolatey.
    Requer permissões de administrador.
.EXAMPLE
    # Verificar apenas
    .\setup.ps1

.EXAMPLE
    # Verificar e instalar automaticamente (aria2c, FFmpeg via Chocolatey, curl.exe)
    .\setup.ps1 -AutoInstall

.EXAMPLE
    # Verificar e instalar automaticamente incluindo Git
    .\setup.ps1 -AutoInstall -InstallGit

.EXAMPLE
    # Verificar e instalar FFmpeg via Gyan.dev (opcional, mutuamente exclusivo com Chocolatey)
    .\setup.ps1 -AutoInstall -FFmpegGyanDev

.EXAMPLE
    # Verificar e forçar reinstalação
    .\setup.ps1 -AutoInstall -Force
#>

[CmdletBinding()]
param(
    [switch]$AutoInstall,
    [switch]$Force,
    [switch]$InstallGit,
    [switch]$FFmpegGyanDev
)

# ==============================================================================
# Funções de verificação
# ==============================================================================

function Test-FFmpeg {
    try {
        $result = ffmpeg -version 2>$null
        return $result -match 'ffmpeg version'
    }
    catch {
        return $false
    }
}

function Test-Aria2c {
    try {
        $result = aria2c --version 2>$null
        return $result -match 'aria2'
    }
    catch {
        return $false
    }
}

function Test-Curl {
    try {
        $curlPath = "$env:SystemRoot\System32\curl.exe"
        if (Test-Path $curlPath) {
            $result = & $curlPath --version 2>$null
            return $null -ne $result
        }
        return $false
    }
    catch {
        return $false
    }
}

function Test-Git {
    try {
        $result = git --version 2>$null
        return $result -match 'git version'
    }
    catch {
        return $false
    }
}

function Test-Chocolatey {
    try {
        $result = choco --version 2>$null
        return $null -ne $result
    }
    catch {
        return $false
    }
}

function Test-FFmpegGyanDev {
    try {
        $ffmpegPath = "C:\ffmpeg\bin\ffmpeg.exe"
        if (Test-Path $ffmpegPath) {
            $result = & $ffmpegPath -version 2>$null
            return $result -match 'ffmpeg version'
        }
        return $false
    }
    catch {
        return $false
    }
}

function Test-FFmpegChoco {
    try {
        $cmd = Get-Command ffmpeg -ErrorAction SilentlyContinue
        if ($cmd -and $cmd.Source -like "*chocolatey*") {
            return $true
        }
        return $false
    }
    catch {
        return $false
    }
}

# ==============================================================================
# Funções de instalação
# ==============================================================================

function Install-Chocolatey {
    Write-Host "Instalando Chocolatey..." -ForegroundColor Yellow
    
    $chocoScript = "Set-ExecutionPolicy Bypass -Scope Process -Force; " +
                   "[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072; " +
                   "iex ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))"
    
    try {
        Invoke-Expression $chocoScript
        Write-Host "Chocolatey instalado com sucesso!" -ForegroundColor Green
        return $true
    }
    catch {
        Write-Host "Falha ao instalar Chocolatey: $_" -ForegroundColor Red
        return $false
    }
}

function Install-Aria2c {
    Write-Host "Instalando aria2c via Chocolatey..." -ForegroundColor Yellow
    
    if (-not (Test-Chocolatey)) {
        if (-not (Install-Chocolatey)) {
            return $false
        }
    }
    
    try {
        choco install aria2 -y
        Write-Host "aria2c instalado com sucesso!" -ForegroundColor Green
        return $true
    }
    catch {
        Write-Host "Falha ao instalar aria2c: $_" -ForegroundColor Red
        return $false
    }
}

function Install-FFmpeg {
    Write-Host "Instalando FFmpeg via Chocolatey..." -ForegroundColor Yellow

    if (-not (Test-Chocolatey)) {
        if (-not (Install-Chocolatey)) {
            return $false
        }
    }

    try {
        choco install ffmpeg -y
        Write-Host "FFmpeg instalado com sucesso!" -ForegroundColor Green
        return $true
    }
    catch {
        Write-Host "Falha ao instalar FFmpeg: $_" -ForegroundColor Red
        return $false
    }
}

function Install-FFmpegGyanDev {
    Write-Host "Instalando FFmpeg via Gyan.dev..." -ForegroundColor Yellow

    # Verificar se FFmpeg já está instalado
    if (Test-FFmpeg) {
        Write-Host "[ERRO] FFmpeg já está disponível no PATH (instalado via Chocolatey ou outro método)." -ForegroundColor Red
        Write-Host "A instalação via Gyan.dev é mutuamente exclusiva." -ForegroundColor Yellow
        return $false
    }

    # Verificar se FFmpeg via Gyan.dev já está instalado
    if (Test-FFmpegGyanDev) {
        Write-Host "[OK] FFmpeg via Gyan.dev já está instalado em C:\ffmpeg\bin" -ForegroundColor Green
        return $true
    }

    # Verificar se 7z está disponível para descompactação
    $sevenZipPath = "C:\Program Files\7-Zip\7z.exe"
    if (-not (Test-Path $sevenZipPath)) {
        Write-Host "[ERRO] 7-Zip não encontrado em $sevenZipPath" -ForegroundColor Red
        Write-Host "A instalação via Gyan.dev requer o 7-Zip para descompactar o arquivo 7z." -ForegroundColor Yellow
        Write-Host "Instale o 7-Zip manualmente de: https://www.7-zip.org/" -ForegroundColor Cyan
        return $false
    }

    # URL do pacote FFmpeg do Gyan.dev (Latest Release full)
    $ffmpegUrl = "https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-full.7z"
    $tempDir = Join-Path $env:TEMP "ffmpeg-gyan-dev"
    $downloadedFile = Join-Path $tempDir "ffmpeg-release-full.7z"
    $extractPath = "C:\ffmpeg"

    try {
        # Criar diretório temporário
        if (-not (Test-Path $tempDir)) {
            New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
        }

        Write-Host "Baixando FFmpeg do Gyan.dev..." -ForegroundColor Cyan
        Write-Host "URL: $ffmpegUrl" -ForegroundColor Gray
        Write-Host "Arquivo será salvo em: $downloadedFile" -ForegroundColor Gray

        # Download usando Invoke-WebRequest
        Invoke-WebRequest -Uri $ffmpegUrl -OutFile $downloadedFile -UseBasicParsing

        Write-Host "Download concluído!" -ForegroundColor Green

        # Criar diretório de instalação
        if (-not (Test-Path $extractPath)) {
            Write-Host "Criando diretório: $extractPath" -ForegroundColor Cyan
            New-Item -ItemType Directory -Path $extractPath -Force | Out-Null
        }

        # Descompactar usando 7-Zip
        Write-Host "Descompactando FFmpeg..." -ForegroundColor Cyan
        $extractedPath = Join-Path $extractPath "ffmpeg-release"
        & $sevenZipPath x $downloadedFile "-o$extractPath" "-y" | Out-Null

        # Mover os arquivos para o local correto
        $ffmpegBinDir = Join-Path $extractedPath "bin"
        $ffmpegLibDir = Join-Path $extractedPath "lib"

        if (Test-Path $ffmpegBinDir) {
            # Mover binários para C:\ffmpeg\bin
            Write-Host "Movendo binários para: C:\ffmpeg\bin" -ForegroundColor Cyan
            Move-Item -Path "$ffmpegBinDir\*" -Destination $extractPath -Force

            # Remover diretório temporário
            Remove-Item -Path $ffmpegBinDir -Force -Recurse

            # Verificar se ffprobe também foi movido
            $ffprobePath = Join-Path $extractPath "ffprobe.exe"
            if (Test-Path $ffprobePath) {
                Write-Host "ffprobe encontrado e movido." -ForegroundColor Green
            }
        }

        # Remover diretório de extração temporária
        Remove-Item -Path $extractedPath -Force -Recurse
        Remove-Item -Path $downloadedFile -Force

        # Adicionar C:\ffmpeg\bin ao PATH do usuário
        Write-Host "Adicionando C:\ffmpeg\bin ao PATH do usuário..." -ForegroundColor Cyan
        $currentPath = [Environment]::GetEnvironmentVariable("Path", "User")
        $ffmpegPathToAdd = "C:\ffmpeg\bin"

        if ($currentPath -notlike "*$ffmpegPathToAdd*") {
            [Environment]::SetEnvironmentVariable("Path", "$currentPath;$ffmpegPathToAdd", "User")
            Write-Host "PATH atualizado com sucesso!" -ForegroundColor Green
        }
        else {
            Write-Host "C:\ffmpeg\bin já está no PATH do usuário." -ForegroundColor Yellow
        }

        # Verificação final
        Write-Host "Verificando instalação..." -ForegroundColor Cyan
        if (Test-FFmpegGyanDev) {
            Write-Host "FFmpeg instalado com sucesso!" -ForegroundColor Green
            Write-Host "Localização: C:\ffmpeg\bin" -ForegroundColor Cyan
            Write-Host "ffmpeg.exe e ffprobe.exe estão disponíveis no PATH." -ForegroundColor Cyan
            return $true
        }
        else {
            Write-Host "Falha ao verificar instalação." -ForegroundColor Red
            return $false
        }

    }
    catch {
        Write-Host "Falha ao instalar FFmpeg via Gyan.dev: $_" -ForegroundColor Red
        Write-Host "Tente instalar manualmente:" -ForegroundColor Yellow
        Write-Host "  1. Baixe ffmpeg-release-full.7z de: $ffmpegUrl" -ForegroundColor Gray
        Write-Host "  2. Instale o 7-Zip de: https://www.7-zip.org/" -ForegroundColor Gray
        Write-Host "  3. Descompacte o arquivo em: C:\ffmpeg" -ForegroundColor Gray
        Write-Host "  4. Adicione C:\ffmpeg\bin ao PATH do sistema" -ForegroundColor Gray
        return $false
    }
    finally {
        # Limpar diretório temporário se existir
        if (Test-Path $tempDir) {
            Remove-Item -Path $tempDir -Force -Recurse -ErrorAction SilentlyContinue
        }
    }
}

function Install-Git {
    Write-Host "Instalando Git via Chocolatey..." -ForegroundColor Yellow
    
    if (-not (Test-Chocolatey)) {
        if (-not (Install-Chocolatey)) {
            return $false
        }
    }
    
    try {
        choco install git -y --install-args "'/quiet'"
        Write-Host "Git instalado com sucesso!" -ForegroundColor Green
        return $true
    }
    catch {
        Write-Host "Falha ao instalar Git: $_" -ForegroundColor Red
        Write-Host "Para instalar manualmente, siga: https://git-scm.com/install/windows" -ForegroundColor Yellow
        return $false
    }
}

# ==============================================================================
# Main
# ==============================================================================

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  Verificação de Dependências AnimesDL" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

$results = @{
    'Chocolatey'       = $false
    'aria2c'           = $false
    'FFmpeg'           = $false
    'FFmpeg-Choco'     = $false
    'FFmpeg-GyanDev'   = $false
    'curl.exe'         = $false
    'Git'              = $false
}

# Verificar existentes
Write-Host "Verificando dependências..." -ForegroundColor Yellow
Write-Host ""

# Chocolatey
if (Test-Chocolatey) {
    $results['Chocolatey'] = $true
    Write-Host "[OK] Chocolatey está instalado" -ForegroundColor Green
} else {
    Write-Host "[FALTO] Chocolatey não encontrado" -ForegroundColor Red
    if ($AutoInstall) {
        $results['Chocolatey'] = Install-Chocolatey
    }
}

# aria2c
if (Test-Aria2c) {
    $results['aria2c'] = $true
    Write-Host "[OK] aria2c está instalado" -ForegroundColor Green
} else {
    Write-Host "[FALTO] aria2c não encontrado" -ForegroundColor Red
    if ($AutoInstall -and $results['Chocolatey']) {
        $results['aria2c'] = Install-Aria2c
    }
}

# FFmpeg
if ($FFmpegGyanDev) {
    # Instalação via Gyan.dev (opcional, mutuamente exclusiva com Chocolatey)
    if (Test-FFmpegGyanDev) {
        $results['FFmpeg-GyanDev'] = $true
        $results['FFmpeg'] = $true
        Write-Host "[OK] FFmpeg via Gyan.dev já está instalado em C:\ffmpeg\bin" -ForegroundColor Green
    }
    elseif (Test-FFmpeg) {
        # FFmpeg está no PATH, mas não via Gyan.dev
        if (Test-FFmpegChoco) {
            # É do Chocolatey → exclusão mútua, bloquear instalação via Gyan.dev
            Write-Host "[ERRO] FFmpeg via Chocolatey já está instalado." -ForegroundColor Red
            Write-Host "A instalação via Gyan.dev é mutuamente exclusiva com o FFmpeg via Chocolatey." -ForegroundColor Yellow
        }
        else {
            # Instalação manual/outro método → considerar dependência resolvida
            $results['FFmpeg'] = $true
            Write-Host "[OK] FFmpeg está instalado (instalação manual/outro método)" -ForegroundColor Green
        }
    }
    else {
        if ($AutoInstall) {
            # Instala via Gyan.dev, ignorando a instalação via Chocolatey
            if (-not (Install-FFmpegGyanDev)) {
                Write-Host "[FALTO] FFmpeg via Gyan.dev não foi instalado" -ForegroundColor Red
            }
        }
    }
}
else {
    # Instalação via Chocolatey (padrão)
    if (Test-FFmpegGyanDev) {
        Write-Host "[OK] FFmpeg via Gyan.dev está instalado em C:\ffmpeg\bin" -ForegroundColor Green
        $results['FFmpeg-GyanDev'] = $true
        $results['FFmpeg'] = $true
    }
    elseif (Test-FFmpeg) {
        $results['FFmpeg-Choco'] = $true
        $results['FFmpeg'] = $true
        Write-Host "[OK] FFmpeg está instalado" -ForegroundColor Green
    }
    else {
        Write-Host "[FALTO] FFmpeg não encontrado" -ForegroundColor Red
        if ($AutoInstall -and $results['Chocolatey']) {
            # Verificar exclusão mútua: se FFmpeg já existe via Gyan.dev, não instalar via Chocolatey
            if (-not (Test-FFmpegGyanDev)) {
                $results['FFmpeg-Choco'] = Install-FFmpeg
                if ($results['FFmpeg-Choco']) {
                    $results['FFmpeg'] = $true
                }
            }
            else {
                Write-Host "[AVISO] FFmpeg via Gyan.dev já está instalado; pulando instalação via Chocolatey (mutuamente exclusivas)." -ForegroundColor Yellow
                $results['FFmpeg-GyanDev'] = $true
                $results['FFmpeg'] = $true
            }
        }
    }
}

# curl.exe
if (Test-Curl) {
    $results['curl.exe'] = $true
    Write-Host "[OK] curl.exe está disponível" -ForegroundColor Green
} else {
    Write-Host "[FALTO] curl.exe não encontrado" -ForegroundColor Red
    Write-Host "       (normalmente incluso no Windows)" -ForegroundColor Yellow
}

# Git
if ($InstallGit) {
    if (Test-Git) {
        $results['Git'] = $true
        Write-Host "[OK] Git está instalado" -ForegroundColor Green
    } else {
        Write-Host "[FALTO] Git não encontrado" -ForegroundColor Red
        if ($AutoInstall) {
            $results['Git'] = Install-Git
        }
    }
}

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  Resumo" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan

# Definir lista de dependências baseada em parâmetros
# FFmpeg é verificado via chave genérica 'FFmpeg' (qualquer método)

if ($InstallGit) {
    $required = @('Chocolatey', 'aria2c', 'curl.exe', 'Git')
} else {
    $required = @('Chocolatey', 'aria2c', 'curl.exe')
}

$missing = $required | Where-Object { -not $results[$_] }

# Verificar FFmpeg separadamente (chave genérica)
if (-not $results['FFmpeg']) {
    $missing += 'FFmpeg'
}

if ($missing.Count -eq 0) {
    Write-Host "Todas as dependências estão instaladas!" -ForegroundColor Green
    Write-Host ""
    Write-Host "O script animesdl.ps1 está pronto para uso." -ForegroundColor Yellow
    if ($InstallGit) {
        Write-Host "Você pode clonar o repositório usando: git clone https://github.com/eldersouza/AnimesDL.git" -ForegroundColor Green
    }
} else {
    Write-Host "Dependências faltando: $($missing -join ', ')" -ForegroundColor Red
    Write-Host ""

    if ($AutoInstall) {
        Write-Host "Tente reinstalar as dependências:" -ForegroundColor Yellow
        Write-Host "  .\setup.ps1 -AutoInstall" -ForegroundColor Gray
        if ($InstallGit) {
            Write-Host "  .\setup.ps1 -AutoInstall -InstallGit" -ForegroundColor Gray
        }
        if ($FFmpegGyanDev) {
            Write-Host "  .\setup.ps1 -AutoInstall -FFmpegGyanDev" -ForegroundColor Gray
        }
    } else {
        Write-Host "Para instalar automaticamente, execute:" -ForegroundColor Yellow
        Write-Host "  .\setup.ps1 -AutoInstall" -ForegroundColor Gray
        if ($FFmpegGyanDev) {
            Write-Host "  .\setup.ps1 -AutoInstall -FFmpegGyanDev" -ForegroundColor Gray
        }
        Write-Host ""
        Write-Host "Ou instale manualmente:" -ForegroundColor Yellow
        Write-Host "  choco install aria2 -y" -ForegroundColor Gray
        if ($FFmpegGyanDev) {
            Write-Host "  (FFmpeg será instalado via Gyan.dev, não via Chocolatey)" -ForegroundColor Gray
        } else {
            Write-Host "  choco install ffmpeg -y" -ForegroundColor Gray
        }
        if ($InstallGit) {
            Write-Host "  choco install git -y" -ForegroundColor Gray
        }
    }
}

# Retornar código de saída
if ($missing.Count -eq 0) {
    exit 0
} else {
    exit 1
}