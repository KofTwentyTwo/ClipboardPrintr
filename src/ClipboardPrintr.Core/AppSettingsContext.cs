/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using System.Text.Json.Serialization;
using ClipboardPrintr.Core.Clipboard;


namespace ClipboardPrintr.Core;

/// <summary>
/// Source-generated JSON serialization context for <see cref="AppSettings"/> and CLI inspection records.
/// </summary>
[JsonSourceGenerationOptions(WriteIndented = true, UseStringEnumConverter = true)]
[JsonSerializable(typeof(AppSettings))]
[JsonSerializable(typeof(ClipboardInspectionReport))]
public sealed partial class AppSettingsContext : JsonSerializerContext
{
}
