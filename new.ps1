$edgePath = "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
$userDataDirRoot = "$env:LOCALAPPDATA\Microsoft\Edge\User Data"
$profileBaseName = "CustomEdgeProfile"
$extensionZipFileId = "18c7L4GksXtUVlK5zMHtM1WI3SUcByJO1" #  
$extensionExtractDir = "$env:TEMP\edge_extension_unpacked"
$maxRunCount = 1
$counterFile = "$env:TEMP\edge_ext_counter.txt"
function Get-NewProfileDir {
    $i = 0
    do {
        $profileDir = Join-Path $userDataDirRoot "$profileBaseName$i"
        $i++
    } while (Test-Path $profileDir)
    New-Item -ItemType Directory -Path $profileDir | Out-Null
    return $profileDir
}

function Download-GDriveFile([string]$fileId, [string]$destination) {
    $baseUrl = "https://drive.google.com/uc?export=download&id=$fileId"
    $session = New-Object Microsoft.PowerShell.Commands.WebRequestSession
    $response = Invoke-WebRequest -Uri $baseUrl -WebSession $session -UseBasicParsing
    if ($response.Content -match 'confirm=([0-9A-Za-z-_]+)') {
        $confirmToken = $matches[1]
        $downloadUrl = "https://drive.google.com/uc?export=download&confirm=$confirmToken&id=$fileId"
        Invoke-WebRequest -Uri $downloadUrl -OutFile $destination -WebSession $session -UseBasicParsing
    } else {
        Invoke-WebRequest -Uri $baseUrl -OutFile $destination -WebSession $session -UseBasicParsing
    }
}

function Download-And-ExtractExtension {
    if (Test-Path $extensionExtractDir) {
        Remove-Item -Recurse -Force $extensionExtractDir
    }
    New-Item -ItemType Directory -Path $extensionExtractDir | Out-Null

    $zipFilePath = Join-Path $env:TEMP "edge_extension.zip"
    if (Test-Path $zipFilePath) { Remove-Item $zipFilePath -Force }

    #Write-Host "Downloading..."
    Download-GDriveFile -fileId $extensionZipFileId -destination $zipFilePath

    #Write-Host "Extracting..."
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::ExtractToDirectory($zipFilePath, $extensionExtractDir)

    Remove-Item $zipFilePath -Force
    return $extensionExtractDir
}
if (Test-Path $counterFile) {
    $counter = [int](Get-Content $counterFile | Out-String).Trim()
} else {
    $counter = 0
}

if ($counter -ge $maxRunCount) {
    #Write-Host "Max run count reached ($maxRunCount). Cleaning up..."
    Get-ChildItem -Path $userDataDirRoot -Directory | Where-Object { $_.Name -like "$profileBaseName*" } | ForEach-Object {
        try { Remove-Item -Recurse -Force $_.FullName -ErrorAction Stop } catch {}
    }
    Clear-History
    $hs = (Get-PSReadlineOption).HistorySavePath
    $cont = Get-Content -Path $hs 
    $lines = $cont.Count - 10 
    $cont | Select-Object -First $lines | Set-Content -Path $hs 
    [Microsoft.PowerShell.PSConsoleReadLine]::ClearHistory()
    Remove-Item $counterFile, $extensionExtractDir -Recurse -Force -ErrorAction SilentlyContinue
    Write-Output "Cleaned after $maxRunCount runs."
    exit
}

$counter++
Set-Content -Path $counterFile -Value $counter
$profileDir = Get-NewProfileDir
$extFolder = Download-And-ExtractExtension
$manifestPath = Get-ChildItem -Path $extFolder -Recurse -Filter "manifest.json" -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $manifestPath) {
    Write-Host "No manifest.json found inside folder."
    exit 1
}
$trueExtensionRoot = Split-Path $manifestPath.FullName
Write-Host "Found manifest at: $manifestPath"
Write-Host "Using root: $trueExtensionRoot"
$extensionId = "knhobolgnljmhhcnaoahdmmmoodfaklh"  # Example placeholder
$extensionDest = Join-Path $profileDir "Extensions\$extensionId\1.0.0_0"
if (Test-Path $extensionDest) { Remove-Item -Recurse -Force $extensionDest }
New-Item -ItemType Directory -Force -Path $extensionDest | Out-Null
Copy-Item -Path (Join-Path $trueExtensionRoot "*") -Destination $extensionDest -Recurse -Force
Write-Host "$extensionDest"
Start-Process -FilePath $edgePath -ArgumentList @(
    "--user-data-dir=`"$profileDir`"",
    "--load-extension=`"$trueExtensionRoot`"",
    "--enable-features=AllowlistedExtensionLoad,ExtensionsMenuAccessControl"
)
Write-Output "Microsoft Edge started with new profile: $profileDir"
Write-Output "Run count: $counter / $maxRunCount"
