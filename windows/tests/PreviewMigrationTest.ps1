param(
    [Parameter(Mandatory)][string]$Setup,
    [Parameter(Mandatory)][string]$Version,
    [Parameter(Mandatory)][string]$PreviousSetup,
    [Parameter(Mandatory)][string]$PreviousVersion,
    [Parameter(Mandatory)][string]$PreviousSha256,
    [switch]$RestorePreviousInstall
)

$ErrorActionPreference = 'Stop'
$Setup = (Resolve-Path $Setup).Path
$PreviousSetup = (Resolve-Path $PreviousSetup).Path
$uninstallKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\SekaiSoundbar'
$installDirectory = Join-Path $env:LOCALAPPDATA 'Programs\SekaiSoundbar'
$packageName = 'Aferon08.SekaiSoundbar.Desktop'

function Invoke-Checked([string]$Program, [string]$Arguments) {
    $process = Start-Process $Program -ArgumentList $Arguments -WorkingDirectory (Split-Path $Program) -Wait -PassThru
    if ($process.ExitCode -ne 0) {
        throw "$Program $Arguments exited with code $($process.ExitCode)."
    }
}

function Get-VerifiedInstallDirectory([string]$ExpectedVersion) {
    $registration = Get-ItemProperty $uninstallKey
    $runtime = Join-Path $registration.InstallLocation $registration.RuntimeFolder
    if ((Get-Content (Join-Path $runtime 'VERSION.txt')).Trim() -ne $ExpectedVersion -or
        (Get-AppxPackage -Name $packageName).Version -ne "$ExpectedVersion.0") {
        throw "Expected version $ExpectedVersion and its notification package."
    }
    Invoke-Checked (Join-Path $runtime 'SekaiSoundbar.exe') '--check-notification-identity'
    return $registration.InstallLocation
}

if ((Test-Path $installDirectory) -or (Test-Path $uninstallKey) -or (Get-AppxPackage -Name $packageName)) {
    throw 'The preview migration test requires a clean test account.'
}
if ((Get-FileHash -LiteralPath $PreviousSetup -Algorithm SHA256).Hash -ne $PreviousSha256) {
    throw "The archived $PreviousVersion installer checksum is incorrect."
}

if ($RestorePreviousInstall) {
    # Restore the original app and signed notification package for the 1.4.0 installer with the silent trust bug.
    Invoke-Checked $PreviousSetup '/SekaiTrustTestPublisher'
    $previousPublisher = (Get-AuthenticodeSignature -FilePath $PreviousSetup).SignerCertificate
    if (!$previousPublisher -or !(Test-Path -LiteralPath ('Cert:\LocalMachine\TrustedPeople\' + $previousPublisher.Thumbprint))) {
        throw 'The old publisher is absent from Local Machine Trusted People.'
    }
    $unpacked = Join-Path $env:RUNNER_TEMP 'sekai-previous-preview'
    $sevenZip = Join-Path $env:ProgramFiles '7-Zip\7z.exe'
    & $sevenZip x $PreviousSetup 'staging\*' '$PLUGINSDIR\notification-identity.msix' "-o$unpacked" -y -bso0 -bsp0
    if ($LASTEXITCODE -ne 0) { throw "Unable to extract the archived $PreviousVersion app." }
    New-Item -ItemType Directory -Path $installDirectory | Out-Null
    $runtime = Join-Path $installDirectory 'app'
    Move-Item -LiteralPath (Join-Path $unpacked 'staging') -Destination $runtime
    $previousIdentity = Join-Path $unpacked '$PLUGINSDIR\notification-identity.msix'
    Add-AppxPackage -Path $previousIdentity -ExternalLocation $runtime
    New-Item -Path $uninstallKey | Out-Null
    Set-ItemProperty -Path $uninstallKey -Name InstallLocation -Value $installDirectory
    Set-ItemProperty -Path $uninstallKey -Name RuntimeFolder -Value 'app'
    Set-ItemProperty -Path $uninstallKey -Name DisplayVersion -Value $PreviousVersion
} else {
    Invoke-Checked $PreviousSetup '/S'
}
Get-VerifiedInstallDirectory $PreviousVersion | Out-Null

Invoke-Checked $Setup '/S'
$location = Get-VerifiedInstallDirectory $Version
Invoke-Checked (Join-Path $location 'Uninstall.exe') '/S'
