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
   private static readonly HashSet<string> CommonKeywords = new(StringComparer.Ordinal)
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
         char ch = code[index];

         // Line comments: //, #, or --
         if(!isJson && ((ch == '/' && index + 1 < code.Length && code[index + 1] == '/')
            || (isHashCommentLang && ch == '#')
            || (isSql && ch == '-' && index + 1 < code.Length && code[index + 1] == '-')))
         {
            int end = code.IndexOf('\n', index);
            if(end < 0)
            {
               end = code.Length;
            }

            AppendToken(builder, "tok-comment", code[index..end]);
            index = end;
            continue;
         }

         // Block comments: /* ... */
         if(!isJson && ch == '/' && index + 1 < code.Length && code[index + 1] == '*')
         {
            int close = code.IndexOf("*/", index + 2, StringComparison.Ordinal);
            int end = close >= 0 ? close + 2 : code.Length;
            AppendToken(builder, "tok-comment", code[index..end]);
            index = end;
            continue;
         }

         // Double or single quoted strings (plus JSON property keys).
         if(ch == '"' || (!isJson && ch == '\''))
         {
            int end = ScanQuotedString(code, index, ch);
            string literal = code[index..end];
            if(isJson && ch == '"' && IsFollowedByColon(code, end))
            {
               AppendToken(builder, "tok-key", literal);
            }
            else
            {
               AppendToken(builder, "tok-string", literal);
            }

            index = end;
            continue;
         }

         // Numeric literals.
         if(char.IsAsciiDigit(ch))
         {
            int end = index + 1;
            while(end < code.Length && (char.IsAsciiDigit(code[end]) || code[end] == '.'))
            {
               end++;
            }

            AppendToken(builder, "tok-number", code[index..end]);
            index = end;
            continue;
         }

         // Identifiers, keywords, and PascalCase type names.
         if(char.IsAsciiLetter(ch) || ch == '_')
         {
            int end = index + 1;
            while(end < code.Length && (char.IsAsciiLetterOrDigit(code[end]) || code[end] == '_'))
            {
               end++;
            }

            string word = code[index..end];
            if(CommonKeywords.Contains(word))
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

            index = end;
            continue;
         }

         builder.Append(WebUtility.HtmlEncode(ch.ToString()));
         index++;
      }

      return builder.ToString();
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
