defmodule Makeup.Lexers.CelLexer.Application do
  @moduledoc false
  use Application

  alias Makeup.Registry

  @impl true
  def start(_type, _args) do
    Registry.register_lexer(Makeup.Lexers.CelLexer,
      options: [],
      names: ["cel"],
      extensions: ["cel"]
    )

    Supervisor.start_link([], strategy: :one_for_one)
  end
end
