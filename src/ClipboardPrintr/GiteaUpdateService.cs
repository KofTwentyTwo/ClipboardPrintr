/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using KofTwentyTwo.AppKit.Updates;
using Velopack;
using Velopack.Sources;


namespace ClipboardPrintr;

/// <summary>
/// Velopack self-update service backed by the anonymous public Gitea feed at
/// <c>https://git.kof22.com/KofTwentyTwo/ClipboardPrintr</c>. Supports exactly two channels:
/// <c>dev</c> for prerelease builds and <c>stable</c> for production builds.
/// </summary>
internal sealed class GiteaUpdateService : IUpdateService
{
   /// <summary>Canonical Gitea repository URL hosting signed releases.</summary>
   private readonly Uri _repositoryUrl;



   /// <summary>Whether prerelease (<c>dev</c>) channel releases are eligible for this installation.</summary>
   private readonly bool _includePrereleases;



   /// <summary>Lazily initialized Velopack manager.</summary>
   private UpdateManager? _manager;



   /// <summary>Most recent discovered update awaiting user confirmation.</summary>
   private UpdateInfo? _pendingUpdate;



   /// <summary>Creates a Gitea-backed Velopack update service for <paramref name="repositoryUrl"/>.</summary>
   internal GiteaUpdateService(Uri repositoryUrl)
   {
      ArgumentNullException.ThrowIfNull(repositoryUrl);
      _repositoryUrl = repositoryUrl;
      _includePrereleases = AppIdentity.IsDevChannel;
   }



   /// <inheritdoc />
   public bool IsSupported
   {
      get
      {
         try
         {
            return GetManager().IsInstalled;
         }
         catch(Exception)
         {
            return false;
         }
      }
   }



   /// <inheritdoc />
   public string? CurrentVersion
   {
      get
      {
         try
         {
            return GetManager().CurrentVersion?.ToString();
         }
         catch(Exception)
         {
            return null;
         }
      }
   }



   /// <inheritdoc />
   public async Task<UpdateCheckResult> CheckAsync(CancellationToken cancellationToken = default)
   {
      _pendingUpdate = null;
      try
      {
         UpdateManager manager = GetManager();
         if(!manager.IsInstalled)
         {
            return UpdateCheckResult.Failed("Updates are only available in installed builds.");
         }

         UpdateInfo? update = await manager.CheckForUpdatesAsync().WaitAsync(cancellationToken).ConfigureAwait(false);
         _pendingUpdate = update;
         return update is null
            ? UpdateCheckResult.UpToDate
            : UpdateCheckResult.Available(update.TargetFullRelease.Version.ToString());
      }
      catch(Exception ex) when(ex is not OperationCanceledException)
      {
         return UpdateCheckResult.Failed(ex.Message);
      }
   }



   /// <inheritdoc />
   public async Task<string?> DownloadAndApplyAsync(IProgress<int>? progress = null, CancellationToken cancellationToken = default)
   {
      UpdateManager? manager = _manager;
      UpdateInfo? update = _pendingUpdate;
      if(manager is null || update is null)
      {
         return "No update is ready to install; check for updates first.";
      }

      try
      {
         await manager.DownloadUpdatesAsync(
            update,
            progress is null ? null : progress.Report,
            cancellationToken).ConfigureAwait(false);
         manager.ApplyUpdatesAndRestart(update.TargetFullRelease);
         return null;
      }
      catch(Exception ex) when(ex is not OperationCanceledException)
      {
         return ex.Message;
      }
   }



   /// <summary>Creates the Velopack <see cref="UpdateManager"/> over the anonymous Gitea release source.</summary>
   private UpdateManager GetManager()
      => _manager ??= new UpdateManager(new GiteaSource(_repositoryUrl.ToString(), accessToken: null, prerelease: _includePrereleases));
}
