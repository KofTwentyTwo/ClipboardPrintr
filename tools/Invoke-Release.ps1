# Copyright (c) 2026 James Maes (KofTwentyTwo)
# SPDX-License-Identifier: MIT
#Requires -Version 7.4

<#
.SYNOPSIS
Runs one trust-isolated phase of the KofTwentyTwo Windows protected-tag release pipeline.
.DESCRIPTION
Implements the unified Unda22 + PerfectCup.Windows 4-phase release contract on kof-windows-amd64
with strictly two channels (dev for prereleases, stable for production):
  Build   - Validates SemVer tag + main ancestry, runs locked Release build + 100% coverage + fuzz
            tests + PSScriptAnalyzer/Pester, publishes unpackaged WinUI app + single-file CLI, and
            exports a content-addressed application archive to the runner exchange directory.
  Verify  - Re-verifies the exact application archive digest and compiled XAML/PRI integrity in a
            fresh workspace without any signing credentials.
  Prepare - Validates Azure Artifact Signing wiring and downloads checksum-verified Cosign 3.1.6,
            Microsoft.ArtifactSigning.Client 1.0.151, and Velopack 1.2.161 before secrets enter.
  Sign    - Signs owned binaries with Azure Artifact Signing (EnvironmentCredential only), packs
            Setup.exe, per-user MSI, Portable.zip, Velopack update feed, and CLI ZIP, verifies all
            Authenticode signatures, emits CycloneDX 1.6 SBOMs, seals in-toto SLSA + SBOM Cosign
            bundles with an ephemeral signing key, and exports the distribution archive + key hash.
  Publish - Verifies the distribution archive digest, Cosign attestations, and Authenticode
            signatures in a fresh credential-free workspace, creates a draft Gitea release with
            SHA256SUMS, publishes it, checks anonymous download reachability, and on stable tags
            opens a Scoop bucket PR updating bucket/clipboardprintr.json and bucket/clipboardprintr-cli.json.
#>
[CmdletBinding()]
param(
   [Parameter(Mandatory)]
   [ValidateSet('Build', 'Verify', 'Prepare', 'Sign', 'Publish')]
   [string]$Phase
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

<#
.SYNOPSIS
Resolves the two-channel release identity (dev or stable only) from a strict SemVer 2.0 tag.
#>
function Get-ReleaseIdentity
{
   [CmdletBinding()]
   [OutputType([pscustomobject])]
   param([Parameter(Mandatory)] [string]$Tag)

   $semver = '^v(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-(?:0|[1-9]\d*|\d*[A-Za-z-][0-9A-Za-z-]*)(?:\.(?:0|[1-9]\d*|\d*[A-Za-z-][0-9A-Za-z-]*))*)?$'
   if($Tag -cnotmatch $semver)
   {
      throw "Tag '$Tag' is not a valid SemVer 2.0 tag (vMAJOR.MINOR.PATCH[-prerelease])."
   }

   $version    = $Tag.Substring(1)
   $prerelease = $version.Contains('-')
   $channel    = if($prerelease) { 'dev' } else { 'stable' }
   $channels   = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'ReleaseChannels.json') -Raw | ConvertFrom-Json -AsHashtable
   if(-not $channels.ContainsKey($channel))
   {
      throw "Channel '$channel' is not configured in tools/ReleaseChannels.json."
   }

   $entry = $channels[$channel]
   return [pscustomobject]@{
      Tag        = $Tag
      Version    = $version
      Prerelease = $prerelease
      Channel    = $channel
      Id         = $entry.appId
      Title      = $entry.displayName
   }
}



<#
.SYNOPSIS
Returns the runner-local exchange directory for transferring content-addressed archives between phases.
#>
function Get-ExchangeDirectory
{
   [CmdletBinding()]
   [OutputType([string])]
   param(
      [Parameter(Mandatory)] [string]$RunId,
      [Parameter(Mandatory)] [string]$Attempt,
      [switch]$Create
   )

   $localData = [Environment]::GetFolderPath('LocalApplicationData')
   $base      = if([string]::IsNullOrWhiteSpace($localData)) { [IO.Path]::GetTempPath() } else { $localData }
   $path      = [IO.Path]::Combine($base, 'KofTwentyTwo', 'ClipboardPrintr-transfers', "$RunId-$Attempt")
   if($Create)
   {
      $null = New-Item -ItemType Directory -Force -Path $path
   }

   if(-not (Test-Path -LiteralPath $path -PathType Container))
   {
      throw "Release exchange directory missing: $path"
   }

   return $path
}



<#
.SYNOPSIS
Verifies a SHA-256 file digest against an expected hexadecimal string.
#>
function Assert-FileDigest
{
   [CmdletBinding()]
   param(
      [Parameter(Mandatory)] [string]$Path,
      [Parameter(Mandatory)] [string]$ExpectedDigest
   )

   if([string]::IsNullOrWhiteSpace($ExpectedDigest))
   {
      throw "Missing expected SHA-256 digest for $Path."
   }

   $actual = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
   if($actual -cne $ExpectedDigest.ToLowerInvariant())
   {
      throw "Digest mismatch for $Path. Expected $ExpectedDigest, got $actual."
   }
}



