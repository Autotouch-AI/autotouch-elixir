defmodule Autotouch.Auth do
  @moduledoc """
  Authentication verification endpoint for the Autotouch REST API.
  """

  alias Autotouch.Client
  alias Autotouch.Error

  @doc """
  Verifies API key credentials and returns granted scopes via `GET /auth/check`.

  ## Examples

      client = Autotouch.Client.new(api_key: System.fetch_env!("AUTOTOUCH_API_KEY"))
      {:ok, auth} = Autotouch.Auth.check(client)
  """
  @spec check(Client.t()) :: {:ok, map()} | {:error, Error.t()}
  def check(%Client{} = client) do
    Client.request(client, :get, "/auth/check")
  end
end
