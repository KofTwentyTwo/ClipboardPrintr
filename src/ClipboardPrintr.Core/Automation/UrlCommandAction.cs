/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

namespace ClipboardPrintr.Core.Automation;

/// <summary>Action parsed from a <c>clipboardprintr://</c> URI command.</summary>
public enum UrlCommandAction
{
   /// <summary>Print the current clipboard contents.</summary>
   PrintClipboard = 0,



   /// <summary>Print inline text supplied in the URI query string.</summary>
   PrintText = 1,



   /// <summary>Open the ClipboardPrintr settings view.</summary>
   OpenSettings = 2,
}
