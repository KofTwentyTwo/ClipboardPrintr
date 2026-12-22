# Copyright (c) 2026 James Maes (KofTwentyTwo)
# SPDX-License-Identifier: MIT
#Requires -Version 7.4

<#
.SYNOPSIS
Check source headers, layout, and tracked work markers before platform builds.
.DESCRIPTION
Uses the Roslyn C# parser and PowerShell AST parser shipped with PowerShell 7.4+
to verify documentation headers, three-blank-line member spacing, LF line endings,
no trailing whitespace, and issue-tracked TODO/FIXME markers across src, tests,
and tools.
#>
[CmdletBinding()]
param([string]$Root = (Split-Path -Parent $PSScriptRoot))

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

<#
.SYNOPSIS
Check C# declarations including private members, local functions, and interop methods.
#>
function Test-ManagedHeader
{
   [CmdletBinding()]
   [OutputType([string])]
   param([string]$Source)

   $tree = [Microsoft.CodeAnalysis.CSharp.CSharpSyntaxTree]::ParseText($Source)
   foreach($node in $tree.GetRoot().DescendantNodes())
   {
      $local = $node -is [Microsoft.CodeAnalysis.CSharp.Syntax.LocalFunctionStatementSyntax]
      if(!$local -and ($node -isnot [Microsoft.CodeAnalysis.CSharp.Syntax.MemberDeclarationSyntax] -or
            $node -is [Microsoft.CodeAnalysis.CSharp.Syntax.BaseNamespaceDeclarationSyntax]))
      {
         continue
      }

      $trivia = $node.GetLeadingTrivia().ToFullString()
      if(!$local -and $node.Parent -is [Microsoft.CodeAnalysis.CSharp.Syntax.BaseTypeDeclarationSyntax] -and
         $node.SpanStart -ne $node.Parent.Members[0].SpanStart -and $trivia -notmatch '^\n{3}[^\n]')
      {
         "line $($node.GetLocation().GetLineSpan().StartLinePosition.Line + 1) needs three blank lines between members"
      }

      $header = $trivia.TrimEnd()
      $valid  = if($local)
      {
         $header -match '(?m)^\s*//\s+\w'
      }
      else
      {
         $header -match '(?s)///\s*<(?:summary>\s*[^<\s].*?</summary>|inheritdoc\s*/>)'
      }

      if(!$valid -or $trivia -match '\n[ \t]*\n[ \t]*$')
      {
         "line $($node.GetLocation().GetLineSpan().StartLinePosition.Line + 1) needs a declaration header"
      }
   }
}



<#
.SYNOPSIS
Verify PowerShell syntax and require comment-based help with a synopsis on every function.
#>
function Test-ScriptHeader
{
   [CmdletBinding()]
   [OutputType([string])]
   param([string]$Source)

   $errorsFound = $null
   $tree        = [System.Management.Automation.Language.Parser]::ParseInput($Source, [ref]$null, [ref]$errorsFound)
   foreach($problem in $errorsFound)
   {
      $problem.Message
   }

   foreach($command in $tree.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))
   {
      $help = $command.GetHelpContent()
      if(!$help -or !$help.Synopsis)
      {
         "line $($command.Extent.StartLineNumber) needs function help for $($command.Name)"
      }
   }
}



<#
.SYNOPSIS
Report source quality findings for one file without echoing source text into CI logs.
#>
function Test-SourceFile
{
   [CmdletBinding()]
   [OutputType([string])]
   param([System.IO.FileInfo]$File)

   $source = [IO.File]::ReadAllText($File.FullName, [Text.UTF8Encoding]::new($false, $true))
   if(!$source.EndsWith([char]10) -or $source -match '\r|(?m)[ \t]+$')
   {
      'expected LF, final newline and no trailing whitespace'
   }

   if($source -match '(?m)(?://|/\*|#|^\s*\*)\s*(?:TODO|FIXME)\b(?!\(#[1-9]\d*\))')
   {
      'work marker needs an issue number'
   }

   switch -Regex ($File.Extension)
   {
      '^\.cs$' { Test-ManagedHeader -Source $source }
      '^\.ps(m)?1$' { Test-ScriptHeader -Source $source }
   }
}

$failures = 0
$count    = 0
foreach($folder in 'src', 'tests', 'tools')
{
   $path = Join-Path $Root $folder
   if(!(Test-Path -LiteralPath $path))
   {
      continue
   }

   $files = Get-ChildItem -LiteralPath $path -File -Recurse -Force | Where-Object {
      $_.FullName -notmatch '[/\\](bin|obj)[/\\]' -and $_.Extension -in '.cs', '.ps1', '.psm1', '.psd1', '.xaml'
   }
   foreach($file in $files)
   {
      $count++
      foreach($finding in Test-SourceFile -File $file)
      {
         Write-Output "$($file.FullName) $finding"
         $failures++
      }
   }
}

if(!$count -or $failures)
{
   throw "Source quality failed on $count files with $failures findings."
}

Write-Output "Source quality passed on $count files."