<#
.SYNOPSIS
Verifies that a file carries a valid RFC 3161-timestamped Authenticode signature for the expected publisher.
#>
function Test-ExpectedSignature
{
   [CmdletBinding()]
   [OutputType([bool])]
   param(
      [Parameter(Mandatory)] [string]$FilePath,
      [Parameter(Mandatory)] [string]$SignToolPath,
      [Parameter(Mandatory)] [string]$ExpectedSubject
   )

   & $SignToolPath verify /pa /all /v $FilePath | Out-Null
   $signature = Get-AuthenticodeSignature -LiteralPath $FilePath
   return $signature.Status -eq 'Valid' `
      -and $null -ne $signature.TimeStamperCertificate `
      -and $signature.SignerCertificate.Subject -eq $ExpectedSubject
}



<#
.SYNOPSIS
Signs one owned executable or library with Azure Artifact Signing and immediately verifies it.
#>
function Invoke-SignOwnedFile
{
   [CmdletBinding()]
   param(
      [Parameter(Mandatory)] [string]$FilePath,
      [Parameter(Mandatory)] [string]$SignToolPath,
      [Parameter(Mandatory)] [string]$DlibPath,
      [Parameter(Mandatory)] [string]$MetadataPath
   )

   $current = Get-AuthenticodeSignature -LiteralPath $FilePath
   if($current.Status -eq 'Valid')
   {
      return
   }

   if($current.Status -ne 'NotSigned')
   {
      throw "Refusing to replace an invalid signature on $FilePath."
   }

   & $SignToolPath sign /fd SHA256 /tr http://timestamp.acs.microsoft.com /td SHA256 /dlib $DlibPath /dmdf $MetadataPath $FilePath
   & $SignToolPath verify /pa /all /v $FilePath | Out-Null
}



<#
.SYNOPSIS
Verifies that a Microsoft-supplied signing tool carries a valid Microsoft Corporation Authenticode signature.
#>
function Assert-MicrosoftBinary
{
   [CmdletBinding()]
   param([Parameter(Mandatory)] [string]$FilePath)

   $signature = Get-AuthenticodeSignature -LiteralPath $FilePath
   if($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notlike '*Microsoft Corporation*')
   {
      throw "Downloaded signing tool '$FilePath' failed Microsoft Authenticode signature verification (status: $($signature.Status))."
   }
}



<#
.SYNOPSIS
Locates the newest x64 Windows SDK signtool.exe installed on the runner.
#>
function Get-SignToolPath
{
   [CmdletBinding()]
   [OutputType([string])]
   param()

   $signtool = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin" -Recurse -Filter signtool.exe |
      Where-Object FullName -Match '\\x64\\' |
      Sort-Object FullName -Descending |
      Select-Object -First 1
   if(-not $signtool)
   {
      throw 'x64 SignTool was not found under Windows Kits.'
   }

   return $signtool.FullName
}



<#
.SYNOPSIS
Generates THIRD-PARTY-NOTICES.txt from the resolved runtime dependency graph.
#>
function Write-ThirdPartyNotice
{
   [CmdletBinding()]
   param(
      [Parameter(Mandatory)] [string]$DependenciesPath,
      [Parameter(Mandatory)] [string]$DestinationPath
   )

   $graph = Get-Content -LiteralPath $DependenciesPath -Raw | ConvertFrom-Json -AsHashtable
   $lines = [Collections.Generic.List[string]]::new()
   $lines.Add('ClipboardPrintr Third-Party Software Notices')
   $lines.Add('============================================')
   $lines.Add('')
   $lines.Add('ClipboardPrintr is licensed under the MIT License.')
   $lines.Add('The following runtime packages are bundled in the self-contained Windows distribution:')
   $lines.Add('')
   foreach($key in ($graph.libraries.Keys | Sort-Object -CaseSensitive))
   {
      if($graph.libraries[$key].type -eq 'package')
      {
         $lines.Add("- $key")
      }
   }

   $lines.Add('- Velopack installer and updater (1.2.161)')
   [IO.File]::WriteAllText($DestinationPath, ($lines -join "`n") + "`n", [Text.UTF8Encoding]::new($false))
}



