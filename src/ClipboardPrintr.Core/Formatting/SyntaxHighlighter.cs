/*
 * Copyright (c) 2026 James Maes (KofTwentyTwo)
 * SPDX-License-Identifier: MIT
 */

using System.Net;
using System.Text;


namespace ClipboardPrintr.Core.Formatting;

/// <summary>
/// Produces print-optimized syntax-highlighted HTML spans for source code and JSON,
/// matching the macOS <c>SyntaxHighlighter</c> token classes and palette.
/// </summary>
public static class SyntaxHighlighter
{
   /// <summary>Reserved words highlighted across supported languages.</summary>
   private static readonly HashSet<string> s_commonKeywords = new(StringComparer.Ordinal)
   {
      "func", "let", "var", "struct", "class", "enum", "protocol", "extension",
      "import", "return", "if", "else", "guard", "switch", "case", "default",
      "for", "while", "repeat", "break", "continue", "in", "where", "try",
      "catch", "throw", "throws", "async", "await", "actor", "public", "private",
      "internal", "fileprivate", "open", "static", "final", "override", "init",
      "self", "Self", "super", "nil", "true", "false", "null", "None", "True", "False",
      "def", "from", "as", "with", "yield", "lambda", "pass", "raise", "except",
      "finally", "and", "or", "not", "is", "elif", "namespace", "using", "record",
      "sealed", "readonly", "const", "function", "export", "interface", "type",
      "new", "this", "typeof", "undefined", "void", "fn", "pub", "mut", "impl",
      "match", "use", "mod", "package", "go", "defer", "chan", "select", "range", "map",
      "SELECT", "FROM", "WHERE", "JOIN", "LEFT", "RIGHT", "INNER", "OUTER",
      "ON", "GROUP", "BY", "ORDER", "LIMIT", "INSERT", "INTO", "VALUES",
      "UPDATE", "SET", "DELETE", "CREATE", "TABLE", "ALTER", "DROP", "AS",
      "AND", "OR", "NOT", "IN", "IS", "NULL", "DISTINCT", "HAVING",
      "select", "from", "where", "join", "group", "order", "limit", "insert",
      "into", "values", "update", "set", "delete", "create", "table",
   };



   /// <summary>Converts <paramref name="code"/> into HTML-escaped syntax-highlighted spans.</summary>
   public static string HighlightToHtml(string code, string? language)
   {
      ArgumentNullException.ThrowIfNull(code);
      if(code.Length == 0)
      {
         return string.Empty;
      }

      bool isJson = string.Equals(language, "JSON", StringComparison.OrdinalIgnoreCase);
      bool isHashCommentLang = language is "Python" or "Shell" or "YAML" or "Ruby";
      bool isSql = string.Equals(language, "SQL", StringComparison.OrdinalIgnoreCase);

      var builder = new StringBuilder(code.Length * 2);
      int index = 0;

      while(index < code.Length)
      {
         if(!isJson && TryAppendComment(builder, code, ref index, isHashCommentLang, isSql))
         {
            continue;
         }

         char ch = code[index];
         if(ch == '"' || (!isJson && ch == '\''))
         {
            index = AppendQuotedLiteral(builder, code, index, ch, isJson);
            continue;
         }

         if(char.IsAsciiDigit(ch))
         {
            index = AppendNumericLiteral(builder, code, index);
            continue;
         }

         if(char.IsAsciiLetter(ch) || ch == '_')
         {
            index = AppendIdentifierToken(builder, code, index, isJson);
            continue;
         }

         builder.Append(WebUtility.HtmlEncode(ch.ToString()));
         index++;
      }

      return builder.ToString();
   }



   /// <summary>Attempts to scan and append a line or block comment starting at <paramref name="index"/>.</summary>
   private static bool TryAppendComment(StringBuilder builder, string code, ref int index, bool isHashCommentLang, bool isSql)
   {
      char ch = code[index];
      if((ch == '/' && index + 1 < code.Length && code[index + 1] == '/')
         || (isHashCommentLang && ch == '#')
         || (isSql && ch == '-' && index + 1 < code.Length && code[index + 1] == '-'))
      {
         int end = code.IndexOf('\n', index);
         if(end < 0)
         {
            end = code.Length;
         }

         AppendToken(builder, "tok-comment", code[index..end]);
         index = end;
         return true;
      }

      if(ch == '/' && index + 1 < code.Length && code[index + 1] == '*')
      {
         int close = code.IndexOf("*/", index + 2, StringComparison.Ordinal);
         int end = close >= 0 ? close + 2 : code.Length;
         AppendToken(builder, "tok-comment", code[index..end]);
         index = end;
         return true;
      }

      return false;
   }



   /// <summary>Appends a single- or double-quoted literal (or JSON property key) and returns the next cursor.</summary>
   private static int AppendQuotedLiteral(StringBuilder builder, string code, int index, char quote, bool isJson)
   {
      int end = ScanQuotedString(code, index, quote);
      string literal = code[index..end];
      string tokenClass = isJson && quote == '"' && IsFollowedByColon(code, end) ? "tok-key" : "tok-string";
      AppendToken(builder, tokenClass, literal);
      return end;
   }



   /// <summary>Appends a numeric literal token and returns the next cursor.</summary>
   private static int AppendNumericLiteral(StringBuilder builder, string code, int index)
   {
      int end = index + 1;
      while(end < code.Length && (char.IsAsciiDigit(code[end]) || code[end] == '.'))
      {
         end++;
      }

      AppendToken(builder, "tok-number", code[index..end]);
      return end;
   }



   /// <summary>Appends a keyword, type name, or plain identifier and returns the next cursor.</summary>
   private static int AppendIdentifierToken(StringBuilder builder, string code, int index, bool isJson)
   {
      int end = index + 1;
      while(end < code.Length && (char.IsAsciiLetterOrDigit(code[end]) || code[end] == '_'))
      {
         end++;
      }

      string word = code[index..end];
      if(s_commonKeywords.Contains(word))
      {
         AppendToken(builder, "tok-keyword", word);
      }
      else if(!isJson && word.Length >= 2 && char.IsAsciiLetterUpper(word[0]))
      {
         AppendToken(builder, "tok-type", word);
      }
      else
      {
         builder.Append(WebUtility.HtmlEncode(word));
      }

      return end;
   }



   /// <summary>Appends an HTML-encoded span with the given CSS class.</summary>
   private static void AppendToken(StringBuilder builder, string cssClass, string text)
   {
      builder.Append("<span class=\"");
      builder.Append(cssClass);
      builder.Append("\">");
      builder.Append(WebUtility.HtmlEncode(text));
      builder.Append("</span>");
   }



   /// <summary>Scans to the end of a single-line quoted literal, honoring backslash escapes.</summary>
   private static int ScanQuotedString(string code, int start, char quote)
   {
      int index = start + 1;
      while(index < code.Length)
      {
         char ch = code[index];
         if(ch == '\n')
         {
            return index;
         }

         if(ch == '\\' && index + 1 < code.Length)
         {
            index += 2;
            continue;
         }

         if(ch == quote)
         {
            return index + 1;
         }

         index++;
      }

      return code.Length;
   }



   /// <summary>Checks whether the next non-whitespace character after a JSON string is a colon.</summary>
   private static bool IsFollowedByColon(string code, int index)
   {
      int cursor = index;
      while(cursor < code.Length && code[cursor] is ' ' or '\t')
      {
         cursor++;
      }

      return cursor < code.Length && code[cursor] == ':';
   }
}
