# Copyright (c) 2026 James Maes (KofTwentyTwo)
# SPDX-License-Identifier: MIT
#Requires -Version 7.4

BeforeAll {
   $script:ManifestScript = Join-Path $PSScriptRoot '../tools/New-DistributionManifests.ps1'
}

Describe 'New-DistributionManifests.ps1' {
   It 'emits Scoop and Chocolatey manifests for a valid Portable ZIP' {
      $stage = Join-Path $TestDrive 'portable-stage'
      $null  = New-Item -ItemType Directory -Force -Path (Join-Path $stage 'current')
      'stub' | Set-Content -LiteralPath (Join-Path $stage 'ClipboardPrintr.exe') -Encoding ascii
      foreach($item in @('ClipboardPrintr.exe', 'App.xbf', 'MainWindow.xbf', 'ClipboardPrintr.pri'))
      {
         'data' | Set-Content -LiteralPath (Join-Path $stage "current/$item") -Encoding ascii
      }

      $zipPath = Join-Path $TestDrive 'clipboardprintr-stable-Portable.zip'
      [IO.Compression.ZipFile]::CreateFromDirectory($stage, $zipPath)
      $outDir = Join-Path $TestDrive 'out-portable'

      & $script:ManifestScript -Version '1.1.0' -ArtifactKind Portable -ArtifactPath $zipPath -OutputDirectory $outDir
      Test-Path -LiteralPath (Join-Path $outDir 'bucket/clipboardprintr.json') | Should -BeTrue
      Test-Path -LiteralPath (Join-Path $outDir 'chocolatey/clipboardprintr/clipboardprintr.nuspec') | Should -BeTrue
      Test-Path -LiteralPath (Join-Path $outDir 'chocolatey/clipboardprintr/tools/chocolateyinstall.ps1') | Should -BeTrue
   }

   It 'emits Scoop and Chocolatey manifests for a valid CLI ZIP' {
      $stage = Join-Path $TestDrive 'cli-stage'
      $null  = New-Item -ItemType Directory -Force -Path $stage
      'cli' | Set-Content -LiteralPath (Join-Path $stage 'clipboardprintr.exe') -Encoding ascii

      $zipPath = Join-Path $TestDrive 'clipboardprintr-cli-win-x64-1.1.0.zip'
      [IO.Compression.ZipFile]::CreateFromDirectory($stage, $zipPath)
      $outDir = Join-Path $TestDrive 'out-cli'

      & $script:ManifestScript -Version '1.1.0' -ArtifactKind Cli -ArtifactPath $zipPath -OutputDirectory $outDir
      $json = Get-Content -LiteralPath (Join-Path $outDir 'bucket/clipboardprintr-cli.json') -Raw | ConvertFrom-Json
      $json.bin | Should -Be 'clipboardprintr.exe'
   }

   It 'emits a Homebrew Cask formula for a valid macOS DMG' {
      $dmgPath = Join-Path $TestDrive 'ClipboardPrintr-1.1.0-macos-universal.dmg'
      'dmg-bytes' | Set-Content -LiteralPath $dmgPath -Encoding ascii
      $outDir = Join-Path $TestDrive 'out-mac'

      & $script:ManifestScript -Version '1.1.0' -ArtifactKind MacDmg -ArtifactPath $dmgPath -OutputDirectory $outDir
      $caskPath = Join-Path $outDir 'homebrew/clipboardprintr.rb'
      Test-Path -LiteralPath $caskPath | Should -BeTrue
      (Get-Content -LiteralPath $caskPath -Raw) | Should -Match 'cask "clipboardprintr"'
   }
}
