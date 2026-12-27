[CmdletBinding()]
param([switch] $Test)
$ErrorActionPreference = 'Stop'
$fx = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
$csc = Join-Path $fx 'csc.exe'
if (!(Test-Path -LiteralPath $csc)) { throw 'Install .NET Framework 4.8 on 64-bit Windows.' }
$out = Join-Path $PSScriptRoot 'build'
New-Item -ItemType Directory -Path $out -Force | Out-Null

function Invoke-Compiler([string[]]$options) {
    & $csc /nologo /codepage:65001 /platform:x64 /optimize+ @options
    if ($LASTEXITCODE -ne 0) { throw 'Compilation failed.' }
}

Push-Location -LiteralPath (Join-Path $PSScriptRoot 'src')
try {
    $app = Join-Path $out '橘白.exe'
    Invoke-Compiler @(
        '/target:winexe', "/out:$app", '/resource:Main.xaml,Main.xaml',
        '/win32icon:Switch.ico', '/resource:Switch.ico,Switch.ico',
        '/r:System.Management.dll', '/r:System.Web.Extensions.dll', '/r:System.Security.dll',
        '/r:System.IO.Compression.dll', '/r:System.IO.Compression.FileSystem.dll',
        '/r:System.Xaml.dll', "/r:$fx\WPF\WindowsBase.dll",
        "/r:$fx\WPF\PresentationFramework.dll", "/r:$fx\WPF\PresentationCore.dll",
        'Engine.cs', 'Incremental.cs', 'Desktop.cs', 'Program.cs', 'Dashboard.cs'
    )
    Write-Host "Built $app"
} finally {
    Pop-Location
}

if ($Test) {
    Push-Location -LiteralPath $out
    try {
        Invoke-Compiler @('/out:Fake.exe', '..\tests\Fake.cs')
        foreach ($name in @('Test','IncrementalTest','FlowTest','Integration')) {
            Invoke-Compiler @("/out:$name.exe", '/r:橘白.exe', '/r:System.IO.Compression.dll',
                '/r:System.IO.Compression.FileSystem.dll', "..\tests\$name.cs")
            & ".\$name.exe"
            if ($LASTEXITCODE -ne 0) { throw "$name failed." }
        }
    } finally {
        Pop-Location
    }
}
