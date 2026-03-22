defmodule Makeup.Lexers.CelLexerTest do
  use ExUnit.Case

  alias Makeup.Lexers.CelLexer

  defp lex(text), do: CelLexer.lex(text)
  defp types(text), do: text |> lex() |> Enum.map(&elem(&1, 0))
  defp values(text), do: text |> lex() |> Enum.map(&elem(&1, 2))

  defp types_no_ws(text) do
    text |> lex() |> Enum.reject(fn {t, _, _} -> t == :whitespace end) |> Enum.map(&elem(&1, 0))
  end

  defp values_no_ws(text) do
    text |> lex() |> Enum.reject(fn {t, _, _} -> t == :whitespace end) |> Enum.map(&elem(&1, 2))
  end

  describe "keywords" do
    test "true, false, null" do
      assert types_no_ws("true false null") == [
               :keyword_constant,
               :keyword_constant,
               :keyword_constant
             ]
    end

    test "in keyword" do
      assert types_no_ws("x in items") == [:name, :keyword_constant, :name]
    end

    test "reserved words" do
      assert types_no_ws("if else for") == [:keyword_reserved, :keyword_reserved, :keyword_reserved]
    end
  end

  describe "numbers" do
    test "integers" do
      assert types("42") == [:number_integer]
      assert values("42") == ["42"]
    end

    test "unsigned integers" do
      tokens = lex("42u")
      assert [{:number_integer, _, "42u"}] = tokens
    end

    test "floats" do
      assert types("3.14") == [:number_float]
      assert values("3.14") == ["3.14"]
    end

    test "float with exponent" do
      assert types("1e10") == [:number_float]
      assert types("3.14e-2") == [:number_float]
    end

    test "hex integers" do
      assert types("0xFF") == [:number_hex]
      assert values("0xFF") == ["0xFF"]
    end

    test "hex with uint suffix" do
      tokens = lex("0xFFu")
      assert [{:number_hex, _, "0xFFu"}] = tokens
    end
  end

  describe "strings" do
    test "double-quoted string" do
      tokens = lex(~s("hello"))
      token_types = Enum.map(tokens, &elem(&1, 0))
      assert :string_delimiter in token_types
      assert :string_double in token_types
    end

    test "single-quoted string" do
      tokens = lex("'hello'")
      token_types = Enum.map(tokens, &elem(&1, 0))
      assert :string_delimiter in token_types
      assert :string_single in token_types
    end

    test "string with escape sequences" do
      tokens = lex(~s("hello\\nworld"))
      token_types = Enum.map(tokens, &elem(&1, 0))
      assert :string_escape in token_types
    end

    test "raw string" do
      tokens = lex(~s(r"no\\escape"))
      token_types = Enum.map(tokens, &elem(&1, 0))
      assert :string_affix in token_types
      assert :string_double in token_types
    end

    test "bytes literal" do
      tokens = lex(~s(b"bytes"))
      token_types = Enum.map(tokens, &elem(&1, 0))
      assert :string_affix in token_types
      assert :string_other in token_types
    end
  end

  describe "operators" do
    test "comparison operators" do
      assert values_no_ws("x == y") == ["x", "==", "y"]
      assert values_no_ws("x != y") == ["x", "!=", "y"]
      assert values_no_ws("x <= y") == ["x", "<=", "y"]
      assert values_no_ws("x >= y") == ["x", ">=", "y"]
    end

    test "logical operators" do
      assert values_no_ws("a && b || !c") == ["a", "&&", "b", "||", "!", "c"]
    end

    test "arithmetic operators" do
      assert values_no_ws("a + b * c") == ["a", "+", "b", "*", "c"]
    end

    test "operator token types" do
      assert types_no_ws("x + y") == [:name, :operator, :name]
    end
  end

  describe "punctuation" do
    test "delimiters" do
      tokens = lex("()")
      non_ws = Enum.reject(tokens, fn {t, _, _} -> t == :whitespace end)
      assert Enum.all?(non_ws, fn {t, _, _} -> t == :punctuation end)
    end

    test "dot access" do
      assert values_no_ws("a.b") == ["a", ".", "b"]
    end

    test "ternary" do
      assert values_no_ws("x ? y : z") == ["x", "?", "y", ":", "z"]
    end
  end

  describe "identifiers" do
    test "simple identifier" do
      assert [{:name, _, "foo"}] = lex("foo")
    end

    test "underscore identifier" do
      assert [{:name, _, "_bar"}] = lex("_bar")
    end

    test "builtin function names" do
      assert types_no_ws("size(x)") == [:name_builtin, :punctuation, :name, :punctuation]
    end

    test "type names" do
      assert types("int") == [:keyword_type]
      assert types("string") == [:keyword_type]
      assert types("timestamp") == [:keyword_type]
    end
  end

  describe "comments" do
    test "single-line comment" do
      tokens = lex("x // comment")
      token_types = Enum.map(tokens, &elem(&1, 0))
      assert :comment_single in token_types
    end
  end

  describe "complex expressions" do
    test "ternary with string" do
      tokens = lex(~s(x > 10 ? "big" : "small"))
      assert is_list(tokens)
      assert length(tokens) > 5
    end

    test "method call chain" do
      tokens = lex(~s|name.startsWith("hello")|)
      assert is_list(tokens)
      token_types = tokens |> Enum.reject(fn {t, _, _} -> t == :whitespace end) |> Enum.map(&elem(&1, 0))
      assert :name in token_types
      assert :punctuation in token_types
    end

    test "list comprehension" do
      tokens = lex("[1, 2, 3].filter(x, x > 1)")
      assert is_list(tokens)
    end

    test "map literal" do
      tokens = lex(~s({"key": "value", "num": 42}))
      assert is_list(tokens)
    end
  end

  describe "group matching" do
    test "parentheses are paired" do
      tokens = lex("f(x)")
      parens = Enum.filter(tokens, fn {t, _, _} -> t == :punctuation end)

      assert Enum.any?(parens, fn {_, meta, _} -> Map.has_key?(meta, :group_id) end)
    end

    test "brackets are paired" do
      tokens = lex("[1, 2]")
      brackets = Enum.filter(tokens, fn {t, _, _} -> t == :punctuation end)

      assert Enum.any?(brackets, fn {_, meta, _} -> Map.has_key?(meta, :group_id) end)
    end
  end

  describe "roundtrip" do
    test "concatenated token values equal original source" do
      sources = [
        "1 + 2",
        ~s(x > 10 ? "big" : "small"),
        "a.b.c(1, 2)",
        "true && false || null",
        "[1, 2, 3]",
        ~s({"a": 1}),
        "0xFF + 3.14e2"
      ]

      for source <- sources do
        result = source |> lex() |> Enum.map_join(&elem(&1, 2))
        assert result == source, "roundtrip failed for: #{source}"
      end
    end
  end
end
