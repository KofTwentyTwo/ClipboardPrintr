# Copyright (c) 2026 James Maes (KofTwentyTwo)
# SPDX-License-Identifier: MIT
#Requires -Version 7.4

BeforeAll {
   $script:SigningScript = Join-Path $PSScriptRoot '../tools/Assert-ReleaseSigning.ps1'
   $script:WorkflowFile  = Join-Path $PSScriptRoot '../.gitea/workflows/release.yaml'
}

Describe 'Assert-ReleaseSigning.ps1' {
   BeforeEach {
      $script:Saved = @{}
      foreach($name in @('AZURE_CLIENT_ID', 'AZURE_TENANT_ID', 'AZURE_CLIENT_SECRET', 'ARTIFACT_SIGNING_ENDPOINT', 'ARTIFACT_SIGNING_ACCOUNT', 'ARTIFACT_SIGNING_PROFILE', 'ARTIFACT_SIGNING_SUBJECT'))
      {
         $script:Saved[$name] = [Environment]::GetEnvironmentVariable($name)
      }
   }

   AfterEach {
      foreach($pair in $script:Saved.GetEnumerator())
      {
         [Environment]::SetEnvironmentVariable($pair.Key, $pair.Value)
      }
   }

   It 'passes with valid Azure Artifact Signing environment variables and release workflow' {
      $env:AZURE_CLIENT_ID           = '11111111-1111-1111-1111-111111111111'
      $env:AZURE_TENANT_ID           = '22222222-2222-2222-2222-222222222222'
      $env:AZURE_CLIENT_SECRET       = 'test-secret'
      $env:ARTIFACT_SIGNING_ENDPOINT = 'https://eus.codesigning.azure.net'
      $env:ARTIFACT_SIGNING_ACCOUNT  = 'kof22-signing'
      $env:ARTIFACT_SIGNING_PROFILE  = 'public-trust'
      $env:ARTIFACT_SIGNING_SUBJECT  = 'CN=James Maes, O=KofTwentyTwo'

      { & $script:SigningScript -WorkflowPath $script:WorkflowFile -RequireClientSecret } | Should -Not -Throw
   }

   It 'rejects non-Azure signing endpoints' {
      $env:AZURE_CLIENT_ID           = '11111111-1111-1111-1111-111111111111'
      $env:AZURE_TENANT_ID           = '22222222-2222-2222-2222-222222222222'
      $env:AZURE_CLIENT_SECRET       = 'test-secret'
      $env:ARTIFACT_SIGNING_ENDPOINT = 'https://example.invalid'
      $env:ARTIFACT_SIGNING_ACCOUNT  = 'kof22-signing'
      $env:ARTIFACT_SIGNING_PROFILE  = 'public-trust'
      $env:ARTIFACT_SIGNING_SUBJECT  = 'CN=James Maes, O=KofTwentyTwo'

      { & $script:SigningScript -WorkflowPath $script:WorkflowFile -RequireClientSecret } | Should -Throw '*codesigning.azure.net*'
   }
}
