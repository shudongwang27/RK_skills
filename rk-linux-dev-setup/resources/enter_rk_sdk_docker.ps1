$ErrorActionPreference = "Stop"

$SdkRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$SrcDir = Join-Path $SdkRoot "src"
New-Item -ItemType Directory -Force -Path $SrcDir | Out-Null

# 检查 Docker 是否已启动
docker info *> $null
if ($LASTEXITCODE -ne 0) {
    Write-Host "[错误] Docker Desktop 尚未启动，请先在 Windows 中打开 Docker Desktop。" -ForegroundColor Red
    exit 1
}

$ImageName = "rk-bsp-ubuntu2204:latest"
$ImageExists = docker images -q $ImageName
if (-not $ImageExists) {
    Write-Host "[1/2] 正在构建瑞芯微 Linux SDK 编译镜像 (Ubuntu 22.04)..." -ForegroundColor Cyan
    docker build -t $ImageName -f (Join-Path $SdkRoot "Dockerfile.rk_ubuntu2204") $SdkRoot
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[错误] 镜像构建失败，请检查上方输出。" -ForegroundColor Red
        exit 1
    }
}

Write-Host "[2/2] 启动容器并挂载 $SrcDir -> /work ..." -ForegroundColor Green
docker run -it --rm -v "${SrcDir}:/work" -w /work $ImageName
