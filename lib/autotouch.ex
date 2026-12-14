defmodule Autotouch do
  @moduledoc """
  Official Elixir SDK for [Autotouch AI](https://www.autotouch.ai).

  Use `Autotouch.Client.new/1` (or `Autotouch.client/1`) to configure a client
  with your Developer API Key, then call the resource modules:

    * `Autotouch.Auth` — verify credentials and inspect granted scopes
    * `Autotouch.Leads` — create, fetch, update, query, upsert, and delete leads
    * `Autotouch.Companies` — create, fetch, update, query, and delete companies

  ## Quickstart

      client = Autotouch.Client.new(api_key: System.fetch_env!("AUTOTOUCH_API_KEY"))
      {:ok, auth} = Autotouch.Auth.check(client)
      {:ok, page} = Autotouch.Leads.query(client, %{search: "acme.com", limit: 25})
  """

  alias Autotouch.Client

  @version "0.1.0"

  @doc """
  Returns the current version of the Autotouch Elixir SDK.
  """
  @spec version() :: String.t()
  def version, do: @version

  @doc """
  Builds a new `Autotouch.Client` struct.

  Delegates to `Autotouch.Client.new/1`.
  """
  @spec client(keyword() | String.t()) :: Client.t()
  def client(opts \\ []), do: Client.new(opts)
end
