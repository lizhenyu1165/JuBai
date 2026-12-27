$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Push-Location -LiteralPath $root
try {
    & .\windows\build.ps1 -Test
    $compiler = Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Inno Setup 6\ISCC.exe'
    if (!(Test-Path -LiteralPath $compiler)) { $compiler = (Get-Command iscc.exe).Source }
    $app = Get-Item -LiteralPath 'windows\build\橘白.exe'
    if ($app.VersionInfo.FileVersion -ne '2.4.0.0') { throw 'Unexpected file version.' }
    New-Item -ItemType Directory -Force -Path dist | Out-Null
    & $compiler /Qp 'packaging\windows.iss'
    if ($LASTEXITCODE) { throw 'Inno Setup compilation failed.' }

    $zip = 'dist\JuBai-2.4.0-Windows-x64-Portable.zip'
    Compress-Archive -LiteralPath $app.FullName,'LICENSE' -DestinationPath $zip -Force
    $test = Join-Path ([IO.Path]::GetTempPath()) ('jubai-check-' + [guid]::NewGuid())
    Expand-Archive -LiteralPath $zip -DestinationPath $test
    $expected = (Get-FileHash -LiteralPath $app.FullName).Hash
    if ((Get-FileHash -LiteralPath "$test\橘白.exe").Hash -ne $expected) { throw 'Portable hash mismatch.' }

    # Install and uninstall only on an isolated GitHub-hosted runner.
    if ($env:GITHUB_ACTIONS -eq 'true' -and $env:RUNNER_ENVIRONMENT -eq 'github-hosted') {
        $setup = Get-Item 'dist\JuBai-2.4.0-Windows-x64-Setup.exe'
        $target = Join-Path $test 'Install'
        $argsList = @('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/SP-', ('/DIR="' + $target + '"'))
        $proc = Start-Process -FilePath $setup.FullName -ArgumentList $argsList -WindowStyle Hidden -PassThru -Wait
        if ($proc.ExitCode -ne 0) { throw "Install failed $($proc.ExitCode)" }
        if ((Get-FileHash -LiteralPath "$target\橘白.exe").Hash -ne $expected) { throw 'Installed hash mismatch.' }
        $proc = Start-Process -FilePath "$target\unins000.exe" -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART' -WindowStyle Hidden -PassThru -Wait
        if ($proc.ExitCode -ne 0 -or (Test-Path -LiteralPath "$target\橘白.exe")) { throw 'Uninstall check failed.' }
        Write-Host 'PASS install, payload hash and uninstall'
    }
} finally {
    Pop-Location
}