<#
.SYNOPSIS
Opens a Gitea pull request updating bucket/clipboardprintr.json and bucket/clipboardprintr-cli.json for stable releases.
#>
function Publish-ScoopBucketPullRequest
{
   [CmdletBinding()]
   param(
      [Parameter(Mandatory)] [string]$Version,
      [Parameter(Mandatory)] [string]$Tag,
      [Parameter(Mandatory)] [string]$ApiBase,
      [Parameter(Mandatory)] [hashtable]$Headers,
      [Parameter(Mandatory)] [string]$Token
   )

   $branch = "packaging/v$Version"
   git fetch --quiet origin refs/heads/main:refs/remotes/origin/main
   git checkout -B $branch origin/main
   $bucketDir = Join-Path $PWD 'bucket'
   $null      = New-Item -ItemType Directory -Force -Path $bucketDir
   Copy-Item -LiteralPath 'artifacts/distribution/bucket/clipboardprintr.json' -Destination (Join-Path $bucketDir 'clipboardprintr.json') -Force
   Copy-Item -LiteralPath 'artifacts/distribution/bucket/clipboardprintr-cli.json' -Destination (Join-Path $bucketDir 'clipboardprintr-cli.json') -Force

   git config user.name 'KofTwentyTwo Release Bot'
   git config user.email 'release-bot@kof22.com'
   git add bucket/clipboardprintr.json bucket/clipboardprintr-cli.json
   $changes = @(git status --porcelain bucket/clipboardprintr.json bucket/clipboardprintr-cli.json)
   if($changes.Count -eq 0)
   {
      Write-Output "Scoop manifests already match v$Version."
      return
   }

   git commit -s -m "build(packaging): update Scoop manifests for v$Version"
   $remoteUri       = [Uri]::new("$env:GITHUB_SERVER_URL/$env:GITHUB_REPOSITORY.git")
   $authHeader      = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("x-access-token:$Token"))
   $env:CP_REL_AUTH = "Authorization: Basic $authHeader"
   try
   {
      git --config-env=http.extraHeader=CP_REL_AUTH push $remoteUri.AbsoluteUri "HEAD:refs/heads/$branch"
   }
   finally
   {
      Remove-Item Env:CP_REL_AUTH
   }

   $prBody = @{
      title = "build(packaging): update Scoop manifests for v$Version"
      head  = $branch
      base  = 'main'
      body  = "Automated Scoop bucket update for signed Gitea release ``$Tag``. Updates ``bucket/clipboardprintr.json`` and ``bucket/clipboardprintr-cli.json`` from verified ``SHA256SUMS``."
   } | ConvertTo-Json
   try
   {
      $pr = Invoke-RestMethod -Method Post -Headers $Headers -ContentType 'application/json' -Body $prBody "$ApiBase/pulls"
      Write-Output "Opened Scoop bucket PR: $($pr.html_url)"
   }
   catch
   {
      Write-Output "Scoop bucket branch '$branch' pushed (PR may already exist): $($_.Exception.Message)"
   }
}

# Capture and immediately scrub credentials from the ambient process environment.
$signingSecret = $env:AZURE_CLIENT_SECRET
$releaseToken  = if($env:RELEASE_TOKEN) { $env:RELEASE_TOKEN } else { $env:UNDA_TOKEN }
Remove-Item Env:AZURE_CLIENT_SECRET, Env:RELEASE_TOKEN, Env:UNDA_TOKEN -ErrorAction SilentlyContinue

if([string]::IsNullOrWhiteSpace($releaseToken) -or -not $env:GITHUB_OUTPUT -or $env:GITHUB_REF -cnotmatch '\Arefs/tags/(v[^/]+)\z')
{
   throw 'A protected Gitea tag run with a repository token and GITHUB_OUTPUT is required.'
}

$tag      = $Matches[1]
$product  = Get-ReleaseIdentity -Tag $tag
$runId    = [long]$env:GITHUB_RUN_ID
$attempt  = if($env:RELEASE_WORKFLOW_ATTEMPT) { $env:RELEASE_WORKFLOW_ATTEMPT } elseif($env:UNDA22_WORKFLOW_ATTEMPT) { $env:UNDA22_WORKFLOW_ATTEMPT } else { '1' }
$revision = $env:GITHUB_SHA
$pin      = 'fc13d4396fc2205e93321f568c53a81ba375cca1'
$builder  = if($env:RELEASE_BUILDER_ID)
{
   $env:RELEASE_BUILDER_ID
}
else
{
   "https://git.kof22.com/KofTwentyTwo/ci-workflows/src/commit/$pin/.gitea/workflows/release-windows.yaml"
}

Import-Module (Join-Path $PSScriptRoot 'ReleaseAttestation.psm1')

$exchange           = Get-ExchangeDirectory -RunId "$runId" -Attempt $attempt -Create:($Phase -eq 'Build')
$sharedApplication  = Join-Path $exchange 'application.zip'
$sharedDistribution = Join-Path $exchange 'distribution.zip'
$work               = (New-Item -ItemType Directory -Path (Join-Path $PSScriptRoot '../out/release') -Force).FullName
$requiredResources  = @('App.xbf', 'MainWindow.xbf', 'ClipboardPrintr.pri')
$ownedBinaries      = @(
   'app/ClipboardPrintr.exe',
   'app/ClipboardPrintr.dll',
   'app/ClipboardPrintr.Core.dll',
   'app/KofTwentyTwo.AppKit.dll',
   'app/KofTwentyTwo.AppKit.Updates.dll',
   'app/KofTwentyTwo.AppKit.WinUI.dll',
   'cli/clipboardprintr.exe'
)

Write-Output "$Phase $tag ($($product.Channel) / $($product.Id)) at $revision in run $runId attempt $attempt."

