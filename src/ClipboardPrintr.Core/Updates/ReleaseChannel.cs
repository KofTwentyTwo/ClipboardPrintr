/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using System.Globalization;
using System.Text.RegularExpressions;


namespace ClipboardPrintr.Core.Updates;

/// <summary>
/// Strict two-channel (<c>dev</c> and <c>stable</c>) release version and checksum manifest parser.
/// Rejects unsupported channels (such as nightly or staging), malformed SemVer tags, and
/// ambiguous or oversized checksum manifests fail-closed.
/// </summary>
public sealed partial record ReleaseChannel(
   string Channel,
   string AppId,
   string DisplayName,
   string Version,
   int Major,
   int Minor,
   int Patch,
   string? Prerelease)
{
   /// <summary>Maximum allowed byte size of a release <c>SHA256SUMS</c> manifest.</summary>
   public const int MaximumManifestBytes = 4096;



   /// <summary>Whether this release targets the prerelease <c>dev</c> channel.</summary>
   public bool IsPrerelease => string.Equals(Channel, "dev", StringComparison.Ordinal);



   /// <summary>Canonical Velopack update feed file name for this channel.</summary>
   public string FeedFileName => $"releases.{Channel}.json";



   /// <summary>Parses a protected Git release tag (<c>vMAJOR.MINOR.PATCH[-pre]</c>) into channel metadata.</summary>
   public static ReleaseChannel ParseTag(string tag)
   {
      ArgumentNullException.ThrowIfNull(tag);
      Match match = SemVerTagRegex().Match(tag);
      if(!match.Success)
      {
         throw new FormatException($"Tag '{tag}' is not a valid SemVer 2.0 release tag (vMAJOR.MINOR.PATCH[-pre]).");
      }

      int major = int.Parse(match.Groups["major"].Value, CultureInfo.InvariantCulture);
      int minor = int.Parse(match.Groups["minor"].Value, CultureInfo.InvariantCulture);
      int patch = int.Parse(match.Groups["patch"].Value, CultureInfo.InvariantCulture);
      string? pre = match.Groups["pre"].Success ? match.Groups["pre"].Value : null;

      if(pre is not null && (pre.Contains("nightly", StringComparison.OrdinalIgnoreCase)
         || pre.Contains("staging", StringComparison.OrdinalIgnoreCase)))
      {
         throw new FormatException($"Unsupported prerelease channel in '{tag}'. Only 'dev' (alpha/beta/rc) and 'stable' channels are supported.");
      }

      bool isDev = pre is not null;
      string channel = isDev ? "dev" : "stable";
      string appId = isDev ? "clipboardprintr-dev" : "clipboardprintr";
      string displayName = isDev ? "ClipboardPrintr Dev" : "ClipboardPrintr";
      return new ReleaseChannel(channel, appId, displayName, tag[1..], major, minor, patch, pre);
   }



   /// <summary>Parses a <c>SHA256SUMS</c> manifest fail-closed, rejecting duplicates, traversal paths, and bad hashes.</summary>
   public static IReadOnlyDictionary<string, string> ParseChecksums(string manifestText)
   {
      ArgumentNullException.ThrowIfNull(manifestText);
      if(manifestText.Length > MaximumManifestBytes)
      {
         throw new InvalidDataException("SHA256SUMS manifest exceeds the maximum allowed size.");
      }

      var entries = new Dictionary<string, string>(StringComparer.Ordinal);
      string[] lines = manifestText.Replace("\r\n", "\n", StringComparison.Ordinal).Split('\n');
      foreach(string line in lines)
      {
         if(line.Length == 0)
         {
            continue;
         }

         Match match = ChecksumLineRegex().Match(line);
         if(!match.Success)
         {
            throw new InvalidDataException($"Malformed checksum line: '{line}'.");
         }

         string hash = match.Groups["hash"].Value.ToLowerInvariant();
         string fileName = match.Groups["name"].Value;
         if(fileName.Contains("..", StringComparison.Ordinal) || !entries.TryAdd(fileName, hash))
         {
            throw new InvalidDataException($"Unsafe or duplicate asset entry '{fileName}' in SHA256SUMS.");
         }
      }

      if(entries.Count == 0)
      {
         throw new InvalidDataException("SHA256SUMS manifest is empty.");
      }

      return entries;
   }



   /// <summary>Matches strict SemVer 2.0 release tags.</summary>
   [GeneratedRegex(@"^v(?<major>0|[1-9]\d*)\.(?<minor>0|[1-9]\d*)\.(?<patch>0|[1-9]\d*)(?:-(?<pre>(?:0|[1-9]\d*|\d*[A-Za-z-][0-9A-Za-z-]*)(?:\.(?:0|[1-9]\d*|\d*[A-Za-z-][0-9A-Za-z-]*))*))?$", RegexOptions.None, 500)]
   private static partial Regex SemVerTagRegex();



   /// <summary>Matches strict two-space GNU/PowerShell SHA256SUMS lines with safe file names.</summary>
   [GeneratedRegex(@"^(?<hash>[0-9a-fA-F]{64})  (?<name>[A-Za-z0-9._+-]+)$", RegexOptions.None, 500)]
   private static partial Regex ChecksumLineRegex();
}
