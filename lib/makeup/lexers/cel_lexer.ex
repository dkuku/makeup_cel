defmodule Makeup.Lexers.CelLexer do
  @moduledoc """
  A Makeup lexer for Google's Common Expression Language (CEL).

  Provides syntax highlighting for CEL expressions in ExDoc, Livebook,
  and any tool that uses the Makeup highlighting pipeline.

  ## Usage in ExDoc

  Add `makeup_cel` to your dependencies and CEL code blocks are highlighted
  automatically:

      ```cel
      request.auth.claims.email.endsWith("@example.com")
      ```

  ## Usage standalone

      Makeup.highlight("x > 10 ? 'big' : 'small'", lexer: Makeup.Lexers.CelLexer)
  """

  @behaviour Makeup.Lexer

  import NimbleParsec
  import Makeup.Lexer.Combinators
  import Makeup.Lexer.Groups, only: [defgroupmatcher: 2]

  # ── Whitespace ──────────────────────────────────────────────────────

  whitespace = ascii_string([?\s, ?\t, ?\n, ?\r, ?\f], min: 1) |> token(:whitespace)

  # ── Comments ────────────────────────────────────────────────────────

  line_comment =
    string("//")
    |> repeat(lookahead_not(ascii_char([?\n])) |> utf8_char([]))
    |> optional(ascii_char([?\n]))
    |> lexeme()
    |> token(:comment_single)

  # ── Numbers ─────────────────────────────────────────────────────────

  digits = ascii_string([?0..?9], min: 1)
  hex_digits = ascii_string([?0..?9, ?a..?f, ?A..?F], min: 1)

  hex_integer =
    string("0")
    |> ascii_string([?x, ?X], 1)
    |> concat(hex_digits)
    |> optional(ascii_string([?u, ?U], 1))
    |> lexeme()
    |> token(:number_hex)

  exponent =
    ascii_string([?e, ?E], 1)
    |> optional(ascii_string([?+, ?-], 1))
    |> concat(digits)

  float_literal =
    choice([
      digits |> string(".") |> concat(digits) |> optional(exponent),
      digits |> concat(exponent),
      string(".") |> concat(digits) |> optional(exponent)
    ])
    |> lexeme()
    |> token(:number_float)

  uint_literal =
    digits
    |> ascii_string([?u, ?U], 1)
    |> lexeme()
    |> token(:number_integer)

  int_literal = digits |> token(:number_integer)

  number = choice([hex_integer, float_literal, uint_literal, int_literal])

  # ── Strings ─────────────────────────────────────────────────────────

  escape_sequence =
    string("\\")
    |> choice([
      ascii_string([?a, ?b, ?f, ?n, ?r, ?t, ?v, ?\\, ?', ?", ?`, ??], 1),
      ascii_string([?0..?3], 1) |> ascii_string([?0..?7], 2),
      ascii_string([?x, ?X], 1) |> ascii_string([?0..?9, ?a..?f, ?A..?F], 2),
      string("u") |> ascii_string([?0..?9, ?a..?f, ?A..?F], 4),
      string("U") |> ascii_string([?0..?9, ?a..?f, ?A..?F], 8)
    ])
    |> lexeme()
    |> token(:string_escape)

  triple_double_string =
    string(~S["""])
    |> token(:string_delimiter)
    |> repeat(
      lookahead_not(string(~S["""]))
      |> choice([
        escape_sequence,
        utf8_string([not: ?\\], min: 1) |> token(:string_double)
      ])
    )
    |> concat(string(~S["""]) |> token(:string_delimiter))

  triple_single_string =
    string("'''")
    |> token(:string_delimiter)
    |> repeat(
      lookahead_not(string("'''"))
      |> choice([
        escape_sequence,
        utf8_string([not: ?\\], min: 1) |> token(:string_single)
      ])
    )
    |> concat(string("'''") |> token(:string_delimiter))

  double_string =
    string("\"")
    |> token(:string_delimiter)
    |> repeat(
      lookahead_not(choice([ascii_char([?", ?\r, ?\n]), eos()]))
      |> choice([
        escape_sequence,
        utf8_string([not: ?\\, not: ?", not: ?\r, not: ?\n], min: 1) |> token(:string_double)
      ])
    )
    |> concat(string("\"") |> token(:string_delimiter))

  single_string =
    string("'")
    |> token(:string_delimiter)
    |> repeat(
      lookahead_not(choice([ascii_char([?', ?\r, ?\n]), eos()]))
      |> choice([
        escape_sequence,
        utf8_string([not: ?\\, not: ?', not: ?\r, not: ?\n], min: 1) |> token(:string_single)
      ])
    )
    |> concat(string("'") |> token(:string_delimiter))

  raw_prefix = ascii_string([?r, ?R], 1) |> token(:string_affix)

  raw_double_string =
    raw_prefix
    |> concat(
      string("\"")
      |> token(:string_delimiter)
      |> repeat(
        lookahead_not(choice([ascii_char([?", ?\r, ?\n]), eos()]))
        |> utf8_string([not: ?", not: ?\r, not: ?\n], min: 1)
        |> token(:string_double)
      )
      |> concat(string("\"") |> token(:string_delimiter))
    )

  raw_single_string =
    raw_prefix
    |> concat(
      string("'")
      |> token(:string_delimiter)
      |> repeat(
        lookahead_not(choice([ascii_char([?', ?\r, ?\n]), eos()]))
        |> utf8_string([not: ?', not: ?\r, not: ?\n], min: 1)
        |> token(:string_single)
      )
      |> concat(string("'") |> token(:string_delimiter))
    )

  bytes_prefix = ascii_string([?b, ?B], 1) |> token(:string_affix)

  bytes_triple_double_string =
    bytes_prefix
    |> concat(
      string(~S["""])
      |> token(:string_delimiter)
      |> repeat(
        lookahead_not(string(~S["""]))
        |> choice([
          escape_sequence,
          utf8_string([not: ?\\], min: 1) |> token(:string_other)
        ])
      )
      |> concat(string(~S["""]) |> token(:string_delimiter))
    )

  bytes_triple_single_string =
    bytes_prefix
    |> concat(
      string("'''")
      |> token(:string_delimiter)
      |> repeat(
        lookahead_not(string("'''"))
        |> choice([
          escape_sequence,
          utf8_string([not: ?\\], min: 1) |> token(:string_other)
        ])
      )
      |> concat(string("'''") |> token(:string_delimiter))
    )

  bytes_double_string =
    bytes_prefix
    |> concat(
      string("\"")
      |> token(:string_delimiter)
      |> repeat(
        lookahead_not(choice([ascii_char([?", ?\r, ?\n]), eos()]))
        |> choice([
          escape_sequence,
          utf8_string([not: ?\\, not: ?", not: ?\r, not: ?\n], min: 1) |> token(:string_other)
        ])
      )
      |> concat(string("\"") |> token(:string_delimiter))
    )

  bytes_single_string =
    bytes_prefix
    |> concat(
      string("'")
      |> token(:string_delimiter)
      |> repeat(
        lookahead_not(choice([ascii_char([?', ?\r, ?\n]), eos()]))
        |> choice([
          escape_sequence,
          utf8_string([not: ?\\, not: ?', not: ?\r, not: ?\n], min: 1) |> token(:string_other)
        ])
      )
      |> concat(string("'") |> token(:string_delimiter))
    )

  # Raw bytes: bR, br, BR, Br prefixes
  raw_bytes_prefix =
    choice([
      string("bR"),
      string("br"),
      string("BR"),
      string("Br")
    ])
    |> token(:string_affix)

  raw_bytes_double_string =
    raw_bytes_prefix
    |> concat(
      string("\"")
      |> token(:string_delimiter)
      |> repeat(
        lookahead_not(choice([ascii_char([?", ?\r, ?\n]), eos()]))
        |> utf8_string([not: ?", not: ?\r, not: ?\n], min: 1)
        |> token(:string_other)
      )
      |> concat(string("\"") |> token(:string_delimiter))
    )

  raw_bytes_single_string =
    raw_bytes_prefix
    |> concat(
      string("'")
      |> token(:string_delimiter)
      |> repeat(
        lookahead_not(choice([ascii_char([?', ?\r, ?\n]), eos()]))
        |> utf8_string([not: ?', not: ?\r, not: ?\n], min: 1)
        |> token(:string_other)
      )
      |> concat(string("'") |> token(:string_delimiter))
    )

  raw_bytes_triple_double_string =
    raw_bytes_prefix
    |> concat(
      string(~S["""])
      |> token(:string_delimiter)
      |> repeat(
        lookahead_not(string(~S["""]))
        |> utf8_string([], min: 1)
        |> token(:string_other)
      )
      |> concat(string(~S["""]) |> token(:string_delimiter))
    )

  raw_bytes_triple_single_string =
    raw_bytes_prefix
    |> concat(
      string("'''")
      |> token(:string_delimiter)
      |> repeat(
        lookahead_not(string("'''"))
        |> utf8_string([], min: 1)
        |> token(:string_other)
      )
      |> concat(string("'''") |> token(:string_delimiter))
    )

  # Raw triple-quoted strings
  raw_triple_double_string =
    raw_prefix
    |> concat(
      string(~S["""])
      |> token(:string_delimiter)
      |> repeat(
        lookahead_not(string(~S["""]))
        |> utf8_string([], min: 1)
        |> token(:string_double)
      )
      |> concat(string(~S["""]) |> token(:string_delimiter))
    )

  raw_triple_single_string =
    raw_prefix
    |> concat(
      string("'''")
      |> token(:string_delimiter)
      |> repeat(
        lookahead_not(string("'''"))
        |> utf8_string([], min: 1)
        |> token(:string_single)
      )
      |> concat(string("'''") |> token(:string_delimiter))
    )

  string_literal =
    choice([
      # Multi-char prefixes first (bR, br, BR, Br)
      raw_bytes_triple_double_string,
      raw_bytes_triple_single_string,
      raw_bytes_double_string,
      raw_bytes_single_string,
      # Bytes triple-quoted before single-line
      bytes_triple_double_string,
      bytes_triple_single_string,
      bytes_double_string,
      bytes_single_string,
      # Raw triple-quoted before single-line
      raw_triple_double_string,
      raw_triple_single_string,
      raw_double_string,
      raw_single_string,
      # Plain triple-quoted before single-line
      triple_double_string,
      triple_single_string,
      double_string,
      single_string
    ])

  # ── Operators ───────────────────────────────────────────────────────

  operator =
    choice([
      string("<=") |> token(:operator),
      string(">=") |> token(:operator),
      string("==") |> token(:operator),
      string("!=") |> token(:operator),
      string("&&") |> token(:operator),
      string("||") |> token(:operator),
      ascii_string([?+, ?-, ?*, ?/, ?%, ?<, ?>, ?!], 1) |> token(:operator)
    ])

  # ── Punctuation ─────────────────────────────────────────────────────

  punctuation =
    choice([
      ascii_string([?(, ?), ?[, ?], ?{, ?}], 1) |> token(:punctuation),
      string(".") |> token(:punctuation),
      string(",") |> token(:punctuation),
      string("?") |> token(:punctuation),
      string(":") |> token(:punctuation)
    ])

  # ── Identifiers ────────────────────────────────────────────────────

  identifier =
    ascii_string([?a..?z, ?A..?Z, ?_], 1)
    |> optional(ascii_string([?a..?z, ?A..?Z, ?0..?9, ?_], min: 1))
    |> lexeme()
    |> token(:name)

  backtick_ident =
    string("`")
    |> token(:string_delimiter)
    |> concat(
      repeat(
        lookahead_not(choice([ascii_char([?`, ?\n]), eos()]))
        |> utf8_char([])
      )
      |> lexeme()
      |> token(:name)
    )
    |> concat(string("`") |> token(:string_delimiter))

  # ── Catch-all ───────────────────────────────────────────────────────

  any_char = utf8_string([], 1) |> token(:error)

  # ── Root combinator ─────────────────────────────────────────────────

  root_element_combinator =
    choice([
      whitespace,
      line_comment,
      number,
      string_literal,
      operator,
      punctuation,
      backtick_ident,
      identifier,
      any_char
    ])

  @doc false
  defparsec(:root_element, root_element_combinator)

  @doc false
  defparsec(:root, repeat(root_element_combinator))

  # ── Keywords & builtins (postprocessing) ────────────────────────────

  @keywords ~w(true false null in)
  @reserved ~w(as break const continue else for function if import let loop package namespace return var void while)
  @type_names ~w(int uint double bool string bytes list map type null_type dyn timestamp duration)
  @builtins ~w(size contains startsWith endsWith matches exists exists_one all filter has)

  @impl Makeup.Lexer
  def postprocess(tokens, _opts) do
    Enum.map(tokens, &postprocess_token/1)
  end

  defp postprocess_token({:name, meta, text}) when is_binary(text) do
    cond do
      text in @keywords -> {:keyword_constant, meta, text}
      text in @reserved -> {:keyword_reserved, meta, text}
      text in @type_names -> {:keyword_type, meta, text}
      text in @builtins -> {:name_builtin, meta, text}
      true -> {:name, meta, text}
    end
  end

  defp postprocess_token(token), do: token

  # ── Group matching ──────────────────────────────────────────────────

  defgroupmatcher(:match_groups,
    parentheses: [
      open: [[{:punctuation, %{}, "("}]],
      close: [[{:punctuation, %{}, ")"}]]
    ],
    list: [
      open: [[{:punctuation, %{}, "["}]],
      close: [[{:punctuation, %{}, "]"}]]
    ],
    map: [
      open: [[{:punctuation, %{}, "{"}]],
      close: [[{:punctuation, %{}, "}"}]]
    ]
  )

  # ── Public API ──────────────────────────────────────────────────────

  @impl Makeup.Lexer
  def lex(text, opts \\ []) do
    group_prefix = Keyword.get(opts, :group_prefix, Makeup.Lexer.Groups.random_prefix(10))

    # Prepend a newline so NimbleParsec's eos() works correctly at position 0;
    # the extra token is stripped by remove_initial_newline/1 below.
    {:ok, tokens, "", _, _, _} = root("\n" <> text)

    tokens
    |> remove_initial_newline()
    |> postprocess([])
    |> match_groups(group_prefix)
  end

  defp remove_initial_newline([{:whitespace, meta, text} | rest]) do
    case String.replace_prefix(text, "\n", "") do
      "" -> rest
      trimmed -> [{:whitespace, meta, trimmed} | rest]
    end
  end

  defp remove_initial_newline(tokens), do: tokens
end
