/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

namespace ClipboardPrintr.Core.Formatting;

/// <summary>Image scaling modes for printed photos and screenshots.</summary>
public enum ImageScalingMode
{
   /// <summary>Scale proportionally to fit entirely within the printable page bounds.</summary>
   Fit = 0,



   /// <summary>Scale proportionally to fill the printable page bounds.</summary>
   Fill = 1,



   /// <summary>Print at actual size without stretching.</summary>
   ActualSize = 2,
}