switch($Phase)
{
   'Build'
   {
      # Releases are cut from main only.
      git fetch --quiet origin refs/heads/main:refs/remotes/origin/main
      if((git rev-parse --is-shallow-repository) -eq 'true')
      {
         git fetch --quiet --unshallow origin
      }

      git merge-base --is-ancestor $revision origin/main
      Write-Output "OK: $tag is contained in main."

      # Full CI gates in Release and Debug configurations before packaging (K22-CI-31).
      dotnet restore ClipboardPrintr.slnx -p:Platform=x64 --locked-mode
      dotnet build ClipboardPrintr.slnx -c Release -p:Platform=x64 "-p:Version=$($product.Version)" -warnaserror --no-restore
      dotnet build ClipboardPrintr.slnx -c Debug -p:Platform=x64 -warnaserror --no-restore
      # Build the WinUI project directly so dotnet format loads generated XAML code.
      dotnet build src/ClipboardPrintr/ClipboardPrintr.csproj -c Debug -p:Platform=x64 -warnaserror --no-restore
      $env:Platform = 'x64'
      dotnet format ClipboardPrintr.slnx --verify-no-changes --severity warn --no-restore
      Remove-Item Env:Platform

      if(Test-Path TestResults)
      {
         Remove-Item TestResults -Recurse -Force
      }

      dotnet test tests/ClipboardPrintr.Core.Tests -c Debug --no-build --settings coverage.runsettings --collect:'XPlat Code Coverage' --results-directory TestResults
      dotnet test tests/ClipboardPrintr.Cli.Tests -c Debug --no-build --settings coverage.runsettings --collect:'XPlat Code Coverage' --results-directory TestResults
      & (Join-Path $PSScriptRoot 'Assert-Coverage.ps1') -ResultsDirectory TestResults -Packages 'ClipboardPrintr.Core,clipboardprintr'
      dotnet test tests/ClipboardPrintr.Core.Tests -c Release --no-build
      dotnet test tests/ClipboardPrintr.Cli.Tests -c Release --no-build
      dotnet test tests/ClipboardPrintr.Core.Tests -c Release --no-build --filter Category=Fuzz
      & (Join-Path $PSScriptRoot 'Test-SourceQuality.ps1')

      $stageDir = Join-Path $work 'stage'
      if(Test-Path $stageDir)
      {
         Remove-Item $stageDir -Recurse -Force
      }

      dotnet publish src/ClipboardPrintr/ClipboardPrintr.csproj -c Release -p:Platform=x64 -r win-x64 --self-contained "-p:Version=$($product.Version)" -p:RestoreLockedMode=true -p:WindowsPackageType=None -p:WindowsAppSDKSelfContained=true -p:PublishTrimmed=false -o (Join-Path $stageDir 'app')
      dotnet publish src/ClipboardPrintr.Cli/ClipboardPrintr.Cli.csproj -c Release -r win-x64 --self-contained "-p:Version=$($product.Version)" -p:RestoreLockedMode=true -o (Join-Path $stageDir 'cli')

      $cliDeps = Get-ChildItem -LiteralPath 'src/ClipboardPrintr.Cli/bin/Release' -Recurse -Filter 'clipboardprintr.deps.json' |
         Where-Object { $_.Directory.Name -eq 'win-x64' } |
         Select-Object -First 1
      if(-not $cliDeps)
      {
         throw 'Could not locate clipboardprintr.deps.json for CLI SBOM generation.'
      }

      Copy-Item -LiteralPath $cliDeps.FullName -Destination (Join-Path $stageDir 'cli/clipboardprintr.deps.json') -Force

      foreach($resource in $requiredResources)
      {
         if(-not (Test-Path -LiteralPath (Join-Path $stageDir "app/$resource") -PathType Leaf))
         {
            throw "Published desktop app is missing $resource."
         }
      }

      if(Test-Path $sharedApplication)
      {
         Remove-Item $sharedApplication -Force
      }

      [IO.Compression.ZipFile]::CreateFromDirectory($stageDir, $sharedApplication)
      $digest = (Get-FileHash -LiteralPath $sharedApplication -Algorithm SHA256).Hash.ToLowerInvariant()
      Write-Output "Staged application SHA-256 $digest."
      Add-Content -LiteralPath $env:GITHUB_OUTPUT -Value "application=$digest"
   }

   'Verify'
   {
      $expected = if($env:RELEASE_APPLICATION) { $env:RELEASE_APPLICATION } else { $env:UNDA_APPLICATION }
      Assert-FileDigest -Path $sharedApplication -ExpectedDigest $expected
      $verifyDir = Join-Path $work 'verify'
      if(Test-Path $verifyDir)
      {
         Remove-Item $verifyDir -Recurse -Force
      }

      [IO.Compression.ZipFile]::ExtractToDirectory($sharedApplication, $verifyDir)
      foreach($resource in $requiredResources)
      {
         if(-not (Test-Path -LiteralPath (Join-Path $verifyDir "app/$resource") -PathType Leaf))
         {
            throw "Verified application archive is missing app/$resource."
         }
      }

      foreach($binary in $ownedBinaries)
      {
         if(-not (Test-Path -LiteralPath (Join-Path $verifyDir $binary) -PathType Leaf))
         {
            throw "Verified application archive is missing $binary."
         }
      }

      $cliExe = Join-Path $verifyDir 'cli/clipboardprintr.exe'
      $smoke  = & $cliExe --version
      if($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($smoke))
      {
         throw 'CLI smoke check failed on staged binary.'
      }

      Add-Content -LiteralPath $env:GITHUB_OUTPUT -Value "verified=$expected"
   }

   'Prepare'
   {
      $expected = if($env:RELEASE_VERIFIED) { $env:RELEASE_VERIFIED } else { $env:UNDA_VERIFIED }
      Assert-FileDigest -Path $sharedApplication -ExpectedDigest $expected

      $null       = Get-ReleaseCosign
      $signTools  = Join-Path $work 'signing-tools'
      $null       = New-Item -ItemType Directory -Force -Path $signTools
      $package    = 'microsoft.artifactsigning.client'
      $pkgZip     = Join-Path $signTools 'artifact-signing.nupkg'
      Invoke-WebRequest -Uri "https://api.nuget.org/v3-flatcontainer/$package/1.0.151/$package.1.0.151.nupkg" -OutFile $pkgZip -ProgressAction SilentlyContinue
      Assert-FileDigest -Path $pkgZip -ExpectedDigest '35375a4bc4e1102da729fc3d8d9925f774c3baae6b8b7ff6398d948ca9ab0d8a'

      $clientDir = Join-Path $signTools 'client'
      if(Test-Path $clientDir)
      {
         Remove-Item $clientDir -Recurse -Force
      }

      [IO.Compression.ZipFile]::ExtractToDirectory($pkgZip, $clientDir)
      $dlib = Get-ChildItem $clientDir -Recurse -Filter Azure.CodeSigning.Dlib.dll | Where-Object FullName -Match '\\x64\\' | Select-Object -First 1
      if(-not $dlib)
      {
         throw 'x64 Azure.CodeSigning.Dlib.dll was not found inside Microsoft.ArtifactSigning.Client.'
      }

      Assert-MicrosoftBinary -FilePath $dlib.FullName

      $vpkDir = Join-Path $PSScriptRoot '../out/tools/vpk'
      if(-not (Test-Path -LiteralPath (Join-Path $vpkDir 'vpk.exe')))
      {
         dotnet tool install vpk --tool-path $vpkDir --version 1.2.161 --configfile nuget.config
      }

      Write-Output 'Prepared pinned Cosign 3.1.6, Artifact Signing client 1.0.151, and Velopack 1.2.161.'
   }

   'Sign'
   {
      $expected = if($env:RELEASE_VERIFIED) { $env:RELEASE_VERIFIED } else { $env:UNDA_VERIFIED }
      Assert-FileDigest -Path $sharedApplication -ExpectedDigest $expected

      $env:AZURE_CLIENT_SECRET = $signingSecret
      & (Join-Path $PSScriptRoot 'Assert-ReleaseSigning.ps1') -RequireClientSecret

      $signStage = Join-Path $work 'sign-stage'
      $distDir   = Join-Path $work 'dist'
      $vpkOut    = Join-Path $work 'velopack'
      foreach($dir in @($signStage, $distDir, $vpkOut))
      {
         if(Test-Path $dir)
         {
            Remove-Item $dir -Recurse -Force
         }

         $null = New-Item -ItemType Directory -Force -Path $dir
      }

      [IO.Compression.ZipFile]::ExtractToDirectory($sharedApplication, $signStage)

      $signtool = Get-SignToolPath
      $dlib     = Get-ChildItem (Join-Path $work 'signing-tools/client') -Recurse -Filter Azure.CodeSigning.Dlib.dll |
         Where-Object FullName -Match '\\x64\\' |
         Select-Object -First 1
      if(-not $dlib)
      {
         throw 'Prepared Artifact Signing dlib not found.'
      }

      $metadata = Join-Path $work 'metadata.json'
      @{
         Endpoint               = $env:ARTIFACT_SIGNING_ENDPOINT
         CodeSigningAccountName = $env:ARTIFACT_SIGNING_ACCOUNT
         CertificateProfileName = $env:ARTIFACT_SIGNING_PROFILE
         ExcludeCredentials     = @(
            'WorkloadIdentityCredential',
            'ManagedIdentityCredential',
            'SharedTokenCacheCredential',
            'VisualStudioCredential',
            'VisualStudioCodeCredential',
            'AzurePowerShellCredential',
            'AzureCliCredential',
            'AzureDeveloperCliCredential',
            'InteractiveBrowserCredential'
         )
      } | ConvertTo-Json | Set-Content -LiteralPath $metadata -Encoding utf8NoBOM

      try
      {
         foreach($relative in $ownedBinaries)
         {
            Invoke-SignOwnedFile -FilePath (Join-Path $signStage $relative) -SignToolPath $signtool -DlibPath $dlib.FullName -MetadataPath $metadata
         }

         $signOne      = Join-Path $work 'sign-one.ps1'
         $signTemplate = @'
param([Parameter(Mandatory)][string]$File)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$sig = Get-AuthenticodeSignature -LiteralPath $File
if($sig.Status -eq 'Valid') { exit 0 }
if($sig.Status -ne 'NotSigned') { throw "Refusing to replace an invalid signature on $File." }
& '@@TOOL@@' sign /fd SHA256 /tr http://timestamp.acs.microsoft.com /td SHA256 /dlib '@@DLIB@@' /dmdf '@@META@@' $File
if($LASTEXITCODE -ne 0) { throw "Signing failed on $File." }
'@
         $signTemplate.Replace('@@TOOL@@', $signtool).Replace('@@DLIB@@', $dlib.FullName).Replace('@@META@@', $metadata) |
            Set-Content -LiteralPath $signOne -Encoding utf8NoBOM

         $vpkExe            = Join-Path $PSScriptRoot '../out/tools/vpk/vpk.exe'
         $exclude           = '(?i)[\\/](?!(?:Squirrel\.exe|.*_ExecutionStub\.exe)$)[^\\/]+$'
         $msiVersion        = ($product.Version -split '-')[0]
         $licenseCopy       = Join-Path $work 'License.md'
         Copy-Item -LiteralPath (Join-Path $PSScriptRoot '../LICENSE') -Destination $licenseCopy -Force
         # Velopack 1.2.161 quotes {{file}} itself; adding quotes splits titles containing spaces.
         $vpkSignTemplate   = 'pwsh -NoProfile -NonInteractive -File "' + $signOne + '" {{file}}'
         $env:VELOPACK_TEMP = Join-Path $work 'vpk-temp'
         & $vpkExe pack `
            --runtime win-x64 `
            --packId $product.Id `
            --packTitle $product.Title `
            --packAuthors 'James Maes' `
            --packVersion $product.Version `
            --packDir (Join-Path $signStage 'app') `
            --mainExe ClipboardPrintr.exe `
            --channel $product.Channel `
            --icon src/ClipboardPrintr/Assets/Brand/app.ico `
            --outputDir $vpkOut `
            --delta None `
            --msi `
            --msiVersion $msiVersion `
            --instLocation PerUser `
            --instLicense $licenseCopy `
            --signTemplate $vpkSignTemplate `
            --signExclude $exclude
      }
      finally
      {
         Remove-Item Env:AZURE_CLIENT_SECRET -ErrorAction SilentlyContinue
         $signingSecret = $null
      }

      $prefix    = "$($product.Id)-$($product.Channel)"
      $fullNupkg = "$($product.Id)-$($product.Version)-$($product.Channel)-full.nupkg"
      $feedName  = "releases.$($product.Channel).json"
      $vpkFiles  = @("$prefix-Setup.exe", "$prefix-Portable.zip", $fullNupkg, $feedName, "$prefix.msi")
      foreach($vpkFile in $vpkFiles)
      {
         $src = Join-Path $vpkOut $vpkFile
         if(-not (Test-Path -LiteralPath $src -PathType Leaf))
         {
            throw "Expected Velopack output missing for channel $($product.Channel): $vpkFile"
         }

         Copy-Item -LiteralPath $src -Destination $distDir -Force
      }

      $cliZipName = "$($product.Id)-cli-win-x64-$($product.Version).zip"
      Compress-Archive -LiteralPath (Join-Path $signStage 'cli/clipboardprintr.exe') -DestinationPath (Join-Path $distDir $cliZipName) -Force

      # Generate CycloneDX 1.6 SBOMs per shipped artifact.
      foreach($artifact in @(Get-ChildItem -LiteralPath $distDir -File | Where-Object Extension -In '.exe', '.msi', '.zip', '.nupkg'))
      {
         $isCli    = $artifact.Name -eq $cliZipName
         $depsFile = if($isCli)
         {
            Join-Path $signStage 'cli/clipboardprintr.deps.json'
         }
         else
         {
            Join-Path $signStage 'app/ClipboardPrintr.deps.json'
         }

         & (Join-Path $PSScriptRoot 'New-ReleaseInventory.ps1') -Artifact $artifact.FullName -Dependencies $depsFile -Version $product.Version -IncludeVelopack:(!$isCli)
      }

      Write-ThirdPartyNotice -DependenciesPath (Join-Path $signStage 'app/ClipboardPrintr.deps.json') -DestinationPath (Join-Path $distDir 'THIRD-PARTY-NOTICES.txt')

      $buildMeta = [ordered]@{
         tag             = $tag
         version         = $product.Version
         channel         = $product.Channel
         appId           = $product.Id
         revision        = $revision
         workflowRun     = $runId
         workflowAttempt = $attempt
         builder         = $builder
      } | ConvertTo-Json -Depth 5
      [IO.File]::WriteAllText((Join-Path $distDir "$($product.Id)-$($product.Version).build.json"), ($buildMeta -replace "`r`n", "`n") + "`n", [Text.UTF8Encoding]::new($false))

      # Seal Cosign SLSA provenance + CycloneDX SBOM attestations with an ephemeral keypair.
      $cosign    = Get-ReleaseCosign
      $attestDir = Join-Path $distDir 'attestations'
      $null      = New-Item -ItemType Directory -Force -Path $attestDir
      $tempSeal  = [IO.Directory]::CreateTempSubdirectory('cp-seal-').FullName
      try
      {
         $env:COSIGN_PASSWORD = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
         $config    = Join-Path $tempSeal 'private.json'
         $trust     = Join-Path $tempSeal 'trust.json'
         $statement = Join-Path $tempSeal 'statement.json'
         $keyPrefix = Join-Path $tempSeal 'release'

         $PSNativeCommandUseErrorActionPreference = $false
         $null = & $cosign signing-config create --out $config 2>&1
         if($LASTEXITCODE -ne 0)
         {
            throw 'Cosign signing-config create failed.'
         }

         $null = & $cosign trusted-root create --out $trust 2>&1
         if($LASTEXITCODE -ne 0)
         {
            throw 'Cosign trusted-root create failed.'
         }

         $null = & $cosign generate-key-pair --output-key-prefix $keyPrefix 2>&1
         if($LASTEXITCODE -ne 0)
         {
            throw 'Cosign generate-key-pair failed.'
         }

         $primaryAssets = @(Get-ChildItem -LiteralPath $distDir -File | Sort-Object Name)
         $attestInputs  = @{
            Assets      = $primaryAssets
            Release     = $product
            Revision    = $revision
            WorkflowRun = $runId
            Builder     = $builder
         }
         $plan = @(Get-ReleaseAttestationPlan @attestInputs)
         foreach($item in $plan)
         {
            $item.Content | Set-Content -LiteralPath $statement -NoNewline -Encoding utf8NoBOM
            $bundlePath = Join-Path $attestDir $item.Name
            $null       = & $cosign attest-blob --key "$keyPrefix.key" --signing-config $config --trusted-root $trust --statement $statement --bundle $bundlePath 2>&1
            if($LASTEXITCODE -ne 0)
            {
               throw "Cosign attest-blob failed for $($item.Name)."
            }
         }

         $PSNativeCommandUseErrorActionPreference = $true
         Remove-Item Env:COSIGN_PASSWORD -ErrorAction SilentlyContinue
         Copy-Item -LiteralPath "$keyPrefix.pub" -Destination (Join-Path $distDir 'cosign.pub') -Force
         $keyHash = (Get-FileHash -LiteralPath (Join-Path $distDir 'cosign.pub') -Algorithm SHA256).Hash.ToLowerInvariant()
         $null    = Get-ReleaseVerifiedAttestation -Inputs $attestInputs -Directory $attestDir -PublicKey (Join-Path $distDir 'cosign.pub') -KeyHash $keyHash
      }
      finally
      {
         $PSNativeCommandUseErrorActionPreference = $true
         Remove-Item Env:COSIGN_PASSWORD -ErrorAction SilentlyContinue
         Remove-Item -LiteralPath $tempSeal -Force -Recurse -ErrorAction SilentlyContinue
      }

      if(Test-Path $sharedDistribution)
      {
         Remove-Item $sharedDistribution -Force
      }

      [IO.Compression.ZipFile]::CreateFromDirectory($distDir, $sharedDistribution)
      $distDigest = (Get-FileHash -LiteralPath $sharedDistribution -Algorithm SHA256).Hash.ToLowerInvariant()
      Remove-Item -LiteralPath $sharedApplication -Force -ErrorAction SilentlyContinue

      Add-Content -LiteralPath $env:GITHUB_OUTPUT -Value @("distribution=$distDigest", "fingerprint=$keyHash")
   }

   'Publish'
   {
      $expectedDist = if($env:RELEASE_DISTRIBUTION) { $env:RELEASE_DISTRIBUTION } else { $env:UNDA_DISTRIBUTION }
      $expectedKey  = if($env:RELEASE_FINGERPRINT) { $env:RELEASE_FINGERPRINT } else { $env:UNDA_FINGERPRINT }
      Assert-FileDigest -Path $sharedDistribution -ExpectedDigest $expectedDist

      $pubDir = Join-Path $work 'publish'
      if(Test-Path $pubDir)
      {
         Remove-Item $pubDir -Recurse -Force
      }

      [IO.Compression.ZipFile]::ExtractToDirectory($sharedDistribution, $pubDir)
      $signtool = Get-SignToolPath

      # Verify Authenticode signatures on Setup.exe, MSI, Portable ZIP binaries, and CLI ZIP binary.
      $setup       = Get-ChildItem -LiteralPath $pubDir -Filter '*-Setup.exe' | Select-Object -First 1
      $msi         = Get-ChildItem -LiteralPath $pubDir -Filter '*.msi' | Select-Object -First 1
      $portableZip = Get-ChildItem -LiteralPath $pubDir -Filter '*-Portable.zip' | Select-Object -First 1
      $cliZip      = Get-ChildItem -LiteralPath $pubDir -Filter '*-cli-win-x64-*.zip' | Select-Object -First 1

      if(-not $setup -or -not (Test-ExpectedSignature -FilePath $setup.FullName -SignToolPath $signtool -ExpectedSubject $env:ARTIFACT_SIGNING_SUBJECT))
      {
         throw 'Setup.exe is missing or failed Authenticode signature verification.'
      }

      if(-not $msi -or -not (Test-ExpectedSignature -FilePath $msi.FullName -SignToolPath $signtool -ExpectedSubject $env:ARTIFACT_SIGNING_SUBJECT))
      {
         throw 'Per-user MSI is missing or failed Authenticode signature verification.'
      }

      $portableExtract = Join-Path $work 'verify-portable'
      $cliExtract      = Join-Path $work 'verify-cli'
      foreach($dir in @($portableExtract, $cliExtract))
      {
         if(Test-Path -LiteralPath $dir)
         {
            Remove-Item -LiteralPath $dir -Recurse -Force
         }
      }

      [IO.Compression.ZipFile]::ExtractToDirectory($portableZip.FullName, $portableExtract)
      [IO.Compression.ZipFile]::ExtractToDirectory($cliZip.FullName, $cliExtract)

      foreach($resource in $requiredResources)
      {
         if(-not (Test-Path -LiteralPath (Join-Path $portableExtract "current/$resource") -PathType Leaf))
         {
            throw "Portable ZIP is missing current/$resource."
         }
      }

      $shippedOwned = @(
         Join-Path $portableExtract 'Update.exe'
         Join-Path $portableExtract "$($product.Title).exe"
         Join-Path $portableExtract 'current/ClipboardPrintr.exe'
         Join-Path $portableExtract 'current/ClipboardPrintr.dll'
         Join-Path $portableExtract 'current/ClipboardPrintr.Core.dll'
         Join-Path $portableExtract 'current/KofTwentyTwo.AppKit.dll'
         Join-Path $portableExtract 'current/KofTwentyTwo.AppKit.Updates.dll'
         Join-Path $portableExtract 'current/KofTwentyTwo.AppKit.WinUI.dll'
         Join-Path $cliExtract 'clipboardprintr.exe'
      )
      foreach($binary in $shippedOwned)
      {
         if(-not (Test-Path -LiteralPath $binary -PathType Leaf) -or
            -not (Test-ExpectedSignature -FilePath $binary -SignToolPath $signtool -ExpectedSubject $env:ARTIFACT_SIGNING_SUBJECT))
         {
            throw "Shipped binary '$binary' missing or failed signature verification."
         }
      }

      # Verify Cosign attestations against the pinned fingerprint.
      $primaryAssets = @(Get-ChildItem -LiteralPath $pubDir -File | Where-Object { $_.Name -cne 'cosign.pub' } | Sort-Object Name)
      $attestInputs  = @{
         Assets      = $primaryAssets
         Release     = $product
         Revision    = $revision
         WorkflowRun = $runId
         Builder     = $builder
      }
      $verified = Get-ReleaseVerifiedAttestation `
         -Inputs $attestInputs `
         -Directory (Join-Path $pubDir 'attestations') `
         -PublicKey (Join-Path $pubDir 'cosign.pub') `
         -KeyHash $expectedKey

      # Flatten attested files + primary assets for upload and SHA256SUMS.
      $uploadFiles = @($primaryAssets) + @($verified.Files) + @(Get-Item -LiteralPath (Join-Path $pubDir 'cosign.pub'))
      $uploadFiles = @($uploadFiles | Sort-Object Name)
      $sumsPath    = Join-Path $work 'SHA256SUMS'
      $uploadFiles |
         ForEach-Object { '{0}  {1}' -f (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant(), $_.Name } |
         Set-Content -LiteralPath $sumsPath -Encoding ascii

      $notesFile = Join-Path $PSScriptRoot "../docs/releases/$tag.md"
      $notes     = if(Test-Path -LiteralPath $notesFile -PathType Leaf)
      {
         Get-Content -LiteralPath $notesFile -Raw
      }
      else
      {
         @"
## $($product.Title) $tag

Download **$($setup.Name)** for a per-user Windows 11 (x64) install, **$($msi.Name)** for MSI deployment, **$($portableZip.Name)** for portable use, or **$($cliZip.Name)** for the standalone CLI.

Verify SHA-256 hashes against ``SHA256SUMS`` and inspect the Authenticode signature and Cosign attestations before installing.
"@
      }

      $api     = "$env:GITHUB_SERVER_URL/api/v1/repos/$env:GITHUB_REPOSITORY"
      $headers = @{ Authorization = "token $releaseToken" }
      $draft   = @{
         tag_name   = $tag
         name       = "$($product.Title) $($product.Version)"
         body       = $notes
         prerelease = $product.Prerelease
         draft      = $true
      } | ConvertTo-Json

      $created = Invoke-RestMethod -Method Post -Headers $headers -ContentType 'application/json' -Body $draft "$api/releases"
      foreach($file in @($uploadFiles.FullName) + @($sumsPath))
      {
         $leaf = [Uri]::EscapeDataString([IO.Path]::GetFileName($file))
         $null = Invoke-RestMethod -Method Post -Headers $headers -Form @{ attachment = Get-Item -LiteralPath $file } "$api/releases/$($created.id)/assets?name=$leaf"
      }

      $null = Invoke-RestMethod -Method Patch -Headers $headers -ContentType 'application/json' -Body (@{ draft = $false } | ConvertTo-Json) "$api/releases/$($created.id)"
      Write-Output "Published signed $tag to $($created.html_url)"

      # Verify anonymous public download reachability for the primary installer and SHA256SUMS.
      $serverHost = ([Uri]::new($env:GITHUB_SERVER_URL)).GetLeftPart([UriPartial]::Authority)
      foreach($checkAsset in @($setup.Name, 'SHA256SUMS'))
      {
         $probeUrl = "$serverHost/$env:GITHUB_REPOSITORY/releases/download/$tag/$checkAsset"
         $response = Invoke-WebRequest -Uri $probeUrl -Method Head -TimeoutSec 30
         if($response.StatusCode -ne 200)
         {
            throw "Public anonymous download probe failed for $probeUrl (HTTP $($response.StatusCode))."
         }
      }

      # Stable releases: emit Scoop + Chocolatey manifests and open automated Scoop bucket PR.
      if(-not $product.Prerelease)
      {
         & (Join-Path $PSScriptRoot 'New-DistributionManifests.ps1') -Version $product.Version -ArtifactKind Portable -ArtifactPath $portableZip.FullName -Repository $env:GITHUB_REPOSITORY -HomepageHost $serverHost -DownloadHost $serverHost
         & (Join-Path $PSScriptRoot 'New-DistributionManifests.ps1') -Version $product.Version -ArtifactKind Cli -ArtifactPath $cliZip.FullName -Repository $env:GITHUB_REPOSITORY -HomepageHost $serverHost -DownloadHost $serverHost
         if(Get-Command choco -ErrorAction SilentlyContinue)
         {
            foreach($spec in Get-ChildItem -LiteralPath artifacts/distribution/chocolatey -Recurse -Filter '*.nuspec')
            {
               choco pack $spec.FullName --outputdirectory artifacts/distribution
            }
         }

         Publish-ScoopBucketPullRequest -Version $product.Version -Tag $tag -ApiBase $api -Headers $headers -Token $releaseToken
      }

      Remove-Item -LiteralPath $sharedDistribution -Force -ErrorAction SilentlyContinue
   }
}
