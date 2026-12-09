@echo off
setlocal EnableExtensions DisableDelayedExpansion
chcp 65001 >nul

set "TASKLIST_RELEASE_PROJECT=%~dp0TaskList.csproj"
set "PUBLISH_ROOT=%~dp0publish"
set "VERSION="
set "BUILD_STAMP="

if not exist "%TASKLIST_RELEASE_PROJECT%" (
    echo [错误] 未找到项目文件："%TASKLIST_RELEASE_PROJECT%"
    exit /b 1
)

where dotnet >nul 2>&1
if errorlevel 1 (
    echo [错误] 未找到 dotnet，请先安装 .NET 8 或更新版本的 SDK。
    exit /b 1
)

where powershell >nul 2>&1
if errorlevel 1 (
    echo [错误] 未找到 Windows PowerShell，无法读取版本号和生成 ZIP。
    exit /b 1
)

for /f "tokens=1,2 delims=|" %%V in ('powershell -NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop'; [xml]$project=Get-Content -LiteralPath $env:TASKLIST_RELEASE_PROJECT -Raw -Encoding UTF8; $node=$project.SelectSingleNode('/Project/PropertyGroup/Version'); if ($null -eq $node) { throw '项目未设置 Version。' }; $version=$node.InnerText.Trim(); if ($version -notmatch '^\d+\.\d+\.\d+(\.\d+)?$') { throw '项目版本号格式不正确。' }; $parts=$version.Split('.'); if ($parts.Length -eq 4 -and $parts[3] -eq '0') { $version=$parts[0..2] -join '.' }; $version + '|' + (Get-Date -Format 'yyyyMMdd-HHmmss-fffffff')"') do (
    set "VERSION=%%V"
    set "BUILD_STAMP=%%W"
)

if not defined VERSION (
    echo [错误] 读取项目版本号失败。
    exit /b 1
)
if not defined BUILD_STAMP (
    echo [错误] 生成构建时间戳失败。
    exit /b 1
)

set "BASE_NAME=TaskList-v%VERSION%-win-x64"
set "PACKAGE_NAME=%BASE_NAME%"
if exist "%PUBLISH_ROOT%\%BASE_NAME%" set "PACKAGE_NAME=%BASE_NAME%-%BUILD_STAMP%"
if exist "%PUBLISH_ROOT%\%BASE_NAME%.zip" set "PACKAGE_NAME=%BASE_NAME%-%BUILD_STAMP%"
set "TASKLIST_RELEASE_PACKAGE=%PUBLISH_ROOT%\%PACKAGE_NAME%"
set "TASKLIST_RELEASE_ZIP=%PUBLISH_ROOT%\%PACKAGE_NAME%.zip"

if exist "%TASKLIST_RELEASE_PACKAGE%" (
    echo [错误] 目标发布目录已存在，停止以避免覆盖："%TASKLIST_RELEASE_PACKAGE%"
    exit /b 1
)
if exist "%TASKLIST_RELEASE_ZIP%" (
    echo [错误] 目标 ZIP 已存在，停止以避免覆盖："%TASKLIST_RELEASE_ZIP%"
    exit /b 1
)

if not exist "%PUBLISH_ROOT%\" (
    mkdir "%PUBLISH_ROOT%"
    if errorlevel 1 (
        echo [错误] 创建 publish 目录失败。
        exit /b 1
    )
)
mkdir "%TASKLIST_RELEASE_PACKAGE%"
if errorlevel 1 (
    echo [错误] 创建发布目录失败。
    exit /b 1
)

echo [1/3] 正在构建 Windows x64 自包含 Release，版本 %VERSION%...
dotnet publish "%TASKLIST_RELEASE_PROJECT%" --configuration Release --runtime win-x64 --self-contained true --output "%TASKLIST_RELEASE_PACKAGE%\TaskList" --nologo -p:PublishSingleFile=false -p:PublishTrimmed=false -p:DebugType=none -p:DebugSymbols=false
if errorlevel 1 (
    echo [错误] Release 发布失败，未生成 ZIP。已有发布包未被修改。
    exit /b 1
)

for %%F in (TaskList.exe TaskList.dll TaskList.deps.json TaskList.runtimeconfig.json coreclr.dll hostfxr.dll hostpolicy.dll PresentationFramework.dll Microsoft.Data.Sqlite.dll e_sqlite3.dll) do (
    if not exist "%TASKLIST_RELEASE_PACKAGE%\TaskList\%%F" (
        echo [错误] 缺少发布依赖：%%F
        exit /b 1
    )
)

echo [2/3] 正在生成发布说明...
> "%TASKLIST_RELEASE_PACKAGE%\README.txt" (
    echo TaskList · 专注今天   v%VERSION%
    echo Windows 64 位 · 自包含 Release 发布版
    echo ================================================
    echo.
    echo 【怎么运行】
    echo 解压后进入 TaskList 文件夹，双击 TaskList.exe 即可。
    echo 本版本自带 .NET 运行时，无需另外安装运行库。
    echo 请保留 TaskList 文件夹内的全部文件。
    echo.
    echo 【窗口与托盘】
    echo 最小化保留在任务栏；关闭窗口会隐藏到系统托盘。
    echo 单击托盘图标可恢复主界面，真正退出请使用托盘右键菜单。
    echo.
    echo 【本地数据】
    echo 数据目录：%%LOCALAPPDATA%%\TaskList\
    echo 备份前请先退出程序，再复制数据库及 Sounds 文件夹。
    echo 发布包不包含你的任务数据库。
)
if errorlevel 1 (
    echo [错误] 写入发布说明失败，未生成 ZIP。
    exit /b 1
)

echo [3/3] 正在生成 ZIP...
powershell -NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop'; $source=$env:TASKLIST_RELEASE_PACKAGE; $destination=$env:TASKLIST_RELEASE_ZIP; if (Test-Path -LiteralPath $destination) { throw '目标 ZIP 已存在，停止以避免覆盖。' }; Compress-Archive -LiteralPath (Join-Path $source 'README.txt'), (Join-Path $source 'TaskList') -DestinationPath $destination -CompressionLevel Optimal; $zip=Get-Item -LiteralPath $destination; if ($zip.Length -eq 0) { throw 'ZIP 文件为空。' }"
if errorlevel 1 (
    echo [错误] ZIP 打包失败。发布目录已保留，可检查错误后重新运行。
    exit /b 1
)

echo.
echo Release 发布完成。
echo 发布目录："%TASKLIST_RELEASE_PACKAGE%"
echo 压缩包：  "%TASKLIST_RELEASE_ZIP%"
echo 解压后运行 TaskList\TaskList.exe，无需另外安装 .NET 运行时。
exit /b 0
