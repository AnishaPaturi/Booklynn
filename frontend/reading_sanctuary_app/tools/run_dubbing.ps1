$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$portable = Join-Path $project '.dart_tool/dubbing-espeak/portable/eSpeak NG/espeak-ng.exe'
$worker = Join-Path $PSScriptRoot 'dubbing_server.py'

if (Test-Path -LiteralPath $portable) {
    & python $worker --espeak $portable @args
} else {
    & python $worker @args
}
exit $LASTEXITCODE

