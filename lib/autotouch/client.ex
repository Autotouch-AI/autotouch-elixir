defmodule Autotouch.Client do
  @moduledoc """
  HTTP client configuration and low-level request execution for the Autotouch REST API.

  Uses Erlang's built-in `:httpc` and `:ssl` by default with TLS peer verification,
  and accepts a custom `:http_client` callback for ExUnit tests or alternate HTTP stacks.

  ## Configuration Options

    * `:api_key` — Developer API Key. Defaults to the `AUTOTOUCH_API_KEY` environment variable.
    * `:base_url` — API base URL. Defaults to `AUTOTOUCH_BASE_URL` or `"https://app.autotouch.ai/api"`.
    * `:timeout` — Request timeout in milliseconds. Defaults to `30_000`.
    * `:user_agent` — Custom `User-Agent` header value.
    * `:http_client` — 1-arity function receiving a request map and returning
      `{:ok, %{status: integer(), headers: list(), body: binary()}} | {:error, term()}`.
  """

  alias Autotouch.Error

  @default_base_url "https://app.autotouch.ai/api"
  @default_timeout 30_000
  @default_user_agent "autotouch-elixir/0.1.0"

  @type http_method :: :get | :post | :put | :patch | :delete
  @type header :: {String.t(), String.t()}

  @type http_request :: %{
          method: http_method(),
          url: String.t(),
          headers: [header()],
          body: binary() | nil,
          timeout: pos_integer()
        }

  @type http_response :: %{
          status: non_neg_integer(),
          headers: [header()],
          body: binary()
        }

  @type http_client :: (http_request() -> {:ok, http_response()} | {:error, term()})

  @type t :: %__MODULE__{
          api_key: String.t(),
          base_url: String.t(),
          timeout: pos_integer(),
          user_agent: String.t(),
          http_client: http_client()
        }

  @enforce_keys [:api_key, :base_url, :timeout, :user_agent, :http_client]
  defstruct [:api_key, :base_url, :timeout, :user_agent, :http_client]

  @doc """
  Creates a new `%Autotouch.Client{}` struct from options or an API key string.

  Raises `Autotouch.Error` when configuration is missing or invalid.

  ## Examples

      client = Autotouch.Client.new(api_key: "your-api-key")
      client = Autotouch.Client.new("your-api-key")
  """
  @spec new(keyword() | String.t()) :: t()
  def new(opts \\ [])

  def new(api_key) when is_binary(api_key) do
    new(api_key: api_key)
  end

  def new(opts) when is_list(opts) do
    case build(opts) do
      {:ok, client} -> client
      {:error, %Error{} = error} -> raise error
    end
  end

  @doc """
  Creates a new `%Autotouch.Client{}` without raising, returning `{:ok, client}`
  or `{:error, %Autotouch.Error{}}`.

  Reads `AUTOTOUCH_API_KEY` and `AUTOTOUCH_BASE_URL` when not provided in `opts`.
  """
  @spec from_env(keyword()) :: {:ok, t()} | {:error, Error.t()}
  def from_env(opts \\ []) when is_list(opts) do
    build(opts)
  end

  @doc """
  Sends an authenticated JSON request to the Autotouch REST API.

  ## Options

    * `:body` — Elixir term encoded as JSON for the request body.
    * `:query` — Map or keyword list encoded as URL query parameters.
  """
  @spec request(t(), http_method(), String.t(), keyword()) ::
          {:ok, term()} | {:error, Error.t()}
  def request(%__MODULE__{} = client, method, path, opts \\ [])
      when method in [:get, :post, :put, :patch, :delete] and is_binary(path) and is_list(opts) do
    body_term = Keyword.get(opts, :body)
    query = Keyword.get(opts, :query)

    with {:ok, encoded_body} <- encode_body(body_term) do
      url = build_url(client.base_url, path, query)
      headers = build_headers(client, encoded_body != nil)

      req = %{
        method: method,
        url: url,
        headers: headers,
        body: encoded_body,
        timeout: client.timeout
      }

      case client.http_client.(req) do
        {:ok, %{status: status, body: resp_body} = response} ->
          resp_headers = Map.get(response, :headers, [])
          handle_response(status, resp_body, resp_headers)

        {:error, %Error{} = error} ->
          {:error, error}

        {:error, reason} ->
          {:error, Error.network(reason)}
      end
    end
  end

  @doc """
  Default HTTP transport backed by Erlang's built-in `:httpc` and `:ssl`.
  """
  @spec default_http_client(http_request()) :: {:ok, http_response()} | {:error, term()}
  def default_http_client(%{
        method: method,
        url: url,
        headers: headers,
        body: body,
        timeout: timeout
      }) do
    url_charlist = String.to_charlist(url)

    httpc_headers =
      headers
      |> Enum.reject(fn {k, _v} -> String.downcase(k) == "content-type" end)
      |> Enum.map(fn {k, v} -> {String.to_charlist(k), String.to_charlist(v)} end)

    httpc_request =
      if is_nil(body) do
        {url_charlist, httpc_headers}
      else
        {url_charlist, httpc_headers, ~c"application/json", body}
      end

    http_options = build_httpc_options(url, timeout)

    case :httpc.request(method, httpc_request, http_options, body_format: :binary) do
      {:ok, {{_version, status, _reason}, resp_headers, resp_body}} ->
        normalized_headers =
          Enum.map(resp_headers, fn {k, v} ->
            {k |> to_string() |> String.downcase(), to_string(v)}
          end)

        {:ok, %{status: status, headers: normalized_headers, body: resp_body}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp build(opts) do
    raw_api_key = Keyword.get_lazy(opts, :api_key, fn -> System.get_env("AUTOTOUCH_API_KEY") end)

    raw_base_url =
      Keyword.get_lazy(opts, :base_url, fn ->
        System.get_env("AUTOTOUCH_BASE_URL") || @default_base_url
      end)

    timeout = Keyword.get(opts, :timeout, @default_timeout)
    user_agent = Keyword.get(opts, :user_agent, @default_user_agent)
    http_client = Keyword.get(opts, :http_client, &__MODULE__.default_http_client/1)

    with {:ok, api_key} <- validate_api_key(raw_api_key),
         {:ok, base_url} <- validate_base_url(raw_base_url),
         :ok <- validate_timeout(timeout),
         :ok <- validate_user_agent(user_agent),
         :ok <- validate_http_client(http_client) do
      {:ok,
       %__MODULE__{
         api_key: api_key,
         base_url: base_url,
         timeout: timeout,
         user_agent: user_agent,
         http_client: http_client
       }}
    end
  end

  defp validate_api_key(key) when is_binary(key) do
    case String.trim(key) do
      "" ->
        {:error,
         Error.config("Missing Autotouch API key. Set AUTOTOUCH_API_KEY or pass :api_key.")}

      cleaned ->
        {:ok, cleaned}
    end
  end

  defp validate_api_key(_) do
    {:error, Error.config("Missing Autotouch API key. Set AUTOTOUCH_API_KEY or pass :api_key.")}
  end

  defp validate_base_url(url) when is_binary(url) do
    cleaned = url |> String.trim() |> String.trim_trailing("/")

    if cleaned == "" do
      {:error, Error.config("base_url must be a non-empty string.")}
    else
      {:ok, cleaned}
    end
  end

  defp validate_base_url(_) do
    {:error, Error.config("base_url must be a non-empty string.")}
  end

  defp validate_timeout(timeout) when is_integer(timeout) and timeout > 0, do: :ok
  defp validate_timeout(_), do: {:error, Error.config("timeout must be a positive integer.")}

  defp validate_user_agent(ua) when is_binary(ua) and byte_size(ua) > 0, do: :ok

  defp validate_user_agent(_) do
    {:error, Error.config("user_agent must be a non-empty string.")}
  end

  defp validate_http_client(fun) when is_function(fun, 1), do: :ok

  defp validate_http_client(_) do
    {:error, Error.config("http_client must be a 1-arity function.")}
  end

  defp encode_body(nil), do: {:ok, nil}

  defp encode_body(body) do
    case Jason.encode(body) do
      {:ok, json} ->
        {:ok, json}

      {:error, reason} ->
        {:error, Error.validation("Failed to encode JSON body: #{inspect(reason)}")}
    end
  end

  defp build_headers(client, has_body?) do
    base = [
      {"authorization", "Bearer #{client.api_key}"},
      {"accept", "application/json"},
      {"user-agent", client.user_agent}
    ]

    if has_body? do
      base ++ [{"content-type", "application/json"}]
    else
      base
    end
  end

  defp build_url(base_url, path, query) do
    clean_path = "/" <> String.trim_leading(path, "/")
    full_url = base_url <> clean_path

    case encode_query(query) do
      "" -> full_url
      qs -> full_url <> "?" <> qs
    end
  end

  defp encode_query(nil), do: ""

  defp encode_query(query) when is_map(query) or is_list(query) do
    query
    |> Enum.reject(fn {_k, v} -> is_nil(v) end)
    |> Enum.map(fn {k, v} -> {to_string(k), to_string(v)} end)
    |> URI.encode_query()
  end

  defp handle_response(status, body, _headers) when status in 200..299 do
    cond do
      is_nil(body) or body == "" ->
        {:ok, %{}}

      is_binary(body) ->
        case Jason.decode(body) do
          {:ok, decoded} -> {:ok, decoded}
          {:error, reason} -> {:error, Error.decode(reason, body)}
        end

      true ->
        {:ok, body}
    end
  end

  defp handle_response(status, body, headers) do
    parsed =
      if is_binary(body) and body != "" do
        case Jason.decode(body) do
          {:ok, decoded} -> decoded
          {:error, _} -> body
        end
      else
        body
      end

    {:error, Error.from_response(status, parsed, headers)}
  end

  defp build_httpc_options(url, timeout) do
    base = [timeout: timeout, connect_timeout: timeout]

    if String.starts_with?(url, "https://") do
      Keyword.put(base, :ssl, ssl_options())
    else
      base
    end
  end

  defp ssl_options do
    base = [
      verify: :verify_peer,
      customize_hostname_check: [
        match_fun: :public_key.pkix_verify_hostname_match_fun(:https)
      ]
    ]

    if Code.ensure_loaded?(:public_key) and function_exported?(:public_key, :cacerts_get, 0) do
      Keyword.put(base, :cacerts, :public_key.cacerts_get())
    else
      base
    end
  end
end
