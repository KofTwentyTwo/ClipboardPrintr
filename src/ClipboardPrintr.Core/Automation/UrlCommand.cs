/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

namespace ClipboardPrintr.Core.Automation;

/// <summary>Parsed <c>clipboardprintr://</c> automation command.</summary>
public sealed record UrlCommand(
   UrlCommandAction Action,
   bool Direct,
   UrlFormattingOverrides Overrides,
   string? Text = null,
   string? Title = null);
