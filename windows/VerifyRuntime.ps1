$ErrorActionPreference = 'Stop'

try {
    $manifest = [IO.File]::ReadAllLines($env:SEKAI_RUNTIME_MANIFEST)
    if ($manifest.Count -eq 0) { exit 1 }
    # Use .NET so verification works with the installer's inherited PowerShell module path.
    $sha256 = [Security.Cryptography.SHA256]::Create()
    try {
        foreach ($line in $manifest) {
            if ($line -notmatch '\A([a-fA-F0-9]{64})  (.+)\z') { exit 1 }
            $expected = $Matches[1]
            $path = [IO.Path]::Combine($env:SEKAI_RUNTIME_DIR, $Matches[2])
            $file = [IO.File]::OpenRead($path)
            try {
                $actual = [BitConverter]::ToString($sha256.ComputeHash($file)).Replace('-', '')
            } finally {
                $file.Dispose()
            }
            if ($actual -ne $expected) { exit 1 }
        }
    } finally {
        $sha256.Dispose()
    }
    exit 0
} catch {
    exit 1
}
