param(
    [Parameter(Mandatory)][string] $BuildDirectory,
    [Parameter(Mandatory)][string] $StageDirectory,
    [Parameter(Mandatory)][string] $OutputDirectory,
    [Parameter(Mandatory)][string] $QtArchives,
    [Parameter(Mandatory)][string] $MakeNsis,
    [Parameter(Mandatory)][ValidatePattern('^[a-f0-9]{64}$')][string] $PublisherPublicKeySha256
)

$ErrorActionPreference = 'Stop'
if (!$env:SEKAI_PREVIEW_SIGNING_V2_PFX -or !$env:SEKAI_PREVIEW_SIGNING_V2_PASSWORD) {
    throw 'The preview signing secrets must be configured before this build.'
}

function Invoke-Checked([string] $Program, [string[]] $Arguments) {
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$([IO.Path]::GetFileName($Program)) exited with code $LASTEXITCODE."
    }
}

$sdkRoot = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\bin'
$sdkDirectory = Get-ChildItem -LiteralPath $sdkRoot -Directory |
    Where-Object { $_.Name -match '^10\.0\.\d+\.\d+$' } |
    Sort-Object { [version]$_.Name } -Descending |
    Where-Object {
        (Test-Path -LiteralPath (Join-Path $_.FullName 'x64\makeappx.exe')) -and
        (Test-Path -LiteralPath (Join-Path $_.FullName 'x64\signtool.exe'))
    } | Select-Object -First 1
if (!$sdkDirectory) {
    throw 'The Windows SDK must provide both MakeAppx and SignTool.'
}
$makeAppx = Join-Path $sdkDirectory.FullName 'x64\makeappx.exe'
$signTool = Join-Path $sdkDirectory.FullName 'x64\signtool.exe'
$packageTemp = Join-Path $env:RUNNER_TEMP ('sekai-signed-package-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $packageTemp | Out-Null
$certificate = $null
$pfxPath = Join-Path $packageTemp 'publisher.pfx'
$cerPath = Join-Path $packageTemp 'publisher.cer'
$notificationPackage = Join-Path $packageTemp 'NotificationIdentity.msix'

try {
    [IO.File]::WriteAllBytes($pfxPath, [Convert]::FromBase64String($env:SEKAI_PREVIEW_SIGNING_V2_PFX))
    $password = ConvertTo-SecureString $env:SEKAI_PREVIEW_SIGNING_V2_PASSWORD -AsPlainText -Force
    Remove-Item Env:SEKAI_PREVIEW_SIGNING_V2_PFX, Env:SEKAI_PREVIEW_SIGNING_V2_PASSWORD
    try {
        $importOptions = @{
            FilePath = $pfxPath
            Password = $password
            CertStoreLocation = 'Cert:\CurrentUser\My'
        }
        $certificate = @(Import-PfxCertificate @importOptions)
    } finally {
        Remove-Item -LiteralPath $pfxPath -Force
        $password.Dispose()
    }

    if ($certificate.Count -ne 1 -or !$certificate[0].HasPrivateKey -or
        $certificate[0].Subject -ne 'CN=Sekai Soundbar Test') {
        throw 'Expected the new Sekai Soundbar Test publisher certificate and its private key.'
    }

    $rsa = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPublicKey($certificate[0])
    try {
        $spki = $rsa.ExportSubjectPublicKeyInfo()
        $fingerprint = [Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData($spki)).ToLowerInvariant()
    } finally {
        $rsa.Dispose()
    }
    if ($fingerprint -ne $PublisherPublicKeySha256) {
        throw 'The signing key does not match the public key pinned in the update verifier.'
    }
    Export-Certificate -Cert $certificate[0] -FilePath $cerPath | Out-Null

    $identityDirectory = Join-Path $BuildDirectory 'windows\notification-identity'
    Invoke-Checked $makeAppx @('pack', '/nv', '/d', $identityDirectory, '/p', $notificationPackage)
    $signArguments = @('sign', '/fd', 'SHA256', '/sha1', $certificate[0].Thumbprint, '/s', 'My')
    Invoke-Checked $signTool ($signArguments + $notificationPackage)
    Invoke-Checked 'python' @('windows/package.py', '--stage', $StageDirectory, '--out', $OutputDirectory,
        '--makensis', $MakeNsis, '--qt-archives', $QtArchives, '--notification-package', $notificationPackage,
        '--test-certificate', $cerPath)

    $installer = Join-Path $OutputDirectory 'SekaiSoundbar-Windows11-x64-Setup.exe'
    Invoke-Checked $signTool ($signArguments + $installer)
    $testList = & ctest --test-dir $BuildDirectory -C Release -R '^soundbar[.]updates$' --show-only=json-v1
    if ($LASTEXITCODE -ne 0) { throw 'CTest could not locate the update test.' }
    $updateTest = (($testList -join "`n") | ConvertFrom-Json).tests[0].command[0]
    if (!$updateTest -or !(Test-Path -LiteralPath $updateTest -PathType Leaf)) {
        throw 'The executable registered for the CTest update test was not built.'
    }
    Invoke-Checked $updateTest @($installer)
    Get-FileHash -LiteralPath $installer -Algorithm SHA256
} finally {
    foreach ($item in $certificate) {
        Remove-Item -LiteralPath ("Cert:\CurrentUser\My\" + $item.Thumbprint) -DeleteKey -ErrorAction Continue
    }
    Remove-Item -LiteralPath $packageTemp -Recurse -Force
}
