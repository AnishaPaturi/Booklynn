$ErrorActionPreference = 'SilentlyContinue'

try {
    $rawInput = [Console]::In.ReadToEnd()
    $payload = $null
    if (-not [string]::IsNullOrWhiteSpace($rawInput)) {
        $payload = $rawInput | ConvertFrom-Json
    }

    $reason = if ($payload -and $payload.terminationReason) { $payload.terminationReason } else { '' }
    if ($reason -ne 'USER_CANCELED') {
        $loudPath = Join-Path $PSScriptRoot 'chimes-loud.wav'
        $soundPath = if (Test-Path $loudPath) { $loudPath } else { 'C:\Windows\Media\chimes.wav' }
        if (Test-Path $soundPath) {
            $player = New-Object System.Media.SoundPlayer $soundPath
            $player.PlaySync()
        } else {
            [System.Media.SystemSounds]::Asterisk.Play()
            Start-Sleep -Milliseconds 600
        }
    }
} catch {
    # Never block agent stop if audio playback fails.
}

Write-Output '{"decision":"stop"}'
