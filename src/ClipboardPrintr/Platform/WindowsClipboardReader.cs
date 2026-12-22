/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using System.Globalization;
using System.Runtime.InteropServices.WindowsRuntime;
using ClipboardPrintr.Core.Clipboard;
using ClipboardPrintr.Core.Formatting;
using Windows.ApplicationModel.DataTransfer;
using Windows.Graphics.Imaging;
using Windows.Storage;
using Windows.Storage.Streams;


namespace ClipboardPrintr.Platform;

/// <summary>
/// Reads the current Windows clipboard via WinRT <see cref="Windows.ApplicationModel.DataTransfer.Clipboard"/>
/// and converts text, HTML, images, or files into a classified <see cref="ClipboardSnapshot"/>.
/// </summary>
internal static class WindowsClipboardReader
{
   /// <summary>Supported image extensions recognized when files are copied or dropped.</summary>
   private static readonly HashSet<string> s_imageExtensions = new(StringComparer.OrdinalIgnoreCase)
   {
      ".png", ".jpg", ".jpeg", ".bmp", ".gif", ".webp", ".tif", ".tiff",
   };



   /// <summary>Captures and classifies whatever is currently on the Windows clipboard.</summary>
   internal static async Task<ClipboardSnapshot> ReadCurrentAsync()
   {
      try
      {
         DataPackageView content = Windows.ApplicationModel.DataTransfer.Clipboard.GetContent();

         if(content.Contains(StandardDataFormats.StorageItems))
         {
            IReadOnlyList<IStorageItem> items = await content.GetStorageItemsAsync();
            return await SnapshotFromStorageItemsAsync(items).ConfigureAwait(false);
         }

         if(content.Contains(StandardDataFormats.Bitmap))
         {
            RandomAccessStreamReference bitmapRef = await content.GetBitmapAsync();
            (string dataUri, bool isLandscape, uint width, uint height) = await EncodeBitmapToPngDataUriAsync(bitmapRef).ConfigureAwait(false);
            string subtitle = string.Create(CultureInfo.InvariantCulture, $"{width} × {height} px");
            return new ClipboardSnapshot(
               ClipboardContentKind.Image,
               "Clipboard Image",
               subtitle,
               ImageDataUris: [dataUri],
               HasLandscapeImage: isLandscape);
         }

         if(content.Contains(StandardDataFormats.Html))
         {
            string rawCfHtml = await content.GetHtmlFormatAsync();
            string fragment = HtmlFormatHelper.GetStaticFragment(rawCfHtml);
            string? plain = content.Contains(StandardDataFormats.Text) ? await content.GetTextAsync() : null;
            if(!string.IsNullOrWhiteSpace(fragment))
            {
               return new ClipboardSnapshot(
                  ClipboardContentKind.Html,
                  "Formatted Web / HTML Clip",
                  string.Create(CultureInfo.InvariantCulture, $"{fragment.Length:N0} characters"),
                  Text: plain,
                  RawHtml: fragment);
            }
         }

         if(content.Contains(StandardDataFormats.Text))
         {
            string text = await content.GetTextAsync();
            return ContentClassifier.CreateTextSnapshot(text);
         }

         return ClipboardSnapshot.Empty;
      }
      catch(Exception ex)
      {
         App.Log.Warning($"Clipboard read failed: {ex.Message}");
         return ClipboardSnapshot.Empty;
      }
   }



