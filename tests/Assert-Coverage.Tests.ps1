# Copyright (c) 2026 James Maes (KofTwentyTwo)
# SPDX-License-Identifier: MIT
#Requires -Version 7.4

BeforeAll {
   $script:GateScript = Join-Path $PSScriptRoot '../tools/Assert-Coverage.ps1'
}

Describe 'Assert-Coverage.ps1' {
   It 'passes when all measured packages meet 100% coverage' {
      $dir = Join-Path $TestDrive 'pass'
      $null = New-Item -ItemType Directory -Force -Path $dir
      @'
<?xml version="1.0" encoding="utf-8"?>
<coverage line-rate="1.0">
  <packages>
    <package name="ClipboardPrintr.Core" line-rate="1.0">
      <classes />
    </package>
  </packages>
</coverage>
'@ | Set-Content -LiteralPath (Join-Path $dir 'coverage.cobertura.xml') -Encoding utf8NoBOM

      & pwsh -NoProfile -File $script:GateScript -ResultsDirectory $dir -Packages 'ClipboardPrintr.Core'
      $LASTEXITCODE | Should -Be 0
   }

   It 'fails when a measured package is below the threshold' {
      $dir = Join-Path $TestDrive 'fail'
      $null = New-Item -ItemType Directory -Force -Path $dir
      @'
<?xml version="1.0" encoding="utf-8"?>
<coverage line-rate="0.8">
  <packages>
    <package name="ClipboardPrintr.Core" line-rate="0.8">
      <classes>
        <class filename="Sample.cs">
          <lines>
            <line number="10" hits="0" />
          </lines>
        </class>
      </classes>
    </package>
  </packages>
</coverage>
'@ | Set-Content -LiteralPath (Join-Path $dir 'coverage.cobertura.xml') -Encoding utf8NoBOM

      & pwsh -NoProfile -File $script:GateScript -ResultsDirectory $dir -Packages 'ClipboardPrintr.Core' 2>$null
      $LASTEXITCODE | Should -Be 1
   }
}
