/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

namespace ClipboardPrintr.Core.Formatting;

/// <summary>Preferred paper orientation for printed output.</summary>
public enum PageOrientationPreference
{
   /// <summary>Select landscape automatically for wide images and portrait otherwise.</summary>
   Auto = 0,



   /// <summary>Always use portrait orientation.</summary>
   Portrait = 1,



   /// <summary>Always use landscape orientation.</summary>
   Landscape = 2,
}