   /// <summary>Builds a snapshot from one or more dropped or selected Windows files.</summary>
   internal static async Task<ClipboardSnapshot> SnapshotFromStorageItemsAsync(IReadOnlyList<IStorageItem> items)
   {
      List<StorageFile> files = items.OfType<StorageFile>().ToList();
      if(files.Count == 0)
      {
         return ClipboardSnapshot.Empty;
      }

      if(files.All(file => s_imageExtensions.Contains(Path.GetExtension(file.Name))))
      {
         return await SnapshotFromImageFilesAsync(files).ConfigureAwait(false);
      }

      if(files.Count == 1)
      {
         string ext = Path.GetExtension(files[0].Name);
         if(string.Equals(ext, ".pdf", StringComparison.OrdinalIgnoreCase))
         {
            return new ClipboardSnapshot(
               ClipboardContentKind.Pdf,
               files[0].Name,
               files[0].Path,
               FilePaths: [files[0].Path],
               SourceFileName: files[0].Name);
         }

         try
         {
            string text = await File.ReadAllTextAsync(files[0].Path).ConfigureAwait(false);
            return ContentClassifier.CreateTextSnapshot(text, files[0].Name);
         }
         catch(Exception)
         {
            // Fall through to file list summary for binary files.
         }
      }

      List<string> paths = files.Select(file => file.Path).ToList();
      return new ClipboardSnapshot(
         ClipboardContentKind.FileList,
         paths.Count == 1 ? files[0].Name : string.Create(CultureInfo.InvariantCulture, $"{paths.Count} Files"),
         string.Create(CultureInfo.InvariantCulture, $"{paths.Count} copied paths"),
         FilePaths: paths);
   }



   /// <summary>Builds a multi-image snapshot from one or more image files.</summary>
   private static async Task<ClipboardSnapshot> SnapshotFromImageFilesAsync(List<StorageFile> files)
   {
      var uris = new List<string>(files.Count);
      bool anyLandscape = false;
      foreach(StorageFile file in files)
      {
         using IRandomAccessStream stream = await file.OpenReadAsync();
         BitmapDecoder decoder = await BitmapDecoder.CreateAsync(stream);
         anyLandscape |= decoder.PixelWidth > decoder.PixelHeight * 1.1;
         byte[] bytes = await File.ReadAllBytesAsync(file.Path).ConfigureAwait(false);
         string mime = Path.GetExtension(file.Name).ToLowerInvariant() switch
         {
            ".jpg" or ".jpeg" => "image/jpeg",
            ".gif" => "image/gif",
            ".webp" => "image/webp",
            ".bmp" => "image/bmp",
            _ => "image/png",
         };
         uris.Add($"data:{mime};base64,{Convert.ToBase64String(bytes)}");
      }

      string title = files.Count == 1 ? files[0].Name : string.Create(CultureInfo.InvariantCulture, $"{files.Count} Images");
      return new ClipboardSnapshot(
         ClipboardContentKind.Image,
         title,
         string.Create(CultureInfo.InvariantCulture, $"{files.Count} image {(files.Count == 1 ? "file" : "files")}"),
         ImageDataUris: uris,
         HasLandscapeImage: anyLandscape);
   }



   /// <summary>Encodes a WinRT clipboard bitmap into a PNG data URI for WebView2 print rendering.</summary>
   private static async Task<(string DataUri, bool IsLandscape, uint Width, uint Height)> EncodeBitmapToPngDataUriAsync(RandomAccessStreamReference bitmapRef)
   {
      using IRandomAccessStreamWithContentType source = await bitmapRef.OpenReadAsync();
      BitmapDecoder decoder = await BitmapDecoder.CreateAsync(source);
      using SoftwareBitmap softwareBitmap = await decoder.GetSoftwareBitmapAsync();
      using var memory = new InMemoryRandomAccessStream();
      BitmapEncoder encoder = await BitmapEncoder.CreateAsync(BitmapEncoder.PngEncoderId, memory);
      encoder.SetSoftwareBitmap(softwareBitmap);
      await encoder.FlushAsync();

      byte[] bytes = new byte[memory.Size];
      memory.Seek(0);
      _ = await memory.ReadAsync(bytes.AsBuffer(), (uint)bytes.Length, InputStreamOptions.None);
      bool isLandscape = decoder.PixelWidth > decoder.PixelHeight * 1.1;
      return ($"data:image/png;base64,{Convert.ToBase64String(bytes)}", isLandscape, decoder.PixelWidth, decoder.PixelHeight);
   }
}
