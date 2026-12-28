<#
.SYNOPSIS
    Script de verificação e instalação de dependências para o AnimesDL.
.DESCRIPTION
    Este script verifica se as dependências necessárias estão instaladas
    (aria2c, FFmpeg, curl.exe) e instala automaticamente através do
    Chocolatey se necessário.
.PARAMETER AutoInstall
    Instala automaticamente dependências ausentes via Chocolatey.
    Requer permissões de administrador.
.PARAMETER Force
    Força a instalação mesmo que tudo já esteja instalado.
.EXAMPLE
    # Verificar apenas
    .\setup.ps1

.EXAMPLE
    # Verificar e instalar automaticamente
    .\setup.ps1 -AutoInstall

.EXAMPLE

    # Verificar e forçar reinstalação
    .\setup.ps1 -AutoInstall -Force
#>

[CmdletBinding()]
param(
    [switch]$AutoInstall,
    [switch]$Force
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

function Test-Chocolatey {
    try {
        $result = choco --version 2>$null
        return $null -ne $result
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

# ==============================================================================
# Main
# ==============================================================================

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  Verificação de Dependências AnimesDL" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

$results = @{
    'Chocolatey'   = $false
    'aria2c'       = $false
    'FFmpeg'       = $false
    'curl.exe'     = $false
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
if (Test-FFmpeg) {
    $results['FFmpeg'] = $true
    Write-Host "[OK] FFmpeg está instalado" -ForegroundColor Green
} else {
    Write-Host "[FALTO] FFmpeg não encontrado" -ForegroundColor Red
    if ($AutoInstall -and $results['Chocolatey']) {
        $results['FFmpeg'] = Install-FFmpeg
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

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  Resumo" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan

$required = @('Chocolatey', 'aria2c', 'FFmpeg', 'curl.exe')
$missing = $required | Where-Object { -not $results[$_] }

if ($missing.Count -eq 0) {
    Write-Host "Todas as dependências estão instaladas!" -ForegroundColor Green
    Write-Host ""
    Write-Host "O script animesdl.ps1 está pronto para uso." -ForegroundColor Yellow
} else {
    Write-Host "Dependências faltando: $($missing -join ', ')" -ForegroundColor Red
    Write-Host ""
    
    if ($AutoInstall) {
        Write-Host "Tente reinstalar as dependências:" -ForegroundColor Yellow
        Write-Host "  .\setup.ps1 -AutoInstall" -ForegroundColor Gray
    } else {
        Write-Host "Para instalar automaticamente, execute:" -ForegroundColor Yellow
        Write-Host "  .\setup.ps1 -AutoInstall" -ForegroundColor Gray
        Write-Host ""
        Write-Host "Ou instale manualmente:" -ForegroundColor Yellow
        Write-Host "  choco install aria2 ffmpeg -y" -ForegroundColor Gray
    }
}

# Retornar código de saída
if ($missing.Count -eq 0) {
    exit 0
} else {
    exit 1
}