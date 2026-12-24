/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using System.Runtime.InteropServices;
using WinRT.Interop;


namespace ClipboardPrintr.Platform;

/// <summary>
/// Registers a global Win32 hotkey (<c>Ctrl+Shift+P</c> by default) on the main window handle
/// without requiring administrator or accessibility privileges.
/// </summary>
internal sealed partial class GlobalHotKeyManager : IDisposable
{
   /// <summary>Application-local hotkey identifier.</summary>
   private const int HotKeyId = 0x4350;



   /// <summary>Win32 window message sent when a registered hotkey fires.</summary>
   private const uint WmHotKey = 0x0312;



   /// <summary>Win32 modifier flag preventing repeated firing while held down.</summary>
   private const uint ModNoRepeat = 0x4000;



   /// <summary>Subclass identifier passed to <c>SetWindowSubclass</c>.</summary>
   private const nuint SubclassId = 1;



   /// <summary>Native HWND of the host window.</summary>
   private readonly nint _hwnd;



   /// <summary>Callback invoked when the hotkey fires.</summary>
   private readonly Action _onPressed;



   /// <summary>Delegate rooted for the lifetime of the subclass hook.</summary>
   private readonly SubclassProc _subclassDelegate;



   /// <summary>Whether the hotkey is currently registered with Windows.</summary>
   private bool _isRegistered;



   /// <summary>Whether native resources have been released.</summary>
   private bool _disposed;



   /// <summary>Attaches a window subclass hook to <paramref name="window"/> to listen for <c>WM_HOTKEY</c>.</summary>
   internal GlobalHotKeyManager(Microsoft.UI.Xaml.Window window, Action onPressed)
   {
      ArgumentNullException.ThrowIfNull(window);
      ArgumentNullException.ThrowIfNull(onPressed);
      _hwnd = WindowNative.GetWindowHandle(window);
      _onPressed = onPressed;
      _subclassDelegate = WindowProc;
      _ = SetWindowSubclass(_hwnd, _subclassDelegate, SubclassId, 0);
   }



   /// <summary>Registers or unregisters the global hotkey according to <paramref name="enabled"/>.</summary>
   internal bool Update(bool enabled, uint modifiers, uint virtualKey)
   {
      Unregister();
      if(!enabled)
      {
         return true;
      }

      _isRegistered = RegisterHotKey(_hwnd, HotKeyId, modifiers | ModNoRepeat, virtualKey);
      return _isRegistered;
   }



   /// <summary>Releases the hotkey registration and removes the window subclass.</summary>
   public void Dispose()
   {
      if(_disposed)
      {
         return;
      }

      _disposed = true;
      Unregister();
      _ = RemoveWindowSubclass(_hwnd, _subclassDelegate, SubclassId);
   }



   /// <summary>Unregisters the active hotkey if one is held.</summary>
   private void Unregister()
   {
      if(_isRegistered)
      {
         _ = UnregisterHotKey(_hwnd, HotKeyId);
         _isRegistered = false;
      }
   }



   /// <summary>Handles <c>WM_HOTKEY</c> messages and forwards all others to the default subclass chain.</summary>
   private nint WindowProc(nint hwnd, uint msg, nuint wParam, nint lParam, nuint subclassId, nuint refData)
   {
      if(msg == WmHotKey && (int)wParam == HotKeyId)
      {
         _onPressed();
         return 0;
      }

      return DefSubclassProc(hwnd, msg, wParam, lParam);
   }



   /// <summary>Delegate signature for <c>comctl32.dll</c> window subclassing.</summary>
   private delegate nint SubclassProc(nint hwnd, uint msg, nuint wParam, nint lParam, nuint subclassId, nuint refData);



   /// <summary>Win32 <c>RegisterHotKey</c> import.</summary>
   [LibraryImport("user32.dll", SetLastError = true)]
   [return: MarshalAs(UnmanagedType.Bool)]
   private static partial bool RegisterHotKey(nint hWnd, int id, uint fsModifiers, uint vk);



   /// <summary>Win32 <c>UnregisterHotKey</c> import.</summary>
   [LibraryImport("user32.dll", SetLastError = true)]
   [return: MarshalAs(UnmanagedType.Bool)]
   private static partial bool UnregisterHotKey(nint hWnd, int id);



   /// <summary>Win32 <c>SetWindowSubclass</c> import.</summary>
   [DllImport("comctl32.dll", SetLastError = true)]
   [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
   [return: MarshalAs(UnmanagedType.Bool)]
   private static extern bool SetWindowSubclass(nint hWnd, SubclassProc pfnSubclass, nuint uIdSubclass, nuint dwRefData);



   /// <summary>Win32 <c>RemoveWindowSubclass</c> import.</summary>
   [DllImport("comctl32.dll", SetLastError = true)]
   [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
   [return: MarshalAs(UnmanagedType.Bool)]
   private static extern bool RemoveWindowSubclass(nint hWnd, SubclassProc pfnSubclass, nuint uIdSubclass);



   /// <summary>Win32 <c>DefSubclassProc</c> import.</summary>
   [LibraryImport("comctl32.dll")]
   private static partial nint DefSubclassProc(nint hWnd, uint uMsg, nuint wParam, nint lParam);
}
