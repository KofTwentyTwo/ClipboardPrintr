# Copyright (c) 2026 James Maes (KofTwentyTwo)
# SPDX-License-Identifier: MIT
#Requires -Version 7.4

<#
.SYNOPSIS
Writes a CycloneDX 1.6 SBOM inventory from the resolved .NET runtime graph and final artifact SHA-256 hash.
#>
[CmdletBinding()]
param(
   [Parameter(Mandatory)] [string]$Artifact,
   [Parameter(Mandatory)] [string]$Dependencies,
   [Parameter(Mandatory)] [string]$Version,
   [string]$OutputPath,
   [switch]$IncludeVelopack
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$graph = Get-Content -LiteralPath $Dependencies -Raw | ConvertFrom-Json -AsHashtable
if($graph.libraries.Count -eq 0)
{
   throw 'Missing runtime dependency graph.'
}

$components = @(
   foreach($key in ($graph.libraries.Keys | Sort-Object -CaseSensitive))
   {
      $name, $resolved = $key -split '/', 2
      if(-not $resolved)
      {
         throw "Missing dependency version in $key."
      }

      $component = [ordered]@{
         type    = 'library'
         name    = $name
         version = $resolved
      }
      if($graph.libraries[$key].type -eq 'package')
      {
         $component.purl = "pkg:nuget/$name@$resolved"
      }

      $component
   }
   if($IncludeVelopack)
   {
      [ordered]@{
         type    = 'application'
         name    = 'Velopack installer and updater'
         version = '1.2.161'
      }
   }
)

$inventory = [ordered]@{
   bomFormat   = 'CycloneDX'
   specVersion = '1.6'
   version     = 1
   metadata    = [ordered]@{
      component = [ordered]@{
         type    = 'application'
         name    = Split-Path -Leaf $Artifact
         version = $Version
         hashes  = @(@{
            alg     = 'SHA-256'
            content = (Get-FileHash -LiteralPath $Artifact -Algorithm SHA256).Hash.ToLowerInvariant()
         })
      }
   }
   components  = $components
}

$destination = if([string]::IsNullOrWhiteSpace($OutputPath))
{
   "$Artifact.cdx.json"
}
else
{
   $OutputPath
}

$json = ($inventory | ConvertTo-Json -Depth 10) -replace "`r`n", "`n"
[IO.File]::WriteAllText($destination, $json + "`n", [Text.UTF8Encoding]::new($false))
