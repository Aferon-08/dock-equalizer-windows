param([Parameter(Mandatory)][string]$Setup, [Parameter(Mandatory)][string]$PreviousSetup)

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

if ((Test-Path $installDirectory) -or (Test-Path $uninstallKey) -or (Get-AppxPackage -Name $packageName)) {
    throw 'The preview migration test requires a clean test account.'
}
if ((Get-FileHash -LiteralPath $PreviousSetup -Algorithm SHA256).Hash -ne '58081b224a4e7ee68f4102f33c2f8e859bfca7fb7da1d2bba7570463aaa13d1f') {
    throw 'The archived 1.4.0 preview installer checksum is incorrect.'
}

# The old installer can reject its own certificate in silent mode. Restore the
# installed state from the checksummed release and register its original signed MSIX.
Invoke-Checked $PreviousSetup '/SekaiTrustTestPublisher'
$previousPublisher = (Get-AuthenticodeSignature -FilePath $PreviousSetup).SignerCertificate
if (!$previousPublisher -or !(Test-Path -LiteralPath ('Cert:\LocalMachine\TrustedPeople\' + $previousPublisher.Thumbprint))) {
    throw 'The old publisher is absent from Local Machine Trusted People.'
}
$unpacked = Join-Path $env:RUNNER_TEMP 'sekai-previous-preview'
$sevenZip = Join-Path $env:ProgramFiles '7-Zip\7z.exe'
& $sevenZip x $PreviousSetup 'staging\*' '$PLUGINSDIR\notification-identity.msix' "-o$unpacked" -y -bso0 -bsp0
if ($LASTEXITCODE -ne 0) { throw 'Unable to extract the archived 1.4.0 preview.' }
New-Item -ItemType Directory -Path $installDirectory | Out-Null
$runtime = Join-Path $installDirectory 'app'
Move-Item -LiteralPath (Join-Path $unpacked 'staging') -Destination $runtime
$previousIdentity = Join-Path $unpacked '$PLUGINSDIR\notification-identity.msix'
Add-AppxPackage -Path $previousIdentity -ExternalLocation $runtime
New-Item -Path $uninstallKey | Out-Null
Set-ItemProperty -Path $uninstallKey -Name InstallLocation -Value $installDirectory
Set-ItemProperty -Path $uninstallKey -Name RuntimeFolder -Value 'app'
Set-ItemProperty -Path $uninstallKey -Name DisplayVersion -Value '1.4.0'
Invoke-Checked (Join-Path $runtime 'SekaiSoundbar.exe') '--check-notification-identity'

Invoke-Checked $Setup '/S'
$registration = Get-ItemProperty $uninstallKey
$runtime = Join-Path $registration.InstallLocation $registration.RuntimeFolder
if ((Get-Content (Join-Path $runtime 'VERSION.txt')).Trim() -ne '1.4.1' -or
    (Get-AppxPackage -Name $packageName).Version -ne '1.4.1.0') {
    throw 'Upgrade from 1.4.0 did not install the new preview and its notification package.'
}
Invoke-Checked (Join-Path $runtime 'SekaiSoundbar.exe') '--check-notification-identity'
Invoke-Checked (Join-Path $registration.InstallLocation 'Uninstall.exe') '/S'
